class_name TerminalView
extends Node3D
## Builds the terminal out of placeholder boxes from a TerminalLayout.
## Every placeholder is made in one function per kind (_make_forklift, _make_truck, ...),
## so when the real models arrive each function changes to instance the .glb scene instead.

const ROUTE_COLOURS := [
	Color8(231, 76, 60),
	Color8(52, 152, 219),
	Color8(155, 89, 182),
	Color8(26, 188, 156),
]
const FLOOR := Color8(70, 74, 80)
const FLOOR_ALT := Color8(64, 68, 74)
const WALL := Color8(120, 124, 130)
const PILLAR := Color8(200, 170, 60)
const STAGING := Color8(240, 200, 80)
const CHARGER := Color8(80, 200, 120)
const MARKET := Color8(250, 160, 40)
const FORKLIFT := Color8(245, 190, 30)
const INBOUND_TRUCK := Color8(90, 110, 140)

var layout: TerminalLayout
var _materials := {}


func build(terminal: TerminalLayout) -> void:
	layout = terminal
	for child in get_children():
		child.queue_free()
	var s := TerminalLayout.CELL_SIZE
	# The yard: asphalt around the building, where the trucks park.
	_box("Yard", Vector3(layout.width * s + 40.0, 0.1, layout.height * s + 40.0), layout.center() + Vector3(0, -0.12, 0), Color8(45, 47, 50))
	for y in layout.height:
		for x in layout.width:
			var cell := Vector2i(x, y)
			var is_door := layout.inbound_doors.has(cell) or layout.outbound_doors.has(cell)
			if layout.is_walkable(cell) and not is_door:
				var tint := FLOOR if (x + y) % 2 == 0 else FLOOR_ALT
				_box("Floor", Vector3(s * 0.98, 0.1, s * 0.98), layout.cell_to_world(cell, -0.05), tint)
			elif is_door:
				pass
			elif x == 0 or y == 0 or x == layout.width - 1 or y == layout.height - 1:
				_box("Wall", Vector3(s, 1.2, s), layout.cell_to_world(cell, 0.6), WALL)
			else:
				_box("Floor", Vector3(s * 0.98, 0.1, s * 0.98), layout.cell_to_world(cell, -0.05), FLOOR)
				_box("Pillar", Vector3(s * 0.4, 3.0, s * 0.4), layout.cell_to_world(cell, 1.5), PILLAR)
	for i in layout.inbound_doors.size():
		_make_door(layout.inbound_doors[i], ROUTE_COLOURS[i % ROUTE_COLOURS.size()], "IN %d" % (i + 1))
		_make_truck(layout.inbound_doors[i], -1, INBOUND_TRUCK)
	for i in layout.outbound_doors.size():
		var colour: Color = ROUTE_COLOURS[i % ROUTE_COLOURS.size()]
		_make_door(layout.outbound_doors[i], colour, "OUT %d" % (i + 1))
		_make_truck(layout.outbound_doors[i], 1, colour)
	for cell in layout.staging_cells:
		_box("Staging", Vector3(s * 0.8, 0.02, s * 0.8), layout.cell_to_world(cell, 0.01), STAGING.darkened(0.4))
	_make_charger(layout.charger_cell)
	_make_market(layout.market_cell)
	for i in 4:
		_make_forklift(layout.forklift_homes[i], i)


func _make_door(cell: Vector2i, colour: Color, text: String) -> void:
	var s := TerminalLayout.CELL_SIZE
	_box("Door", Vector3(s, 0.1, s), layout.cell_to_world(cell, -0.05), colour.darkened(0.3))
	_box("DoorFrame", Vector3(s, 0.3, 0.3), layout.cell_to_world(cell, 3.6), colour)
	_label(text, layout.cell_to_world(cell, 4.4), colour)


## side: -1 for the inbound wall (outside y = 0), 1 for the outbound wall.
func _make_truck(door: Vector2i, side: int, colour: Color) -> void:
	var s := TerminalLayout.CELL_SIZE
	var at := layout.cell_to_world(door) + Vector3(0.0, 0.0, side * s * 3.0)
	var truck := Node3D.new()
	truck.name = "Truck"
	add_child(truck)
	truck.position = at
	_box("Trailer", Vector3(2.4, 2.8, 8.0), Vector3(0.0, 1.8, 0.0), colour, truck)
	_box("Cab", Vector3(2.4, 2.4, 2.0), Vector3(0.0, 1.6, side * 5.2), colour.lightened(0.3), truck)


func _make_forklift(cell: Vector2i, number: int) -> void:
	var forklift := Node3D.new()
	forklift.name = "Forklift%d" % (number + 1)
	add_child(forklift)
	forklift.position = layout.cell_to_world(cell)
	_box("Body", Vector3(1.0, 0.9, 1.4), Vector3(0.0, 0.55, 0.0), FORKLIFT, forklift)
	_box("Mast", Vector3(0.9, 2.0, 0.1), Vector3(0.0, 1.0, 0.75), Color8(60, 60, 60), forklift)
	_box("Forks", Vector3(0.7, 0.05, 0.9), Vector3(0.0, 0.1, 1.2), Color8(60, 60, 60), forklift)
	_label("F%d" % (number + 1), Vector3(0.0, 2.6, 0.0), FORKLIFT, forklift)


func _make_charger(cell: Vector2i) -> void:
	var s := TerminalLayout.CELL_SIZE
	_box("Charger", Vector3(s * 0.9, 0.05, s * 0.9), layout.cell_to_world(cell, 0.03), CHARGER.darkened(0.3))
	_box("ChargerPost", Vector3(0.4, 1.6, 0.4), layout.cell_to_world(cell, 0.8) + Vector3(0.7, 0, -0.7), CHARGER)
	_label("CHARGER", layout.cell_to_world(cell, 2.4), CHARGER)


func _make_market(cell: Vector2i) -> void:
	_box("Market", Vector3(1.6, 1.4, 1.6), layout.cell_to_world(cell, 0.7), MARKET)
	_label("MARKET", layout.cell_to_world(cell, 2.2), MARKET)


func _box(node_name: String, size: Vector3, at: Vector3, colour: Color, parent: Node3D = self) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = _material(colour)
	instance.position = at
	parent.add_child(instance)
	return instance


func _label(text: String, at: Vector3, colour: Color, parent: Node3D = self) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.position = at
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.01
	label.font_size = 48
	label.outline_size = 12
	label.modulate = colour.lightened(0.4)
	label.no_depth_test = true
	parent.add_child(label)
	return label


func _material(colour: Color) -> StandardMaterial3D:
	if not _materials.has(colour):
		var material := StandardMaterial3D.new()
		material.albedo_color = colour
		material.roughness = 0.8
		_materials[colour] = material
	return _materials[colour]
