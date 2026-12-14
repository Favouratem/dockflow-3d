class_name RailModels
extends RefCounted
## The freight train, length along Z with the locomotive at +Z: the player's diesel shunter, RailLayout.WAGONS of the
## flatbed wagons and the covered goods van at the end (assets/models/trains).

const LOCO_LENGTH := 8.6
const WAGON_LENGTH := 9.3
const VAN_LENGTH := 6.8
const GAP := 0.75  ## between two cars
const CARS := RailLayout.WAGONS + 2
const FLOOR := 1.37  ## the wagons' floor above the rails' foot
const CARGO_ROWS := 7


## Children "Car0" .. "Car3" are the wagons, west to east (RailLayout.WAGON_X), each with its "Cargo"; "Car4" is
## the locomotive and "Car5" the goods van behind the last wagon. The origin is the middle of the wagons.
static func train() -> Node3D:
	var root := Node3D.new()
	for i in RailLayout.WAGONS:
		var car := _car(root, i, "flatbed-wagon", WAGON_LENGTH, RailLayout.wagon_at(i).x - middle_x())
		car.add_child(_cargo())
	var half := RailLayout.wagon_at(RailLayout.WAGONS - 1).x - middle_x() + WAGON_LENGTH / 2.0 + GAP
	_car(root, RailLayout.WAGONS, "diesel-shunter", LOCO_LENGTH, half + LOCO_LENGTH / 2.0)
	_car(root, RailLayout.WAGONS + 1, "covered-goods-van", VAN_LENGTH, -half - VAN_LENGTH / 2.0)
	return root


static func _car(root: Node3D, index: int, file: String, length: float, along: float) -> WheeledModel:
	var car := WheeledModel.make("trains/" + file, length)
	car.name = "Car%d" % index
	car.position.z = along
	root.add_child(car)
	return car


static func middle_x() -> float:
	return (RailLayout.wagon_at(0).x + RailLayout.wagon_at(RailLayout.WAGONS - 1).x) / 2.0


## The pallets on a wagon, one box each (RailTraffic fills it).
static func _cargo() -> MultiMeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.1, 1.0, 1.1)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	mesh.material = material
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = CARGO_ROWS * 2
	for i in multi.instance_count:
		@warning_ignore("integer_division")
		var at := Vector3(0.62 if i % 2 == 0 else -0.62, FLOOR + 0.52, (i / 2 - (CARGO_ROWS - 1) / 2.0) * 1.26)
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
	multi.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.name = "Cargo"
	node.multimesh = multi
	return node
