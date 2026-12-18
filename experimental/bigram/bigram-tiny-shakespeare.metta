;; The PLN bigram experiment on a prefix of Tiny Shakespeare.
;;
;; Loaded by
;; - test-bigram-tiny-shakespeare.metta, the demo that prints the
;;   learned table and a sample;
;; - viz-bigram-tiny-shakespeare.metta, the dump of the table after each
;;   training pass, read by viz_bigram.py.
;;
;; Differences with bigram.py
;; (https://github.com/ngeiswei/training-local-llm/blob/main/bigram.py):
;;
;; - bigram.py trains on the whole Tiny Shakespeare file (about 1.1M
;;   characters); the backward chainer is slower so only a prefix of it
;;   is used, whose length is the hyperparameter (training-text-size),
;;   10000 by default (bigram.py prints its first 200 characters with
;;   (repr text[:200])).  The prefix is loaded at run time by loadText.pl,
;;   which downloads the dataset into data/tinyshakespeare.txt if it is
;;   not there yet, as bigram.py does.
;;
;; - bigram.py trains with 3000 gradient descent steps; here training is
;;   inductive (each pass accumulates evidence in the Dirichlet
;;   parameters of the bigram rules), so a training *pass* over the
;;   vocabulary plays the role of an optimization step.  Each pass adds
;;   one observation per rule, so more passes keep improving the model;
;;   the number of passes is a parameter to tune when scaling up.
;;
;; - bigram.py samples from the softmax of the embedding table; here the
;;   samples are drawn from the learned Dirichlet distributions, using a
;;   fixed world seed for reproducibility (cf. torch.manual_seed).
;;
;; - the train/validation cross-entropy loss printed by bigram.py is not
;;   reproduced; the generated text is the outcome compared here.

;; Import bigram.metta
!(import! &self ./bigram.metta)

;; 0. Hyperparameters

;; Number of characters of Tiny Shakespeare to train on.  A text size
;; of 100K with 200 passes takes less than 10 minutes.  A text size of
;; 1M with 200 passes takes less than an hour.
(= (training-text-size) 100000)

;; Size and depth budgets of the training queries.  A size of 4 and
;; depth of 2 corresponds to one round of induction and revision.
(= (training-budget-size) 4)
(= (training-budget-depth) 2)

;; Number of training iterations (passes).  Each iteration increases
;; the concentration of the bigram model.
(= (training-passes) 200)

;; Search all results of an inductive reasoning query, but only retain
;; the one with the highest concentration.  The alternative is to
;; account only for the first result only, which may work fine if the
;; backward chainer clauses are well ordered (as supported by PeTTa).
(= (training-search-all) False)

;; Number of tokens to generate
(= (sample-size) 50)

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
       (progn
        (add-token (car-atom $toks) $i)
        (add-tokens (cdr-atom $toks) (+ $i 1)))))

;; Add the data point (: (ev tk $i) (≜ tk $i $tok))
(= (add-datum $kb $tok $i)
   (progn
    (add-atom $kb (: (ev tk $i) (≜ tk $i $tok)))
    True))

;; Add the data points of the token sequence $toks, from position $i
(= (add-data $kb $toks $i)
   (if (== $toks ())
       True
       (progn
        (add-datum $kb (car-atom $toks) $i)
        (add-data $kb (cdr-atom $toks) (+ $i 1)))))

;; 3. Training
;;
;; Replace the bigram rule of token $x by the most concentrated
;; distribution found by induction within budget.
(= (train-token $x)
   (let (, $_ (: $prf $judg))
     (if (training-search-all)
         (maxargTotalCount
          (collapse
           (bc &kb
               (MkBudget (training-budget-size) (training-budget-depth))
               (: $prf (≞ (→ (fibre $x tk) (lead 1 tk)) (Dirichlet Token $να))))))
         (once
          (bc &kb
              (MkBudget (training-budget-size) (training-budget-depth))
              (: $prf (≞ (→ (fibre $x tk) (lead 1 tk)) (Dirichlet Token $να))))))
     (progn
       ;; Remove the current bigram rule of $x
       (remove-atom &kb (: $ax (≞ (→ (fibre $x tk) (lead 1 tk)) $d)))
       ;; Add the updated bigram rule
       (add-atom &kb (: $prf $judg)))))

;; A training pass over the vocabulary
(= (train-pass $toks)
   (if (== $toks ())
       True
       (progn
        (train-token (car-atom $toks))
        (train-pass (cdr-atom $toks)))))

;; $n training passes
(= (train $n)
   (if (<= $n 0)
       True
       (progn
        (train-pass (alphabet))
        (train (- $n 1)))))

;; Populate &kb with the token types, the val2idx mapping, the prior
;; bigram rules and the training data
(= (setup)
   (progn
    (add-tokens (alphabet) 0)
    (add-data &kb (tokens) 0)))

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
               (println! (Bigram: $tok (successors (parameters $dist) 0)))
               (show-table (cdr-atom $toks))))))

