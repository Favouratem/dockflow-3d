extends Node3D
## Entry scene: builds the town, the site and the hall, then runs the game as the 2D game does:
## the main menu (over a live demo shift, with the camera slowly circling), a shift or the
## tutorial started in place, the results with the high scores, and back to the menu.
##
## Check runs: `-- --screenshot=C:/path/shot.png` saves one frame and quits. Options before it:
##   --menu         stay on the menu (otherwise a shift starts at once)
##   --tutorial=3   start the tutorial at step 3 (1-based)
##   --turn=2       turn the view 180 degrees
##   --zoom=80      metres visible vertically (past the play limit too, for overviews)
##   --wait=600     let 600 simulated seconds pass first (run fast), then pause
##   --difficulty=easy, --seed=2, --doors=manual, --rule=fifo, --events=off   the shift to play
##   --protocol=n   the seed that draws the best forklift protocol
##   --at=x,z       centre the view on a world point
##   --weather=rain or snow   that weather for the whole shift
##   --fire=n       set door n on fire (0-3 the IN doors, 4-7 the exit doors), with credits to pay
##   --brigade      and call the fire brigade at once
##   --nohud        hide the panels (town overviews)
##   --layout=C:/path/terminal.json   the hall of a saved terminal
##   --custom=name  play that custom shift
##   --harbour      the harbour instead of the warehouse; --harbour-tutorial=2 its tutorial at a step;
##                  --gust wind, --crane a broken crane
##   --rail         the rail terminal; --rail-tutorial=2; --crane a stuck wagon door
##   --editor       the terminal editor, with the --layout if given
##   --campaign     the campaign's next shift (give --harbour or --rail when it is there, or the hall is rebuilt)
##
## The hall and the town are built once, from one terminal. A shift on another terminal (a custom
## shift, the editor's test run, or the standard game after one of those) loads the scene again with
## it: see _on_terminal().

const PLAY_ZOOM := 58.0
const HARBOUR_ZOOM := 68.0
const MENU_ZOOM := 75.0
const MENU_SHIFT := Vector2(190.0, 110.0)  ## UI pixels right and up the hall moves on the menu

@onready var camera_rig: IsoCameraRig = $CameraRig
@onready var hall: TerminalView = $Terminal
@onready var surroundings: Surroundings = $Surroundings
@onready var world: WorldMap = $World
@onready var traffic: TruckTraffic = $Traffic  ## HarbourTraffic at the harbour
@onready var city_traffic: CityTraffic = $CityTraffic
@onready var sim_view: SimView = $Sim

static var _next := {}  ## what to do after the scene is loaded again: {layout, action, args}
static var _started := false  ## the command line counts for the first load only

var layout := TerminalLayout.new(4, 4, 24)
var town_layout := layout  ## the hall the town is built round: at the harbour the standard one
var terminal: TerminalView  ## the place played: the hall, or the quay
var quay := QuayView.new()
var rail := RailView.new()
var layout_data := {}  ## the terminal the hall is built from, in its saved form; {} is the standard hall
var editor := LayoutEditor.new()
var settings := GameSettings.load_from()
var scores := {}  ## place -> its HighScores
var sounds := Sounds.new()
var hud := Hud.new()
var menu := MenuScreen.new()
var results := ResultsScreen.new()
var brigade := FireBrigade.new()
var weather := WeatherView.new()
var responders := Responders.new()
var night := NightLights.new()
var campaign := Campaign.load_from()


