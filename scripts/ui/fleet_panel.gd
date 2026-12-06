class_name FleetPanel
extends PanelContainer
## The task manager along the bottom of the playing screen: one row per forklift with what it is
## doing, its battery, its driver (break due, tired, on break) and the driver's health (healthy or
## hurt, with the ambulance's progress), and the weather in the header. Click a forklift's name to
## select it, as clicking it in the hall does. K hides and shows the panel. Hud refreshes it.

signal forklift_clicked(index: int)

const NAME_W := 36.0
const TASK_W := 178.0
const BATTERY_W := 112.0
const DRIVER_W := 152.0
const HEALTH_W := 140.0
const GOOD := Color8(120, 220, 140)
const WARN := Color8(255, 200, 70)
const BAD := Color8(255, 100, 90)
const CALM := Color8(170, 180, 196)
const BREAK := Color8(190, 170, 255)

var _grid: GridContainer
var _weather: Label
var _rows: Array[Dictionary] = []  ## per forklift: {name, task, bar, level, driver, health}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := UiTheme.panel_style(UiTheme.PANEL, 0.9, 10)
	style.set_content_margin_all(8)
	style.content_margin_top = 5
	add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	box.add_child(head)
	head.add_child(UiTheme.label("Forklift fleet", 16, UiTheme.ACCENT, true))
	head.add_child(UiTheme.label("click a name to select  |  K hide", 12, UiTheme.TEXT_DIM))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	_weather = UiTheme.label("", 13, Color8(170, 205, 255))
	head.add_child(_weather)
	_grid = GridContainer.new()
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 1)
	box.add_child(_grid)
	for h: Array in [["", NAME_W], ["Task", TASK_W], ["Battery", BATTERY_W], ["Operator", DRIVER_W], ["Health", HEALTH_W]]:
		var label := UiTheme.label(h[0], 12, UiTheme.TEXT_DIM)
		label.custom_minimum_size.x = h[1]
		_grid.add_child(label)


func refresh(view: SimView) -> void:
	var sim := view.sim
	if sim == null:
		return
	while _rows.size() < sim.forklifts.size():
		_add_row(_rows.size())
	for i in _rows.size():  # a new shift may have fewer forklifts than the last one bought
		for key in ["name", "task", "driver", "health"]:
			(_rows[i][key] as Control).visible = i < sim.forklifts.size()
		(_rows[i].bar as Control).get_parent().visible = i < sim.forklifts.size()
	var sky: String = Simulation.WEATHER_NAMES[sim.weather].capitalize()
	_weather.text = "Weather: %s%s" % [sky, "  |  Dark" if sim.is_dark() else ""] if sim.config.events_enabled else ""
	var events := sim.config.events_enabled
	for i in sim.forklifts.size():
		var f := sim.forklifts[i]
		var row: Dictionary = _rows[i]
		var name_button: Button = row.name
		name_button.add_theme_color_override("font_color", UiTheme.ACCENT if i == view.selected else UiTheme.TEXT)
		var task: Array = task_text(sim, f)
		_paint(row.task, task[0], task[1])
		var level := sim.level(f)
		var bar: ProgressBar = row.bar
		bar.visible = events
		bar.value = level * 100.0
		var fill := StyleBoxFlat.new()
		fill.bg_color = GOOD if level > 0.5 else (WARN if level > 0.2 else BAD)
		fill.set_corner_radius_all(3)
		bar.add_theme_stylebox_override("fill", fill)
		_paint(row.level, "%d%%" % roundi(level * 100.0) if events else "-", CALM)
		var driver: Array = driver_text(sim, f)
		_paint(row.driver, driver[0], driver[1])
		var health: Array = health_text(sim, f)
		_paint(row.health, health[0], health[1])


