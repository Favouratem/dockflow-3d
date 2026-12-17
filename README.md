# DockFlow 3D

The DockFlow cross-dock game in 3D with an isometric camera, built in Godot 4.7.
It runs the 2D Python version's simulation, ported rule for rule to GDScript, in a hall with the 2D game's floor plan,
in a small town of about 320 m.

A shift runs from 06:00 to 14:00. Trucks bring pallets to the four delivery doors; each pallet must reach the
exit door of its route before that route's truck leaves. Forklifts do the carrying, their batteries run down,
doors jam and forklifts break down. Loaded pallets earn credits, which pay for charging, repairs and the market.
New in 3D: the weather changes during the shift (rain drains batteries faster, snow jams doors more often),
and once you have more than 50 credits a dock door can catch fire; dial 112 on the emergency phone (H) or click the FIRE STATION to send its fire engine.
The grade (0 to 3 stars) counts the on-time rate and the trucks still waiting at 14:00, as in the 2D game.

## Run

Open the folder in Godot 4.7 and press F5, or run this from the command line:

```
godot --path .
godot --path . -- --difficulty=rush_hour --seed=2 --doors=manual --rule=fifo
```

The first command opens the main menu over the live warehouse, with the camera slowly circling. The second starts
a shift with those choices at once.

**Main menu**: the DockFlow logo (`assets/ui/logo.png`) and the menu buttons on the left, over the live town
(a demo shift plays on, the camera circling), and on the right the shift setup (as the 2D game): Up/Down choose
a row and Left/Right change it: difficulty (Easy, Normal,
Rush hour), door control (manual, FCFS, greedy, Hungarian), forklift rule (FIFO, EDD, nearest, weighted) and
random events (on, off). Enter starts the shift in place, H shows the high scores, W the campaign, C your own terminals and shifts, V the replays,
S the settings (sound, volumes, start speed, player name), T the tutorial page, Esc the quit page. One click on a menu
button opens its page on the right; a double click runs it at once (Start shift, Campaign: its next shift, Tutorial,
Replays: the newest, Quit). The page's card always stays right of the logo and the menu buttons.

**Campaign** (W): a tour of the warehouse, the harbour and the rail terminal. Each level has seven shifts: by day
(06:00-14:00) in clear sky, rain all shift and snow all shift; at night (21:00-05:00, dark throughout) in the same
three; and from day into night (14:00-22:00) with rain showers at random times. A round's 21 shifts come in a random
order, drawn anew each round. Each level keeps its own credits and market upgrades for its next shift: the credits
left at the end of a won shift are multiplied by 10 plus its stars (200 credits and 2 stars carry 2400 credits). A
shift needs at least one star to move on; a lost shift is played again. The round's score is the sum of its shifts;
the next round is harder (round 1 Easy, round 2 Normal, then Rush hour). Saved in `campaign.json`; a save of the old
Monday-to-Friday week keeps its week number and best score and starts the tour.

**Customise** (C): your own terminals and shifts, played beside the campaign.

- *Terminals* are drawn in the terminal editor (T on the Customise page, or Edit / Copy): pick a tool and click or drag
  on the grid, right button erases. IN doors go in the top wall and exit doors in the bottom one (1 to 8 each, at least
  2 squares apart); staging, forklift bays, inner walls, pillars, the charger and the market go anywhere inside (the
  charger against the right-hand wall). Halls are 18 x 24 m to 54 x 44 m. The right side shows the hall in 3D and what
  still keeps it from being played, with the squares marked. Keys: 1-9 tools, arrows and Space (Delete erases),
  Ctrl+Z / Ctrl+Y, Ctrl+S save, F5 test run (a normal shift on the terminal as drawn, not recorded; Esc goes back to
  the editor), Esc close.
- *Shifts* (N) set the terminal, forklifts, length and start hour, how often trucks come and leave, pallets per truck,
  special cargo, weather, faults, emergencies, driver breaks, starting credits and star goals. Each has its own
  high-score table. 1-9 play them; door control and forklift rule are the ones chosen for Start shift.

Saved as JSON in `layouts/` and `scenarios/` in the user data folder; copy a file there to share it.

