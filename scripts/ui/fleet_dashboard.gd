class_name FleetDashboard
extends Control
## The fleet dashboard (K): a full-screen fleet management page over the hall, in the style of a
## warehouse management system. The clock stops while it is open.
##  - the header: the logo, the day and the shift clock, the weather and an alerts pill;
##  - four KPI tiles: how much of the fleet can work, idle forklifts, the average battery and how
##    many things need attention;
##  - the fleet overview: one row per forklift with its status pill, battery and location. Click a
##    row (or Up / Down) to choose the forklift shown on the right;
##  - a live camera circling the chosen forklift, with Follow (G), Charge (C) and Break (B);
##  - battery status (a ring and three bands), the chosen forklift's operator, the alerts, and the
##    dock activity: pallets moved per shift hour and in the last hour.
## Hud shows it while SimView.fleet_open and refreshes it.

const NAVY := Color8(6, 16, 36)
const CARD := Color8(12, 28, 58)
const CARD_LIGHT := Color8(24, 50, 96)
const LINE := Color8(36, 64, 112)
const GREEN := Color8(60, 226, 140)
const BLUE := Color8(70, 160, 255)
const RED := Color8(255, 84, 96)
const YELLOW := Color8(255, 200, 70)
const LOGO := "res://assets/ui/logo.png"
const NAMES := ["James K.", "Amara O.", "Lena M.", "Tomas R.", "Priya S.", "Kofi A.", "Mia L.", "Jonas B."]
const SKINS := [Color8(198, 140, 100), Color8(120, 78, 52), Color8(232, 190, 160), Color8(160, 110, 74)]

var _view: SimView
var _clock: Label
var _alert_pill: PanelContainer
var _tiles := {}  ## key -> {value, sub}
var _battery_bar: ProgressBar
var _list: VBoxContainer
var _rows: Array[Dictionary] = []  ## per forklift: {panel, icon, name, task, pill, battery, bar, place}
var _viewport: SubViewport
var _camera: Camera3D
var _live_title: Label
var _live_place: PanelContainer
var _live_task: Label
var _live_message: Label
var _charge_button: Button
var _break_button: Button
var _orbit := 0.6
var _ring: Ring
var _bands: Array[Label] = []
var _portrait: Portrait
var _op_name: Label
var _op_pill: PanelContainer
var _op_shift: Label
var _op_break: Label
var _op_health: Label
var _alert_rows: Array[Dictionary] = []  ## {box, dot, text, when}
var _bars: Bars
var _moves: Label
var _counted: Simulation  ## the shift the dock activity was counted for
var _cursor := 0  ## its events already counted
var _times: Array[int] = []  ## when the pallets of the last hour moved


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var back := ColorRect.new()
	back.color = NAVY
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 9)
	margin.add_child(root)
	_build_header(root)
	_build_tiles(root)
	var middle := HBoxContainer.new()
	middle.add_theme_constant_override("separation", 10)
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(middle)
	_build_list(middle)
	_build_live(middle)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	bottom.custom_minimum_size.y = 158
	root.add_child(bottom)
	_build_battery(bottom)
	_build_operator(bottom)
	_build_alerts(bottom)
	_build_activity(bottom)
	visibility_changed.connect(func() -> void:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED)
	visible = false


# ------------------------------------------------------------------ building


func _build_header(root: VBoxContainer) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	root.add_child(head)
	var logo := TextureRect.new()
	if ResourceLoader.exists(LOGO):
		logo.texture = load(LOGO)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(66, 40)
	head.add_child(logo)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", -2)
	titles.add_child(UiTheme.label("Fleet dashboard", 22, UiTheme.TEXT, true))
	titles.add_child(UiTheme.label("Forklift fleet management  |  the clock stops while this is open", 12, UiTheme.TEXT_DIM))
	head.add_child(titles)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	_clock = UiTheme.label("", 15, Color8(190, 210, 240))
	_clock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_clock)
	_alert_pill = pill("", GREEN, 14)
	head.add_child(_alert_pill)
	var close := UiTheme.button("Close  K / Esc", _act.bind("close"), 15)
	_navy_button(close)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(close)


