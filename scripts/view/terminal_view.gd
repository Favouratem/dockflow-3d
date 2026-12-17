class_name TerminalView
extends Node3D
## Builds the hall from a TerminalLayout: the 2D game's floor plan (30 x 32 m), dressed with the Fab
## models and a Fab concrete floor. Grid x is world X and grid y is world Z; one cell is
## TerminalLayout.CELL_SIZE metres. Inbound doors are in the y = 0 wall (north), outbound doors in
## the far wall (south). The roof is left off so the camera sees in, and the walls on the camera's
## side drop to knee height (an isometric cutaway), so the whole floor shows from every side.
##
## Everything here stands where the 2D game has it: doors, pillars, staging slots, forklift homes,
## the charger and the market. The extra dressing (painted lines, racks of spare stock, hand trucks,
## extinguishers, lights) stands against the walls, outside every cell forklifts drive on.

## Route colours, matched to the truck colours of the trucks pack.
const ROUTES := [
	{"colour": Color8(214, 58, 48), "truck": "Red"},
	{"colour": Color8(40, 110, 200), "truck": "Blue"},
	{"colour": Color8(226, 170, 40), "truck": "Gold"},
	{"colour": Color8(40, 160, 90), "truck": "Green"},
	# A player's terminal can have more exits: the pack's other trucks, and its white and grey ones.
	{"colour": Color8(238, 112, 30), "truck": "Orange"},
	{"colour": Color8(60, 196, 208), "truck": "White"},
	{"colour": Color8(232, 120, 176), "truck": "White"},
	{"colour": Color8(128, 136, 150), "truck": "Gray"},
]
const INBOUND_BLUE := Color8(28, 78, 170)
const EXIT_RED := Color8(190, 30, 36)
const FLOOR_TINT := Color8(228, 226, 222)
const LINE_YELLOW := Color8(240, 196, 40)
const LINE_WHITE := Color8(236, 236, 230)
const MARKET := Color8(150, 90, 200)  ## the 2D game's purple MARKET tile
const WALL_HEIGHT := 6.0
const INNER_WALL := 1.7
const DOOR_WIDTH := 4.2
const DRIVER_SIZE := 0.84  ## the forklift's cab is low
const SEAT := Vector3(0, -0.12, -0.35)  ## a seated driver in the forklift
const LOOK_S := 7.0  ## the floor staff reads this long before walking on
const CUT_HEIGHT := 1.2  ## a wall on the camera's side is cut down to this

var layout: TerminalLayout
var forklifts: Array[Node3D] = []
var station: ChargingStation
var _inst := Instancer.new(100.0)
var _rng := RandomNumberGenerator.new()
## outward normal (Vector3) -> the wall pieces, doors and signs on that side, cut away together
var _sides := {}
var _rounds: Array[Dictionary] = []  ## floor staff who walk: {person, from, to, t}


