class_name TerminalView
extends Node3D
## Builds the hall from a TerminalLayout (see TerminalLayout.hall()) with the Fab models.
## Grid x is world X and grid y is world Z; one cell is TerminalLayout.CELL_SIZE metres.
## Inbound doors are on the y = 0 wall (north), outbound doors on the far wall (south).
## The roof is left off so the camera sees in. Repeated things (racking, stock, slots) are batched.

## Route colours, matched to the truck colours of the trucks pack.
const ROUTES := [
	{"colour": Color8(214, 58, 48), "truck": "Red"},
	{"colour": Color8(40, 110, 200), "truck": "Blue"},
	{"colour": Color8(226, 170, 40), "truck": "Gold"},
	{"colour": Color8(40, 160, 90), "truck": "Green"},
]
const INBOUND_BLUE := Color8(28, 78, 170)
const EXIT_RED := Color8(190, 30, 36)
const FLOOR := Color8(176, 170, 160)
const LINE_YELLOW := Color8(240, 196, 40)
const RACK_BLUE := Color8(36, 72, 168)
const BEAM_ORANGE := Color8(226, 96, 36)
const CHARGER := Color8(70, 200, 110)
const MARKET := Color8(250, 150, 30)
const WALL_HEIGHT := 10.0
const ZONE_TINTS := {
	"GOODS RECEIVING": Color8(150, 170, 200), "QUALITY CONTROL": Color8(150, 196, 150),
	"STORAGE": Color8(170, 166, 158), "STORAGE ": Color8(170, 166, 158), "SORTING": Color8(206, 190, 140),
	"PACKING": Color8(210, 170, 130), "GOODS DISPATCH": Color8(206, 156, 150),
}
const SHELF_LEVELS := [0.0, 2.2, 4.2, 6.2]  ## floor and beam tops of the shelf model

var layout: TerminalLayout
var forklifts: Array[Node3D] = []
var station: ChargingStation
var _inst := Instancer.new(100.0)
var _rng := RandomNumberGenerator.new()


func build(terminal: TerminalLayout) -> void:
	layout = terminal
	for child in get_children():
		child.queue_free()
	forklifts.clear()
	_rng.seed = 11
	_templates()
	_make_floor()
	_make_walls()
	for i in layout.inbound_doors.size():
		_make_door(layout.inbound_doors[i], -1, INBOUND_BLUE, "DELIVERY ENTRANCE %d" % (i + 1))
	for i in layout.outbound_doors.size():
		_make_door(layout.outbound_doors[i], 1, EXIT_RED, "EXIT ENTRANCE %d" % (i + 1))
	for row in layout.rack_rows:
		_make_rack_row(row)
	for r in layout.conveyors:
		_make_conveyor(r)
	for r in layout.benches:
		_make_bench(r)
	for cell in layout.stations:
		_make_station(cell)
	for i in layout.staging_cells.size():
		_make_staging(layout.staging_cells[i], i)
	_make_charger(layout.charger_cell)
	_make_market(layout.market_cell)
	for i in 4:
		_make_forklift(layout.forklift_homes[i], i)
	_inst.build(self)


## Where the back of a docked trailer stands: just outside the door, on the yard side.
## side: -1 for an inbound door, 1 for an outbound door.
static func dock_point(terminal: TerminalLayout, door: Vector2i, side: int) -> Vector3:
	return terminal.cell_to_world(door) + Vector3(0, 0, side * (TerminalLayout.CELL_SIZE / 2.0 + 0.6))


func _templates() -> void:
	_inst.register("shelf", Models.warehouse("shelf.fbx", RACK_BLUE))
	_inst.register("pallet", Models.warehouse("pallet.fbx", Models.WOOD))
	_inst.register("box", Models.warehouse("box4.fbx", Models.CARDBOARD))
	_inst.register("box_small", Models.warehouse("box1.fbx", Models.CARDBOARD.darkened(0.1)))
	_inst.register_box("line", Models.material(LINE_YELLOW))
	_inst.register_box("bay_in", Models.material(INBOUND_BLUE))
	_inst.register_box("bay_out", Models.material(EXIT_RED))
	_inst.register_box("beam", Models.material(BEAM_ORANGE))
	_inst.register_box("belt", Models.material(Color8(40, 42, 46)))
	_inst.register_box("frame", Models.material(Models.STEEL))
	_inst.register_box("bench", Models.material(Color8(120, 130, 140)))
	_inst.register_box("booth", Models.material(Color8(230, 230, 226)))
	_inst.register_box("screen", Models.material(Color8(30, 40, 60)))
	var worker := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.3
	capsule.height = 1.75
	worker.mesh = capsule
	worker.material_override = Models.material(Color8(255, 140, 20))  # hi-vis vest
	worker.position.y = 0.875
	var holder := Node3D.new()
	holder.add_child(worker)
	_inst.register("worker", holder)


