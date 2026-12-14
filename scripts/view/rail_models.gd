class_name RailModels
extends RefCounted
## The freight train: a locomotive and RailLayout.WAGONS open wagons, length along Z, the locomotive at +Z.
## assets/models/trains/locomotive.glb and wagon.glb (or .gltf, .fbx) are used when they exist, scaled to the
## lengths below; LOCO_TURN and WAGON_TURN turn a model that points the wrong way. Until then simple shapes stand in.

const LOCO_LENGTH := 13.0
const WAGON_LENGTH := 9.3
const LOCO_TURN := 0.0
const WAGON_TURN := 0.0
const FLOOR := 1.25  ## the wagons' floor above the rails' foot
const CARGO_ROWS := 7


## Children "Car0" .. "Car3" are the wagons, west to east (RailLayout.WAGON_X), each with its "Cargo"; "Car4" is
## the locomotive. The origin is the middle of the wagons.
static func train() -> Node3D:
	var root := Node3D.new()
	for i in RailLayout.WAGONS:
		var car := _wagon()
		car.name = "Car%d" % i
		car.position.z = RailLayout.wagon_at(i).x - middle_x()
		root.add_child(car)
		car.add_child(_cargo())
	var loco := _locomotive()
	loco.name = "Car%d" % RailLayout.WAGONS
	loco.position.z = RailLayout.wagon_at(RailLayout.WAGONS - 1).x - middle_x() + WAGON_LENGTH / 2.0 + LOCO_LENGTH / 2.0 + 0.8
	root.add_child(loco)
	return root


static func middle_x() -> float:
	return (RailLayout.wagon_at(0).x + RailLayout.wagon_at(RailLayout.WAGONS - 1).x) / 2.0


static func _locomotive() -> Node3D:
	var model := HarbourModels._file("trains/locomotive")
	if model != null:
		return HarbourModels._fit(model, LOCO_LENGTH, LOCO_TURN)
	var root := Node3D.new()
	var paint := Models.material(Color8(214, 72, 40))
	var cream := Models.material(Color8(244, 236, 214))
	var dark := Models.material(Color8(38, 42, 50))
	var glass := Models.material(Color8(110, 160, 195))
	HarbourModels._box(root, Vector3(0, 1.1, 0), Vector3(2.9, 0.5, 13.0), dark)
	HarbourModels._box(root, Vector3(0, 2.4, -1.6), Vector3(2.2, 2.1, 9.2), paint)  # the engine's hood
	HarbourModels._box(root, Vector3(0, 2.0, -1.6), Vector3(2.26, 0.35, 9.2), cream)
	HarbourModels._box(root, Vector3(0, 2.75, 3.9), Vector3(2.8, 2.8, 2.6), paint)  # the cab
	HarbourModels._box(root, Vector3(0, 3.25, 3.95), Vector3(2.86, 0.9, 2.64), glass)
	HarbourModels._box(root, Vector3(0, 4.25, 3.9), Vector3(3.0, 0.22, 2.9), cream)
	HarbourModels._box(root, Vector3(0, 1.95, 5.75), Vector3(2.2, 1.2, 1.3), paint)  # the nose
	for x: float in [-0.7, 0.7]:
		HarbourModels._box(root, Vector3(x, 2.1, 6.43), Vector3(0.35, 0.35, 0.08), Models.material(Color8(255, 246, 200)))
	HarbourModels._box(root, Vector3(0, 0.85, 6.55), Vector3(2.6, 0.5, 0.3), Models.material(Models.SAFETY_YELLOW))
	for z: float in [-4.6, -2.2, 0.4]:
		HarbourModels._box(root, Vector3(0, 3.55, z), Vector3(1.2, 0.25, 1.3), dark)
	_wheels(root, [-5.0, -3.6, 3.6, 5.0])
	return root


static func _wagon() -> Node3D:
	var model := HarbourModels._file("trains/wagon")
	if model != null:
		return HarbourModels._fit(model, WAGON_LENGTH, WAGON_TURN)
	var root := Node3D.new()
	var paint := Models.material(Color8(62, 98, 128))
	var dark := Models.material(Color8(38, 42, 50))
	HarbourModels._box(root, Vector3(0, FLOOR - 0.15, 0), Vector3(2.8, 0.3, WAGON_LENGTH), paint)
	HarbourModels._box(root, Vector3(0, 0.85, 0), Vector3(0.9, 0.35, WAGON_LENGTH + 0.9), dark)
	for z: float in [-1.0, 1.0]:
		HarbourModels._box(root, Vector3(0, FLOOR + 0.7, z * (WAGON_LENGTH / 2.0 - 0.08)), Vector3(2.8, 1.4, 0.16), paint)
	HarbourModels._box(root, Vector3(1.36, FLOOR + 0.35, 0), Vector3(0.08, 0.7, WAGON_LENGTH), paint)  # the side away from the platform
	_wheels(root, [-3.4, -2.2, 2.2, 3.4])
	return root


static func _wheels(root: Node3D, places: Array) -> void:
	for z: float in places:
		for x: float in [-0.75, 0.75]:
			var wheel := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.45
			mesh.bottom_radius = 0.45
			mesh.height = 0.16
			mesh.radial_segments = 16
			wheel.mesh = mesh
			wheel.material_override = Models.material(Color8(60, 62, 68))
			wheel.rotation_degrees.z = 90
			wheel.position = Vector3(x, 0.55, z)
			root.add_child(wheel)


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