**Replays** (V): every finished shift is recorded (`replays/*.json`, the newest 20): its options, seed and the
player's actions with the simulated second of each. The simulation is deterministic, so a replay plays the same
shift again, hands off: 1 2 3 speed, P pause, J last alert, click a forklift to follow it, Esc menu. The results
screen has a Replay button for the shift just played.

**During a shift:**

| Control | Action |
|---|---|
| Arrow keys, right-drag or middle-drag | Pan |
| Mouse wheel | Zoom, from one forklift out to the hall and both truck yards |
| Q / E | Turn the view 90° |
| Home | Back to the hall |
| P or Space | Pause (the pause panel: P resume, R restart, Esc menu) |
| 1 / 2 / 3 | Speed 1x / 2x / 4x (1x: 30 simulated seconds a second, a shift lasts 16 minutes) |
| Click a truck's card in the yard panel, then a free IN door | Dock that truck there (manual doors) |
| A | Doors automatic or manual |
| D | Next forklift rule |
| Click a forklift | Select it (click it again, the floor or Esc to clear) |
| Then an exit door | It only carries pallets for that route |
| Then the charger, or C | Pay and send it to charge (or to repair when broken) |
| F | Free the selected forklift (all of them when none is selected) |
| Click a jammed door | Repair it at once |
| Click the FIRE STATION while a door burns | Call the fire brigade (40 cr): the engine drives over and puts the fire out |
| Click the HOSPITAL when a driver is hurt | Call an ambulance (30 cr): a stand-in driver takes over after the paramedics |
| Click the POLICE station when thieves are in the yard | Call the police (30 cr): the patrol car catches them |
| H, or the Phone button | The emergency phone (German numbers): dial 110 for the police; dial 112, then 1 Feuer (fire brigade) or 2 Rettungsdienst (ambulance). Digits type the number, Enter calls, Backspace deletes, Esc hangs up and closes it. The buildings stay clickable as well; the prices are the same |
| B | Send the selected forklift's driver on break now |
| J | Slide the view to the last alert (fire, jam, breakdown, hurt driver, thieves) |
| G | Follow the selected forklift (pan to stop) |
| K | The fleet dashboard, printed as the front page of an old illustrated paper, "The DockFlow Gazette" (the clock stops while it is open): the fleet at a glance, the battery report, dock activity and the day's tally; a live view of the chosen forklift as a hand-tinted engraving (Up / Down or click a register row; G follow, C charge, B break); the operator and the notices; and the fleet register: each forklift's status, location, battery, pallets loaded by kind (plain, priority, chilled), breaks taken, times its driver was hurt and times it was stuck at a closed exit door with a pallet for that door. K or Esc closes it |
| Shift+K | Hide or show the fleet overview along the bottom: each forklift's status dot, task, battery, operator (break due, tired, on break) and health, and the weather; click a name to select that forklift, View all opens the dashboard |
| M, or click the MARKET kiosk | The market (the clock stops): 1 turbo motors, 2 extra forklift, 3 long-life batteries, 4 yard floodlights (late shift only) |
| R | Restart the shift |
| Esc | Back to the menu |

The game pauses when the window loses focus. At 14:00 the results screen shows the score, the grade, the KPIs
and the high scores (R plays again, Enter or Esc goes back to the menu).

**Tutorial** (T on the menu): the 2D game's 20 steps on a calm practice shift (Easy, manual doors, FIFO, seed 7).
Reading steps stop the clock (Enter goes on); doing steps wait for you to do the thing, with the place to click
marked on the floor. Tab skips a step.

Settings and high scores are saved to `settings.json` and `scores.json` in Godot's user data folder
(`%APPDATA%/Godot/app_userdata/Dockflow3d`); each shift's events are written to `logs/events_game_*.csv` there,
with the 2D game's columns.

**Harbour**: choose Place: harbour in the shift setup. It is the quay in the lake, west of the warehouse.

- Ships wait at anchor and moor one at a time. The crane lifts 4 pallets at a time onto its 8 landing squares and stops
  while there is no room. Forklifts load the vans; when the landing squares get crowded they clear them into staging.
- Each van bay serves one route. A van takes 10 pallets and leaves when it is full or at its deadline; the next one needs
  2 minutes to pull in. A pallet still on the quay at its van's deadline is missed.
