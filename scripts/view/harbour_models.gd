class_name HarbourModels
extends RefCounted
## The harbour's vans (assets/models/vans, one model per route: VANS) and its ship.
## assets/models/ships/ship.glb (or .gltf, .fbx) is used when it exists, scaled to SHIP_LENGTH, its length
## along X or Z; SHIP_TURN turns it if the bow points the wrong way. Until then simple shapes stand in.

const SHIP_LENGTH := 48.0
const SHIP_TURN := 0.0  ## degrees, for a model whose bow does not point along its longer side
const DECK := Vector3(0, 3.0, 0)  ## the middle of the cargo deck, seen from the ship's middle at the waterline
const CARGO_GRID := Vector3i(7, 2, 4)  ## pallets along the ship, high, and across
const CARGO_STEP := Vector3(2.2, 1.35, 1.9)
const FILE_TYPES := ["glb", "gltf", "fbx"]
## Truck colour (TerminalView.ROUTES) -> its van: the file, the length in the game (a little over life size,
## as the forklifts), the model's own paint colours, and its rear doors with the angle they open to.
const VANS := {
	"Red": {"file": "crew-minivan", "length": 6.2, "paint": ["242123"], "doors": {"door-rl": -110.0, "door-rr": 110.0}},
	"Blue": {"file": "delivery-van", "length": 6.6, "paint": ["cdcbc5"], "doors": {"door-rear-l": -110.0, "door-rear-r": 110.0}},
	"Gold": {"file": "kei-van", "length": 5.0, "paint": ["e8ebed"]},
	"Green": {"file": "boxy-delivery-van", "length": 7.2, "paint": ["ffffff", "e6edf3"]},
}

static var _vans := {}  ## colour -> its painted model, copied for every van


## A van whose rear doors open and wheels turn (HarbourTraffic).
class Van:
	extends Node3D
	var doors: Array = []  ## [node, angle when open]
	var wheels: Array = []
	var wheel_radius := 0.4
	var _open := 0.0
	var _was := Vector3.INF

	## open: the doors should stand open; delta: seconds since the last frame.
	func pose(open: bool, delta: float) -> void:
		_open = move_toward(_open, 1.0 if open else 0.0, delta * 2.5)
		for door: Array in doors:
			door[0].rotation.y = door[1] * smoothstep(0.0, 1.0, _open)
		if _was != Vector3.INF:
			var forward := (position - _was).dot(Vector3(sin(rotation.y), 0, cos(rotation.y)))
			for wheel: Node3D in wheels:
				wheel.rotate_x(forward / wheel_radius)
		_was = position


## A ship with its middle at the origin, its waterline at y 0 and its bow towards +Z.
static func ship() -> Node3D:
	var model := _file("ships/ship")
	if model != null:
		return _fit(model, SHIP_LENGTH, SHIP_TURN)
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


## A van with its rear at the origin and its cab towards +Z, as Models.truck: the model of its route, its
## body painted in the route's colour. colour: Red, Blue, Gold or Green.
static func van(colour: String) -> Van:
	if not _vans.has(colour):
		_vans[colour] = _painted(colour)
	var spec: Dictionary = VANS[colour]
	var model: Node3D = _vans[colour].duplicate()
	var box: AABB = Models.bounds(model)
	var size: float = spec.length / box.size.z
	model.scale = Vector3.ONE * size
	model.position = -Vector3(box.get_center().x, box.position.y, box.position.z) * size
	var root := Van.new()
	root.add_child(model)
	for side: String in spec.get("doors", {}):
		root.doors.append([model.find_child(side, true, false), deg_to_rad(spec.doors[side])])
	for wheel: String in ["wheel-fl", "wheel-fr", "wheel-rl", "wheel-rr"]:
		root.wheels.append(model.find_child(wheel, true, false))
	root.wheel_radius = 0.38 * size
	return root


## The van's model with its paint (the vertex colours listed in VANS) in the route's colour; everything
## else on it, the windows, lights, tyres and trim, keeps the model's own colours.
static func _painted(colour: String) -> Node3D:
	var paint := Color.WHITE
	for route: Dictionary in TerminalView.ROUTES:
		if route.truck == colour:
			paint = (route.colour as Color).srgb_to_linear()
			break
	var old: Array = VANS[colour].paint
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.55
	var model := Models.scene("res://assets/models/vans/%s.glb" % VANS[colour].file)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := ArrayMesh.new()
		for i in part.mesh.get_surface_count():
			var arrays: Array = part.mesh.surface_get_arrays(i)
			var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			for c in colours.size():
				if colours[c].to_html(false) in old:
					colours[c] = paint
			arrays[Mesh.ARRAY_COLOR] = colours
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		part.mesh = mesh
		part.material_override = material
	return model


static func _file(stem: String) -> Node3D:
	for type: String in FILE_TYPES:
		var path := "res://assets/models/%s.%s" % [stem, type]
		if ResourceLoader.exists(path):
			return Models.scene(path)
	return null


## Scales a model to a length and lays that length along Z.
static func _fit(model: Node3D, length: float, turn: float) -> Node3D:
	var holder := Node3D.new()
	holder.add_child(model)
	var size := Models.bounds(holder).size
	holder.rotation.y = deg_to_rad(turn) + (PI / 2.0 if size.x > size.z else 0.0)
	var outer := Models.pivot(holder)
	outer.scale = Vector3.ONE * (length / maxf(size.x, size.z))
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
