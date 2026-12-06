class_name Instancer
extends RefCounted
## Draws many copies of the same models cheaply. Register a model once as a template, add a
## transform for every copy, then build(): each mesh of each template becomes one
## MultiMeshInstance3D per map chunk, so thousands of copies cost a handful of draw calls,
## and chunks off screen are skipped.
##
## A visibility range (begin, end) in metres from the camera can hide detail when zoomed out.

var chunk_size: float
var _templates := {}  # key -> Array of [Mesh, Material or null, Transform3D]
var _batches := {}  # batch key -> {mesh, material, transforms, begin, end, shadows}


func _init(chunk_metres: float = 800.0) -> void:
	chunk_size = chunk_metres


func has(key: String) -> bool:
	return _templates.has(key)


## Records every mesh under model (with its transform relative to model's parent).
func register(key: String, model: Node3D) -> void:
	var parts: Array = []
	_collect(model, model.transform, parts)
	_templates[key] = parts
	model.free()


## A unit cube of one colour or material, for scaled boxes (buildings, roads, fields ...).
func register_box(key: String, material: Material) -> void:
	var mesh := BoxMesh.new()
	_templates[key] = [[mesh, material, Transform3D.IDENTITY]]


func add(key: String, xf: Transform3D, visible_from := 0.0, visible_to := 0.0, shadows := true) -> void:
	var cx := floori(xf.origin.x / chunk_size)
	var cz := floori(xf.origin.z / chunk_size)
	var parts: Array = _templates[key]
	for i in parts.size():
		var part: Array = parts[i]
		var batch_key := "%s#%d@%d,%d/%d-%d" % [key, i, cx, cz, int(visible_from), int(visible_to)]
		if not _batches.has(batch_key):
			_batches[batch_key] = {
				"mesh": part[0], "material": part[1], "transforms": [],
				"begin": visible_from, "end": visible_to, "shadows": shadows,
				"origin": Vector3((cx + 0.5) * chunk_size, 0.0, (cz + 0.5) * chunk_size),
			}
		_batches[batch_key].transforms.append(xf * part[2])


## Adds a box of the given size whose bottom centre is at `at`, turned yaw radians.
func add_box(key: String, at: Vector3, size: Vector3, yaw := 0.0, visible_from := 0.0, visible_to := 0.0, shadows := true) -> void:
	var basis := Basis(Vector3.UP, yaw).scaled_local(size)
	add(key, Transform3D(basis, at + Vector3(0, size.y / 2.0, 0)), visible_from, visible_to, shadows)


## Creates the MultiMeshInstance3D nodes under parent. Returns how many copies of meshes it drew.
func build(parent: Node3D) -> int:
	var total := 0
	for batch: Dictionary in _batches.values():
		var transforms: Array = batch.transforms
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = batch.mesh
		multimesh.instance_count = transforms.size()
		# Each chunk node sits at the chunk centre so visibility ranges measure to the chunk.
		var origin: Vector3 = batch.origin
		for i in transforms.size():
			var xf: Transform3D = transforms[i]
			multimesh.set_instance_transform(i, Transform3D(xf.basis, xf.origin - origin))
		var node := MultiMeshInstance3D.new()
		node.position = origin
		node.multimesh = multimesh
		if batch.material:
			node.material_override = batch.material
		node.visibility_range_begin = batch.begin
		node.visibility_range_end = batch.end
		if not batch.shadows:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)
		total += transforms.size()
	_batches.clear()
	return total


func _collect(node: Node, xf: Transform3D, parts: Array) -> void:
	if node is MeshInstance3D and node.mesh:
		parts.append([node.mesh, node.material_override, xf])
	for child in node.get_children():
		var child_xf: Transform3D = xf * child.transform if child is Node3D else xf
		_collect(child, child_xf, parts)