## What the forklift does now, and its colour: [text, Color].
static func task_text(sim: Simulation, f: Forklift) -> Array:
	var route := ""
	if sim.forklift_routes.has(f.id):
		route = " (R%d only)" % (sim.forklift_routes[f.id] + 1)
	match f.state:
		Forklift.State.IDLE:
			return ["Idle" + route, CALM]
		Forklift.State.TO_PICKUP:
			return ["Fetching a pallet for R%d" % (f.target.route + 1) if f.target != null else "Fetching a pallet", UiTheme.TEXT]
		Forklift.State.TO_DROP:
			var to := "Carrying to R%d" % (f.carried.route + 1) if f.carried != null else "Carrying"
			if f.charge_requested:
				to += ", then charger"
			elif f.break_requested:
				to += ", then break"
			return [to, UiTheme.TEXT]
		Forklift.State.TO_CHARGER:
			return ["Driving to the charger", WARN]
		Forklift.State.CHARGING:
			if not sim.is_charging(f):
				return ["Queued at the charger", WARN]
			return ["Being repaired" if f.broken else "Charging", WARN]
		Forklift.State.DOWN:
			if f.injured:
				return ["Stopped: driver hurt", BAD]
			return ["Broken down" if f.broken else "Battery flat", BAD]
		Forklift.State.TO_BREAK:
			return ["Going on break", BREAK]
		Forklift.State.ON_BREAK:
			return ["Parked: driver on break", BREAK]
	return ["", CALM]


## The operator: on break, tired or when the next break is due: [text, Color].
static func driver_text(sim: Simulation, f: Forklift) -> Array:
	if f.injured:
		return ["Off: hurt", BAD]
	if not sim.config.breaks_enabled:
		return ["On shift", GOOD]
	if f.state == Forklift.State.ON_BREAK:
		return ["On break, %s left" % UiTheme.countdown(f.break_until - sim.now), BREAK]
	if f.state == Forklift.State.TO_BREAK or f.break_requested:
		return ["Break next", BREAK]
	if sim.is_tired(f):
		var forced := f.break_due_s + sim.config.break_grace_s - sim.now
		return ["Tired! B: break (%s)" % UiTheme.countdown(forced), WARN]
	return ["Break due in %s" % _hours(f.break_due_s - sim.now), GOOD]


## The operator's health: healthy, or hurt with the ambulance's progress: [text, Color].
static func health_text(sim: Simulation, f: Forklift) -> Array:
	if not f.injured:
		return ["Healthy", GOOD]
	if sim.ambulance_called_s < 0:
		return ["Injured: call HOSPITAL", BAD]
	if sim.now < sim.ambulance_arrives_s:
		return ["Injured: ambulance %s" % UiTheme.countdown(sim.ambulance_arrives_s - sim.now), BAD]
	return ["Injured: in care %s" % UiTheme.countdown(sim.ambulance_arrives_s + sim.config.treatment_s - sim.now), WARN]


static func _hours(seconds: int) -> String:
	seconds = maxi(seconds, 0)
	return "%d:%02d h" % [seconds / 3600, seconds / 60 % 60] if seconds >= 3600 else UiTheme.countdown(seconds)


func _add_row(index: int) -> void:
	var name_button := Button.new()
	name_button.text = "F%d" % (index + 1)
	name_button.flat = true
	name_button.focus_mode = Control.FOCUS_NONE
	name_button.custom_minimum_size = Vector2(NAME_W, 18)
	name_button.add_theme_font_size_override("font_size", 14)
	name_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for state in ["normal", "hover", "pressed", "focus"]:
		name_button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	name_button.add_theme_color_override("font_hover_color", UiTheme.HIGHLIGHT)
	name_button.pressed.connect(Sounds.click)
	name_button.pressed.connect(func() -> void: forklift_clicked.emit(index))
	_grid.add_child(name_button)
	var task := _cell(TASK_W)
	var battery := HBoxContainer.new()
	battery.custom_minimum_size.x = BATTERY_W
	battery.add_theme_constant_override("separation", 6)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(76, 10)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var back := StyleBoxFlat.new()
	back.bg_color = Color8(20, 24, 30)
	back.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", back)
	battery.add_child(bar)
	var level := UiTheme.label("", 13)
	level.custom_minimum_size.x = 30
	battery.add_child(level)
	_grid.add_child(battery)
	var driver := _cell(DRIVER_W)
	var health := _cell(HEALTH_W)
	_rows.append({"name": name_button, "task": task, "bar": bar, "level": level, "driver": driver, "health": health})


func _cell(width: float) -> Label:
	var label := UiTheme.label("", 13)
	label.custom_minimum_size.x = width
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_grid.add_child(label)
	return label


func _paint(label: Label, text: String, colour: Color) -> void:
	label.text = text
	label.add_theme_color_override("font_color", colour)
