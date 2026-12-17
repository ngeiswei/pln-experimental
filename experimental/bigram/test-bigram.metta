;; Simple unit tests for bigram.metta.  Predict the next token given a
;; looping sequence "a", "b", "c", "a", "b", "c", etc.

;; Import bigram
!(import! &self ./bigram.metta)

;; Test base cases of ev<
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

;; Test the recursive steps of ev<

;; (sdd $prf $lp): the order of the second premise is used
!(test
  (ev< (sdd (ev tk 0) (ind a₀ (ev tk 1) (ev tk 2))) (ev tk 2))
  True)
!(test
  (ev< (sdd (ev tk 0) (ind a₀ (ev tk 1) (ev tk 2))) (ev tk 1))
  False)

;; (sdd $lp $prf): the order of the first premise is used
!(test
  (ev< (sdd (ind a₀ (ev tk 1) (ev tk 2)) (ev tk 5)) (ev tk 2))
  True)
!(test
  (ev< (sdd (ind a₀ (ev tk 1) (ev tk 2)) (ev tk 5)) (ev tk 0))
  False)

;; (sdd ...) is less than $rp as soon as one of its premises is
!(test
  (ev< (sdd (ev tk 0) (ind a₀ (ev tk 1) (ev tk 2))) (ev tk 3))
  True)

;; Since a symbol is always lesser, so is a proof whose premise is a
;; symbol
!(test
  (ev< (sdd a₀ (ev tk 5)) (ev tk 0))
  True)

;; (lei $lp)
!(test
  (ev< (lei (ind a₀ (ev tk 1) (ev tk 2))) (ev tk 2))
  True)
!(test
  (ev< (lei (ind a₀ (ev tk 1) (ev tk 2))) (ev tk 1))
  False)

;; (smp $seed $lp)
!(test
  (ev< (smp s₀ (ind a₀ (ev tk 1) (ev tk 2))) (ev tk 2))
  True)
!(test
  (ev< (smp s₀ (ind a₀ (ev tk 1) (ev tk 2))) (ev tk 1))
  False)

;; The recursive steps can be chained
!(test
  (ev< (smp s₀ (lei (sdd (ev tk 0) (ind a₀ (ev tk 1) (ev tk 2))))) (ev tk 2))
  True)
!(test
  (ev< (smp s₀ (lei (sdd (ev tk 0) (ind a₀ (ev tk 1) (ev tk 2))))) (ev tk 0))
  False)

;; Nothing else is less than an evidence
!(test
  (ev< (ev tk 0) (ev tk 1))
  False)
!(test
  (ev< (ind a₀ (ev tk 1) (ev tk 2)) (ind a₀ (ev tk 1) (ev tk 3)))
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
  (sort-atom
   (collapse
    (bc &kb
        (MkBudget 7 3)
        (: $prf (≞ (→ (fibre "a" tk) (lead 1 tk)) (Dirichlet Token $να))))))
  (sort-atom
   ((, (MkBudget 0 0)
       (: (ind (ind a₀ (ev tk 0) (ev tk 1)) (ev tk 3) (ev tk 4))
          (≞ (→ (fibre "a" tk) (lead 1 tk)) (Dirichlet Token (1 3 1)))))
    (, (MkBudget 3 1)
       (: (ind a₀ (ev tk 0) (ev tk 1))
          (≞ (→ (fibre "a" tk) (lead 1 tk)) (Dirichlet Token (1 2 1)))))
    (, (MkBudget 3 1)
       (: (ind a₀ (ev tk 3) (ev tk 4))
          (≞ (→ (fibre "a" tk) (lead 1 tk)) (Dirichlet Token (1 2 1)))))
    (, (MkBudget 6 2)
       (: a₀
          (≞ (→ (fibre "a" tk) (lead 1 tk)) (Dirichlet Token (1 1 1))))))))

