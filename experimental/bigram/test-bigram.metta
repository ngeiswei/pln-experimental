;; Simple unit tests for bigram.metta.  Predict the next token given a
;; looping sequence "a", "b", "c", "a", "b", "c", etc.

;; Import bigram
!(import! &self ./bigram.metta)

;; Test evdtl<
!(test
  (evdtl< a₀ (@ tk 0))
  True)
!(test
  (evdtl< (ind a₀ (@ tk 1) (@ tk 2)) (@ tk 2))
  True)
!(test
  (evdtl< (ind a₀ (@ tk 1) (@ tk 2)) (@ tk 1))
  False)
!(test
  (evdtl< (ind a₀ (@ tk 1) (@ tk 2)) (@ tk 0))
  False)

;; Define knowledge base
!(bind! &kb (new-space))

;; Tokens under consideration
!(add-atom &kb (: "a" Token))
!(add-atom &kb (: "b" Token))
!(add-atom &kb (: "c" Token))

;; UInt values under consideration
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

;; Function to learn, tk, mapping UInt to Token
!(add-atom &kb (: tk (-> UInt Token)))

;; Prior of tk (uniform)
!(add-atom &kb (: tkprior (≞ tk (Dirichlet (1 1 1)))))

;; Training data set
!(add-atom &kb (: (@ tk 0) (≜ tk 0 "a")))
!(add-atom &kb (: (@ tk 1) (≜ tk 1 "b")))
!(add-atom &kb (: (@ tk 2) (≜ tk 2 "c")))
!(add-atom &kb (: (@ tk 3) (≜ tk 3 "a")))
!(add-atom &kb (: (@ tk 4) (≜ tk 4 "b")))
!(add-atom &kb (: (@ tk 5) (≜ tk 5 "c")))

;; Prior of bigram rules (uniform)
!(add-atom &kb (: a₀ (≞ (→ (fibre "a" tk) (lead 1 tk)) (Dirichlet (1 1 1)))))
!(add-atom &kb (: b₀ (≞ (→ (fibre "b" tk) (lead 1 tk)) (Dirichlet (1 1 1)))))
!(add-atom &kb (: c₀ (≞ (→ (fibre "c" tk) (lead 1 tk)) (Dirichlet (1 1 1)))))
