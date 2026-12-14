class_name WheeledModel
extends Node3D
## A vehicle model of the player's (assets/models/trains, assets/models/emergency) in its own colours: scaled to a
## length, standing on its origin, its front towards +Z. Its wheels, and a locomotive's coupling rods, turn by
## themselves with the way it covers; its doors (door-...) open and close with `open`.

const DOOR_ANGLE := 1.2

var open := false
var _wheels: Array = []  ## [node, radius in metres]
var _rods: Node3D
var _crank := 0.0  ## how far the rods' pins sit from the wheels' middle (model units)
var _turned := 0.0
var _doors: Array[Node3D] = []
var _opened := 0.0
var _was := Vector3.INF


static func make(path: String, length: float) -> WheeledModel:
	var root := WheeledModel.new()
	root._setup(coloured("res://assets/models/%s.glb" % path), length)
	return root


## A model whose colours are stored in its vertices, shown in them.
static func coloured(path: String) -> Node3D:
	var model := Models.scene(path)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			(part.mesh.surface_get_material(i) as BaseMaterial3D).vertex_color_use_as_albedo = true
	return model


func _setup(model: Node3D, length: float) -> void:
	var box := Models.bounds(model)
	var size := length / box.size.z
	model.scale = Vector3.ONE * size
	model.position = -Vector3(box.get_center().x, box.position.y, box.get_center().z) * size
	add_child(model)
	for node: Node3D in model.find_children("*", "Node3D", true, false):
		if node is MeshInstance3D:
			continue
		var part := String(node.name)
		if part.begins_with("wheel") or part == "jackshaft":
			_wheels.append([node, _radius(node) * size])
		elif part.begins_with("door"):
			_doors.append(node)
		elif part == "rods":
			_rods = node
	if _rods != null:  # every wheel turns with the first one: the rods hold them together
		var wheel: Node3D = _wheels[0][0]
		_crank = Models.bounds(_rods).get_center().y - wheel.position.y
		for entry: Array in _wheels:
			entry[1] = _wheels[0][1]


## The wheel's radius in model units. (bounds() counts the node's own place, but only its size matters here.)
func _radius(wheel: Node3D) -> float:
	return Models.bounds(wheel).size.y / 2.0


func _process(delta: float) -> void:
	_opened = move_toward(_opened, 1.0 if open else 0.0, delta * 3.0)
	for door in _doors:
		door.rotation.y = signf(door.position.x) * -DOOR_ANGLE * _opened
	var at := global_position
	if _was != Vector3.INF and at != _was:
		roll((at - _was).dot(global_basis.z.normalized()))
	_was = at


## Turns the wheels for a way forward (metres).
func roll(metres: float) -> void:
	for entry: Array in _wheels:
		(entry[0] as Node3D).rotate_x(metres / entry[1])
	if _rods != null:
		_turned = fmod(_turned + metres / _wheels[0][1], TAU)
		_rods.position = Vector3(0, _crank * (cos(_turned) - 1.0), _crank * sin(_turned))
