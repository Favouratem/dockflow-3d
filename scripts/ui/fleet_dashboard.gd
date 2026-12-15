class_name FleetDashboard
extends Control
## The fleet dashboard (K), set as the front page of an old illustrated newspaper, "The DockFlow
## Gazette". The clock stops while it is open.
##  - the masthead with its two ears (the edition, the weather) and the dateline: the day, the
##    shift clock, the fleet's size and the alerts;
##  - left column: the fleet at a glance (ready, idle, average battery, needing attention), the
##    battery report (a ring and three bands), the dock activity (pallets moved per hour) and the
##    day's tally (pallets on time and missed, spoiled and stolen, score and credits);
##  - the illustration: a live camera circling the chosen forklift, printed as a hand-tinted
##    engraving (shaders/newsprint.gdshader), with its caption and Follow (G), Charge (C), Break (B);
##  - right column: the operator of the chosen forklift and the notices (alerts, worst first);
##  - the fleet register across the bottom: per forklift its status, location, battery, the pallets
##    it has loaded by kind (plain, priority, chilled), breaks taken, times its driver was hurt and
##    times it was stuck at a closed exit door with a pallet for that door, with the fleet's totals.
##    Click a row (or Up / Down) to choose the forklift in the illustration.
## Hud shows it while SimView.fleet_open and refreshes it.

const PAPER := Color8(238, 227, 200)
const PAPER_DARK := Color8(214, 198, 160)
const INK := Color8(30, 25, 20)
const INK_DIM := Color8(112, 96, 76)
const RED_INK := Color8(168, 34, 28)
const BLUE_INK := Color8(38, 66, 120)
const WASH := Color(Color8(168, 34, 28), 0.10)  ## the chosen row
## The navy of the fleet strip along the bottom (FleetPanel), which keeps the game's look.
const NAVY := Color8(6, 16, 36)
const BLUE := Color8(70, 160, 255)
const NAMES := ["James K.", "Amara O.", "Lena M.", "Tomas R.", "Priya S.", "Kofi A.", "Mia L.", "Jonas B."]
const SKINS := [Color8(196, 146, 110), Color8(126, 86, 60), Color8(226, 188, 158), Color8(160, 114, 80)]
const NEWSPRINT := "res://shaders/newsprint.gdshader"
## The register's columns: [title, width]; the operator takes the rest.
const COLUMNS := [["No.", 70], ["Status", 76], ["Location", 150], ["Battery", 58], ["Plain", 46], ["Priority", 58],
	["Chilled", 54], ["Total", 46], ["Breaks", 50], ["Hurt", 40], ["Door stops", 74], ["Operator", 0]]

static var _fonts := {}

var _view: SimView
var _ear_left: Label
var _ear_right: Label
var _dateline: Array[Label] = []  ## left, middle, right
var _glance := {}  ## key -> {value, caption}
var _ring: Ring
var _bands: Array[Label] = []
var _bars: Bars
var _moves: Label
var _tally: Array[Label] = []
var _viewport: SubViewport
var _camera: Camera3D
var _headline: Label
var _subhead: Label
var _message: Label
var _charge_button: Button
var _break_button: Button
var _orbit := 0.6
var _portrait: Portrait
var _op_name: Label
var _op_lines: Array[Label] = []
var _notices: Array[Label] = []
var _register: VBoxContainer
var _rows: Array[Dictionary] = []  ## per forklift: {panel, cells: Array[Label]}
var _totals: Array[Label] = []
var _counted: Simulation  ## the shift the dock activity was counted for
var _cursor := 0  ## its events already counted
var _times: Array[int] = []  ## when the pallets of the last hour moved


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var sheet := Sheet.new()
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sheet)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 4)
	margin.add_child(page)
	_build_masthead(page)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 0)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(body)
	_build_left(body)
	body.add_child(_column_rule())
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 4)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 0)
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(top)
	_build_illustration(top)
	top.add_child(_column_rule())
	_build_operator(top)
	right.add_child(_double_rule())
	_build_register(right)
	visibility_changed.connect(func() -> void:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED)
	visible = false


