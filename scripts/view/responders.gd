class_name Responders
extends Node3D
## The ambulance and the police, drawn (Simulation.injure / call_ambulance, start_theft /
## call_police). The ambulance waits at the HOSPITAL and the patrol car at the POLICE station;
## when the player clicks the building, it drives with flashing beacons along the streets and
## through the yard gate to the yard beside the hall, and home again once the job is done. Like the
## fire engine (FireBrigade) its place follows the simulation's clock, so it arrives exactly when
## the simulation says. Two officers (EmergencyCrew) come with the patrol car; a paramedic and a patroller come with
## the ambulance and walk in through the nearest dock door to the hurt driver, and back when the treatment is over.
## The thieves' van stands in the exit yard while a theft goes on.

const PARK_GAP := 27.0  ## where they stop, from the door wall into the yard (past docked trailers)
const VAN_GAP := 30.0
const CRUISER_LENGTH := 5.0
const AMBULANCE_LENGTH := 6.0
const SQUEEZE := 1.6  ## the medics pass a docked trailer this far from the door's middle
const MEDICS_THERE := 0.4  ## the medics reach the driver by this part of the treatment, however far they run
const ARREST_S := 4.0  ## real seconds the officers spend at the caught thieves' van
const REAL := 60.0  ## simulated seconds per real second at normal speed

var layout: TerminalLayout
var world: WorldMap
var sounds: Sounds
var ambulance: Vehicle
var police: Vehicle
var van: Node3D
var officers: EmergencyCrew
var medics: EmergencyCrew
var patient := Vector3.INF  ## where the hurt driver lies (set by SimView each frame)
var beside := Vector3.INF  ## ... and the middle of their forklift
var _hurry := 0.0  ## the medics' least pace on this call, per simulated second a real second
var _arrest := 0.0  ## how long the officers still stay at the van
var _coming := false  ## the police were on their way in the last frame
var _hospital_label: Label3D
var _police_label: Label3D
var _time := 0.0


## One emergency vehicle and its trip.
class Vehicle:
	var node: Node3D
	var home: Vector3
	var route := PackedVector3Array()
	var lengths := PackedFloat32Array()
	var key := ""  ## what the route was built for
	var progress := 0.0  ## 0 at home .. 1 at the scene
	var lights: Array[OmniLight3D] = []
	var lenses: Array[StandardMaterial3D] = []
	var siren: AudioStreamPlayer3D


func setup(terminal: TerminalLayout, world_map: WorldMap) -> void:
	layout = terminal
	world = world_map
	ambulance = _vehicle(_make_ambulance(), world.ambulance_home, "ambulance_siren")
	police = _vehicle(_make_police_car(), world.police_home, "police_siren")
	officers = EmergencyCrew.make(Worker.POLICE)
	add_child(officers)
	medics = EmergencyCrew.make(Worker.PARAMEDIC, Worker.PATROLLER)
	add_child(medics)
	van = _make_van()
	van.visible = false
	add_child(van)
	_hospital_label = _label("HOSPITAL", _top_of(world.hospital, 30.0))
	_police_label = _label("POLICE", _top_of(world.police, 20.0))
	reset()


func reset() -> void:
	for v: Vehicle in [ambulance, police]:
		v.progress = 0.0
		v.key = ""
		_place(v, 0.0, true)
		_flash(v, false)
		_siren(v, false)
	van.visible = false
	_arrest = 0.0
	_coming = false
	officers.at_home(police.node)
	medics.at_home(ambulance.node)


## True when a click (ground point or near the label on screen) is on the hospital.
func clicked_hospital(point: Vector3, screen: Vector2, camera: Camera3D) -> bool:
	return _clicked(world.hospital, _hospital_label, point, screen, camera)


func clicked_police(point: Vector3, screen: Vector2, camera: Camera3D) -> bool:
	return _clicked(world.police, _police_label, point, screen, camera)


