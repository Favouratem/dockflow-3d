class_name ChargingStation
extends Node3D
## The forklift charging station, after the reference picture: a covered canopy with a
## FORKLIFT CHARGING STATION sign, two charging points (the 2D game's charger_slots) with charger
## units, live screens and cables, a queue in front, the CHARGING STATION RULES board, a
## CHARGING OVERVIEW monitor with every forklift's battery, hazard stripes, bollards, a fire
## extinguisher. It is built in its own frame (open side towards +Z) on AREA, then scaled by SCALE and
## turned to stand against the hall's east wall at the charger cell, facing into the hall.
## update(sim) refreshes the screens; spot_position() tells SimView where forklifts park.

const CHARCOAL := Color8(44, 46, 52)
const YELLOW := Color8(246, 190, 28)
const LIGHT_GREY := Color8(206, 208, 210)
const CONCRETE := Color8(168, 168, 164)
const SCREEN := Color8(18, 24, 30)
const GREEN := Color8(80, 230, 110)
const AMBER := Color8(250, 190, 40)
const RED := Color8(240, 70, 60)
const SLOTS := 2  ## charging points (ScenarioConfig.charger_slots)
const HEIGHT := 4.5
const BAY_SPACING := 3.5
const ENERGY_CELL := "res://assets/fab/energy_cell/scene.gltf"
const EMERGENCY_LIGHT := "res://assets/fab/emergency_light/scene.gltf"
const AREA := Rect2(-6.0, -2.5, 12.0, 5.0)  ## footprint in its own frame, before SCALE
const SCALE := 0.55  ## the 2D charger is one cell: the station shrinks to fit the end of its row
const RULES := ["1. Park correctly", "2. Connect charger", "3. Check status", "4. Do not disconnect\n    while charging"]

var area: Rect2  ## footprint in its own frame (x, z)
var _unit_screens: Array[Label3D] = []
var _cables: Array[Node3D] = []
var _beacons: Array[OmniLight3D] = []
var _overview: Label3D
var _roof: MeshInstance3D  ## cut away when the camera is close, so the bays show
var _bars: Array[Node3D] = []  ## each scales from its left end; its child is the bar


func build(layout: TerminalLayout) -> void:
	area = AREA
	scale = Vector3.ONE * SCALE
	rotation.y = -PI / 2.0  # its front (+Z) faces west, into the hall
	var wall_face := (layout.width - 0.5) * TerminalLayout.CELL_SIZE - 0.3
	position = layout.origin * Vector3(1, 0, 0) + Vector3(wall_face + area.position.y * SCALE, 0, layout.cell_to_world(layout.charger_cell).z)
	_floor()
	_structure()
	_sign()
	for bay in SLOTS:
		_bay(bay)
	_rules_board()
	_overview_monitor()
	_queue_marking()
	_safety()


## Where a forklift stands at station spot n (see Simulation.station_spot): the charging points under
## the canopy, forks to the back wall, then the queue in front.
func spot_position(spot: int) -> Vector3:
	return transform * _local_spot(spot)


func spot_yaw(spot: int) -> float:
	return (PI if spot < SLOTS else 0.0) + rotation.y  # forks (+Z of the model) to the back wall


## True if a floor point is on the station or just in front of it (clicks).
func contains(point: Vector3) -> bool:
	var local := transform.affine_inverse() * point
	return area.grow(2.5).has_point(Vector2(local.x, local.z))


func _local_spot(spot: int) -> Vector3:
	if spot < SLOTS:
		return _bay_centre(spot) + Vector3(0, 0, 0.6)
	var place := spot - SLOTS
	return Vector3(area.position.x + 2.5 + place * 3.5, 0, area.end.y + 4.5)


## Refreshes the charger screens, cables, beacons and the overview monitor.
func update(sim: Simulation) -> void:
	var at_point: Array = []
	at_point.resize(SLOTS)
	for f in sim.forklifts:
		var spot := sim.station_spot(f)
		if spot >= 0 and spot < SLOTS:
			at_point[spot] = f
	for i in SLOTS:
		var f: Forklift = at_point[i]
		var screen := _unit_screens[i]
		if f == null:
			screen.text = "FREE"
			screen.modulate = Color(0.75, 0.8, 0.85)
		else:
			var pct := roundi(sim.level(f) * 100.0)
			screen.text = "F%d\n%s\n%d%%" % [f.id + 1, "Repairing..." if f.broken else "Charging...", pct]
			screen.modulate = GREEN
		_cables[i].visible = f != null
		_beacons[i].visible = f != null
	var lines := PackedStringArray()
	for f in sim.forklifts:
		var pct := roundi(sim.level(f) * 100.0)
		var state := ""
		match f.state:
			Forklift.State.CHARGING:
				state = "  charging" if sim.is_charging(f) else "  queued"
			Forklift.State.TO_CHARGER:
				state = "  on its way"
			Forklift.State.DOWN:
				state = "  BROKEN" if f.broken else "  FLAT"
		lines.append("F%d  %3d%%%s" % [f.id + 1, pct, state])
	_overview.text = "\n".join(lines)
	for i in _bars.size():
		var bar := _bars[i]
		if i >= sim.forklifts.size():
			bar.visible = false
			continue
		var level := sim.level(sim.forklifts[i])
		bar.scale.x = maxf(level, 0.02)
		var mat: StandardMaterial3D = (bar.get_child(0) as MeshInstance3D).material_override
		mat.albedo_color = GREEN if level > 0.5 else (AMBER if level > 0.2 else RED)
		mat.emission = mat.albedo_color


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera and _roof:
		_roof.visible = camera.size > 30.0  # isometric cutaway close up