func _ready() -> void:
	$Sun.rotation_degrees = Vector3(-38.0, -60.0, 0.0)  # warm late-afternoon sun, long shadows
	var started := Time.get_ticks_msec()
	var next := _next
	_next = {}
	_use_terminal(next.get("layout", {}) if _started else _layout_argument())
	var at_quay := layout is HarbourLayout and not layout is RailLayout
	var by_water_or_rail := layout is HarbourLayout
	world.build(town_layout)
	surroundings.build(town_layout)
	hall.build(town_layout)
	quay.name = "Quay"
	quay.scenery = not at_quay
	if not at_quay:  # the lake lies further out beside a larger hall
		quay.position = Vector3(world.lake_x - HarbourLayout.LAKE_CORNER.x, 0, world.lake_z - HarbourLayout.LAKE_CORNER.y)
	add_child(quay)
	quay.build(layout if at_quay else HarbourLayout.new())
	var at_rail := layout is RailLayout
	rail.name = "Rail"
	rail.scenery = not at_rail
	if not at_rail:  # moves with the edge of a larger hall's town
		rail.position = Vector3(world.bounds.position.x - RailLayout.TOWN_CORNER.x, 0, world.south_z - RailLayout.TOWN_CORNER.y)
	add_child(rail)
	rail.build(layout if at_rail else RailLayout.new())
	terminal = rail if at_rail else (quay if at_quay else hall)
	if by_water_or_rail:
		traffic.queue_free()
		traffic = RailTraffic.new() if at_rail else HarbourTraffic.new()
		add_child(traffic)
	traffic.setup(layout, world)
	city_traffic.setup(world)
	add_child(sounds)
	_apply_settings()
	var ui := CanvasLayer.new()
	add_child(ui)
	ui.add_child(hud)
	ui.add_child(results)
	ui.add_child(menu)
	ui.add_child(editor)
	editor.visible = false
	editor.closed.connect(_close_editor)
	editor.test_pressed.connect(_test_run)
	menu.custom_pressed.connect(_play_custom)
	menu.edit_pressed.connect(_edit_terminal)
	menu.settings = settings
	for place: String in HighScores.PATHS:
		scores[place] = HighScores.load_from(HighScores.PATHS[place])
	menu.scores = scores
	menu.campaign = campaign
	menu.campaign_pressed.connect(_play_day)
	menu.replay_pressed.connect(_play_replay)
	menu.start_pressed.connect(_start_chosen)
	menu.tutorial_pressed.connect(_start_tutorial)
	menu.quit_pressed.connect(func() -> void: get_tree().quit())
	menu.settings_saved.connect(_apply_settings)
	results.back_pressed.connect(_leave_shift)
	results.again_pressed.connect(_again)
	results.next_day_pressed.connect(_next_day)
	results.replay_pressed.connect(_play_replay)
	results.visible = false
	var ear := AudioListener3D.new()  # positional sounds are heard from the point the camera looks at
	camera_rig.add_child(ear)
	ear.make_current()
	brigade.name = "FireBrigade"
	brigade.sounds = sounds
	add_child(brigade)
	brigade.setup(town_layout, world)
	weather.name = "Weather"
	weather.sounds = sounds
	add_child(weather)
	weather.setup(camera_rig, $WorldEnvironment.environment, $Sun)
	responders.name = "Responders"
	responders.sounds = sounds
	add_child(responders)
	responders.setup(town_layout, world)
	night.name = "NightLights"
	add_child(night)
	night.setup(town_layout, terminal, weather)
	night.add_lamps(HarbourLayout.lamps(quay.position))
	night.add_lamps(RailLayout.rail_lamps(rail.position))
	if not by_water_or_rail:  # no fires, accidents or thieves there
		sim_view.brigade = brigade
		sim_view.responders = responders
	sim_view.weather_view = weather
	sim_view.night = night
	sim_view.camera_rig = camera_rig
	sim_view.setup(layout, terminal, traffic, sounds, hud)
	sim_view.shift_over.connect(_on_shift_over)
	sim_view.menu_requested.connect(_leave_shift)
	print("built in %d ms" % (Time.get_ticks_msec() - started))
	camera_rig.sun = $Sun
	# The fire station, hospital and police station must be clickable.
	camera_rig.bounds = Surroundings.site_rect(town_layout).grow(10.0).merge(world.fire_station).merge(world.hospital).merge(world.police)
	if at_quay:
		camera_rig.bounds = HarbourLayout.platform().grow_individual(90.0, 30.0, 10.0, 15.0)
	if at_rail:
		camera_rig.bounds = RailLayout.area().grow_individual(90.0, 25.0, 15.0, 5.0)
	camera_rig.focus(_middle())
	if _started:
		callv(next.get("action", "_to_menu"), next.get("args", []))
		return
	_started = true
	var args := OS.get_cmdline_user_args()
	var direct := {}
	var stay_on_menu := false
	var wait := 0.0
	for arg in args:
		var value := arg.get_slice("=", 1)
		if arg.begins_with("--difficulty="):
			direct.difficulty = value
		elif arg.begins_with("--seed="):
			direct.seed = int(value)
		elif arg.begins_with("--doors="):
			direct.door = value
		elif arg.begins_with("--rule="):
			direct.rule = value
		elif arg.begins_with("--protocol="):
			direct.protocol = int(value)
		elif arg.begins_with("--events="):
			direct.events = value != "off"
		elif arg.begins_with("--start="):
			direct.start = int(value)
		elif arg.begins_with("--forecast="):
			direct.weather = value
		elif arg.begins_with("--tutorial="):
			direct.tutorial_step = int(value) - 1
		elif arg.begins_with("--harbour-tutorial="):
			direct.harbour_tutorial = int(value) - 1
		elif arg == "--rail-tutorial" or arg.begins_with("--rail-tutorial="):
			direct.rail_tutorial = int(value) - 1
		elif arg == "--harbour" or arg == "--rail":
			direct.layout = layout_data
		elif arg == "--menu":
			stay_on_menu = true
		elif arg.begins_with("--page="):
			stay_on_menu = true
			direct.page = value
		elif arg.begins_with("--custom="):
			direct.custom = value
		elif arg == "--editor":
			direct.editor = true
		elif arg == "--campaign":
			direct.campaign = true
		elif arg.begins_with("--layout="):
			direct.layout = layout_data
	var screenshot := false
	for arg in args:
		screenshot = screenshot or arg.begins_with("--screenshot=")
	if stay_on_menu or (direct.is_empty() and not screenshot):
		_to_menu()
		if direct.has("page"):
			menu.show_page(direct.page)
	elif direct.has("editor"):
		_edit_terminal("", layout_data)
	elif direct.has("campaign"):
		_play_day()
	elif direct.has("custom"):
		_play_custom(Library.fetch(Library.SCENARIOS, direct.custom))
	elif direct.has("tutorial_step"):
		_start_tutorial(menu.choices())
		for i in direct.tutorial_step:
			sim_view.tutorial.index += 1
			var enter: String = sim_view.tutorial.step().get("enter", "")
			if enter != "":
				sim_view.tutorial.call(enter)
	elif direct.has("rail_tutorial"):
		_start_rail_tutorial()
		for i in direct.rail_tutorial:
			sim_view.tutorial.index += 1
	elif direct.has("harbour_tutorial"):
		_play({"difficulty": "easy", "door": "greedy", "rule": "edd", "events": true, "seed": Tutorial.SEED, "tutorial": true, "speed": 1, "layout": HarbourLayout.DATA})
		for i in direct.harbour_tutorial:
			sim_view.tutorial.index += 1
	else:
		var options := {"difficulty": "normal", "door": "greedy", "rule": "edd", "events": true}
		options.merge(direct, true)
		_start(options)
	var sim := sim_view.sim
	for arg in args:
		if sim == null:
			break  # a custom shift is loading its terminal
		if arg.begins_with("--weather="):
			sim.set_weather(Simulation.WEATHER_NAMES.find(arg.trim_prefix("--weather=")), sim.config.shift_seconds)
		elif arg.begins_with("--fire="):
			var n := int(arg.trim_prefix("--fire="))
			sim.credits = maxi(sim.credits, 200)
			sim.start_fire(sim.inbound_doors[n] if n < 4 else sim.outbound_doors[n - 4])
		elif arg == "--brigade":
			sim.act("brigade")
		elif arg == "--injure":
			sim.credits = maxi(sim.credits, 200)
			sim.injure(sim.forklifts[0])
		elif arg == "--ambulance":
			sim.act("ambulance")
		elif arg == "--break":
			sim.act("break", [sim.forklifts.size() - 1])
		elif arg == "--theft":
			sim.credits = maxi(sim.credits, 200)
			for i in 6:
				sim.staging.add(Pallet.new(9000 + i, 1), 0)
			sim.start_theft(1)
		elif arg == "--police":
			sim.act("police")
		elif arg == "--floodlights":
			sim.credits = maxi(sim.credits, 200)
			sim.act("buy", [Market.FLOODLIGHTS])
		elif arg.begins_with("--cargo"):
			for i in 8:  # special pallets in staging, to look at
				var p := Pallet.new(9100 + i, i % 4)
				p.cold = i % 2 == 0
				p.priority = not p.cold
				p.unloaded_s = sim.now - i * 200
				sim.staging.add(p, sim.now)
		elif arg.begins_with("--advance="):  # plays that many simulated seconds at once
			for i in int(arg.trim_prefix("--advance=")):
				if not sim.finished:
					sim.step()
		elif arg.begins_with("--fleet"):  # the fleet dashboard, on forklift n (--fleet=n)
			if arg.begins_with("--fleet="):
				sim_view.fleet_focus = int(arg.trim_prefix("--fleet=")) - 1
			sim_view.open_fleet()
		elif arg == "--gust":
			(sim as HarbourSim).start_gust(600)
		elif arg == "--crane":
			sim.credits = maxi(sim.credits, 200)
			sim.jam_door(sim.inbound_doors[0], 900)
		elif arg.begins_with("--phone="):  # opens the emergency phone and dials the number
			sim_view.toggle_phone()
			for digit in arg.trim_prefix("--phone="):
				hud.phone.press(digit)
			hud.phone.press("call")
		elif arg == "--nohud":
			hud.modulate.a = 0.0
	for arg in args:
		if arg.begins_with("--turn="):
			camera_rig.turn(int(arg.trim_prefix("--turn=")))
		elif arg.begins_with("--zoom="):
			var size := float(arg.trim_prefix("--zoom="))
			camera_rig.max_zoom = maxf(camera_rig.max_zoom, size)  # check runs may look wider than play
			camera_rig.set_zoom(size)
		elif arg.begins_with("--at="):
			var xz := arg.trim_prefix("--at=").split(",")
			camera_rig.position = Vector3(float(xz[0]), 0, float(xz[1]))
		elif arg.begins_with("--wait="):
			wait = float(arg.trim_prefix("--wait="))
		elif arg.begins_with("--screenshot="):
			_screenshot(arg.trim_prefix("--screenshot="), wait)