# ------------------------------------------------------------------ building


func _build_masthead(page: VBoxContainer) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	page.add_child(head)
	var left := _ear(head)
	_ear_left = left
	var title := text("The DockFlow Gazette", 52, INK, "mast")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_ear_right = _ear(head)
	var close := _ink_button("Close  K / Esc", _act.bind("close"))
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(close)
	var sub := text("SUPPLEMENT ILLUSTRATED  -  THE FORKLIFT FLEET  -  THE CLOCK STOPS WHILE YOU READ", 11, INK_DIM, "serif_bold")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(sub)
	page.add_child(_double_rule())
	var dateline := HBoxContainer.new()
	page.add_child(dateline)
	for i in 3:
		var l := text("", 13, INK, "serif_bold" if i == 1 else "serif")
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.horizontal_alignment = [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_RIGHT][i]
		dateline.add_child(l)
		_dateline.append(l)
	page.add_child(_double_rule())


## A boxed "ear" beside the masthead.
func _ear(parent: Control) -> Label:
	var box := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = INK
	style.set_border_width_all(1)
	style.set_content_margin_all(5)
	box.add_theme_stylebox_override("panel", style)
	box.custom_minimum_size = Vector2(150, 0)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(box)
	var l := text("", 11, INK, "serif")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(l)
	return l


func _build_left(body: HBoxContainer) -> void:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 270
	col.add_theme_constant_override("separation", 3)
	body.add_child(col)
	col.add_child(_headline_label("The Fleet at a Glance"))
	for g: Array in [["ready", "of the fleet ready to work"], ["idle", "forklifts idle, awaiting a pallet"],
			["battery", "average charge of the batteries"], ["attention", "matters needing the manager"]]:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		col.add_child(line)
		var value := text("", 26, INK, "serif_bold")
		value.custom_minimum_size.x = 74
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(value)
		var caption := text(g[1], 12, INK_DIM, "italic")
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(caption)
		_glance[g[0]] = {"value": value, "caption": caption}
	col.add_child(_rule())
	col.add_child(_headline_label("The Battery Report"))
	var battery := HBoxContainer.new()
	battery.add_theme_constant_override("separation", 12)
	col.add_child(battery)
	_ring = Ring.new()
	_ring.custom_minimum_size = Vector2(92, 92)
	battery.add_child(_ring)
	var bands := VBoxContainer.new()
	bands.add_theme_constant_override("separation", 4)
	bands.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	battery.add_child(bands)
	for b: String in ["above 80 per cent", "50 to 80 per cent", "below 50 per cent"]:
		var l := text("", 13, INK, "serif")
		bands.add_child(l)
		_bands.append(l)
		l.set_meta("band", b)
	col.add_child(_rule())
	col.add_child(_headline_label("Dock Activity"))
	var activity := HBoxContainer.new()
	activity.add_theme_constant_override("separation", 10)
	activity.custom_minimum_size.y = 84
	col.add_child(activity)
	_bars = Bars.new()
	_bars.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bars.custom_minimum_size = Vector2(150, 70)
	activity.add_child(_bars)
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", -4)
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	activity.add_child(texts)
	_moves = text("", 30, INK, "serif_bold")
	_moves.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	texts.add_child(_moves)
	var per := text("pallets in\nthe last hour", 11, INK_DIM, "italic")
	per.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	texts.add_child(per)
	col.add_child(_rule())
	col.add_child(_headline_label("The Day's Tally"))
	for i in 4:
		var l := text("", 13, INK, "serif")
		col.add_child(l)
		_tally.append(l)