# ------------------------------------------------------------------ parts


func _bay_centre(bay: int) -> Vector3:
	var middle := area.get_center().x
	return Vector3(middle + (bay - (SLOTS - 1) / 2.0) * BAY_SPACING, 0, area.get_center().y)


func _floor() -> void:
	var c := area.get_center()
	_box(Vector3(c.x, 0.0, c.y), Vector3(area.size.x, 0.04, area.size.y), CONCRETE.darkened(0.15))
	# Black and yellow hazard stripes along the open front.
	var x := area.position.x + 0.25
	var n := 0
	while x < area.end.x:
		_box(Vector3(x, 0.0, area.end.y - 0.3), Vector3(0.5, 0.05, 0.6), YELLOW if n % 2 == 0 else CHARCOAL)
		x += 0.5
		n += 1


func _structure() -> void:
	var back_z := area.position.y + 0.15
	var mid_x := area.get_center().x
	# Back and side walls, light grey, with a yellow wall-protection rail.
	_box(Vector3(mid_x, 0, back_z), Vector3(area.size.x, HEIGHT, 0.3), LIGHT_GREY)
	_box(Vector3(mid_x, 0.6, back_z + 0.2), Vector3(area.size.x - 0.4, 0.25, 0.12), YELLOW)
	# One side wall, on the west; the east side stays open so the overview monitor shows.
	_box(Vector3(area.position.x + 0.15, 0, area.get_center().y), Vector3(0.3, HEIGHT, area.size.y), LIGHT_GREY)
	# Canopy: charcoal roof with a yellow trim, carried by posts at the front.
	_roof = _box(Vector3(mid_x, HEIGHT, area.get_center().y + 0.3), Vector3(area.size.x + 0.6, 0.35, area.size.y + 0.6), CHARCOAL)
	_box(Vector3(mid_x, HEIGHT - 0.12, area.end.y + 0.62), Vector3(area.size.x + 0.6, 0.22, 0.08), YELLOW)
	var post_xs: Array[float] = [area.position.x + 0.3, area.end.x - 0.3]
	for i in SLOTS - 1:
		post_xs.append((_bay_centre(i).x + _bay_centre(i + 1).x) / 2.0)
	for x in post_xs:
		var at := Vector3(x, 0, area.end.y - 0.3)
		_box(at, Vector3(0.3, HEIGHT, 0.3), CHARCOAL)
		for band in 4:  # hazard bands at the foot
			_box(at + Vector3(0, band * 0.3, 0), Vector3(0.34, 0.3, 0.34), YELLOW if band % 2 == 0 else Color.BLACK)
	# LED light bars under the canopy.
	var led := StandardMaterial3D.new()
	led.albedo_color = Color.WHITE
	led.emission_enabled = true
	led.emission = Color8(255, 246, 225)
	led.emission_energy_multiplier = 2.5
	for i in SLOTS + 1:
		var x := area.position.x + area.size.x * (i + 0.5) / (SLOTS + 1)
		_mesh(Vector3(x, HEIGHT - 0.12, area.get_center().y), Vector3(2.2, 0.08, 0.35), led)
	var light := OmniLight3D.new()
	light.light_color = Color8(255, 236, 210)
	light.light_energy = 1.6
	light.omni_range = 11.0
	light.position = Vector3(mid_x, HEIGHT - 0.6, area.get_center().y + 1.0)
	add_child(light)


