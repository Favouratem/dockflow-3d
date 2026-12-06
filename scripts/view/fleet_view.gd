class_name FleetView
extends Node
## Runs the Fleet (forklifts, batteries, charging station) and shows it: moves the forklift
## models, their battery tags and loads, the station's screens, and a small HUD.
##
## Controls, as in the 2D game: click a forklift to select it, then click the charging station
## (or press C) to pay and send it to charge. Esc clears the selection.

const PICK_PIXELS := 48.0
## Starting credits for the demo: its pallet trips are long and earn little until the
## simulation (and the 2D economy) is ported.
const DEMO_CREDITS := 100
const TAG_COLOURS := {"ok": Color8(140, 240, 150), "low": Color8(255, 200, 60), "empty": Color8(255, 90, 80)}

var fleet: Fleet
var terminal: TerminalView
var layout: TerminalLayout
var time_scale := 1.0
var selected := -1
var _ring: MeshInstance3D
var _hud: Label
var _news: Label
var _news_lines: Array[Dictionary] = []  ## {text, until}
var _refresh := 0.0


func setup(terminal_layout: TerminalLayout, terminal_view: TerminalView) -> void:
	layout = terminal_layout
	terminal = terminal_view
	fleet = Fleet.new(layout, terminal.forklifts.size())
	fleet.credits = DEMO_CREDITS
	for node in terminal.forklifts:  # tags keep one size on screen at every zoom
		var tag: Label3D = node.get_node("Tag")
		tag.fixed_size = true
		tag.pixel_size = 0.0011
	_make_ring()
	_make_hud()
	terminal.station.update(fleet)


func _process(delta: float) -> void:
	if fleet == null:
		return
	var dt := delta * time_scale
	var steps := maxi(1, ceili(dt / 0.1))  # small steps keep fast-forward exact
	for i in steps:
		fleet.step(dt / steps)
	for i in fleet.forklifts.size():
		_pose(fleet.forklifts[i], terminal.forklifts[i], dt)
	for text in fleet.notices:
		_news_lines.append({"text": text, "until": Time.get_ticks_msec() + 7000})
	fleet.notices.clear()
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = 0.2
		terminal.station.update(fleet)
		_update_hud()


func _pose(f: Fleet.Forklift, node: Node3D, dt: float) -> void:
	var spot := fleet.station_spot(f)
	var target: Vector3
	var yaw: float
	if f.state == Fleet.State.CHARGING and spot >= 0:
		target = terminal.station.spot_position(spot)
		yaw = terminal.station.spot_yaw(spot)
	else:
		target = Vector3(f.position.x, 0, f.position.y) * TerminalLayout.CELL_SIZE
		yaw = atan2(f.heading.x, f.heading.y)
	var gap := node.position.distance_to(target)
	if gap > 30.0:
		node.position = target
	else:
		node.position = node.position.move_toward(target, maxf(Fleet.SPEED_MPS * 1.3 * dt, gap * minf(1.0, 8.0 * dt)))
	node.rotation.y = lerp_angle(node.rotation.y, yaw, clampf(10.0 * dt, 0.0, 1.0))
	(node.get_node("Load") as Node3D).visible = f.carrying
	var tag: Label3D = node.get_node("Tag")
	var level := fleet.level(f)
	var status := "%d%%" % roundi(level * 100.0)
	if f.state == Fleet.State.DOWN:
		status = "BROKEN" if f.broken else "FLAT"
	elif f.state == Fleet.State.CHARGING:
		status += " +" if fleet.is_charging(f) else " wait"
	tag.text = "F%d %s" % [f.id + 1, status]
	tag.modulate = TAG_COLOURS.ok if level > 0.5 else (TAG_COLOURS.low if level > 0.2 else TAG_COLOURS.empty)
	if f.id == selected:
		_ring.position = node.position + Vector3(0, 0.05, 0)


# ------------------------------------------------------------------ input


func _unhandled_input(event: InputEvent) -> void:
	if fleet == null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var picked := _pick_forklift(event.position)
		if picked >= 0:
			_select(picked)
			get_viewport().set_input_as_handled()
		elif selected >= 0 and terminal.station.contains(_ground_point(event.position)):
			_send_selected()
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_C and selected >= 0:
			_send_selected()
		elif event.keycode == KEY_ESCAPE:
			_select(-1)


func _select(index: int) -> void:
	selected = index
	_ring.visible = index >= 0
	_update_hud()


func _send_selected() -> void:
	var f := fleet.forklifts[selected]
	var price := fleet.charge_price(f)
	if fleet.send_to_charger(f):
		_say("F%d sent to the charging station (%d cr)" % [f.id + 1, price])
	elif f.state == Fleet.State.TO_CHARGER or f.state == Fleet.State.CHARGING or f.charge_requested:
		_say("F%d is already going to charge" % (f.id + 1))
	else:
		_say("Not enough credits: a %s costs %d cr" % ["repair" if f.broken else "charge", price])
	_update_hud()


func _pick_forklift(screen: Vector2) -> int:
	var camera := get_viewport().get_camera_3d()
	var best := -1
	var best_d := PICK_PIXELS
	for i in terminal.forklifts.size():
		var p := terminal.forklifts[i].position + Vector3(0, 1.2, 0)
		if camera.is_position_behind(p):
			continue
		var d := camera.unproject_position(p).distance_to(screen)
		if d < best_d:
			best_d = d
			best = i
	return best


func _ground_point(screen: Vector2) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	if absf(dir.y) < 0.0001:
		return Vector3(INF, 0, INF)
	return from + dir * (-from.y / dir.y)


# ------------------------------------------------------------------ HUD


func _make_ring() -> void:
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 2.0
	torus.outer_radius = 2.4
	_ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color8(255, 220, 40)
	mat.emission_enabled = true
	mat.emission = Color8(255, 200, 20)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring.material_override = mat
	_ring.visible = false
	terminal.add_child(_ring)


func _make_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(12, 12)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.11, 0.82)
	style.set_content_margin_all(10)
	style.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	_hud = Label.new()
	_hud.add_theme_font_size_override("font_size", 15)
	panel.add_child(_hud)
	_news = Label.new()
	_news.add_theme_font_size_override("font_size", 15)
	_news.add_theme_color_override("font_color", Color8(255, 226, 120))
	_news.add_theme_color_override("font_outline_color", Color.BLACK)
	_news.add_theme_constant_override("outline_size", 5)
	_news.anchor_top = 1.0
	_news.anchor_bottom = 1.0
	_news.offset_left = 14
	_news.offset_top = -110
	_news.offset_bottom = -12
	_news.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	layer.add_child(_news)


func _update_hud() -> void:
	var lines := PackedStringArray(["Credits: %d" % fleet.credits])
	if selected >= 0:
		var f := fleet.forklifts[selected]
		lines.append("F%d selected   battery %d%%%s" % [f.id + 1, roundi(fleet.level(f) * 100.0), "   BROKEN" if f.broken else ""])
		lines.append("Click the charging station or press C: %s (%d cr)" % ["repair" if f.broken else "charge", fleet.charge_price(f)])
	else:
		lines.append("Click a forklift to select it")
	_hud.text = "\n".join(lines)
	var now := Time.get_ticks_msec()
	_news_lines = _news_lines.filter(func(n: Dictionary) -> bool: return n.until > now)
	var news := PackedStringArray()
	for n in _news_lines.slice(-4):
		news.append(n.text)
	_news.text = "\n".join(news)


func _say(text: String) -> void:
	_news_lines.append({"text": text, "until": Time.get_ticks_msec() + 5000})
