;; Bigram training and inference as forms of reasoning.

;; nuPLN vocabulary:
;;
;; Dirichlet: Represents a Dirichlet distribution.
;;
;; Dirac: Represents a Dirac delta distribution.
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
;; ev: Represents the axiom name of an evidence.  So (ev f x) is the
;;     name of the axiom encoding the evidence corresponding to the
;;     observation of the outcome of f applied to x.
;;
;; ips: Construct an Indicator Predicate from a Singleton.  For
;;      instance (ips 42) corresponds to the predicate that is True on
;;      42 and False everything else.
;;
;; ≞: Associates a distribution to a statement, forming a judgment.
;;
;; ≜: Represents the record of function f mapping input x to output y.
;;    So (≜ f x y) indicates that (f x) evaluates to y.  The unicode
;;    character ≜ has been chosen because it is consistent with the
;;    idea of definitional equality, and the triangle above the equal
;;    sign can evoke a Dirac delta, also consistent with the idea that
;;    the distribution of the output of (f x) is y for sure.  One
;;    could also probably use (≞ (→ (ips x) f) (Dirac y)) instead,
;;    however (≜ f x y) remains simpler.  On the other hand the
;;    implication notation could be used more directly for deductive
;;    reasoning.  This remains to be determined.

;; Currently disabled because it substantially slows down chaining.
;; But one should be carefuly with this because, when disabled, it can
;; make the backward chainer can produce unsound results in some
;; cases.
;;
;; ;; Enable occurs check to detect cycles in unification (note that it
;; ;; returns a variable, this is normal)
;; !(translatePredicate (set_prolog_flag occurs_check True))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; ;;;;;;;;;;;;;;;;;;;;;; ;;
;; ;; Backward chainer ;; ;;
;; ;;;;;;;;;;;;;;;;;;;;;; ;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;;;;;;;;;;;;;;;;;;;;;;
;; Evidential Order ;;
;;;;;;;;;;;;;;;;;;;;;;

;; TODO: eventually we want to define ev< as a set of inference rules

;; Check that $lp is less than $rp according to the evidential order.
;;
;; The evidential order operates over proofs and is defined as
;; follows:
;;
;; - Base cases:
;;
;;   - If $lp is a symbol then $lp ev< $rp
;;   - If $x @< $y then (ind $rec (ev $f $x) $pre) ev< (ev $f $y)
;;
;; - Recursive steps:
;;
;; - If $lp ev< $rp then:
;;   - (sdd $prf $lp) ev< $rp
;;   - (sdd $lp $prf) ev< $rp
;;   - (lei $lp) ev< $rp
;;   - (smp $seed $lp) ev< $rp
(= (ev< $lp $rp)
   (case (get-metatype $lp)
     (;; If $lp is a symbol then $rp is greater than $lp
      (Symbol True)
      ;; Otherwise if $lp is an expression then open it up to look at
      ;; the evidence inside it
      (Expression
       (case (, $lp $rp)
         (;; If $lp is (ind ... (ev $f $x) ...) and $rp is (ev $f $y)
          ;; then $x must be less $y
          ((, (ind $rec (ev $f $x) $pre) (ev $f $y)) (@< $x $y))
          ;; If $lp is (sdd $prf $prfi) or (sdd $prfi $prf) then $lp is
          ;; less than $rp if one of its premises is
          ((, (sdd $prf $prfi) $rp) (or (ev< $prf $rp) (ev< $prfi $rp)))
          ;; If $lp is (lei $prfi) then $lp is less than $rp if $prfi is
          ((, (lei $prfi) $rp) (ev< $prfi $rp))
          ;; If $lp is (smp $seed $prfi) then $lp is less than $rp if
          ;; $prfi is
          ((, (smp $seed $prfi) $rp) (ev< $prfi $rp))
          ;; Otherwise
          ($else False)))))))

;;;;;;;;;;;;;;;;;;;;;;
;; Update Dirichlet ;;
;;;;;;;;;;;;;;;;;;;;;;

