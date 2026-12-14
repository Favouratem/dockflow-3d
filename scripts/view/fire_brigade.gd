class_name FireBrigade
extends Node3D
## Fires at the dock doors and the fire brigade (Simulation.start_fire, call_fire_brigade), drawn:
## flames, smoke and a flickering light at the burning door, and the fire engine. The engine stands
## at the fire station until the player clicks the station; then it drives with flashing beacons
## along the streets and through the yard gate to the burning door, sprays water until the fire is
## out, and drives back. Its two firefighters (EmergencyCrew) get out, pull the hose and spray. Its position follows the simulation's clock, so it arrives exactly when
## the simulation says it does (fire_response_s) at every game speed.
##
## The route assumes the town's layout (WorldMap): the station east of the site, between the north
## and south main roads, facing the east-west street half way down the site.

const ENGINE_LENGTH := 8.8
const DAMP_S := 3.0  ## real seconds the firefighters stay when the fire is out
const REAL := 60.0  ## simulated seconds per real second at normal speed
const PARK_GAP := 27.0  ## where the engine stops, from the door wall into the yard (past docked trailers)
const HOME_SPEED := 1.0  ## fraction of the outward time the drive home takes

var layout: TerminalLayout
var world: WorldMap
var sounds: Sounds  ## set before setup: the crackle, siren and hose (when generated)
var _crackle: AudioStreamPlayer3D
var _siren: AudioStreamPlayer3D
var _hose: AudioStreamPlayer3D
var engine: WheeledModel
var crew: EmergencyCrew
var _hose_line: MeshInstance3D
var _damping := 0.0  ## how long they still stay after the fire
var _spots: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  ## the firefighters' places at the fire
var _beacons: Array[OmniLight3D] = []
var _beacon_meshes: Array[MeshInstance3D] = []
var _fire: Node3D
var _flames: GPUParticles3D
var _smoke: GPUParticles3D
var _glow: OmniLight3D
var _water: GPUParticles3D
var _station_label: Label3D
var _route: PackedVector3Array = []
var _lengths: PackedFloat32Array = []  ## distance along the route at each point
var _route_door := ""  ## the door the route was built for
var _progress := 0.0  ## 0 at the station .. 1 at the fire
var _time := 0.0


func setup(terminal: TerminalLayout, world_map: WorldMap) -> void:
	layout = terminal
	world = world_map
	engine = _make_engine()
	add_child(engine)
	crew = EmergencyCrew.make(Worker.FIREFIGHTER)
	add_child(crew)
	_hose_line = MeshInstance3D.new()
	_hose_line.mesh = BoxMesh.new()
	(_hose_line.mesh as BoxMesh).size = Vector3(0.09, 0.09, 1.0)
	_hose_line.material_override = Models.material(Color8(196, 170, 96))
	add_child(_hose_line)
	_make_fire()
	if sounds:
		_crackle = _attach(sounds.player_3d("fire", 20.0), _fire, Vector3(0, 2, 0))
		_siren = _attach(sounds.player_3d("siren", 40.0), engine, Vector3(0, 3, 2))
		_hose = _attach(sounds.player_3d("hose", 20.0), engine, Vector3(0, 4, 0))
	_station_label = Label3D.new()
	_station_label.text = "FIRE STATION"
	_station_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_station_label.fixed_size = true
	_station_label.pixel_size = 0.0012
	_station_label.font_size = 40
	_station_label.outline_size = 12
	_station_label.no_depth_test = true
	_station_label.position = world.fire_engine_home + Vector3(0, 16.0, -10.0)
	add_child(_station_label)
	reset()


## Back at the station, no fire (a new shift).
func reset() -> void:
	_progress = 0.0
	_damping = 0.0
	_route_door = ""
	_fire.visible = false
	_sound(_crackle, false)
	_sound(_siren, false)
	_sound(_hose, false)
	_flames.emitting = false
	_smoke.emitting = false
	_water.emitting = false
	_place_home()


## True when a click at this ground point (or near the station's label on screen) is on the station.
func clicked(point: Vector3, screen: Vector2, camera: Camera3D) -> bool:
	if world.fire_station.has_point(Vector2(point.x, point.z)):
		return true
	if camera.is_position_behind(_station_label.global_position):
		return false
	return camera.unproject_position(_station_label.global_position).distance_to(screen) < 60.0


