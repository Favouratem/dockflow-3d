# DockFlow 3D

The DockFlow cross-dock game in 3D with an isometric camera, built in Godot 4.7.
It uses the same game loop and terminal layout as the 2D Python version.

## Run

Open the folder in Godot 4.7 and press F5, or run this from the command line:

```
godot --path .
```

| Control | Action |
|---|---|
| Q / E | Rotate the view 90° |
| Mouse wheel | Zoom, from one forklift out to the whole 1 km city |
| W A S D, middle-drag | Pan |
| Home | Back to the terminal |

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
| `ui` | HUD and menus |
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
- `scripts/view/truck_traffic.gd` drives 18 m semi trucks from the map edge along the main road, through the gate, and
  reverses them into their door, then back out to the edge. Inbound trucks use the north main road from the west,
  outbound the south main road to the east. `travel_time(arrival_route(...))` tells the simulation when a truck must set
  off to arrive on time; until the simulation is ported, a demo keeps trucks coming and going.
- `scripts/view/city_traffic.gd` drives light traffic, cars and buses, round the streets as scenery.
- `shaders/` and `scripts/view/materials.gd`: a facade shader that draws a window grid on every floor of any box
  (glass towers, brick, plain walls), animated lake water, tree crowns that sway and vary in colour, and grass ground
  that hides texture repeats from high above.
- The simulation will be ported to `scripts/sim`. The 227 tests of the Python version are its specification.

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
| Grass Flowers, Uncut Grass, Brick, Stone, 10 2K Space PBR (metal panel) | `assets/fab/materials` | ground, lawns, brick walls, the lighthouse island (1024 px copies) |

They are under the Fab Standard License: use in the game is allowed, but the raw files may not be
redistributed, so keep this repository private. `tools/copy_fab_assets.ps1` copies the packs again
from the Epic Games Launcher's Fab library, and `tools/copy_fab_materials.py` copies the surface
textures (scaled down to 1024 px) and the lighthouse. The warehouse pack was downloaded without its textures,
so `scripts/view/models.gd` gives its meshes flat colours.

`scripts/view/models.gd` loads the packs; `terminal_view.gd` builds the hall; `surroundings.gd` the
site; `world_map.gd` and `landmarks.gd` the city. `tools/dump_models.gd` lists a model's parts and sizes:

```
godot --headless --path . --script res://tools/dump_models.gd -- res://assets/fab/warehouse
```

Run `git lfs install` once on each machine before cloning.