;; Update Dirichlet distribution given new piece of evidence $x.
;;
;; This is backed by a Prolog relation (see updateDir.pl) rather than a
;; MeTTa function, so that it can:
;;   - run forward when the evidence and old parameters are known,
;;   - run backward when the evidence and new parameters are known,
;;   - run backward when the old and new parameters are known (provided
;;     the val2idx/3 mapping is itself reversible),
;;   - enumerate the possible evidence/old parameters from new parameters,
;;   - suspend in rule heads until its inputs are known, instead of
;;     committing to an arbitrary first case.
!(import! &self (library lib_import))
!(import_prolog_functions_from_file "./updateDir.pl" (updateDir))
!(import_prolog_functions_from_file "./sample.pl" (sampleDist))
!(import_prolog_functions_from_file "./matchRel.pl" (matchRel))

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

;; The recursive steps are moved above the base cases to force the
;; backward chainer to recurse deeper first in the PeTTa backend.
;; This has the effect of having the backward chainer actually
;; carrying out induction when its called is wrapped by `once`.

;; Recursive steps

;; Specialized induction rule for bigram.  This induction rule is
;; ultra specialized.  The right way to do it would be to convert on
;; the fly
;;
;; (: (ev tk (+ x 1)) (≜ tk (+ x 1) y))
;;
;; into
;;
;; (: ... (≜ (lead 1 tk) x y))
;;
;; and fallback on the more regular induction.  It would become even
;; more regular if
;;
;; (≜ f x y)
;;
;; were represented by
;;
;; (≞ (→ (ips x) f) (Dirac y))
;;
;; this would map straight into regular induction as per PLN or NAL.
(= (bc $kb
       (MkBudget $size $depth)
       (: (ind $prfi (ev $f $x) (ev $f (#+ $x $t)))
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
              ((, (MkBudget $sizec $depthc) (: (ev $f $x) (≜ $f $x $y)))
               (bc $kb
                   (MkBudget (+ $sizei 1) (- $depth 1))
                   (: (ev $f $x) (≜ $f $x $y))))
              ;; Make sure that $prfi is less that (ev $f $x) according
              ;; to the evidential order
              (True (ev< $prfi (ev $f $x)))
              ;; Recurse on predicted data point
              ((, (MkBudget $sizep $depthp)
                  (: (ev $f (#+ $x $t)) (≜ $f (#+ $x $t) $ny)))
               (bc $kb
                   (MkBudget (+ $sizec 1) (- $depth 1))
                   (: (ev $f (#+ $x $t)) (≜ $f (#+ $x $t) $ny)))))
         ;; Output result
         (, (MkBudget $sizep (min $depthi (min $depthc $depthp)))
            (: (ind $prfi (ev $f $x) (ev $f (#+ $x $t)))
               (≞ (→ (fibre $y $f) (lead $t $f))
                  (updateDir $ny (Dirichlet $ty $α))))))
       ;; Not enough budget
       (empty)))

;; Specialized sampling rule
;;
;; (seed SEED)
;; (≞ (→ (ips $x) $f) $d)
;; |-
;; (≜ $f $x $y)
;;
;; where $y is sampled from $d using the data seed obtained by
;; combining SEED with the content of $f and $x (see sample.pl).
(= (bc $kb (MkBudget $size $depth) (: (smp $seedprf $distprf) (≜ $f $x $y)))
   ;; (trace! (👁 bc $kb (MkBudget $size $depth) (: (smp $seedprf $distprf) (≜ $f $x $y)))
   (if (and (<= 3 $size) (<= 2 $depth))
       ;; Enough budget
       (let* (;; Recurse on seed
              ((, (MkBudget $seedsize $seeddepth) (: $seedprf (seed $seed)))
               (bc $kb (MkBudget (- $size 2) (- $depth 1)) (: $seedprf (seed $seed))))
              ;; Recurse on distribution
              ((, (MkBudget $distsize $distdepth)
                  (: $distprf (≞ (→ (ips $x) $f) $d)))
               (bc $kb
                   (MkBudget (+ $seedsize 1) (- $depth 1))
                   (: $distprf (≞ (→ (ips $x) $f) $d))))
              ;; Sample $y from $d with $seed, $f and $x
              ($y (sampleDist $seed $f $x $d)))
         ;; Output result
         (, (MkBudget $distsize (min $seeddepth $distdepth))
            (: (smp $seedprf $distprf) (≜ $f $x $y))))
       ;; Not enough budget
       (empty)))
   ;; )

;; Generic unary rule (using relational match)
;;
;; (-> $a $b)
;; $a
;; |-
;; $b
(= (bc $kb (MkBudget $size $depth) (: ($f $x) $b))
   (if (and (<= 2 $size) (<= 2 $depth))
       ;; Enough budget
       (let* (;; Get rule from $kb.  matchRel is used instead of match
              ;; so that the conclusion of the rule can contain clpfd
              ;; expressions, such as the (≜ $f (#+ $x $t) $y) of the
              ;; lead elimination rule, and still be matched against a
              ;; concrete index (see matchRel.pl).
              ((: $f (-> $a $b)) (matchRel $kb (: $f (-> $a $b)) (: $f (-> $a $b))))
              ;; Recurse on premise
              ((, (MkBudget $xsi $xde) (: $x $a))
               (bc $kb (MkBudget (- $size 1) (- $depth 1)) (: $x $a))))
         (, (MkBudget $xsi $xde) (: ($f $x) $b)))
       ;; Not enough budget
       (empty)))

;; Generic binary rule (using relational match)
;;
;; (-> $a₁ $a₂ $b)
;; $a₁
;; $a₂
;; |-
;; $b
(= (bc $kb (MkBudget $size $depth) (: ($f $x₁ $x₂) $b))
   (if (and (<= 3 $size) (<= 2 $depth))
       ;; Enough budget
       (let* (;; Get rule from $kb, see the comment in the generic
              ;; unary rule about matchRel
              ((: $f (-> $a₁ $a₂ $b))
               (matchRel $kb (: $f (-> $a₁ $a₂ $b)) (: $f (-> $a₁ $a₂ $b))))
              ;; Recurse on first premise
              ((, (MkBudget $xs₁ $xd₁) (: $x₁ $a₁))
               (bc $kb (MkBudget (- $size 2) (- $depth 1)) (: $x₁ $a₁)))
              ;; Recurse on second premise
              ((, (MkBudget $xs₂ $xd₂) (: $x₂ $a₂))
               (bc $kb (MkBudget (+ $xs₁ 1) (- $depth 1)) (: $x₂ $a₂))))
         (, (MkBudget $xs₂ (min $xd₁ $xd₂)) (: ($f $x₁ $x₂) $b)))
       ;; Not enough budget
       (empty)))

;; Base case
(= (bc $kb (MkBudget $size $depth) (: $x $a))
   ;; (trace! (👁 bc [base] $ab (MkBudget $size $depth) (: $x $a))
   (if (and (<= 1 $size) (<= 1 $depth))
       ;; Look for $x within the axiom base
       (match $kb (: $x $a) (, (MkBudget (- $size 1) (- $depth 1)) (: $x $a)))
       (empty)))
   ;; )

;;;;;;;;;;;;;
;; Helpers ;;
;;;;;;;;;;;;;

;; Total concentration of a distribution, i.e. the sum of all
;; parameters.  We use the term concentration instead of count
;; because, unlike count in PLN, the prior parameters are included.
(= (totalConcentration (Dirichlet $ty $α)) (foldl-atom $α 0 +))

;; Get the first component of a pair
(= (getFst (, $x $y)) $x)

;; Get the second component of a pair
(= (getSnd (, $x $y)) $y)

;; Get the inhabitant of a type
(= (getInhabitant (: $x $a)) $x)

;; Get the type of a type of relation
(= (getType (: $x $a)) $a)

;; Get the distribution of a PLN judgment
(= (getDist (≞ $stmt $dist)) $dist)

;; Get total concentration of a result for the backward chainer, of
;; the form
;;
;; (, BUDGET (: PROOF (≞ STATEMENT DISTRIBUTION)))
(= (getBcTotalConcentration (, $budget (: $prf (≞ $stmt $dist))))
   (totalConcentration $dist))

;; Given results of a backward chaining query, return the result whose
;; distribution has the highest total count.
(= (maxargTotalCount $results)
   (let* (($tcs (map-atom $results $result (getBcTotalConcentration $result)))
          ($maxtc (max-atom $tcs))
          ($best (filter-atom $results $result
                              (== $maxtc (getBcTotalConcentration $result)))))
     (car-atom $best)))
