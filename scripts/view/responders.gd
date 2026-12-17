class_name Responders
extends Node3D
## The ambulance and the police, drawn (Simulation.injure / call_ambulance, start_theft /
## call_police). The ambulance waits at the HOSPITAL and the patrol car at the POLICE station;
## when the player clicks the building, it drives with flashing beacons along the streets and
## through the yard gate to the yard beside the hall, and home again once the job is done. Like the
## fire engine (FireBrigade) its place follows the simulation's clock, so it arrives exactly when
## the simulation says. Two officers (EmergencyCrew) come with the patrol car; a paramedic and a patroller come with
## the ambulance and walk in through the nearest dock door to the hurt driver, and back when the treatment is over.
## The thieves' van stands in the exit yard while a theft goes on, and two thieves (Worker.THIEF) carry staged pallets
## to it; when the police come they put their hands up and are led to the patrol car, which drives them off. Thieves who
## get away run to the van and it drives out of the gate.

const PARK_GAP := 27.0  ## where they stop, from the door wall into the yard (past docked trailers)
const VAN_GAP := 30.0
const CRUISER_LENGTH := 5.0
const AMBULANCE_LENGTH := 6.0
const SQUEEZE := 1.6  ## the medics pass a docked trailer this far from the door's middle
const MEDICS_THERE := 0.4  ## the medics reach the driver by this part of the treatment, however far they run
const ARREST_S := 4.5  ## real seconds at normal speed from the police's arrival to the thieves being aboard (the car then drives off)
const ARREST_FIT := 0.85  ## the officers' walk fits in this part of it
const LED := 1.4  ## an officer takes hold of a thief within this distance
const THIEF_WALK := 2.4  ## metres a second a thief walks with a pallet
const THIEF_RUN := 7.0
const VAN_SPEED := 11.0
const STRETCHER_LENGTH := 2.0
const STRETCHER_WIDTH := 0.6
const STRETCHER_HEIGHT := 0.8  ## the frame's height above the floor
const REAL := 60.0  ## simulated seconds per real second at normal speed

var layout: TerminalLayout
var world: WorldMap
var sounds: Sounds
var ambulance: Vehicle
var police: Vehicle
var van: Node3D
var officers: EmergencyCrew
var medics: EmergencyCrew
var thieves: Array[Worker] = []
var thief_phase := ""  ## "", "stealing", "caught", "led", "aboard" (until the car is home) or "escaping"
var patient := Vector3.INF  ## where the hurt driver lies (set by SimView each frame)
var beside := Vector3.INF  ## ... and the middle of their forklift
var patient_kind := Worker.PICKER  ## the hurt driver's model (set by SimView with the patient)
var stretcher: Node3D  ## carries the hurt driver (a Worker named "Patient" lies on it) between the two medics
var carrying := false  ## the medics are carrying the stretcher to the ambulance
var _loaded := false  ## the ambulance drives home with the patient aboard (siren on)
var _treating := false  ## the ambulance was at the scene in the last frame
var _last_patient := Vector3.INF  ## where the hurt driver lay, when last seen
var _last_kind := Worker.PICKER
var _heading := 0.0  ## the way the stretcher faces
var _hurry := 0.0  ## the medics' least pace on this call, per simulated second a real second
var _arrest := 0.0  ## how long the officers still stay at the van
var _coming := false  ## the police were on their way in the last frame
var _theft_seen := false  ## a theft went on in the last frame
var _beat: Array[int] = [0, 0]  ## each thief's next point on the way between the staging cell and the van
var _beat_dir: Array[int] = [1, 1]
var _led: Array[bool] = [false, false]
var _spots: Array[Vector3] = []  ## where the thieves stood when the police came
var _planned := false  ## the officers' ways are made
var _door_x := 0.0  ## the theft door's middle (world x)
var _fit := 0.0  ## the officers' least pace on this arrest
var _escape := 0  ## 0 not, 1 the thieves run to the van, 2 the van drives off
var _route := PackedVector3Array()
var _along := 0
var _paths: Array = []  ## the officers' ways: to a thief, and with them to the car's door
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
	var siren_on := false
	var siren_starts := 0  ## how often the siren was switched on (tests)


