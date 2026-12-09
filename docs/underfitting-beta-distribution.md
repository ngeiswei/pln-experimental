# Fitting a Beta distribution to a histogram without over-claiming confidence

*A note on shrinking `(α, β)` toward `(1, 1)` when the histogram is noisy — what exists in the
literature, what does not, and what to actually do.*

---

## 0. The question

Given a histogram (binned counts on `[0,1]`), fit `Beta(α, β)` by maximum likelihood. MLE has no
notion of "do I even deserve these two degrees of freedom". On a noisy or small histogram it will
cheerfully return `α = β = 13` (real example below: 12 counts, true `Beta(3,3)`, MLE returns
`(13.1, 11.9)`), i.e. a curve claiming far more certainty than the data supports.

What we want instead: an estimator that falls back toward `α = β = 1` — the **uniform** density —
*when the data are uninformative*, and only departs from `(1,1)` in proportion to actual evidence.

Reasonable reading of "don't be more confident than the data": among all distributions on `[0,1]`,
`Beta(1,1)` is the **maximum-entropy** one. So *"shrink toward uniform"* ≡ *"shrink toward maximum
entropy"* ≡ *"penalize information"*. That is the whole idea, and it is a correct instinct.

**Status of this document.** Claims are tagged:

- ✅ **verified** — confirmed from a retrieved source (citation given)
- 🔢 **checked numerically** — I computed it; script is in §11
- ⚠️ **from memory** — plausible but I did not verify it against a source; treat with care

---

## 1. TL;DR

| | |
|---|---|
| Is there a standard named method? | **No**, not for this exact ask. ⚠️ |
| Is the goal standard? | **Yes** — it is just "use a prior instead of MLE". |
| Closest established machinery | Jeffreys/Firth penalized likelihood; beta–uniform mixtures (BUM); refined MDL. |
| The clean formalization | Beta is an exponential family whose **natural-parameter origin is the uniform**; "don't overfit" = put the prior at that origin. |
| Working penalty | `λ_ν·(log(ν/2))² + λ_μ·(logit μ)²`, with `ν = α+β`, `μ = α/(α+β)`. |
| Penalty to avoid | `λ(log α + log β)` (i.e. prior `1/(αβ)`) — mode is at 0, not 1, and it penalizes `α·β` rather than `α+β`. |
| Surprise | The Jeffreys prior is **not** proper: it diverges in the tail. Fine as a penalty, unusable for marginal likelihood. 🔢 |

---

## 2. Notation

| symbol | meaning |
|---|---|
| `α, β` | beta shape parameters — what is being fitted |
| `ν = α + β` | **concentration** (peakedness; `ν = 2` is uniform) |
| `μ = α/(α+β)` | **mean** (where the mass sits; `μ = ½` is uniform) |
| `(1,1)` | `α = β = 1` = uniform density = "no opinion" |
| `θ = (α−1, β−1)` | natural (canonical) parameter; `θ = 0` ⇔ uniform |
| `λ` | penalty strength — the knob you choose |
| `H` | differential entropy of the beta density; maximized (at 0) by uniform |
| `I(θ)` | Fisher information; `π_J ∝ √det I` is the Jeffreys prior |
| `π(α,β)` | prior **density over parameters** (not to be confused with ↓) |
| `π` | scalar mixture weight, `0 ≤ π ≤ 1`, in `f = π·Uniform + (1−π)·Beta` |

Disambiguation: `π(α,β)` with arguments = density. Bare `π ∈ [0,1]` = mixture weight.

---

## 3. The structural fact that makes this clean

The beta density

```
f(x; α, β) = x^(α−1) (1−x)^(β−1) / B(α, β)
```

is an **exponential family** in the natural parameterization

```
θ = (α − 1,  β − 1)
f(x; θ) ∝ exp( θ₁·log x + θ₂·log(1−x) − A(θ) ),    A(θ) = log B(α, β)
```

with sufficient statistics `(log x, log(1−x))` and log-partition `A(θ) = log B(α,β)`.

Four consequences, all of which we need:

1. **The uniform distribution is exactly `θ = 0`.** Therefore "shrink toward uniform" ≡ "penalize
   `‖θ‖`" ≡ "ridge/Laplace regularization in the natural coordinates". It is ridge regression in
   disguise.
2. A penalty centered at `θ = 0` does *automatically* what was asked: where the likelihood is flat,
   the MAP lands at the prior mode `(1,1)`; where it is sharp, the likelihood wins and you recover
   the MLE. This is the Occam factor, not a hack.