;; Do the full training, only retaining the most confident patterns.
!(match &kb (: $y Token)
        (let (, $budget (: $prf $judg))
          (maxargTotalCount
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

;; Query the distribution of the next token
!(test
  (bc &kb
      (MkBudget 4 3)
      (: $prf (≞ (→ (ips 5) (lead 1 tk)) $d)))
  (, (MkBudget 0 0)
     (: (sdd (d2f (ev tk 5)) (ind c₀ (ev tk 2) (ev tk 3)))
        (≞ (→ (ips 5) (lead 1 tk)) (Dirichlet Token (2 1 1))))))

;; Lead Elimination in Implication rule (lei)
;;
;; (≞ (→ (ips $x) (lead 1 $f)) $d)
;; |- (lei)
;; (≞ (→ (ips (#+ $x $t)) $f) $d)
!(add-atom &kb (: lei (-> (≞ (→ (ips $x) (lead $t $f)) $d)
                          (≞ (→ (ips (#+ $x $t)) $f) $d))))

;; Equivalently, query of the distribution of the next token without
;; using lead, then add it to &kb
!(test
  (bc &kb (MkBudget 5 4) (: $prf (≞ (→ (ips 6) tk) $d)))
  (, (MkBudget 0 0)
     (: (lei (sdd (d2f (ev tk 5)) (ind c₀ (ev tk 2) (ev tk 3))))
        (≞ (→ (ips 6) tk) (Dirichlet Token (2 1 1))))))
;; Add it to &kb
!(let (, $budget $result)
   ;; To prevent loopy interactions between the backward chainer that
   ;; reads the &kb and add-atom that writes into the &kb, we use the
   ;; once operator.
   (once (bc &kb (MkBudget 5 4) (: $prf (≞ (→ (ips 6) tk) $d))))
   (add-atom &kb $result))

;; Sample the next token.  With world seed 42, function tk and input
;; 6, the outcome sampled from (Dirichlet Token (2 1 1)) is "b".
!(test
  (bc &kb (MkBudget 3 2) (: $prf (≜ tk 6 $y)))
  (, (MkBudget 0 0)
     (: (smp s₀ (lei (sdd (d2f (ev tk 5)) (ind c₀ (ev tk 2) (ev tk 3)))))
        (≜ tk 6 "b"))))
;; Add it to &kb
!(let (, $budget $result)
   ;; To prevent loopy interactions between the backward chainer that
   ;; reads the &kb and add-atom that writes into the &kb, we use the
   ;; once operator.
   (bc &kb (MkBudget 3 2) (: $prf (≜ tk 6 $y)))
   (add-atom &kb $result))

;; Check the new data point can not be used in inductive reasoning, We
;; give enough bigger budget so that it would be able to, if it wasn't
;; for the evidential order stopping it.
!(test
  (bc &kb
      (MkBudget 4 2)
      (: $prf (≞ (→ (fibre "c" tk) (lead 1 tk)) (Dirichlet Token $να))))
  (, (MkBudget 3 1)
     (: (ind c₀ (ev tk 2) (ev tk 3))
        (≞ (→ (fibre "c" tk) (lead 1 tk)) (Dirichlet Token (2 1 1))))))

;; Add a new data point at 6 as a new peice of evidence and try again
;; the same induction, now it should work.
!(add-atom &kb (: (ev tk 6) (≜ tk 6 "a")))
!(test
  (sort-atom
   (collapse
    (bc &kb
        (MkBudget 4 2)
        (: $prf (≞ (→ (fibre "c" tk) (lead 1 tk)) (Dirichlet Token $να))))))
  (sort-atom
   ((, (MkBudget 0 0)
       (: (ind (ind c₀ (ev tk 2) (ev tk 3)) (ev tk 5) (ev tk 6))
          (≞ (→ (fibre "c" tk) (lead 1 tk)) (Dirichlet Token (3 1 1)))))
    (, (MkBudget 3 1)
       (: (ind c₀ (ev tk 2) (ev tk 3))
          (≞ (→ (fibre "c" tk) (lead 1 tk)) (Dirichlet Token (2 1 1))))))))