## Each frame: frac is the part of the next simulated second already shown, rate the simulated
## seconds per real second now.
func sync(sim: Simulation, frac: float, rate: float, delta: float) -> void:
	_time += delta
	var cfg := sim.config
	var now := sim.now + frac
	# The ambulance: to the hurt driver's side of the hall.
	var hurt := sim.injured_forklift
	var amb_called := hurt != null and sim.ambulance_called_s >= 0
	if hurt != null:
		var cell := layout.cell_to_world(hurt.position)
		var side := -1 if cell.z < layout.height * TerminalLayout.CELL_SIZE / 2.0 else 1
		_route_for(ambulance, "%d:%d" % [hurt.id, side], side, cell.x, PARK_GAP, true)
	var pace := clampf(rate / REAL, 0.0, 6.0)
	if amb_called:
		_trip(ambulance, true, (now - sim.ambulance_called_s) / float(cfg.ambulance_response_s), rate, delta, cfg.ambulance_response_s)
		if ambulance.progress >= 1.0 and patient != Vector3.INF:
			var paths := _medic_paths(sim)
			_hurry = _length(paths[0]) / (EmergencyCrew.RUN * MEDICS_THERE * cfg.treatment_s)
			medics.follow(ambulance.node, paths, patient, maxf(pace, _hurry * rate), delta)
			for person in medics.people:
				person.pose = Worker.Pose.TALK if person.position.distance_to(patient) < 1.6 else Worker.Pose.NONE
		else:
			medics.ride()
	elif not medics.aboard:  # the treatment is over: back to the ambulance first
		medics.come_back(ambulance.node, maxf(pace, _hurry * rate), delta)
		_flash(ambulance, true)
	else:
		_trip(ambulance, false, 0.0, rate, delta, cfg.ambulance_response_s)
		if ambulance.progress <= 0.0:
			medics.at_home(ambulance.node)
	_hospital_label.modulate = Color8(255, 110, 110) if hurt != null and not amb_called else Color8(255, 235, 235)
	_hospital_label.text = "HOSPITAL\nclick: call an ambulance (%d cr)" % cfg.ambulance_cost if hurt != null and not amb_called else "HOSPITAL"
	# The police: to the thieves' van at the exit door.
	var theft := sim.theft_door >= 0
	var pol_called := theft and sim.police_called_s >= 0
	if _coming and not theft and not sim.events.is_empty() and _caught(sim):
		_arrest = ARREST_S
	_coming = pol_called
	if theft:
		_arrest = 0.0
	van.visible = theft or _arrest > 0.0
	if theft:
		var x := layout.cell_to_world(sim.outbound_doors[sim.theft_door].position).x
		var wall_z := layout.height * TerminalLayout.CELL_SIZE
		van.position = Vector3(x, 0, wall_z + VAN_GAP)
		van.rotation.y = 0.0
		_route_for(police, "theft:%d" % sim.theft_door, 1, x + 5.0, VAN_GAP + 7.0, false)
	if _arrest > 0.0:  # they stand at the van's doors with it
		_arrest -= delta * pace
		_trip(police, true, 1.0, rate, delta, cfg.police_response_s)
		var spots: Array[Vector3] = [van.position + Vector3(2.2, 0, 1.8), van.position + Vector3(1.6, 0, -3.0)]
		officers.go_to(police.node, spots, van.position, pace, delta)
	elif pol_called:
		officers.ride()
		_trip(police, true, (now - sim.police_called_s) / float(cfg.police_response_s), rate, delta, cfg.police_response_s)
	elif not officers.aboard:
		officers.come_back(police.node, pace, delta)
		_flash(police, true)
	else:
		_trip(police, false, 0.0, rate, delta, cfg.police_response_s)
		if police.progress <= 0.0:
			officers.at_home(police.node)
	_police_label.modulate = Color8(130, 170, 255) if theft and not pol_called else Color8(225, 235, 255)
	_police_label.text = "POLICE\nclick: call the police (%d cr)" % cfg.police_cost if theft and not pol_called else "POLICE"


## The medics' ways from the ambulance to the hurt driver: along the yard to the nearest dock door on that side,
## past the docked trailer's side, in, and to a place either side of the driver.
func _medic_paths(sim: Simulation) -> Array:
	var stop := ambulance.node.position
	var side := -1 if stop.z < layout.height * TerminalLayout.CELL_SIZE / 2.0 else 1
	var wall_z := 0.0 if side < 0 else layout.height * TerminalLayout.CELL_SIZE
	var door_x := patient.x
	var best := INF
	for door: DockDoor in (sim.inbound_doors if side < 0 else sim.outbound_doors):
		var x := layout.cell_to_world(door.position).x
		if absf(x - patient.x) < best:
			best = absf(x - patient.x)
			door_x = x
	var gap_x := door_x + (SQUEEZE if patient.x >= door_x else -SQUEEZE)
	var out := (patient - beside) if beside != Vector3.INF else Vector3.RIGHT
	out.y = 0.0
	out = out.normalized() if out.length() > 0.01 else Vector3.RIGHT
	var across := Vector3(-out.z, 0, out.x)
	var paths: Array = []
	for i in 2:
		var place := patient + out * 0.7 + across * (0.8 if i == 0 else -0.8)
		place.y = 0.0
		paths.append([Vector3(gap_x, 0, stop.z), Vector3(gap_x, 0, wall_z + side * 2.0), Vector3(gap_x, 0, wall_z - side * 2.0), place])
	return paths


