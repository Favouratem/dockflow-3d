extends SceneTree
## Prints the node tree of imported models with each mesh's size in metres.
## godot --headless --path . --script res://tools/dump_models.gd -- res://assets/fab/warehouse [depth]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var target: String = args[0] if args.size() > 0 else "res://assets/fab"
	var depth: int = int(args[1]) if args.size() > 1 else 3
	var files: Array[String] = []
	if target.get_extension() in ["fbx", "gltf", "glb"]:
		files.append(target)
	else:
		for f in DirAccess.get_files_at(target):
			if f.get_extension() in ["fbx", "gltf", "glb"]:
				files.append(target.path_join(f))
	for path in files:
		var scene: PackedScene = load(path)
		if scene == null:
			print("!! cannot load ", path)
			continue
		var root: Node = scene.instantiate()
		var box := _aabb(root, Transform3D.IDENTITY)
		print("== %s  size %s  pos %s" % [path.get_file(), _v(box.size), _v(box.position)])
		_walk(root, Transform3D.IDENTITY, 1, depth)
		root.free()
	quit()


func _walk(node: Node, parent: Transform3D, level: int, depth: int) -> void:
	if level > depth:
		return
	for child in node.get_children():
		var xf := parent
		if child is Node3D:
			xf = parent * child.transform
		var box := _aabb(child, parent)
		var mesh_info := ""
		if child is MeshInstance3D and child.mesh:
			mesh_info = " surfaces=%d" % child.mesh.get_surface_count()
		print("%s%s [%s] size %s centre %s%s" % ["  ".repeat(level), child.name, child.get_class(), _v(box.size), _v(box.get_center()), mesh_info])
		_walk(child, xf, level + 1, depth)


func _aabb(node: Node, parent: Transform3D) -> AABB:
	var xf := parent
	if node is Node3D:
		xf = parent * node.transform
	var box := AABB()
	var first := true
	if node is MeshInstance3D and node.mesh:
		box = xf * node.mesh.get_aabb()
		first = false
	for child in node.get_children():
		var b := _aabb(child, xf)
		if b.size == Vector3.ZERO:
			continue
		box = b if first else box.merge(b)
		first = false
	return box


func _v(v: Vector3) -> String:
	return "(%.2f, %.2f, %.2f)" % [v.x, v.y, v.z]