func _build_illustration(top: HBoxContainer) -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(col)
	var frame := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PAPER_DARK
	style.border_color = INK
	style.set_border_width_all(2)
	style.set_content_margin_all(3)
	frame.add_theme_stylebox_override("panel", style)
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(frame)
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(NEWSPRINT):
		var print_material := ShaderMaterial.new()
		print_material.shader = load(NEWSPRINT)
		holder.material = print_material
	frame.add_child(holder)
	_viewport = SubViewport.new()  # no own world: it shows the hall the main camera shows
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	holder.add_child(_viewport)
	_camera = Camera3D.new()
	_camera.fov = 48.0
	_camera.current = true
	_viewport.add_child(_camera)
	_headline = text("", 17, INK, "serif_bold")
	_headline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_headline.clip_text = true
	col.add_child(_headline)
	_subhead = text("", 13, INK, "italic")
	_subhead.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subhead.clip_text = true
	_subhead.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(_subhead)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(foot)
	for b: Array in [["Follow  G", "follow"], ["Charge  C", "charge"], ["Break  B", "break"]]:
		var what: String = b[1]
		var button := _ink_button(b[0], _act.bind(what))
		foot.add_child(button)
		if what == "charge":
			_charge_button = button
		elif what == "break":
			_break_button = button
	_message = text("", 11, RED_INK, "italic")
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.clip_text = true
	_message.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(_message)


func _build_operator(top: HBoxContainer) -> void:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 286
	col.add_theme_constant_override("separation", 3)
	top.add_child(col)
	col.add_child(_headline_label("The Operator"))
	var who := HBoxContainer.new()
	who.add_theme_constant_override("separation", 10)
	col.add_child(who)
	_portrait = Portrait.new()
	_portrait.custom_minimum_size = Vector2(70, 84)
	who.add_child(_portrait)
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_child(texts)
	_op_name = text("", 16, INK, "serif_bold")
	texts.add_child(_op_name)
	for i in 4:
		var l := text("", 12, INK, "italic" if i == 0 else "serif")
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		texts.add_child(l)
		_op_lines.append(l)
	col.add_child(_rule())
	col.add_child(_headline_label("Notices"))
	for i in 6:
		var l := text("", 12, INK, "serif")
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		col.add_child(l)
		_notices.append(l)


func _build_register(right: VBoxContainer) -> void:
	var title := HBoxContainer.new()
	right.add_child(title)
	var head := _headline_label("The Fleet Register")
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(head)
	title.add_child(text("pallets loaded this shift, by kind  -  click a row or Up / Down", 11, INK_DIM, "italic"))
	right.add_child(_register_line(-1))
	right.add_child(_rule())
	_register = VBoxContainer.new()
	_register.add_theme_constant_override("separation", 0)
	right.add_child(_register)
	right.add_child(_rule())
	var totals := _register_line(-2)
	right.add_child(totals)


## A register line: -1 the column titles, -2 the fleet's totals, else forklift index.
func _register_line(index: int) -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cells: Array[Label] = []
	for c: Array in COLUMNS:
		var style := "serif_bold" if index == -1 or index == -2 else "serif"
		var l := text(c[0] if index == -1 else "", 11 if index == -1 else 13, INK_DIM if index == -1 else INK, style)
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if c[1] > 0:
			l.custom_minimum_size.x = c[1]
		else:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if c[0] in ["Battery", "Plain", "Priority", "Chilled", "Total", "Breaks", "Hurt", "Door stops"]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(l)
		cells.append(l)
	if index == -2:
		_totals = cells
	return line


