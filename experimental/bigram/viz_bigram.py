#!/usr/bin/env python3
"""Visualise the learned bigram table of the PLN bigram experiment.

Each frame is one training pass of bigram-tiny-shakespeare.metta, run
through viz-bigram-tiny-shakespeare.metta, which prints the Dirichlet
parameters of every bigram rule: a row "prev -> next" is the table of
P(next | prev) after normalisation.

The stages are separate so the video can be re-rendered without
retraining:

    python3 viz_bigram.py record    # run the experiment -> viz/table_history.npz
    python3 viz_bigram.py render    # npz -> viz/frames/*.png
    python3 viz_bigram.py encode    # frames -> viz/table.mp4 and viz/table.gif
    python3 viz_bigram.py sheet     # npz -> viz/contact_sheet.png
    python3 viz_bigram.py all       # record + render + encode + sheet

The experiment itself stays in MeTTa; this script only records its
numbers and draws them.  Requirements: numpy, Pillow and ffmpeg (for
encoding).  Set PETTA_RUN to the PeTTa launcher if it is not at the
default location.
"""

import os
import re
import shutil
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

# ---------------------------------------------------------------------------
# configuration
# ---------------------------------------------------------------------------
HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(HERE, "viz")
FRAMES_DIR = os.path.join(OUT_DIR, "frames")
HISTORY = os.path.join(OUT_DIR, "table_history.npz")
VIDEO = os.path.join(OUT_DIR, "table.mp4")
GIF = os.path.join(OUT_DIR, "table.gif")
SHEET = os.path.join(OUT_DIR, "contact_sheet.png")

DRIVER = os.path.join(HERE, "viz-bigram-tiny-shakespeare.metta")
PETTA_RUN = os.environ.get(
    "PETTA_RUN", os.path.expanduser("~/Work/TrueAGI/PeTTa/run.sh")
)

FPS = 4          # one frame per training pass, so a slow frame rate
CELL = 12        # pixels per table cell in a frame
SHEET_FRAMES = 12  # moments on the contact sheet


# ---------------------------------------------------------------------------
# parsing the MeTTa recording
# ---------------------------------------------------------------------------
ROW_RE = re.compile(r"^\(Row:?\s*(\d+)\s+(\d+)\s+\(([\d\s]*)\)\)$")
STRING_RE = re.compile(r'"((?:\\.|[^"\\])*)"')
UNESCAPE = {"n": "\n", "t": "\t", "r": "\r", "\\": "\\", '"': '"'}


def parse_strings(line):
    """The MeTTa strings of a printed expression, e.g. ("a" "\\n")."""
    out = []
    for m in STRING_RE.finditer(line):
        s, i, buf = m.group(1), 0, []
        while i < len(s):
            c = s[i]
            if c == "\\" and i + 1 < len(s):
                buf.append(UNESCAPE.get(s[i + 1], s[i + 1]))
                i += 2
            else:
                buf.append(c)
                i += 1
        out.append("".join(buf))
    return out


def metta_command(args):
    """Prefix the launcher with sh when it has no shebang (PeTTa's run.sh)."""
    with open(PETTA_RUN, "rb") as fh:
        has_shebang = fh.read(2) == b"#!"
    return [PETTA_RUN] + args if has_shebang else ["sh", PETTA_RUN] + args


def run_experiment():
    """Run the MeTTa driver and return its standard output."""
    for path in (PETTA_RUN, DRIVER):
        if not os.path.exists(path):
            sys.exit(f"error: {path} not found (set PETTA_RUN?)")
    cmd = metta_command([DRIVER, "--silent"])
    print(f"$ {' '.join(cmd)}")
    proc = subprocess.run(cmd, cwd=HERE, capture_output=True, text=True)
    if proc.returncode != 0:
        sys.exit(f"error: the experiment failed\n{proc.stderr[-2000:]}")
    return proc.stdout