func build(terminal: TerminalLayout) -> void:
	layout = terminal
	for child in get_children():
		child.queue_free()
	forklifts.clear()
	_sides.clear()
	_rounds.clear()
	_inst = Instancer.new(100.0)
	_rng.seed = 11
	_templates()
	_make_floor()
	_make_walls()
	for i in layout.inbound_doors.size():
		_make_door(layout.inbound_doors[i], -1, INBOUND_BLUE, "DELIVERY
ENTRANCE %d" % (i + 1))
	for i in layout.outbound_doors.size():
		_make_door(layout.outbound_doors[i], 1, EXIT_RED, "EXIT
ENTRANCE %d" % (i + 1))
	for cell in layout.pillars:
		_make_pillar(cell)
	for cell in layout.walls:
		_make_inner_wall(cell)
	for cell in layout.staging_cells:
		_make_staging(cell)
	for cell in layout.forklift_homes:
		if cell != layout.charger_cell:
			_make_home(cell)
	if layout.charger_cell != TerminalLayout.NOWHERE:  # the editor's preview may not have them yet
		_make_charger()
	if layout.market_cell != TerminalLayout.NOWHERE:
		_make_market(layout.market_cell)
	_dress_walls()
	_inst.build(self)


## Where the back of a docked trailer stands: just outside the door, on the yard side.
## side: -1 for an inbound door, 1 for an outbound door.
static func dock_point(terminal: TerminalLayout, door: Vector2i, side: int) -> Vector3:
	return terminal.cell_to_world(door) + Vector3(0, 0, side * (TerminalLayout.CELL_SIZE / 2.0 + 0.6))


func _templates() -> void:
	_inst.register("pallet", Models.warehouse("pallet.fbx", Models.WOOD))
	_inst.register("box", Models.warehouse("box4.fbx", Models.CARDBOARD))
	_inst.register("box_small", Models.warehouse("box1.fbx", Models.CARDBOARD.darkened(0.1)))
	_inst.register("shelf", Models.warehouse("shelf.fbx", Color8(36, 72, 168)))
	_inst.register_box("line", Models.material(LINE_YELLOW))
	_inst.register_box("white_line", Models.material(LINE_WHITE))
	_inst.register_box("bay_in", Models.material(INBOUND_BLUE))
	_inst.register_box("bay_out", Models.material(EXIT_RED))
	_inst.register_box("bay_in_fill", Models.material(Color8(70, 100, 160)))
	_inst.register_box("bay_out_fill", Models.material(Color8(160, 74, 72)))
	_inst.register_box("hazard_black", Models.material(Color8(30, 30, 32)))
	_inst.register_box("inner_wall", Models.material(Color8(176, 182, 190)))
	_inst.register_box("concrete", Models.material(Color8(200, 198, 192)))


# ------------------------------------------------------------------ floor and walls


func _make_floor() -> void:
	var s := TerminalLayout.CELL_SIZE
	var floor := _box("Floor", Vector3(layout.width * s, 0.2, layout.height * s), layout.center() + Vector3(0, -0.1, 0), FLOOR_TINT)
	floor.material_override = Materials.surface("hall_floor", FLOOR_TINT, 0.125)
	# The forklift lanes: white lines along the door rows, yellow lines down each side.
	var w := layout.width * s
	var h := layout.height * s
	for z in [3.0 * s, (layout.height - 3) * s]:
		_inst.add_box("white_line", Vector3(w / 2.0, 0.0, z), Vector3(w - 2.0 * s - 0.4, 0.02, 0.12), 0.0, 0.0, 0.0, false)
	for x in [s + 0.15, w - s - 0.15]:
		_inst.add_box("line", Vector3(x, 0.0, h / 2.0), Vector3(0.15, 0.02, h - 2.0 * s), 0.0, 0.0, 0.0, false)


## Outer walls on the border cells: plain wall pieces between doors, a gap at each door.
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
			_wall_segment(Vector3(start, 0, z), Vector3(centre - DOOR_WIDTH / 2.0, 0, z))
			start = centre + DOOR_WIDTH / 2.0
		_wall_segment(Vector3(start, 0, z), Vector3(w, 0, z))
	for x in [s / 2.0, w - s / 2.0]:
		_wall_segment(Vector3(x, 0, s), Vector3(x, 0, h - s), true)


func _wall_segment(from: Vector3, to: Vector3, windows := false) -> void:
	var length := from.distance_to(to)
	var pieces := maxi(1, roundi(length / 6.0))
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
		_on_side(piece, _outward(piece.position))


## side: -1 for the inbound wall, 1 for the outbound wall.
func _make_door(cell: Vector2i, side: int, sign_colour: Color, text: String) -> void:
	var door := Models.warehouse("garagedoor.fbx", Models.CONCRETE, {"gate": Models.STEEL})
	var width := Models.bounds(door).size.x
	door.scale = Vector3(DOOR_WIDTH / width if width > 0.1 else 0.42, WALL_HEIGHT / 11.0, 1.0)
	door.position = layout.cell_to_world(cell)
	door.rotation.y = 0.0 if side == 1 else PI
	add_child(door)
	_on_side(door, Vector3(0, 0, side))
	# The door's sign above it, on the yard side.
	var outside := layout.cell_to_world(cell) + Vector3(0, WALL_HEIGHT - 1.0, side * 1.3)
	var panel := _box("Sign", Vector3(DOOR_WIDTH + 1.0, 1.5, 0.12), outside, sign_colour)
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.line_spacing = -18
	label.pixel_size = 0.0068
	label.outline_size = 0
	label.position = Vector3(0, 0, side * 0.07)
	label.rotation.y = 0.0 if side == 1 else PI
	panel.add_child(label)
	_on_side(panel, Vector3(0, 0, side), true)
	for dx in [-DOOR_WIDTH / 2.0 - 0.3, DOOR_WIDTH / 2.0 + 0.3]:
		_box("Bollard", Vector3(0.3, 1.1, 0.3), layout.cell_to_world(cell) + Vector3(dx, 0.55, side * 1.6), LINE_YELLOW)
	# Bay markings on the yard, blue for deliveries and red for exits: lane lines guiding the trucks
	# back in, and an arrow pointing to the door.
	var bay := "bay_in" if side < 0 else "bay_out"
	_inst.add_box(bay + "_fill", layout.cell_to_world(cell) + Vector3(0, -0.005, side * 11.0), Vector3(4.4, 0.025, 20.0), 0.0, 0.0, 0.0, false)
	for dx in [-2.2, 2.2]:
		_inst.add_box(bay, layout.cell_to_world(cell) + Vector3(dx, 0.0, side * 11.0), Vector3(0.25, 0.03, 20.0), 0.0, 0.0, 0.0, false)
	# A big white arrow painted in the bay, pointing to the door, as in the reference picture.
	var arrow := layout.cell_to_world(cell) + Vector3(0, 0.0, side * 16.0)
	_inst.add_box("white_line", arrow, Vector3(0.5, 0.035, 4.0), 0.0, 0.0, 0.0, false)
	var tip := arrow - Vector3(0, 0, side * 2.2)  # the head, at the door end
	for sx: float in [-1.0, 1.0]:
		var back := Vector3(sx, 0, side).normalized()
		_inst.add_box("white_line", tip + back * 0.9, Vector3(0.5, 0.035, 1.8), atan2(back.x, back.z), 0.0, 0.0, false)
	# Inside: a hatched apron in front of the door, where the forklifts load and unload.
	var apron := layout.cell_to_world(cell) - Vector3(0, 0, side * TerminalLayout.CELL_SIZE * 0.5)
	for i in 5:
		_inst.add_box(bay, apron + Vector3(-1.6 + i * 0.8, 0.0, 0), Vector3(0.22, 0.02, 1.2), 0.6, 0.0, 0.0, false)


## A roof column: concrete, with a yellow and black guard at the foot (the 2D game's pillars).
func _make_pillar(cell: Vector2i) -> void:
	var at := layout.cell_to_world(cell)
	_inst.add_box("concrete", at, Vector3(0.7, WALL_HEIGHT, 0.7))
	for band in 4:
		_inst.add_box("line" if band % 2 == 0 else "hazard_black", at + Vector3(0, band * 0.3, 0), Vector3(0.9, 0.3, 0.9))
	for edge in [Vector3(0, 0, -0.95), Vector3(0, 0, 0.95)]:
		_inst.add_box("line", at + edge, Vector3(1.9, 0.02, 0.1), 0.0, 0.0, 0.0, false)
	for edge in [Vector3(-0.95, 0, 0), Vector3(0.95, 0, 0)]:
		_inst.add_box("line", at + edge, Vector3(0.1, 0.02, 1.9), 0.0, 0.0, 0.0, false)


## An inner wall of a player's terminal: low, so that the floor behind it stays in view.
func _make_inner_wall(cell: Vector2i) -> void:
	var s := TerminalLayout.CELL_SIZE
	var at := layout.cell_to_world(cell)
	_inst.add_box("inner_wall", at, Vector3(s, INNER_WALL, s))
	_inst.add_box("line", at + Vector3(0, INNER_WALL, 0), Vector3(s, 0.1, s))


## A staging slot: a painted square (SimView draws the pallets staged on it).
func _make_staging(cell: Vector2i) -> void:
	var at := layout.cell_to_world(cell)
	for edge in [Vector3(0, 0, -0.85), Vector3(0, 0, 0.85)]:
		_inst.add_box("line", at + edge, Vector3(1.8, 0.025, 0.08), 0.0, 0.0, 0.0, false)
	for edge in [Vector3(-0.85, 0, 0), Vector3(0.85, 0, 0)]:
		_inst.add_box("line", at + edge, Vector3(0.08, 0.025, 1.8), 0.0, 0.0, 0.0, false)


## A forklift's parking bay: white lines either side.
func _make_home(cell: Vector2i) -> void:
	var at := layout.cell_to_world(cell)
	for dx in [-0.95, 0.95]:
		_inst.add_box("white_line", at + Vector3(dx, 0, 0), Vector3(0.08, 0.025, 1.6), 0.0, 0.0, 0.0, false)


## Dressing against the walls, clear of every cell forklifts drive on: racks of spare stock and
## empty pallets along the west wall, hand trucks and extinguishers by the doors, wall lamps.
func _dress_walls() -> void:
	var s := TerminalLayout.CELL_SIZE
	var w := layout.width * s
	var h := layout.height * s
	var strip := s - 0.45  # just inside the wall, in the border cell
	# West wall: two short racks of spare stock and stacks of empty pallets.
	var charger_z := layout.cell_to_world(layout.charger_cell).z
	for z in [9.0, 21.0]:
		if z > h - 5.0:
			continue
		_inst.add("shelf", Transform3D(Basis(Vector3.UP, PI / 2.0).scaled(Vector3(0.7, 0.55, 0.35)), Vector3(strip, 0, z)))
		for level in [0.0, 1.2, 2.3]:
			for dz in [-1.0, 1.0]:
				if _rng.randf() < 0.8:
					var box := "box" if _rng.randf() < 0.6 else "box_small"
					var size := 0.4 if box == "box" else 0.6
					_inst.add(box, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), Vector3(strip, level + 0.1, z + dz)))
	for z in [14.0, 16.0, 27.0]:
		if z > h - 3.0:
			continue
		for k in _rng.randi_range(3, 7):
			_inst.add("pallet", Transform3D(Basis(Vector3.UP, PI / 2.0).scaled(Vector3.ONE * 0.6), Vector3(strip, k * 0.1, z)))
	# The floor staff: a picker checking the racks, an apprentice by the hand pallet truck.
	if h > 26.0:
		_add_staff(Worker.PICKER, Vector3(strip + 0.85, 0, 9.0), -PI / 2.0, Vector3(strip + 0.85, 0, 21.0), true)
	if not layout.inbound_doors.is_empty() and (layout.inbound_doors[0].x + 2.0) * s + 1.8 < w - s:
		_add_staff(Worker.APPRENTICE, Vector3((layout.inbound_doors[0].x + 2.0) * s + 0.1, 0, s + 0.3), 0.3)
	# East wall, south of the charger: cardboard waiting to be flattened.
	for z in [15.0, 17.0]:
		if absf(z - charger_z) < 5.0:
			continue
		for k in 2:
			_inst.add("box_small", Transform3D(Basis(Vector3.UP, _rng.randf() * 0.4).scaled(Vector3.ONE * 0.7), Vector3(w - strip, k * 0.55, z)))
	# Hand pallet trucks and extinguishers between the doors.
	for side in [-1, 1]:
		var doors := layout.inbound_doors if side < 0 else layout.outbound_doors
		var z: float = (s - 0.4) if side < 0 else (h - s + 0.4)
		for i in doors.size():
			var x := (doors[i].x + 2.0) * s  # between this door and the next
			if x > w - s:
				continue
			_extinguisher(Vector3(x - 0.5, 0, z))
			if i % 2 == 0:
				var hand := Models.warehouse("handpallettruck.fbx", Color8(220, 60, 40))
				var size := Models.bounds(hand).size
				hand.scale = Vector3.ONE * (1.4 / maxf(maxf(size.x, size.z), 0.01))
				if size.z > size.x:
					hand.rotation.y = PI / 2.0
				hand.position = Vector3(x + 0.6, 0, z)
				add_child(hand)
	# Lamps high on the long walls, lighting the floor.
	for x in [s / 2.0 + 0.4, w - s / 2.0 - 0.4]:
		for part in [0.25, 0.5, 0.75]:
			var z: float = h * part
			var lamp := OmniLight3D.new()
			lamp.light_color = Color8(255, 244, 220)
			lamp.light_energy = 0.6
			lamp.omni_range = 12.0
			lamp.position = Vector3(x, WALL_HEIGHT - 1.0, z)
			add_child(lamp)
			var fitting := _box("Lamp", Vector3(0.5, 0.2, 0.9), lamp.position, Color8(250, 250, 240))
			_on_side(fitting, _outward(lamp.position), true)