## How far the ambulance's door is from a path's end (metres).
func _length(path: Array) -> float:
	var total := ambulance.node.position.distance_to(path[0])
	for i in range(1, path.size()):
		total += (path[i - 1] as Vector3).distance_to(path[i])
	return total


## Did the last theft end with an arrest?
func _caught(sim: Simulation) -> bool:
	for i in range(sim.events.size() - 1, -1, -1):
		if sim.events[i].event == "THIEVES_CAUGHT":
			return true
		if sim.events[i].event in ["THIEVES_ESCAPED", "THEFT_STARTED"]:
			return false
	return false


## Drives a vehicle out while called (progress from the call time), and home when the job is over.
func _trip(v: Vehicle, called: bool, out_progress: float, rate: float, delta: float, response_s: int) -> void:
	if called:
		var before := v.progress
		v.progress = clampf(out_progress, 0.0, 1.0)
		if before < 1.0 and v.progress >= 1.0 and sounds:  # pulls up at the scene
			sounds.arrive("door_slam" if v == police else "door_suv")
	elif v.progress > 0.0:
		v.progress = maxf(0.0, v.progress - delta * rate / response_s)
	_place(v, v.progress, called)
	var moving := v.progress > 0.0 and v.progress < 1.0
	_flash(v, v.progress > 0.0)
	_siren(v, moving and called)


## Home -> the main roads -> the yard gate on the scene's side -> the scene in the yard.
func _route_for(v: Vehicle, key: String, side: int, x: float, gap: float, from_north_east: bool) -> void:
	if key == v.key or v.progress > 0.0:
		return  # keeps the route of a trip under way
	v.key = key
	var gate := Surroundings.gate(layout, side)
	var main_z := world.north_z if side < 0 else world.south_z
	var wall_z := 0.0 if side < 0 else layout.height * TerminalLayout.CELL_SIZE
	var stop := Vector3(clampf(x, 2.0, layout.width * TerminalLayout.CELL_SIZE - 2.0), 0, wall_z + side * gap)
	var home := v.home
	var points: Array[Vector3] = [home]
	if from_north_east:  # the hospital: out to the north main road, round by the east one if south
		points.append(Vector3(home.x, 0, world.north_z))
		if side > 0:
			points.append(Vector3(world.east_x, 0, world.north_z))
			points.append(Vector3(world.east_x, 0, world.south_z))
	else:  # the police: the street half way down, then the west main road
		points.append(Vector3(home.x, 0, world.mid_z))
		points.append(Vector3(world.west_x, 0, world.mid_z))
		points.append(Vector3(world.west_x, 0, main_z))
	points.append_array([Vector3(gate.x, 0, main_z), gate, Vector3(gate.x, 0, stop.z), stop])
	v.route = PackedVector3Array()
	v.lengths = PackedFloat32Array()
	var total := 0.0
	for p in points:
		if not v.route.is_empty():
			if p.distance_to(v.route[-1]) < 0.01:
				continue
			total += p.distance_to(v.route[-1])
		v.route.append(p)
		v.lengths.append(total)


func _place(v: Vehicle, progress: float, outward: bool) -> void:
	if progress <= 0.0 or v.route.size() < 2:
		v.node.position = v.home
		v.node.rotation.y = 0.0
		return
	var along := progress * v.lengths[-1]
	var i := 1
	while i < v.route.size() - 1 and v.lengths[i] < along:
		i += 1
	var a := v.route[i - 1]
	var b := v.route[i]
	var t := (along - v.lengths[i - 1]) / maxf(0.001, v.lengths[i] - v.lengths[i - 1])
	v.node.position = a.lerp(b, clampf(t, 0.0, 1.0))
	var heading := (b - a) if outward else (a - b)
	if heading.length() > 0.01:
		v.node.rotation.y = atan2(heading.x, heading.z)


func _flash(v: Vehicle, on: bool) -> void:
	for i in v.lights.size():
		var lit := on and int(_time * 6.0 + i) % 2 == 0
		v.lights[i].visible = lit
		v.lenses[i].emission_energy_multiplier = 6.0 if lit else 0.2
		if v == police:  # its own light bar shows while these are off
			(v.node.get_node("Lens%d" % i) as Node3D).visible = lit


func _siren(v: Vehicle, on: bool) -> void:
	if v.siren != null and v.siren.playing != on:
		v.siren.playing = on


