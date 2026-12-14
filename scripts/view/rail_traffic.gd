class_name RailTraffic
extends HarbourTraffic
## The rail terminal's traffic: trains on the "inbound" side, trucks and vans on the "outbound" side.
##
## Trains come from the west on the passing track, wait there at the signal, cross over to the platform track
## and are pushed back out on it. Trucks and vans come along the south main road from the east, drive past their
## bay, reverse into it and leave the same way.

const TRAIN_EDGE := -600.0
const SIGNAL_X := -345.0  ## where the middle of a waiting train stands
const SIGNAL_STEP := 75.0
const PASSING := 6.0  ## metres from the platform track to the passing track, north of it
const SWITCH := Vector2(-310.0, -262.0)  ## the crossover between the two
const LINE_SPEED := 9.0
const PLATFORM_SPEED := 2.6


## How far north of the platform track an arriving car runs, at x.
static func passing_offset(x: float) -> float:
	return PASSING * (1.0 - smoothstep(SWITCH.x, SWITCH.y, x))


## Each car on its track; each wagon with the pallets still on it.
func sync(_in_the_air: int) -> void:
	if sim == null:
		return
	for train in sim.arrivals.schedule:
		var key := "i%d" % train.id
		if not _trucks.has(key):
			continue
		var trip: Dictionary = _trucks[key]
		var node: Node3D = trip.node
		for i in RailLayout.WAGONS + 1:
			var car: Node3D = node.get_node("Car%d" % i)
			var x := node.position.x + car.position.z
			var off := 0.0 if trip.mode == "leave" else passing_offset(x)
			car.position.x = off  # the train's own +X is north
			var slope := 0.0 if trip.mode == "leave" else (passing_offset(x + 1.0) - passing_offset(x - 1.0)) / 2.0
			car.rotation.y = atan2(slope, 1.0)
			if i == RailLayout.WAGONS:
				continue
			var left := RailSim.wagon_cargo(train, i)
			if train == sim.ship and (sim as RailSim).wagon_progress(i) > RailView.CARRY_FROM and not left.is_empty():
				left.pop_front()  # the crew has it
			var cargo: MultiMesh = (car.get_node("Cargo") as MultiMeshInstance3D).multimesh
			if cargo.visible_instance_count == left.size():
				continue
			cargo.visible_instance_count = mini(left.size(), cargo.instance_count)
			for n in cargo.visible_instance_count:
				cargo.set_instance_color(n, SimView.route_colour(left[left.size() - 1 - n].route))


func inbound_colour() -> String:
	return "train"


func approach_time(side: int) -> float:
	return _edge(side).distance_to(_slot(side, 0)) / LINE_SPEED if side < 0 else 0.0


func arrival_route(side: int, door: int) -> Array:
	if side < 0:
		var at := _dock(side, door)
		return [_wp(_slot(side, 0), 0.0), _wp(Vector3(-250, 0, at.z), LINE_SPEED), _wp(at, PLATFORM_SPEED)]
	var lane := world.south_z - 9.25
	return [
		_wp(_edge(side), 0.0),
		_wp(Vector3(world.bounds.position.x, 0, lane), HIGHWAY_SPEED),
		_wp(Vector3(_dock(side, door).x + 12.0, 0, lane), ROAD_SPEED),
		_wp(_local(side, door, 8.0, 25.0), YARD_SPEED),
		_wp(_local(side, door, 11.0, 24.0), YARD_SPEED),
		_wp(_local(side, door, 5.0, 14.5), REVERSE_SPEED, true),
		_wp(_local(side, door, 1.0, 8.5), REVERSE_SPEED, true),
		_wp(_local(side, door, 0.0, 0.0), REVERSE_SPEED, true),
	]


func departure_route(side: int, door: int) -> Array:
	var at := _dock(side, door)
	if side < 0:  # legs 1 to 3 keep the platform track busy (_door_clear)
		return [_wp(at, 0.0), _wp(Vector3(-250, 0, at.z), PLATFORM_SPEED, true), _wp(Vector3(-320, 0, at.z), LINE_SPEED, true),
			_wp(Vector3(-350, 0, at.z), LINE_SPEED, true), _wp(Vector3(TRAIN_EDGE, 0, at.z), LINE_SPEED * 1.6, true)]
	var lane := world.south_z + 9.25
	return [
		_wp(at, 0.0),
		_wp(_local(side, door, 0.0, 11.5), YARD_SPEED),
		_wp(_local(side, door, -6.0, 23.0), YARD_SPEED),
		_wp(Vector3(at.x + 26.0, 0, lane), YARD_SPEED),
		_wp(Vector3(world.bounds.position.x + 10.0, 0, lane), ROAD_SPEED),
		_wp(Vector3(world.bounds.end.x, 0, lane), HIGHWAY_SPEED),
	]


func _retarget(side: int) -> void:
	var keys: Array = _queues[side]
	for i in keys.size():
		var trip: Dictionary = _trucks[keys[i]]
		trip.route = [_wp(trip.node.position, 0.0), _wp(_slot(side, i), LINE_SPEED)]
		trip.leg = 1


func _slot(side: int, n: int) -> Vector3:
	return Vector3(SIGNAL_X - SIGNAL_STEP * n, 0, RailLayout.TRACK_Z) if side < 0 else _edge(side)


func _edge(side: int) -> Vector3:
	if side < 0:
		return Vector3(TRAIN_EDGE, 0, RailLayout.TRACK_Z)
	return Vector3(world.bounds.end.x, 0, world.south_z - 9.25)


func _dock(side: int, door: int) -> Vector3:
	if side < 0:
		return Vector3(RailModels.middle_x(), 0, RailLayout.TRACK_Z)
	return TerminalView.dock_point(layout, layout.outbound_doors[door], side)


func _along(side: int) -> Vector3:
	return Vector3(1, 0, 0) if side < 0 else Vector3(-1, 0, 0)


func _model(colour: String) -> Node3D:
	if colour == "train":
		return RailModels.train()
	for route in RailLayout.TRUCK_BAYS:
		if TerminalView.ROUTES[route].truck == colour:
			return Models.truck(colour)
	return HarbourModels.van(colour)