func _extinguisher(at: Vector3) -> void:
	var bottle := MeshInstance3D.new()
	var body := CylinderMesh.new()
	body.top_radius = 0.11
	body.bottom_radius = 0.11
	body.height = 0.6
	bottle.mesh = body
	bottle.material_override = Models.material(Color8(210, 30, 30))
	bottle.position = at + Vector3(0, 0.3, 0)
	add_child(bottle)
	_box("ExtinguisherSign", Vector3(0.35, 0.35, 0.03), at + Vector3(0, 1.6, 0), Color8(210, 30, 30))


## Which wall a point on the outline belongs to: its outward normal.
func _outward(at: Vector3) -> Vector3:
	var s := TerminalLayout.CELL_SIZE
	if at.z < s:
		return Vector3(0, 0, -1)
	if at.z > layout.height * s - s:
		return Vector3(0, 0, 1)
	return Vector3(-1, 0, 0) if at.x < layout.width * s / 2.0 else Vector3(1, 0, 0)


## hide: the part disappears with the cut (signs and lamps high on the wall) instead of shrinking.
func _on_side(node: Node3D, normal: Vector3, hide := false) -> void:
	if not _sides.has(normal):
		_sides[normal] = []
	_sides[normal].append({"node": node, "scale": node.scale, "hide": hide})