func _build_tiles(root: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	root.add_child(row)
	for t: Array in [["ready", "Fleet ready", GREEN], ["idle", "Idle forklifts", BLUE], ["battery", "Avg. battery", GREEN], ["attention", "Need attention", RED]]:
		var box := card(row, "", t[2], true)
		box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var inside := HBoxContainer.new()
		inside.add_theme_constant_override("separation", 10)
		box.add_child(inside)
		var texts := VBoxContainer.new()
		texts.add_theme_constant_override("separation", -2)
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inside.add_child(texts)
		var value := UiTheme.label("", 28, t[2], true)
		texts.add_child(value)
		texts.add_child(UiTheme.label(t[1], 14))
		var sub := UiTheme.label("", 11, UiTheme.TEXT_DIM)
		sub.clip_text = true
		texts.add_child(sub)
		var glyph := Glyph.new()
		glyph.kind = t[0]
		glyph.colour = t[2]
		glyph.custom_minimum_size = Vector2(46, 46)
		glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		inside.add_child(glyph)
		_tiles[t[0]] = {"value": value, "sub": sub}
		if t[0] == "battery":
			_battery_bar = bar(Vector2(0, 6), GREEN)
			box.add_child(_battery_bar)


func _build_list(middle: HBoxContainer) -> void:
	var box := card(middle, "")
	box.get_parent().custom_minimum_size.x = 600
	var head := HBoxContainer.new()
	box.add_child(head)
	var title := UiTheme.label("Fleet overview", 16, UiTheme.TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(UiTheme.label("click a row or Up / Down", 12, UiTheme.TEXT_DIM))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 3)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)


func _add_row(index: int) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _row_style(false))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	panel.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _view:
			Sounds.click()
			_view.fleet_focus = index
			refresh(_view))
	_list.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	var icon := ForkIcon.new()
	icon.custom_minimum_size = Vector2(34, 28)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", -3)
	names.custom_minimum_size.x = 156
	row.add_child(names)
	var name_label := UiTheme.label(FleetPanel.code(index), 15, UiTheme.TEXT, true)
	names.add_child(name_label)
	var task := _clipped(11, 156)
	names.add_child(task)
	var status := pill("", GREEN, 12)
	status.custom_minimum_size.x = 86
	row.add_child(status)
	var power := VBoxContainer.new()
	power.add_theme_constant_override("separation", 2)
	power.custom_minimum_size.x = 104
	power.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(power)
	var battery := UiTheme.label("", 12)
	power.add_child(battery)
	var level := bar(Vector2(100, 5), GREEN)
	power.add_child(level)
	var where := VBoxContainer.new()
	where.add_theme_constant_override("separation", -3)
	where.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(where)
	where.add_child(UiTheme.label("Location", 10, UiTheme.TEXT_DIM))
	var place := _clipped(12, 110)
	where.add_child(place)
	for c in [names, power, where]:
		_ignore_mouse(c)
	_rows.append({"panel": panel, "icon": icon, "name": name_label, "task": task, "pill": status, "battery": battery, "bar": level, "place": place})