func _make_floor() -> void:
	var s := TerminalLayout.CELL_SIZE
	_box("Floor", Vector3(layout.width * s, 0.2, layout.height * s), layout.center() + Vector3(0, -0.1, 0), FLOOR)
	for zone_name: String in layout.zones:
		var r: Rect2i = layout.zones[zone_name]
		var at := Vector3((r.position.x + r.size.x / 2.0) * s, 0.005, (r.position.y + r.size.y / 2.0) * s)
		var lift := 0.01 if zone_name == "QUALITY CONTROL" or zone_name == "PACKING" else 0.005
		_box("Zone", Vector3(r.size.x * s, 0.01, r.size.y * s), at + Vector3(0, lift - 0.005, 0), ZONE_TINTS[zone_name])
		var free := _label_space(zone_name, r)
		var label_at := Vector3((free.position.x + free.size.x / 2.0) * s, 0.035, (free.position.y + free.size.y / 2.0) * s)
		_floor_label(zone_name.strip_edges(), label_at, free.size.x * s, free.size.y * s)
	# Main aisles: yellow edge lines, the forklifts' dedicated circulation.
	for y in [16, 20, 90, 94]:
		_inst.add_box("line", Vector3(layout.width * s / 2.0, 0.0, y * s), Vector3((layout.width - 2) * s, 0.03, 0.2), 0.0, 0.0, 0.0, false)
	for x in [57, 92]:
		_inst.add_box("line", Vector3(x * s, 0.0, 55.0 * s), Vector3(0.2, 0.03, 70.0 * s), 0.0, 0.0, 0.0, false)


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
			var centre := (door.x + 0.5) * s
			_wall_segment(Vector3(start, 0, z), Vector3(centre - 5.0, 0, z))
			start = centre + 5.0
		_wall_segment(Vector3(start, 0, z), Vector3(w, 0, z))
	for x in [s / 2.0, w - s / 2.0]:
		_wall_segment(Vector3(x, 0, s), Vector3(x, 0, h - s), true)


func _wall_segment(from: Vector3, to: Vector3, windows := false) -> void:
	var length := from.distance_to(to)
	var pieces := maxi(1, roundi(length / 10.0))
	for i in pieces:
		var a := from.lerp(to, float(i) / pieces)
		var b := from.lerp(to, float(i + 1) / pieces)
		var with_window := windows and i % 2 == 1
		var piece := Models.warehouse("Wallwindow.fbx" if with_window else "Wall.fbx", Models.CONCRETE)
		piece.scale = Vector3(a.distance_to(b) / 10.0, WALL_HEIGHT / 11.0, 1.0)
		piece.position = (a + b) / 2.0
		for mesh: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
			if not String(mesh.name).to_lower().contains("glass"):
				mesh.material_override = Materials.facade(Color8(176, 182, 190), Color8(60, 88, 120), 5.0)
		if absf(to.x - from.x) < 0.01:
			piece.rotation.y = PI / 2.0
		add_child(piece)


## side: -1 for the inbound wall, 1 for the outbound wall.
func _make_door(cell: Vector2i, side: int, sign_colour: Color, text: String) -> void:
	var door := Models.warehouse("garagedoor.fbx", Models.CONCRETE, {"gate": Models.STEEL})
	door.scale = Vector3(1.0, WALL_HEIGHT / 11.0, 1.0)
	door.position = layout.cell_to_world(cell)
	door.rotation.y = 0.0 if side == 1 else PI
	add_child(door)
	var outside := layout.cell_to_world(cell) + Vector3(0, WALL_HEIGHT - 1.4, side * 1.4)
	var panel := _box("Sign", Vector3(9.0, 2.2, 0.15), outside, sign_colour)
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.pixel_size = 0.012
	label.outline_size = 0
	label.position = Vector3(0, 0, side * 0.09)
	label.rotation.y = 0.0 if side == 1 else PI
	panel.add_child(label)
	for dx in [-3.6, 3.6]:
		_box("Bollard", Vector3(0.35, 1.1, 0.35), layout.cell_to_world(cell) + Vector3(dx, 0.55, side * 1.8), LINE_YELLOW)
	# Bay markings on the yard, blue for deliveries and red for exits as in the reference:
	# lane lines guiding the trucks back in, and an arrow pointing to the door.
	var bay := "bay_in" if side < 0 else "bay_out"
	for dx in [-2.6, 2.6]:
		var line_at := layout.cell_to_world(cell) + Vector3(dx, 0.0, side * 11.0)
		_inst.add_box(bay, line_at, Vector3(0.3, 0.03, 20.0), 0.0, 0.0, 0.0, false)
	var arrow := layout.cell_to_world(cell) + Vector3(0, 0.0, side * 16.0)
	_inst.add_box("line", arrow, Vector3(0.5, 0.035, 5.0), 0.0, 0.0, 0.0, false)
	for turn in [-0.7, 0.7]:
		var tip := arrow - Vector3(0, 0, side * 2.0) + Vector3(sign(turn) * 0.75, 0, side * 0.75)
		_inst.add_box("line", tip, Vector3(0.5, 0.035, 2.4), turn, 0.0, 0.0, false)


