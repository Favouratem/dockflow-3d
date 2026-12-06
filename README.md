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
- `scripts/view/terminal_view.gd` draws every object as a placeholder box. Each kind of object has its own `_make_*` function. When a real model arrives, that function changes to instance the model.
- The simulation will be ported to `scripts/sim`. The 227 tests of the Python version are its specification.

## Large files

Git LFS stores models, textures and audio (see `.gitattributes`). Run `git lfs install` once on each machine.
