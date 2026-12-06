class_name TruckTraffic
extends Node3D
## Trucks driving between the map edge and the dock doors.
##
## Inbound trucks come along the north highway from the west edge, enter the yard through the
## north gate, swing out and reverse into their door. Outbound trucks do the same from the east
## edge on the south highway. Leaving, a truck pulls out, turns and drives back the way it came.
##
## For the simulation: travel_time(arrival_route(...)) says how long before its arrival time a
## truck must set off, so it reaches the door exactly when the simulation says it arrives.
## Until the simulation is ported, `demo` keeps trucks coming and going on its own.

signal docked(side: int, door: int)
signal left_map(side: int, door: int)

const HIGHWAY_SPEED := 22.0  ## m/s, about 80 km/h
const ROAD_SPEED := 8.0
const YARD_SPEED := 5.0
const REVERSE_SPEED := 2.0
const TURN_RATE := 5.0

@export var demo := true
@export var time_scale := 1.0

var layout: TerminalLayout
var world: WorldMap
var _moving: Array[Dictionary] = []  ## {node, route, leg, pos, side, door, arriving}
var _docked := {}  ## "side:door" -> truck node
var _demo_timers := {}  ## "side:door" -> seconds until the next demo step
var _rng := RandomNumberGenerator.new()


func setup(terminal: TerminalLayout, world_map: WorldMap) -> void:
	layout = terminal
	world = world_map
	_rng.seed = 7
	for side in [-1, 1]:
		for door in _doors(side).size():
			spawn_docked(side, door)
			_demo_timers[_key(side, door)] = _rng.randf_range(8.0, 50.0)


## A truck already standing at the door.
func spawn_docked(side: int, door: int) -> Node3D:
	var truck := Models.truck(_colour(side, door))
	truck.position = _dock(side, door)
	truck.rotation.y = _yaw(_out(side))
	add_child(truck)
	_docked[_key(side, door)] = truck
	return truck


## Sends a new truck from the map edge to the door. Returns the journey time in seconds.
func send_arrival(side: int, door: int) -> float:
	var route := arrival_route(side, door)
	var truck := Models.truck(_colour(side, door))
	truck.position = route[0].p
	truck.rotation.y = _yaw(route[1].p - route[0].p)
	add_child(truck)
	_moving.append({"node": truck, "route": route, "leg": 1, "side": side, "door": door, "arriving": true})
	return travel_time(route)


## Sends the truck at the door away to the map edge.
func send_departure(side: int, door: int) -> void:
	var key := _key(side, door)
	if not _docked.has(key):
		return
	var truck: Node3D = _docked[key]
	_docked.erase(key)
	_moving.append({"node": truck, "route": departure_route(side, door), "leg": 1, "side": side, "door": door, "arriving": false})


func is_docked(side: int, door: int) -> bool:
	return _docked.has(_key(side, door))


func travel_time(route: Array) -> float:
	var t := 0.0
	for i in range(1, route.size()):
		t += route[i - 1].p.distance_to(route[i].p) / route[i].speed
	return t