def read_recording(stdout):
    chars = tokens = None
    rows = {}
    for line in stdout.splitlines():
        line = line.strip()
        if re.match(r"^\(Alphabet:?\s", line):
            chars = parse_strings(line)
        elif re.match(r"^\(Tokens:?\s", line):
            tokens = parse_strings(line)
        else:
            m = ROW_RE.match(line)
            if m:
                pass_no, index = int(m.group(1)), int(m.group(2))
                values = [int(v) for v in m.group(3).split()]
                rows.setdefault(pass_no, {})[index] = values
    if chars is None or tokens is None or not rows:
        sys.exit("error: could not parse the MeTTa recording")
    if any(len(t) != 1 for t in chars + tokens):
        sys.exit("error: expected a character level tokenizer")
    passes = sorted(rows)
    params = np.array(
        [[rows[p][i] for i in range(len(chars))] for p in passes], dtype=np.int32
    )
    tokens_index = np.array([chars.index(t) for t in tokens], dtype=np.int32)
    probs = params / params.sum(axis=2, keepdims=True)
    losses = -np.log(probs[:, tokens_index[:-1], tokens_index[1:]]).mean(axis=1)
    return params, np.array(passes), losses, "".join(chars), "".join(tokens)


# ---------------------------------------------------------------------------
# stage 1: record the table after each training pass
# ---------------------------------------------------------------------------
def record():
    params, passes, losses, chars, tokens = read_recording(run_experiment())
    os.makedirs(OUT_DIR, exist_ok=True)
    np.savez_compressed(
        HISTORY,
        params=params,
        passes=passes,
        losses=losses,
        chars=chars,
        tokens=tokens,
    )
    print(f"{len(passes)} snapshots, passes {passes[0]}..{passes[-1]} -> {HISTORY}")
    print(f"train loss {losses[0]:.3f} -> {losses[-1]:.3f}")
    print(f"vocabulary: {' '.join(label(c) for c in chars)}")


def load_history():
    if not os.path.exists(HISTORY):
        sys.exit(f"error: {HISTORY} not found, run `record` first")
    d = np.load(HISTORY)
    return (
        d["params"],
        d["passes"],
        d["losses"],
        str(d["chars"]),
        str(d["tokens"]),
    )


# ---------------------------------------------------------------------------
# drawing helpers
# ---------------------------------------------------------------------------
def label(c):
    """Make whitespace visible on the axes."""
    return {" ": "\u2423", "\n": "\u23ce", "\t": "\u21e5"}.get(c, c)


FONT_CANDIDATES = [
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
    "/System/Library/Fonts/Supplemental/Arial.ttf",
    "/usr/share/fonts/TTF/DejaVuSans.ttf",
]