## Cuts down the walls that face the camera and stands the others up again.
func _process(delta: float) -> void:
	_walk_rounds(delta)
	var camera := get_viewport().get_camera_3d()
	if camera == null or _sides.is_empty():
		return
	var to_camera := camera.global_basis.z
	to_camera.y = 0.0
	to_camera = to_camera.normalized()
	for normal: Vector3 in _sides:
		var cut := normal.dot(to_camera) > 0.25
		for part: Dictionary in _sides[normal]:
			var node: Node3D = part.node
			if part.hide:
				node.visible = not cut
				continue
			var scale: Vector3 = part.scale
			node.scale = Vector3(scale.x, scale.y * (CUT_HEIGHT / WALL_HEIGHT) if cut else scale.y, scale.z)


# ------------------------------------------------------------------ forklifts, charger, market


## A forklift with its number tag and a hidden load (pallet and box) on the forks.
func add_forklift(cell: Vector2i, number: int) -> Node3D:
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
	forklift.add_child(_seated_driver(Worker.PICKER if number % 2 == 0 else Worker.APPRENTICE))
	return forklift


static func _seated_driver(kind: String) -> Worker:
	var driver := Worker.make(kind, DRIVER_SIZE)
	driver.name = "Driver"
	driver.turns = false
	driver.pose = Worker.Pose.SIT
	driver.position = SEAT
	return driver