func setup(terminal: TerminalLayout, world_map: WorldMap) -> void:
	layout = terminal
	world = world_map
	ambulance = _vehicle(_make_ambulance(), world.ambulance_home, "ambulance_siren")
	police = _vehicle(_make_police_car(), world.police_home, "police_siren")
	officers = EmergencyCrew.make(Worker.POLICE)
	add_child(officers)
	medics = EmergencyCrew.make(Worker.PARAMEDIC, Worker.PATROLLER)
	add_child(medics)
	stretcher = _make_stretcher()
	stretcher.visible = false
	add_child(stretcher)
	van = _make_van()
	van.visible = false
	add_child(van)
	for i in 2:
		var thief := Worker.make(Worker.THIEF, 1.08)
		thief.visible = false
		thieves.append(thief)
		add_child(thief)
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
	for thief in thieves:
		thief.visible = false
		thief.pose = Worker.Pose.NONE
	thief_phase = ""
	_arrest = 0.0
	_coming = false
	_theft_seen = false
	_escape = 0
	_led = [false, false]
	officers.at_home(police.node)
	medics.at_home(ambulance.node)
	stretcher.visible = false
	carrying = false
	_loaded = false
	_treating = false
	_last_patient = Vector3.INF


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
	if patient != Vector3.INF:
		_last_patient = patient
		_last_kind = patient_kind
	if amb_called:
		if carrying or _loaded:  # a new call while the last patient is still on the way: that trip is over
			carrying = false
			_loaded = false
			stretcher.visible = false
		_trip(ambulance, true, (now - sim.ambulance_called_s) / float(cfg.ambulance_response_s), rate, delta, cfg.ambulance_response_s)
		if ambulance.progress >= 1.0 and patient != Vector3.INF:
			var paths := _medic_paths(sim)
			_hurry = _length(paths[0]) / (EmergencyCrew.RUN * MEDICS_THERE * cfg.treatment_s)
			medics.follow(ambulance.node, paths, patient, maxf(pace, _hurry * rate), delta)
			for person in medics.people:
				person.pose = Worker.Pose.TALK if person.position.distance_to(patient) < 1.6 else Worker.Pose.NONE
		else:
			medics.ride()
	elif not medics.aboard:  # the treatment is over: the medics carry the driver back to the ambulance
		if _treating and _last_patient != Vector3.INF:
			_begin_carry()
		medics.come_back(ambulance.node, maxf(pace, _hurry * rate), delta)
		if carrying and medics.aboard:  # the van takes the stretcher: off with the patient
			carrying = false
			stretcher.visible = false
			_loaded = true
		elif carrying:
			_carry(delta)
		_flash(ambulance, true)
	else:
		_trip(ambulance, false, 0.0, rate, delta, cfg.ambulance_response_s)
		if _loaded and ambulance.progress <= 0.0:
			_loaded = false
		if ambulance.progress <= 0.0:
			medics.at_home(ambulance.node)
	_treating = amb_called
	_hospital_label.modulate = Color8(255, 110, 110) if hurt != null and not amb_called else Color8(255, 235, 235)
	_hospital_label.text = "HOSPITAL\nclick: call an ambulance (%d cr)" % cfg.ambulance_cost if hurt != null and not amb_called else "HOSPITAL"
	# The police: to the thieves' van at the exit door.
	var theft := sim.theft_door >= 0
	var pol_called := theft and sim.police_called_s >= 0
	var ended := _last_theft_event(sim) if _theft_seen and not theft else ""
	if _coming and not theft and ended == "THIEVES_CAUGHT":
		_begin_arrest()
	elif _theft_seen and not theft and ended == "THIEVES_ESCAPED":
		_begin_escape()
	_coming = pol_called
	_theft_seen = theft
	if theft:
		_arrest = 0.0
		_escape = 0
	van.visible = theft or _arrest > 0.0 or _escape > 0
	if theft:
		var x := layout.cell_to_world(sim.outbound_doors[sim.theft_door].position).x
		var wall_z := layout.height * TerminalLayout.CELL_SIZE
		_door_x = x
		van.position = Vector3(x, 0, wall_z + VAN_GAP)
		van.rotation.y = 0.0
		_route_for(police, "theft:%d" % sim.theft_door, 1, x + 5.0, VAN_GAP + 7.0, false)
		_steal(sim, pace, delta)
	elif _escape > 0:
		_escaping(pace, delta)
	if _arrest > 0.0:  # the officers fetch the thieves and lead them to the car
		_arrest -= delta * pace
		_trip(police, true, 1.0, rate, delta, cfg.police_response_s)
		_arresting(pace, delta)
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
	if thief_phase == "aboard" and police.progress <= 0.0 and _arrest <= 0.0:
		thief_phase = ""


