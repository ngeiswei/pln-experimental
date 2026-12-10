;; Simple unit tests for bigram.metta.  Predict the next token given a
;; looping sequence "a", "b", "c", "a", "b", "c", etc.

;; Import bigram
!(import! &self ./bigram.metta)

;; Test ev<
!(test
  (ev< a₀ (ev tk 0))
  True)
!(test
  (ev< (ind a₀ (ev tk 1) (ev tk 2)) (ev tk 2))
  True)
!(test
  (ev< (ind a₀ (ev tk 1) (ev tk 2)) (ev tk 1))
  False)
!(test
  (ev< (ind a₀ (ev tk 1) (ev tk 2)) (ev tk 0))
  False)

;; Define knowledge base
!(bind! &kb (new-space))

;; Define the world seed used for sampling
!(add-atom &kb (: s₀ (seed 42)))

;; Define tokens
!(add-atom &kb (: "a" Token))
!(add-atom &kb (: "b" Token))
!(add-atom &kb (: "c" Token))

;; Define a map from token to index.  The parameters of the Dirichlet
;; distribution are sorted according to this map.  The implementation
;; avoids `case` to be relational instead of directional.
(= (val2idx Token "a") 0)
(= (val2idx Token "b") 1)
(= (val2idx Token "c") 2)

;; Test updateDir
!(test
  (updateDir "a" (Dirichlet Token (1 1 1)))
  (Dirichlet Token (2 1 1)))
!(test
  (updateDir "b" (Dirichlet Token (1 1 1)))
  (Dirichlet Token (1 2 1)))
!(test
  (updateDir "c" (Dirichlet Token (1 1 1)))
  (Dirichlet Token (1 1 2)))

;; Define UInt values of interest
!(add-atom &kb (: 0 UInt))
!(add-atom &kb (: 1 UInt))
!(add-atom &kb (: 2 UInt))
!(add-atom &kb (: 3 UInt))
!(add-atom &kb (: 4 UInt))
!(add-atom &kb (: 5 UInt))
!(add-atom &kb (: 6 UInt))
!(add-atom &kb (: 7 UInt))
!(add-atom &kb (: 8 UInt))
!(add-atom &kb (: 9 UInt))

;; Define the function to learn, tk, mapping UInt to Token to
;; represent a sequence of tokens.
!(add-atom &kb (: tk (-> UInt Token)))

;; ;; Commented out as it has not been useful so far
;; ;;
;; ;; Define the prior of tk (uniform).  Note that for now the parameters
;; ;; of the Dirichlet distributions must be integer values, so Jeffrey's
;; ;; prior is not supported just yet.
;; !(add-atom &kb (: tkprior (≞ tk (Dirichlet Token (1 1 1)))))

;; Training data set (specialized format)
!(add-atom &kb (: (ev tk 0) (≜ tk 0 "a")))
!(add-atom &kb (: (ev tk 1) (≜ tk 1 "b")))
!(add-atom &kb (: (ev tk 2) (≜ tk 2 "c")))
!(add-atom &kb (: (ev tk 3) (≜ tk 3 "a")))
!(add-atom &kb (: (ev tk 4) (≜ tk 4 "b")))
!(add-atom &kb (: (ev tk 5) (≜ tk 5 "c")))

;; ;; Training data set (general format)
;; !(add-atom &kb (: (ev tk 0) (≞ (→ (ips 0) tk) (Dirac "a"))))
;; !(add-atom &kb (: (ev tk 1) (≞ (→ (ips 1) tk) (Dirac "b"))))
;; !(add-atom &kb (: (ev tk 2) (≞ (→ (ips 2) tk) (Dirac "c"))))
;; !(add-atom &kb (: (ev tk 3) (≞ (→ (ips 3) tk) (Dirac "a"))))
;; !(add-atom &kb (: (ev tk 4) (≞ (→ (ips 4) tk) (Dirac "b"))))
;; !(add-atom &kb (: (ev tk 5) (≞ (→ (ips 5) tk) (Dirac "c"))))

;; Define the prior of bigram rules (uniform)
!(add-atom &kb (: a₀ (≞ (→ (fibre "a" tk) (lead 1 tk)) (Dirichlet Token (1 1 1)))))
!(add-atom &kb (: b₀ (≞ (→ (fibre "b" tk) (lead 1 tk)) (Dirichlet Token (1 1 1)))))
!(add-atom &kb (: c₀ (≞ (→ (fibre "c" tk) (lead 1 tk)) (Dirichlet Token (1 1 1)))))

