class_name TerminalView
extends Node3D
## Builds the terminal from a TerminalLayout using the Fab models (see Models).
## Grid x is world X and grid y is world Z; one cell is TerminalLayout.CELL_SIZE metres.
## Inbound doors are on the y = 0 wall (north), outbound doors on the far wall (south).

## Route colours, matched to the truck colours of the trucks pack.
const ROUTES := [
	{"colour": Color8(214, 58, 48), "truck": "Red"},
	{"colour": Color8(40, 110, 200), "truck": "Blue"},
	{"colour": Color8(226, 170, 40), "truck": "Gold"},
	{"colour": Color8(40, 160, 90), "truck": "Green"},
]
const INBOUND_BLUE := Color8(28, 78, 170)
const EXIT_RED := Color8(190, 30, 36)
const FLOOR := Color8(150, 146, 138)
const LINE_YELLOW := Color8(240, 196, 40)
const CHARGER := Color8(70, 200, 110)
const MARKET := Color8(250, 150, 30)
const WALL_HEIGHT := 4.4  # walls are scaled down so the camera sees over them
const WALL_THICK := 0.6

var layout: TerminalLayout
var forklifts: Array[Node3D] = []
var trucks: Array[Node3D] = []


func build(terminal: TerminalLayout) -> void:
	layout = terminal
	for child in get_children():
		child.queue_free()
	forklifts.clear()
	trucks.clear()
	_make_floor()
	_make_walls()
	for y in layout.height:
		for x in layout.width:
			var cell := Vector2i(x, y)
			if _is_pillar(cell):
				_make_pillar(cell)
	for i in layout.inbound_doors.size():
		_make_door(layout.inbound_doors[i], -1, INBOUND_BLUE, "DELIVERY\nENTRANCE %d" % (i + 1))
		_make_truck(layout.inbound_doors[i], -1, "White" if i % 2 == 0 else "Gray")
	for i in layout.outbound_doors.size():
		var route: Dictionary = ROUTES[i % ROUTES.size()]
		_make_door(layout.outbound_doors[i], 1, EXIT_RED, "EXIT\nENTRANCE %d" % (i + 1))
		_make_truck(layout.outbound_doors[i], 1, route.truck)
	for i in layout.staging_cells.size():
		_make_staging(layout.staging_cells[i], i)
	_make_charger(layout.charger_cell)
	_make_market(layout.market_cell)
	for i in 4:
		_make_forklift(layout.forklift_homes[i], i)


func _is_pillar(cell: Vector2i) -> bool:
	var border := cell.x == 0 or cell.y == 0 or cell.x == layout.width - 1 or cell.y == layout.height - 1
	return not border and not layout.is_walkable(cell)


func _make_floor() -> void:
	var s := TerminalLayout.CELL_SIZE
	var size := Vector3(layout.width * s, 0.2, layout.height * s)
	_box("Floor", size, layout.center() + Vector3(0, -0.1, 0), FLOOR)
	# Yellow walkway lines either side of the staging rows, like a real cross-dock floor.
	for y in TerminalLayout.STAGING_ROWS:
		for edge in [-0.5, 0.5]:
			var z: float = (y + 0.5 + edge) * s
			_box("Line", Vector3((layout.width - 2) * s, 0.02, 0.12), Vector3(layout.width * s / 2.0, 0.01, z), LINE_YELLOW)


## Outer walls on the border cells: plain wall pieces between doors, a garage door at each door.
func _make_walls() -> void:
	var s := TerminalLayout.CELL_SIZE
	var w := layout.width * s
	var h := layout.height * s
	for side in [-1, 1]:
		var z: float = s / 2.0 if side == -1 else h - s / 2.0
		var doors := layout.inbound_doors if side == -1 else layout.outbound_doors
		var start := 0.0
		for door in doors:
			var gap_from := (door.x - 1) * s
			_wall_segment(Vector3(start, 0, z), Vector3(gap_from, 0, z))
			start = (door.x + 2) * s
		_wall_segment(Vector3(start, 0, z), Vector3(w, 0, z))
	for x in [s / 2.0, w - s / 2.0]:
		_wall_segment(Vector3(x, 0, s), Vector3(x, 0, h - s), true)


func _wall_segment(from: Vector3, to: Vector3, windows := false) -> void:
	var length := from.distance_to(to)
	if length < 0.1:
		return
	var piece := Models.warehouse("Wallwindow.fbx" if windows else "Wall.fbx", Models.CONCRETE)
	piece.scale = Vector3(length / 10.0, WALL_HEIGHT / 11.0, 1.0)
	piece.position = (from + to) / 2.0
	if absf(to.x - from.x) < 0.01:
		piece.rotation.y = PI / 2.0
	add_child(piece)