func _sign() -> void:
	var front := Vector3(area.get_center().x, HEIGHT - 0.3, area.end.y + 0.7)
	_box(front, Vector3(area.size.x + 0.6, 1.7, 0.2), CHARCOAL)
	_box(front + Vector3(0, -0.12, 0.11), Vector3(area.size.x + 0.6, 0.14, 0.02), YELLOW)
	var label := _text("FORKLIFT CHARGING STATION", front + Vector3(1.0, 0.85, 0.12), 0.0045, Color.WHITE, 220)
	label.outline_size = 0
	# The battery icon: the Fab energy cell, on a yellow frame at the left end of the sign.
	var icon_at := Vector3(area.position.x + 1.1, HEIGHT - 0.15, area.end.y + 0.95)
	_box(icon_at, Vector3(1.2, 1.4, 0.06), YELLOW)
	var cell := Models.scene(ENERGY_CELL)
	if cell:
		var size := Models.bounds(cell).size
		cell.scale = Vector3.ONE * (1.15 / size.y)
		var holder := Node3D.new()
		holder.add_child(cell)
		var icon := Models.pivot(holder)
		icon.position = icon_at + Vector3(0, 0.12, 0.25)
		add_child(icon)


## One charging point: bay lines, number plate, charger unit with screen and beacon, cable.
func _bay(bay: int) -> void:
	var c := _bay_centre(bay)
	var depth := area.size.y
	for dx in [-BAY_SPACING / 2.0 + 0.1, BAY_SPACING / 2.0 - 0.1]:
		_box(Vector3(c.x + dx, 0.02, c.z + 0.3), Vector3(0.12, 0.03, depth - 1.2), YELLOW)
	_box(Vector3(c.x, 0.02, area.end.y - 1.0), Vector3(BAY_SPACING - 0.2, 0.03, 0.12), YELLOW)
	# Number plate on the back wall.
	var plate := Vector3(c.x + 0.4, 2.8, area.position.y + 0.32)
	_box(plate, Vector3(0.8, 0.9, 0.04), YELLOW)
	_text(str(bay + 1), plate + Vector3(0, 0.45, 0.03), 0.006, CHARCOAL, 140)
	# The charger unit beside the bay, against the back wall.
	var unit := Vector3(c.x - 1.1, 0, area.position.y + 0.65)
	_box(unit, Vector3(0.95, 2.0, 0.6), Color8(222, 224, 226))
	_box(unit + Vector3(0, 0.75, 0.31), Vector3(0.75, 0.95, 0.03), SCREEN)
	var screen := _text("FREE", unit + Vector3(0, 1.22, 0.33), 0.0026, GREEN, 64)
	screen.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_unit_screens.append(screen)
	_box(unit + Vector3(0, 2.0, 0), Vector3(0.95, 0.08, 0.62), CHARCOAL)
	# Beacon on top: the Fab emergency light, lit while a forklift charges.
	var lamp := Models.scene(EMERGENCY_LIGHT)
	if lamp:
		lamp.scale = Vector3.ONE * (0.5 / Models.bounds(lamp).size.y)
		var holder := Node3D.new()
		holder.add_child(lamp)
		var beacon := Models.pivot(holder)
		beacon.position = unit + Vector3(0.25, 2.08, 0)
		add_child(beacon)
	var glow := OmniLight3D.new()
	glow.light_color = GREEN
	glow.light_energy = 1.2
	glow.omni_range = 3.0
	glow.position = unit + Vector3(0.25, 2.4, 0.3)
	glow.visible = false
	add_child(glow)
	_beacons.append(glow)
	_cables.append(_cable(unit + Vector3(0.3, 0.9, 0.3), c + Vector3(-0.72, 0.8, 1.2)))


## A charging cable hanging between two points: short dark tubes along a sagging curve.
func _cable(from: Vector3, to: Vector3) -> Node3D:
	var cable := Node3D.new()
	add_child(cable)
	var black := Models.material(Color8(22, 22, 24))
	var steps := 10
	var prev := from
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var p := from.lerp(to, t) + Vector3(0, -sin(PI * t) * 0.55, 0)
		var piece := MeshInstance3D.new()
		var tube := CylinderMesh.new()
		tube.top_radius = 0.035
		tube.bottom_radius = 0.035
		tube.height = prev.distance_to(p) + 0.02
		tube.radial_segments = 6
		piece.mesh = tube
		piece.material_override = black
		piece.position = (prev + p) / 2.0
		var dir := (p - prev).normalized()
		piece.basis = Basis(Quaternion(Vector3.UP, dir)) if dir.cross(Vector3.UP).length() > 0.001 else Basis.IDENTITY
		cable.add_child(piece)
		prev = p
	cable.visible = false
	return cable