# ------------------------------------------------------------------ the game's screens


func _to_menu() -> void:
	sim_view.leave()
	results.visible = false
	menu.visible = true
	menu.show_page("main")
	_demo()
	camera_rig.focus(_middle())
	camera_rig.set_zoom(MENU_ZOOM)
	# The hall in the open space right of the menu's logo column, above the setup card.
	camera_rig.camera.h_offset = -MENU_ZOOM * MENU_SHIFT.x / 720.0
	camera_rig.camera.v_offset = -MENU_ZOOM * MENU_SHIFT.y / 720.0
	camera_rig.orbit_speed = 5.0
	sounds.music("music_menu")


## What the view centres on: the hall, or the quay with the crane and the ship.
func _middle() -> Vector3:
	if layout is RailLayout:
		return layout.center() + Vector3(2, 0, 5)
	return layout.center() + (Vector3(0, 0, -4) if layout is HarbourLayout else Vector3.ZERO)


## The quiet shift that plays behind the menu; it also ends whatever was played before.
func _demo() -> void:
	sim_view.start({"difficulty": "normal", "door": "greedy", "rule": "edd", "events": false, "demo": true})


## Start shift on the menu: in the place chosen there.
func _start_chosen(options: Dictionary) -> void:
	options = options.duplicate()
	if menu.place_data().size() > 0:
		options.layout = menu.place_data()
	_start(options)


