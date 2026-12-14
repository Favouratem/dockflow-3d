class_name QuayView
extends TerminalView
## The harbour's quay, built from HarbourLayout: a platform in the lake with a tower crane near
## the water, its landing squares and staging, the van yard, the charging station and the market kiosk.
## It is part of the town in every shift: as scenery only (scenery = true) while the warehouse is played.
##
## sync() poses the tower crane: it slews and its trolley runs out over the ship, the load comes up,
## swings in and goes down on the landing squares; with no room there it hangs above them.

const DECK_COLOUR := Color8(206, 204, 198)
const MAST := 12.0  ## the mast's height, under the crane model
const CRANE_SCALE := 0.75  ## of the model: a jib of 25 m
const BOOM_Y := MAST + 5.38 * CRANE_SCALE  ## the trolley's height
const HOOK_GAP := 0.9  ## the hook above the spreader
const HOOK_LENGTH := 1.42 * CRANE_SCALE  ## the model's hook below its rope's end
const TROLLEY_HIGH := 12.0  ## the spreader's height while the trolley travels
const LOAD_DROP := 1.3  ## the spreader above the bottom of the load
const HOLD_AT := 0.94  ## the lift waits here when the landing squares are full

var scenery := false
var _turntable: Node3D
var _trolley: Node3D
var _rope: Skeleton3D  ## the model's rope: its bone "hook" is the rope's lower end
var _spreader: Node3D
var _load: Array[MeshInstance3D] = []
var _windsock: Node3D
var _ship: Vector2  ## over the ship: the jib's angle and the trolley's distance from the mast
var _land: Vector2  ## ... and over the landing squares
var _hook := Vector3.ZERO  ## the jib's angle, the trolley's distance and the spreader's height
var _colours := {}  ## route -> material


func build(terminal: TerminalLayout) -> void:
	layout = terminal
	_templates()
	_inst.register_box("deck", Materials.surface("hall_floor", DECK_COLOUR, 0.125))
	_inst.register_box("yard", Materials.surface("asphalt", Color.WHITE, 0.25))
	_inst.register_box("tyre", Models.material(Color8(34, 34, 38)))
	_inst.register_box("white", Models.material(Color8(238, 238, 232)))
	_make_platform()
	for cell in layout.staging_cells:
		_make_staging(cell)
	var first := layout.staging_cells[0]  # the landing squares stand out from the staging
	var last := layout.staging_cells[(layout as HarbourLayout).landing - 1]
	_inst.register_box("landing", Models.material(Color8(222, 150, 84)))
	_inst.add_box("landing", (layout.cell_to_world(first) + layout.cell_to_world(last)) / 2.0,
		Vector3((last.x - first.x + 1) * TerminalLayout.CELL_SIZE, 0.015, (last.y - first.y + 1) * TerminalLayout.CELL_SIZE), 0.0, 0.0, 0.0, false)
	for i in layout.outbound_doors.size():
		_make_bay(layout.outbound_doors[i], i)
	for cell in layout.forklift_homes:
		_make_home(cell)
	_make_office()
	var corner := layout.cell_to_world(layout.staging_cells[0])  # they guide the crane's loads and count what comes in
	_add_staff(Worker.APPRENTICE, corner + Vector3(-2.0, 0, 0.5), 2.4)
	var stock := layout.cell_to_world(layout.staging_cells[-1])
	_add_staff(Worker.PICKER, stock + Vector3(1.8, 0, 1.6), PI, stock + Vector3(-12.0, 0, 1.6), true)
	_make_crane()
	if not scenery:
		_make_charger()
		_make_market(layout.market_cell)
	_inst.build(self)


