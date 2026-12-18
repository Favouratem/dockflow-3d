# DockFlow 3D: Walkthrough for Python Users

This document explains DockFlow 3D as a Python developer would approach it. The implementation is in GDScript and runs inside Godot 4.7, but the simulation has deliberately been ported from Python-style data structures and phases.

## Mental model

Think of the project as two programs sharing one state:

1. **The simulation** calculates the game rules.
2. **The Godot scene** turns that state into 3D objects, UI, animation, sound, and player input.

The simulation and view should be understood as a loop:

```text
player action or real time
        |
        v
Simulation.act() / Simulation.step()
        |
        v
new state + events in Sim.events
        |
        v
SimView reads the state and events
        |
        v
3D models, traffic, HUD, sound, and effects update
```

The cleanest entry points are:

- `project.godot` - Godot project configuration and main scene.
- `scenes/main.tscn` - scene graph and script attachments.
- `scripts/view/main.gd` - application orchestration.
- `scripts/view/sim_view.gd` - simulation-to-rendering bridge.
- `scripts/sim/simulation.gd` - warehouse simulation clock and game phases.
- `scripts/sim/scenario_config.gd` - shift configuration and difficulty presets.

## Start with the entry scene

The project starts in `scenes/main.tscn`. The scene contains a `Main` node and several children:

- `CameraRig` - isometric camera and player camera commands.
- `Terminal` - warehouse hall rendering.
- `Surroundings` - yard, gates, and site buildings.
- `World` - surrounding town.
- `Traffic` - trucks.
- `CityTraffic` - ordinary traffic scenery.
- `Sim` - Python-like simulation runner and 3D synchronization.

All of these nodes are created in the scene, and `scripts/view/main.gd` wires them together in `_ready()`.

`_ready()` is the GDScript equivalent of a Python object's constructor for a scene, not quite the same as `__init__()`. In Python terms:

```python
# GDScript
func _ready() -> void:
    build_world()
```

```python
# Conceptually equivalent Python setup
def ready(self):
    self.build_world()
```

Godot calls `_ready()` after the scene and exported values are loaded.

## GDScript concepts for Python users

The syntax differs, but most behavior maps directly.

| GDScript | Python concept |
|---|---|
| `var name = value` | Assign a variable |
| `var name: int = 1` | Typed variable |
| `var name := 1` | Inferred type variable |
| `const NAME = 30` | Module or class constant |
| `func work(a: int) -> bool` | `def work(self, a: int) -> bool` |
| `_ready()`, `_process()` | Lifecycle callbacks |
| `extends RefCounted` | Small object not managed as a Node |
| `extends Node` / `Node3D` | Scene object class |
| `class_name Simulation` | Globally usable class name |
| `new()` | Construct a GDScript object |
| `null` | `None` |
| `true` / `false` | `True` / `False` |
| `and` / `or` / `not` | `and` / `or` / `not` |
| `for x in 10` | `for x in range(10)` |
| `dict[key]` | `dict[key]` |
| `array.size()` | `len(array)` |
| `array.append(value)` | `list.append(value)` |
| `array.slice(0, 4)` | `array[0:4]` |
| `Dictionary` | `dict` |
| `Array[T]` | Typed list-like container |
| `signal stopped` | Callback/event channel |
| `connect(...)` | Subscribe a callback |
| `.emit(...)` | Invoke subscribers |

GDScript is semicolon-free and 4-space indented, but its object model and control flow will feel familiar to Python users.

One important difference: `self` is almost never written in GDScript. A method named `step()` reads and updates fields directly.

```gdscript
var now := 0

func step() -> void:
    now += 1
```

The equivalent Python is:

```python
class Simulation:
    def __init__(self):
        self.now = 0

    def step(self):
        self.now += 1
```

## The simulation class

Open `scripts/sim/simulation.gd` after `scenario_config.gd`.

`Simulation` represents one shift. It owns:

- the configuration and random generators;
- the clock (`now`);
- inbound and outbound dock doors;
- forklifts;
- staging pallets;
- arriving and waiting trucks;
- the KPI tracker;
- weather and emergency state;
- an event queue for the view;
- the list of successful player actions for replay.

Its constructor is `_init(...)`, the GDScript equivalent of `__init__`. It validates the configuration, creates the layout and entities, configures separate random generators, and initializes the outbound trucks.

A simple conceptual constructor is:

```gdscript
func _init(scenario: ScenarioConfig, doors: DoorStrategies.Strategy = null,
        rule: DispatchRules.Rule = null, terminal: TerminalLayout = null) -> void:
    config = scenario
    # Create forklifts, doors, staging, arrivals, and trackers.
```

## The one-second simulation loop

The core is `Simulation.step()`:

```gdscript
func step() -> void:
    if finished:
        return

    _protocol()
    _arrivals()
    _random_events()
    _recoveries()
    _door_assignment()
    _unloading()
    _dispatch()
    _forklift_moves()
    _departures()
    now += 1
```

In Python, this is approximately:

```python
def step(self):
    if self.finished:
        return

    self.protocol()
    self.arrivals()
    self.random_events()
    self.recoveries()
    self.door_assignment()
    self.unloading()
    self.dispatch()
    self.forklift_moves()
    self.departures()
    self.now += 1
```

The exact order matters. Arrivals occur before unloading, and departures occur after forklift movement. This makes the simulation easy to test independently of rendering.

`Simulation.run()` calls `step()` repeatedly until the shift is complete. That is useful for balance tools and headless tests because it needs no camera or UI.

## Configuration

`ScenarioConfig` is the data object corresponding to Python configuration objects.

It contains difficulty-independent defaults, 3D features, and scenario behavior:

- shift length and start hour;
- truck and pallet rates;
- door and forklift counts;
- battery, charging, and repair costs;
- weather and fire settings;
- priority and chilled cargo;
- driver breaks and emergencies;
- harbour crane and rail wagon settings;
- market upgrades and forklift speed.

Static factories build presets:

```gdscript
ScenarioConfig.game("rush_hour", 42, true, 6)
ScenarioConfig.preset("easy", 42)
ScenarioConfig.make({"forklifts": 5, "start_credits": 100})
```

Python would commonly represent these as constructor keyword arguments or dataclass fields:

```python
config = ScenarioConfig(
    forklifts=5,
    start_credits=100,
)
```

GDScript is less strict here: `make()` iterates a `Dictionary`, verifies each key exists, and applies it to the object.

## Entities

The simulation entities are small GDScript classes.

| File | Role |
|---|---|
| `pallet.gd` | Cargo route, deadline, chilled/priority state |
| `inbound_truck.gd` | Truck, cargo, arrival and door state |
| `outbound_truck.gd` | Destination route and deadline |
| `dock_door.gd` | Door occupancy and jam state |
| `forklift.gd` | Position, task, battery, driver, and break state |
| `staging_area.gd` | Pallet storage and capacity |
| `arrival_generator.gd` | Time until the next truck |
| `kpi_tracker.gd` | On-time, throughput, travel and delay metrics |
| `grading.gd` | Converts KPIs into a star grade |
| `market.gd` | Upgrade costs and purchases |

These files mostly correspond to plain Python classes. A `Forklift` instance would be around the same conceptual size and state as a Python dataclass plus methods.

## Forklift movement

A `Forklift` has a world-like grid position, battery, state, and current route or task. `Simulation` owns the shortest-path finder and assigns movement to forklift objects.

The 2D grid uses `Vector2i` cells:

- `x` is the world X axis.
- `y` is the world Z axis.
- each cell is 2 metres long.

For Python users, read `Vector2i(x, y)` as a small immutable tuple-like coordinate object with `.x` and `.y` fields.

`Pathfinder` converts the terminal layout into walkable grid cells and returns 4-connected paths. It corresponds to a Python breadth-first search or A* implementation:

- no diagonal movement;
- movement cost is based on the grid;
- blocked doors and layout walls do not appear in the walkable set;
- forklift trails are recorded for the view.

## Dispatch and door strategies

The strategy files mirror Python strategy modules:

- `dispatch_rules.gd` chooses pallets or tasks for forklifts;
  `Fifo`, `Edd`, `Nearest`, and `Weighted` represent dispatch policies.
- `door_strategies.gd` chooses how inbound trucks receive a door;
  `Fcfs`, `Greedy`, and `Hungarian` represent assignment policies.

A policy is represented as an object with a `name` and methods such as `choose()` or `assign()`. This is equivalent to passing a Python function or strategy object into the simulation.

```gdscript
var rule := DispatchRules.make("fifo")
var strategy := DoorStrategies.make("greedy")
var sim := Simulation.new(config, strategy, rule, layout)
```