## Each frame: frac is the part of the next simulated second already shown, rate the simulated
## seconds per real second now.
func sync(sim: Simulation, frac: float, rate: float, delta: float) -> void:
	_time += delta
	var burning := sim.fire_door != null
	var called := burning and sim.brigade_called_s >= 0
	_station_label.modulate = Color8(255, 90, 80) if burning and not called else Color8(255, 220, 200)
	_station_label.text = "FIRE STATION\nclick: call the brigade (%d cr)" % sim.config.fire_call_cost if burning and not called else "FIRE STATION"
	# The fire.
	_fire.visible = burning
	_flames.emitting = burning
	_smoke.emitting = burning
	var spraying := false
	if burning:
		var door := sim.fire_door
		var side := -1 if door.inbound else 1
		_fire.position = layout.cell_to_world(door.position)  # in the doorway: seen from inside and out
		var key := "%d:%d" % [side, door.id]
		if key != _route_door:
			_build_route(door)
			_route_door = key
		var now := sim.now + frac
		if called:
			var before := _progress
			_progress = clampf((now - sim.brigade_called_s) / float(sim.config.fire_response_s), 0.0, 1.0)
			spraying = _progress >= 1.0
			if before < 1.0 and spraying and sounds:  # pulls up at the fire
				sounds.arrive("door_suv")
		# Dying down while the water is on it.
		var dying := 1.0
		if spraying:
			dying = 1.0 - clampf((now - sim.brigade_arrives_s) / float(sim.config.fire_extinguish_s), 0.0, 0.85)
		_flames.amount_ratio = dying
		_glow.light_energy = (2.5 + sin(_time * 23.0) * 0.6 + sin(_time * 7.0) * 0.5) * dying
	var pace := clampf(rate / REAL, 0.0, 6.0)
	var water := false
	if spraying:
		_damping = DAMP_S
		water = _fight(pace, delta)
	elif not burning and _damping > 0.0 and _progress >= 1.0:
		_damping -= delta * pace
		water = _fight(pace, delta) and _damping > DAMP_S / 2.0  # the embers
	elif burning:
		if called or _progress > 0.0:
			crew.ride()
	elif not crew.aboard:
		crew.come_back(engine, pace, delta)
	elif _progress > 0.0 and not _route.is_empty():
		# Home again, a little slower than the rush out.
		_progress = maxf(0.0, _progress - delta * rate * HOME_SPEED / sim.config.fire_response_s)
	_water.emitting = water
	engine.open = not crew.aboard
	if _progress <= 0.0 or _route.is_empty():
		_place_home()
	else:
		_place_on_route(_progress, burning or not crew.aboard or _damping > 0.0)
	_hose_line.visible = false
	if not crew.aboard and crew.people[0].pose == Worker.Pose.CARRY:
		_pull_hose(crew.people[0].position + Vector3(0, 1.25, 0))
	if water:
		var ahead := (_fire.position - crew.people[0].position).normalized()
		var nozzle := crew.people[0].position + Vector3(0, 1.35, 0) + Vector3(ahead.x, 0, ahead.z) * 0.6
		_water.global_position = nozzle
		var to_fire := _fire.position + Vector3(0, 2.0, 0) - nozzle
		_water.look_at(nozzle + to_fire.normalized(), Vector3.UP)
		(_water.process_material as ParticleProcessMaterial).initial_velocity_min = sqrt(to_fire.length() * 9.8) * 1.05
		(_water.process_material as ParticleProcessMaterial).initial_velocity_max = sqrt(to_fire.length() * 9.8) * 1.15
	_sound(_crackle, burning)
	_sound(_siren, _progress > 0.0 and _progress < 1.0)
	_sound(_hose, water)
	var flashing := _progress > 0.0 or called
	for i in _beacons.size():
		var on := flashing and int(_time * 6.0 + i) % 2 == 0
		_beacons[i].visible = on
		_beacon_meshes[i].visible = on


func _attach(player: AudioStreamPlayer3D, parent: Node3D, at: Vector3) -> AudioStreamPlayer3D:
	if player != null:
		player.position = at
		parent.add_child(player)
	return player


func _sound(player: AudioStreamPlayer3D, on: bool) -> void:
	if player != null and player.playing != on:
		player.playing = on