;; 6. Sampling in the generation space &gen
;;
;; Generation only needs the induced bigram rules, the deductive rules
;; and the datum at the current position, not the training text.  It
;; therefore happens in the small space &gen, built once by
;; (prepare-generation), so that the backward chainer does not scan the
;; whole training space at every step.

;; The prompt is the first token of the vocabulary, as in bigram.py where
;; generation starts from index 0.
(= (prompt) (car-atom (alphabet)))

;; Is $stmt a training data point, i.e. (≜ tk i c)?
(= (training-datum? $stmt)
   (case $stmt
     (;; a training data point
      ((≜ tk $i $c) True)
      ($else False))))

;; Copy into &gen every axiom of &kb except the training data points
(= (copy-axiom $prf $stmt)
   (if (training-datum? $stmt)
       True
       (progn
        (add-atom &gen (: $prf $stmt))
        True)))

;; Build &gen from &kb from scratch
(= (prepare-generation)
   (progn
    (remove-atom &gen (: $prf $stmt))
    (let $_ (collapse (match &kb (: $prf $stmt) (copy-axiom $prf $stmt)))
      True)))

(= (add-prompt)
   (add-datum &gen (prompt) (size-atom (tokens))))

;; Derive the distribution of tk at position $i+1 from the data point at
;; position $i and the bigram rule of its token, then add it to &gen so
;; that sampling can use it
(= (add-distribution $i)
   (let* (($i1 (+ $i 1))
          ((, $_ (: $prf (≞ (→ (ips $i1) tk) $d)))
           ;; To prevent loopy interactions between the backward
           ;; chainer that reads the &gen and add-atom that writes into
           ;; the &gen, we use the once operator.
           (once
            (bc &gen (MkBudget 5 4) (: $prf (≞ (→ (ips $i1) tk) $d))))))
     (progn
      (add-atom &gen (: $prf (≞ (→ (ips $i1) tk) $d)))
      True)))

;; Sample the token at position $i+1 and record it
(= (sample-token $i)
   (let* (($i1 (+ $i 1))
          ((, $_ (: $prf (≜ tk $i1 $y)))
           ;; To prevent loopy interactions between the backward
           ;; chainer that reads the &gen and add-atom that writes into
           ;; the &gen, we use the once operator.
           (once
            (bc &gen (MkBudget 3 2) (: $prf (≜ tk $i1 $y))))))
         (progn
           (add-atom &gen (: $prf (≜ tk $i1 $y)))
           $y)))

;; Generate the token at position $i+1, then forget the data point at
;; position $i and the distribution at position $i+1, which are no
;; longer needed, so that the knowledge base does not grow.
(= (generate-step $i)
   (let* (($y (progn
                (add-distribution $i)
                (sample-token $i)))
          ($i1 (+ $i 1)))
         (progn
           (remove-atom &gen (: $p (≜ tk $i $q)))
           (remove-atom &gen (: $r (≞ (→ (ips $i1) tk) $s)))
           $y)))

;; Generate $n tokens starting at position $i
(= (generate $i $n)
   (if (<= $n 0)
       ()
       (let $y (generate-step $i)
         (cons-atom $y (generate (+ $i 1) (- $n 1))))))

;; Join a list of tokens into a text
(= (join $toks)
   (if (== $toks ())
       ""
       (atom_concat (car-atom $toks) (join (cdr-atom $toks)))))

;; Membership in the vocabulary, as a predicate over one token
(= (in-alphabet $tok) (is-member $tok (alphabet)))

;; 7. Recording for viz_bigram.py
;;
;; Each line printed is one row of the learned bigram table:
;;
;;   (Row: <pass> <prev index> (<Dirichlet parameters>))
;;
;; from which the script derives P(next | prev) by normalisation.

;; Print the row of $tok, whose vocabulary index is $i, at pass $pass
(= (dump-row $tok $i $pass)
   (let* (($dist (match &kb (: $p (≞ (→ (fibre $tok tk) (lead 1 tk)) $d)) $d))
          ($params (parameters $dist)))
         (progn
          (println! (Row: $pass $i $params))
          True)))

;; Print the rows of the tokens of $toks, from vocabulary index $i
(= (dump-rows $toks $i $pass)
   (if (== $toks ())
       True
       (progn
        (dump-row (car-atom $toks) $i $pass)
        (dump-rows (cdr-atom $toks) (+ $i 1) $pass))))

;; Print the table after training pass $pass
(= (dump-table $pass)
   (dump-rows (alphabet) 0 $pass))

;; Train $n passes, dumping the table after each one
(= (record-training $pass $n)
   (if (<= $n 0)
       True
       (progn
        (train-pass (alphabet))
        (dump-table (+ $pass 1))
        (record-training (+ $pass 1) (- $n 1)))))
