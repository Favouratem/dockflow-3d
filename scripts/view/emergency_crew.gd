class_name EmergencyCrew
extends Node3D
## The two people who belong to an emergency vehicle: they stand beside it at home, ride in it (out of sight), and
## run out to their places at the scene and back again. Only a view: the simulation knows nothing of them.

const RUN := 6.5  ## metres a second at normal speed
const DOOR := Vector3(1.9, 0, 1.6)  ## where they get in and out, from the vehicle's middle

var people: Array[Worker] = []
var aboard := true  ## both are in the vehicle, or it stands at home
var _out := false  ## they are out at the scene


static func make(kind: String) -> EmergencyCrew:
	var crew := EmergencyCrew.new()
	for i in 2:
		var person := Worker.make(kind, 1.08)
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
	if not _out:
		_out = true
		aboard = false
		for i in people.size():
			people[i].visible = true
			people[i].position = _door(vehicle, i)
	for i in people.size():
		var person := people[i]
		person.position = person.position.move_toward(spots[i], RUN * pace * delta)
		person.rest_yaw = atan2(target.x - spots[i].x, target.z - spots[i].z)
	return people[0].position.distance_to(spots[0]) < 0.05


## Back into the vehicle; `aboard` tells when it can drive off.
func come_back(vehicle: Node3D, pace: float, delta: float) -> void:
	if not _out:
		return
	var missing := 0
	for i in people.size():
		var person := people[i]
		person.pose = Worker.Pose.NONE
		person.position = person.position.move_toward(_door(vehicle, i), RUN * pace * delta)
		person.visible = person.position.distance_to(_door(vehicle, i)) > 0.05
		missing += int(person.visible)
	if missing == 0:
		ride()


func _door(vehicle: Node3D, i: int) -> Vector3:
	return vehicle.position + vehicle.basis * Vector3(DOOR.x * (1 - 2 * i), 0, DOOR.z)