func _build_live(middle: HBoxContainer) -> void:
	var box := card(middle, "")
	box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	box.add_child(head)
	_live_title = UiTheme.label("", 16, UiTheme.TEXT, true)
	_live_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_live_title)
	head.add_child(pill("LIVE", RED, 11))
	_live_place = pill("", BLUE, 12)
	head.add_child(_live_place)
	var frame := PanelContainer.new()
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color.BLACK
	frame_style.border_color = LINE
	frame_style.set_border_width_all(1)
	frame_style.set_corner_radius_all(6)
	frame_style.set_content_margin_all(1)
	frame.add_theme_stylebox_override("panel", frame_style)
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(frame)
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(holder)
	_viewport = SubViewport.new()  # no own world: it shows the hall the main camera shows
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	holder.add_child(_viewport)
	_camera = Camera3D.new()
	_camera.fov = 48.0
	_camera.current = true
	_viewport.add_child(_camera)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	box.add_child(foot)
	for b: Array in [["Follow  G", "follow"], ["Charge  C", "charge"], ["Break  B", "break"]]:
		var what: String = b[1]
		var button := UiTheme.button(b[0], _act.bind(what), 13)
		_navy_button(button)
		foot.add_child(button)
		if what == "charge":
			_charge_button = button
		elif what == "break":
			_break_button = button
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", -3)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(texts)
	_live_task = _clipped(13, 0)
	texts.add_child(_live_task)
	_live_message = _clipped(11, 0)
	_live_message.add_theme_color_override("font_color", UiTheme.HIGHLIGHT)
	texts.add_child(_live_message)


func _build_battery(bottom: HBoxContainer) -> void:
	var box := _bottom_card(bottom, "Battery status")
	var inside := HBoxContainer.new()
	inside.add_theme_constant_override("separation", 14)
	inside.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(inside)
	_ring = Ring.new()
	_ring.custom_minimum_size = Vector2(104, 104)
	_ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inside.add_child(_ring)
	var bands := VBoxContainer.new()
	bands.add_theme_constant_override("separation", 8)
	bands.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inside.add_child(bands)
	for b: Array in [["> 80%", GREEN], ["50 - 80%", YELLOW], ["< 50%", RED]]:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		bands.add_child(line)
		var dot := Dot.new()
		dot.colour = b[1]
		dot.custom_minimum_size = Vector2(10, 10)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(dot)
		line.add_child(UiTheme.label(b[0], 13, UiTheme.TEXT_DIM))
		var count := UiTheme.label("", 14, UiTheme.TEXT, true)
		line.add_child(count)
		_bands.append(count)


func _build_operator(bottom: HBoxContainer) -> void:
	var box := _bottom_card(bottom, "Operator status")
	var inside := HBoxContainer.new()
	inside.add_theme_constant_override("separation", 12)
	box.add_child(inside)
	_portrait = Portrait.new()
	_portrait.custom_minimum_size = Vector2(72, 86)
	inside.add_child(_portrait)
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 3)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inside.add_child(texts)
	_op_name = UiTheme.label("", 14, UiTheme.TEXT, true)
	texts.add_child(_op_name)
	var status := HBoxContainer.new()
	status.add_theme_constant_override("separation", 6)
	texts.add_child(status)
	status.add_child(UiTheme.label("Status:", 12, UiTheme.TEXT_DIM))
	_op_pill = pill("", GREEN, 11)
	status.add_child(_op_pill)
	_op_shift = _clipped(12, 0)
	texts.add_child(_op_shift)
	_op_break = _clipped(12, 0)
	texts.add_child(_op_break)
	_op_health = _clipped(12, 0)
	texts.add_child(_op_health)


func _build_alerts(bottom: HBoxContainer) -> void:
	var box := _bottom_card(bottom, "Maintenance alerts")
	box.add_theme_constant_override("separation", 3)
	for i in 5:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 7)
		box.add_child(line)
		var dot := Dot.new()
		dot.custom_minimum_size = Vector2(8, 8)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(dot)
		var text := _clipped(12, 0)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(text)
		var when := UiTheme.label("", 11, UiTheme.TEXT_DIM)
		line.add_child(when)
		_alert_rows.append({"box": line, "dot": dot, "text": text, "when": when})