## Poses the crane; returns how many pallets hang from it (they are on no ship's deck any more).
func sync(sim: HarbourSim, delta: float) -> int:
	var p := sim.lift_progress()
	if sim.holding:
		p = minf(p, HOLD_AT)
	var lifting := sim.lift_left > 0
	var loaded := lifting and p >= 0.45
	var target := _parked()
	if lifting:
		var out := smoothstep(0.08, 0.28, p) - smoothstep(0.55, 0.78, p)
		var deck := HarbourModels.DECK.y + 3.6
		var ground := LOAD_DROP
		var height := TROLLEY_HIGH
		if p < 0.1:
			height = lerpf(ground, TROLLEY_HIGH, p / 0.1)
		elif p > 0.28 and p < 0.58:
			height = lerpf(TROLLEY_HIGH, deck, 1.0 - clampf(absf(p - 0.45) / 0.13, 0.0, 1.0))
		elif p > 0.78:
			height = lerpf(TROLLEY_HIGH, ground, (p - 0.78) / 0.22)
		var at := _land.lerp(_ship, out)
		target = Vector3(at.x, at.y, height)
	_hook = _hook.lerp(target, clampf(12.0 * delta, 0.0, 1.0))
	_pose_hook()
	var count := mini(HarbourSim.LIFT, sim.ship.pallets.size()) if loaded and sim.ship != null else 0
	for i in _load.size():
		_load[i].visible = i < count
		if i < count:
			_load[i].material_override = _colour(sim.ship.pallets[i].route)
	var sway := 0.05 if not sim.gusting else 1.2
	_windsock.rotation.z = lerpf(_windsock.rotation.z, -1.2 if not sim.gusting else -0.05, clampf(3.0 * delta, 0.0, 1.0))
	_windsock.rotation.y = sin(Time.get_ticks_msec() / (600.0 if not sim.gusting else 120.0)) * 0.15 * sway
	return count


## Is a floor point at the crane or the ship (clicks)?
func on_crane(point: Vector3) -> bool:
	var c := HarbourLayout.landing_middle()
	return absf(point.x - c.x) < 9.0 and point.z > c.z - 5.0 and point.z < c.z + 4.5 or _ship_rect().has_point(Vector2(point.x, point.z))


func _ship_rect() -> Rect2:
	var at := HarbourLayout.berth()
	return Rect2(at.x, at.z, 0, 0).grow_individual(HarbourModels.SHIP_LENGTH / 2.0, 6.5, HarbourModels.SHIP_LENGTH / 2.0, 6.5)


func _colour(route: int) -> Material:
	if not _colours.has(route):
		_colours[route] = Models.material(ROUTES[route % ROUTES.size()].colour)
	return _colours[route]


func _pose_hook() -> void:
	_turntable.rotation.y = _hook.x
	_trolley.position.x = -_hook.y / CRANE_SCALE
	var rope := BOOM_Y - _hook.z - HOOK_GAP - HOOK_LENGTH
	_rope.set_bone_pose_position(_rope.find_bone("hook"), Vector3(0, -rope / CRANE_SCALE, 0))
	_spreader.position = Vector3(-cos(_hook.x) * _hook.y, _hook.z, sin(_hook.x) * _hook.y)


func _crane_x() -> float:
	return layout.origin.x + (HarbourLayout.CRANE_X + 1) * TerminalLayout.CELL_SIZE


# ------------------------------------------------------------------ parts