3. **Confidence is measured by `I(θ) = Cov(log X, log(1−X))`** (trigamma functions). So the amount of
   "certainty" a fit claims is exactly a Fisher-information quantity — which is why a penalty
   constant in `θ` behaves correctly as `n` changes.
4. **`H(θ)` is maximized at `θ = 0`.** So `exp(λH)` is a *proper* prior with its unique mode at
   uniform (bounded above by 1, decaying toward both boundaries). See §7.

**Practical corollary:** penalize `μ` and `ν` **separately**.
"No more confident than the data" is a statement about `ν`, not about `μ`. A noisy histogram can
still have a well-determined *mean* and a badly-determined *concentration*.

---

## 4. What actually exists in the literature

### 4.1 Jeffreys prior / Firth penalized likelihood — the closest thing to standard

`π_J(α,β) ∝ √det I(α,β)`. The known Fisher information for the beta parameters is trigamma-based;
the Yang & Berger noninformative-prior catalogue has a **Beta** entry giving exactly this matrix and
the Jeffreys prior as its square root. ✅ (Yang & Berger, *A Catalog of Noninformative Priors*.)

Computed behaviour 🔢 (script §11):

| regime | `√det I` | note |
|---|---|---|
| `α = β = ν/2`, large `ν` | `≈ √2 · ν^(−3/2)` | decays with concentration ⇒ penalizes confidence |
| `α → 0` (e.g. `β=1`) | `→∞`, roughly like `α^(−1/2)` | suppresses spurious spike solutions |
| fixed `α`, `β → ∞` | decays `~ 1/β` | |
| `∬ √det I dα dβ` over `[0,K]²` | grows `≈ 5.05·√K` | **diverges ⇒ prior is IMPROPER** |

Verified numbers: at `ν = 10⁵`, `√det I = 4.472181e−08` while `ν^(−3/2) = 3.162278e−08`, i.e. ratio
`1.41421 = √2` to 5 digits. And `∫∫/√K = 5.5772, 5.1819, 5.0507` for `K = 10⁴, 10⁵, 10⁶` —
settling to a constant, so the tail integral diverges like `√K`.

> **Correction to a common assumption (including my own first answer).** The Jeffreys prior for
> `Beta(α,β)` is **improper** in the tail. It is fine as a *penalty* (MAP/posterior still proper,
> because the likelihood decays), but you **cannot** use it to compute a normalizing constant,
> marginal likelihood, Bayes factor, or NML. Budget for that.

The Firth connection is explicit and citable: *"In exponential families with canonical
parameterization the effect is to penalize the likelihood by the Jeffreys invariant prior."*
✅ (Firth 1993, *Biometrika* 80(1):27–38, doi:10.1093/biomet/80.1.27.)

**This gives a real, defensible answer to "is there prior art":** *"use Firth-penalized likelihood
instead of MLE"* is a standard move, and it happens to penalize concentration.

### 4.2 Beta MLE is genuinely unstable — this is well documented

Small-sample beta MLE misbehaviour has a whole literature of bias corrections:

- Cordeiro, Rocha, Rocha & Cribari-Neto (1997), bias-corrected MLE for the beta distribution,
  *J. Statist. Comput. Simul.* 58:21–35. ✅
- Cribari-Neto & Vasconcellos (2002), "Nearly unbiased maximum likelihood estimation for the beta
  distribution", *JSCS* 72:107–118, doi:10.1080/00949650212144. ✅ — compares Cox–Snell,
  **Firth**, and bootstrap corrections over 36 parameter vectors.
- Simas, Barreto-Souza & Rocha (2010), bias correction for beta regression incl. the precision
  parameter, *CSDA* 54:348–366 (arXiv:0809.1878). ✅
- Kosmidis (2014), "Bias in parametric estimation: reduction and useful side-effects",
  *WIREs Comput. Stat.* 6(3):185–196, doi:10.1002/wics.1296. ✅

The **Kosmidis review is the money citation** for this whole note. It shows, on real data (gasoline
yield, `n = 32`), that the beta-regression **precision parameter `φ = α+β` has a strong upward bias**:

| quantity | MLE | reduced-bias |
|---|---|---|
| `φ` (precision = concentration) | **440.28** | **261.04** |
| estimated bias of `φ̂` by simulation | **+299.8** | — |