func _add_row(index: int) -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	panel.add_theme_stylebox_override("panel", _row_style(false))
	panel.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _view:
			Sounds.click()
			_view.fleet_focus = index
			refresh(_view))
	_register.add_child(panel)
	var line := _register_line(index)
	panel.add_child(line)
	var cells: Array[Label] = []
	for child in line.get_children():
		cells.append(child as Label)
	_rows.append({"panel": panel, "cells": cells})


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
	var found := FleetPanel.alerts(sim)
	# The masthead and the dateline.
	var day: String = view.options.get("day_title", view.shift_title() + ("" if view.options.has("custom") or view.options.get("test", false) else " shift"))
	_ear_left.text = "FLEET EDITION\n%s" % shift_name(cfg.start_hour, cfg.shift_seconds)
	var sky := "Fair weather"
	if events:
		sky = Simulation.WEATHER_NAMES[sim.weather].capitalize() + (", after dark" if sim.is_dark() else "")
	_ear_right.text = "THE WEATHER\n%s" % sky
	_dateline[0].text = "Vol. I  -  No. %d" % (int(view.options.get("day", 0)) + 1)
	_dateline[1].text = ("%s  -  %s" % [day, UiTheme.clock(sim.now, cfg.start_hour)]).to_upper()
	_dateline[2].text = "Fleet of %d  -  %s" % [n, "%d notices" % found.size() if not found.is_empty() else "all quiet"]
	_dateline[2].add_theme_color_override("font_color", RED_INK if not found.is_empty() else INK)
	# The fleet at a glance.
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
	_glance_line("ready", "%d%%" % roundi(100.0 * working / maxf(n, 1)), "of the fleet ready to work (%d of %d)" % [working, n], working < n)
	_glance_line("idle", str(idle), "forklifts idle, awaiting a pallet" if idle != 1 else "forklift idle, awaiting a pallet", false)
	_glance_line("battery", "%d%%" % roundi(average * 100.0) if events else "-", "average charge of the batteries" if events else "no batteries this shift", events and average < 0.3)
	_glance_line("attention", str(found.size()), "matters needing the manager" if found.size() != 1 else "matter needing the manager", not found.is_empty())
	_ring.value = average if events else 1.0
	_ring.alarm = events and average < 0.3
	_ring.queue_redraw()
	for i in 3:
		_bands[i].text = "%d  %s" % [bands[i], _bands[i].get_meta("band")]
		_bands[i].add_theme_color_override("font_color", RED_INK if i == 2 and bands[2] > 0 else INK)
	# The register.
	while _rows.size() < n:
		_add_row(_rows.size())
	var sums := [0, 0, 0, 0, 0, 0, 0]
	for i in _rows.size():
		_rows[i].panel.visible = i < n
	for i in n:
		var f := sim.forklifts[i]
		var row: Dictionary = _rows[i]
		row.panel.add_theme_stylebox_override("panel", _row_style(i == focus))
		var status: Array = FleetPanel.status(sim, f)
		var counts := [f.moved_normal, f.moved_priority, f.moved_cold, FleetPanel.moved(f), f.breaks_taken, f.injuries, f.door_stops]
		var values := [FleetPanel.code(i), status[0], FleetPanel.location(sim, f), "%d%%" % roundi(sim.level(f) * 100.0) if events else "-"]
		for c in counts.size():
			values.append(str(counts[c]))
			sums[c] += counts[c]
		values.append(operator_name(i))
		var cells: Array[Label] = row.cells
		for c in cells.size():
			cells[c].text = values[c]
			var colour := INK
			if c == 1:
				colour = ink_for(status[1])
			elif c == 3 and events and sim.level(f) < 0.2:
				colour = RED_INK
			elif c >= 9 and c <= 10 and counts[c - 4] > 0:
				colour = RED_INK
			cells[c].add_theme_color_override("font_color", colour)
		cells[0].add_theme_font_override("font", font("serif_bold"))
	var total_values := ["Fleet", "", "%d forklifts" % n, ""]
	for s in sums:
		total_values.append(str(s))
	total_values.append("")
	for c in _totals.size():
		_totals[c].text = total_values[c]
	if n == 0:
		return
	var focused := sim.forklifts[focus]
	# The illustration.
	var status_now: Array = FleetPanel.status(sim, focused)
	var task: Array = FleetPanel.task_text(sim, focused)
	_headline.text = ("%s  %s  -  %s" % [FleetPanel.code(focus), status_now[0], FleetPanel.location(sim, focused)]).to_upper()
	_headline.add_theme_color_override("font_color", ink_for(status_now[1]))
	_subhead.text = "%s. Operator %s has loaded %d pallets this shift." % [task[0], operator_name(focus), FleetPanel.moved(focused)]
	_message.text = view.message
	var watching := view.replay.is_empty()
	_charge_button.disabled = not (watching and events)
	_break_button.disabled = not (watching and cfg.breaks_enabled)
	# The operator.
	_portrait.skin = SKINS[focus % SKINS.size()]
	_portrait.hurt = focused.injured
	_portrait.queue_redraw()
	_op_name.text = operator_name(focus)
	var driver: Array = FleetPanel.driver_text(sim, focused)
	var health: Array = FleetPanel.health_text(sim, focused)
	_op_lines[0].text = "drives %s on the %s" % [FleetPanel.code(focus), shift_name(cfg.start_hour, cfg.shift_seconds).split(" ")[0].to_lower() + " shift"]
	_op_lines[1].text = driver[0]
	_op_lines[1].add_theme_color_override("font_color", ink_for(driver[1]))
	_op_lines[2].text = "Health: %s" % health[0]
	_op_lines[2].add_theme_color_override("font_color", ink_for(health[1]))
	_op_lines[3].text = "Breaks %d  -  hurt %d  -  door stops %d" % [focused.breaks_taken, focused.injuries, focused.door_stops]
	# The notices.
	for i in _notices.size():
		var l := _notices[i]
		if i < found.size():
			var a: Dictionary = found[i]
			l.text = "-  %s  (%s)" % [a.text, a.when]
			l.add_theme_color_override("font_color", ink_for(a.colour))
		else:
			l.text = "-  All forklifts at work. No notices." if i == 0 and found.is_empty() else ""
			l.add_theme_color_override("font_color", INK_DIM)
	# Dock activity.
	_count_moves(sim)
	_moves.text = str(_times.size())
	# The day's tally.
	var live := sim.live_kpis()
	_tally[0].text = "Pallets on time  %d   -   missed  %d" % [live.on_time, live.missed]
	_tally[0].add_theme_color_override("font_color", RED_INK if live.missed > 0 else INK)
	_tally[1].text = "On-time rate  %.1f per cent" % live.on_time_rate_pct
	_tally[2].text = "Spoiled  %d   -   stolen  %d" % [sim.kpi.spoiled, sim.kpi.stolen]
	_tally[2].add_theme_color_override("font_color", RED_INK if sim.kpi.spoiled + sim.kpi.stolen > 0 else INK)
	_tally[3].text = "Score  %.0f   -   credits  %d" % [live.score, sim.credits]