The algorithms operate only on simulation objects. They do not inspect 3D meshes or UI nodes.

## Events

Simulation events are plain dictionaries in `Simulation.events`.

A typical event might be:

```gdscript
{
    "sim_time_s": 930,
    "event": "FIRE_STARTED",
    "door": 3,
}
```

Python is likely to use:

```python
event = {
    "sim_time_s": 930,
    "event": "FIRE_STARTED",
    "door": 3,
}
```

The event queue is deliberately a boundary. The simulation says what happened, while `SimView` decides how to show it:

- `FIRE_STARTED` starts flame and smoke effects;
- `WEATHER_CHANGED` changes the sky and particles;
- `DRIVER_INJURED` activates ambulance logic;
- `TRUCK_EMPTY` tells traffic to remove the inbound truck;
- `BREAK_STARTED` updates forklift status and UI.

This is useful to remember: if you can reproduce a bug by calling `step()` in a test, it is probably in the simulation. If the bug requires a mesh, camera, particle, or UI label, it is in the view layer.

## Player actions

Player input does not mutate entities directly when a proper action is available. It normally calls `Simulation.act(...)`.

For example, `act()` records successful actions for replay and dispatches them to the appropriate implementation:

```gdscript
sim.act("dock", truck_id, door_index)
sim.act("assign", forklift_index, outbound_route)
sim.act("charge", forklift_index)
sim.act("repair_door", door_index)
sim.act("brigade")
```

The exact action names and argument counts are visible in `Simulation.act()` and the call sites in `sim_view.gd`.

The replay system uses the same action path. At each simulated second, `SimView` replays dictionary entries:

```gdscript
{"t": 125, "do": "dock", "args": [7, 2]}
```

The simulation's deterministic state plus the same actions means the replay can reproduce the original shift without recording visual animations.

## The simulation/view boundary

### What belongs in the simulation

- A pallet deadline.
- A forklift battery value.
- A truck's arrival and departure.
- Whether a door is jammed.
- Whether a pallet earned a score.
- Whether a fire is active.
- What player action was accepted.

### What belongs in the view

- A 3D forklift mesh.
- A particle flame or rain streak.
- A truck driving along the road.
- A label above a door.
- A flashing red panel.
- A camera following a forklift.
- A click raycast from the mouse.

The simulation can run headless. The view cannot reliably be used to verify game rules because it depends on frames, scenes, and 3D resources.

## The 3D rendering side

`SimView.setup()` gives the simulation view references to:

- the terminal geometry;
- truck traffic;
- audio;
- HUD;
- camera;
- emergency and weather views;
- night lighting.

In `_process(delta)`, the view advances the simulation only when the shift is running.

`_process(delta)` is the GDScript frame callback. It is roughly:

```python
def process(self, delta):
    # Called every rendered frame.
```

At normal 1x speed, one real second advances 30 simulation seconds. At 2x and 4x, it advances 60 or 120 seconds. Forklift meshes are interpolated between grid positions so movement appears smooth even though the rules update in whole simulated seconds.

The key sections of `SimView` are:

- `start()` - build one simulation and create entities;
- `_process()` - advance time and apply replay actions;
- `_sync_*()` - draw pallets, trucks, forklifts, doors, and UI state;
- `_input()` - map keyboard and mouse actions to simulation actions;
- `_on_shift_over()` - convert simulation results to the results screen.

## UI and signals

Godot signals are callbacks. The menu and HUD emit signals, and `Main` or `SimView` connect methods to them.

```gdscript
menu.start_pressed.connect(_start_chosen)
hud.market_buy.connect(_buy)
hud.resume_pressed.connect(func() -> void: paused = false)
```

This is roughly:

```python
menu.start_pressed.connect(self.start_chosen)
hud.market_buy.connect(self.buy)
```

Anonymous `func() -> void:` blocks are similar to Python lambdas or inner functions, except that their scope follows Godot's scene nodes and signals.

## Harbour and rail variants

The harbour and rail modes reuse the `Simulation` pattern but extend it.

- `harbour_layout.gd` adds a quay and crane layout.
- `harbour_sim.gd` replaces inbound and outbound behavior with ships and vans.
- `rail_layout.gd` adds four wagons and the platform.
- `rail_sim.gd` represents train wagons as loading locations.
- `quay_view.gd`, `rail_view.gd`, and their traffic classes render those modes.
- `harbour_tutorial.gd` and `rail_tutorial.gd` provide mode-specific tutorials.

