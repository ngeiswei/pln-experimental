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

;; Check that $lp is less than $rp according to the evidential order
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
;; Update Dirichlet ;;
;;;;;;;;;;;;;;;;;;;;;;

;; Replace element indexed at $i of tuple $xs with $v
(= (replace-at $xs $i $v)
   (if (#= $i 0)
       ;; Replace the head, keep the (shared) tail
       (let ($_ $t) (decons-atom $xs)
         (cons-atom $v $t))
       ;; Keep the head, recurse into the tail
       (let ($h $t) (decons-atom $xs)
         (let $t2 (replace-at $t (- $i 1) $v)
           (cons-atom $h $t2)))))

;; Update Dirichlet distribution given new piece of evidence $x.
;;
;; This is backed by a Prolog relation (see updateDir.pl) rather than a
;; MeTTa function, so that it can:
;;   - run forward when the evidence and old parameters are known,
;;   - run backward when the evidence and new parameters are known,
;;   - run backward when the old and new parameters are known (provided
;;     the idx/3 mapping is itself reversible),
;;   - enumerate the possible evidence/old parameters from new parameters,
;;   - suspend in rule heads until its inputs are known, instead of
;;     committing to an arbitrary first case.
!(import! &self (library lib_import))
!(import_prolog_functions_from_file "./updateDir.pl" (updateDir))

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

;; Specialized induction rule for bigram
(= (bc $kb
       (MkBudget $size $depth)
       (: (ind $prfi (@ $f $x) (@ $f (#+ $x $t)))
          (≞ (→ (fibre $y $f) (lead $t $f)) (updateDir $ny (Dirichlet $ty $α)))))
   (if (and (<= 4 $size) (<= 2 $depth))
       ;; Enough budget
       (let* (;; Recurse on itself
              ((, (MkBudget $sizei $depthi)
                  (: $prfi (≞ (→ (fibre $y $f) (lead $t $f)) (Dirichlet $ty $α))))
               (bc $kb
                   (MkBudget (- $size 3) (- $depth 1))
                   (: $prfi (≞ (→ (fibre $y $f) (lead $t $f)) (Dirichlet $ty $α)))))
              ;; Recurse on conditioned data point
              ((, (MkBudget $sizec $depthc) (: (@ $f $x) (≜ $f $x $y)))
               (bc $kb
                   (MkBudget (+ $sizei 1) (- $depth 1))
                   (: (@ $f $x) (≜ $f $x $y))))
              ;; Make sure that $prfi is less that (@ $f $x) according
              ;; to the evidential order
              (True (evdtl< $prfi (@ $f $x)))
              ;; Recurse on predicted data point
              ((, (MkBudget $sizep $depthp)
                  (: (@ $f (#+ $x $t)) (≜ $f (#+ $x $t) $ny)))
               (bc $kb
                   (MkBudget (+ $sizec 1) (- $depth 1))
                   (: (@ $f (#+ $x $t)) (≜ $f (#+ $x $t) $ny)))))
         ;; Output result
         (, (MkBudget $sizep (min $depthi (min $depthc $depthp)))
            (: (ind $prfi (@ $f $x) (@ $f (#+ $x $t)))
               (≞ (→ (fibre $y $f) (lead $t $f))
                  (updateDir $ny (Dirichlet $ty $α))))))
       ;; Not enough budget
       (empty)))
