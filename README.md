# DockFlow 3D

The DockFlow cross-dock game in 3D with an isometric camera, built in Godot 4.7.
It runs the 2D Python version's simulation, ported rule for rule to GDScript, in a 300 m x 220 m hall.

A shift runs from 06:00 to 14:00. Trucks bring pallets to the four delivery doors; each pallet must reach the
exit door of its route before that route's truck leaves. Forklifts do the carrying, their batteries run down,
doors jam and forklifts break down. Loaded pallets earn credits, which pay for charging, repairs and the market.
The grade (0 to 3 stars) counts the on-time rate and the trucks still waiting at 14:00, as in the 2D game.

## Run

Open the folder in Godot 4.7 and press F5, or run this from the command line:

```
godot --path .
godot --path . -- --difficulty=rush_hour --seed=2 --doors=manual --rule=fifo
```

| Control | Action |
|---|---|
| Q / E | Rotate the view 90° |
| Mouse wheel | Zoom, from one forklift out to the whole 1 km city |
| W A S D, middle-drag | Pan |
| Home | Back to the terminal |
| Space or P | Pause |
| + / - | Faster / slower: 1, 5, 10 (the start), 30, 60 or 120 simulated seconds a second |
| Click a forklift | Select it (click it again, or the floor, or Esc to clear) |
| Then the charging station, or C | Pay and send it to charge (20 cr, a repair 35 cr) |
| Then an exit door | It only carries pallets for that route |
| F | Release the selected forklift (all of them when none is selected) |
| Click a jammed door | Repair it at once (25 cr) |
| Click a waiting truck, then a free delivery door | Dock it there |
| G | Door assignment: FCFS, greedy (the start), Hungarian, or manual |
| Tab | Dispatch rule: FIFO, earliest due date (the start), nearest, weighted |
| M, or click the market | The market (the clock stops): 1 turbo motors, 2 extra forklift, 3 long-life batteries |
| N / L | New shift / next difficulty |
| H | Show or hide the help |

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
| `tests` | Simulation tests |

## How it is built

- `scripts/sim/terminal_layout.gd`: `TerminalLayout.hall()` is the 3D game's floor, a 300 m x 220 m hall that is all
  playable. One cell is 2 m; grid x is world X and grid y is world Z. Four delivery doors are on the north long wall and
  four exit doors on the south long wall. Inside are goods receiving, quality control, two storage blocks of racking,
  sorting with conveyors and staging, packing, and goods dispatch. `TerminalLayout.new()` is still the 2D game's layout,
  for checking the simulation port.
- `scripts/view/terminal_view.gd` builds each kind of object in its own `_make_*` function from the Fab models (see Assets).
- `scripts/view/surroundings.gd` builds the fenced site: a 40 m truck yard in front of each door wall, gates, car parks,
  office, signs.
- `scripts/view/world_map.gd` builds the 1 km x 1 km city around the site: 22 m main roads framing it, 10 m streets every
  125 m with zebra crossings, sidewalks, lamps and two roundabouts, and a lake in the north-west corner.
- `scripts/view/landmarks.gd` fills the blocks: the 100 m BIZCORP tower, mega mall, hospital, fire station, police,
  school with sports courts, apartments, suburban houses, parks with fountains, a playground, and on the lake an arched
  bridge, lighthouse island, yachts and a pier. Each is its own function of simple shapes, so a model can replace it later.
- `scripts/view/instancer.gd` draws repeated models in batches (MultiMesh per chunk), so the city runs at 60 fps.
- `scripts/view/truck_traffic.gd` drives 18 m semi trucks from the map edge along the main road to a queue before the
  gate. When the simulation docks one, it drives through the gate and reverses into its door once the truck leaving
  that door has pulled away; leaving, a truck drives back out to the edge. Inbound trucks use the north main road from
  the west, outbound the south main road from the east.
- `scripts/view/city_traffic.gd` drives light traffic, cars and buses, round the streets as scenery.
- `shaders/` and `scripts/view/materials.gd`: a facade shader that draws a window grid on every floor of any box
  (glass towers, brick, plain walls), animated lake water, tree crowns that sway and vary in colour, and grass ground
  that hides texture repeats from high above.