## The injury is over: the stretcher comes out beside the driver's spot.
func _begin_carry() -> void:
	carrying = true
	for worker: Worker in stretcher.get_node("Bed").get_children():
		worker.visible = worker.kind == _last_kind
	stretcher.position = Vector3(_last_patient.x, 0, _last_patient.z)
	stretcher.visible = true
	var to_van := ambulance.node.position - stretcher.position
	_heading = atan2(to_van.x, to_van.z)
	stretcher.rotation.y = _heading


## Each frame of the carry: the stretcher sits half way between the medics, facing along their way.
func _carry(delta: float) -> void:
	for person in medics.people:
		person.pose = Worker.Pose.CARRY
	var mid := (medics.people[0].position + medics.people[1].position) / 2.0
	mid.y = 0.0
	var moved := mid - stretcher.position
	moved.y = 0.0
	if moved.length() > 0.002:
		_heading = lerp_angle(_heading, atan2(moved.x, moved.z), minf(1.0, 10.0 * delta))
	stretcher.position = mid
	stretcher.rotation.y = _heading
	stretcher.visible = mid.distance_to(ambulance.node.position) > 1.8  # it slides in behind the van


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


## How the last theft ended or began: "THIEVES_CAUGHT", "THIEVES_ESCAPED" or "THEFT_STARTED".
func _last_theft_event(sim: Simulation) -> String:
	for i in range(sim.events.size() - 1, -1, -1):
		var event: String = sim.events[i].event
		if event in ["THIEVES_CAUGHT", "THIEVES_ESCAPED", "THEFT_STARTED"]:
			return event
	return ""


## The thieves walk between the staging cells nearest the exit door and the van's back doors, a pallet in their arms on
## the way to the van.
func _steal(sim: Simulation, pace: float, delta: float) -> void:
	thief_phase = "stealing"
	if not (thieves[0].visible and thieves[1].visible):
		for i in 2:
			thieves[i].visible = true
			thieves[i].pose = Worker.Pose.NONE
			thieves[i].position = _cycle(sim, i)[0]
			_beat[i] = 1
			_beat_dir[i] = 1
	for i in 2:
		var points := _cycle(sim, i)
		var thief := thieves[i]
		var target := points[_beat[i]]
		thief.position = thief.position.move_toward(target, THIEF_WALK * pace * delta)
		if thief.position.distance_to(target) < 0.01:
			_beat[i] += _beat_dir[i]
			if _beat[i] > points.size() - 1:
				_beat[i] = points.size() - 2
				_beat_dir[i] = -1
			elif _beat[i] < 0:
				_beat[i] = 1
				_beat_dir[i] = 1
		thief.pose = Worker.Pose.CARRY if _beat_dir[i] < 0 else Worker.Pose.NONE
		thief.rest_yaw = 0.0