func _glance_line(key: String, value: String, caption: String, alarm: bool) -> void:
	_glance[key].value.text = value
	_glance[key].value.add_theme_color_override("font_color", RED_INK if alarm else INK)
	_glance[key].caption.text = caption


func _act(what: String) -> void:
	if _view == null:
		return
	if what == "close":
		_view.close_fleet()
	else:
		_view.fleet_action(what, _view.fleet_focus)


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


## "Day shift 06:00 - 14:00", or the late or night shift's hours.
static func shift_name(start_hour: int, shift_seconds: int) -> String:
	var title := "Day shift" if start_hour < 12 else ("Late shift" if start_hour < 20 else "Night shift")
	return "%s %s - %s" % [title, UiTheme.clock(0, start_hour), UiTheme.clock(shift_seconds, start_hour)]


## The newspaper's inks for the fleet panel's colours: trouble in red, charging in blue, the rest black.
static func ink_for(colour: Color) -> Color:
	if colour == FleetPanel.BAD or colour == UiTheme.BAD:
		return RED_INK
	if colour == FleetPanel.BLUE:
		return BLUE_INK
	if colour == FleetPanel.CALM or colour == FleetPanel.BREAK:
		return INK_DIM
	return INK


## The page's typefaces, taken from the system (nothing is bundled): a blackletter masthead and
## a book serif, with the engine's font as the last fallback.
static func font(kind: String) -> Font:
	if _fonts.has(kind):
		return _fonts[kind]
	var f := SystemFont.new()
	if kind == "mast":
		f.font_names = PackedStringArray(["Old English Text MT", "UnifrakturMaguntia", "Georgia", "Times New Roman", "serif"])
	else:
		f.font_names = PackedStringArray(["Georgia", "Times New Roman", "Book Antiqua", "DejaVu Serif", "serif"])
	f.font_weight = 700 if kind == "serif_bold" else 400
	f.font_italic = kind == "italic"
	_fonts[kind] = f
	return f


static func text(value: String, font_size: int, colour: Color, kind := "serif") -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", colour)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _headline_label(value: String) -> Label:
	return text(value.to_upper(), 14, INK, "serif_bold")