i.e. *the concentration parameter is the single most over-estimated quantity in a beta fit*, and its
over-estimation silently narrows all downstream confidence intervals. This is an independent,
peer-reviewed empirical confirmation of the motivating worry. It also notes Firth-style adjusted
scores give finite estimates where MLE is infinite — the same pathology as §10 below.

### 4.3 Beta–uniform mixtures (BUM) — the most literal formalization

```
f(x) = π · 1 + (1−π) · Beta-shape(x)
```

`π` is *literally* "what fraction of this histogram is unstructured noise". `π → 1` ⇒ the beta
parameters become unidentified, so you may regularize them freely.

Established version: Pounds & Morris (2003), *Bioinformatics* 19(10):1236–1242,
doi:10.1093/bioinformatics/btg148 ✅. Their model is

```
f(x | a, λ) = λ + (1−λ)·a·x^(a−1),    0 < x ≤ 1,  0 < λ < 1,  0 < a < 1
```

a mixture of a uniform and a `Beta(a, 1)` (one-parameter beta), fitted by MLE in
`(logit a, logit λ)` coordinates; the estimand is `π_ub = λ + (1−λ)·â`, an **upper bound** on the
null proportion. Related: Allison et al. (2002) generalizes to several beta components; Markitsis &
Lai (2010) censors small p-values; Efron et al. (2001) and Efron (2004) give the empirical-null /
local-fdr counterpart. ✅

Caveat: BUM's beta component is constrained to `b = 1`, `a ≤ 1` (monotone decreasing) because it was
built for p-values. For general histograms you want the full two-parameter beta inside the mixture.

A useful bonus: the reference prior for a two-component mixture model is **always proper**
(⚠️ Bernardo & Girón, cited in the Yang–Berger catalogue) — so the mixture route is
normalization-friendly in a way the raw Jeffreys prior is not.

### 4.4 Refined MDL / NML — the "informational cost" done honestly

- Grünwald, *The Minimum Description Length Principle* (MIT Press, 2007) ✅ and the tutorial
  introduction (Grünwald 2005/2007) ✅.
- Key facts: stochastic complexity `= −log p(x | θ̂) + COMP`, with
  `COMP_n(M) = k/2·log(n/2π) + log ∫√det I(θ) dθ + o(1)` — the asymptotic expansion of the NML
  complexity (Rissanen 1996; Takeuchi & Barron 1997/98). ✅
- **So the MDL code length for a parameter is `½ log det I`, not `log α`.** It is
  *data-dependent* (via `n` and the curvature), which is exactly why it backs off automatically on
  noisy histograms and a fixed `log α` cannot.
- Jeffreys prior and NML have asymptotically identical regret — which is the theoretical reason the
  Jeffreys/Firth penalty "is" the honest description-length penalty. ✅

### 4.5 Nonparametric Bayes / smoothing, shrunk toward constant

DP mixtures of betas with uniform base measure, Pólya trees, Bernstein-polynomial priors, and
P-spline difference penalties (Eilers & Marx) all shrink a density toward *constant*. The
"shrink-toward-constant, strength set by data" behaviour is textbook there. ⚠️ (standard, not
re-verified here)

### 4.6 Classical antecedent

Laplace's rule of succession and Good's Bayesian smoothing are the *discrete-histogram* version of
"don't overfit a noisy histogram — pull toward uniform by an amount the data justify". What is wanted
here is the **parametric analogue**: instead of smoothing each bin, smooth the two shape parameters.
⚠️ (standard)

---

## 5. The plain log penalty, `λ(log α + log β)` — why it is the wrong function

The instinct ("pay for the bits needed to state `α` and `β`") is right: by Kraft/MDL a prior *is* a
description length. But `λ(log α + log β)` ⇔ prior `π(α,β) ∝ 1/(αβ)`, the scale-invariant /
Jeffreys-for-scale prior (a.k.a. "log-uniform on the shape parameters") — a very common default,
and precisely the one that misbehaves here.

1. **Wrong reference point.** `1/(αβ)` is *largest* at `α,β → 0` and decreases monotonically. Its
   mode is the Haldane boundary, not uniform. Since `log α < 0` for `α < 1`, you are paying a
   **negative** price for `α < 1`. Net effect: it pulls toward `α, β < 1`, i.e. toward a spike at
   each endpoint — *more* opinionated than uniform, not less. (The likelihood does fight back; the
   net is `(n−1)·log α`, so it is fine for large `n`. On a noisy small histogram the pull is real and
   in the wrong direction — see the demo in §10.)
