class_name CityTraffic
extends Node3D
## Light city traffic, as scenery: cars and buses driving the streets of WorldMap.
## Each vehicle drives one street at a time in its right-hand lane, sometimes turns onto a
## crossing street, keeps a gap to the vehicle ahead, and goes round the roundabouts.

@export var cars := 16
@export var buses := 2

const CAR_MODELS := ["Cars/CAR_03", "Cars/Car_04", "Cars/CAR_03_2", "Cars/Car_04_3", "Cars/CAR_03_1_2"]
const BUS_COLOURS := [Color8(206, 44, 44), Color8(40, 110, 200)]
const TURN_CHANCE := 0.35
const GAP := 14.0  ## metres kept to the vehicle ahead
const RING := 13.5  ## lane radius round a roundabout

var world: WorldMap
var time_scale := 1.0
var _vehicles: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func setup(world_map: WorldMap) -> void:
	world = world_map
	_rng.seed = 7
	var templates: Array[Node3D] = []
	for key in CAR_MODELS:
		templates.append(_lengthwise(Models.city(key)))
	for i in cars + buses:
		var bus := i >= cars
		var body: Node3D = _bus(BUS_COLOURS[i % BUS_COLOURS.size()]) if bus else templates[i % templates.size()].duplicate()
		add_child(body)
		var v := {"node": body, "speed": 0.0, "top": _rng.randf_range(9.0, 13.0) * (0.75 if bus else 1.0), "bus": bus}
		_place(v, world.streets[_rng.randi_range(0, world.streets.size() - 1)], _rng.randf())
		_vehicles.append(v)
	for t in templates:
		t.free()


func _process(delta: float) -> void:
	if world == null:
		return
	var dt := delta * time_scale
	for v in _vehicles:
		_drive(v, dt)


func _drive(v: Dictionary, dt: float) -> void:
	var street: Dictionary = v.street
	var ahead := _gap_ahead(v)
	var target: float = v.top if ahead > GAP * 2.0 else (v.top * (ahead - GAP) / GAP if ahead > GAP else 0.0)
	v.speed = move_toward(v.speed, target, 6.0 * dt)
	var before: float = v.along
	v.along += v.dir * v.speed * dt
	# Crossings passed this frame: maybe turn.
	for other: Dictionary in v.crossings:
		var at: float = other.at
		if (before - at) * (v.along - at) < 0.0 and _rng.randf() < TURN_CHANCE and not _is_roundabout(street, at):
			_place(v, other, -1.0, street.at)
			return
	if v.along < street.from + 3.0 or v.along > street.to - 3.0:
		_end_of_street(v)
	_pose(v, dt)


## At the end of a street: take a crossing street there if there is one, else turn back.
func _end_of_street(v: Dictionary) -> void:
	var street: Dictionary = v.street
	var end: float = street.to if v.dir > 0 else street.from
	for other: Dictionary in v.crossings:
		if absf(float(other.at) - end) < street.half + 12.0:
			_place(v, other, -1.0, street.at)
			return
	v.dir = -v.dir
	v.along = clampf(v.along, street.from + 3.0, street.to - 3.0)


## Puts a vehicle on a street: at fraction t along it, or (t < 0) at position `at` on it.
func _place(v: Dictionary, street: Dictionary, t: float, at := 0.0) -> void:
	v.street = street
	v.crossings = world.crossings_of(street)
	var from: float = street.from + 4.0
	var to: float = street.to - 4.0
	v.along = lerpf(from, to, t) if t >= 0.0 else clampf(at, from, to)
	v.dir = 1.0 if _rng.randf() < 0.5 else -1.0
	if v.along > to - 30.0:
		v.dir = -1.0
	elif v.along < from + 30.0:
		v.dir = 1.0
	v.speed = 0.0 if t >= 0.0 else v.speed * 0.5
	v.snap = true


func _pose(v: Dictionary, dt: float) -> void:
	var street: Dictionary = v.street
	var axis := Vector3.RIGHT if street.ew else Vector3.BACK  # +X for east-west, +Z for north-south
	var heading: Vector3 = axis * v.dir
	var right := Vector3(-heading.z, 0, heading.x)  # traffic keeps right
	var lane: float = 3.5 if street.main else 2.5
	var centre := Vector3(v.along, 0, street.at) if street.ew else Vector3(street.at, 0, v.along)
	# Round a roundabout on its right-hand side.
	for r: Vector2 in world.roundabouts:
		var d := Vector3(r.x, 0, r.y) - centre
		var off_axis := d - axis * d.dot(axis)
		if off_axis.length() < 1.0 and absf(d.dot(axis)) < RING:
			var a := d.dot(axis)
			lane = maxf(lane, sqrt(RING * RING - a * a))
	var goal := centre + right * lane + Vector3(0, 0.05, 0)
	var node: Node3D = v.node
	if v.snap:
		node.position = goal
		v.snap = false
	var step := goal - node.position
	node.position = goal if step.length() > 40.0 else node.position.lerp(goal, clampf(6.0 * dt, 0.0, 1.0))
	if step.length() > 0.05:
		heading = (heading * 2.0 + step.normalized()).normalized()
	node.rotation.y = lerp_angle(node.rotation.y, atan2(-heading.z, heading.x), clampf(8.0 * dt, 0.0, 1.0))


## Distance to the nearest vehicle ahead in the same lane.
func _gap_ahead(v: Dictionary) -> float:
	var best := INF
	for o in _vehicles:
		if o == v or o.street != v.street or o.dir != v.dir:
			continue
		var d: float = (o.along - v.along) * v.dir
		if d > 0.0 and d < best:
			best = d
	return best


func _is_roundabout(street: Dictionary, at: float) -> bool:
	for r: Vector2 in world.roundabouts:
		var p := Vector2(at, street.at) if street.ew else Vector2(street.at, at)
		if p.distance_to(r) < 2.0:
			return true
	return false


## A city bus: long body, window band, roof, along X.
func _bus(colour: Color) -> Node3D:
	var bus := Node3D.new()
	# [size, height of the centre, colour]: body, window band, roof.
	for part in [[Vector3(11.0, 2.8, 2.5), 1.7, colour], [Vector3(11.05, 1.0, 2.55), 2.25, Color8(40, 52, 70)], [Vector3(10.6, 0.2, 2.3), 3.2, Color8(230, 230, 230)]]:
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		var m := MeshInstance3D.new()
		m.mesh = mesh
		m.material_override = Models.material(part[2])
		m.position.y = part[1]
		bus.add_child(m)
	return bus


## Turns a model so its long side runs along X.
func _lengthwise(model: Node3D) -> Node3D:
	var size := Models.bounds(model).size
	if size.z > size.x:
		var holder := Node3D.new()
		holder.add_child(model)
		holder.rotation.y = PI / 2.0
		return Models.pivot(holder)
	return model
