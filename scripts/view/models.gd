class_name Models
extends RefCounted
## Loads the Fab asset packs and returns ready-to-place nodes.
## Every node returned is a pivot Node3D whose origin is the bottom centre of the model,
## so placing it at a floor point stands it on the floor, centred on that point.

const WAREHOUSE := "res://assets/fab/warehouse/"
const TRUCKS := "res://assets/fab/trucks/scene.gltf"
const ROADS := "res://assets/fab/roads/"
const CITY := "res://assets/fab/city/source/Small City_Free_Pack.fbx"
const CITY_SCALE := 3.0  # the city pack is modelled at about 1:3
const TRUCK_LENGTH := 18.0  ## a real tractor and trailer; the pack's trucks are 11.45 m
const PROPS := "res://assets/fab/props/CityPropsCollection.fbx"
const FOUNTAIN := "res://assets/fab/fountain/fountain.gltf"
const RAIN := "res://assets/fab/rain/scene.gltf"  ## for the weather, later

## The warehouse pack came without its textures, so its meshes get flat colours.
const CONCRETE := Color8(196, 192, 184)
const STEEL := Color8(120, 126, 134)
const DARK := Color8(40, 42, 46)
const SAFETY_YELLOW := Color8(244, 190, 26)
const CARDBOARD := Color8(196, 150, 96)
const WOOD := Color8(168, 124, 78)

static var _scenes := {}
static var _trucks: Node = null
static var _city: Node = null
static var _props: Node3D = null
static var _materials := {}


static func scene(path: String) -> Node3D:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	var packed: PackedScene = _scenes[path]
	return packed.instantiate() if packed else null


## A warehouse-pack model, coloured: colours maps mesh names to colours, default is the rest.
static func warehouse(file: String, default: Color, colours := {}) -> Node3D:
	var model := scene(WAREHOUSE + file)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var colour: Color = colours.get(String(mesh.name), default)
		mesh.material_override = material(colour)
	return pivot(model)


static func forklift() -> Node3D:
	var colours := {"FLtire": DARK, "FRtire": DARK, "RLtire": DARK, "RRtire": DARK, "pillar": DARK, "pallet stand": STEEL}
	return warehouse("forklift.fbx", SAFETY_YELLOW, colours)  # forks point to +Z


## A semi truck with trailer, trailer end at the origin, cab towards +Z.
## colour is one of Red, Gold, Blue, Gray, Orange, White, Green.
static func truck(colour: String) -> Node3D:
	if _trucks == null:
		_trucks = scene(TRUCKS)
	var source: Node3D = null
	for node in _trucks.find_child("GLTF_SceneRootNode", true, false).get_children():
		if node.name.begins_with("Semi Truck 2 Trailer") and _uses_texture(node, "Truck_%s_" % colour):
			source = node
			break
	var copy: Node3D = source.duplicate()
	copy.transform = source.transform
	copy.position = Vector3.ZERO
	# Turn the copy so its length runs along Z with the cab at +Z.
	var cab := _centre_of(copy, "Truck_")
	var whole := bounds(copy).get_center()
	var holder := Node3D.new()
	holder.add_child(copy)
	if absf(cab.x - whole.x) > absf(cab.z - whole.z):
		holder.rotation.y = -PI / 2.0 if cab.x > whole.x else PI / 2.0
	elif cab.z < whole.z:
		holder.rotation.y = PI
	var outer := pivot(holder)
	# Move the pivot from the middle to the back of the trailer.
	var length := bounds(outer).size.z
	for child in outer.get_children():
		child.position.z += length / 2.0
	outer.scale = Vector3.ONE * (TRUCK_LENGTH / length)
	return outer


## A road kit piece: origin at its corner as modelled, top surface at y = -0.15.
static func road(file: String) -> Node3D:
	return scene(ROADS + file + ".gltf")


## A named group from the city pack (Block_1 ... Block_4, Cars/Car_08, Block_4/Trees ...), scaled up.
static func city(node_path: String) -> Node3D:
	if _city == null:
		_city = scene(CITY)
	var source: Node3D = _city.get_node_or_null(node_path)
	if source == null:
		push_warning("city pack has no node " + node_path)
		return Node3D.new()
	var copy: Node3D = source.duplicate()
	copy.transform = Transform3D(source.global_basis if source.is_inside_tree() else _world_basis(source), Vector3.ZERO)
	var holder := Node3D.new()
	holder.add_child(copy)
	holder.scale = Vector3.ONE * CITY_SCALE
	var outer := Node3D.new()
	outer.add_child(holder)
	return pivot(outer)