- Strong wind stops the crane (3 times as often in rain), and it can break down: click it to repair it. The market sells
  a faster crane. There are no fires, accidents or thieves here. Batteries, breaks, special cargo and stars are as in the
  warehouse. The harbour has its own high scores and a short tutorial (T with the harbour chosen).

**Rail terminal**: choose Place: rail terminal. It stands west of the town, at the end of the south main road.

- Freight trains with four wagons bring the cargo. Each wagon has its own crew and its own three orange squares; a
  wagon whose squares are full waits. One train stands at the platform, the next one waits at the signal.
- R1 and R2 are 53 ft trucks (26 pallets, one an hour); R3 and R4 are vans (10 pallets, one every half hour).
- Trains can run late, and a wagon's door can stick: click the train to repair it. The market sells bigger wagon crews.
- It has its own high scores and a short tutorial (T), which also explains the protocols.

**Forklift protocols**: in every shift, in every place, one of the four forklift rules is the best, drawn at random.

- With the best rule (D changes it) the forklifts drive and handle twice as fast and every pallet earns 2 credits
  instead of 1. Any other rule is the normal game. A rule settles for 10 minutes before the dashboard says whether it matches.
- The clue under the rule fits two of the four rules.
- Half way through the shift the shift manager comes in, studies the numbers and suggests a rule: Y uses it, N does
  not. They are right 30 % of the time.
- Shifts with protocols have their own high-score tables; the older scores are still on the high-scores page.
- With door control on manual you choose the ship: click its card, then the crane.

## Folders

| Folder | Contents |
|---|---|
| `assets/models/forklift`, `trucks`, `terminal`, `props` | 3D models (.glb preferred; .gltf, .fbx, .blend, .obj also import) |
| `assets/textures` | Material textures (albedo, normal, roughness …) |
| `assets/lighting` | HDRI sky maps, light cookies, light settings |
| `assets/vfx` | Particle textures and effect scenes |
| `assets/weather` | Rain, fog, snow textures and settings |
| `assets/audio/music`, `assets/audio/sfx` | Music (.ogg) and sound effects (.wav / .ogg) |
| `docs/reference` | Reference photos and notes |
| `scenes` | Godot scenes (`main.tscn` is the entry scene) |
| `scripts/sim` | The simulation, ported from the Python core (no rendering code) |
| `scripts/view` | Camera, terminal view, rendering |
| `scripts/game` | Settings, high scores, the event log, sounds, the tutorial |
| `scripts/ui` | Menu, HUD (top bar, yard cards, dashboard, market, pause), results |
| `tests` | Simulation tests |

## How it is built

- Custom terminals: `scripts/sim/terminal_layout.gd` reads and checks the saved form (`from_dict`, `problems`),
  `scripts/game/layout_draft.gd` holds the design with its tools and undo, `scripts/ui/layout_editor.gd` is the screen,
  `scripts/game/custom_shift.gd` the shift form's fields and `scripts/game/library.gd` the files. The hall and town are
  built once per scene: for a shift on another terminal `main.gd` loads the scene again (about 0.4 s). Check runs:
  `--layout=file.json`, `--custom=name`, `--editor`.

- Protocols: `scripts/sim/protocol.gd` (the draw, the clue, the advice; off while `ScenarioConfig.protocol_seed` is 0) and
  `scripts/ui/manager_panel.gd` (the shift manager). Check run: `--protocol=n`.
- Rail terminal: `scripts/sim/rail_sim.gd` (a `HarbourSim`), `scripts/sim/rail_layout.gd`, `scripts/view/rail_view.gd`,
  `scripts/view/rail_traffic.gd`, `scripts/game/rail_tutorial.gd`. `scripts/view/rail_models.gd` builds the
  train: a diesel shunter, four flatbed wagons and a goods van (`assets/models/trains`). Check runs: `--rail`,
  `--rail-tutorial=n`, `--crane` (a stuck wagon door).