This follows inheritance similar to Python:

```gdscript
class_name HarbourSim
extends Simulation
```

Python would write:

```python
class HarbourSim(Simulation):
    pass
```

## Running the project

Open the folder in Godot 4.7 and press F5.

Useful command-line starts:

```powershell
godot --path .
godot --path . -- --menu
godot --path . -- --difficulty=rush_hour --seed=2 --doors=manual --rule=fifo
godot --path . -- --harbour
godot --path . -- --rail
godot --path . -- --editor
godot --path . -- --campaign
```

The executable may be named `Godot` or `godot` depending on installation and PATH configuration.

## Running tests

The test runner is a custom GDScript `SceneTree` script:

```powershell
godot --headless --path . --script res://tests/run_tests.gd
```

It scans `tests/test_*.gd`, finds methods beginning with `test_`, creates an instance of the test suite, and calls the methods.

Tests use `Suite.check()` rather than pytest-style assertions:

```gdscript
runner.check(total == 3, "forklift count should be 3")
```

For Python users, this is conceptually equivalent to:

```python
assert total == 3, "forklift count should be 3"
```

When a test fails, the runner prints `FAIL` and increments the exit failure count.

## Practical debugging workflow

### Reproduce a rule bug

Start with the simulation, not the UI:

1. Open or create a test in `tests/`.
2. Build a `ScenarioConfig` with a deterministic seed.
3. Construct `Simulation` and call `step()` or `run()`.
4. Inspect entities, KPIs, events, and `credits`.

Example sequence:

```gdscript
var config := ScenarioConfig.make({"seed": 7, "forklifts": 2})
var sim := Simulation.new(config)

for i in 60:
    sim.step()

runner.check(sim.now == 60, "clock should advance")
```

The actual test suite uses `suite.gd` helpers and runner fields, but the pattern is the same.

### Reproduce a view bug

Start with `Main` and `SimView`, then reduce the test options:

```powershell
godot --path . -- --difficulty=easy --seed=7 --events=off --wait=60
```

The command-line flags in `scripts/view/main.gd` support freeze frames, screenshots, specific weather, fires, layouts, and tutorial steps. This is often faster than opening the full menu.

### Search the dependency direction

Ask which layer owns the behavior:

- Does the bug concern `forklift_routes`, deadlines, batteries, or score? Search `scripts/sim`.
- Does it concern a clicked object or keyboard command? Search `scripts/ui` or `SimView._input()`.
- Does it concern a mesh or node position? Search `scripts/view`.
- Does it concern menu state or saved files? Search `scripts/game`.

Do not put a 3D or UI dependency inside `scripts/sim`. It is intentionally render-independent.

## Recommended reading order

For a Python developer joining the project:

1. `README.md` - product behavior and controls.
2. `project.godot` - project and scene entry.
3. `scenes/main.tscn` - scene graph.
4. `scripts/view/main.gd` - application startup and command-line options.
5. `scripts/sim/scenario_config.gd` - configuration fields and presets.
6. `scripts/sim/simulation.gd` - clock and event loop.
7. `scripts/sim/terminal_layout.gd` - grid and door layout.
8. `scripts/sim/forklift.gd` - representative entity.
9. `scripts/sim/dispatch_rules.gd` - representative strategy module.
10. `scripts/view/sim_view.gd` - bridge from state to 3D.
11. `tests/test_simulation.gd` and `tests/test_entities.gd` - examples of the test style.

After that, follow a feature by its event name. For example, for fire handling:

```text
ScenarioConfig.fire_* settings
  -> Simulation.start_fire(), _random_events(), act()
  -> Simulation.events with FIRE_* entries
  -> SimView and FireBrigade react
  -> fire_brigade.gd moves and sprays
  -> tests/test_weather_fire.gd verifies rules
```

## Key habit: follow state, not rendering

In a Python web or desktop app, it is natural to inspect an object after its UI handler runs. In DockFlow 3D, inspect `Simulation.events`, `Simulation.notices`, and the entity fields before inspecting meshes.

The simulation is the source of truth. The view is a synchronized projection of that source of truth.

This separation is why the project can test most game rules as pure GDScript logic and why the harbour, rail, and warehouse modes can share a large amount of behavior.