## A street prop from the City Props Collection: Light, BusStop, ParkBenchLong, Bench,
## TrashCanLarge, FireHydrant, PostBox, Dumpster, Utility, ParkingMeter ... (real scale).
static func prop(prop_name: String) -> Node3D:
	if _props == null:
		_props = scene(PROPS)
	var source: Node3D = _props.get_node_or_null(prop_name)
	if source == null:
		push_warning("props pack has no " + prop_name)
		return Node3D.new()
	var copy: Node3D = source.duplicate()
	var holder := Node3D.new()
	holder.add_child(copy)
	holder.basis = _props.basis
	var outer := Node3D.new()
	outer.add_child(holder)
	return pivot(outer)


## A named node from a model scene (a bush from a pack ...), scaled to `height` metres tall.
static func part(scene_path: String, node_name: String, height: float) -> Node3D:
	var model := scene(scene_path)
	var source: Node3D = model.find_child(node_name, true, false) if model else null
	if source == null:
		push_warning("%s has no %s" % [scene_path, node_name])
		return Node3D.new()
	var copy: Node3D = source.duplicate()
	copy.transform = Transform3D(_world_basis(source), Vector3.ZERO)
	var holder := Node3D.new()
	holder.add_child(copy)
	holder.scale = Vector3.ONE * (height / maxf(bounds(holder).size.y, 0.001))
	var outer := Node3D.new()
	outer.add_child(holder)
	model.free()
	return pivot(outer)


## The tiered fountain, scaled to `width` metres across.
static func fountain(width: float) -> Node3D:
	var model := scene(FOUNTAIN)
	var size := bounds(model).size
	model.scale = Vector3.ONE * (width / maxf(size.x, size.z))
	var outer := Node3D.new()
	outer.add_child(model)
	return pivot(outer)


## Wraps a model so its bottom centre sits at the origin of the returned node.
static func pivot(model: Node3D) -> Node3D:
	var box := bounds(model)
	var outer := Node3D.new()
	if not String(model.name).is_empty():
		outer.name = model.name
	outer.add_child(model)
	model.position -= Vector3(box.get_center().x, box.position.y, box.get_center().z)
	return outer


## Bounding box of every mesh under node, in node's parent space.
static func bounds(node: Node3D) -> AABB:
	return _bounds(node, node.transform)


static func material(colour: Color) -> StandardMaterial3D:
	if not _materials.has(colour):
		var m := StandardMaterial3D.new()
		m.albedo_color = colour
		m.roughness = 0.85
		_materials[colour] = m
	return _materials[colour]


static func _bounds(node: Node, xf: Transform3D) -> AABB:
	var box := AABB()
	var first := true
	if node is MeshInstance3D and node.mesh:
		box = xf * node.mesh.get_aabb()
		first = false
	for child in node.get_children():
		var child_xf: Transform3D = xf * child.transform if child is Node3D else xf
		var b := _bounds(child, child_xf)
		if b.size == Vector3.ZERO:
			continue
		box = b if first else box.merge(b)
		first = false
	return box


static func _world_basis(node: Node3D) -> Basis:
	var basis := node.basis
	var parent := node.get_parent()
	while parent is Node3D:
		basis = parent.basis * basis
		parent = parent.get_parent()
	return basis


static func _uses_texture(node: Node, fragment: String) -> bool:
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if _mesh_uses_texture(mesh, fragment):
			return true
	return false


static func _mesh_uses_texture(mesh: MeshInstance3D, fragment: String) -> bool:
	for i in mesh.mesh.get_surface_count():
		var m := mesh.mesh.surface_get_material(i)
		if m is BaseMaterial3D and m.albedo_texture and fragment in m.albedo_texture.resource_path.get_file():
			return true
	return false


## Centre of the meshes whose texture name contains fragment, in node's parent space.
static func _centre_of(node: Node3D, fragment: String) -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if _mesh_uses_texture(mesh, fragment):
			var xf := node.transform
			var chain: Array[Node3D] = []
			var n: Node = mesh
			while n != node:
				chain.push_front(n)
				n = n.get_parent()
			for c in chain:
				xf = xf * c.transform
			sum += (xf * mesh.mesh.get_aabb()).get_center()
			count += 1
	return sum / maxi(count, 1)
