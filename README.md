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
| Mouse wheel | Zoom |
| W A S D, middle-drag | Pan |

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

- `scripts/sim/terminal_layout.gd` is the same grid as `TerminalLayout(4, 4, 24)` in the Python game. One cell is 2 m. Grid x is world X, and grid y is world Z.
- `scripts/view/terminal_view.gd` builds each kind of object in its own `_make_*` function from the Fab models (see Assets).
- The simulation will be ported to `scripts/sim`. The 227 tests of the Python version are its specification.

## Assets

The scene uses four Fab packs, kept in `assets/fab/` and stored with Git LFS:

| Pack | Folder | Used for |
|---|---|---|
| Warehouse assets bundle (low poly) | `assets/fab/warehouse` | walls, garage doors, pillars, forklifts, pallets, boxes |
| Simpoly Trucks Pack | `assets/fab/trucks` | semi trucks with trailers at the doors |
| Free Modular Roads Starter | `assets/fab/roads` | the roads and sidewalks |
| Cartoon Lowpoly Small City Free Pack | `assets/fab/city` | city blocks, trees, parked cars (scaled 3x) |

They are under the Fab Standard License: use in the game is allowed, but the raw files may not be
redistributed, so keep this repository private. `tools/copy_fab_assets.ps1` copies the packs again
from the Epic Games Launcher's Fab library. The warehouse pack was downloaded without its textures,
so `scripts/view/models.gd` gives its meshes flat colours.

`scripts/view/models.gd` loads the packs; `terminal_view.gd` builds the building, doors, trucks,
staging slots, charger, market and forklifts; `surroundings.gd` builds the yard, roads, car park,
office, fences, signs and city. `tools/dump_models.gd` lists a model's parts and sizes:

```
godot --headless --path . --script res://tools/dump_models.gd -- res://assets/fab/warehouse
```

Run `git lfs install` once on each machine before cloning.
