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
;; →: Conditional implication between a predicate and a function. So
;;    (→ p f) restricts f to input x such that (p x) is true, or in
;;    case of uncertainty, the extend to which (p x) is expected to be
;;    true.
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
;; Evidential Order ;;
;;;;;;;;;;;;;;;;;;;;;;

;; Check that $x is less than $y in the evidential order
(= (evdtl< $lp $rp)
   (case (get-metatype $lp)
     (;; If $lp is a symbol then $rp is greater than $lp
      (Symbol True)
      ;; Otherwise if $lp is an expression then open it up to look at
      ;; the evidence inside it
      (Expression
       (case (, $lp $rp)
         (;; If $lp is (ind ... (@ $f $x) ...) and $rp is (@ $f $y)
          ;; then $x must be less $y
          ((, (ind $rec (@ $f $x) $pre) (@ $f $y)) (@< $x $y))
          ;; Otherwise
          ($else False)))))))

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
       (match $kb (: $x $a) (, (MkBudget (- $size 1) (- $depth 1)) (: $x $a)))
       (empty)))
   ;; )

;; Recursive steps

;; NEXT

;; Specialized induction rule for bigram
(= (bc $kb
       (MkBudget $size $depth)
       (: (ind $prfi $prfc $prfp)
          (≞ (→ (fibre $c $f) (lead $t $f)) (Dirichlet $να))))
   (if (and (<= 4 $size) (<= 2 $depth))
       ;; Enough budget
       (let* (;; Recurse on itself
              ((, (MkBudget ??? ???)
                  (: $prfi (≞ (→ (fibre $c $f) (lead $t $f)) (Dirichlet $α))))
               (bc $kb (MkBudget ??? ???)
                   (: $prfi (≞ (→ (fibre $c $f) (lead $t $f)) (Dirichlet $α)))))
              ;; Recurse on conditioned data point
              ((, (MkBudget ??? ???) (: (@ $f $x) (≜ $f $x $c)))
               (bc $kb (MkBudget ??? ???) (: (@ $f $x) (≜ $f $x $c))))
              ;; Make sure that $prfi is less that (@ $f $x) according
              ;; to the evidential order
              (True (evdtl< $prfi (@ $f $x)))
              ;; Recurse on predicted data point
              ((, (MkBudget ??? ???) (: (@ $f (+ $x $t)) (≜ $f (+ $x $t) $nc)))
               (bc $kb (MkBudget ??? ???) (: (@ $f (+ $x $t)) (≜ $f (+ $x $t) $nc))))
              ;; Update Dirichlet parameters
              ($να (updateDir $nc $α)))
         ;; Output result
         (, (MkBudget ??? ???)
            (: (ind $prfi $prfc $prfp)
               (≞ (→ (fibre $c $f) (lead $t $f)) (Dirichlet $να)))))
       ;; Not enough budget
       (empty)))