- Harbour: `scripts/sim/harbour_sim.gd` (the rules, a `Simulation`), `scripts/sim/harbour_layout.gd` (the quay's floor
  plan and place), `scripts/view/quay_view.gd` (the quay and the crane), `scripts/view/harbour_traffic.gd` (ships and
  vans), `scripts/game/harbour_tutorial.gd`. `scripts/view/harbour_models.gd` holds the four vans, one per route
  (table `VANS`), and uses `assets/models/ships/ship.glb` when it exists, a simple shape until then. Check runs: `--harbour`,
  `--harbour-tutorial=n`, `--gust`, `--crane`.
- `scripts/sim/terminal_layout.gd`: the game uses `TerminalLayout.new(4, 4, 24)`, the 2D game's floor plan:
  15 x 16 cells of 2 m, four delivery doors on the north wall and four exit doors on the south, 24 staging slots,
  pillars, the charger and the market. Grid x is world X and grid y is world Z.
- `scripts/view/terminal_view.gd` builds the hall from the Fab models (see Assets): the concrete floor with lane and bay lines,
  6 m walls, garage doors with IN / EXIT signs, pillars with guards, the MARKET kiosk, and shelves, boxes and pallet
  stacks along the walls that block no cell. Walls that face the camera drop to 1.2 m so the floor stays in view.
- `scripts/view/surroundings.gd` builds the fenced site: an asphalt truck yard with concrete aprons in front of each door
  wall, gates, car parks, a small office, signs.
- `scripts/view/world_map.gd` builds the 320 m town around the site after the reference picture: main roads framing
  it, side streets with zebra crossings, sidewalks and lamps, the lake north-west with BIZCORP beside it, the MEGA
  MALL north, the HOSPITAL north-east, the FIRE STATION east, POLICE and a park west, the SCHOOL south-west, houses
  south and a playground south-east.
- `scripts/view/landmarks.gd` fills the blocks: the 100 m BIZCORP tower, mega mall, hospital, fire station, police,
  school with sports courts, apartments, suburban houses, parks with fountains, a playground, and on the lake a
  lighthouse island, yachts and a pier. Each is its own function of simple shapes, so a model can replace it later.
- `scripts/view/instancer.gd` draws repeated models in batches (MultiMesh per chunk), so the city runs at 60 fps.
- `scripts/view/truck_traffic.gd` drives 18 m semi trucks from the map edge along the main road to a queue before the
  gate. When the simulation docks one, it drives through the gate and reverses into its door once the truck leaving
  that door has pulled away; leaving, a truck drives back out to the edge. Inbound trucks use the north main road from
  the west, outbound the south main road from the east.
- `scripts/view/city_traffic.gd` drives light traffic, cars and buses, round the streets as scenery.
- `shaders/` and `scripts/view/materials.gd`: a facade shader that draws a window grid on every floor of any box
  (glass towers, brick, plain walls), animated lake water, tree crowns that sway and vary in colour, and grass ground
  that hides texture repeats from high above.
- `scripts/view/fire_brigade.gd` draws the fire (flames, smoke, a flickering light) and the fire engine, which waits
  at the fire station, drives the streets and the yard gate to the burning door on the simulation's clock, sprays
  water and drives back. `scripts/view/weather_view.gd` draws rain (the Fab rain-streak texture) and snow round the
  view, greys or pales the sky, and lets snow settle on the grass (`shaders/ground.gdshader`).
- `scripts/view/charging_station.gd` builds a compact FORKLIFT CHARGING STATION against the east wall at the 2D
  game's charger cell: canopy and sign, two charging points with charger units, live screens, cables and beacons, a queue box, the
  rules board and a CHARGING OVERVIEW monitor with every forklift's battery.

## The simulation

`scripts/sim` is the 2D game's `dockflow/core` and `dockflow/strategies` in GDScript, with no rendering code:

