class_name HarbourTraffic
extends TruckTraffic
## The harbour's traffic, driven by SimView's calls like TruckTraffic: ships on the "inbound" side, vans
## on the "outbound" side.
##
## A ship comes in from the west, waits at anchor, and moors with its bow to the
## east once the berth is clear; emptied, it goes astern out to sea. Vans come up the west main road,
## enter the van yard at its east end, reverse into their bay and leave by the west exit.

const SEA_X := -430.0  ## where ships come into being and go
const ANCHOR := Vector3(-192.0, 0.0, -60.0)
const ANCHOR_STEP := 64.0
const WATER_Y := -0.1
const SEA_SPEED := 2.4
const BERTH_SPEED := 0.85
const LANE_Z := HarbourLayout.ORIGIN.z + 37.5  ## the van yard's lane, westwards
const ENTRANCE_X := -80.0
const EXIT_X := -124.0

var sim: HarbourSim


## Ships show the cargo they still carry: without what hangs from the crane.
func sync(in_the_air: int) -> void:
	if sim == null:
		return
	for truck in sim.arrivals.schedule:
		var key := "i%d" % truck.id
		if not _trucks.has(key):
			continue
		var cargo: MultiMeshInstance3D = _trucks[key].node.get_node("Cargo")
		var skip := in_the_air if truck == sim.ship else 0
		var left := truck.pallets.size() - skip
		if cargo.multimesh.visible_instance_count == left:
			continue
		cargo.multimesh.visible_instance_count = maxi(left, 0)
		for i in mini(left, cargo.multimesh.instance_count):  # the next one to go is on top
			cargo.multimesh.set_instance_color(i, SimView.route_colour(truck.pallets[truck.pallets.size() - 1 - i].route))


## Vans stand at their bay with the rear doors open.
func _process(delta: float) -> void:
	super(delta)
	if time_scale <= 0.0:
		return
	for trip: Dictionary in _trucks.values():
		if trip.node is HarbourModels.Van:
			(trip.node as HarbourModels.Van).pose(trip.mode == "docked", delta)


func inbound_colour() -> String:
	return "ship"


func approach(side: int, key: String, colour: String) -> void:
	if side < 0:  # a van is sent when its bay is free
		super(side, key, colour)


func approach_time(side: int) -> float:
	return _edge(side).distance_to(_slot(side, 0)) / SEA_SPEED if side < 0 else 0.0


func arrival_route(side: int, door: int) -> Array:
	var at := _dock(side, door)
	if side < 0:
		return [_wp(ANCHOR, 0.0), _wp(Vector3(-172, WATER_Y, at.z - 3.0), SEA_SPEED), _wp(Vector3(-150, WATER_Y, at.z), BERTH_SPEED), _wp(at, BERTH_SPEED)]
	var road := world.mid_z
	return [
		_wp(_edge(side), 0.0),
		_wp(Vector3(world.west_x + 5.5, 0, road - 2.5), HIGHWAY_SPEED / 2.0),
		_wp(Vector3(ENTRANCE_X, 0, road - 2.5), ROAD_SPEED),
		_wp(Vector3(ENTRANCE_X, 0, LANE_Z), YARD_SPEED),
		_wp(Vector3(at.x - 4.5, 0, LANE_Z), YARD_SPEED),
		_wp(Vector3(at.x, 0, at.z + 5.0), REVERSE_SPEED, true),
		_wp(at, REVERSE_SPEED, true),
	]


func departure_route(side: int, door: int) -> Array:
	var at := _dock(side, door)
	if side < 0:
		return [_wp(at, 0.0), _wp(Vector3(-150, WATER_Y, at.z), BERTH_SPEED, true), _wp(Vector3(-190, WATER_Y, at.z + 2.0), SEA_SPEED, true),
			_wp(Vector3(-235, WATER_Y, at.z + 4.0), SEA_SPEED, true), _wp(Vector3(SEA_X, WATER_Y, at.z + 4.0), SEA_SPEED * 2.0, true)]
	var road := world.mid_z
	return [
		_wp(at, 0.0),
		_wp(Vector3(at.x, 0, LANE_Z - 5.0), YARD_SPEED),
		_wp(Vector3(EXIT_X, 0, LANE_Z), YARD_SPEED),
		_wp(Vector3(EXIT_X, 0, road + 2.5), YARD_SPEED),
		_wp(Vector3(world.west_x - 5.5, 0, road + 2.5), ROAD_SPEED),
		_wp(Vector3(world.west_x - 5.5, 0, world.bounds.end.y), HIGHWAY_SPEED / 2.0),
	]


func _retarget(side: int) -> void:
	var keys: Array = _queues[side]
	for i in keys.size():
		var trip: Dictionary = _trucks[keys[i]]
		trip.route = [_wp(trip.node.position, 0.0), _wp(_slot(side, i), SEA_SPEED)]
		trip.leg = 1


func _slot(side: int, n: int) -> Vector3:
	return Vector3(ANCHOR.x - ANCHOR_STEP * n, WATER_Y, ANCHOR.z) if side < 0 else _edge(side)


func _edge(side: int) -> Vector3:
	if side < 0:
		return Vector3(SEA_X, WATER_Y, ANCHOR.z)
	return Vector3(world.west_x + 5.5, 0, world.bounds.end.y)


func _dock(side: int, door: int) -> Vector3:
	return HarbourLayout.berth() + Vector3(0, WATER_Y, 0) if side < 0 else super(side, door)


func _docked_yaw(side: int) -> float:
	return PI / 2.0 if side < 0 else 0.0


func _along(side: int) -> Vector3:
	return Vector3(1, 0, 0) if side < 0 else Vector3(0, 0, -1)  # vans come from the south


func _before_corner(_side: int, _at: Vector3) -> bool:
	return false


func _start_heading(side: int) -> Vector3:
	return _along(side)


func _model(colour: String) -> Node3D:
	if colour != "ship":
		return HarbourModels.van(colour)
	var ship := HarbourModels.ship()
	ship.add_child(HarbourModels.cargo())
	return ship