## A run of pallet racking: 4 m bays, stock on four levels, beams in orange.
func _make_rack_row(row: Dictionary) -> void:
	var s := TerminalLayout.CELL_SIZE
	var y: int = row.y
	var x: int = row.from
	while x + 1 <= row.to:
		var centre := Vector3((x + 1) * s, 0.0, (y + 0.5) * s)
		_inst.add("shelf", Transform3D(Basis.IDENTITY, centre))
		for level: float in SHELF_LEVELS:
			if level > 0.0:
				_inst.add_box("beam", centre + Vector3(0, level - 0.12, row.faces * 0.78), Vector3(4.0, 0.12, 0.08), 0.0, 0.0, 600.0, false)
			for slot in [-1.0, 1.0]:
				if _rng.randf() < 0.25:
					continue  # an empty pallet place
				var at := centre + Vector3(slot * 1.0, level, 0)
				_inst.add("pallet", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.8), at), 0.0, 900.0, false)
				var box := "box" if _rng.randf() < 0.7 else "box_small"
				var scale := 0.62 if box == "box" else 0.9
				_inst.add(box, Transform3D(Basis(Vector3.UP, (PI / 2.0) * _rng.randi_range(0, 1)).scaled(Vector3.ONE * scale), at + Vector3(0, 0.12, 0)), 0.0, 900.0, level == 0.0)
		x += 2


func _make_conveyor(r: Rect2i) -> void:
	var s := TerminalLayout.CELL_SIZE
	var at := Vector3((r.position.x + r.size.x / 2.0) * s, 0.0, (r.position.y + r.size.y / 2.0) * s)
	var size := Vector3(r.size.x * s * 0.6, 0.0, r.size.y * s)
	_inst.add_box("frame", at, Vector3(size.x, 0.8, size.z))
	_inst.add_box("belt", at + Vector3(0, 0.8, 0), Vector3(size.x * 0.9, 0.06, size.z))
	var z := r.position.y * s + 2.0
	while z < r.end.y * s - 1.0:
		if _rng.randf() < 0.5:
			_inst.add("box_small", Transform3D(Basis(Vector3.UP, PI / 2.0).scaled(Vector3.ONE * 0.6), Vector3(at.x, 0.86, z)), 0.0, 900.0)
		z += 3.0


## A packing station or QC table, with a screen and a worker on the aisle side.
func _make_bench(r: Rect2i) -> void:
	var s := TerminalLayout.CELL_SIZE
	var at := Vector3((r.position.x + r.size.x / 2.0) * s, 0.0, (r.position.y + r.size.y / 2.0) * s)
	_inst.add_box("bench", at, Vector3(r.size.x * s * 0.9, 0.9, s * 0.7))
	_inst.add_box("screen", at + Vector3(-r.size.x * s * 0.25, 0.9, -0.3), Vector3(0.6, 0.45, 0.05))
	_inst.add("box_small", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.5), at + Vector3(r.size.x * s * 0.2, 0.9, 0)))
	_inst.add("worker", Transform3D(Basis.IDENTITY, at + Vector3(0, 0, s * 0.75)), 0.0, 900.0)


func _make_station(cell: Vector2i) -> void:
	var at := layout.cell_to_world(cell)
	_inst.add_box("booth", at, Vector3(1.8, 2.4, 1.8))
	_inst.add_box("screen", at + Vector3(0, 1.0, 0.92), Vector3(1.4, 0.8, 0.04))
	_inst.add("worker", Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0, 1.6)), 0.0, 900.0)