# ------------------------------------------------------------------ the route


## Station -> street -> east main road -> north or south main road -> the yard gate -> the door.
func _build_route(door: DockDoor) -> void:
	var home := world.fire_engine_home
	var side := -1 if door.inbound else 1
	var gate := Surroundings.gate(layout, side)
	var main_z := world.north_z if side < 0 else world.south_z
	var wall_z := 0.0 if side < 0 else layout.height * TerminalLayout.CELL_SIZE
	var stop := Vector3(layout.cell_to_world(door.position).x, 0, wall_z + side * PARK_GAP)
	var points := [
		home,
		Vector3(home.x, 0, world.mid_z),
		Vector3(world.east_x, 0, world.mid_z),
		Vector3(world.east_x, 0, main_z),
		Vector3(gate.x, 0, main_z),
		gate,
		Vector3(gate.x, 0, stop.z),
		stop,
	]
	_route = PackedVector3Array()
	_lengths = PackedFloat32Array()
	var total := 0.0
	for p: Vector3 in points:
		if not _route.is_empty():
			if p.distance_to(_route[-1]) < 0.01:
				continue
			total += p.distance_to(_route[-1])
		_route.append(p)
		_lengths.append(total)


func _place_on_route(progress: float, outward: bool) -> void:
	var along := progress * _lengths[-1]
	var i := 1
	while i < _route.size() - 1 and _lengths[i] < along:
		i += 1
	var a := _route[i - 1]
	var b := _route[i]
	var t := (along - _lengths[i - 1]) / maxf(0.001, _lengths[i] - _lengths[i - 1])
	engine.position = a.lerp(b, clampf(t, 0.0, 1.0))
	var heading := (b - a) if outward else (a - b)
	if progress >= 1.0:
		heading = _fire.position - engine.position  # parked facing the fire
	if heading.length() > 0.01:
		engine.rotation.y = atan2(heading.x, heading.z)


func _place_home() -> void:
	engine.position = world.fire_engine_home
	engine.rotation.y = 0.0  # facing the street
	crew.at_home(engine)


## The firefighters run to their places between the engine and the fire, one with the nozzle and one behind on
## the hose. True once the water can flow.
func _fight(pace: float, delta: float) -> bool:
	var ahead := _fire.position - engine.position
	ahead = Vector3(ahead.x, 0, ahead.z).normalized()
	var aside := Vector3(ahead.z, 0, -ahead.x)
	_spots[0] = engine.position + ahead * 7.0 + aside * 2.6
	_spots[1] = _spots[0] - ahead * 1.6 + aside * 0.3
	var there := crew.go_to(engine, _spots, _fire.position, pace, delta)
	for person in crew.people:
		person.pose = Worker.Pose.CARRY
	return there


# ------------------------------------------------------------------ models


## The player's fire engine, with lenses and lights over its light bar that flash red and blue.
func _make_engine() -> WheeledModel:
	var root := WheeledModel.make("emergency/fire-engine", ENGINE_LENGTH)
	root.name = "FireEngine"
	for i in 2:
		var x := 0.44 - i * 0.88
		var colour := Color8(255, 40, 30) if i == 0 else Color8(40, 90, 255)
		var lens := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.9, 0.2, 0.34)
		lens.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = colour
		mat.emission_enabled = true
		mat.emission = colour
		mat.emission_energy_multiplier = 6.0
		lens.material_override = mat
		lens.position = Vector3(x, 3.11, 3.57)
		lens.visible = false
		root.add_child(lens)
		_beacon_meshes.append(lens)
		var light := OmniLight3D.new()
		light.light_color = colour
		light.light_energy = 3.0
		light.omni_range = 9.0
		light.position = Vector3(x, 3.6, 3.6)
		light.visible = false
		root.add_child(light)
		_beacons.append(light)
	return root


## The hose from the engine's pump to the firefighter's hands.
func _pull_hose(to: Vector3) -> void:
	var from := engine.position + engine.basis * Vector3(1.5, 1.1, 0.2)
	_hose_line.visible = from.distance_to(to) > 0.5
	if _hose_line.visible:
		_hose_line.look_at_from_position((from + to) / 2.0, to)
		_hose_line.scale = Vector3(1, 1, from.distance_to(to))


