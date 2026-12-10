;; Reproduce the bigram experiment of bigram.py
;; (https://github.com/ngeiswei/training-local-llm/blob/main/bigram.py)
;; on Tiny Shakespeare, using the PLN bigram learning of bigram.metta.
;;
;; Differences with bigram.py:
;;
;; - bigram.py trains on the whole Tiny Shakespeare file (about 1.1M
;;   characters); that is out of reach of the backward chainer so only a
;;   prefix of it is used, whose length is the hyperparameter
;;   (training-text-size), 200 by default, that is the prefix bigram.py
;;   prints with (repr text[:200]).  The prefix is loaded at run time by
;;   loadText.pl, which downloads the dataset into data/tinyshakespeare.txt
;;   if it is not there yet, as bigram.py does.
;;
;; - bigram.py trains with 3000 gradient descent steps; here training is
;;   inductive (each step accumulates a piece of evidence in the
;;   Dirichlet distribution of a bigram rule), so a training *pass* over
;;   the vocabulary plays the role of an optimization step.  On such a
;;   small excerpt the number of consecutive pieces of evidence is small
;;   so the model saturates after a few passes; the number of passes is
;;   a parameter to tune when scaling up.
;;
;; - bigram.py samples from the softmax of the embedding table; here the
;;   samples are drawn from the learned Dirichlet distributions, using a
;;   fixed world seed for reproducibility (cf. torch.manual_seed).
;;
;; - the train/validation cross-entropy loss printed by bigram.py is not
;;   reproduced; the generated text is the outcome compared here.
;;
;; The whole test runs in a few seconds.

;; Import bigram.metta
!(import! &self ./bigram.metta)

;; 0. Hyperparameters

;; Number of characters of Tiny Shakespeare to train on
(= (training-text-size) 200)

;; Size and depth budgets of the training queries
(= (training-budget-size) 7)
(= (training-budget-depth) 3)

;; Number of tokens to generate
(= (sample-size) 200)

;; 1. Data
;;
;; The first (training-text-size) characters of Tiny Shakespeare
;; (https://github.com/karpathy/char-rnn/blob/master/data/tinyshakespeare/input.txt).
;; MeTTa has no file access, so the text is loaded by the Prolog helper
;; loadText.pl, which downloads the dataset if it is not there yet.
!(import! &self (library lib_import))
!(import_prolog_functions_from_file "./loadText.pl" (loadText))

(= (text) (loadText (training-text-size)))

;; Character level tokenizer, as in bigram.py: the tokens are the
;; characters and the vocabulary is the sorted set of characters.  The
;; tokens are cached as they are used several times.
!(bind! &tokens (new-state (map-atom (atom_chars (text)) $char (repr $char))))
(= (tokens) (get-state &tokens))
(= (alphabet) (sort (list_to_set (tokens))))

;; 2. Knowledge base
!(bind! &kb (new-space))

;; World seed for sampling
!(add-atom &kb (: s₀ (seed 42)))

;; A list of $n ones, used as Dirichlet prior
(= (ones $n) (if (== $n 0) () (cons-atom 1 (ones (- $n 1)))))

;; Add the type, the val2idx mapping and the prior bigram rule of token
;; $tok, whose index in the vocabulary is $i
(= (add-token $tok $i)
   (let* (($name (atom_concat "p" (repr $i)))
          ($prior (Dirichlet Token (ones (size-atom (alphabet))))))
         (progn
           (add-atom &kb (: $tok Token))
           (add-atom &self (= (val2idx Token $tok) $i))
           (add-atom &kb (: $name (≞ (→ (fibre $tok tk) (lead 1 tk)) $prior)))
           True)))

;; Add the tokens of $toks, from vocabulary index $i
(= (add-tokens $toks $i)
   (if (== $toks ())
       True
       (let* (($_ (add-token (car-atom $toks) $i)))
             (add-tokens (cdr-atom $toks) (+ $i 1)))))

;; Add the data point (: (ev tk $i) (≜ tk $i $tok))
(= (add-datum $tok $i)
   (progn
     (add-atom &kb (: (ev tk $i) (≜ tk $i $tok)))
     True))

;; Add the data points of the token sequence $toks, from position $i
(= (add-data $toks $i)
   (if (== $toks ())
       True
       (let* (($_ (add-datum (car-atom $toks) $i)))
             (add-data (cdr-atom $toks) (+ $i 1)))))

;; 3. Training
;;
;; Replace the bigram rule of token $y by the most concentrated
;; inductive proof found within budget.
(= (train-token $y)
   (let (, $budget (: $prf $judg))
     (maxargTotalCount
      (collapse
       (bc &kb
           (MkBudget (training-budget-size) (training-budget-depth))
           (: $prf (≞ (→ (fibre $y tk) (lead 1 tk)) (Dirichlet Token $να))))))
     (progn
       ;; Remove the current bigram rule of $y
       (remove-atom &kb (: $ax (≞ (→ (fibre $y tk) (lead 1 tk)) $d)))
       ;; Add the updated bigram rule
       (add-atom &kb (: $prf $judg)))))

;; A training pass over the vocabulary
(= (train-pass $toks)
   (if (== $toks ())
       True
       (let* (($_ (train-token (car-atom $toks))))
             (train-pass (cdr-atom $toks)))))

;; $n training passes
(= (train $n)
   (if (<= $n 0)
       True
       (let* (($_ (train-pass (alphabet))))
             (train (- $n 1)))))

;; 4. Rules for deductive reasoning
!(add-atom &kb (: d2f (-> (≜ $f $x $y)
                          (≞ (→ (ips $x) (fibre $y $f)) (Dirac True)))))
!(add-atom &kb (: sdd (-> (≞ (→ $p $q) (Dirac True))
                          (≞ (→ $q $r) $d)
                          (≞ (→ $p $r) $d))))
!(add-atom &kb (: lei (-> (≞ (→ (ips $x) (lead $t $f)) $d)
                          (≞ (→ (ips (#+ $x $t)) $f) $d))))

;; 5. The learned bigram table

;; Parameters of a Dirichlet distribution
(= (parameters (Dirichlet $ty $α)) $α)

;; Non-prior successors of a distribution, as (TOKEN COUNT) pairs
(= (successors $vec $i)
   (if (== $vec ())
       ()
       (let* (($count (car-atom $vec))
              ($rest (successors (cdr-atom $vec) (+ $i 1))))
             (if (< 1 $count)
                 (cons-atom (, (index-atom (alphabet) $i) $count) $rest)
                 $rest))))

;; Show the learned bigram table
(= (show-table $toks)
   (if (== $toks ())
       True
       (let* (($tok (car-atom $toks))
              ($dist (match &kb (: $p (≞ (→ (fibre $tok tk) (lead 1 tk)) $d)) $d)))
             (progn
               (println! (BIGRAM $tok (successors (parameters $dist) 0)))
               (show-table (cdr-atom $toks))))))

;; 6. Sampling
;;
;; The prompt is the first token of the vocabulary, as in bigram.py where
;; generation starts from index 0.
(= (prompt) (car-atom (alphabet)))

(= (add-prompt)
   (let* (($i (size-atom (tokens)))
          ($tok (prompt)))
         (add-datum $tok $i)))

;; Derive the distribution of tk at position $i+1 from the data point at
;; position $i and the bigram rule of its token, then add it to &kb so
;; that sampling can use it
(= (add-distribution $i)
   (let* (($i1 (+ $i 1))
          ((, $budget (: $prf (≞ (→ (ips $i1) tk) $d)))
           (bc &kb (MkBudget 5 4) (: $prf (≞ (→ (ips $i1) tk) $d)))))
         (progn
           (add-atom &kb (: $prf (≞ (→ (ips $i1) tk) $d)))
           True)))

;; Sample the token at position $i+1 and record it
(= (sample-token $i)
   (let* (($i1 (+ $i 1))
          ((, $budget (: $prf (≜ tk $i1 $y)))
           (bc &kb (MkBudget 3 2) (: $prf (≜ tk $i1 $y)))))
         (progn
           (add-atom &kb (: $prf (≜ tk $i1 $y)))
           $y)))

;; Generate the token at position $i+1, then forget the data point at
;; position $i and the distribution at position $i+1, which are no
;; longer needed, so that the knowledge base does not grow.
(= (generate-step $i)
   (let* (($_ (add-distribution $i))
          ($y (sample-token $i))
          ($i1 (+ $i 1))
          ($_ (remove-atom &kb (: $p (≜ tk $i $q))))
          ($_ (remove-atom &kb (: $r (≞ (→ (ips $i1) tk) $s)))))
         $y))

;; Generate $n tokens starting at position $i
(= (generate $i $n)
   (if (<= $n 0)
       ()
       (let* (($y (generate-step $i)))
             (cons-atom $y (generate (+ $i 1) (- $n 1))))))

;; Join a list of tokens into a text
(= (join $toks)
   (if (== $toks ())
       ""
       (atom_concat (car-atom $toks) (join (cdr-atom $toks)))))

;; Membership in the vocabulary, as a predicate over one token
(= (in-alphabet $tok) (is-member $tok (alphabet)))

;; 7. The experiment

!(println! (TEXT-LENGTH (size-atom (tokens))))
!(println! (TEXT (text)))
!(println! (VOCAB-SIZE (size-atom (alphabet))))
!(println! (ALPHABET (alphabet)))

;; Tokens, val2idx mapping, prior rules and training data
!(add-tokens (alphabet) 0)
!(add-data (tokens) 0)

;; ;; Show &kb before training
;; !(get-atoms &kb)

;; Training
!(println! (TRAINING-PASSES 10))
!(train 10)

;; ;; Show &kb after training
;; !(get-atoms &kb)

;; The learned bigram table
!(show-table (alphabet))

;; Sample (sample-size) tokens, as in bigram.py
!(add-prompt)
!(bind! &sample (new-state (cons-atom (prompt) (generate (size-atom (tokens)) (sample-size)))))
!(println! (SAMPLE (join (get-state &sample))))

;; ;; Show &kb after text generation
;; !(get-atoms &kb)

;; Tests
!(test (size-atom (tokens)) (training-text-size))
!(test (size-atom (alphabet)) (size-atom (list_to_set (tokens))))
!(test (car-atom (alphabet)) "\n")
!(test (val2idx Token (prompt)) 0)
!(test (size-atom (get-state &sample)) (+ (sample-size) 1))
!(test (size-atom (filter-atom (get-state &sample) in-alphabet))
       (size-atom (get-state &sample)))
;; Training has accumulated evidence: the total concentration of the
;; bigram rule of the prompt token exceeds the uniform prior
!(let $pr (prompt)
      (test (< (size-atom (alphabet))
               (totalConcentration (match &kb (: $p (≞ (→ (fibre $pr tk) (lead 1 tk)) $d)) $d)))
            True))