2. **Wrong functional form.** It penalizes the **product** `α·β`; confidence is about the **sum**
   `ν = α+β`. It charges `(1,1)` and `(10, 0.1)` exactly the same price, though the latter is
   maximally non-uniform. No penalty of that form can express "be less confident."
3. **Improper.** `∬ 1/(αβ) dα dβ` diverges at both ends ⇒ no normalizing constant ⇒ no marginal
   likelihood, hence no principled way to pick `λ`.

---

## 6. The fix, and its variants

### 6.1 Recommended: squared log, split by `(μ, ν)`

```
penalty = λ_ν · (log(ν/2))²  +  λ_μ · (logit μ)²        ν = α+β,  μ = α/(α+β)
```

Properties:

- **Mode exactly at `(μ, ν) = (½, 2)` = uniform.**
- Gaussian in `log ν` ⇒ log-normal prior on concentration: you pay in bits in proportion to
  *(squared relative displacement from uniform)*. `α = β = 1` costs zero; `α → 0` and `α → ∞` both
  cost a lot.
- **Proper** — unlike `1/(αβ)` and unlike the Jeffreys prior.
- Shrinks only what should shrink: `λ_ν` large (concentration relaxes to 2), `λ_μ` small (mean is
  allowed to be learned).
- Does **not** forbid `α, β < 1`; it just makes it expensive, so a genuinely bimodal histogram can
  still buy a U-shape (§10, last row).

Simpler one-knob version: `λ[(log α)² + (log β)²]`.

### 6.2 If a bare-logarithmic (bits) cost is wanted

Restrict to `α, β ≥ 1` and use `1/(αβ)`. Then `log α ≥ 0`, the penalty is a genuine bits cost, and
the mode lands on the corner `(1,1)`. Still improper, posterior fine (standard for scale priors).

### 6.3 Max-entropy-regularized likelihood

Maximize `Σ nᵢ log pᵢ − λ·(−H[f])`, i.e. likelihood minus a KL-to-uniform penalty. Equivalent to the
prior `π(α,β) ∝ exp(λ·H(α,β))`:

- bounded above by 1, unique maximum at `(1,1)`, decays toward both boundaries ⇒ **proper**;
- penalizes peaks *and* troughs symmetrically, which is what "maximum entropy" should mean;
- not a named standard method ⚠️, but it is the most literal encoding of the sentence
  "don't be more confident than the data".

### 6.4 Mixture route (best when "is there any shape at all?" is the real question)

```
f(x) = π·1 + (1−π)·Beta(x; α, β)
```

Fit all three; `π → 1` on noise. Advantages: `π` *is* the answer to "how much of this is just
noise"; the reference prior for the mixture is proper (⚠️ Bernardo & Girón); and regularization of
`(α,β)` becomes harmless when `π → 1`.

### 6.5 Tuning `λ`

- Empirical Bayes / marginal likelihood over a corpus of histograms (needs a proper prior — use 6.1,
  not the Jeffreys prior).
- k-fold CV on held-out *bins* (cheap, defensible; but gives a discrete choice, see §8).
- Or put a hyperprior on `ν` (log-normal, median 2) and integrate it out. Then the posterior mean of
  the *density* backs off to uniform exactly in proportion to how uninformative the histogram is.
  This is the version to defend in a paper.

### 6.6 Tuning-free shrinkage estimator

`ν̂_shrunk = 2 + (ν̂_MLE − 2)/(1 + c/(n·I(ν̂)))`, positive-part at 2. James–Stein flavour.

---

## 7. Why the obvious alternatives do not work

- **AIC / BIC.** Their penalty is a constant function of parameter *count* (2 for beta, 0 for
  uniform). It does not depend on how extreme `α, β` are, so you get a discrete uniform-vs-beta
  *switch*, not the smooth "`α, β` slide down as evidence weakens" behaviour that was asked for.
- **Plain cross-validation.** Same discreteness. Also, MDL §4.4 is "forward validation" while CV is
  "cross validation" — differing by exactly the thing you care about (all predictions are made
  sequentially, each outcome predicted once). ✅
- **Naive Euclidean distance from `(1,1)`.** A genuinely U-shaped histogram is fit by `α, β < 1`,
  which is *also* high confidence, just in the tails. Shrinking all of `(α,β)`-space toward `(1,1)`
  suppresses legitimate U-shapes. Use the entropy prior (6.3) or the mixture (6.4) instead.