func _start(options: Dictionary) -> void:
	options = options.duplicate()
	options.speed = settings.speed
	_play(options)


## Plays options on their own terminal: at once when the hall is already built from it, else after the
## scene is loaded again.
func _play(options: Dictionary) -> void:
	_on_terminal(options.get("layout", {}), "_play_here", [options])


func _on_terminal(data: Dictionary, action: String, args := []) -> void:
	if data.has("harbour") == layout_data.has("harbour") and data.has("rail") == layout_data.has("rail") and TerminalLayout.key(data) == TerminalLayout.key(layout_data):
		callv(action, args)
		return
	_next = {"layout": data, "action": action, "args": args}
	var cover := CanvasLayer.new()  # the load takes a moment: say so
	cover.layer = 100
	var back := ColorRect.new()
	back.color = MenuScreen.NAVY_DEEP
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.add_child(back)
	var label := UiTheme.label("Building the terminal...", 28, UiTheme.ACCENT, true)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	back.add_child(label)
	add_child(cover)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().reload_current_scene()


func _use_terminal(data: Dictionary) -> void:
	if data.has("rail"):
		layout = RailLayout.new()
		layout_data = data
		return
	if data.has("harbour"):
		layout = HarbourLayout.new()
		layout_data = data
		return
	var custom := TerminalLayout.from_dict(data) if not data.is_empty() else null
	if custom != null and custom.problems().is_empty():
		layout = custom
		town_layout = custom
		layout_data = data
	elif not data.is_empty():
		push_warning("this terminal cannot be played; using the standard hall")


