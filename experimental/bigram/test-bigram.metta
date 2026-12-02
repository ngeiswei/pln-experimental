;; Simple unit tests for bigram.metta.  Predict the next character
;; given a looping sequence of characters 'a', 'b', 'c', 'a', 'b',
;; 'c', etc.

;; Import bigram
!(import &self ./bigram.metta)

;; Define knowledge base
!(bind! &kb (new-space))

;; Characters under consideration
!(add-atom &kb (: "a" Char))
!(add-atom &kb (: "b" Char))
!(add-atom &kb (: "c" Char))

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

;; Function to learn, ch, mapping UInt to Char
!(add-atom &kb (: ch (-> UInt Char)))

;; Prior of ch (uniform)
!(add-atom &kb (: chprior (≞ ch (Dirichlet (1 1 1))))

;; Training data set
!(add-atom &kb (: (@ ch 0) (≜ ch 0 "a")))
!(add-atom &kb (: (@ ch 1) (≜ ch 1 "b")))
!(add-atom &kb (: (@ ch 2) (≜ ch 2 "c")))
!(add-atom &kb (: (@ ch 3) (≜ ch 3 "a")))
!(add-atom &kb (: (@ ch 4) (≜ ch 4 "b")))
!(add-atom &kb (: (@ ch 5) (≜ ch 5 "c")))

;; Prior of bigram rule (uniform)
!(add-atom &kb (: a₀ (≞ (→ (fibre "a" ch) (lead 1 ch)) (Dirichlet (1 1 1)))))
!(add-atom &kb (: b₀ (≞ (→ (fibre "b" ch) (lead 1 ch)) (Dirichlet (1 1 1)))))
!(add-atom &kb (: c₀ (≞ (→ (fibre "c" ch) (lead 1 ch)) (Dirichlet (1 1 1)))))