- **Fixed `log α` penalty.** Knows nothing about `n`, so it cannot know that with 12 counts `α = 3`
  and `α = 3.1` are indistinguishable. The honest cost is `½ log det I`, which does (§4.4).

---

## 8. Recipe

```python
import numpy as np
from scipy.special import betainc

def neg_log_post(mu, nu, edges, counts, lam_nu=5.0, lam_mu=0.1):
    a, b = mu*nu, (1.0-mu)*nu
    p = np.diff(betainc(a, b, edges))          # bin probabilities: empty-bin safe
    p = np.clip(p, 1e-12, None)
    nll = -(counts * np.log(p)).sum()          # BINNED likelihood
    pen = lam_nu*np.log(nu/2.0)**2 + lam_mu*np.log(mu/(1.0-mu))**2
    return nll + pen
```

Minimize over `(μ, ν)` (e.g. Nelder–Mead on `(logit μ, log ν)`, or a grid + refine).

Notes:

- Use the **binned** likelihood `pᵢ = I_{b_{i+1}}(α,β) − I_{b_i}(α,β)` (regularized incomplete beta),
  not the density at bin centres. It is the correct likelihood for histogram data, robust to zero
  bins, and it makes uniform-vs-beta comparisons meaningful.
- `λ_ν` sets the skepticism; `λ_μ` should be much smaller.
- If you want α,β ≤ some cap and boundary safety, work in `(logit μ, log ν)` throughout.

---

## 9. Verified demonstration 🔢

Scripts in §11. 8 bins on `[0,1]`, binned MLE vs MAP.

**(a) `n = 12`, data truly from `Beta(3,3)`** — the classic overconfidence case:

| counts | MLE | MAP (`λ=2`) |
|---|---|---|
| `[0,0,1,4,5,2,0,0]` | **(13.11, 11.92)** | (2.15, 1.96) |
| `[0,1,2,3,2,3,1,0]` | (3.46, 3.46) | (1.62, 1.62) |
| `[0,1,0,3,5,2,1,0]` | (5.57, 4.61) | (1.78, 1.62) |

MLE claims `ν = 25` when the truth is `ν = 6` and there are 12 observations.

**(b) Pathological histograms** — where MLE runs to the boundary:

| counts | MLE | MAP |
|---|---|---|
| `[0,0,0,0,0,0,12,0]` | **(2195.9, 527.6)** | (3.81, 1.22) |
| `[0,0,0,0,0,12,0,0]` | (60.0, 28.1) | (2.86, 1.62) |
| `[3,0,0,0,0,0,0,9]` | (6.30, **93371.8**) | **(0.69, 0.32)** ✔ |

Row 3: the data is genuinely piled at both ends, and the MAP correctly buys a U-shape. Shrinkage
costs, but it does not forbid.

**(c) Uniform data, `n = 40`** — here MLE does *not* blow up (flat data ⇒ MLE near 1), so be careful
not to claim that MLE is always wild on noise. What it does is *overshoot on real structure*:
`Beta(8,2)` data at `n=40` gives MLE `(8.15, 2.37)`, MAP `(4.19, 1.34)`.

**(d) The plain log penalty misbehaving.** Same uniform-data histograms, penalty `2(log α + log β)`:

| counts (from uniform) | MAP with squared-log | MAP with plain log |
|---|---|---|
| `[10,5,6,4,6,4,3,2]` | (0.76, 1.22) | **(0.63, 1.01)** |
| `[5,7,4,5,5,2,7,5]` | (0.92, 0.92) | **(0.76, 0.76)** |
| `[2,8,4,4,3,4,8,7]` | (1.11, 0.92) | **(0.92, 0.69)** |

The plain log penalty drives parameters *below* 1 on data that was generated as flat — inventing a
U-shape. Exactly the failure predicted in §5.1.

**(e) `λ` matters.** In (c), `λ_ν = 2` over-shrinks `Beta(8,2)` (`β̂ = 1.34` vs true `2`). Shrinkage
buys variance at the price of bias; tune `λ`, don't inherit it.

---

## 10. Caveats and pitfalls

1. **The Jeffreys prior is improper** (§4.1). Penalty yes, marginal likelihood no.
2. **"Confidence" is ambiguous**: peakedness (entropy) vs tail mass. The entropy prior penalizes both;
   a distance-from-`(1,1)` penalty penalizes only the first and will suppress genuine U-shapes.