- `scripts/view/charging_station.gd` builds the FORKLIFT CHARGING STATION in the north-east corner of receiving:
  canopy and sign, two charging points with charger units, live screens, cables and beacons, a queue box, the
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
- `ScenarioConfig.game()` sets up the 3D game: the preset on the big hall with 72 staging slots, random events on,
  forklifts at 5 m/s (`forklift_speed_pct` 250; the 2D game drives 1 cell a second) and a score that charges
  0.01 a metre driven instead of 0.1. The hall's trips are about twice as long as the 2D game's, so the fleets are
  larger: 8 forklifts on Easy, 6 on Normal and on Rush hour. `tools/balance.gd` plays shifts headless to check
  this: automatic play gets 2 stars on Easy and Normal, and on Rush hour FIFO fails while greedy + EDD mostly
  passes, as in the 2D game.
- One new event, `TRUCK_EMPTY`, tells the view when an emptied inbound truck leaves its door.

`scripts/view/sim_view.gd` runs the simulation and shows it: forklifts drive along the cells they move each second,
staged pallets stand in their slots coloured by route (as in 2D, a pallet appears in staging when it is unloaded),
labels above the doors show what is docked, each route's departure time and jams, and the HUD shows the clock,
credits, KPIs and grade. Inbound trucks leave the map edge early enough to reach the gate at their arrival time;
the next outbound truck waits at the gate while the last one leaves.

```
godot --headless --path . --script res://tools/balance.gd -- seeds=5 [calm]
```

## Assets

The scene uses these Fab packs, kept in `assets/fab/` and stored with Git LFS:

| Pack | Folder | Used for |
|---|---|---|
| Warehouse assets bundle (low poly) | `assets/fab/warehouse` | walls, garage doors, pillars, forklifts, pallets, boxes |
| Simpoly Trucks Pack | `assets/fab/trucks` | semi trucks with trailers at the doors |
| Free Modular Roads Starter | `assets/fab/roads` | the roads and sidewalks |
| Cartoon Lowpoly Small City Free Pack | `assets/fab/city` | houses, trees, cars (scaled 3x) |
| City Props Collection vol. 1 | `assets/fab/props` | street lights, benches, bins, hydrants, post boxes |
| Water fountain (tiered) | `assets/fab/fountain` | fountains in the parks and roundabouts |
| Rain drops circles | `assets/fab/rain` | kept for the weather, later |
| Lighthouse | `assets/fab/lighthouse` | the lighthouse on the lake |
| Stylized Energy Cell | `assets/fab/energy_cell` | the battery icon on the charging station sign |
| Emergency Light | `assets/fab/emergency_light` | beacons on the charger units |
| Trees and bush Pack (low poly) | `assets/fab/bushes` | potted plants at the charging station |
| Grass Flowers, Uncut Grass, Brick, Stone, 10 2K Space PBR (metal panel) | `assets/fab/materials` | ground, lawns, brick walls, the lighthouse island (1024 px copies) |

They are under the Fab Standard License: use in the game is allowed, but the raw files may not be
redistributed, so keep this repository private. `tools/copy_fab_assets.ps1` copies the packs again
from the Epic Games Launcher's Fab library, and `tools/copy_fab_materials.py` copies the surface
textures (scaled down to 1024 px) and the extra models (lighthouse, energy cell, emergency light, bushes). The warehouse pack was downloaded without its textures,
so `scripts/view/models.gd` gives its meshes flat colours.

`scripts/view/models.gd` loads the packs; `terminal_view.gd` builds the hall; `surroundings.gd` the
site; `world_map.gd` and `landmarks.gd` the city. `tools/dump_models.gd` lists a model's parts and sizes:

```
godot --headless --path . --script res://tools/dump_models.gd -- res://assets/fab/warehouse
```

Run `git lfs install` once on each machine before cloning.

## Tests

```
godot --headless --path . --script res://tests/run_tests.gd
```

The suites port the 2D game's core tests: `test_simulation.gd` (simulation, forklift control, manual docking),
`test_entities.gd` (entities, arrivals, KPIs, grading, config, path-finding), `test_strategies.gd` and
`test_events.gd` (random events, batteries, charging, the market). Checks that compare exact numbers of a Python
run test the same property instead, since the random numbers differ. `tests/suite.gd` has the shared helpers.