func _make_platform() -> void:
	var r := HarbourLayout.platform()
	var o := layout.origin
	var s := TerminalLayout.CELL_SIZE
	var work := layout.height * s  # the forklifts' part; the van yard lies south of it
	_inst.add_box("deck", Vector3(r.get_center().x, -1.4, o.z + work / 2.0), Vector3(r.size.x, 1.4, work))
	_inst.add_box("yard", Vector3(r.get_center().x, -1.4, o.z + work + HarbourLayout.YARD / 2.0), Vector3(r.size.x, 1.4, HarbourLayout.YARD))
	for x: float in [HarbourTraffic.ENTRANCE_X, HarbourTraffic.EXIT_X]:  # to the street
		_inst.add_box("yard", Vector3(x, -0.4, r.end.y + 2.1), Vector3(7.0, 0.47, 4.6))
	# Tyres along the water, a yellow edge.
	var x := r.position.x + 1.5
	while x < r.end.x - 7.0:
		_inst.add_box("tyre", Vector3(x, -0.95, r.position.y - 0.2), Vector3(1.0, 0.9, 0.4))
		x += 4.0
	_inst.add_box("line", Vector3(r.get_center().x, 0.0, r.position.y + 0.3), Vector3(r.size.x, 0.03, 0.3), 0.0, 0.0, 0.0, false)
	for bx: float in [-18.0, -10.0, 12.0, 20.0]:  # mooring bollards
		_inst.add_box("tyre", Vector3(_crane_x() + bx, 0.0, r.position.y + 0.9), Vector3(0.5, 0.7, 0.5))
	# A low white wall round the rest, open at the van gates.
	_inst.add_box("white", Vector3(r.position.x + 0.2, 0.0, r.get_center().y), Vector3(0.4, 0.8, r.size.y))
	for span: Vector2 in [Vector2(HarbourTraffic.EXIT_X + 3.5, HarbourTraffic.ENTRANCE_X - 3.5)]:
		_inst.add_box("white", Vector3((span.x + span.y) / 2.0, 0.0, r.end.y - 0.2), Vector3(span.y - span.x, 0.8, 0.4))
	# The line between the forklifts and the vans.
	_inst.add_box("line", Vector3(o.x + layout.width * s / 2.0, 0.0, o.z + work - 0.2), Vector3(layout.width * s, 0.03, 0.2), 0.0, 0.0, 0.0, false)


## A van's bay south of its cell, framed in the colour of its route.
func _make_bay(cell: Vector2i, route: int) -> void:
	var key := "route %d" % route
	_inst.register_box(key, Models.material(ROUTES[route].colour))
	var at := layout.cell_to_world(cell)
	for dx: float in [-1.9, 1.9]:
		_inst.add_box(key, at + Vector3(dx, 0.0, 5.2), Vector3(0.22, 0.03, 8.0), 0.0, 0.0, 0.0, false)
	_inst.add_box(key, at, Vector3(1.8, 0.03, 1.8), 0.0, 0.0, 0.0, false)
	for dx: float in [-2.3, 2.3]:
		_inst.add_box("line", at + Vector3(dx, 0, 1.2), Vector3(0.3, 1.0, 0.3))


## The harbour office on the landward side, and stacks of empty pallets beside it.
func _make_office() -> void:
	var at := Vector3(HarbourLayout.SHORE_X - 4.0, 0, layout.origin.z + 7.0)
	_inst.register_box("office", Materials.facade(Color8(236, 232, 222), Color8(60, 88, 120), 3.2))
	_inst.add_box("office", at, Vector3(6.0, 6.4, 11.0))
	_inst.add_box("route 1", at + Vector3(0, 6.4, 0), Vector3(6.6, 0.4, 11.6))
	var sign := _label("HARBOUR", at + Vector3(0, 8.6, 0), Color.WHITE)
	sign.pixel_size = 0.02
	sign.no_depth_test = false
	add_child(sign)
	for n in 5:
		for k in 3 + n % 3:
			_inst.add("pallet", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.6), Vector3(at.x - 1.5 + (n % 2) * 2.4, k * 0.1, at.z + 9.0 + n * 1.6)))