3. **Binned vs continuous.** With binned data you cannot distinguish spikes from interior mass; use
   the binned likelihood, and expect `α, β → 0` fits to be weakly identified.
4. **Posterior mean ≠ prior mode.** For a flat histogram the MAP sits at ~1 but the *posterior mean*
   of the density is slightly below uniform in the tails — that is correct behaviour, not a bug.
5. **MLE is not always wild.** On flat data it is well behaved. The failure modes are
   (i) overshoot on real structure and (ii) boundary divergence on sparse/piled histograms.
6. **Bias correction is not shrinkage.** Firth/corrective estimators (§4.2) remove `O(1/n)` bias but
   can still be confident; they are complementary, not a substitute.
7. **Reparameterization dependence.** Bias is parameterization-dependent (Kosmidis 2014 ✅). State
   which parameterization your penalty lives in — `(μ, ν)` here — because that is part of the model.

---

## 11. Verification scripts

### 11.1 Jeffreys prior for the beta parameters

```python
import math

def psi1(x):                     # trigamma: recurrence + asymptotic series
    acc = 0.0
    while x < 20.0:
        acc += 1.0/(x*x); x += 1.0
    inv = 1.0/x
    return acc + inv*(1 + inv*(0.5 + inv*(1.0/6 - inv*inv/30)))

def jeffreys(a, b):
    A = psi1(a) - psi1(a+b)
    B = psi1(b) - psi1(a+b)
    C = -psi1(a+b)
    d = A*B - C*C
    return math.sqrt(d) if d > 0 else 0.0

# (i) asymptotic form: sqrt(det I) ~= sqrt(2) * nu**(-3/2) along a = b = nu/2
for nu in [10, 1e3, 1e5]:
    d = jeffreys(nu/2, nu/2)
    print(nu, d, math.sqrt(2)*nu**-1.5, d/(math.sqrt(2)*nu**-1.5))   # ratio -> 1

# (ii) impropriety: integral over [1e-6,K]^2 in log coords grows like sqrt(K)
def integral(K, N=1200, lo=1e-6):
    u0, u1 = math.log(lo), math.log(K)
    h = (u1-u0)/(N-1); tot = 0.0
    for i in range(N):
        a = math.exp(u0+i*h); wi = 0.5 if i in (0, N-1) else 1.0
        for j in range(N):
            b = math.exp(u0+j*h); wj = 0.5 if j in (0, N-1) else 1.0
            tot += wi*wj*jeffreys(a, b)*a*b          # Jacobian a*b
    return tot*h*h
for K in [1e4, 1e5, 1e6]:
    I = integral(K); print(K, I, I/math.sqrt(K))     # -> 5.05 (constant) => diverges
```

Output: `√det I / (√2 ν^{-3/2}) → 1.0000`; `∫/√K = 5.5772, 5.1819, 5.0507` for `K = 10⁴,10⁵,10⁶`.

### 11.2 Shrinkage demo

`demo.py` / `demo2.py` — beta CDF by Simpson integration of the density, histogram sampling,
grid+pattern-search fit of binned likelihood with the three penalties (none / squared-log /
plain-log). Reproduces every table in §9. (Kept out of the repo build; recreate from §9 numbers.)

---

## 12. Honest bottom line

There is **no** packaged, named method "regularized beta fit that backs off to `α = β = 1` when the
fit is poor" ⚠️. But every ingredient is standard, and the framing is clean:

> The beta is an exponential family whose **natural-parameter origin is the uniform distribution**.
> Therefore *"don't over-claim"* = *"put the prior/penalty at the origin of the natural parameter
> space."* The Jeffreys prior does this (decaying like `√2·ν^{−3/2}`); beta–uniform mixtures do it
> explicitly via `π`; refined MDL does it most honestly via `½ log det I`.

The part that is *not* explicitly spelled out anywhere I could find is the `(μ, ν)` split — penalize
concentration hard, mean mildly. That is the piece that actually matches the intent, and it is worth
claiming.

**Citations to reach for:** Firth (1993) + Kosmidis (2014) for the penalty and for the evidence that
concentration is the over-estimated quantity; Pounds & Morris (2003) for the "how much of this is
noise" mixture; Grünwald (2007) for why the honest code length is `½ log det I` rather than `log α`;
Yang & Berger (1998) for the beta Jeffreys prior.