## One thief's beat: the van's back door, out through the hall door's gap, a staging cell. The gap is beside the
## docked trailer, as the medics' (SQUEEZE).
func _cycle(sim: Simulation, i: int) -> Array[Vector3]:
	var door := sim.outbound_doors[sim.theft_door].position
	var cells: Array = layout.staging_cells.duplicate()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a - door).length_squared() < Vector2(b - door).length_squared())
	var cell := door
	if not cells.is_empty():
		cell = cells[mini(i, cells.size() - 1)]
	var wall_z := layout.height * TerminalLayout.CELL_SIZE
	var gap_x := layout.cell_to_world(door).x + (-SQUEEZE if i == 0 else SQUEEZE)
	var spot := layout.cell_to_world(cell)
	spot.y = 0.0
	var points: Array[Vector3] = [van.position + Vector3((i * 2 - 1) * 0.8, 0, -2.6)]
	points.append(Vector3(gap_x, 0, wall_z + 2.0))
	if spot.z < wall_z - 1.0:
		points.append(Vector3(gap_x, 0, wall_z - 2.0))
	points.append(spot)
	return points


## The police have come: the thieves stop where they stand with their hands up, and each officer walks to one, then
## back to the car's door with the thief beside them.
func _begin_arrest() -> void:
	if not thieves[0].visible:  # no theft was seen: they stand at the van
		for i in 2:
			thieves[i].visible = true
			thieves[i].position = van.position + Vector3((i * 2 - 1) * 0.8, 0, -2.6)
	_arrest = ARREST_S
	thief_phase = "caught"
	_led = [false, false]
	_spots = []
	_planned = false
	for thief in thieves:
		thief.pose = Worker.Pose.HANDS_UP
		_spots.append(thief.position)


## The officers' ways, made on the first frame the patrol car stands at the scene (so its door is where they walk
## back to): through the hall door's gap (beside the docked trailer, as the thieves) to a thief inside, to the thief,
## and with them to the car.
func _plan_arrest() -> void:
	_planned = true
	var wall_z := layout.height * TerminalLayout.CELL_SIZE
	var paths: Array = []
	_fit = 0.0
	for i in 2:
		var spot := _spots[i]
		var door := _car_door(i)
		var inside := spot.z < wall_z - 0.5
		var gap_x := _door_x + (-SQUEEZE if i == 0 else SQUEEZE)
		var gap: Array[Vector3] = [Vector3(gap_x, 0, wall_z + 2.0), Vector3(gap_x, 0, wall_z - 2.0)]
		var toward := ((gap[0] if inside else door) - spot)
		toward.y = 0.0
		toward = toward.normalized() if toward.length() > 0.01 else Vector3.BACK
		thieves[i].rest_yaw = atan2(toward.x, toward.z)
		var path: Array[Vector3] = []
		if inside:
			path.append_array(gap)
		path.append(spot + toward * 0.9)
		if inside:
			path.append_array([gap[1], gap[0]])
		path.append(door)
		paths.append(path)
		var total := police.node.position.distance_to(path[0])
		for k in range(1, path.size()):
			total += path[k - 1].distance_to(path[k])
		_fit = maxf(_fit, total / (EmergencyCrew.RUN * ARREST_S * ARREST_FIT))
	_paths = paths


## Where officer i gets in and out of the patrol car.
func _car_door(i: int) -> Vector3:
	var at := police.node.position + police.node.basis * Vector3(EmergencyCrew.DOOR.x * (1 - 2 * i), 0, EmergencyCrew.DOOR.z)
	at.y = 0.0
	return at


func _arresting(pace: float, delta: float) -> void:
	if not _planned:
		_plan_arrest()
	var eff := pace if pace <= 0.0 else maxf(pace, _fit)
	officers.follow(police.node, _paths, van.position, eff, delta)
	var aboard := 0
	for i in 2:
		var officer := officers.people[i]
		var thief := thieves[i]
		if not thief.visible:
			aboard += 1
			continue
		if not _led[i] and officer.position.distance_to(_spots[i]) < LED:
			_led[i] = true
		if _led[i]:
			var away := (_car_door(i) - _spots[i])
			away.y = 0.0
			var behind := officer.position - away.normalized() * 0.9
			thief.position = thief.position.move_toward(behind, EmergencyCrew.RUN * eff * delta * 1.5)
			thief.rest_yaw = officer.rotation.y
			if officer.position.distance_to(_car_door(i)) < 0.05:
				thief.visible = false
				thief.pose = Worker.Pose.NONE
				aboard += 1
	if _led[0] or _led[1]:
		thief_phase = "led"
	if aboard == 2 or _arrest <= 0.0:  # in the car: it drives off with its lights on
		for thief in thieves:
			thief.visible = false
			thief.pose = Worker.Pose.NONE
		officers.ride()
		_arrest = 0.0
		thief_phase = "aboard"