func _build_activity(bottom: HBoxContainer) -> void:
	var box := _bottom_card(bottom, "Dock activity")
	var inside := HBoxContainer.new()
	inside.add_theme_constant_override("separation", 10)
	inside.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(inside)
	_bars = Bars.new()
	_bars.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bars.custom_minimum_size = Vector2(130, 90)
	inside.add_child(_bars)
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", -2)
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inside.add_child(texts)
	_moves = UiTheme.label("", 30, BLUE, true)
	texts.add_child(_moves)
	texts.add_child(UiTheme.label("Movements / hr", 13))
	texts.add_child(UiTheme.label("pallets in + out", 10, UiTheme.TEXT_DIM))


# ------------------------------------------------------------------ refresh


func refresh(view: SimView) -> void:
	_view = view
	var sim := view.sim
	if sim == null:
		return
	var n := sim.forklifts.size()
	view.fleet_focus = clampi(view.fleet_focus, 0, maxi(n - 1, 0))
	var focus := view.fleet_focus
	var cfg := sim.config
	var events := cfg.events_enabled
	# The header.
	var day: String = view.options.get("day_title", SimView.DIFFICULTY_TITLES.get(view.difficulty, ""))
	var sky := ""
	if events:
		sky = "   |   %s%s" % [Simulation.WEATHER_NAMES[sim.weather].capitalize(), ", dark" if sim.is_dark() else ""]
	_clock.text = "%s   |   %s%s" % [day, UiTheme.clock(sim.now, cfg.start_hour), sky]
	var found := FleetPanel.alerts(sim)
	var worst := GREEN
	if not found.is_empty():
		worst = RED if found[0].colour == FleetPanel.BAD else YELLOW
	paint_pill(_alert_pill, "Alerts  %d" % found.size() if not found.is_empty() else "All clear", worst)
	# The tiles and the battery bands.
	var working := 0
	var idle := 0
	var total := 0.0
	var bands := [0, 0, 0]
	for f in sim.forklifts:
		working += 1 if FleetPanel.can_work(f) else 0
		idle += 1 if f.state == Forklift.State.IDLE and not f.injured else 0
		var level := sim.level(f)
		total += level
		bands[0 if level > 0.8 else (1 if level >= 0.5 else 2)] += 1
	var average := total / maxf(n, 1)
	_tile("ready", "%d%%" % roundi(100.0 * working / maxf(n, 1)), "%d of %d forklifts can work" % [working, n])
	_tile("idle", str(idle), "waiting for a pallet" if idle > 0 else "all busy")
	_tile("battery", "%d%%" % roundi(average * 100.0) if events else "Off", "across the fleet" if events else "no batteries this shift")
	_battery_bar.value = average * 100.0
	_tile("attention", str(found.size()), (found[0].text if not found.is_empty() else "nothing to do"))
	_ring.value = average if events else 1.0
	_ring.colour = GREEN if average > 0.5 else (YELLOW if average > 0.2 else RED)
	_ring.queue_redraw()
	for i in 3:
		_bands[i].text = str(bands[i])
	# The fleet list.
	while _rows.size() < n:
		_add_row(_rows.size())
	for i in _rows.size():
		_rows[i].panel.visible = i < n
	for i in n:
		_refresh_row(sim, i, i == focus)
	if n == 0:
		return
	var f := sim.forklifts[focus]
	# The live view.
	var status: Array = FleetPanel.status(sim, f)
	_live_title.text = "%s  -  %s" % [FleetPanel.code(focus), status[0]]
	paint_pill(_live_place, FleetPanel.location(sim, f), BLUE)
	var task: Array = FleetPanel.task_text(sim, f)
	_live_task.text = task[0]
	_live_task.add_theme_color_override("font_color", task[1])
	_live_message.text = view.message
	var watching := view.replay.is_empty()
	_charge_button.disabled = not (watching and events)
	_break_button.disabled = not (watching and cfg.breaks_enabled)
	# The operator.
	_portrait.skin = SKINS[focus % SKINS.size()]
	_portrait.hurt = f.injured
	_portrait.queue_redraw()
	_op_name.text = "Operator: %s" % operator_name(focus)
	var driver: Array = FleetPanel.driver_text(sim, f)
	var mood := "On shift"
	var mood_colour := GREEN
	if f.injured:
		mood = "Injured"
		mood_colour = RED
	elif f.state == Forklift.State.ON_BREAK:
		mood = "On break"
		mood_colour = FleetPanel.BREAK
	elif cfg.breaks_enabled and sim.is_tired(f):
		mood = "Tired"
		mood_colour = YELLOW
	elif f.state == Forklift.State.IDLE:
		mood = "Idle"
		mood_colour = YELLOW
	paint_pill(_op_pill, mood, mood_colour)
	_op_shift.text = "Shift: %s" % shift_name(cfg.start_hour, cfg.shift_seconds)
	_op_break.text = driver[0]
	_op_break.add_theme_color_override("font_color", driver[1])
	var health: Array = FleetPanel.health_text(sim, f)
	_op_health.text = "Health: %s" % health[0]
	_op_health.add_theme_color_override("font_color", health[1])
	# The alerts.
	for i in _alert_rows.size():
		var line: Dictionary = _alert_rows[i]
		var shown := i < found.size() or (i == 0 and found.is_empty())
		line.box.visible = shown
		if not shown:
			continue
		var a: Dictionary = found[i] if i < found.size() else {"text": "All forklifts running", "when": "", "colour": GREEN}
		line.text.text = a.text
		line.when.text = a.when
		line.dot.colour = a.colour
		line.dot.queue_redraw()
	# Dock activity.
	_count_moves(sim)
	_moves.text = str(_times.size())


