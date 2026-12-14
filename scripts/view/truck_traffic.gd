class_name TruckTraffic
extends Node3D
## The trucks of the simulation, driving between the map edge and the dock doors.
##
## Inbound trucks come down the west main road from the north, turn onto the north highway and queue
## round that corner before the north gate; outbound trucks come from the east edge along the south highway and queue before the
## south gate. A truck the simulation docks enters the gate, swings out and reverses into its door,
## once the truck leaving that door has pulled away. A leaving truck pulls out, turns and drives back
## the way it came. SimView calls approach(), dock() and depart() as the simulation's events come in.
##
## A truck is known by a key SimView chooses (one per simulation truck). Times are simulated seconds:
## time_scale is the simulation's speed, so trucks keep pace with the simulation.

const HIGHWAY_SPEED := 22.0  ## m/s, about 80 km/h
const ROAD_SPEED := 8.0
const YARD_SPEED := 5.0
const REVERSE_SPEED := 2.0
const TURN_RATE := 5.0
const QUEUE_GAP := 4.0  ## metres between queued trucks

var time_scale := 1.0
var layout: TerminalLayout
var world: WorldMap
## key -> {node, side, door, mode, route, leg}; mode is queue, dock, docked or leave.
var _trucks := {}
var _queues := {-1: [], 1: []}  ## side -> keys, front first
var _rng := RandomNumberGenerator.new()


func setup(terminal: TerminalLayout, world_map: WorldMap) -> void:
	layout = terminal
	world = world_map
	_rng.seed = 7


## Removes every truck (a new shift).
func clear() -> void:
	for key: String in _trucks:
		_trucks[key].node.queue_free()
	_trucks.clear()
	_queues = {-1: [], 1: []}


## A truck already standing at a door.
func spawn_docked(side: int, door: int, key: String, colour: String) -> void:
	var node := _make(colour, _dock(side, door), _out(side))
	_trucks[key] = {"node": node, "side": side, "door": door, "mode": "docked", "route": [], "leg": 0}


## A truck sets off from the map edge to the back of the queue before the gate.
func approach(side: int, key: String, colour: String) -> void:
	if _trucks.has(key):
		return
	var start := _edge(side)
	var node := _make(colour, start, _start_heading(side))
	_trucks[key] = {"node": node, "side": side, "door": -1, "mode": "queue", "route": [], "leg": 0}
	_queues[side].append(key)
	_retarget(side)


## Seconds from the map edge to the back of the queue: send a truck this early to be on time.
func approach_time(side: int) -> float:
	var slot := _slot(side, _queues[side].size())
	var way := _edge(side) - slot
	return (absf(way.x) + absf(way.z)) / HIGHWAY_SPEED


## The simulation docked this truck: it drives in and reverses into the door. A truck that was
## never sent (or already gone) is placed at the front of the queue first.
func dock(side: int, key: String, door: int, colour: String) -> void:
	if not _trucks.has(key):
		_trucks[key] = {"node": _make(colour, _slot(side, 0), _along(side)), "side": side, "door": -1, "mode": "queue", "route": [], "leg": 0}
	var trip: Dictionary = _trucks[key]
	_queues[side].erase(key)
	_retarget(side)
	var route := arrival_route(side, door)
	route[0] = _wp(trip.node.position, 0.0)
	if _before_corner(side, trip.node.position):
		route.insert(1, _wp(_corner(), ROAD_SPEED))
	trip.route = route
	trip.leg = 1
	trip.door = door
	trip.mode = "dock"


## The truck at (or on its way to) the door pulls out and leaves the map.
func depart(side: int, door: int) -> void:
	for key: String in _trucks:
		var trip: Dictionary = _trucks[key]
		if trip.side == side and trip.door == door and (trip.mode == "docked" or trip.mode == "dock"):
			trip.node.position = _dock(side, door)  # one still reversing in has arrived
			trip.node.rotation.y = _docked_yaw(side)
			trip.route = departure_route(side, door)
			trip.leg = 1
			trip.mode = "leave"
			return


