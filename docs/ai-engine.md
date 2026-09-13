# AI engine

## Policies

`RandomPolicy` exists as an integration baseline. `HeuristicPolicy` scores only legal actions and currently uses damage, estimated reach, startup, recovery, meter cost, a kill bonus and a few category-specific adjustments.

The score is deliberately small and inspectable. It is not presented as frame-perfect play. Missing move metadata falls back to conservative defaults rather than fabricated values.

## Opponent model

`OpponentModel` uses Laplace-smoothed counts for broad behavior buckets: block, attack, movement, grab, jump, burst and other. The Python implementation can also condition on coarse distance bands after enough observations exist.

This is match behavior only. It does not store names, Steam IDs or profile data.

## Search

`ExpectimaxSearch` is implemented against a simulator protocol. It can score simultaneous own/opponent action pairs when a deterministic simulator is supplied. The project does not yet claim that the live YOMI match can be cloned safely or cheaply enough for this adapter.

Next research order:

1. deterministic one-step state cloning;
2. compare predicted state against the game's own preview result;
3. bounded one-ply expectimax;
4. beam search only if branching cost requires it;
5. deeper search after profiling.

MCTS is not a default. It only becomes useful if the simulator and branching characteristics justify it.