func _refresh_row(sim: Simulation, i: int, chosen: bool) -> void:
	var f := sim.forklifts[i]
	var row: Dictionary = _rows[i]
	var status: Array = FleetPanel.status(sim, f)
	row.panel.add_theme_stylebox_override("panel", _row_style(chosen))
	row.icon.colour = status[1]
	row.icon.queue_redraw()
	row.name.add_theme_color_override("font_color", UiTheme.ACCENT if chosen else UiTheme.TEXT)
	var task: Array = FleetPanel.task_text(sim, f)
	row.task.text = task[0]
	paint_pill(row.pill, status[0], status[1])
	var level := sim.level(f)
	var events := sim.config.events_enabled
	row.battery.text = "Battery: %d%%" % roundi(level * 100.0) if events else "Battery: -"
	row.bar.value = level * 100.0
	row.bar.visible = events
	_fill(row.bar, GREEN if level > 0.5 else (YELLOW if level > 0.2 else RED))
	row.place.text = FleetPanel.location(sim, f)


func _act(what: String) -> void:
	if _view == null:
		return
	if what == "close":
		_view.close_fleet()
	else:
		_view.fleet_action(what, _view.fleet_focus)


func _tile(key: String, value: String, sub: String) -> void:
	_tiles[key].value.text = value
	_tiles[key].sub.text = sub


## Counts the pallets unloaded and loaded per shift hour, and in the last hour.
func _count_moves(sim: Simulation) -> void:
	var hours := maxi(1, ceili(sim.config.shift_seconds / 3600.0))
	if sim != _counted or _cursor > sim.events.size():
		_counted = sim
		_cursor = 0
		_times.clear()
		_bars.values = []
		_bars.values.resize(hours)
		_bars.values.fill(0)
	while _cursor < sim.events.size():
		var e: Dictionary = sim.events[_cursor]
		_cursor += 1
		if e.event == "LOADED" or e.event == "PALLET_UNLOADED":
			var t := int(e.sim_time_s)
			_bars.values[clampi(t / 3600, 0, hours - 1)] += 1
			_times.append(t)
	while not _times.is_empty() and _times[0] < sim.now - 3600:
		_times.pop_front()
	_bars.current = clampi(sim.now / 3600, 0, hours - 1)
	_bars.start_hour = sim.config.start_hour
	_bars.queue_redraw()


