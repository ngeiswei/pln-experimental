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

;; Define the prior of tk (uniform).  Note that for now the parameters
;; of the Dirichlet distributions must be integer values, so Jeffrey's
;; prior is not supported just yet.
!(add-atom &kb (: tkprior (≞ tk (Dirichlet Token (1 1 1)))))

;; Training data set
!(add-atom &kb (: (ev tk 0) (≜ tk 0 "a")))
!(add-atom &kb (: (ev tk 1) (≜ tk 1 "b")))
!(add-atom &kb (: (ev tk 2) (≜ tk 2 "c")))
!(add-atom &kb (: (ev tk 3) (≜ tk 3 "a")))
!(add-atom &kb (: (ev tk 4) (≜ tk 4 "b")))
!(add-atom &kb (: (ev tk 5) (≜ tk 5 "c")))

;; Define the prior of bigram rules (uniform)
;; NEXT: use (≞ (→ (ips x) f) (Dirac y)) instead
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

;; Do the full training
!(bc &kb
     (MkBudget 7 3)
     (: $prf (≞ (→ (fibre $x tk) (lead 1 tk)) (Dirichlet Token $να))))

;; Test inference as deductive reasoning

;; NEXT: the predictive query could be represented as
;;
;; (: $prf (≞ (→ (ips 6) tk) $d))
;;
;; or equivalently
;;
;; (: $prf (≞ (→ (ips 5) (lead 1 tk)) $d))
;;
;; and the answer would be like
;;
;; (: ... (≞ (→ (ips 5) (lead 1 tk)) (Dirichlet Token (2 1 1))))
