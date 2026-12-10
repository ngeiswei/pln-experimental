% Relational space matching, a drop-in replacement for match/3.
%
%   matchRel(Space, Pattern, Template, Out)
%
% Out is Template with its variables bound by matching Pattern against
% the atoms of Space, just as with (match Space Pattern Template).
%
% Unlike match/3, a function application found in a *stored* atom is
% unified relationally: when a stored subterm is a callable application
% [F|Args] (F a registered PeTTa function, fun/1) and the corresponding
% pattern subterm P is neither a variable nor an application, the
% function is called with P as its output argument, i.e. F(Args..., P),
% instead of being unified structurally.
%
% This is what lets a rule type such as
%
%   (: lel (-> (≜ (lead $t $f) $x $y) (≜ $f (#+ $x $t) $y)))
%
% be matched against (≜ tk 6 $y) by the generic unary rule: the stored
% conclusion contains the clpfd expression (#+ $x $t), so matching it
% against 6 calls '#+'(X, T, 6), which posts the constraint 6 #= X + T.
% The premise proof of the rule then binds X and T, and the constraint
% is checked.  Without this, the generic rule cannot apply lel, because
% the compound (#+ $x $t) never unifies with the number 6.
%
% The function must be defined relationally for this to work: PeTTa's
% #+, #-, #*, #div, #//, #mod, #min, #max are (clpfd), while +, -, *,
% min, max are not (is/2).  When the relational call fails, the subterms
% are unified structurally, so non-relational functions keep the
% behaviour of match/3.
%
% Variables appearing in the pattern are bound as usual, with one
% exception: an attributed variable - in practice a clpfd variable, as
% produced by the relational '#+' call above - may only take an integer.
% Binding it to any other term (typically the unevaluated (#+ $x $t) of
% a stored rule conclusion) makes clpfd's attribute handler throw a type
% error rather than fail, which would abort the whole query.  Such a
% binding is refused instead, so the match simply fails (see bind_var/2).
%
% Caveats: this reads the space's underlying predicate directly, like
% get-atoms/2 in src/spaces.pl, instead of going through space_call/1,
% so it enumerates the whole space (no clause indexing).  Cyclic
% templates are not rejected.

matchRel(Space, Pattern, Template, Out) :-
    matchRel_pattern(Space, Pattern),
    Out = Template.

matchRel_pattern(Space, Pattern) :-
    (   var(Pattern)
    ->  get_atoms_of(Space, Pattern)
    ;   Pattern == [',']
    ->  true
    ;   Pattern = [','|Patterns]
    ->  matchRel_conj(Space, Patterns)
    ;   get_atoms_of(Space, Atom),
        rel_unify(Atom, Pattern)
    ).

% Conjunctive pattern (',' P1 ..., Pn), as supported by match/3
matchRel_conj(_, []).
matchRel_conj(Space, [Pattern|Patterns]) :-
    matchRel_pattern(Space, Pattern),
    matchRel_conj(Space, Patterns).

% get_atoms_of(+Space, -Atom): enumerate the atoms of Space, as
% get-atoms/2 does in src/spaces.pl
get_atoms_of(Space, Atom) :-
    current_predicate(Space/Arity),
    functor(Head, Space, Arity),
    clause(Head, true),
    Head =.. [Space|Args],
    (   Args = ['#primitive', Primitive]
    ->  Atom = Primitive
    ;   Atom = Args
    ).

% rel_unify(+Stored, +Pattern)
rel_unify(Stored, Pattern) :-
    (   var(Pattern)
    ->  bind_var(Stored, Pattern)
    ;   is_list(Stored), Stored = [Fun|Args],
        atom(Fun), fun(Fun),
        nonvar(Pattern), \+ is_list(Pattern)
    ->  (   append(Args, [Pattern], CallArgs),
            Goal =.. [Fun|CallArgs],
            catch(call(Goal), _, fail)
        ->  true
        ;   Stored = Pattern
        )
    ;   is_list(Stored), Stored = [StoredH|StoredT],
        is_list(Pattern), Pattern = [PatternH|PatternT]
    ->  rel_unify(StoredH, PatternH),
        rel_unify(StoredT, PatternT)
    ;   Stored = Pattern
    ).

% bind_var(+Stored, +Pattern)
%
% Bind a variable pattern to a stored subterm, unless the variable is an
% attributed one that cannot legally take that term.  A clpfd variable
% may only be bound to an integer; attempting to bind it to a compound
% such as an unevaluated (#+ $x $t) makes clpfd's attribute handler
% throw a type error (error(type_error(integer, Term), _)) instead of
% failing, which would abort the query.  Refusing the binding makes
% such a match fail normally.
bind_var(Stored, Pattern) :-
    (   attvar(Pattern), nonvar(Stored), \+ integer(Stored)
    ->  fail
    ;   Stored = Pattern
    ).
