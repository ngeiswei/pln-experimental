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
    python3 viz_bigram.py bigram    # run bigram.py -> viz/bigram_py_losses.json
    python3 viz_bigram.py compare   # npz + bigram -> viz/loss_comparison.png
    python3 viz_bigram.py all       # record + render + encode + sheet + compare

The `compare` stage plots the training loss of the PLN experiment against
the one of bigram.py of ngeiswei/training-local-llm (the original model),
whose losses are cached in viz/bigram_py_losses.json so that re-rendering
does not need PyTorch.  The two curves use the same loss (mean negative
log-likelihood per character) but different training runs, see the note on
the plot.

The experiment itself stays in MeTTa; this script only records its
numbers and draws them.  Requirements: numpy, Pillow and ffmpeg (for
encoding).  Set PETTA_RUN to the PeTTa launcher if it is not at the
default location.
"""

import json
import math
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
COMPARISON = os.path.join(OUT_DIR, "loss_comparison.png")
BIGRAM_JSON = os.path.join(OUT_DIR, "bigram_py_losses.json")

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
# comparison with bigram.py of ngeiswei/training-local-llm
# ---------------------------------------------------------------------------
BIGRAM_DIRS = [
    os.environ.get("TRAINING_LOCAL_LLM"),
    os.path.join(HERE, "training-local-llm"),
    os.path.expanduser("~/Work/ngeiswei/training-local-llm"),
]
BIGRAM_STEP_RE = re.compile(
    r"^step\s+(\d+)\s*\|\s*train\s+([\d.]+)\s*\|\s*val\s+([\d.]+)$"
)
BIGRAM_TEXT_RE = re.compile(r"^text length:\s*(\d+)$")
BIGRAM_VOCAB_RE = re.compile(r"^vocab size:\s*(\d+)$")


def bigram_py():
    """The bigram.py of ngeiswei/training-local-llm."""
    for directory in BIGRAM_DIRS:
        if directory and os.path.exists(os.path.join(directory, "bigram.py")):
            return os.path.join(directory, "bigram.py")
    sys.exit(
        "error: bigram.py not found: initialise the submodule with\n"
        "  git submodule update --init experimental/bigram/training-local-llm\n"
        "or set TRAINING_LOCAL_LLM to a clone of training-local-llm"
    )


def torch_python(script):
    """An interpreter that can import torch, to run bigram.py."""
    candidates = [os.environ.get("TRAINING_LOCAL_LLM_PYTHON")]
    candidates += [
        os.path.join(directory, ".venv", "bin", "python")
        for directory in BIGRAM_DIRS
        if directory
    ]
    candidates += ["python3"]
    for exe in candidates:
        if not exe or not shutil.which(exe):
            continue
        try:
            ok = subprocess.run(
                [exe, "-c", "import torch"], capture_output=True
            ).returncode == 0
        except OSError:
            ok = False
        if ok:
            return exe
    return None


def run_bigram_py():
    """Run bigram.py and return the losses it reports."""
    script = bigram_py()
    exe = torch_python(script)
    if exe is None:
        sys.exit(
            "error: cannot import torch, so bigram.py cannot be run; set\n"
            "TRAINING_LOCAL_LLM_PYTHON to an interpreter that has PyTorch\n"
            "(or keep the recorded viz/bigram_py_losses.json)"
        )
    # run it next to the experiment's data/tinyshakespeare.txt when there
    # is one, so that it reuses the dataset instead of downloading a copy
    data = os.path.join(HERE, "data", "tinyshakespeare.txt")
    cwd = HERE if os.path.exists(data) else os.path.dirname(script)
    # bigram.py only reports its loss every 500 steps, which is too coarse
    # next to one point per PLN pass; patch that interval to every step.
    # The training loop, the seed and the data are untouched, but note that
    # the extra evaluations consume the RNG, so the trajectory differs a
    # little from an unpatched run.
    wrapper = (
        "import sys\n"
        f"path = {script!r}\n"
        "src = open(path).read()\n"
        "old, new = 'if step % 500 == 0:', 'if True:'\n"
        "if src.count(old) != 1:\n"
        "    sys.exit('cannot patch the loss reporting interval of ' + path)\n"
        "src = src.replace(old, new, 1)\n"
        "sys.argv = [path]\n"
        "exec(compile(src, path, 'exec'), {'__name__': '__main__',\n"
        "                                  '__file__': path})\n"
    )
    print(f"$ {exe} {script}   (in {cwd}, loss reported every step)")
    proc = subprocess.run(
        [exe, "-c", wrapper],
        cwd=cwd,
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        sys.exit(f"error: bigram.py failed\n{proc.stderr[-2000:]}")
    out = {"steps": [], "train": [], "val": [], "text_length": None,
           "vocab_size": None}
    for line in proc.stdout.splitlines():
        line = line.strip()
        m = BIGRAM_STEP_RE.match(line)
        if m:
            out["steps"].append(int(m.group(1)))
            out["train"].append(float(m.group(2)))
            out["val"].append(float(m.group(3)))
            continue
        m = BIGRAM_TEXT_RE.match(line)
        if m:
            out["text_length"] = int(m.group(1))
        m = BIGRAM_VOCAB_RE.match(line)
        if m:
            out["vocab_size"] = int(m.group(1))
    if not out["steps"]:
        sys.exit("error: could not parse the losses printed by bigram.py")
    return out


def save_bigram_losses(losses):
    os.makedirs(OUT_DIR, exist_ok=True)
    with open(BIGRAM_JSON, "w") as fh:
        json.dump(losses, fh, indent=1)
        fh.write("\n")
    print(f"bigram.py losses -> {BIGRAM_JSON}")


def bigram():
    """Run bigram.py and cache the losses it reports."""
    losses = run_bigram_py()
    save_bigram_losses(losses)
    for k in range(0, len(losses["steps"]), 500):
        print(f"step {losses['steps'][k]:4d} | train {losses['train'][k]:.4f} | "
              f"val {losses['val'][k]:.4f}")
    print(f"step {losses['steps'][-1]:4d} | train {losses['train'][-1]:.4f} | "
          f"val {losses['val'][-1]:.4f}")


def load_bigram_losses():
    """The cached losses of bigram.py, running it once if need be."""
    if os.path.exists(BIGRAM_JSON):
        with open(BIGRAM_JSON) as fh:
            return json.load(fh)
    losses = run_bigram_py()
    save_bigram_losses(losses)
    return losses


# ---------------------------------------------------------------------------
# drawing helpers for the comparison plot
# ---------------------------------------------------------------------------
def nice_ticks(lo, hi, n=6):
    """Round tick values covering [lo, hi], and their step."""
    raw = (hi - lo) / n
    magnitude = 10.0 ** math.floor(math.log10(raw))
    step = next(m * magnitude for m in (1, 2, 2.5, 5, 10) if raw <= m * magnitude)
    ticks, v = [], math.ceil(lo / step) * step
    while v <= hi + step * 1e-9:
        ticks.append(round(v, 10))
        v += step
    return ticks, step


def dashed_path(d, points, fill, width, dash, gap):
    """Dash a polyline, continuing the pattern across its whole length."""
    draw, left = True, dash
    for (x0, y0), (x1, y1) in zip(points[:-1], points[1:]):
        length = math.hypot(x1 - x0, y1 - y0)
        if length == 0:
            continue
        ux, uy = (x1 - x0) / length, (y1 - y0) / length
        t = 0.0
        while t < length:
            step = min(left, length - t)
            if draw:
                d.line(
                    [(x0 + ux * t, y0 + uy * t),
                     (x0 + ux * (t + step), y0 + uy * (t + step))],
                    fill=fill, width=width,
                )
            t += step
            left -= step
            if left <= 1e-9:
                draw = not draw
                left = dash if draw else gap


def dashed_line(d, p0, p1, fill, width, dash, gap):
    """A dashed segment from p0 to p1."""
    dashed_path(d, [p0, p1], fill, width, dash, gap)


def vertical_text(img, center, text, f, fill):
    """Draw text rotated by 90 degrees, centred on a point."""
    bbox = f.getbbox(text)
    w, h = bbox[2] + 10, bbox[3] + 10
    tmp = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(tmp).text((5, 5), text, font=f, fill=fill)
    tmp = tmp.rotate(90, expand=True)
    img.paste(
        tmp,
        (int(center[0] - tmp.width / 2), int(center[1] - tmp.height / 2)),
        tmp,
    )


PLN_COLOUR = (31, 119, 180)
TRAIN_COLOUR = (214, 101, 10)
VAL_COLOUR = (240, 168, 104)
GRID_COLOUR = (222, 222, 222)
TEXT_COLOUR = (34, 34, 34)
NOTE_COLOUR = (110, 110, 110)


def comparison():
    """Plot the training loss of the PLN experiment and of bigram.py."""
    params, passes, losses, chars, tokens = load_history()
    bg = load_bigram_losses()
    # one bigram.py step is drawn at the same abscissa as one PLN pass:
    # the units are not equal amounts of work, but they align 1:1, and both
    # curves are cut at the last PLN pass
    p_x = passes.astype(float)
    x_max = float(p_x[-1])
    steps = np.array(bg["steps"], dtype=float)
    keep = steps <= x_max
    s_x = steps[keep]
    train = np.array(bg["train"], dtype=float)[keep]
    val = np.array(bg["val"], dtype=float)[keep]
    bg_steps = np.array(bg["steps"], dtype=int)
    bg_train = np.array(bg["train"], dtype=float)
    bg_val = np.array(bg["val"], dtype=float)
    # the last checkpoint bigram.py would have reported on its own
    checkpoints = np.flatnonzero(bg_steps % 500 == 0)
    ref = int(checkpoints[-1]) if len(checkpoints) else len(bg_steps) - 1

    every = np.concatenate([losses, train, val])
    lo, hi = float(every.min()), float(every.max())
    pad = 0.05 * (hi - lo)
    ylo, yhi = lo - pad, hi + pad

    scale = 2                      # supersampling, for smooth curves
    W, H = 1120, 690
    L, R, T, B = 96, 52, 124, 104  # margins
    plot_w, plot_h = W - R - L, H - B - T

    img = Image.new("RGB", (W * scale, H * scale), "white")
    d = ImageDraw.Draw(img)
    px = lambda x, y: (x * scale, y * scale)          # noqa: E731
    lw = lambda w: max(1, int(round(w * scale)))      # noqa: E731
    f = lambda size: font(int(round(size * scale)))   # noqa: E731

    def X(units):
        return L + float(units) / x_max * plot_w

    def Y(value):
        return T + (yhi - float(value)) / (yhi - ylo) * plot_h

    # y grid and labels
    y_ticks, _ = nice_ticks(ylo, yhi, 6)
    for v in y_ticks:
        y = Y(v)
        d.line([px(L, y), px(W - R, y)], fill=GRID_COLOUR, width=lw(1))
        d.text(px(L - 8, y), f"{v:.2f}", font=f(11), fill=NOTE_COLOUR, anchor="rm")

    # x grid, ticks and labels, shared by both runs
    x_ticks, _ = nice_ticks(0.0, x_max, 8)
    for units in x_ticks:
        x = X(units)
        d.line([px(x, T), px(x, T + plot_h)], fill=GRID_COLOUR, width=lw(1))
        d.line([px(x, T + plot_h), px(x, T + plot_h + 6)], fill=TEXT_COLOUR,
               width=lw(1))
        d.text(px(x, T + plot_h + 10), f"{int(units)}", font=f(11),
               fill=NOTE_COLOUR, anchor="ma")

    # the two axes and their title
    d.line([px(L, T), px(L, T + plot_h)], fill=TEXT_COLOUR, width=lw(1.5))
    d.line([px(L, T + plot_h), px(W - R, T + plot_h)], fill=TEXT_COLOUR,
           width=lw(1.5))
    d.text(px(L + plot_w / 2, T + plot_h + 44),
           "bigram.py step  =  PLN training pass", font=f(13),
           fill=TEXT_COLOUR, anchor="ma")
    vertical_text(img, px(L - 62, T + plot_h / 2), "loss (nats / character)",
                  f(13), TEXT_COLOUR)

    # the curves
    d.line([px(X(x), Y(y)) for x, y in zip(p_x, losses)],
           fill=PLN_COLOUR, width=lw(3))
    d.line([px(X(x), Y(y)) for x, y in zip(s_x, train)],
           fill=TRAIN_COLOUR, width=lw(2.5))
    dashed_path(d, [px(X(x), Y(y)) for x, y in zip(s_x, val)],
                VAL_COLOUR, lw(1.5), 6 * scale, 5 * scale)

    # the last point of each curve
    for x, y, colour in ((p_x[-1], losses[-1], PLN_COLOUR),
                         (s_x[-1], train[-1], TRAIN_COLOUR)):
        cx, cy = px(X(x), Y(y))
        r = 4 * scale
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=colour)

    # title, context and the note on the units
    d.text(px(L - 62, 22),
           "Train loss: PLN inductive bigram vs bigram.py",
           font=f(17), fill=TEXT_COLOUR)
    vocab_p = len(chars)
    bg_vocab = bg.get("vocab_size")
    bg_text = bg.get("text_length")
    d.text(px(L - 62, 50),
           f"PLN:  {(passes[-1] - passes[0])} passes over "
           f"{len(str(tokens)):,} characters, {vocab_p} character vocabulary "
           f"- exact loss of the training text",
           font=f(11.5), fill=NOTE_COLOUR)
    d.text(px(L - 62, 68),
           f"bigram.py:  {len(bg_steps)} AdamW steps of 256 sampled bigrams "
           f"over {bg_text:,} characters, {bg_vocab} character vocabulary"
           if bg_text and bg_vocab else
           f"bigram.py:  {len(bg_steps)} AdamW steps of 256 sampled bigrams",
           font=f(11.5), fill=NOTE_COLOUR)
    tail = min(100, len(bg_train))
    d.text(px(L - 62, 86),
           f"Both curves stop at pass {passes[-1]} (one bigram.py step = one "
           f"PLN pass); bigram.py goes on to {bg_train[-tail:].mean():.3f} "
           f"train / {bg_val[-tail:].mean():.3f} val, averaged over its last "
           f"{tail} of {len(bg_steps)} steps.",
           font=f(11.5), fill=TEXT_COLOUR)

    # legend, in the empty upper right corner
    entries = [
        (PLN_COLOUR, "solid", f"PLN, pass {int(p_x[-1])}: {losses[-1]:.3f}"),
        (TRAIN_COLOUR, "solid",
         f"bigram.py train, step {int(s_x[-1])}: {train[-1]:.3f}"),
        (VAL_COLOUR, "dash",
         f"bigram.py val, step {int(s_x[-1])}: {val[-1]:.3f}"),
    ]
    lx, ly = L + 0.55 * plot_w, T + 16
    box_w, box_h = 330, 20 * len(entries) + 16
    d.rectangle([px(lx, ly), px(lx + box_w, ly + box_h)], fill="white",
                outline=GRID_COLOUR, width=lw(1))
    for k, (colour, style, text) in enumerate(entries):
        y = ly + 10 + 20 * k + 6
        x0, x1 = lx + 12, lx + 52
        if style == "dash":
            dashed_line(d, px(x0, y), px(x1, y), colour, lw(2), 6 * scale, 5 * scale)
        else:
            d.line([px(x0, y), px(x1, y)], fill=colour, width=lw(3))
        if style == "dots":
            cx, cy = px((x0 + x1) / 2, y)
            r = 4 * scale
            d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=colour)
        d.text(px(x1 + 12, y), text, font=f(12), fill=TEXT_COLOUR, anchor="lm")

    img = img.resize((W, H), Image.LANCZOS)
    img.save(COMPARISON)
    print(f"comparison -> {COMPARISON}")
    print(f"PLN:       {losses[0]:.4f} (pass {passes[0]}) -> {losses[-1]:.4f} "
          f"(pass {passes[-1]}), {vocab_p} characters")
    print(f"bigram.py: {train[0]:.4f} -> {train[-1]:.4f} (train), "
          f"{val[-1]:.4f} (val) at step {int(s_x[-1])}"
          + (f", {bg_vocab} characters" if bg_vocab else ""))
    print(f"           {bg_train[ref]:.4f} (train), {bg_val[ref]:.4f} (val) "
          f"at step {bg_steps[ref]}")
    print(f"           {bg_train[-tail:].mean():.4f} (train), "
          f"{bg_val[-tail:].mean():.4f} (val) averaged over the last {tail} "
          f"of {len(bg_steps)} steps")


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
    if mode == "bigram":
        bigram()
    if mode in ("compare", "all"):
        comparison()
    if mode not in ("record", "render", "encode", "sheet", "bigram", "compare",
                    "all"):
        sys.exit(
            f"unknown mode {mode!r}: use record, render, encode, sheet, bigram,"
            " compare or all"
        )
