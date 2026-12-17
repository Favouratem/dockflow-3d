# Emergency Phone, Arrest and Stretcher Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Emergency services are called by dialling 110 or 112 on an on-screen phone. The police are seen arresting
the thieves, and the medics carry the hurt driver to the ambulance on a stretcher.

**Architecture:**
- A pure `PhoneDial` class turns digits into a reply and a service. An `EmergencyPhone` panel in the HUD shows the
  keypad and talks to `SimView.call_service`, which reuses the existing call functions.
- The two animations are view-only additions to `Responders`, like the crews already there. The simulation, its
  timings and replays don't change.

**Tech Stack:** Godot 4.7.2, GDScript (warnings are errors: no Variant-inferred `:=`), the repo's own test suite
(`bash t.sh [import]` in the scratchpad), numpy and ffmpeg for the phone tones.

**Spec:** `docs/superpowers/specs/2026-12-17-emergency-phone-design.md`

## Global Constraints

- Numbers: **110** police; **112** fire brigade and ambulance, which always asks "Feuer oder Rettungsdienst?"
  (choices **Feuer**, **Rettungsdienst**).
- Wrong number: "Kein Anschluss unter dieser Nummer". German lines carry English below them.
- No change to the simulation's rules, prices (`fire_call_cost` 40, `ambulance_cost` 30, `police_cost` 30) or
  timings. Old replays must still replay identically.
- The phone exists only where `sim_view.brigade`/`responders` are wired (the warehouse), never at the harbour or the
  rail terminal.
- The phone opens with **H** (unused during a shift). While it's open it takes digits, Enter, Backspace and Esc
  before the shift's own keys.
- Models keep their own colours. The thief is `assets/models/people/egg-poacher.glb`, which has no animations and
  borrows the police officer's (like the firefighter).
- No Claude attribution in commits. Commit locally; the user pushes.

## Review Focus

