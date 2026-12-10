% Sampling of data points from distributions, in the spirit of nuPLN.
%
% sampleDist(Seed, F, X, Dist, Y)
%
%   Y is sampled from Dist, the distribution of (F X).  The random
%   draw is obtained from a data seed computed by hashing
%   (Seed, F, X):
%
%   data seed = hash(world seed = Seed, function = F, input = X)
%
%   As in lib_nupln.pl, a world seed is combined with the content of
%   the query to obtain a data seed, which is then used to seed the
%   random generator.  Unlike lib_nupln.pl, the previous global random
%   state is not mixed in, so that the outcome is a pure function of
%   Seed, F and X: it does not depend on the evaluation order and is
%   reproducible across runs.  The global random state is preserved
%   anyway, so that sampling here does not disturb the rest of the
%   program.
%
% Supported distributions:
%
%   (Dirac Y)             -> always samples Y;
%   (Dirichlet T Alpha)   -> samples a value of type T with probability
%                            Alpha_i / sum(Alpha), i.e. according to the
%                            posterior predictive of the Dirichlet.
%
% The outcome is looked up from the index with val2idx/3, so the same
% val2idx/3 relation used by updateDir.pl must be available.

:- use_module(library(random)).

%%%%%%%%%%%%%%%%%%%%%%%
%% Dispatch          %%
%%%%%%%%%%%%%%%%%%%%%%%

sampleDist(Seed, F, X, Dist, Y) :-
    nonvar(Seed),
    nonvar(F),
    nonvar(X),
    nonvar(Dist), !,
    sampleDist_(Dist, Seed, F, X, Y).

sampleDist_(['Dirac', V], _, _, _, Y) :- !,
    Y = V.

sampleDist_(['Dirichlet', T, Alpha], Seed, F, X, Y) :- !,
    dirichlet_sample(T, Alpha, Seed, F, X, Y).

%%%%%%%%%%%%%%%%%%%%%%%
%% Dirichlet         %%
%%%%%%%%%%%%%%%%%%%%%%%

% Draw Y from the categorical distribution induced by the parameters.
dirichlet_sample(T, Alpha, Seed, F, X, Y) :-
    is_list(Alpha),
    sum_list(Alpha, Total),
    Total > 0,
    data_uniform(Seed, F, X, R),
    Threshold is R * Total,
    pick_index(Alpha, 0, Threshold, I),
    current_predicate(val2idx/3),
    val2idx(T, Y, I).

% pick_index(+Weights, +Index, +Threshold, -I)
%
%   I is the smallest index such that the sum of the weights up to and
%   including I is greater than Threshold.
pick_index([W|Ws], I, T, R) :-
    (   T < W
    ->  R = I
    ;   T1 is T - W,
        I1 is I + 1,
        pick_index(Ws, I1, T1, R)
    ).
% Floating point fallback: pick the last index.
pick_index([], I, _, R) :- R is I - 1.

%%%%%%%%%%%%%%%%%%%%%%%
%% Random draw       %%
%%%%%%%%%%%%%%%%%%%%%%%

% Draw a float in [0.0, 1.0) from a generator seeded by the data seed
% hash(Seed, F, X).  The previous global random state is restored, so
% that the draw is a pure function of (Seed, F, X).
data_uniform(Seed, F, X, R) :-
    term_hash(sample_seed(Seed, F, X), H),
    getrand(OldState),
    set_random(seed(H)),
    random(R),
    setrand(OldState).