## A stand-in takes over a forklift whose driver was hurt: the other model sits at the wheel.
static func swap_driver(forklift: Node3D) -> void:
	var old: Worker = forklift.get_node("Driver")
	var other := Worker.APPRENTICE if old.kind == Worker.PICKER else Worker.PICKER
	forklift.remove_child(old)
	old.free()
	forklift.add_child(_seated_driver(other))


## Puts a forklift's driver at the wheel, beside the forklift (a break, a breakdown) or, hurt, on the floor there.
static func pose_driver(forklift: Node3D, aboard: bool, hurt: bool) -> void:
	var driver: Worker = forklift.get_node("Driver")
	driver.pose = Worker.Pose.SIT if aboard else (Worker.Pose.SIT_FLOOR if hurt else Worker.Pose.NONE)
	driver.position = SEAT if aboard else (Vector3(1.25, -0.78 * DRIVER_SIZE, 0.2) if hurt else Vector3(1.25, 0, 0.3))
	driver.rotation.y = 0.0 if aboard else PI / 2.0


## Someone of the floor staff, standing still or walking up and down between two points.
func _add_staff(kind: String, at: Vector3, yaw: float, to := Vector3.INF, tablet := false) -> void:
	var person := Worker.make(kind)
	person.position = at
	person.rest_yaw = yaw
	person.rotation.y = yaw
	if tablet:
		person.give_tablet()
		person.pose = Worker.Pose.READ
	add_child(person)
	if to != Vector3.INF:
		_rounds.append({"person": person, "from": at, "to": to, "t": 0.0})