## The waiting truck under a screen point, or "": for manual docking.
func pick_queued(side: int, screen: Vector2, camera: Camera3D, radius_px := 40.0) -> String:
	var best := ""
	var best_d := radius_px
	for key: String in _queues[side]:
		var node: Node3D = _trucks[key].node
		var forward := Vector3(sin(node.rotation.y), 0, cos(node.rotation.y))
		for along in [3.0, 9.0, 15.0]:  # along the trailer and cab
			var p: Vector3 = node.position + forward * along + Vector3(0, 2.0, 0)
			if camera.is_position_behind(p):
				continue
			var d := camera.unproject_position(p).distance_to(screen)
			if d < best_d:
				best_d = d
				best = key
	return best


func truck_node(key: String) -> Node3D:
	return _trucks[key].node if _trucks.has(key) else null


func queued(side: int) -> Array:
	return _queues[side]


## Waypoints for the back of the trailer: [{p, speed, reverse}], the first is the start.
func arrival_route(side: int, door: int) -> Array:
	var g := Surroundings.gate(layout, side)
	var out := _out(side)
	var along := _along(side)
	return [
		_wp(_edge(side), 0.0),
		_wp(_gate_approach(side), ROAD_SPEED),
		_wp(g + out * 1.0, ROAD_SPEED),
		_wp(g - out * 6.0 + along * 1.0, ROAD_SPEED),
		_wp(Vector3(g.x + along.x * 6.0, 0, _dock(side, door).z + out.z * 19.5), YARD_SPEED),
		_wp(_local(side, door, 8.0, 19.5), YARD_SPEED),
		_wp(_local(side, door, 11.0, 22.0), YARD_SPEED),
		_wp(_local(side, door, 5.0, 14.5), REVERSE_SPEED, true),
		_wp(_local(side, door, 1.0, 8.5), REVERSE_SPEED, true),
		_wp(_local(side, door, 0.0, 0.0), REVERSE_SPEED, true),
	]


func departure_route(side: int, door: int) -> Array:
	var g := Surroundings.gate(layout, side)
	var out := _out(side)
	var along := _along(side)
	var highway := world.north_z if side < 0 else world.south_z
	var lane := world.lane_z(highway, along.x < 0)
	var route := [
		_wp(_local(side, door, 0.0, 0.0), 0.0),
		_wp(_local(side, door, 0.0, 11.5), YARD_SPEED),
		_wp(_local(side, door, -6.0, 21.5), YARD_SPEED),
		_wp(Vector3(g.x + along.x * 6.0, 0, _dock(side, door).z + out.z * 24.0), YARD_SPEED),
		_wp(g - out * 5.0, ROAD_SPEED),
		_wp(g + out * 2.0, ROAD_SPEED),
		_wp(Vector3(g.x - along.x * 12.0, 0, lane), ROAD_SPEED),
	]
	if side < 0:  # back the way it came: up the west main road
		var up := world.west_x + 9.25
		route.append(_wp(Vector3(up, 0, lane), ROAD_SPEED))
		route.append(_wp(Vector3(up, 0, _edge(side).z), HIGHWAY_SPEED))
	else:
		route.append(_wp(Vector3(world.bounds.end.x, 0, lane), HIGHWAY_SPEED))
	return route


func _process(delta: float) -> void:
	var dt := delta * time_scale
	if dt <= 0.0:
		return
	for key: String in _trucks.keys():
		var trip: Dictionary = _trucks[key]
		match trip.mode:
			"queue":
				_drive(trip, dt)
			"dock":
				if _door_clear(trip.side, trip.door, key) and _drive(trip, dt):
					trip.mode = "docked"
					trip.node.rotation.y = _docked_yaw(trip.side)
			"leave":
				if _drive(trip, dt):
					trip.node.queue_free()
					_trucks.erase(key)


## Moves a truck along its route; true when it has reached the end.
func _drive(trip: Dictionary, dt: float) -> bool:
	var node: Node3D = trip.node
	var route: Array = trip.route
	var budget := dt
	while budget > 0.0 and trip.leg < route.size():
		var target: Dictionary = route[trip.leg]
		var to_go := node.position.distance_to(target.p)
		var step: float = target.speed * budget
		var heading: Vector3 = target.p - route[trip.leg - 1].p
		if target.reverse:
			heading = -heading
		if heading.length_squared() > 0.01:
			node.rotation.y = lerp_angle(node.rotation.y, _yaw(heading), clampf(TURN_RATE * dt, 0.0, 1.0))
		if step >= to_go:
			node.position = target.p
			budget -= to_go / target.speed
			trip.leg += 1
		else:
			node.position = node.position.move_toward(target.p, step)
			budget = 0.0
	return trip.leg >= route.size()


