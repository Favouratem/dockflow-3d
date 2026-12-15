# Campaign Tour Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The campaign tours the warehouse, harbour and rail terminal, six shifts each (clear, rain, snow by day,
then the same at night), and starts a harder round after the last.

**Architecture:** `Campaign` keeps its save file and carry-over; its fixed week becomes a shift list built from
three levels x six shifts, and each shift's options name the level's layout, start hour and forced weather.
`SimView.start` already honours `layout`, `start` and `weather`; the menu and results screen only change texts.

**Tech Stack:** Godot 4.7.2, GDScript; the project's own test runner (`tests/*.gd`, run by the scratchpad's `t.sh`).

**Spec:** `docs/superpowers/specs/2026-12-15-campaign-tour-design.md`

## Global Constraints
- Order per level: day clear, day rain, day snow, night clear, night rain, night snow.
- Levels in order: warehouse, harbour, rail terminal. 18 shifts per round.
- Day start 6 (06:00-14:00); night start 21 (21:00-05:00).
- Difficulty: round 1 easy, round 2 normal, round 3 and later rush_hour.
- Credits (x 10 + stars) and upgrades carry to the next shift of the same level only; the first shift of a level starts fresh.
- One star needed to move on; a lost shift is replayed.
- Seed: round * 100 + shift + 1.
- Commits carry no Claude attribution lines; Claude does not push.

## Review Focus
- An old save from the Monday-Friday week (day 0..5, five days in `days`): it loads without errors and the page shows a valid next shift.
- The harbour and rail have no floodlights in their market, or a different one: carrying a warehouse upgrade into the harbour must never happen.
- A night shift's clock and the fleet dashboard show 21:00 .. 05:00 and "Night shift", not "Late shift".
- The campaign page lists 18 shifts: it must still fit the menu at 1280x720.
- Results after the last rail shift say the round is done and show the round score.

---

### Task 1: The shift list and its options

**Files:**
- Modify: `scripts/game/campaign.gd`
- Test: `tests/test_campaign_replay.gd` (replace `test_the_campaign_week`)

**Interfaces:**
- Produces: `Campaign.LEVELS: Array[Dictionary]` `{"key": "warehouse"|"harbour"|"rail", "name": String, "layout": Dictionary}`
  (layout `{}`, `HarbourLayout.DATA`, `RailLayout.RAIL_DATA`);
  `Campaign.SHIFTS: Array[Dictionary]` `{"level": int, "name": String, "title": String, "start": int, "weather": String}`, 18 entries, built by `static func _shifts()`;
  `static func difficulty_for(round: int) -> String`;
  `options_for_day(menu_choices) -> Dictionary` now also has `"layout"`; has `"carry"` only when the previous shift is of the same level;
  `round_score` (= old `week_score`), `best_week` kept as the key "best_week" in the file.
  `DAYS` is removed; callers use `SHIFTS`.

- [ ] **Step 1: Write the failing test `test_the_campaign_tour`**

```gdscript
var c := Campaign.new()
check(Campaign.SHIFTS.size() == 18)
check(Campaign.SHIFTS[0].weather == "clear" and Campaign.SHIFTS[0].start == 6 and Campaign.SHIFTS[0].level == 0)
check(Campaign.SHIFTS[2].weather == "snow" and Campaign.SHIFTS[3].start == 21 and Campaign.SHIFTS[5].weather == "snow")
check(Campaign.SHIFTS[6].level == 1 and Campaign.SHIFTS[17].level == 2 and Campaign.SHIFTS[17].start == 21)
var first := c.options_for_day({"door": "manual", "rule": "fifo"})
check(first.difficulty == "easy" and first.layout.is_empty() and not first.has("carry") and first.seed == 101)
# a won shift carries into the next shift of the level ...
# (reuse the existing easy-shift sim, credits 123, SPEED 1)
check(c.finish_day(sim) and c.options_for_day({}).carry.credits == 123 * (10 + stars))
# ... but not into the next level
for i in 5: c.finish_day(sim)
var harbour := c.options_for_day({})
check(c.day == 6 and harbour.layout.has("harbour") and not harbour.has("carry"))
check(Campaign.difficulty_for(1) == "easy" and Campaign.difficulty_for(2) == "normal" and Campaign.difficulty_for(5) == "rush_hour")
for i in 12: c.finish_day(sim)
check(c.finished and c.best_week == c.round_score)
c.new_week()
check(c.week == 2 and c.options_for_day({}).difficulty == "normal")
```
Keep the existing lost-shift and multiplier checks. In `test_the_campaign_is_saved`, add: a file with
`{"week": 1, "day": 5, "days": [five entries]}` loads with `day == 5` and `SHIFTS[5]` is valid.

- [ ] **Step 2: Run the tests; expect `test_the_campaign_tour` to fail (no SHIFTS).**

Run: `bash t.sh` from the scratchpad. Expected: failures in test_campaign_replay.gd.

- [ ] **Step 3: Implement in `campaign.gd`:** `LEVELS`, `SHIFTS` (titles like "Harbour: night, snow all shift", names like "Harbour night snow"), `difficulty_for`, `options_for_day` (difficulty from `difficulty_for(week)`, `layout`, carry only when `day % 6 != 0`), `finish_day` unchanged except the carry, `round_score`, `day_lines()` one line per shift with the level as prefix. Update the class comment.

- [ ] **Step 4: Run the tests; all pass.**

- [ ] **Step 5: Commit** `git commit -m "Campaign: a tour of the three levels, six weathers each"` (with Task 2).

### Task 2: Menu, results and the night shift's name

**Files:**
- Modify: `scripts/ui/menu_screen.gd` (`_campaign_page`), `scripts/ui/results_screen.gd` (campaign lines), `scripts/ui/fleet_dashboard.gd` (`shift_name`, operator line), `scripts/view/main.gd` (`_play_day` passes `options.layout` through unchanged; `_on_shift_over` needs no change)
- Test: `tests/test_campaign_replay.gd`

**Interfaces:**
- Consumes: `Campaign.SHIFTS`, `Campaign.LEVELS`, `round_score`, `day_lines()`.
- Produces: `FleetDashboard.shift_name(start_hour, shift_seconds)` returns "Night shift 21:00 - 05:00" for start_hour >= 20.

- [ ] **Step 1: Failing test** `check(FleetDashboard.shift_name(21, 8 * 3600) == "Night shift 21:00 - 05:00")`.
- [ ] **Step 2: Implement:** campaign page title "Campaign: round %d", subtitle naming the tour and the carry rule; the 18 lines in three columns (one per level) so they fit 1280x720; button "Play <name>". Results: "Round %d done! Round score ... (best ...)", "Next: <title>", and "New level: credits start fresh" when the next shift begins a level.
- [ ] **Step 3: Run the tests; all pass. Take screenshots** of the campaign page (`--page=campaign` or W in the menu) and of a night rail shift (`--rail --weather=snow` with start 21 via the campaign), check the clock reads 21:00 and the sky is dark.
- [ ] **Step 4: README:** replace the campaign week paragraph with the tour. Commit.

### Task 3: Whole-game check
- [ ] Run `drive_r.gd` with the player's saves backed up (it does not play the campaign; check nothing else broke), remove the replays it made, check the saves are unchanged.
- [ ] Back up and restore `user://campaign.json` around any manual campaign check.
