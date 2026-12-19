# Documentation References for DockFlow 3D

This is a practical source list for extending DockFlow 3D. The project uses Godot 4.7-era APIs, so each link should be checked against the **4.7 documentation branch** when behavior differs from the latest stable branch.

## Project-wide Godot references

- [Godot 4.7 documentation](https://docs.godotengine.org/en/4.7/) - Main documentation for the engine version named in `project.godot`.
- [Godot stable documentation](https://docs.godotengine.org/en/stable/) - Latest documentation for features and APIs that have not changed significantly.
- [Getting started](https://docs.godotengine.org/en/stable/getting_started/step_by_step/index.html) - Projects, scenes, nodes, scripts, and editor workflow.
- [Godot file system](https://docs.godotengine.org/en/stable/tutorials/scripting/filesystem.html) - `res://`, `user://`, resource paths, and asset organization.
- [Project organization](https://docs.godotengine.org/en/stable/tutorials/best_practices/project_organization.html) - Folder and project layout conventions.
- [Scene organization](https://docs.godotengine.org/en/stable/tutorials/best_practices/scene_organization.html) - Designing scene trees and node ownership.
- [Nodes and scene instances](https://docs.godotengine.org/en/stable/tutorials/scripting/nodes_and_scene_instances.html) - Creating and managing scene instances.
- [When to use scenes versus scripts](https://docs.godotengine.org/en/stable/tutorials/best_practices/scenes_versus_scripts.html) - Choosing scene composition or standalone scripts.
- [When and how to avoid using nodes for everything](https://docs.godotengine.org/en/stable/tutorials/best_practices/node_alternatives.html) - Useful for keeping the simulation independent of rendering.
- [Signals](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_basics.html#signals) - Connecting simulation, UI, menu, and shift events.
- [Idle and physics processing](https://docs.godotengine.org/en/stable/tutorials/scripting/idle_and_physics_processing.html) - Difference between `_process(delta)` and `_physics_process(delta)`.
- [Pausing games and process mode](https://docs.godotengine.org/en/stable/tutorials/scripting/pausing_games.html) - Pause menus, lost-focus behavior, and HUD clocks.
- [SceneTree](https://docs.godotengine.org/en/stable/classes/class_scenetree.html) - Headless scripts, scene lifecycle, and process control.

## GDScript and architecture

- [GDScript reference](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_basics.html) - Syntax, variables, functions, classes, arrays, dictionaries, signals, and typing.
- [GDScript static typing](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/static_typing.html) - Typed entities and warning-driven development.
- [GDScript style guide](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_styleguide.html) - Naming and formatting conventions.
- [GDScript exports](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_exports.html) - Inspector-editable fields for tools and scenes.
- [GDScript documentation comments](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_documentation_comments.html) - Inline API documentation.
- [Resources](https://docs.godotengine.org/en/stable/tutorials/scripting/resources.html) - Data containers, shared assets, and custom resource types.
- [Custom resources](https://docs.godotengine.org/en/stable/tutorials/scripting/resources.html#creating-your-own-resources) - A possible structure for scenario presets and market configuration.
- [RefCounted](https://docs.godotengine.org/en/stable/classes/class_refcounted.html) - Reference-counted simulation objects used instead of scene nodes.
- [Object](https://docs.godotengine.org/en/stable/classes/class_object.html) - Base behavior for GDScript objects.
- [Debugging](https://docs.godotengine.org/en/stable/tutorials/scripting/debug/index.html) - Breakpoints, runtime errors, and debugger workflow.

## Simulation, randomness, and pathfinding

- [RandomNumberGenerator](https://docs.godotengine.org/en/stable/classes/class_randomnumbergenerator.html) - Seeded and reproducible pseudo-random streams.
- [Random number generation](https://docs.godotengine.org/en/stable/tutorials/math/random_number_generation.html) - Practical random generation patterns.
- [AStarGrid2D](https://docs.godotengine.org/en/stable/classes/class_astargrid2d.html) - 2D grid pathfinding API used by the forklift rules.
- [AStarGrid2D grid navigation demo](https://store.godotengine.org/asset/godot-foundation/grid-based-navigation-with-astargrid2d-demo/) - Reference implementation for grid movement.
- [Vector2i](https://docs.godotengine.org/en/stable/classes/class_vector2i.html) - Integer grid coordinates.
- [Rect2i](https://docs.godotengine.org/en/stable/classes/class_rect2i.html) - Layout rectangles and grid regions.
- [Time](https://docs.godotengine.org/en/stable/classes/class_time.html) - System and elapsed-time operations.
- [Callable](https://docs.godotengine.org/en/stable/classes/class_callable.html) - Strategy callbacks and signal callbacks.

## 3D, camera, and rendering

- [Introduction to 3D](https://docs.godotengine.org/en/stable/tutorials/3d/introduction_to_3d.html) - Coordinate systems, cameras, and 3D nodes.
- [Using 3D transforms](https://docs.godotengine.org/en/stable/tutorials/3d/using_transforms.html) - Position, rotation, scale, and basis operations.
- [Camera3D](https://docs.godotengine.org/en/stable/classes/class_camera3d.html) - Orthographic isometric views and projection.
- [Environment and post-processing](https://docs.godotengine.org/en/stable/tutorials/3d/environment_and_post_processing.html) - Sky, exposure, glow, fog, and color adjustments.
- [3D lights and shadows](https://docs.godotengine.org/en/stable/tutorials/3d/lights_and_shadows.html) - Sun, lamps, shadow settings, and night lighting.
- [StandardMaterial3D and ORMMaterial3D](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html) - Material properties for models and simple geometry.
- [Procedural geometry](https://docs.godotengine.org/en/stable/tutorials/3d/procedural_geometry/index.html) - Runtime mesh and primitive creation.
- [CSG tools](https://docs.godotengine.org/en/stable/tutorials/3d/csg_tools.html) - Rapid layout and environment prototyping.
- [GridMaps](https://docs.godotengine.org/en/stable/tutorials/3d/using_gridmaps.html) - Reusable grid-based 3D assets.
- [MeshInstance3D](https://docs.godotengine.org/en/stable/classes/class_meshinstance3d.html) - Individual 3D mesh nodes.
- [MultiMeshInstance3D](https://docs.godotengine.org/en/stable/classes/class_multimeshinstance3d.html) - Batched repeated objects such as trees, cars, lamps, and props.
- [Using MultiMeshInstance3D](https://docs.godotengine.org/en/stable/tutorials/3d/using_multi_mesh_instance.html) - Batching and random placement guide.
- [Mesh level of detail](https://docs.godotengine.org/en/stable/tutorials/3d/mesh_lod.html) - Scaling mesh detail for a 320 m town.
- [Occlusion culling](https://docs.godotengine.org/en/stable/tutorials/3d/occlusion_culling.html) - Hiding geometry behind buildings and terrain.
- [Particles 3D](https://docs.godotengine.org/en/stable/tutorials/3d/particles/index.html) - Rain, snow, smoke, fire, and exhaust effects.
- [Shaders](https://docs.godotengine.org/en/stable/tutorials/shaders/index.html) - Custom water, foliage, facades, ground, and newsprint shaders.
- [Custom post-processing](https://docs.godotengine.org/en/stable/tutorials/shaders/custom_postprocessing.html) - Weather, night, and full-screen visual treatments.
- [Making trees](https://docs.godotengine.org/en/stable/tutorials/shaders/making_trees.html) - Wind and foliage animation techniques.

## 2D UI and input

- [GUI basics](https://docs.godotengine.org/en/stable/tutorials/ui/index.html) - Main menu, HUD, dashboard, and results UI.
- [Control nodes](https://docs.godotengine.org/en/stable/classes/class_control.html) - Base type for game panels and controls.
- [Label](https://docs.godotengine.org/en/stable/classes/class_label.html) - Text in HUD and results screens.
- [PanelContainer](https://docs.godotengine.org/en/stable/classes/class_panelcontainer.html) - Bordered HUD and modal panels.
- [Theme](https://docs.godotengine.org/en/stable/classes/class_theme.html) - Consistent fonts, colors, margins, and panel styles.
- [Mouse and input coordinates](https://docs.godotengine.org/en/stable/tutorials/inputs/mouse_and_input_coordinates.html) - Screen-to-world picking and camera drag behavior.
- [InputEvent](https://docs.godotengine.org/en/stable/tutorials/inputs/inputevent.html) - Keyboard, mouse, drag, and shortcut handling.
- [Input examples](https://docs.godotengine.org/en/stable/tutorials/inputs/input_examples.html) - Action-map and input-mode examples.
- [InputMap](https://docs.godotengine.org/en/stable/classes/class_inputmap.html) - Named actions for forklift, camera, menu, and emergency controls.
- [Tween](https://docs.godotengine.org/en/stable/classes/class_tween.html) - Camera, UI, and animation interpolation.

## Audio

- [Audio overview](https://docs.godotengine.org/en/stable/tutorials/audio/index.html) - Audio buses, streams, effects, and music synchronization.
- [AudioStreamPlayer3D](https://docs.godotengine.org/en/stable/classes/class_audiostreamplayer3d.html) - Positional warehouse and vehicle sounds.
- [AudioListener3D](https://docs.godotengine.org/en/stable/classes/class_audiolistener3d.html) - Listening position following the isometric camera.
- [Audio buses](https://docs.godotengine.org/en/stable/tutorials/audio/audio_buses.html) - Music, effects, and volume controls.

## Assets and model import

- [Importing 3D scenes](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/index.html) - Importing glTF, FBX, OBJ, and Blender assets.
- [Importing images](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_images.html) - Textures and material lookup.
- [Importing audio samples](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_audio_samples.html) - WAV and OGG setup.
- [glTF overview](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/index.html) - The preferred interchange format for this project.
- [Khronos glTF 2.0 specification](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html) - Material, scene, animation, and mesh format reference.
- [Blender glTF exporter](https://docs.blender.org/manual/en/latest/addons/import_export/scene_gltf2.html) - Exporting model meshes and animations.

## Saving, replay, and configuration

- [File and data I/O](https://docs.godotengine.org/en/stable/tutorials/io/index.html) - Saving, runtime loading, and serialization overview.
- [Saving games](https://docs.godotengine.org/en/stable/tutorials/io/saving_games.html) - Campaign, settings, scores, and replay persistence patterns.
- [File paths and user data](https://docs.godotengine.org/en/stable/tutorials/io/data_paths.html) - Windows `%APPDATA%` and `user://` locations.
- [FileAccess](https://docs.godotengine.org/en/stable/classes/class_fileaccess.html) - Reading and writing JSON and CSV files.
- [DirAccess](https://docs.godotengine.org/en/stable/classes/class_diraccess.html) - Enumerating and creating layout, scenario, and replay folders.
- [JSON](https://docs.godotengine.org/en/stable/classes/class_json.html) - Parsing and writing human-readable save data.
- [ConfigFile](https://docs.godotengine.org/en/stable/classes/class_configfile.html) - INI-style project settings such as `export_presets.cfg` and `project.godot`.
- [Binary serialization API](https://docs.godotengine.org/en/stable/tutorials/io/binary_serialization_api.html) - Alternative compact save formats.

## Testing, headless runs, and builds

- [Command line tutorial](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html) - `--headless`, `--script`, project paths, export, and debug options.
- [Running Godot from the command line](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html#running-a-script) - Running `tests/run_tests.gd` and project tools.
- [Unit testing Godot itself](https://docs.godotengine.org/en/stable/engine_details/architecture/unit_testing.html) - Engine test architecture, distinct from project test runners.
- [GDScript warning system](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/warning_system.html) - Warning configuration and strict code checks.
- [Debugging GDScript](https://docs.godotengine.org/en/stable/tutorials/scripting/debug/index.html) - Runtime diagnostics and breakpoints.
- [Windows export](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_windows.html) - Producing the Windows build.
- [Exporting projects](https://docs.godotengine.org/en/stable/tutorials/export/exporting_projects.html) - PCK and executable packaging.
- [Exporting packs and patches](https://docs.godotengine.org/en/stable/tutorials/export/exporting_pcks.html) - Optional modular content distribution.

## Physics, vehicles, and traffic

- [Physics introduction](https://docs.godotengine.org/en/stable/tutorials/physics/physics_introduction.html) - Physics nodes and collision concepts.
- [Physics in Godot 4](https://docs.godotengine.org/en/stable/tutorials/physics/physics_introduction.html) - Modern collision and physics behavior.
- [Jolt Physics in Godot](https://godotengine.org/article/introducing-godot-jolt/) - Official project announcement for the Jolt integration.
- [Godot Jolt repository](https://github.com/godot-jolt/godot-jolt) - Implementation details and supported Godot versions.
- [Jolt Physics overview](https://jrouwe.github.io/JoltPhysics/index.html) - Underlying engine documentation.

## Performance and profiling

- [General optimization](https://docs.godotengine.org/en/stable/tutorials/performance/general_optimization.html) - CPU, memory, and project-level profiling guidance.
- [Using the profiler](https://docs.godotengine.org/en/stable/tutorials/performance/using_the_profiler.html) - Frame time and script call analysis.
- [CPU optimization](https://docs.godotengine.org/en/stable/tutorials/performance/cpu_optimization.html) - Simulation and script loops.
- [GPU optimization](https://docs.godotengine.org/en/stable/tutorials/performance/gpu_optimization.html) - Rendering many buildings, vehicles, and weather particles.
- [Batching](https://docs.godotengine.org/en/stable/tutorials/performance/batching.html) - Reducing draw calls.
- [Large world coordinates](https://docs.godotengine.org/en/stable/tutorials/3d/large_worlds.html) - Camera and floating-point behavior for broad 3D maps.

## Recommended reading order

1. Godot 4.7 documentation and GDScript basics.
2. Scene organization and node-versus-script guidance.
3. 3D introduction, transforms, camera, and environment.
4. InputEvent, mouse coordinates, UI themes, and pausing.
5. AStarGrid2D and RandomNumberGenerator.
6. JSON, FileAccess, Data Paths, and saving games.
7. MultiMeshInstance3D, particles, shaders, and audio.
8. Command line, headless scripts, profiling, and Windows export.