func _rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = INK
	r.custom_minimum_size.y = 1
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _double_rule() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var thick := _rule()
	thick.custom_minimum_size.y = 2
	box.add_child(thick)
	box.add_child(_rule())
	return box


func _column_rule() -> Control:
	var holder := MarginContainer.new()
	holder.add_theme_constant_override("margin_left", 10)
	holder.add_theme_constant_override("margin_right", 10)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var r := ColorRect.new()
	r.color = INK
	r.custom_minimum_size.x = 1
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(r)
	return holder


func _ink_button(label: String, action: Callable) -> Button:
	var b := UiTheme.button(label.to_upper(), action, 12)
	b.add_theme_font_override("font", font("serif_bold"))
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = {"normal": Color(0, 0, 0, 0), "hover": Color(INK, 0.08), "pressed": Color(RED_INK, 0.18), "disabled": Color(0, 0, 0, 0)}[state]
		style.border_color = Color(INK, 0.3 if state == "disabled" else 1.0)
		style.set_border_width_all(1)
		style.content_margin_left = 10
		style.content_margin_right = 10
		style.content_margin_top = 2
		style.content_margin_bottom = 3
		b.add_theme_stylebox_override(state, style)
	for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(key, INK)
	b.add_theme_color_override("font_disabled_color", Color(INK, 0.35))
	return b


static func _row_style(chosen: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = WASH if chosen else Color(0, 0, 0, 0)
	style.border_color = Color(INK, 0.18)
	style.border_width_bottom = 1
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	return style


## The fleet strip's buttons (FleetPanel), in the game's navy.
static func _navy_button(b: Button) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = {"normal": Color8(24, 50, 96), "hover": Color8(24, 50, 96).lightened(0.15), "pressed": BLUE.darkened(0.3), "disabled": Color8(12, 28, 58)}[state]
		style.border_color = Color(BLUE, 0.6 if state != "disabled" else 0.15)
		style.set_border_width_all(1)
		style.set_corner_radius_all(7)
		style.content_margin_left = 10
		style.content_margin_right = 10
		style.content_margin_top = 3
		style.content_margin_bottom = 4
		b.add_theme_stylebox_override(state, style)


# ------------------------------------------------------------------ drawn parts


## The newsprint: aged paper, darker towards the edges, with faint foxing and a ruled border.
class Sheet extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), FleetDashboard.PAPER)
		for i in 14:  # the edges browned with age
			var inset := float(i) * 3.0
			draw_rect(Rect2(Vector2(inset, inset), size - Vector2(inset, inset) * 2.0), Color(0.45, 0.33, 0.16, 0.035), false, 3.0)
		var rng := RandomNumberGenerator.new()
		rng.seed = 1909
		for i in 40:  # foxing
			var at := Vector2(rng.randf() * size.x, rng.randf() * size.y)
			draw_circle(at, rng.randf_range(2.0, 14.0), Color(0.55, 0.38, 0.18, rng.randf_range(0.02, 0.06)))
		draw_rect(Rect2(Vector2(10, 6), size - Vector2(20, 12)), Color(FleetDashboard.INK, 0.8), false, 1.0)


## A dot in the fleet strip (FleetPanel).
class Dot extends Control:
	var colour := Color.WHITE

	func _draw() -> void:
		draw_circle(size / 2.0, minf(size.x, size.y) / 2.0, colour)


## The average battery as an inked ring with the figure inside.
class Ring extends Control:
	var value := 1.0
	var alarm := false

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0 - 6.0
		draw_arc(c, r + 4.0, 0, TAU, 64, FleetDashboard.INK, 1.0, true)
		draw_arc(c, r, 0, TAU, 64, Color(FleetDashboard.INK, 0.15), 7.0, true)
		if value > 0.0:
			draw_arc(c, r, -PI / 2.0, -PI / 2.0 + TAU * clampf(value, 0.0, 1.0), 64, FleetDashboard.RED_INK if alarm else FleetDashboard.INK, 7.0, true)
		draw_string(FleetDashboard.font("serif_bold"), Vector2(0, c.y + 7), "%d%%" % roundi(value * 100.0), HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, FleetDashboard.INK)


