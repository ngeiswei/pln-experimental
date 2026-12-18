# Bigram Learning in PLN

Reproduce the bigram experiment of
[bigram.py](https://github.com/ngeiswei/training-local-llm/blob/main/bigram.py)
with PLN inductive reasoning, and watch the learned table form.

![bigram table over training](viz/contact_sheet.png)

Each row of the table is `P(next | prev)`: the bigram distribution of
the character that follows a given character.  It starts uniform (the
prior) and grows structure over training passes.

## Files

- `bigram.metta` — the PLN machinery: evidential order (`ev<`),
  Dirichlet update, the backward chainer (bigram induction, deduction
  and sampling rules).  The recursive rules come before the base case
  so that the first result of a query, and therefore training with
  `once`, is a genuine induction step.
- `bigram-tiny-shakespeare.metta` — the experiment itself:
  character level tokenizer, Dirichlet priors, training passes,
  deductive rules and sampling.  Its hyperparameters are at the top.
- `test-bigram.metta` — unit tests of `bigram.metta` (evidential order,
  Dirichlet update, training, deduction, lead elimination, sampling).
- `test-bigram-tiny-shakespeare.metta` — run the experiment and print
  the learned table, a sample and the knowledge base.
- `viz-bigram-tiny-shakespeare.metta` and `viz_bigram.py` — record the
  table after each training pass and render the video and contact sheet.
- `updateDir.pl`, `sample.pl`, `matchRel.pl`, `loadText.pl` — Prolog
  helpers: relational Dirichlet update, seeded sampling, relational
  matching (so a rule conclusion containing a clpfd expression can be
  matched), and loading/downloading the dataset.
- `training-local-llm` — git submodule with the original
  [`bigram.py`](https://github.com/ngeiswei/training-local-llm), used
  for the loss comparison below (`git submodule update --init`).

## Usage

Run the experiment (about 7 minutes at the default hyperparameters,
most of it training and printing the knowledge base of about a hundred
thousand atoms; see [Text size](#text-size) for other sizes):

```sh
~/Work/TrueAGI/PeTTa/run.sh test-bigram-tiny-shakespeare.metta
```

It prints the text length and vocabulary, the learned bigram table (the
successor counts of each character), a sample of generated text, and the
knowledge base.

Run the unit tests:

```sh
~/Work/TrueAGI/PeTTa/run.sh test-bigram.metta
```

## The experiment

As in `bigram.py`, the model is a bigram: one distribution over the next
character for each character.  Here the distributions are Dirichlets,
and learning is inductive rather than gradient based.

- The text is a prefix of Tiny Shakespeare
  ([dataset](https://github.com/karpathy/char-rnn/blob/master/data/tinyshakespeare/input.txt)),
  downloaded to `data/tinyshakespeare.txt` on first use; the tokens are
  the characters and the vocabulary is the sorted set of characters.
- Each bigram rule starts from a uniform Dirichlet prior
  `(: p (≞ (→ (fibre c tk) (lead 1 tk)) (Dirichlet Token (1 … 1))))`.
- A training *pass* over the vocabulary replaces each bigram rule by the
  result of one inductive query within the budget
  `(training-budget-size)`/`(training-budget-depth)` (4 and 2 by default,
  i.e. one round of induction and revision), which accumulates evidence
  in the Dirichlet parameters of the rule.
- By default only the first result of that query is used
  (`(training-search-all) False`), which relies on the backward chainer
  trying its recursive rules before its base case; setting
  `(training-search-all) True` instead searches all results and keeps
  the one with the highest total concentration (`maxargTotalCount`).
- Deduction (`d2f`, `sdd`, `lei`) derives the distribution of the next
  character at a given position; sampling (`smp`) draws from it, seeded
  by the world seed so that runs are reproducible.
- Generation needs only the induced rules, the deductive rules and the
  datum at the current position, not the training text, so it happens in
  a separate small space `&gen`, built once by `(prepare-generation)`.
  At 100000 characters the backward chainer then searches 127 atoms
  instead of 100126, and generation takes milliseconds per character
  instead of tens of seconds.

## Text size

`(training-text-size)` trades time for quality.  The same 200 passes on
three prefixes of Tiny Shakespeare:

| text size | vocabulary | uniform loss (`log V`) | loss at pass 200 | empirical bigram entropy | training time |
|---|---|---|---|---|---|
| 10 000 | 57 | 4.043 | 2.564 | 2.313 | 2 min |
| 100 000 | 61 | 4.111 | 2.599 | 2.370 | 7 min |
| 1 000 000 | 65 | 4.174 | 2.761 | 2.452 | 38 min |

The loss is the mean negative log-likelihood of the prefix under the
learned table, so it is only comparable within a row; the empirical
bigram entropy is the same measure for the maximum likelihood table of
that prefix, i.e. the best a bigram model can do there.

A pass adds at most one observation per rule, so the evidence per rule
is bounded by the number of passes; against a prior of `V` pseudocounts
that keeps the posterior predictive smoother than the maximum likelihood
table, which is why each run stays a couple of tenths of a nat above its
own optimum.  Measured at pass 200, the median rule carries the full 200
observations in the 100000 run, about 190 on average in the 1M run and
about 90 in the 10000 run (some queries find no answer within the
budget, so not every pass contributes).  The 1M run is the *worst* of the three
because its wider vocabulary spreads those observations over many more
distinct successors.  More passes, not more text, is what narrows the
gap.

The 1M run is at the scale `bigram.py` trains on (1.1M characters), and
its visualisation is committed too: `viz/table_1M.gif`,
`viz/table_1M.mp4` and `viz/loss_comparison_1M.png`.

Fifty characters sampled after 200 passes, seeded and starting at the
prompt (`(sample-size)` 50):

- 10 000: `"\nYe denude funthatmefofxCitj\nWDIcau hit gF; bm\nTCo "`
- 100 000: `"\nFTurer h, Maruo y-\nOR&UFirouit b as uPe e ClTIosQp"`
- 1 000 000: `"\nF, mwENIUS:\n-t CORCoYorize\nFor nd cout&l plv,\nFist"`

## Differences with `bigram.py`

- `bigram.py` trains on the whole file (about 1.1M characters); the
  backward chainer is slower, so a prefix is used by default (100000
  characters, about 7 minutes with 200 passes).  The 1M prefix, i.e. the
  scale of `bigram.py`, takes under 40 minutes, so the price is time
  rather than text; see [Text size](#text-size).  (`bigram.py` prints
  its first 200 characters with `repr(text[:200])`.)
- `bigram.py` trains with 3000 gradient descent steps; here a training
  pass plays the role of an optimization step, and each pass adds about
  one observation per rule, so more passes keep improving the model (the
  loss is still decreasing after the default 200 passes).
- `bigram.py` samples from the softmax of the embedding table; here the
  samples are drawn from the learned Dirichlet distributions.
- The train/validation cross-entropy loss printed by `bigram.py` and the
  loss of the PLN table over its training passes are compared in the
  plot below.

## Visualisation

```sh
python3 viz_bigram.py all
```

records the table after each training pass (one frame per pass) and
produces

- `viz/table.mp4` — the animation (one frame per pass, about 5 seconds);
- `viz/table.gif` — the same, as a looping GIF (shown below);
- `viz/contact_sheet.png` — twelve moments in one image (the picture at
  the top of this file);
- `viz/table_history.npz` and `viz/frames/` — the recorded snapshots and
  the rendered frames.

In the animation, the learned table is on the left (Dirichlet
parameters) and the induced `P(next | prev)` on the right, with the
training loss and the most confident prediction in the title.  The
contact sheet shows the probability tables of twelve moments.

![animated bigram table over training](viz/table.gif)

The 1M run, with its 65 character table:

![animated bigram table over training, 1M characters](viz/table_1M.gif)

The stages are separate so the video can be re-rendered without
retraining: `record`, `render`, `encode`, `sheet`, `bigram`, `compare`
(or `all`).  The `viz/` directory is generated; commit
`viz/contact_sheet.png`, `viz/table.gif`, `viz/table_1M.gif`,
`viz/loss_comparison.png`, `viz/loss_comparison_1M.png` and
`viz/bigram_py_losses.json` (and optionally `table.mp4` and
`table_1M.mp4`) for the pictures above to show up on GitHub, and so that
`compare` can be re-rendered without PyTorch.

The committed recording is the default 100000 character run.  The 1M
artifacts were recorded the same way, with `(training-text-size)` set to
1000000, and kept under a `_1M` suffix: `viz/table_1M.gif`,
`viz/table_1M.mp4` and `viz/loss_comparison_1M.png`.  (Their `.npz`
recording is not committed; regenerating it takes the 40 minute run.)

Requirements: `numpy` and `Pillow` (matplotlib is not needed), and
`ffmpeg` for `encode`.  Set `PETTA_RUN` if PeTTa is not at its default
location (`~/Work/TrueAGI/PeTTa/run.sh`).

The loss shown is the mean negative log-likelihood of the training text
under each pass's table (there is no train/validation split).  With the
recorded hyperparameters (100000 characters, 200 passes, a 61 character
vocabulary) it goes from 4.111 (uniform, `log 61`) to 2.599 after 200
passes; at 1M characters (65 character vocabulary) it goes from 4.174 to
2.761, see [Text size](#text-size).

## Comparison with `bigram.py`

```sh
git submodule update --init experimental/bigram/training-local-llm
python3 viz_bigram.py bigram         # run bigram.py, record its losses
python3 viz_bigram.py compare        # draw viz/loss_comparison.png
```

`bigram` needs a Python that can import PyTorch; the script tries
`TRAINING_LOCAL_LLM_PYTHON`, then a `.venv/bin/python` in the clone,
then `python3`.  The loss bigram.py reports at every step (train and
validation) is cached in `viz/bigram_py_losses.json`, so `compare` and
`all` do not need PyTorch; delete that file to record it again (it takes
about a minute).

![PLN and bigram.py training loss](viz/loss_comparison.png)

The same comparison for the 1M prefix, from the recording of that run:

![PLN and bigram.py training loss, 1M characters](viz/loss_comparison_1M.png)

(`compare` reads whichever PLN recording is in `viz/table_history.npz`.)

Both curves are the mean negative log-likelihood per character.  The
runs differ (see the differences above) and a pass is not a gradient
step, but the abscissa aligns one bigram.py step with one PLN pass, and
both curves stop at the last PLN pass, so that they can be read side by
side.  `bigram.py` reports its loss every 500 steps; `viz_bigram.py`
patches that reporting interval, to one step, so that its curve has the
same granularity as the PLN one (the training loop, seed and data are
untouched, but the extra evaluations consume the RNG, so its trajectory
differs slightly from an unpatched run).  The plot shows:

- `bigram.py` starts from its random initialisation: `nn.Embedding`
  draws its table from `N(0, 1)`, so at step 0 the next-character
  probabilities are noise.  By convexity of `-log`, a random
  distribution is worse than the uniform one on average: its expected
  cross-entropy here is about 4.67 nats, against `log 65 = 4.174` for a
  uniform guess, and the script's first estimate reports 4.722.  It
  takes 48 steps to cross the uniform level, and the 200 units shown
  here take it to 3.132.  It then plateaus at about 2.46 (train) and
  2.49 (validation), ending its 3000 steps at 2.427 / 2.464, or
  2.461 / 2.485 averaged over the last 100 steps (a per-step estimate
  jitters by ±0.015).  The empirical bigram entropy of its text is
  2.453, so it is close to the optimum of its model.
- The PLN loss starts at the uniform prior (4.111, `log 61`) and is
  still decreasing after 200 passes (2.599).  It stays above the
  empirical bigram entropy of its own text (2.370) because each rule has
  usually accumulated about 200 observations (one per pass) against a
  uniform prior of 61 pseudocounts: the posterior predictive stays
  smoother than the maximum likelihood table, and more passes keep
  sharpening it.  With the 1M prefix and the same 200 passes the curve
  is above bigram.py's over the whole range (2.761 at pass 200, starting
  at `log 65 = 4.174`), for the same reason: the observations per rule,
  not the characters, are what its table is missing.

The difference is therefore mostly the amount of evidence per rule
rather than the model or the text: both are bigram tables, one learned
by gradient descent on 1.1M characters, the other by induction on a
100000 character prefix (or 1M at the same 200 passes, still 2.761
against 2.461 because bigram.py's 3000 steps see 768000 bigram examples
where 200 passes add 200 observations per rule).

## Hyperparameters

In `bigram-tiny-shakespeare.metta`:

- `(training-text-size)` — number of characters of Tiny Shakespeare used
  (100000 by default);
- `(training-budget-size)` / `(training-budget-depth)` — budget of the
  training queries (4 and 2 by default, i.e. one round of induction and
  revision);
- `(training-passes)` — number of training passes (200 by default);
- `(training-search-all)` — `False` (default) uses only the first result
  of each training query; `True` searches all of them and keeps the most
  concentrated one;
- `(sample-size)` — number of generated characters (50 by default).

In `viz-bigram-tiny-shakespeare.metta`:

- `(record-passes)` — number of training passes recorded, one frame per
  pass.  It defaults to the experiment's `(training-passes)`, so the
  video covers passes 0 to `(training-passes)`; override it there to
  record more passes than the experiment trains by default.