## No other truck is still pulling out of the door, so a new one can reverse in.
func _door_clear(side: int, door: int, key: String) -> bool:
	for other: String in _trucks:
		var trip: Dictionary = _trucks[other]
		if other != key and trip.side == side and trip.door == door and trip.mode == "leave" and trip.leg < 4:
			return false
	return true


## Sends every queued truck to its place: the front of the queue just before the gate.
func _retarget(side: int) -> void:
	var keys: Array = _queues[side]
	for i in keys.size():
		var trip: Dictionary = _trucks[keys[i]]
		var slot := _slot(side, i)
		var speed := HIGHWAY_SPEED if trip.node.position.distance_to(slot) > 80.0 else ROAD_SPEED
		trip.route = [_wp(trip.node.position, 0.0), _wp(slot, speed)]
		if _before_corner(side, trip.node.position) and not _before_corner(side, slot):
			trip.route.insert(1, _wp(_corner(), speed))
		trip.leg = 1


## Where the back of the trailer of the n-th queued truck stands, on the highway before the gate.
## The first inbound truck stands there; the others behind it wait on the west main road, north of the junction.
func _slot(side: int, n: int) -> Vector3:
	if side < 0 and n > 0:
		return Vector3(_corner().x, 0, world.north_z - WorldMap.MAIN_HALF - 6.0 - Models.TRUCK_LENGTH - (Models.TRUCK_LENGTH + QUEUE_GAP) * (n - 1))
	return _gate_approach(side) - _along(side) * (Models.TRUCK_LENGTH + QUEUE_GAP) * (n + 1)


## On the highway, just before the turn into the gate.
func _gate_approach(side: int) -> Vector3:
	var g := Surroundings.gate(layout, side)
	var along := _along(side)
	return Vector3(g.x - along.x * 9.0, 0, _lane(side))


func _edge(side: int) -> Vector3:
	if side < 0:
		return Vector3(_corner().x, 0, world.bounds.position.y - WorldMap.NORTH_ROAD)
	return Vector3(world.bounds.end.x, 0, _lane(side))


## Where inbound trucks, coming south on the west main road, turn east onto the north one.
func _corner() -> Vector3:
	return Vector3(world.west_x - 9.25, 0, _lane(-1))


func _before_corner(side: int, at: Vector3) -> bool:
	return side < 0 and at.z < _corner().z - 1.0


func _start_heading(side: int) -> Vector3:
	return Vector3(0, 0, 1) if side < 0 else _along(side)


## The lane trucks arrive in: eastbound on the north highway, westbound on the south one.
func _lane(side: int) -> float:
	var highway := world.north_z if side < 0 else world.south_z
	return world.lane_z(highway, _along(side).x > 0)


func _make(colour: String, at: Vector3, heading: Vector3) -> Node3D:
	var truck := _model(colour)
	truck.position = at
	truck.rotation.y = _yaw(heading)
	add_child(truck)
	return truck


func _model(colour: String) -> Node3D:
	return Models.truck(colour)


## Which way a docked truck points.
func _docked_yaw(side: int) -> float:
	return _yaw(_out(side))


func _dock(side: int, door: int) -> Vector3:
	var doors := layout.inbound_doors if side < 0 else layout.outbound_doors
	return TerminalView.dock_point(layout, doors[door], side)


## Points from the dock: `along` in the direction trucks drive past the doors, `out` away from the wall.
func _local(side: int, door: int, along_m: float, out_m: float) -> Vector3:
	return _dock(side, door) + _along(side) * along_m + _out(side) * out_m


func _out(side: int) -> Vector3:
	return Vector3(0, 0, side)


## Inbound trucks drive east past the doors (they come in at the west gate), outbound west.
func _along(side: int) -> Vector3:
	return Vector3(1, 0, 0) if side < 0 else Vector3(-1, 0, 0)


## The model's cab points to +Z, so this is the yaw that points it along heading.
func _yaw(heading: Vector3) -> float:
	return atan2(heading.x, heading.z)


func _wp(p: Vector3, speed: float, reverse := false) -> Dictionary:
	return {"p": p, "speed": speed, "reverse": reverse}


## A colour for an inbound truck: white or grey trailers.
func inbound_colour() -> String:
	return "White" if _rng.randf() < 0.6 else "Gray"