def font(size):
    for path in FONT_CANDIDATES:
        if os.path.exists(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default(size=size)


def colormap(anchors, n=256):
    """A 256 entry RGB lookup table through the given anchor colours."""
    anchors = np.array(anchors, dtype=float) / 255.0
    xs = np.linspace(0.0, 1.0, len(anchors))
    ts = np.linspace(0.0, 1.0, n)
    lut = np.stack([np.interp(ts, xs, anchors[:, k]) for k in range(3)], axis=1)
    return np.round(lut * 255.0).astype(np.uint8)


VIRIDIS = colormap(
    [
        (68, 1, 84), (72, 40, 120), (62, 74, 137), (49, 104, 142),
        (38, 130, 142), (31, 158, 137), (53, 183, 121), (109, 205, 89),
        (180, 222, 44), (253, 231, 37),
    ]
)
BLUES = colormap(
    [
        (247, 251, 255), (222, 235, 247), (198, 219, 239), (158, 202, 225),
        (107, 174, 214), (66, 146, 198), (33, 113, 181), (8, 69, 148),
        (8, 48, 107),
    ]
)
MARGIN, TITLE_H, TABLE_GAP, CBAR_W = 18, 44, 40, 74


def heatmap(matrix, lut, vmin, vmax, size=None):
    a = np.clip((matrix - vmin) / (vmax - vmin + 1e-12), 0.0, 1.0)
    idx = np.round(a * (len(lut) - 1)).astype(np.intp)
    image = Image.fromarray(lut[idx], "RGB")
    v = matrix.shape[0]
    return image.resize((size, size) if size else (v * CELL, v * CELL), Image.NEAREST)


def colourbar(lut, height, width=10):
    strip = np.repeat(lut[::-1][:, None, :], width, axis=1)
    return Image.fromarray(strip, "RGB").resize((width, height), Image.NEAREST)


def reference_token(probs, chars, tokens):
    """The frequent character whose final prediction is the most confident."""
    counts = np.array([tokens.count(c) for c in chars])
    frequent = counts >= max(3, int(0.01 * len(tokens)))
    peak = np.where(frequent, probs[-1].max(axis=1), -1.0)
    return int(np.argmax(peak))


def panel(img, d, matrix, lut, vmin, vmax, title, lo, hi, x0, y0, chars,
          labels=True):
    """Draw a heatmap, its ticks and its colour bar."""
    table = matrix.shape[0] * CELL
    img.paste(heatmap(matrix, lut, vmin, vmax), (x0, y0))
    d.rectangle([x0 - 1, y0 - 1, x0 + table, y0 + table], outline="black")
    f_lbl, f_cap = font(8), font(9)
    d.text((x0 + table / 2, y0 - 6), title, font=f_cap, fill="black", anchor="mb")
    if labels:
        for i, c in enumerate(chars):
            d.text((x0 + i * CELL + CELL / 2, y0 + table + 2),
                   label(c), font=f_lbl, fill="black", anchor="ma")
            d.text((x0 - 4, y0 + i * CELL + CELL / 2),
                   label(c), font=f_lbl, fill="black", anchor="rm")
    cbx = x0 + table + 8
    img.paste(colourbar(lut, table), (cbx, y0))
    d.rectangle([cbx - 1, y0 - 1, cbx + 10, y0 + table], outline="black")
    d.text((cbx + 15, y0), hi, font=f_cap, fill="black", anchor="lm")
    d.text((cbx + 15, y0 + table), lo, font=f_cap, fill="black", anchor="lm")


# ---------------------------------------------------------------------------
# stage 2: render frames
# ---------------------------------------------------------------------------
def render():
    params, passes, losses, chars, tokens = load_history()
    probs = params / params.sum(axis=2, keepdims=True)
    chars, tokens = list(chars), list(tokens)
    ref = reference_token(probs, chars, tokens)
    v = len(chars)
    table = v * CELL
    panel_w = 24 + table + 8 + CBAR_W
    width = MARGIN * 2 + panel_w * 2 + TABLE_GAP
    height = MARGIN * 2 + TITLE_H + table + 18
    pmax = max(1, int(params.max()))
    qmax = float(probs.max())
    os.makedirs(FRAMES_DIR, exist_ok=True)
    for old in os.listdir(FRAMES_DIR):
        if old.endswith(".png"):
            os.remove(os.path.join(FRAMES_DIR, old))
    f_title = font(13)
    for f, pass_no in enumerate(passes):
        p = probs[f]
        top = int(np.argmax(p[ref]))
        img = Image.new("RGB", (width, height), "white")
        d = ImageDraw.Draw(img)
        d.text(
            (MARGIN, MARGIN),
            f"pass {pass_no}   |   loss {losses[f]:.3f}   |   "
            f"after {label(chars[ref])!r} \u2192 {label(chars[top])!r}"
            f"  p={p[ref, top]:.2f}",
            font=f_title, fill="black",
        )
        y0 = MARGIN + TITLE_H
        panel(img, d, params[f], BLUES, 0, pmax,
              "counts (Dirichlet parameters)", "0", str(pmax),
              MARGIN + 24, y0, chars)
        panel(img, d, p, VIRIDIS, 0.0, qmax,
              "P(next | prev)", "0", f"{qmax:.2f}",
              MARGIN + 24 + panel_w + TABLE_GAP, y0, chars)
        img.save(os.path.join(FRAMES_DIR, f"frame_{f:04d}.png"))
        if f % 10 == 0:
            print(f"rendered {f}/{len(passes)}")
    print(f"frames -> {FRAMES_DIR}")


# ---------------------------------------------------------------------------
# stage 3: encode
# ---------------------------------------------------------------------------
def encode():
    if shutil.which("ffmpeg") is None:
        sys.exit("error: ffmpeg not found")
    if not os.path.isdir(FRAMES_DIR) or not os.listdir(FRAMES_DIR):
        sys.exit(f"error: no frames in {FRAMES_DIR}, run `render` first")
    cmd = [
        "ffmpeg", "-y", "-loglevel", "error",
        "-framerate", str(FPS),
        "-i", os.path.join(FRAMES_DIR, "frame_%04d.png"),
        "-c:v", "libx264", "-pix_fmt", "yuv420p",
        "-vf", "pad=ceil(iw/2)*2:ceil(ih/2)*2",
        VIDEO,
    ]
    print("$ " + " ".join(cmd))
    if subprocess.run(cmd).returncode != 0:
        sys.exit("error: ffmpeg failed")
    print(f"video -> {VIDEO}")
    subprocess.run(
        ["ffmpeg", "-y", "-loglevel", "error", "-i", VIDEO,
         "-vf", f"fps={FPS},scale=900:-1:flags=lanczos", GIF]
    )
    print(f"gif   -> {GIF}")


# ---------------------------------------------------------------------------
# a single sheet: twelve moments in one image
# ---------------------------------------------------------------------------
def sheet():
    params, passes, losses, chars, tokens = load_history()
    probs = params / params.sum(axis=2, keepdims=True)
    chars, tokens = list(chars), list(tokens)
    ref = reference_token(probs, chars, tokens)
    idx = np.linspace(0, len(passes) - 1, SHEET_FRAMES).astype(int)
    cell, pad_x, pad_y, top, cols = 280, 12, 26, 44, 6
    rows = int(np.ceil(len(idx) / cols))
    width = pad_x + cols * (cell + pad_x)
    height = top + pad_y + rows * (cell + pad_y)
    img = Image.new("RGB", (width, height), "white")
    d = ImageDraw.Draw(img)
    d.text((pad_x, 12),
           "PLN bigram table over training passes: each row is P(next | prev)"
           f"   (colour 0 \u2192 {probs.max():.2f})",
           font=font(15), fill="black")
    f_cap = font(10)
    for k, i in enumerate(idx):
        col, row = k % cols, k // cols
        x = pad_x + col * (cell + pad_x)
        y = top + row * (cell + pad_y) + 26
        top_tok = int(np.argmax(probs[i][ref]))
        d.text((x, y - 26),
               f"pass {passes[i]}   loss {losses[i]:.3f}\n"
               f"after {label(chars[ref])!r} \u2192 {label(chars[top_tok])!r}"
               f"  p={probs[i][ref, top_tok]:.2f}",
               font=f_cap, fill="black", spacing=2)
        img.paste(heatmap(probs[i], VIRIDIS, 0.0, float(probs.max()), size=cell), (x, y))
        d.rectangle([x - 1, y - 1, x + cell, y + cell], outline="black")
    img.save(SHEET)
    print(f"contact sheet -> {SHEET}")


# ---------------------------------------------------------------------------
if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "all"
    if mode in ("record", "all"):
        record()
    if mode in ("render", "all"):
        render()
    if mode in ("encode", "all"):
        encode()
    if mode in ("sheet", "all"):
        sheet()
    if mode not in ("record", "render", "encode", "sheet", "all"):
        sys.exit(f"unknown mode {mode!r}: use record, render, encode, sheet or all")