## A tower crane: the model's upper works, which slew, on a lattice mast that stands beside the landing squares.
func _make_crane() -> void:
	var foot := layout.cell_to_world(layout.pillars[1])
	var land := HarbourLayout.landing_middle() - foot
	var ship := HarbourLayout.berth() - foot
	_land = Vector2(_jib_angle(land), Vector2(land.x, land.z).length())
	_ship = Vector2(_jib_angle(ship), Vector2(ship.x, ship.z).length())
	var crane := Node3D.new()
	crane.name = "Crane"
	crane.position = foot
	add_child(crane)
	_make_mast(crane)
	var model := Models.scene("res://assets/models/cranes/tower-crane-top.glb")
	model.scale = Vector3.ONE * CRANE_SCALE
	model.position.y = MAST
	crane.add_child(model)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			(part.mesh.surface_get_material(i) as BaseMaterial3D).vertex_color_use_as_albedo = true
	model.find_child("AnimationPlayer", true, false).free()  # the model's own demonstration
	(model.find_child("load", true, false) as Node3D).hide()  # its steel bars: pallets hang there instead
	_turntable = model.find_child("turntable", true, false)
	_trolley = model.find_child("trolley", true, false)
	_rope = model.find_child("Skeleton3D", true, false)
	# The spreader with the pallets, kept square to the quay while the crane slews.
	_spreader = Node3D.new()
	crane.add_child(_spreader)
	_part(_spreader, Vector3(0, 0.1, 0), Vector3(3.6, 0.3, 3.2), Models.material(LINE_YELLOW))
	var dark := Models.material(Color8(44, 48, 56))
	var eye := Vector3(0, HOOK_GAP, 0)
	for x: float in [-1.6, 1.6]:
		for z: float in [-1.4, 1.4]:
			_beam(_spreader, Vector3(x, 0.2, z), eye, 0.07, dark)
	for i in HarbourSim.LIFT:
		@warning_ignore("integer_division")
		var box := _part(_spreader, Vector3(-0.9 + (i % 2) * 1.8, -0.65, -0.8 + (i / 2) * 1.6), Vector3(1.5, 1.15, 1.4), dark)
		box.visible = false
		_load.append(box)
	# The other pillar cell: spare ballast blocks for the counter-jib.
	var spare := layout.cell_to_world(layout.pillars[0])
	for i in 3:
		_part(self, spare + Vector3(0, 0.35 + i * 0.75, 0), Vector3(1.7, 0.7, 1.5 - i * 0.2), Models.material(Color8(150, 150, 146)))
	# The windsock on the office roof: hangs in calm weather, stands out in a gust.
	var pole := Vector3(HarbourLayout.SHORE_X - 4.0, 6.8, layout.origin.z + 11.5)
	_part(self, pole + Vector3(0, 1.8, 0), Vector3(0.14, 3.6, 0.14), dark)
	_windsock = Node3D.new()
	_windsock.position = pole + Vector3(0, 3.5, 0)
	add_child(_windsock)
	for i in 3:
		_part(_windsock, Vector3(0.5 + i * 0.8, 0, 0), Vector3(0.8, 0.75 - i * 0.14, 0.75 - i * 0.14), Models.material(Color8(230, 60, 50) if i % 2 == 0 else Color.WHITE))
	_hook = _parked()
	_pose_hook()


## The turntable's angle when the jib (the model's -X) points along a direction.
func _jib_angle(to: Vector3) -> float:
	return atan2(to.z, -to.x)


## Between lifts the hook waits high up, half way to the ship.
func _parked() -> Vector3:
	var at := _land.lerp(_ship, 0.5)
	return Vector3(at.x, at.y, TROLLEY_HIGH)


## The lattice mast, in red and white sections like the jib.
func _make_mast(crane: Node3D) -> void:
	var red := Models.material(Color8(166, 84, 66))
	var white := Models.material(Color8(226, 230, 232))
	_part(crane, Vector3(0, 0.3, 0), Vector3(2.0, 0.6, 2.0), Models.material(Color8(150, 150, 146)))
	var half := 0.62
	var bays := 6
	var bay := (MAST - 0.6) / bays
	for n in bays:
		var paint := red if n % 2 == 0 else white
		var y := 0.6 + n * bay
		var corners := [Vector3(-half, y, -half), Vector3(half, y, -half), Vector3(half, y, half), Vector3(-half, y, half)]
		for i in 4:
			var from: Vector3 = corners[i]
			var next: Vector3 = corners[(i + 1) % 4]
			_part(crane, from + Vector3(0, bay / 2.0, 0), Vector3(0.2, bay, 0.2), paint)
			_beam(crane, from + Vector3(0, bay, 0), next + Vector3(0, bay, 0), 0.12, paint)
			_beam(crane, from, next + Vector3(0, bay, 0), 0.09, paint)


## A thin box from one point to another.
func _beam(parent: Node3D, from: Vector3, to: Vector3, width: float, material: Material) -> void:
	var node := _part(parent, (from + to) / 2.0, Vector3(width, width, from.distance_to(to)), material)
	node.basis = Basis.looking_at(to - from, Vector3.UP)


func _part(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node