| File | 2D original |
|---|---|
| `simulation.gd` | `core/simulation.py`: the clock and the step phases (arrivals, random events, recoveries, door assignment, unloading, dispatch, forklift moves, departures, snapshots), charging, repairs, the market, live KPIs and the grade |
| `scenario_config.gd` | `config.py`: every parameter, the Easy / Normal / Rush hour presets and their validation |
| `pallet.gd`, `inbound_truck.gd`, `outbound_truck.gd`, `dock_door.gd`, `forklift.gd` | `core/entities.py` |
| `staging_area.gd`, `arrival_generator.gd`, `kpi_tracker.gd`, `grading.gd`, `market.gd` | `core/layout.py` (StagingArea), `arrivals.py`, `kpi.py`, `grading.py`, `market.py` |
| `pathfinder.gd` | `pathfinding.py`: shortest 4-connected paths (Godot's AStarGrid2D, Manhattan heuristic), with a BFS reference |
| `dispatch_rules.gd`, `door_strategies.gd` | `strategies/`: FIFO, EDD, nearest, weighted; FCFS, greedy and Hungarian (own Kuhn-Munkres solver) |

The rules are the 2D game's, second for second. What differs:

- The random numbers come from Godot's generator, so a seed gives other trucks than in the 2D game (but the same
  ones every time).
- Errors return `false` or `null` (and `push_error`) where Python raises `ValueError`; `ScenarioConfig.errors()`
  lists what is wrong with a configuration.
- `ScenarioConfig.game()` sets up the 3D game: the 2D preset on the 2D floor plan, with the 2D game's forklift speed
  and travel penalty. `tools/balance.gd` plays shifts headless to check it: automatic play gets 2 to 3 stars on Easy
  and Normal, and Rush hour is hard, with FIFO failing it, as in the 2D game.
- One new event, `TRUCK_EMPTY`, tells the view when an emptied inbound truck leaves its door.
- Weather and fires are new, and come with the random events on their own random numbers (so the 2D game's events
  happen at the same moments). Clear spells last about an hour, then 20 to 50 minutes of rain (batteries drain
  75 % faster) or snow (doors jam 3 times as often). While the player has more than `fire_min_credits` (50), a fire
  breaks out at a dock door about every 90 minutes: nothing passes the door, and every 3 minutes the staged pallet
  nearest it burns (a miss). Calling the brigade (`call_fire_brigade`, 40 cr) puts it out 4 minutes later plus
  90 s of spraying; left alone it burns out after 40 minutes. The settings are in `ScenarioConfig`.
  The weather is planned for the whole shift at its start (`weather_plan`, `forecast()`), so the top bar shows a
  forecast ("Rain from 07:28"); `forced_weather` gives one kind all shift, or `showers`: rain spells at random times (the campaign).
- More new rules, each behind its own switch, all off in `ScenarioConfig.make()` (the 2D tests) and on in `game()`:
  - **The clock and the dark** (`start_hour`, `sunset_hour` 19:30, `sunrise_hour`): the late shift runs
    14:00-22:00. After dark unloading takes 60 % longer unless the market's yard floodlights (45 cr) are bought.
  - **Special cargo** (`special_cargo`): 15 % of trucks are reefers whose chilled pallets spoil after 25 minutes in
    staging (a miss); 10 % of other pallets are priority, fetched 15 minutes sooner and worth +5 on the score.
  - **Driver breaks** (`breaks_enabled`): a break of 10 minutes is due every 3 hours (staggered). Past due a
    driver drives at 75 % speed; 30 minutes past due they stop and take it anyway, dropping what they carry. B sends
    a driver early, at a good moment.
  - **Emergencies** (`emergencies`): about every 4.5 hours a driver is hurt and the forklift stops until the
    ambulance (30 cr) has come and gone; about every 4 hours, with 4 or more pallets staged, thieves park at an
    exit and take a staged pallet every 3 minutes for up to 20 minutes, unless the police (30 cr) come first.
  - `act(action, args)` is every player action by name with plain arguments; only actions that worked are
    recorded in `actions`, which is what a replay plays again.

`scripts/view/sim_view.gd` runs the simulation and shows it: forklifts drive along the cells they move each second,
staged pallets stand in their slots coloured by route (as in 2D, a pallet appears in staging when it is unloaded),
labels above the doors show what is docked, each route's departure time and jams ("R1 mm:ss | n" as in 2D), the
claimed pallets and each forklift's path are marked on the floor, and the HUD shows the clock, credits, KPIs and grade. Inbound trucks leave the map edge early enough to reach the gate at their arrival time;
the next outbound truck waits at the gate while the last one leaves. Priority pallets wear a gold cap, chilled ones
a blue cap that reddens as they near spoiling. `night_lights.gd` draws the time of day: an orange dusk, then a
dark sky, glowing street lamps and lit windows (a global shader value, `night`), lamps in the yards and the hall,
headlights on the forklifts and, once bought, floodlight masts. `responders.gd` drives the ambulance from the
HOSPITAL and the patrol car from the POLICE station, and parks the thieves' van in the exit yard.