## The operator as a small hand-tinted woodcut: an oval frame, a yellow hard hat and an orange vest.
class Portrait extends Control:
	var skin := Color8(196, 146, 110)
	var hurt := false

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var ink := FleetDashboard.INK
		var cx := w / 2.0
		var oval := PackedVector2Array()
		for i in 49:
			var a := TAU * i / 48.0
			oval.append(Vector2(cx + cos(a) * w * 0.48, h / 2.0 + sin(a) * h * 0.48))
		draw_colored_polygon(oval, FleetDashboard.PAPER_DARK)
		var shoulders := PackedVector2Array()
		for i in 21:
			var a := PI + PI * i / 20.0
			shoulders.append(Vector2(cx + cos(a) * w * 0.36, h * 0.98 + sin(a) * h * 0.26))
		draw_colored_polygon(shoulders, Color8(206, 120, 52))
		draw_polyline(shoulders, ink, 1.2, true)
		draw_line(Vector2(cx - w * 0.26, h * 0.86), Vector2(cx + w * 0.26, h * 0.86), Color8(236, 228, 200), 2.5)
		draw_circle(Vector2(cx, h * 0.48), w * 0.19, skin)
		draw_arc(Vector2(cx, h * 0.48), w * 0.19, 0, TAU, 32, ink, 1.2, true)
		var dome := PackedVector2Array()
		for i in 17:
			var a := PI + PI * i / 16.0
			dome.append(Vector2(cx + cos(a) * w * 0.21, h * 0.42 + sin(a) * w * 0.18))
		draw_colored_polygon(dome, Color8(222, 180, 60))
		draw_polyline(dome, ink, 1.2, true)
		draw_line(Vector2(cx - w * 0.27, h * 0.42), Vector2(cx + w * 0.27, h * 0.42), ink, 2.0)
		for x: float in [-0.07, 0.07]:
			draw_circle(Vector2(cx + w * x, h * 0.5), 1.6, ink)
		draw_arc(Vector2(cx, h * 0.55), w * 0.06, 0.2, PI - 0.2, 8, ink, 1.0)
		oval.append(oval[0])
		draw_polyline(oval, ink, 1.5, true)
		if hurt:  # a bandage and a red cross
			draw_line(Vector2(cx - w * 0.16, h * 0.4), Vector2(cx + w * 0.1, h * 0.36), Color.WHITE, 4.0)
			draw_rect(Rect2(w * 0.7, h * 0.06, w * 0.18, w * 0.18), FleetDashboard.RED_INK)
			draw_rect(Rect2(w * 0.77, h * 0.08, w * 0.04, w * 0.14), Color.WHITE)
			draw_rect(Rect2(w * 0.72, h * 0.06 + w * 0.07, w * 0.14, w * 0.04), Color.WHITE)


## Pallets moved per shift hour, as inked bars; the hour now hatched in red.
class Bars extends Control:
	var values: Array[int] = []
	var current := -1
	var start_hour := 6

	func _draw() -> void:
		if values.is_empty():
			return
		var ink := FleetDashboard.INK
		var bottom := size.y - 13.0
		var most := 1
		for v in values:
			most = maxi(most, v)
		var gap := 3.0
		var w := (size.x - gap * (values.size() - 1)) / values.size()
		draw_line(Vector2(0, bottom), Vector2(size.x, bottom), ink, 1.0)
		var label_font := FleetDashboard.font("serif")
		for i in values.size():
			var x := i * (w + gap)
			var hgt := (bottom - 4.0) * values[i] / most
			if hgt > 0.0:
				var bar := Rect2(x, bottom - hgt, w, hgt)
				draw_rect(bar, FleetDashboard.RED_INK if i == current else Color(ink, 0.85))
			if values.size() <= 10 or i % 2 == 0:
				draw_string(label_font, Vector2(x - 4, size.y - 1), "%02d" % ((start_hour + i) % 24), HORIZONTAL_ALIGNMENT_CENTER, w + 8, 10, FleetDashboard.INK_DIM)