func _make_fire() -> void:
	_fire = Node3D.new()
	_fire.name = "Fire"
	add_child(_fire)
	_flames = _particles(200, 1.0, _flame_material(), Vector2(2.2, 2.8))
	var flame_process := _flames.process_material as ParticleProcessMaterial
	flame_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	flame_process.emission_box_extents = Vector3(1.9, 0.6, 2.4)
	flame_process.direction = Vector3.UP
	flame_process.spread = 12.0
	flame_process.initial_velocity_min = 2.5
	flame_process.initial_velocity_max = 5.0
	flame_process.gravity = Vector3(0, 1.5, 0)
	flame_process.scale_min = 0.7
	flame_process.scale_max = 1.5
	flame_process.color_ramp = _ramp([Color(1, 0.9, 0.4, 1.0), Color(1, 0.5, 0.08, 1.0), Color(0.9, 0.18, 0.04, 0.8), Color(0.3, 0.08, 0.04, 0.0)])
	flame_process.scale_curve = _curve([1.0, 0.8, 0.3])
	_fire.add_child(_flames)
	_smoke = _particles(50, 4.0, _smoke_material(), Vector2(3.0, 3.0))
	var smoke_process := _smoke.process_material as ParticleProcessMaterial
	smoke_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	smoke_process.emission_box_extents = Vector3(1.8, 0.5, 0.8)
	smoke_process.direction = Vector3(0.3, 1, 0.2)
	smoke_process.spread = 18.0
	smoke_process.initial_velocity_min = 2.5
	smoke_process.initial_velocity_max = 4.0
	smoke_process.gravity = Vector3(0.6, 0.6, 0.3)
	smoke_process.scale_min = 0.8
	smoke_process.scale_max = 1.4
	smoke_process.color_ramp = _ramp([Color(0.25, 0.24, 0.24, 0.0), Color(0.22, 0.21, 0.21, 0.75), Color(0.45, 0.45, 0.46, 0.4), Color(0.6, 0.6, 0.62, 0.0)])
	smoke_process.scale_curve = _curve([0.5, 1.4, 2.6])
	_smoke.position.y = 3.0
	_fire.add_child(_smoke)
	_glow = OmniLight3D.new()
	_glow.light_color = Color8(255, 140, 50)
	_glow.omni_range = 14.0
	_glow.position.y = 2.5
	_fire.add_child(_glow)
	_water = _particles(220, 1.4, _water_material(), Vector2(0.35, 0.35))
	var water_process := _water.process_material as ParticleProcessMaterial
	water_process.direction = Vector3(0, 0.55, -1)  # forward (-z of the node) and up: an arc
	water_process.spread = 3.0
	water_process.gravity = Vector3(0, -9.8, 0)
	water_process.scale_min = 0.6
	water_process.scale_max = 1.3
	water_process.color_ramp = _ramp([Color(0.85, 0.93, 1.0, 0.9), Color(0.75, 0.88, 1.0, 0.6), Color(0.9, 0.95, 1.0, 0.0)])
	_water.local_coords = false
	add_child(_water)


func _particles(amount: int, lifetime: float, material: Material, size: Vector2) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = lifetime
	particles.emitting = false
	particles.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 50, 80))
	particles.process_material = ParticleProcessMaterial.new()
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = material
	particles.draw_pass_1 = quad
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles


func _billboard(additive := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_dot()
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return mat


func _flame_material() -> StandardMaterial3D:
	return _billboard()


func _smoke_material() -> StandardMaterial3D:
	return _billboard()


func _water_material() -> StandardMaterial3D:
	return _billboard()


## A round, soft-edged dot: the shape of every particle here.
static func _soft_dot() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	return texture


static func _ramp(colours: Array) -> GradientTexture1D:
	var offsets := PackedFloat32Array()
	for i in colours.size():
		offsets.append(float(i) / (colours.size() - 1))
	var gradient := Gradient.new()
	gradient.offsets = offsets
	gradient.colors = PackedColorArray(colours)
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	return texture


static func _curve(values: Array) -> CurveTexture:
	var curve := Curve.new()
	curve.max_value = 4.0
	for i in values.size():
		curve.add_point(Vector2(float(i) / (values.size() - 1), values[i]))
	var texture := CurveTexture.new()
	texture.curve = curve
	return texture

