# Campaign: a tour of the three levels in every weather, by day and by night

**Why:** the campaign plays only the warehouse; the player wants every level played in every weather, by day and at
night, again and again.

## What the player gets (revised 2026-12-15 by the player: random order, and a day-into-night shift with showers)
- The campaign replaces the Monday-to-Friday week. One round is 21 shifts: the warehouse, the harbour and the rail
  terminal, each with seven shifts:
  1. Day, clear all shift  2. Day, rain all shift  3. Day, snow all shift
  4. Night, clear all shift  5. Night, rain all shift  6. Night, snow all shift
  7. Day into night (14:00-22:00, dark from 19:30), with rain showers at random times in the shift
- The 21 shifts come in a random order, drawn anew each round (fixed by the round's number, so a saved campaign
  resumes in the same order).
- Day shifts run 06:00-14:00. Night shifts run 21:00-05:00, dark from start to finish (dark is 19:30-05:30).
- A shift needs at least one star to move on; a lost shift is played again (the same one).
- Each level keeps its own credits (left x 10 + stars, as now) and market upgrades between its shifts, since each
  place has its own market. The first shift of a level in a round starts with the level's starting credits.
- After the 21st shift a new round starts, one step harder: round 1 easy, round 2 normal, round 3 and later rush hour.
- The campaign page shows the round, the three levels with their seven shifts each (stars and score when played,
  the next one marked), the next shift's carried credits, the round's score (sum of its shifts) and the best round.
- Shift names say "Night shift" for a start from 20:00.

## Approaches
1. **The same Campaign object, with the shift list made from levels x six shifts (chosen):** the save file, the
   carry-over, the results screen and the menu keep working with new texts; least new code.
2. A campaign per level, chosen in the menu: does not tour the levels as asked.
3. Custom shifts in the library strung together: the library has no order or carry-over; much more new code.

## Calls made by the builder
- The save file keeps its keys ("week" is the round, "day" the shift index). An old save whose day is past the
  Monday-Friday week is read as is: the index is clamped, so at worst the player resumes at a warehouse shift.
- Seeds: round * 100 + the shift's number in the list + 1, so every shift has its own fixed seed.
- Showers: a new forced weather "showers": the random spells of the normal plan, all of them rain.
- The 21:00 start needs no simulation change: the clock already runs past midnight and darkness uses the hour mod 24.