func _clicked(lot: Rect2, label: Label3D, point: Vector3, screen: Vector2, camera: Camera3D) -> bool:
	if lot.has_area() and lot.has_point(Vector2(point.x, point.z)):
		return true
	if camera == null or camera.is_position_behind(label.global_position):
		return false
	return camera.unproject_position(label.global_position).distance_to(screen) < 60.0


# ------------------------------------------------------------------ models


func _vehicle(node: Node3D, home: Vector3, siren_key: String) -> Vehicle:
	var v := Vehicle.new()
	v.node = node
	v.home = home
	add_child(node)
	for child in node.get_children():
		if child is OmniLight3D:
			v.lights.append(child)
		elif child is MeshInstance3D and child.name.begins_with("Lens"):
			v.lenses.append((child as MeshInstance3D).material_override)
	if sounds:
		var key := siren_key if sounds.has(siren_key) else "siren"
		v.siren = sounds.player_3d(key, 40.0)
		if v.siren:
			v.siren.position = Vector3(0, 3, 0)
			node.add_child(v.siren)
	return v


## The player's ambulance van, with blue lenses and lights on its roof.
func _make_ambulance() -> Node3D:
	var root := WheeledModel.make("emergency/ambulance-van", AMBULANCE_LENGTH)
	root.name = "Ambulance"
	_beacons(root, [Color8(40, 90, 255), Color8(40, 90, 255)], 2.78, 1.2)
	return root


## The player's police cruiser, with lenses and lights over its light bar.
func _make_police_car() -> Node3D:
	var root := WheeledModel.make("emergency/police-cruiser", CRUISER_LENGTH)
	root.name = "PoliceCar"
	_beacons(root, [Color8(40, 90, 255), Color8(255, 40, 30)], 1.66, 0.2, 0.33)
	return root


## A dark van with no markings, its back doors open towards the hall.
func _make_van() -> Node3D:
	var root := Node3D.new()
	root.name = "ThievesVan"
	var grey := Models.material(Color8(52, 54, 60))
	var glass := Models.material(Color8(26, 30, 36))
	var dark := Models.material(Color8(24, 24, 28))
	_box(root, Vector3(2.1, 2.3, 3.8), Vector3(0, 1.45, 0.6), grey)
	_box(root, Vector3(2.0, 1.5, 1.4), Vector3(0, 1.05, 3.1), grey)
	_box(root, Vector3(1.9, 0.6, 0.08), Vector3(0, 1.45, 3.82), glass)
	_box(root, Vector3(0.95, 2.0, 0.08), Vector3(-1.4, 1.4, -1.6), grey)  # the open back doors
	_box(root, Vector3(0.95, 2.0, 0.08), Vector3(1.4, 1.4, -1.6), grey)
	_wheels(root, dark, [-0.6, 2.9], 0.42, 1.0)
	root.rotation.y = PI
	return root


func _wheels(root: Node3D, material: Material, zs: Array, radius: float, x: float) -> void:
	for z: float in zs:
		for side: float in [-1.0, 1.0]:
			var wheel := MeshInstance3D.new()
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = radius
			cylinder.bottom_radius = radius
			cylinder.height = 0.3
			wheel.mesh = cylinder
			wheel.material_override = material
			wheel.rotation.z = PI / 2.0
			wheel.position = Vector3(side * x, radius, z)
			root.add_child(wheel)


func _beacons(root: Node3D, colours: Array, height: float, z: float, aside := 0.45) -> void:
	for i in colours.size():
		var colour: Color = colours[i]
		var x := (i * 2 - 1) * aside
		var lens := MeshInstance3D.new()
		lens.name = "Lens%d" % i
		var box := BoxMesh.new()
		box.size = Vector3(0.66 if aside < 0.45 else 0.55, 0.18, 0.3)
		lens.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = colour
		mat.emission_enabled = true
		mat.emission = colour
		lens.material_override = mat
		lens.position = Vector3(x, height, z)
		root.add_child(lens)
		var light := OmniLight3D.new()
		light.light_color = colour
		light.light_energy = 3.0
		light.omni_range = 8.0
		light.position = Vector3(x, height + 0.4, z)
		light.visible = false
		root.add_child(light)


func _label(text: String, at: Vector3) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0012
	label.font_size = 40
	label.outline_size = 12
	label.no_depth_test = true
	label.position = at
	add_child(label)
	return label


func _top_of(lot: Rect2, height: float) -> Vector3:
	return Vector3(lot.get_center().x, height, lot.get_center().y)


func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
