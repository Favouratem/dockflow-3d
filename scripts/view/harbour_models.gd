class_name HarbourModels
extends RefCounted
## The harbour's ship and vans. A model file in assets/models/ships or assets/models/vans is used when
## there is one, scaled to the sizes below; until then simple shapes stand in.
##
##   assets/models/ships/ship.glb    length along X or Z; SHIP_TURN turns it if the bow points the wrong way
##   assets/models/vans/van.glb      one van for every route, or
##   assets/models/vans/van_red.glb  ... van_blue, van_gold, van_green: one per route
## (.gltf and .fbx work as well.)

const SHIP_LENGTH := 48.0
const VAN_LENGTH := 6.6
const SHIP_TURN := 0.0  ## degrees, for a model whose bow does not point along its longer side
const VAN_TURN := 0.0
const DECK := Vector3(0, 3.0, 0)  ## the middle of the cargo deck, seen from the ship's middle at the waterline
const CARGO_GRID := Vector3i(7, 2, 4)  ## pallets along the ship, high, and across
const CARGO_STEP := Vector3(2.2, 1.35, 1.9)
const FILE_TYPES := ["glb", "gltf", "fbx"]


## A ship with its middle at the origin, its waterline at y 0 and its bow towards +Z.
static func ship() -> Node3D:
	var model := _file("ships/ship")
	if model != null:
		return _fit(model, SHIP_LENGTH, SHIP_TURN, false)
	var root := Node3D.new()
	var hull := Models.material(Color8(30, 62, 104))
	var red := Models.material(Color8(158, 48, 40))
	var deck := Models.material(Color8(150, 92, 62))
	var white := Models.material(Color8(240, 240, 236))
	_box(root, Vector3(0, 0.4, -3), Vector3(11.4, 0.9, 41), red)
	_box(root, Vector3(0, 1.7, -3), Vector3(12, 2.0, 42), hull)
	for band: Array in [[red, 0.4, 0.9, 11.4], [hull, 1.7, 2.0, 12.0]]:
		var bow := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(band[3], 7.0, band[2])
		bow.mesh = prism
		bow.material_override = band[0]
		bow.rotation_degrees = Vector3(90, 0, 0)
		bow.position = Vector3(0, band[1], 21.5)
		root.add_child(bow)
	_box(root, Vector3(0, 2.8, 0), Vector3(11.2, 0.2, 35), deck)
	for x: float in [-5.8, 5.8]:  # the bulwark
		_box(root, Vector3(x, 3.1, -3), Vector3(0.3, 0.8, 42), white)
	# The bridge at the stern.
	_box(root, Vector3(0, 5.2, -19.5), Vector3(10, 5, 7), white)
	_box(root, Vector3(0, 8.6, -19), Vector3(11.4, 2.2, 5), white)
	_box(root, Vector3(0, 8.8, -18.9), Vector3(11.5, 1.0, 5), Models.material(Color8(40, 56, 76)))
	_box(root, Vector3(0, 10.9, -21), Vector3(2.4, 3.2, 2.2), Models.material(Color8(226, 120, 40)))
	_box(root, Vector3(0, 12.2, -18), Vector3(0.2, 5, 0.2), white)
	return root


## The cargo on a ship's deck: one box per pallet, in its route's colour (QuayView fills it).
static func cargo() -> MultiMeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.5, 1.2, 1.7)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	mesh.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = CARGO_GRID.x * CARGO_GRID.y * CARGO_GRID.z
	for i in mm.instance_count:  # the bottom layer first, so the top one is lifted off first
		@warning_ignore("integer_division")
		var layer := i / (CARGO_GRID.x * CARGO_GRID.z)
		var rest := i % (CARGO_GRID.x * CARGO_GRID.z)
		@warning_ignore("integer_division")
		var along := rest / CARGO_GRID.z
		var across := rest % CARGO_GRID.z
		var at := Vector3((across - (CARGO_GRID.z - 1) / 2.0) * CARGO_STEP.z, layer * CARGO_STEP.y + 0.6, (along - (CARGO_GRID.x - 1) / 2.0) * CARGO_STEP.x)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, at + DECK))
	mm.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.name = "Cargo"
	node.multimesh = mm
	return node


## A van with its rear doors at the origin and its cab towards +Z, as Models.truck.
## colour: Red, Blue, Gold or Green.
static func van(colour: String) -> Node3D:
	var model := _file("vans/van_" + colour.to_lower())
	if model == null:
		model = _file("vans/van")
	if model != null:
		return _fit(model, VAN_LENGTH, VAN_TURN, true)
	var paint := Color.WHITE
	for route: Dictionary in TerminalView.ROUTES:
		if route.truck == colour:
			paint = route.colour
			break
	var root := Node3D.new()
	var body := Models.material(paint)
	var dark := Models.material(Color8(34, 38, 46))
	var glass := Models.material(Color8(120, 160, 190))
	_box(root, Vector3(0, 1.55, 2.3), Vector3(2.2, 2.2, 4.6), body)
	_box(root, Vector3(0, 1.0, 5.6), Vector3(2.1, 1.1, 2.0), body)
	_box(root, Vector3(0, 2.0, 5.0), Vector3(2.0, 1.1, 0.9), glass)
	_box(root, Vector3(0, 2.68, 2.3), Vector3(1.9, 0.12, 4.2), Models.material(Color8(236, 238, 240)))
	_box(root, Vector3(0, 1.5, -0.02), Vector3(1.9, 1.9, 0.06), Models.material(paint.darkened(0.3)))
	_box(root, Vector3(0, 0.5, 6.6), Vector3(2.1, 0.35, 0.15), dark)
	for x: float in [-1.0, 1.0]:
		for z: float in [1.2, 5.4]:
			var wheel := MeshInstance3D.new()
			var round_mesh := CylinderMesh.new()
			round_mesh.top_radius = 0.42
			round_mesh.bottom_radius = 0.42
			round_mesh.height = 0.35
			wheel.mesh = round_mesh
			wheel.material_override = dark
			wheel.rotation_degrees.z = 90
			wheel.position = Vector3(x, 0.42, z)
			root.add_child(wheel)
	return root


static func _file(stem: String) -> Node3D:
	for type: String in FILE_TYPES:
		var path := "res://assets/models/%s.%s" % [stem, type]
		if ResourceLoader.exists(path):
			return Models.scene(path)
	return null


## Scales a model to a length and lays that length along Z; rear: its back end at the origin.
static func _fit(model: Node3D, length: float, turn: float, rear: bool) -> Node3D:
	var holder := Node3D.new()
	holder.add_child(model)
	var size := Models.bounds(holder).size
	holder.rotation.y = deg_to_rad(turn) + (PI / 2.0 if size.x > size.z else 0.0)
	var outer := Models.pivot(holder)
	outer.scale = Vector3.ONE * (length / maxf(size.x, size.z))
	if rear:
		for child: Node3D in outer.get_children():
			child.position.z += maxf(size.x, size.z) / 2.0
	var root := Node3D.new()
	root.add_child(outer)
	return root


static func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
