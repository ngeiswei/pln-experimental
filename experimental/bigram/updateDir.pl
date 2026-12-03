% Reversible updateDir for Dirichlet distributions.
%
% updateDir(Evidence, ['Dirichlet', Type, Params], NewDirichlet)
%
% Forward:     Evidence + Params       -> NewParams
% Backward P:  Evidence + NewParams    -> Params
% Backward E:  Params + NewParams      -> Evidence   (needs reversible val2idx/3)
% Enumerate:   NewParams               -> Evidence + Params
% Delay:       otherwise               -> waits for Evidence + Params
%
% The delayed case is what makes it safe to put (updateDir $x (Dirichlet ...))
% in a rule head: if the evidence and old parameters are not known yet, the
% call suspends instead of committing to an arbitrary val2idx/3 case.

replace_at([_|T], 0, V, [V|T]) :- !.
replace_at([H|T], I, V, [H|R]) :-
    I > 0,
    I1 is I - 1,
    replace_at(T, I1, V, R).

find_increment(P, NP, I) :-
    nth0(I, P, A),
    A > 0,
    nth0(I, NP, NA),
    NA =:= A + 1,
    replace_at(P, I, NA, NP).

% Forward: evidence and old parameters known.
updateDir(E, ['Dirichlet', T, P], ['Dirichlet', T, NP]) :-
    nonvar(E), nonvar(P), !,
    current_predicate(val2idx/3),
    val2idx(T, E, I),
    nth0(I, P, A),
    NA is A + 1,
    replace_at(P, I, NA, NP).

% Backward parameters: evidence and new parameters known.
updateDir(E, ['Dirichlet', T, P], ['Dirichlet', T, NP]) :-
    nonvar(E), nonvar(NP), !,
    current_predicate(val2idx/3),
    val2idx(T, E, I),
    nth0(I, NP, NA),
    A is NA - 1,
    A > 0,
    replace_at(NP, I, A, P).

% Backward evidence: old and new parameters known.
% This mode is only as reversible as val2idx/3 itself.
updateDir(E, ['Dirichlet', T, P], ['Dirichlet', T, NP]) :-
    nonvar(P), nonvar(NP), !,
    find_increment(P, NP, I),
    current_predicate(val2idx/3),
    val2idx(T, E, I).

% Enumerate from the new parameters.
updateDir(E, ['Dirichlet', T, P], ['Dirichlet', T, NP]) :-
    nonvar(NP), !,
    nth0(I, NP, NA),
    NA > 1,
    A is NA - 1,
    replace_at(NP, I, A, P),
    current_predicate(val2idx/3),
    val2idx(T, E, I).

% Otherwise delay until evidence and old parameters are known.
updateDir(E, ['Dirichlet', T, P], ND) :-
    when((nonvar(E), nonvar(P)),
         updateDir_forward(E, T, P, ND)).

updateDir_forward(E, T, P, ['Dirichlet', T, NP]) :-
    current_predicate(val2idx/3),
    val2idx(T, E, I),
    nth0(I, P, A),
    NA is A + 1,
    replace_at(P, I, NA, NP).