func _process(delta: float) -> void:
	if not visible or _view == null or _view.terminal == null:
		return
	var nodes := _view.terminal.forklifts
	if nodes.is_empty():
		return
	var node: Node3D = nodes[clampi(_view.fleet_focus, 0, nodes.size() - 1)]
	if not is_instance_valid(node):
		return
	_orbit += delta * 0.25
	var target := node.global_position + Vector3(0, 0.8, 0)
	_camera.position = target + Vector3(cos(_orbit) * 6.5, 7.5, sin(_orbit) * 6.5)
	_camera.look_at(target)


# ------------------------------------------------------------------ helpers


static func operator_name(index: int) -> String:
	return NAMES[index % NAMES.size()]


## "Day shift 06:00 - 14:00", or the late shift's hours.
static func shift_name(start_hour: int, shift_seconds: int) -> String:
	var title := "Day shift" if start_hour < 12 else "Late shift"
	return "%s %s - %s" % [title, UiTheme.clock(0, start_hour), UiTheme.clock(shift_seconds, start_hour)]


## A rounded card with a border (glowing for the KPI tiles); returns its content box.
static func card(parent: Control, title: String, border := LINE, glow := false) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = CARD
	style.border_color = border
	style.set_border_width_all(2 if glow else 1)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(11)
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	if glow:
		style.shadow_color = Color(border, 0.3)
		style.shadow_size = 7
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	if title != "":
		box.add_child(UiTheme.label(title, 15, UiTheme.TEXT, true))
	return box


static func pill(text: String, colour: Color, size := 12) -> PanelContainer:
	var p := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 9
	style.content_margin_right = 9
	style.content_margin_top = 1
	style.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", style)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UiTheme.label(text, size, colour)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	paint_pill(p, text, colour)
	return p


static func paint_pill(p: PanelContainer, text: String, colour: Color) -> void:
	var l: Label = p.get_child(0)
	l.text = text
	l.add_theme_color_override("font_color", colour.lightened(0.15))
	var style: StyleBoxFlat = p.get_theme_stylebox("panel")
	style.bg_color = Color(colour, 0.16)
	style.border_color = Color(colour, 0.85)


