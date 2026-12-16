class_name EmergencyCrew
extends Node3D
## The two people who belong to an emergency vehicle: they stand beside it at home, ride in it (out of sight), and
## run out to their places at the scene (straight, or along a path: through a dock door) and back the same way. Only a view: the simulation knows nothing of them.

const RUN := 6.5  ## metres a second at normal speed
const DOOR := Vector3(1.9, 0, 1.6)  ## where they get in and out, from the vehicle's middle

var people: Array[Worker] = []
var aboard := true  ## both are in the vehicle, or it stands at home
var _out := false  ## they are out at the scene
var _paths: Array = []  ## each one's way from the vehicle's door, the last point their place
var _leg: Array[int] = []  ## the point of it each one walks to next


## second: the other one's kind, when they differ (the ambulance's paramedic and patroller).
static func make(kind: String, second := "") -> EmergencyCrew:
	var crew := EmergencyCrew.new()
	for i in 2:
		var person := Worker.make(second if i == 1 and second != "" else kind, 1.08)
		crew.people.append(person)
		crew.add_child(person)
	return crew


## Standing by the vehicle at its station.
func at_home(vehicle: Node3D) -> void:
	_out = false
	aboard = true
	for i in people.size():
		var person := people[i]
		person.visible = true
		person.pose = Worker.Pose.NONE
		person.position = vehicle.position + vehicle.basis * Vector3(DOOR.x + 0.5, 0, DOOR.z - 1.6 * i)
		person.rest_yaw = vehicle.rotation.y + 0.5 - i


## In the vehicle: at once, as when it has to leave.
func ride() -> void:
	_out = false
	aboard = true
	for person in people:
		person.visible = false


## Out to their places (world), facing `target`. pace: the game's speed. Returns whether the first one is there.
func go_to(vehicle: Node3D, spots: Array[Vector3], target: Vector3, pace: float, delta: float) -> bool:
	var paths: Array = []
	for spot in spots:
		paths.append([spot])
	return follow(vehicle, paths, target, pace, delta)


## Out along their paths (Array of Array of Vector3, one each; the last point is their place), facing `target`.
## Returns whether the first one is there.
func follow(vehicle: Node3D, paths: Array, target: Vector3, pace: float, delta: float) -> bool:
	if not _out:
		_out = true
		aboard = false
		_leg = []
		for i in people.size():
			people[i].visible = true
			people[i].position = _door(vehicle, i)
			_leg.append(0)
	_paths = paths
	for i in people.size():
		var path: Array = paths[i]
		var step := RUN * pace * delta
		while step > 0.0:
			var point: Vector3 = path[_leg[i]]
			var gap := people[i].position.distance_to(point)
			if gap > step:
				people[i].position = people[i].position.move_toward(point, step)
				break
			people[i].position = point
			step -= gap
			if _leg[i] == path.size() - 1:
				break
			_leg[i] += 1
		var place: Vector3 = path[-1]
		people[i].rest_yaw = atan2(target.x - place.x, target.z - place.z)
	return people[0].position.distance_to(paths[0][-1]) < 0.05


## Back into the vehicle; `aboard` tells when it can drive off.
func come_back(vehicle: Node3D, pace: float, delta: float) -> void:
	if not _out:
		return
	var missing := 0
	for i in people.size():
		var person := people[i]
		person.pose = Worker.Pose.NONE
		var step := RUN * pace * delta
		while step > 0.0:  # back along the path, then to the door
			var leg: int = _leg[i] if i < _leg.size() else 0
			var path: Array = _paths[i] if i < _paths.size() else []
			var point := _door(vehicle, i) if leg <= 0 or path.is_empty() else (path[leg - 1] as Vector3)
			var gap := person.position.distance_to(point)
			if gap > step or leg <= 0:
				person.position = person.position.move_toward(point, step)
				break
			person.position = point
			step -= gap
			_leg[i] -= 1
		person.visible = person.position.distance_to(_door(vehicle, i)) > 0.05
		missing += int(person.visible)
	if missing == 0:
		ride()


func _door(vehicle: Node3D, i: int) -> Vector3:
	return vehicle.position + vehicle.basis * Vector3(DOOR.x * (1 - 2 * i), 0, DOOR.z)