- **Calling twice or with too few credits:** the phone answers as the building click does ("on its way", "costs X,
  you have Y") and charges nothing more. Test: `test_the_phone_answers_like_the_buildings`.
- **A replay, the demo or a finished shift:** the phone must not open or act (`SimView` ignores input there).
  Test: `test_the_phone_stays_shut_in_a_replay`.
- **The phone open while the game's own keys are pressed:** digits go to the phone, not to speed or the market.
  Esc closes the phone, not the shift. Test: `test_open_phone_takes_the_digits`.
- **A new shift or restart in the middle of an arrest or a carry:** `Responders.reset()` hides the thieves, the
  stretcher and the patient, and puts every crew back home. Test: `test_reset_clears_the_arrest_and_the_carry`.
- **The police arriving while the thieves are mid-way with a pallet:** the hands-up and lead-away script starts from
  wherever each thief is standing. Covered by `test_caught_thieves_are_led_to_the_car`.

---

### Task 1: The phone

**Files:**
- Create: `scripts/ui/phone_dial.gd` (pure logic), `scripts/ui/emergency_phone.gd` (the panel), `tools/make_phone_sounds.py`
- Modify: `scripts/ui/hud.gd` (owns the panel, a phone button), `scripts/view/sim_view.gd` (H key, `call_service`,
  banner text), `scripts/ui/fleet_panel.gd` ("Injured: dial 112"), `scripts/game/tutorial.gd` (last step's text),
  `assets/audio/sounds.json` and `generated.json`
- Test: `tests/test_phone.gd`

**Interfaces:**
- Produces: `class_name PhoneDial` (RefCounted)
  - `static func dial(number: String) -> Dictionary` returns `{service: "police"|"ask"|"", de: String, en: String}`.
    - "110" → police, de "Polizei, Notruf", en "Police emergency line"
    - "112" → ask, de "Feuerwehr und Rettungsdienst. Feuer oder Rettungsdienst?", en "Fire and rescue. Fire or ambulance?"
    - anything else → "", de "Kein Anschluss unter dieser Nummer", en "There is no line at this number"
- Produces: `SimView.call_service(service: String) -> String`
  - service is "fire", "ambulance" or "police".
  - Returns the reply (the "on its way", "costs X" and "nobody needs it" lines the click functions already say).
  - It sends the service exactly as `_call_brigade` / `_call_ambulance` / `_call_police` do. Refactor those three to
    build their line through it, so a click and a call say the same.
- Produces: `class_name EmergencyPhone extends PanelContainer`
  - `signal call_requested(service: String)`
  - `func open_phone()`, `func close_phone()`, `var is_open: bool`
  - `func press(key: String)`: "0".."9", "call", "hangup", "back", "feuer", "rettung"
  - `func answer(text: String)`: shows SimView's reply under the dispatcher's line

- [ ] **Step 1: Write the failing tests** in `tests/test_phone.gd`
  - `test_the_numbers`: `PhoneDial.dial("110").service == "police"`, `dial("112").service == "ask"`,
    `dial("911").service == ""` and its de text is "Kein Anschluss unter dieser Nummer", `dial("").service == ""`.
  - `test_112_asks_fire_or_ambulance`: a phone, press 1,1,2,call. Assert no signal yet and the Feuer/Rettungsdienst
    buttons visible. Then press "rettung", and assert `call_requested` was emitted once with "ambulance".
  - `test_the_phone_answers_like_the_buildings`: a warehouse SimView with an injured forklift. The first
    `call_service("ambulance")` charges `ambulance_cost`. The second returns "The ambulance is on its way" and the
    credits don't change. With 0 credits it returns "The ambulance costs 30 credits, you have 0".
  - `test_open_phone_takes_the_digits`: phone open. A KEY_2 event doesn't change `sim_view.speed`, and KEY_ESCAPE
    closes the phone without leaving the shift.
  - `test_the_phone_stays_shut_in_a_replay`: a SimView playing a replay. KEY_H leaves `hud.phone.is_open` false.
- [ ] **Step 2: Run** `bash t.sh` and expect these tests to fail (PhoneDial not found).
- [ ] **Step 3: Implement** `PhoneDial`, `EmergencyPhone` and `SimView.call_service`.
  - **The panel:** bottom-right above the dashboard, styled with `UiTheme`. It has:
    - a display line of up to 6 digits;
    - a 3×4 keypad, then call (green) and hang-up (red);
    - the dispatcher's German line in bold with the English in a dim line under it.
  - **The phone button** sits beside the speed label, with the H key on its tooltip.
  - **SimView wiring:**
    - H (only when `responders != null` and not demo/replay/finished) toggles the phone.
    - While it's open, `_key` gives digits, KP digits, Enter, Backspace and Esc to `phone.press` first.
    - `call_requested` goes to `call_service`, which then `phone.answer`s.
  - **Banner, fleet panel and tutorial text:**
    - "Click the FIRE STATION to call the brigade" → "Dial 112 (H) for the fire brigade".
    - "Click the HOSPITAL to call an ambulance" → "Dial 112 (H) for an ambulance".
    - "Click the POLICE station" → "Dial 110 (H) for the police".
    - The tutorial's last step says to dial 112 and choose Feuer.
- [ ] **Step 4: Make the phone sounds** with `tools/make_phone_sounds.py`. No paid generation.
  - It writes `assets/audio/sfx/phone_key.ogg`: a DTMF-like 0.12 s beep.
  - It writes `phone_ring.ogg`: the German ring-back, 425 Hz, 1 s on, 4 s off, one cycle.
  - It writes `phone_pickup.ogg`: a 0.05 s click.
  - It adds their `sounds.json` entries and `generated.json` records (origin "synthesised").
  - `EmergencyPhone` plays them through `Sounds` when present.
- [ ] **Step 5: Run** `bash t.sh import` and expect all tests to pass.
- [ ] **Step 6: Check in the game.** Take a `--injure` screenshot with the phone open (add `--phone=112` to `main.gd`'s
  check args to open and dial). Read the screenshot.
- [ ] **Step 7: Commit:** "Emergency phone: dial 110 or 112 (fire or ambulance) to call for help"

### Task 2: The arrest

**Files:**
- Modify: `scripts/view/worker.gd` (`THIEF := "egg-poacher"`, borrows animations, `Pose.HANDS_UP`),
  `scripts/view/responders.gd` (thieves, arrest script, getaway), `README.md`
- Test: `tests/test_people.gd`

**Interfaces:**
- Consumes: `EmergencyCrew.follow`/`go_to`/`come_back` (as they are).
- Produces:
  - `Worker.THIEF`, `Worker.Pose.HANDS_UP` (both upper arms raised, forearms up)
  - `Responders.thieves: Array[Worker]`
  - `Responders.thief_phase: String`: "", "stealing", "caught", "led", "aboard", "escaping"

- [ ] **Step 1: Write the failing tests**
  - Add `Worker.THIEF` to `test_every_model_has_its_animations_and_bones`.
  - `test_caught_thieves_are_led_to_the_car`: a Responders on a TerminalLayout, a sim with a theft and the police
    called. Step `sync` to arrival with a THIEVES_CAUGHT event. Assert `thief_phase == "caught"` and the thieves'
    pose is HANDS_UP. Step on and assert "led", then "aboard" with the thieves hidden, and finally the police car
    leaves.
  - `test_escaped_thieves_drive_off`: after THIEVES_ESCAPED, `thief_phase == "escaping"` and the van moves away from
    the door, then hides.
  - `test_reset_clears_the_arrest_and_the_carry`: after `reset()` the thieves, the van, the stretcher and the patient
    are hidden, and `thief_phase == ""`.
- [ ] **Step 2: Run** `bash t.sh` and expect them to fail.
- [ ] **Step 3: Implement.**
  - **"stealing":** each thief walks the staging cell nearest the theft door ↔ the van's back doors, in pose CARRY
    on the way to the van.
  - **"caught":** both stop and raise their hands; the officers go to them.
  - **"led":** each officer walks beside a thief to the cruiser's door.
  - **"aboard":** the thieves vanish into the car, which drives home with its lights on.
  - **Length:** stretch `ARREST_S` so the whole scene lasts about 6 real seconds at normal speed. Use the same pace
    rule as the medics' `_hurry` if the distances need it.
  - **"escaping":** the thieves run into the van, which drives along the yard to `Surroundings.gate(layout, 1)` and
    out, then hides.
- [ ] **Step 4: Run** `bash t.sh import` and expect all tests to pass.
- [ ] **Step 5: Check in the game** with `--theft --police` screenshots at arrival, about 2 s later and about 4 s
  later.
- [ ] **Step 6: Credit the model in the README.** The file names no author or licence; its name matches a Polyfork
  asset, but say only what the file shows.
- [ ] **Step 7: Commit:** "The police arrest the thieves and take them away; thieves who get away drive off"

### Task 3: The stretcher

**Files:**
- Modify: `scripts/view/responders.gd` (stretcher, patient, carry), `scripts/view/terminal_view.gd`
  (`swap_driver`), `scripts/view/sim_view.gd` (calls `swap_driver` when an injury ends)
- Test: `tests/test_people.gd`

**Interfaces:**
- Consumes: `EmergencyCrew.come_back` along `_medic_paths`, plus `Responders.patient` and `beside`.
- Produces:
  - `TerminalView.swap_driver(forklift: Node3D)` replaces the Driver with the other driver model (PICKER ↔
    APPRENTICE), seated.
  - `Responders.stretcher: Node3D`, which carries a `Worker` lying on it as the patient.
  - `Responders.carrying: bool`

- [ ] **Step 1: Write the failing tests**
  - `test_the_stand_in_is_someone_else`: after `swap_driver`, the Driver's model file differs and it sits at SEAT.
  - `test_the_medics_carry_the_driver_to_the_ambulance`: the injury ends while the medics are out, so `carrying` is
    true and the stretcher is visible between the two medics. Step `sync` until the medics are aboard; the stretcher
    is hidden and the ambulance starts home.
- [ ] **Step 2: Run** `bash t.sh` and expect them to fail.
- [ ] **Step 3: Implement.**
  - **The stretcher:** built from boxes (frame 2.0 × 0.6 m at 0.8 m high, mattress, four small wheels), with a Worker
    of the hurt driver's kind lying on it (rotated flat, pose NONE).
  - **The carry:** when `injured_forklift` turns null and the medics are out, the stretcher appears at the patient's
    spot. Each frame it sits halfway between the two medics, facing along their way, and they walk back in pose
    CARRY.
  - **Loading:** at the van the stretcher hides behind its rear. The van leaves with its siren on (`_siren` while
    driving home carrying a patient).
  - **The stand-in:** SimView calls `terminal.swap_driver` for that forklift when the injury ends.
- [ ] **Step 4: Run** `bash t.sh import` and expect all tests to pass.
- [ ] **Step 5: Check in the game** with `--injure --ambulance` screenshots at the end of treatment, about 1 s later
  and the ambulance leaving.
- [ ] **Step 6: Commit:** "The medics carry the hurt driver to the ambulance on a stretcher; a stand-in takes the
  forklift"

### Task 4: Whole check

- [ ] **Step 1:** Back up the saves and run all tests.
- [ ] **Step 2:** Run `drive_r.gd`. Expect no SCRIPT ERROR, and the results, menu, replays, warehouse and tutorial
  lines all true.
- [ ] **Step 3:** Play an old replay from `replays/`, which must finish with its recorded score (no rule changed).
- [ ] **Step 4:** Remove the test replays and run `diff -rq` against the backup (only shader_cache, logs and vulkan
  may differ).
- [ ] **Step 5:** Have a fresh reviewer read the whole branch, fix what they find, then commit.
