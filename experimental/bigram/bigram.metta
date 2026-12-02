;; Bigram learning as a form of inductive reasoning.

;; nuPLN vocabulary:
;;
;; Dirichlet: Represents a Dirichlet distribution.
;;
;; fibre: Turn a value y and function f into a predicate indicating
;;        whether f evaluates to y.  So (fibre y f) corresponds to the
;;        predicate that is true for x iff (f x) equals to y.
;;
;; lead: Shift a function to the right by some amount.  So (lead t f)
;;       corresponds to λx.f(x+t).  Thus the lead operator allows to
;;       look into the future of a function.
;;
;; →: Represents conditional implication between a predicate and a
;;    function. So (→ p f) restricts f to input x such that (p x) is
;;    true (or in case of uncertainty, the extend to which (p x) is
;;    expected to be true).
;;
;; ≞: Associate a distribution to a statement, forming a judgment.
;;
;; ≜: Represents the record of function f mapping input x to output y.
;;    So (≜ f x y) indicates that (f x) evaluates to y.  The unicode
;;    character ≜ has been chosen because it is consistent with the
;;    idea of definitional equality, and the triangle above the equal
;;    sign can evoke a Diract Delta, also consistent with the idea
;;    that the distribution of the output of (f x) is for sure y.
;;    Note that one could probably use (≞ (→ (ip x) (fibre y f)) ⊤)
;;    where `ip` is a predicate constructor to build a predicate that
;;    is true in x and false everywhere else.  However (≜ f x y) is so
;;    much simpler.  On the other hand the implication notation could
;;    be used more directly for deductive reasoning.  Anyway, that is
;;    to be determined.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; ;;;;;;;;;;;;;;;;;;;;;; ;;
;; ;; Backward chainer ;; ;;
;; ;;;;;;;;;;;;;;;;;;;;;; ;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;;;;;;;;;;;;;;;;;;;;;;
;; Budget Structure ;;
;;;;;;;;;;;;;;;;;;;;;;

;; Define budget type and constructors for inference control
;;
;; bc takes a budget structure in argument for instance control.  It
;; also returns, alongside the answer, the budget structure with the
;; *remaining* budgets after the answer:
;;
;; (, (MkBudget $size $depth) $answer)
;;
;; A proof consumes one unit of size per symbol, and one unit of depth
;; per inference step depth, except products (`,`) which consume no
;; depth so that conjunctions of queries keep a balanced depth budget.
(: Budget Type)
(: MkBudget (-> Number                 ; Size budget
                Number                 ; Depth budget
                Budget))

;;;;;;;;;;;;;;;;;;;;;;
;; Backward chainer ;;
;;;;;;;;;;;;;;;;;;;;;;

;; Base case
(= (bc $kb (MkBudget $size $depth) (: $x $a))
   ;; (trace! (👁 bc [base] $ab (MkBudget $size $depth) (: $x $a))
   (if (and (<= 1 $size) (<= 1 $depth))
       ;; Look for $x within the axiom base
       (match $ab (: $x $a) (, (MkBudget (- $size 1) (- $depth 1)) (: $x $a)))
       (empty)))
   ;; )

;; Recursive steps

;; Induction
(= (bc $kb (MkBudget $size $depth) (: (ind NEXT ...) (≞ $f $d)))
   (if (and (<= 3 $size) (<= 2 $depth))
       NEXT))