## The thieves got away: they run to the van, which drives out of the gate.
func _begin_escape() -> void:
	_escape = 1
	thief_phase = "escaping"
	for thief in thieves:
		thief.pose = Worker.Pose.NONE


func _escaping(pace: float, delta: float) -> void:
	thief_phase = "escaping"
	var eff := pace if pace <= 0.0 else maxf(pace, 1.0)
	if _escape == 1:
		var left := 0
		for i in 2:
			var thief := thieves[i]
			if not thief.visible:
				continue
			var back := van.position + Vector3((i * 2 - 1) * 0.4, 0, -1.9)
			thief.pose = Worker.Pose.NONE
			thief.position = thief.position.move_toward(back, THIEF_RUN * eff * delta)
			if thief.position.distance_to(back) < 0.05:
				thief.visible = false
			else:
				left += 1
		if left == 0:
			var gate := Surroundings.gate(layout, 1)
			_route = PackedVector3Array([van.position, Vector3(gate.x, 0, van.position.z), gate, Vector3(gate.x, 0, gate.z + 40.0)])
			_along = 1
			_escape = 2
	else:
		var target := _route[_along]
		var heading := target - van.position
		if heading.length() > 0.01:
			van.rotation.y = lerp_angle(van.rotation.y, atan2(heading.x, heading.z), minf(1.0, 8.0 * delta))
		van.position = van.position.move_toward(target, VAN_SPEED * eff * delta)
		if van.position.distance_to(target) < 0.01:
			_along += 1
			if _along >= _route.size():
				_escape = 0
				van.visible = false
				thief_phase = ""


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
	_siren(v, moving and (called or (v == ambulance and _loaded)))  # the drive home with the patient keeps its siren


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
	if on and not v.siren_on:
		v.siren_starts += 1
	v.siren_on = on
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


## A trolley from boxes: frame, mattress and four small wheels, the hurt driver (Worker) lying on it.
func _make_stretcher() -> Node3D:
	var root := Node3D.new()
	root.name = "Stretcher"
	var steel := Models.material(Color8(170, 175, 182))
	var mattress := Models.material(Color8(235, 238, 240))
	var rubber := Models.material(Color8(30, 30, 34))
	_box(root, Vector3(STRETCHER_WIDTH, 0.06, STRETCHER_LENGTH), Vector3(0, STRETCHER_HEIGHT, 0), steel)
	_box(root, Vector3(STRETCHER_WIDTH - 0.06, 0.1, STRETCHER_LENGTH - 0.1), Vector3(0, STRETCHER_HEIGHT + 0.08, 0), mattress)
	for x: float in [-0.25, 0.25]:
		for z: float in [-0.8, 0.8]:
			_box(root, Vector3(0.04, STRETCHER_HEIGHT - 0.1, 0.04), Vector3(x, (STRETCHER_HEIGHT - 0.1) / 2.0 + 0.1, z), steel)
			_box(root, Vector3(0.08, 0.1, 0.1), Vector3(x, 0.05, z), rubber)
	var bed := Node3D.new()  # lying on its back, head to the rear
	bed.name = "Bed"
	bed.position = Vector3(0, STRETCHER_HEIGHT + 0.14, 0.0)
	root.add_child(bed)
	for kind: String in [Worker.PICKER, Worker.APPRENTICE]:
		var lying := Worker.make(kind, TerminalView.DRIVER_SIZE)
		lying.name = "Patient"
		lying.turns = false
		lying.rotation.x = -PI / 2.0
		lying.position = Vector3(0, 0, 0.7)
		lying.visible = false
		bed.add_child(lying)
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
