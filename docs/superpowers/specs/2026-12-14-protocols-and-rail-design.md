# Forklift protocols and the rail terminal

**Why:** choosing a forklift rule should matter in every shift; today `edd` is always the safe answer.

## Protocols (every level)
- Each shift draws one best protocol at random from fifo, edd, nearest and weighted. A replay keeps it.
- The right one, once settled: forklifts drive and handle twice as fast and a pallet earns twice the credits.
  A wrong one: the normal game, no penalty.
- A protocol settles for 10 simulated minutes before the game says whether it matches, so that pressing D four
  times does not give the answer away.
- A clue at the start fits two of the four protocols and is always true.
- Half way through the shift an animated shift manager studies the numbers and suggests a protocol. The
  suggestion is right 30 % of the time (the player's number); the panel says so.
- Old replays run as recorded (no protocol in them). New shifts have new score tables; the old ones stay readable.
- Not in the warehouse and harbour tutorials nor in the menu's demo.

## Rail terminal (a third place beside the warehouse and the harbour)
- Freight trains of four wagons. Each wagon has its own unloading point and squares on the platform.
- Two 53 ft trucks (R1, R2: big loads, seldom) and two vans (R3, R4: small loads, often) collect the cargo.
- Events: a late train, a wagon door that sticks. Market: a faster wagon crew.
- Own menu place, tutorial and scores. Simple shapes stand in for the train until there is a model.

## Approaches considered
1. Extend `HarbourSim` (landing squares, stowing, capacities): chosen, most rules are the same.
2. A new simulation beside it: cleaner names, but doubles every dispatch rule.
3. The warehouse simulation with wagons as doors: no capacities and no platform squares.