func _layout_argument() -> Dictionary:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rail"):
			return RailLayout.RAIL_DATA
		if arg.begins_with("--harbour"):
			return HarbourLayout.DATA
		if arg.begins_with("--layout="):
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--layout=")))
			return data if data is Dictionary else {}
		if arg.begins_with("--custom="):
			return Library.terminal(str(Library.fetch(Library.SCENARIOS, arg.trim_prefix("--custom=")).get("terminal", "")))
	return {}


## A custom shift, with the door control and forklift rule chosen on the menu.
func _play_custom(scenario: Dictionary) -> void:
	var setup := CustomShift.clean(scenario)
	if Library.terminal_error(setup.terminal) != "":
		_to_menu()
		menu.show_page("custom")
		return
	var options := {"difficulty": "custom", "door": menu.choices().door, "rule": menu.choices().rule, "custom": setup}
	var data := Library.terminal(setup.terminal)
	if not data.is_empty():
		options.layout = data
	_start(options)


## The terminal editor: a saved terminal by name, or data (a copy, a new one) under a new name.
func _edit_terminal(title: String, data := {}) -> void:
	_show_editor()
	editor.open(title, data)


func _show_editor() -> void:
	sim_view.leave()
	menu.visible = false
	results.visible = false
	_demo()
	editor.visible = true
	get_viewport().disable_3d = true  # the editor covers the town
	sounds.music("music_menu")


func _close_editor() -> void:
	editor.visible = false
	get_viewport().disable_3d = false
	_to_menu()
	menu.show_page("custom")


## The editor's Test run: a normal shift on the terminal as drawn, and back to the editor after it.
func _test_run(data: Dictionary) -> void:
	get_viewport().disable_3d = false
	editor.visible = false
	var options := {"difficulty": "normal", "door": menu.choices().door, "rule": menu.choices().rule, "events": true,
		"layout": data, "test": true}
	_start(options)


func _leave_shift() -> void:
	if sim_view.options.get("test", false):
		_show_editor()
		editor.resume()
	else:
		_to_menu()


## The 2D game's tutorial setup: Easy, manual doors, FIFO, random events (held back), seed 7, 1x.
func _start_tutorial(_choices: Dictionary) -> void:
	if menu.place() == "rail":
		_start_rail_tutorial()
		return
	if menu.place() == "harbour":
		_play({"difficulty": "easy", "door": "greedy", "rule": "edd", "events": true, "seed": Tutorial.SEED, "tutorial": true, "speed": 1,
			"layout": HarbourLayout.DATA})
		return
	_play({"difficulty": "easy", "door": "manual", "rule": "fifo", "events": true, "seed": Tutorial.SEED, "tutorial": true, "speed": 1})