static func bar(min_size: Vector2, colour: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = min_size
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color8(28, 44, 76)
	back.set_corner_radius_all(3)
	b.add_theme_stylebox_override("background", back)
	_fill(b, colour)
	return b


static func _fill(b: ProgressBar, colour: Color) -> void:
	var fill := StyleBoxFlat.new()
	fill.bg_color = colour
	fill.set_corner_radius_all(3)
	b.add_theme_stylebox_override("fill", fill)


static func _row_style(chosen: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(CARD_LIGHT, 0.95) if chosen else Color(Color8(18, 38, 74), 0.7)
	style.border_color = BLUE if chosen else Color(LINE, 0.0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	return style


static func _navy_button(b: Button) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = {"normal": CARD_LIGHT, "hover": CARD_LIGHT.lightened(0.15), "pressed": BLUE.darkened(0.3), "disabled": CARD}[state]
		style.border_color = Color(BLUE, 0.6 if state != "disabled" else 0.15)
		style.set_border_width_all(1)
		style.set_corner_radius_all(7)
		style.content_margin_left = 10
		style.content_margin_right = 10
		style.content_margin_top = 3
		style.content_margin_bottom = 4
		b.add_theme_stylebox_override(state, style)


func _bottom_card(bottom: HBoxContainer, title: String) -> VBoxContainer:
	var box := card(bottom, title)
	box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.get_parent().custom_minimum_size.x = 0
	return box


func _clipped(size: int, width: float) -> Label:
	var l := UiTheme.label("", size, UiTheme.TEXT_DIM)
	l.custom_minimum_size.x = width
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l


func _ignore_mouse(node: Node) -> void:
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_mouse(child)


## Draws a small side-on forklift in rect: the body, the driver's guard, the mast and the forks.
static func draw_forklift(item: CanvasItem, rect: Rect2, colour: Color) -> void:
	var p := func(x: float, y: float) -> Vector2: return rect.position + Vector2(x * rect.size.x, y * rect.size.y)
	var w := maxf(1.5, rect.size.y * 0.07)
	item.draw_rect(Rect2(p.call(0.08, 0.42), rect.size * Vector2(0.58, 0.36)), colour)
	item.draw_polyline(PackedVector2Array([p.call(0.2, 0.44), p.call(0.24, 0.08), p.call(0.56, 0.08), p.call(0.6, 0.44)]), colour, w, true)
	item.draw_line(p.call(0.74, 0.02), p.call(0.74, 0.92), colour, w * 1.3, true)
	item.draw_line(p.call(0.74, 0.9), p.call(1.0, 0.9), colour, w, true)
	var wheel := rect.size.y * 0.13
	for x in [0.22, 0.54]:
		item.draw_circle(p.call(x, 0.84), wheel, Color8(10, 16, 30))
		item.draw_arc(p.call(x, 0.84), wheel, 0, TAU, 16, colour, w * 0.8, true)


# ------------------------------------------------------------------ drawn parts


class ForkIcon extends Control:
	var colour := Color.WHITE

	func _draw() -> void:
		FleetDashboard.draw_forklift(self, Rect2(Vector2.ZERO, size), colour)


class Dot extends Control:
	var colour := Color.WHITE

	func _draw() -> void:
		draw_circle(size / 2.0, minf(size.x, size.y) / 2.0, colour)


## The KPI tiles' icons in a neon ring.
class Glyph extends Control:
	var kind := ""
	var colour := Color.WHITE

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0 - 2.0
		draw_circle(c, r, Color(colour, 0.12))
		draw_arc(c, r, 0, TAU, 40, colour, 2.0, true)
		match kind:
			"ready":
				draw_polyline(PackedVector2Array([c + Vector2(-r * 0.42, 0), c + Vector2(-r * 0.1, r * 0.32), c + Vector2(r * 0.45, -r * 0.35)]), colour, 3.0, true)
			"idle":
				FleetDashboard.draw_forklift(self, Rect2(c - Vector2(r * 0.6, r * 0.5), Vector2(r * 1.2, r)), colour)
			"battery":
				var body := Rect2(c - Vector2(r * 0.55, r * 0.3), Vector2(r * 1.0, r * 0.6))
				draw_rect(body, colour, false, 2.0)
				draw_rect(Rect2(body.end.x, c.y - r * 0.13, r * 0.12, r * 0.26), colour)
				draw_rect(Rect2(body.position + Vector2(3, 3), Vector2((body.size.x - 6) * 0.7, body.size.y - 6)), colour)
			"attention":
				draw_line(c + Vector2(0, -r * 0.5), c + Vector2(0, r * 0.15), colour, 3.5, true)
				draw_circle(c + Vector2(0, r * 0.45), 2.4, colour)


## The average battery as a ring with the percentage inside.
class Ring extends Control:
	var value := 1.0
	var colour := Color.GREEN

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0 - 7.0
		draw_arc(c, r, 0, TAU, 64, FleetDashboard.LINE, 10.0, true)
		if value > 0.0:
			draw_arc(c, r, -PI / 2.0, -PI / 2.0 + TAU * clampf(value, 0.0, 1.0), 64, colour, 10.0, true)
		var font := get_theme_default_font()
		draw_string(font, Vector2(0, c.y + 4), "%d%%" % roundi(value * 100.0), HORIZONTAL_ALIGNMENT_CENTER, size.x, 22, UiTheme.TEXT)
		draw_string(font, Vector2(0, c.y + 20), "average", HORIZONTAL_ALIGNMENT_CENTER, size.x, 11, UiTheme.TEXT_DIM)


## The operator: a drawn head and shoulders in a hi-vis vest and a yellow hard hat.
class Portrait extends Control:
	var skin := Color8(198, 140, 100)
	var hurt := false

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var frame := StyleBoxFlat.new()
		frame.bg_color = FleetDashboard.CARD_LIGHT
		frame.set_corner_radius_all(10)
		frame.border_color = FleetDashboard.RED if hurt else FleetDashboard.LINE
		frame.set_border_width_all(2 if hurt else 1)
		draw_style_box(frame, Rect2(Vector2.ZERO, size))
		var cx := w / 2.0
		# Shoulders in an orange vest with a reflective stripe.
		var shoulders := PackedVector2Array()
		for i in 21:
			var a := PI + PI * i / 20.0
			shoulders.append(Vector2(cx + cos(a) * w * 0.4, h * 0.98 + sin(a) * h * 0.3))
		draw_colored_polygon(shoulders, Color8(255, 132, 36))
		draw_line(Vector2(cx - w * 0.3, h * 0.86), Vector2(cx + w * 0.3, h * 0.86), Color8(230, 236, 240), 3.0)
		draw_circle(Vector2(cx, h * 0.7), w * 0.07, skin)  # the neck
		draw_circle(Vector2(cx, h * 0.48), w * 0.2, skin)
		# The hard hat: a dome and a brim.
		var dome := PackedVector2Array()
		for i in 17:
			var a := PI + PI * i / 16.0
			dome.append(Vector2(cx + cos(a) * w * 0.22, h * 0.42 + sin(a) * w * 0.19))
		draw_colored_polygon(dome, Color8(255, 204, 40))
		draw_rect(Rect2(cx - w * 0.28, h * 0.4, w * 0.56, h * 0.045), Color8(240, 180, 20))
		for x in [-0.08, 0.08]:
			draw_circle(Vector2(cx + w * x, h * 0.5), 1.8, Color8(30, 30, 40))  # the eyes
		if hurt:
			draw_rect(Rect2(cx - w * 0.06, h * 0.12, w * 0.12, h * 0.04), Color.WHITE)
			draw_rect(Rect2(w * 0.72, h * 0.06, w * 0.2, w * 0.2), FleetDashboard.RED)
			draw_rect(Rect2(w * 0.8, h * 0.08, w * 0.04, w * 0.16), Color.WHITE)
			draw_rect(Rect2(w * 0.74, h * 0.06 + w * 0.08, w * 0.16, w * 0.04), Color.WHITE)


## Pallets moved per shift hour; the hour now in green.
class Bars extends Control:
	var values: Array[int] = []
	var current := -1
	var start_hour := 6

	func _draw() -> void:
		if values.is_empty():
			return
		var font := get_theme_default_font()
		var bottom := size.y - 14.0
		var top := 4.0
		var most := 1
		for v in values:
			most = maxi(most, v)
		var gap := 4.0
		var w := (size.x - gap * (values.size() - 1)) / values.size()
		for g in 3:
			var y := top + (bottom - top) * g / 2.0
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(FleetDashboard.LINE, 0.5), 1.0)
		for i in values.size():
			var x := i * (w + gap)
			var hgt := (bottom - top) * values[i] / most
			var colour := FleetDashboard.GREEN if i == current else (FleetDashboard.BLUE if i < current else Color(FleetDashboard.LINE, 0.8))
			if hgt > 0.0:
				draw_rect(Rect2(x, bottom - hgt, w, hgt), colour)
			if values.size() <= 10 or i % 2 == 0:
				draw_string(font, Vector2(x - 4, size.y - 1), "%02d" % ((start_hour + i) % 24), HORIZONTAL_ALIGNMENT_CENTER, w + 8, 10, UiTheme.TEXT_DIM)