## A staging slot: painted square, and a pallet of boxes on about two slots in three.
func _make_staging(cell: Vector2i, index: int) -> void:
	var at := layout.cell_to_world(cell)
	for edge in [Vector3(0, 0, -0.85), Vector3(0, 0, 0.85)]:
		_inst.add_box("line", at + edge, Vector3(1.8, 0.03, 0.08), 0.0, 0.0, 900.0, false)
	for edge in [Vector3(-0.85, 0, 0), Vector3(0.85, 0, 0)]:
		_inst.add_box("line", at + edge, Vector3(0.08, 0.03, 1.8), 0.0, 0.0, 900.0, false)
	if (index * 7) % 3 == 0:
		return
	_inst.add("pallet", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.85), at))
	_inst.add("box", Transform3D(Basis(Vector3.UP, (index % 4) * PI / 2.0).scaled(Vector3.ONE * 0.68), at + Vector3(0, 0.12, 0)))


func _make_forklift(cell: Vector2i, number: int) -> void:
	var forklift := Models.forklift()
	forklift.name = "Forklift%d" % (number + 1)
	forklift.position = layout.cell_to_world(cell)
	add_child(forklift)
	forklifts.append(forklift)
	var tag := _label("F%d" % (number + 1), Vector3(0, 3.0, 0), Models.SAFETY_YELLOW)
	tag.name = "Tag"
	forklift.add_child(tag)
	# A pallet with a box on the forks, shown while the forklift carries one.
	var load := Node3D.new()
	load.name = "Load"
	load.visible = false
	forklift.add_child(load)
	var pallet := MeshInstance3D.new()
	pallet.mesh = BoxMesh.new()
	pallet.mesh.size = Vector3(1.1, 0.15, 1.1)
	pallet.material_override = Models.material(Models.WOOD)
	pallet.position = Vector3(0, 0.25, 1.35)
	load.add_child(pallet)
	var box := MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	box.mesh.size = Vector3(1.0, 0.9, 1.0)
	box.material_override = Models.material(Models.CARDBOARD)
	box.position = Vector3(0, 0.78, 1.35)
	load.add_child(box)


## The forklift charging station (see ChargingStation), on layout.charger_area.
func _make_charger(_cell: Vector2i) -> void:
	station = ChargingStation.new()
	station.name = "ChargingStation"
	add_child(station)
	station.build(layout)


func _make_market(cell: Vector2i) -> void:
	var at := layout.cell_to_world(cell)
	_box("MarketCounter", Vector3(3.0, 1.1, 1.2), at + Vector3(0, 0.55, 0.3), MARKET)
	_box("MarketCanopy", Vector3(3.4, 0.12, 2.2), at + Vector3(0, 2.4, 0.1), MARKET.lightened(0.2))
	for dx in [-1.5, 1.5]:
		_box("MarketPole", Vector3(0.1, 2.4, 0.1), at + Vector3(dx, 1.2, -0.8), Models.STEEL)
	add_child(_label("MARKET", at + Vector3(0, 3.4, 0), MARKET))


## The part of a zone its name goes in: the zone, or the wider side left free by a zone inside it.
func _label_space(zone_name: String, r: Rect2i) -> Rect2i:
	for other_name: String in layout.zones:
		var o: Rect2i = layout.zones[other_name]
		if other_name != zone_name and r.encloses(o) and o.size.y > r.size.y / 2:
			var left := Rect2i(r.position.x, r.position.y, o.position.x - r.position.x, r.size.y)
			var right := Rect2i(o.end.x, r.position.y, r.end.x - o.end.x, r.size.y)
			return left if left.size.x >= right.size.x else right
	return r


## A zone name painted on the floor, as large as fits in width_m x depth_m.
func _floor_label(text: String, at: Vector3, width_m: float, depth_m: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 256
	var fit_width := 0.85 * width_m / (256.0 * 0.62 * text.length())  # glyphs are about 0.62 em wide
	label.pixel_size = minf(minf(fit_width, 0.6 * depth_m / 256.0), 0.06)
	label.outline_size = 0
	label.modulate = Color(1, 1, 1, 0.75)
	label.rotation_degrees = Vector3(-90, 0, 0)
	label.position = at
	add_child(label)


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
	label.pixel_size = 0.03
	label.font_size = 56
	label.outline_size = 14
	label.modulate = colour.lightened(0.3)
	label.no_depth_test = true
	return label