func _start_rail_tutorial() -> void:
	_play({"difficulty": "easy", "door": "greedy", "rule": "fifo", "events": true, "seed": Tutorial.SEED, "protocol": Tutorial.SEED, "tutorial": true,
		"speed": 1, "layout": RailLayout.RAIL_DATA})


func _play_here(options: Dictionary) -> void:
	menu.visible = false
	results.visible = false
	camera_rig.stop_orbit()
	camera_rig.camera.h_offset = 0.0
	camera_rig.camera.v_offset = 0.0
	camera_rig.focus(_middle())
	camera_rig.set_zoom(HARBOUR_ZOOM if layout is HarbourLayout else PLAY_ZOOM)
	sim_view.start(options)
	var place := "rail" if layout is RailLayout else ("harbour" if layout is HarbourLayout else "warehouse")
	sounds.music(sounds.shift_track(place, sim_view.sim.config.forced_weather == "snow", randi()))


func _again() -> void:
	results.visible = false
	sim_view.restart()


## The campaign's next shift (or the lost one again, or the round's summary after the last).
func _play_day(choices: Dictionary = {}) -> void:
	if campaign.finished:
		_to_menu()
		menu.show_page("campaign")
		return
	if choices.is_empty():
		choices = menu.choices()
	var options := campaign.options_for_day(choices)
	options.speed = settings.speed
	_play(options)


func _next_day() -> void:
	_play_day()


## Watches a recorded shift again.
func _play_replay(path: String) -> void:
	var data := Replays.load_file(path)
	if data.is_empty():
		push_warning("replay %s cannot be read" % path)
		return
	var options: Dictionary = data.options.duplicate()
	options.replay = data
	if not (data.carry as Dictionary).is_empty():
		options.carry = data.carry
	options.speed = settings.speed
	_play(options)


func _on_shift_over(summary: Dictionary) -> void:
	var day_of: Campaign = null
	if summary.options.has("day") and not summary.replay:
		campaign.finish_day(summary.sim)
		campaign.save()
		day_of = campaign
	var rank := -2
	var table: HighScores = scores.warehouse
	if summary.options.has("custom"):  # a custom shift has its own table
		table = HighScores.load_from(Library.scores_path(summary.options.custom.name))
	elif summary.options.get("layout", {}).has("harbour"):
		table = scores.harbour
	elif summary.options.get("layout", {}).has("rail"):
		table = scores.rail
	if summary.record:
		rank = table.add({
			"name": settings.player_name, "score": float(summary.results.score), "difficulty": summary.difficulty,
			"on_time_rate_pct": float(summary.results.on_time_rate_pct), "date": Time.get_date_string_from_system(),
		})
		if rank >= 0:
			sounds.play("depart")
	sounds.music("music_menu")
	results.show_results(summary, table, rank, day_of, sim_view.replay_path)
	results.visible = true


func _apply_settings() -> void:
	sounds.enabled = settings.sound_enabled
	sounds.volume = settings.volume
	sounds.music_volume = settings.music_volume
	sounds.sfx_volume = settings.sfx_volume


# ------------------------------------------------------------------ check runs


func _screenshot(path: String, wait: float) -> void:
	camera_rig.set_process_unhandled_input(false)  # the window is on screen: ignore stray mouse/keys
	if not menu.visible:
		camera_rig.set_process(false)
	if wait > 0.0:
		var fast := maxf(60.0, wait / 60.0)  # the simulation (and its trucks) run fast: a minute at most
		sim_view.speed_override = fast
		city_traffic.time_scale = 10.0
		await get_tree().create_timer(wait / fast).timeout
		sim_view.speed_override = 0.0
		sim_view.frozen = not menu.visible  # a still frame of the moment
		city_traffic.time_scale = 1.0
	await get_tree().create_timer(2.0).timeout  # let shaders compile, so fps is a steady reading
	for i in 30:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var error := get_viewport().get_texture().get_image().save_png(path)
	print("screenshot ", path, " ", error_string(error))
	print("fps %d, primitives %d, draw calls %d" % [
		Engine.get_frames_per_second(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
	])
	get_tree().quit()