```
godot --headless --path . --script res://tools/balance.gd -- seeds=5 [calm] [late]
```

The automatic player there also calls the ambulance and the police, sends tired drivers on break and buys the
floodlights after dark. With all the new rules on it gets 1 to 2 stars on Easy and Normal; a player who plans the
breaks and answers emergencies quickly does better.

## Windows build

```
powershell -ExecutionPolicy Bypass -File tools\build.ps1
```

exports `build\windows\DockFlow3D.exe` and `DockFlow3D.pck` with the "Windows Desktop" preset in
`export_presets.cfg` (keep both files together). It needs the Godot 4.7.2 export templates
(Editor > Manage Export Templates). `build/` is not committed: the build contains the Fab assets.

## Assets

The scene uses these Fab packs, kept in `assets/fab/` and stored with Git LFS:

| Pack | Folder | Used for |
|---|---|---|
| Warehouse assets bundle (low poly) | `assets/fab/warehouse` | walls, windows, garage doors, forklifts, hand pallet trucks, pallets, boxes, shelves |
| Simpoly Trucks Pack | `assets/fab/trucks` | semi trucks with trailers at the doors |
| Free Modular Roads Starter | (source only) | the asphalt and paving surfaces in `assets/fab/materials` |
| Cartoon Lowpoly Small City Free Pack | `assets/fab/city` | houses, trees, cars (scaled 3x) |
| City Props Collection vol. 1 | `assets/fab/props` | street lights, benches, bins, hydrants, post boxes |
| Water fountain (tiered) | `assets/fab/fountain` | fountains in the parks and roundabouts |
| Rain drops circles | `assets/fab/rain` | the raindrop texture of the rain |
| Lighthouse | `assets/fab/lighthouse` | the lighthouse on the lake |
| Stylized Energy Cell | `assets/fab/energy_cell` | the battery icon on the charging station sign |
| Emergency Light | `assets/fab/emergency_light` | beacons on the charger units |
| Grass Flowers, Uncut Grass, Brick, Stone, two Concrete Floor sets | `assets/fab/materials` | ground, lawns, brick walls, the hall floor, the yard concrete, the lighthouse island (1024 px copies) |

They are under the Fab Standard License: use in the game is allowed, but the raw files may not be
redistributed, so keep this repository private. `tools/copy_fab_assets.ps1` copies the packs again
from the Epic Games Launcher's Fab library, and `tools/copy_fab_materials.py` copies the surface
textures (scaled down to 1024 px, softened and toned towards a plain colour so they read flat) and the extra models (lighthouse, energy cell, emergency light). Only the files the game uses are kept. The warehouse pack was downloaded without its textures,
so `scripts/view/models.gd` gives its meshes flat colours.

`scripts/view/models.gd` loads the packs; `terminal_view.gd` builds the hall; `surroundings.gd` the
site; `world_map.gd` and `landmarks.gd` the city. `tools/dump_models.gd` lists a model's parts and sizes:

```
godot --headless --path . --script res://tools/dump_models.gd -- res://assets/fab/warehouse
```

Run `git lfs install` once on each machine before cloning.

The harbour's vans are in `assets/models/vans`, in their own colours:

| Model | Source and licence |
|---|---|
| `kei-van.glb` | [Kei Van by Polyfork](https://polyfork.dev/asset/kei-van-211ed5), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| `boxy-delivery-van.glb` | [Boxy Delivery Van by Polyfork](https://polyfork.dev/asset/boxy-delivery-van-a3ceae), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| `../cranes/tower-crane-top.glb` (the harbour's crane) | [Tower Crane Top by Polyfork](https://polyfork.dev/asset/tower-crane-top-d8d9c9), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/); the mast under it is built in `quay_view.gd` |
| `../trains/diesel-shunter.glb` | [Diesel Shunter by Polyfork](https://polyfork.dev/asset/diesel-shunter-67094b), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| `../trains/flatbed-wagon.glb` | [Flatbed Wagon by Polyfork](https://polyfork.dev/asset/flatbed-wagon-53187a), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| `../trains/covered-goods-van.glb` | [Covered Goods Van by Polyfork](https://polyfork.dev/asset/covered-goods-van-34fce3), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| `../emergency/fire-engine.glb` | [Fire Engine by Polyfork](https://polyfork.dev/asset/fire-engine-7d476b), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| `../emergency/police-cruiser.glb` | [Police Cruiser by Polyfork](https://polyfork.dev/asset/police-cruiser-a2d25e), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| `../people/police-officer.glb` | [Police Officer by Polyfork](https://polyfork.dev/asset/police-officer-1cc379), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| `../emergency/ambulance-van.glb` | [Ambulance Van by Polyfork](https://polyfork.dev/asset/ambulance-van-29919a), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| `../people/paramedic.glb` | [Paramedic by Polyfork](https://polyfork.dev/asset/paramedic-b0f358), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| `../people/piste-patroller.glb` | [Piste Patroller by Polyfork](https://polyfork.dev/asset/piste-patroller-cef4c2), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| `crew-minivan.glb`, `delivery-van.glb` | supplied by the author; the files name no source or licence |

The people are in `assets/models/people`, supplied by the player and in their own colours (the files carry no licence
information): `shift-supervisor-base.glb` is the shift manager, `order-picker-base.glb` and
`warehouse-apprentice-base.glb` are the forklift drivers, the wagon crews and the floor staff. `scripts/view/worker.gd`
plays their Idle, Walk and Run animations and adds the poses (carry, read, talk, sit).
The two police officers and the two firefighters (`firefighter.glb`, whose file names no author or licence and has no
animations, so it borrows the officer's) belong to `scripts/view/emergency_crew.gd`, and so do the ambulance's paramedic
and patroller, who walk in through the nearest dock door to a hurt driver and stay with them while they are treated;
the two thieves (`egg-poacher.glb`, supplied by the player; the file names no author, source or licence and has no
animations either, so it borrows the officer's too) are in `scripts/view/responders.gd`, which also plays the arrest and
the getaway; the train's, the fire engine's, the ambulance's and the police car's wheels, doors and coupling rods move in `scripts/view/wheeled_model.gd`.

## Sound and music

The game plays the 2D game's four cues (dock, load, miss, depart) and, once they are made, the generated sounds
listed in `assets/audio/sounds.json`: rain and wind with the weather, a quiet warehouse hum during a shift, the fire's
crackle and alarm, the fire engine's siren and hose (positional: louder where the camera looks), the ambulance's
and police car's sirens, alarms for a hurt driver and for thieves, a forklift beeper, a break bell, a reward chime
for priority pallets, a night ambience after dark, and music behind the menu and during a shift. A missing alarm
falls back on the 2D game's cues, a missing siren on the fire engine's. A sound that is not made yet is silent, so the game works without them. Settings has
Volume, Music and Effects.

Most of them now come from Epidemic Sound (under the user's licence, so the repository stays private): heavy and
light rain, winter wind and falling snow (layered while it snows), the sirens (close for the fire engine and the
police, distant for the ambulance), "Morning Song" by Franz Gordon behind the menu, and in a shift one of its
place's tracks, picked at random: the warehouse "Heckler on the Roof" (Harry Edvino), "Trip Trap Trouble" (Speedy The
Spider) or "Issues" (I'MIN); the harbour "Mi Boricua" (El Equipo Del Norte) or "Smoothest Blue" (Beck and Call); the
rail terminal "Loving You Is Easy" (Adelyn Paik) or "The Unforeseen" (Siddharth Parashar). A shift with snow all shift
plays Christmas music instead: "Christmas Time Again" (Roy Edwin Williams) or "Neon Christmas" (OTE)
(`Sounds.shift_track`; keys `music_<place>_n` and `music_snow_n`). Also a mouse click on
every button, tyres and a door when an emergency vehicle pulls up, a pass-by when one sets off, a horn when an
outbound truck leaves, gravel when a truck rolls in, a door slam when the thieves are caught and a car driving off
when they get away. In `sounds.json` these entries name their original file (`file`), and `max_s` keeps only the
first minute of the long ambience recordings. Still to be made: the warehouse hum, the fire, the fire alarm, the
hose, the alarms, beeper, bell, chime, night ambience and a separate shift track.

`tools/generate_audio.py` makes them, with Higgsfield or files from anywhere. It needs ffmpeg, numpy and requests. `tools/make_phone_sounds.py` makes the phone's own sounds (keys, ring, pick-up) without any service.

```
python tools/generate_audio.py list                     # what is there, what is missing
python tools/generate_audio.py generate --dry-run       # what it would ask for
$env:HF_KEY = "<key id>:<key secret>"                   # from https://console.higgsfield.ai
python tools/generate_audio.py generate                 # every missing sound (uses credits)
python tools/generate_audio.py generate siren --force   # one sound again
python tools/generate_audio.py import                   # files you downloaded, in assets/audio/incoming
```

For `import`, make the sounds on higgsfield.ai (Mirelo text-to-audio for effects, ElevenLabs Music or Sonilo for
music; the prompts and lengths are in `sounds.json`) and save them in `assets/audio/incoming` named after their key
(`rain.mp3`, `music_menu.wav` ...). Either way the tool trims silence, cross-fades loops so they repeat without a
click, fades one-shots, sets each sound's level, saves it as `assets/audio/<kind>/<key>.ogg` and notes the model,
prompt and date in `assets/audio/generated.json`. To change a sound, edit its prompt in `sounds.json` and generate
it again with `--force`.

Higgsfield's API docs only document image and video models, so the audio model paths in `sounds.json` are a guess:
if a request fails, the tool prints the API's answer, and the path from your API console goes in
`models.sfx.path` or `models.music.path`. Check Higgsfield's terms for using generated audio in a game you share,
and keep the API key out of the repository (the tool reads it from the environment only). The export preset
already lists `*.json` as non-resource files, so `sounds.json` ships with the build.

## Tests

```
godot --headless --path . --script res://tests/run_tests.gd
```

The suites port the 2D game's core tests: `test_simulation.gd` (simulation, forklift control, manual docking),
`test_entities.gd` (entities, arrivals, KPIs, grading, config, path-finding), `test_strategies.gd` and
`test_events.gd` (random events, batteries, charging, the market), and `test_game.gd` (settings, high scores,
the CSV event log, the tutorial's steps, the menu's choices), `test_weather_fire.gd` (rain, snow, fires and the
fire brigade), `test_shift_features.gd` (the dark, special cargo, breaks, ambulance and police, the forecast) and
`test_campaign_replay.gd` (the campaign tour, replays play the same shift). Checks that compare exact numbers of a Python
run test the same property instead, since the random numbers differ. `tests/suite.gd` has the shared helpers.

`scripts/view/main.gd` also takes options for check runs; `--screenshot=C:/path/shot.png` saves one frame and quits:

```
godot --path . -- --menu --screenshot=C:/tmp/menu.png
godot --path . -- --page=campaign --screenshot=C:/tmp/campaign.png
godot --path . -- --tutorial=5 --wait=300 --zoom=40 --at=10,12 --turn=1 --screenshot=C:/tmp/step5.png
godot --path . -- --weather=snow --fire=5 --brigade --wait=280 --zoom=40 --at=11,45 --screenshot=C:/tmp/spray.png
godot --path . -- --zoom=300 --nohud --screenshot=C:/tmp/town.png
```

`--weather=rain|snow` sets the weather for the shift, `--fire=n` sets door n on fire (0-3 the IN doors, 4-7 the
exits), `--brigade` calls the fire brigade, `--nohud` hides the panels, and `--zoom` may go past the play limit.
`--start=14` plays the late shift and `--forecast=snow` plans one kind of weather all shift; `--injure` and
`--ambulance`, `--theft` and `--police` start and answer the emergencies, `--floodlights` buys the floodlights,
and `--cargo` puts priority and chilled pallets in staging. For example the night: `--start=14 --floodlights
--wait=21600 --zoom=100`.