## Waypoints for the back of the trailer: [{p, speed, reverse}], the first is the start.
func arrival_route(side: int, door: int) -> Array:
	var g := Surroundings.gate(layout, side)
	var out := _out(side)
	var along := _along(side)
	var highway := world.north_z if side < 0 else world.south_z
	var lane := world.lane_z(highway, along.x > 0)
	var edge := world.bounds.position.x if along.x > 0 else world.bounds.end.x
	return [
		_wp(Vector3(edge, 0, lane), 0.0),
		_wp(Vector3(g.x - along.x * 9.0, 0, lane), HIGHWAY_SPEED),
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
	var edge := world.bounds.end.x if along.x < 0 else world.bounds.position.x  # back the way it came
	return [
		_wp(_local(side, door, 0.0, 0.0), 0.0),
		_wp(_local(side, door, 0.0, 11.5), YARD_SPEED),
		_wp(_local(side, door, -6.0, 21.5), YARD_SPEED),
		_wp(Vector3(g.x + along.x * 6.0, 0, _dock(side, door).z + out.z * 24.0), YARD_SPEED),
		_wp(g - out * 5.0, ROAD_SPEED),
		_wp(g + out * 2.0, ROAD_SPEED),
		_wp(Vector3(g.x - along.x * 12.0, 0, lane), ROAD_SPEED),
		_wp(Vector3(edge, 0, lane), HIGHWAY_SPEED),
	]


func _process(delta: float) -> void:
	var dt := delta * time_scale
	for i in range(_moving.size() - 1, -1, -1):
		if _drive(_moving[i], dt):
			var trip: Dictionary = _moving[i]
			_moving.remove_at(i)
			if trip.arriving:
				_docked[_key(trip.side, trip.door)] = trip.node
				docked.emit(trip.side, trip.door)
			else:
				trip.node.queue_free()
				left_map.emit(trip.side, trip.door)
	if demo:
		_run_demo(dt)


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
		node.rotation.y = lerp_angle(node.rotation.y, _yaw(heading), clampf(TURN_RATE * dt, 0.0, 1.0))
		if step >= to_go:
			node.position = target.p
			budget -= to_go / target.speed
			trip.leg += 1
		else:
			node.position = node.position.move_toward(target.p, step)
			budget = 0.0
	if trip.leg >= route.size():
		if trip.arriving:
			node.rotation.y = _yaw(_out(trip.side))
		return true
	return false


## Demo only: each door's truck waits a while, leaves, and a new one comes in from the edge.
func _run_demo(dt: float) -> void:
	for key: String in _demo_timers.keys():
		_demo_timers[key] -= dt
		if _demo_timers[key] > 0.0:
			continue
		var parts := key.split(":")
		var side := int(parts[0])
		var door := int(parts[1])
		if is_docked(side, door):
			send_departure(side, door)
			_demo_timers[key] = _rng.randf_range(10.0, 30.0)  # gap before the next truck sets off
		elif not _is_arriving(side, door):
			var journey := send_arrival(side, door)
			_demo_timers[key] = journey + _rng.randf_range(25.0, 70.0)  # drive in, then stay docked
		else:
			_demo_timers[key] = 5.0


func _is_arriving(side: int, door: int) -> bool:
	for trip in _moving:
		if trip.side == side and trip.door == door and trip.arriving:
			return true
	return false


func _doors(side: int) -> Array[Vector2i]:
	return layout.inbound_doors if side < 0 else layout.outbound_doors


func _dock(side: int, door: int) -> Vector3:
	return TerminalView.dock_point(layout, _doors(side)[door], side)


## Points from the dock: `along` in the direction trucks drive past the doors, `out` away from the wall.
func _local(side: int, door: int, along_m: float, out_m: float) -> Vector3:
	return _dock(side, door) + _along(side) * along_m + _out(side) * out_m


func _out(side: int) -> Vector3:
	return Vector3(0, 0, side)


## Inbound trucks drive east past the doors (they come in at the west gate), outbound west.
func _along(side: int) -> Vector3:
	return Vector3(1, 0, 0) if side < 0 else Vector3(-1, 0, 0)


func _colour(side: int, door: int) -> String:
	if side < 0:
		return "White" if _rng.randf() < 0.6 else "Gray"
	return TerminalView.ROUTES[door % TerminalView.ROUTES.size()].truck


## The model's cab points to +Z, so this is the yaw that points it along heading.
func _yaw(heading: Vector3) -> float:
	return atan2(heading.x, heading.z)


func _wp(p: Vector3, speed: float, reverse := false) -> Dictionary:
	return {"p": p, "speed": speed, "reverse": reverse}


func _key(side: int, door: int) -> String:
	return "%d:%d" % [side, door]