;; Test training as inductive reasoning
!(test
  (collapse
   (bc &kb
       (MkBudget 7 3)
       (: $prf (≞ (→ (fibre "a" tk) (lead 1 tk)) (Dirichlet Token $να)))))
  ((, (MkBudget 6 2)
      (: a₀
         (≞ (→ (fibre "a" tk) (lead 1 tk)) (Dirichlet Token (1 1 1)))))
   (, (MkBudget 3 1)
      (: (ind a₀ (ev tk 0) (ev tk 1))
         (≞ (→ (fibre "a" tk) (lead 1 tk)) (Dirichlet Token (1 2 1)))))
   (, (MkBudget 3 1)
      (: (ind a₀ (ev tk 3) (ev tk 4))
         (≞ (→ (fibre "a" tk) (lead 1 tk)) (Dirichlet Token (1 2 1)))))
   (, (MkBudget 0 0)
      (: (ind (ind a₀ (ev tk 0) (ev tk 1)) (ev tk 3) (ev tk 4))
         (≞ (→ (fibre "a" tk) (lead 1 tk)) (Dirichlet Token (1 3 1)))))))

;; Do the full training, only retaining the most confident patterns.
!(match &kb (: $y Token)
        (let (, $budget (: $prf $judg))
          (highestTotalConcentration
           (collapse
            (bc &kb
                (MkBudget 7 3)
                (: $prf (≞ (→ (fibre $y tk) (lead 1 tk)) (Dirichlet Token $να))))))
          (progn
           ;; Remove prior bigram rules
           (remove-atom &kb
                        (: $ax
                           (≞ (→ (fibre $y tk) (lead 1 tk))
                              (Dirichlet Token (1 1 1)))))
           ;; Add updated bigram rules
           (add-atom &kb (: $prf $judg)))))

;; Show the content of &kb so far
!(get-atoms &kb)

;; Test inference as deductive reasoning

;; Add rules for deductive reasoning

;; Convert delta equality to fibre implication
!(add-atom &kb
           (: d2f
              (-> (≜ $f $x $y)
                  (≞ (→ (ips $x) (fibre $y $f)) (Dirac True)))))

;; Specialized deduction assuming a Dirac distribution in premise
!(add-atom &kb
           (: sdd
              (-> (≞ (→ $p $q) (Dirac True))
                  (≞ (→ $q $r) $d)
                  (≞ (→ $p $r) $d))))

;; Query the distribution of the next token and add it to &kb
!(test
  (bc &kb
      (MkBudget 4 3)
      (: $prf (≞ (→ (ips 5) (lead 1 tk)) $d)))
  (, (MkBudget 0 0)
     (: (sdd (d2f (ev tk 5)) (ind c₀ (ev tk 2) (ev tk 3)))
        (≞ (→ (ips 5) (lead 1 tk)) (Dirichlet Token (2 1 1))))))

;; Add it to &kb
!(let (, $budget $result)
   (bc &kb
       (MkBudget 4 3)
       (: $prf (≞ (→ (ips 5) (lead 1 tk)) $d)))
   (add-atom &kb $result))

;; With world seed 42, function (lead 1 tk) and input 5, the outcome
;; sampled from (Dirichlet Token (2 1 1)) is "a".
!(test
  (bc &kb (MkBudget 3 2) (: $prf (≜ (lead 1 tk) 5 $y)))
  (, (MkBudget 0 0)
     (: (smp s₀ (sdd (d2f (ev tk 5)) (ind c₀ (ev tk 2) (ev tk 3))))
        (≜ (lead 1 tk) 5 "a"))))

!(add-atom &kb
           (: (smp s₀ (sdd (d2f (ev tk 5)) (ind c₀ (ev tk 2) (ev tk 3))))
              (≜ (lead 1 tk) 5 "a")))

;; Add inference rule
;;
;; (≜ (lead $t $f) $x $y)
;; |-
;; (≜ $f (+ $x $t) $y)
;;
;; lel stands for Lead ELimination.  Its conclusion contains the clpfd
;; expression (#+ $x $t); the generic unary rule can still match it
;; against a concrete index thanks to matchRel (see matchRel.pl).
!(add-atom &kb (: lel (-> (≜ (lead $t $f) $x $y)
                          (≜ $f (#+ $x $t) $y))))

;; Equivalent query using tk instead of (lead 1 tk).  This goes
;; through the generic unary rule and the lel rule.
!(test
  (bc &kb (MkBudget 2 2) (: $prf (≜ tk 6 $y)))
  (, (MkBudget 0 0)
     (: (lel (smp s₀ (sdd (d2f (ev tk 5)) (ind c₀ (ev tk 2) (ev tk 3)))))
        (≜ tk 6 "a"))))