## The rounds: look at the stock at one end, walk to the other, and back.
func _walk_rounds(delta: float) -> void:
	for round: Dictionary in _rounds:
		var person: Worker = round.person
		var way: float = round.from.distance_to(round.to) / Worker.STRIDE
		round.t = fmod(round.t + delta, 2.0 * (way + LOOK_S))
		var t: float = round.t
		var back := t > way + LOOK_S
		if back:
			t -= way + LOOK_S
		var walking := t > LOOK_S
		var part := clampf((t - LOOK_S) / way, 0.0, 1.0)
		person.position = round.from.lerp(round.to, 1.0 - part if back else part)
		person.pose = Worker.Pose.NONE if walking else Worker.Pose.READ


## The forklift charging station (see ChargingStation), at the charger cell by the east wall.
func _make_charger() -> void:
	station = ChargingStation.new()
	station.name = "ChargingStation"
	add_child(station)
	station.build(layout)


## The market: a small kiosk on its cell, purple like the 2D game's MARKET tile.
func _make_market(cell: Vector2i) -> void:
	var at := layout.cell_to_world(cell)
	_box("MarketTile", Vector3(1.9, 0.02, 1.9), at, MARKET.darkened(0.2))
	_box("MarketCounter", Vector3(1.6, 1.0, 0.7), at + Vector3(0, 0.5, 0.45), MARKET)
	_box("MarketCanopy", Vector3(1.9, 0.1, 1.6), at + Vector3(0, 2.3, 0.1), MARKET.lightened(0.25))
	for dx in [-0.85, 0.85]:
		_box("MarketPole", Vector3(0.08, 2.3, 0.08), at + Vector3(dx, 1.15, -0.6), Models.STEEL)
	_box("MarketScreen", Vector3(0.6, 0.4, 0.05), at + Vector3(0, 1.3, 0.12), Color8(30, 40, 60))
	var label := _label("MARKET", at + Vector3(0, 3.0, 0), MARKET.lightened(0.4))
	label.pixel_size = 0.012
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