func _rules_board() -> void:
	var at := Vector3(area.position.x + 1.25, 1.2, area.position.y + 0.33)
	_box(at, Vector3(2.1, 2.3, 0.05), YELLOW)
	_box(at + Vector3(0, 0.05, 0.03), Vector3(1.95, 2.15, 0.03), CHARCOAL)
	var title := _text("!  CHARGING\n   STATION RULES", at + Vector3(0, 1.95, 0.06), 0.0028, Color.WHITE, 64)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var rules := _text("\n".join(RULES), at + Vector3(0, 1.1, 0.06), 0.0022, Color.WHITE, 56)
	rules.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _overview_monitor() -> void:
	var at := Vector3(area.end.x - 1.3, 1.9, area.position.y + 0.36)
	_box(at, Vector3(2.0, 1.25, 0.08), Color8(30, 32, 36))
	_box(at + Vector3(0, 0.07, 0.05), Vector3(1.85, 1.1, 0.02), Color8(18, 52, 120))
	_text("CHARGING OVERVIEW", at + Vector3(0, 1.08, 0.07), 0.0022, Color.WHITE, 64)
	_overview = _text("", at + Vector3(0.25, 0.6, 0.07), 0.0017, Color.WHITE, 56)
	_overview.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	# A battery bar per forklift, coloured by level.
	for i in 6:
		var mat := StandardMaterial3D.new()
		mat.emission_enabled = true
		mat.emission_energy_multiplier = 0.8
		var bar := Node3D.new()  # anchored at the left end, so it grows to the right
		bar.position = at + Vector3(-0.85, 0.94 - i * 0.165, 0.075)
		add_child(bar)
		var fill := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.5, 0.09, 0.01)
		fill.mesh = mesh
		fill.material_override = mat
		fill.position.x = 0.25
		bar.add_child(fill)
		_bars.append(bar)
	# Desk with a laptop below the monitor, a fire extinguisher by the side wall.
	var desk := Vector3(area.end.x - 1.3, 0, area.position.y + 0.65)
	_box(desk, Vector3(1.8, 0.85, 0.6), Color8(70, 74, 82))
	_box(desk + Vector3(0.2, 0.85, 0), Vector3(0.45, 0.03, 0.32), Color8(40, 40, 44))
	var laptop_screen := _box(desk + Vector3(0.2, 0.87, -0.14), Vector3(0.45, 0.3, 0.02), Color8(60, 140, 230))
	laptop_screen.rotation.x = -0.25
	var ext := Vector3(area.end.x - 0.6, 0, area.end.y - 1.0)
	var bottle := MeshInstance3D.new()
	var body := CylinderMesh.new()
	body.top_radius = 0.12
	body.bottom_radius = 0.12
	body.height = 0.65
	bottle.mesh = body
	bottle.material_override = Models.material(Color8(210, 30, 30))
	bottle.position = ext + Vector3(0, 0.33, 0)
	add_child(bottle)
	_box(ext + Vector3(0, 0.65, 0), Vector3(0.08, 0.12, 0.08), Color.BLACK)


## The waiting line in front: a yellow box marked WAIT for forklifts beyond the charging points.
func _queue_marking() -> void:
	var first := _local_spot(SLOTS)
	var last := _local_spot(SLOTS + 2)
	var c := (first + last) / 2.0
	var width := last.x - first.x + 3.0
	for dz in [-2.1, 2.1]:
		_box(c + Vector3(0, 0.02, dz), Vector3(width, 0.03, 0.12), YELLOW)
	for dx in [-width / 2.0, width / 2.0]:
		_box(c + Vector3(dx, 0.02, 0), Vector3(0.12, 0.03, 4.2), YELLOW)
	var label := _text("WAIT", Vector3(first.x - 1.0, 0.06, c.z + 0.6), 0.006, YELLOW, 120)
	label.rotation_degrees = Vector3(-90, 0, 0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _safety() -> void:
	for x in [area.position.x - 0.6, area.end.x + 0.6]:  # bollards at the front corners
		var at := Vector3(x, 0, area.end.y - 0.2)
		var post := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.16
		mesh.bottom_radius = 0.16
		mesh.height = 1.1
		post.mesh = mesh
		post.material_override = Models.material(YELLOW)
		post.position = at + Vector3(0, 0.55, 0)
		add_child(post)
		for band in [0.35, 0.75]:
			var ring := MeshInstance3D.new()
			var ring_mesh := CylinderMesh.new()
			ring_mesh.top_radius = 0.165
			ring_mesh.bottom_radius = 0.165
			ring_mesh.height = 0.14
			ring.mesh = ring_mesh
			ring.material_override = Models.material(Color.BLACK)
			ring.position = at + Vector3(0, band, 0)
			add_child(ring)


# ------------------------------------------------------------------ helpers


## A box standing on `at` (its bottom centre).
func _box(at: Vector3, size: Vector3, colour: Color) -> MeshInstance3D:
	return _mesh(at + Vector3(0, size.y / 2.0, 0), size, Models.material(colour))


func _mesh(centre: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = centre
	add_child(node)
	return node


func _text(text: String, at: Vector3, pixel: float, colour: Color, font_size: int) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = pixel
	label.modulate = colour
	label.outline_size = 0
	label.position = at
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	add_child(label)
	return label