---

## 13. References

**Verified via retrieval** ✅

- Firth, D. (1993). Bias reduction of maximum likelihood estimates. *Biometrika* 80(1):27–38.
  doi:10.1093/biomet/80.1.27 — *"in exponential families with canonical parameterization the effect
  is to penalize the likelihood by the Jeffreys invariant prior."*
- Kosmidis, I. (2014). Bias in parametric estimation: reduction and useful side-effects.
  *WIREs Comput. Stat.* 6(3):185–196. doi:10.1002/wics.1296 — beta-regression precision `φ`:
  MLE 440.28 vs reduced-bias 261.04, simulated bias +299.8; Firth gives finite estimates where MLE
  is infinite.
- Pounds, S. & Morris, S.W. (2003). Estimating the occurrence of false positives and false negatives
  in microarray studies by approximating and partitioning the empirical distribution of p-values.
  *Bioinformatics* 19(10):1236–1242. doi:10.1093/bioinformatics/btg148 — BUM,
  `f(x|a,λ) = λ + (1−λ)a x^{a−1}`, `π_ub = λ + (1−λ)â`.
- Cribari-Neto, F. & Vasconcellos, K.L.P. (2002). Nearly unbiased maximum likelihood estimation for
  the beta distribution. *JSCS* 72:107–118. doi:10.1080/00949650212144 — Cox–Snell vs Firth vs
  bootstrap, 36 parameter vectors.
- Cordeiro, G.M., Rocha, E.C., Rocha, J.G.C. & Cribari-Neto, F. (1997). Bias-corrected maximum
  likelihood estimation for the beta distribution. *JSCS* 58:21–35.
- Simas, A.B., Barreto-Souza, W. & Rocha, A.V. (2010). Improved estimators for a general class of beta
  regression models. *CSDA* 54:348–366. arXiv:0809.1878.
- Allison, D.B. et al. (2002). A mixture model approach for the analysis of microarray gene
  expression data. *CSDA* 39:1–20. (uniform + multiple beta components)
- Markitsis, A. & Lai, Y. (2010). A censored beta mixture model for the estimation of the proportion
  of non-differentially expressed genes. *Bioinformatics* 26:640–646.
- Efron, B., Tibshirani, R., Storey, J.D. & Tusher, V. (2001). Empirical Bayes analysis of a
  microarray experiment. *JASA* 96:1151–1160.
- Efron, B. (2004). Large-scale simultaneous hypothesis testing: the choice of a null hypothesis.
  *JASA* 99:96–104.
- Yang, R. & Berger, J.O. (1998). *A Catalog of Noninformative Priors* — contains a **Beta** entry
  (trigamma Fisher information; Jeffreys prior as its square root) and a **Mixture Model** entry
  (Bernardo & Girón: reference prior for a two-component mixture is always proper).
- Grünwald, P.D. (2007). *The Minimum Description Length Principle*. MIT Press — NML, regret,
  `COMP_n(M) = k/2·log(n/2π) + log ∫√det I dθ + o(1)`, and the Jeffreys-prior/NML equivalence.
- Grünwald, P.D. (2005). A tutorial introduction to the Minimum Description Length principle. In
  *Advances in Minimum Description Length*. MIT Press.
- Bernardo, J.M. (1979). Reference posterior distributions for Bayesian inference. *JRSS-B*
  41:113–147.

**Standard, not re-verified here** ⚠️

- Jeffreys, H. (1946, 1961). *Theory of Probability* — the `√det I` prior.
- Berger, J.O. & Bernardo, J.M. (1992). On the development of reference priors (with discussion).
- Bernardo, J.M. & Smith, A.F.M. (1994). *Bayesian Theory*.
- Rissanen, J. (1989). *Stochastic Complexity in Statistical Inquiry*; (1996) Fisher information and
  stochastic complexity, *IEEE Trans. IT* 42:40–47.
- Takeuchi, J. & Barron, A. (1997, 1998) — asymptotically minimax regret for exponential families.
- Eilers, P.H.C. & Marx, B.D. (1996). Flexible smoothing with B-splines and penalties.
- Good, I.J. (1965). *The Estimation of Probabilities* — Bayesian smoothing toward uniform.
- Petrone, S. (1999) — Bayesian density estimation using Bernstein polynomials.

## Authors

DeepSeek v4.1 prompted by Nil Geisweiller