## side: -1 for the inbound wall, 1 for the outbound wall.
func _make_door(cell: Vector2i, side: int, sign_colour: Color, text: String) -> void:
	var s := TerminalLayout.CELL_SIZE
	var door := Models.warehouse("garagedoor.fbx", Models.CONCRETE, {"gate": Models.STEEL})
	var width := 3.0 * s
	door.scale = Vector3(width / 10.0, WALL_HEIGHT / 11.0, 1.0)
	door.position = layout.cell_to_world(cell)
	door.rotation.y = 0.0 if side == 1 else PI
	add_child(door)
	# Sign panel on the outside face, above the door.
	var outside := layout.cell_to_world(cell) + Vector3(0, WALL_HEIGHT - 0.9, side * 1.3)
	var panel := _box("Sign", Vector3(4.6, 1.5, 0.12), outside, sign_colour)
	var label := Label3D.new()
	label.text = text
	label.font_size = 72
	label.pixel_size = 0.009
	label.outline_size = 0
	label.modulate = Color.WHITE
	label.position = Vector3(0, 0, side * 0.07)
	label.rotation.y = 0.0 if side == 1 else PI
	panel.add_child(label)
	# Yellow bollards either side of the bay.
	for dx in [-2.2, 2.2]:
		var at := layout.cell_to_world(cell) + Vector3(dx, 0.5, side * 1.6)
		_box("Bollard", Vector3(0.3, 1.0, 0.3), at, LINE_YELLOW)


## A truck backed up to the door, trailer end at the wall.
func _make_truck(cell: Vector2i, side: int, colour: String) -> void:
	var truck := Models.truck(colour)
	truck.position = layout.cell_to_world(cell) + Vector3(0, 0, side * (TerminalLayout.CELL_SIZE / 2.0 + 0.6))
	truck.rotation.y = 0.0 if side == 1 else PI
	add_child(truck)
	trucks.append(truck)


func _make_pillar(cell: Vector2i) -> void:
	var pillar := Models.warehouse("Pillar.fbx", Models.SAFETY_YELLOW)
	pillar.scale = Vector3(0.3, WALL_HEIGHT / 20.0, 0.3)
	pillar.position = layout.cell_to_world(cell)
	add_child(pillar)


## A staging slot: painted square, and a pallet of boxes on about two slots in three.
func _make_staging(cell: Vector2i, index: int) -> void:
	var at := layout.cell_to_world(cell)
	for edge in [Vector3(0, 0, -0.85), Vector3(0, 0, 0.85)]:
		_box("Slot", Vector3(1.8, 0.02, 0.08), at + edge + Vector3(0, 0.01, 0), LINE_YELLOW)
	for edge in [Vector3(-0.85, 0, 0), Vector3(0.85, 0, 0)]:
		_box("Slot", Vector3(0.08, 0.02, 1.8), at + edge + Vector3(0, 0.01, 0), LINE_YELLOW)
	if (index * 7) % 3 == 0:
		return
	var pallet := Models.warehouse("pallet.fbx", Models.WOOD)
	pallet.scale = Vector3.ONE * 0.85
	pallet.position = at
	add_child(pallet)
	var box_file: String = ["box2.fbx", "box4.fbx"][index % 2]
	var boxes := Models.warehouse(box_file, Models.CARDBOARD)
	boxes.scale = Vector3.ONE * (0.7 if index % 2 == 0 else 0.68)
	boxes.position = at + Vector3(0, 0.12, 0)
	boxes.rotation.y = (index % 4) * PI / 2.0
	add_child(boxes)


func _make_forklift(cell: Vector2i, number: int) -> void:
	var forklift := Models.forklift()
	forklift.name = "Forklift%d" % (number + 1)
	forklift.position = layout.cell_to_world(cell)
	add_child(forklift)
	forklifts.append(forklift)
	var label := _label("F%d" % (number + 1), Vector3(0, 3.0, 0), Models.SAFETY_YELLOW)
	forklift.add_child(label)


func _make_charger(cell: Vector2i) -> void:
	var at := layout.cell_to_world(cell)
	_box("ChargerPad", Vector3(1.9, 0.03, 1.9), at + Vector3(0, 0.015, 0), CHARGER.darkened(0.35))
	_box("ChargerPost", Vector3(0.5, 1.6, 0.4), at + Vector3(0.6, 0.8, -0.65), CHARGER)
	add_child(_label("CHARGER", at + Vector3(0, 2.4, 0), CHARGER))


func _make_market(cell: Vector2i) -> void:
	var at := layout.cell_to_world(cell)
	_box("MarketCounter", Vector3(1.8, 1.1, 1.0), at + Vector3(0, 0.55, 0.3), MARKET)
	_box("MarketCanopy", Vector3(2.0, 0.1, 1.6), at + Vector3(0, 2.2, 0.1), MARKET.lightened(0.2))
	for dx in [-0.9, 0.9]:
		_box("MarketPole", Vector3(0.08, 2.2, 0.08), at + Vector3(dx, 1.1, -0.6), Models.STEEL)
	add_child(_label("MARKET", at + Vector3(0, 2.9, 0), MARKET))


func _box(node_name: String, size: Vector3, at: Vector3, colour: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = Models.material(colour)
	instance.position = at
	add_child(instance)
	return instance


func _label(text: String, at: Vector3, colour: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.position = at
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.02
	label.font_size = 56
	label.outline_size = 14
	label.modulate = colour.lightened(0.3)
	label.no_depth_test = true
	return label
