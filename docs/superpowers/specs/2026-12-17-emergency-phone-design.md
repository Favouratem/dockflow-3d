# Emergency phone, arrest and stretcher: design

## Intent

Calling for help should feel like a real emergency call in Germany. The player dials the real numbers on a phone,
and doesn't just click a building. It also teaches the numbers: **110** for the police, **112** for the fire brigade
and the ambulance. The two new animations show what each call achieves. The police take the thieves away, and the
medics carry the hurt driver to the ambulance.

## Goals

- A phone on the shift screen. It opens with a click on its button or the **H** key.
- A keypad: digits 0–9, a green call button and a red hang-up button. The player can click it or type the digits on
  the keyboard (number row and number pad, Enter to call, Backspace to delete, Esc to hang up).
- **110:** "Polizei, Notruf". The police come if there are thieves, for the usual price (`police_cost`).
- **112:** "Feuerwehr und Rettungsdienst. Feuer oder Rettungsdienst?" Two buttons follow, **Feuer** (fire) and
  **Rettungsdienst** (ambulance). They send the fire brigade (`fire_call_cost`) or the ambulance (`ambulance_cost`).
  It asks every time, the way a real dispatcher does.
- **Any other number:** "Kein Anschluss unter dieser Nummer". It's free.
- **The right number with nothing going on** (or with the service already on its way): the dispatcher says so, and
  nothing is charged. The same goes for too few credits: it says how much is needed.
- Every German line has its English below it.
- Ringing and pickup sounds come from `sounds.json` (the usual generated or imported sounds).
- The banner says "Dial 112" or "Dial 110" instead of "Click the FIRE STATION / HOSPITAL / POLICE".
- **The tutorial:** the fire step asks the player to dial 112 and choose Feuer.
- **The arrest:**
  - While a theft goes on, two thieves (the player's thief model) carry pallets from the staging area to their van at
    the exit door.
  - When the police pull up, the officers run to them and the thieves put their hands up.
  - Each officer walks a thief to the police car. The thieves get in, and the car drives off with its lights on.
  - If the thieves escape, they jump into the van, which drives away out of the yard gate.
  - About 6 seconds at normal speed.
- **The stretcher:**
  - When the treatment ends, the medics put the driver on a stretcher and carry it out the way they came in.
  - They load it into the ambulance, the back doors close, and the ambulance drives to the hospital with its siren on.
  - The stand-in at the forklift is a different worker model from the hurt driver.

## Non-goals

- No real calls, ever: the phone is a game control.
- No change to the rules, prices or timings, so scores and replays stay exactly as they are.
- The buildings stay clickable as before.
- No phone at the harbour or the rail terminal, because they have no emergencies.

## Anti-goals

- The phone must never cover the alert it answers, or take keys the shift already uses (see `sim_view.gd`'s keys).
- The animations must never hold up the game: the simulation doesn't wait for them.
- A wrong number must never cost credits or send anyone.

## Approaches

1. **A phone panel on the screen (chosen).** A small panel the HUD draws, which calls the existing `_call_brigade`,
   `_call_ambulance` and `_call_police`. It's always readable at any camera zoom, and it's quick to use mid-shift.
2. **A phone in the 3D world** (on the shift manager's desk, clicked to pick up). It's more charming, but it's hard to
   read when zoomed out and slow in a busy shift.
3. **Animations as simulation states** (arrest and carry steps that the simulation waits for). That would change
   timings, scores and old replays, which the non-goals rule out. So the animations are view-only, like the crews
   today (`EmergencyCrew`, `Responders`).

## How it fits

- **The phone:** a new `scripts/ui/emergency_phone.gd`, owned by the HUD. It emits `call_requested(service)` with
  `"police"`, `"fire"` or `"ambulance"`. `SimView` answers with the existing call functions and their messages, so the
  phone shows the same "costs X, you have Y" and "on its way" replies.
- **The arrest:** `Responders` gains two thieves (`Worker.make(THIEF)`). On a theft they shuttle between a staging
  cell and the van's back doors. Then, on `THIEVES_CAUGHT`, they follow a short script: hands up, led to the cruiser,
  aboard. `ARREST_S` grows to fit.
- **The carry:** a `Stretcher` built from boxes. When `injured_forklift` clears, `Responders` shows a patient (the
  hurt driver's model, lying on the stretcher) between the two medics. They walk back along `_medic_paths`, the patient
  disappears into the van, and the van's doors (WheeledModel `open`) close.
- **The stand-in:** `TerminalView` swaps the forklift's driver to the other driver model when an injury ends.

## Left to the builder

- The phone's exact look, within the game's existing UI theme (`UiTheme`).
- Hands-up and carrying poses, added to `Worker.Pose` and its `Limbs`.
- The sounds' wording in `sounds.json`.

## Waiting on

- The thief model from the player (a Polyfork-style rigged glb with Idle/Walk/Run). It goes in
  `assets/models/people/`.
