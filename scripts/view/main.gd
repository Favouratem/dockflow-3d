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
##   --at=x,z       centre the view on a world point
##   --weather=rain or snow   that weather for the whole shift
##   --fire=n       set door n on fire (0-3 the IN doors, 4-7 the exit doors), with credits to pay
##   --brigade      and call the fire brigade at once
##   --nohud        hide the panels (town overviews)

const PLAY_ZOOM := 58.0
const MENU_ZOOM := 75.0
const MENU_SHIFT := Vector2(190.0, 110.0)  ## UI pixels right and up the hall moves on the menu

@onready var camera_rig: IsoCameraRig = $CameraRig
@onready var terminal: TerminalView = $Terminal
@onready var surroundings: Surroundings = $Surroundings
@onready var world: WorldMap = $World
@onready var traffic: TruckTraffic = $Traffic
@onready var city_traffic: CityTraffic = $CityTraffic
@onready var sim_view: SimView = $Sim

var layout := TerminalLayout.new(4, 4, 24)
var settings := GameSettings.load_from()
var scores := HighScores.load_from()
var sounds := Sounds.new()
var hud := Hud.new()
var menu := MenuScreen.new()
var results := ResultsScreen.new()
var brigade := FireBrigade.new()
var weather := WeatherView.new()
var responders := Responders.new()
var night := NightLights.new()
var campaign := Campaign.load_from()
var _last_options := {}


func _ready() -> void:
	$Sun.rotation_degrees = Vector3(-38.0, -60.0, 0.0)  # warm late-afternoon sun, long shadows
	var started := Time.get_ticks_msec()
	world.build(layout)
	surroundings.build(layout)
	terminal.build(layout)
	traffic.setup(layout, world)
	city_traffic.setup(world)
	add_child(sounds)
	_apply_settings()
	var ui := CanvasLayer.new()
	add_child(ui)
	ui.add_child(hud)
	ui.add_child(results)
	ui.add_child(menu)
	menu.settings = settings
	menu.scores = scores
	menu.campaign = campaign
	menu.campaign_pressed.connect(_play_day)
	menu.replay_pressed.connect(_play_replay)
	menu.start_pressed.connect(_start)
	menu.tutorial_pressed.connect(_start_tutorial)
	menu.quit_pressed.connect(func() -> void: get_tree().quit())
	menu.settings_saved.connect(_apply_settings)
	results.back_pressed.connect(_to_menu)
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
	brigade.setup(layout, world)
	weather.name = "Weather"
	weather.sounds = sounds
	add_child(weather)
	weather.setup(camera_rig, $WorldEnvironment.environment, $Sun)
	responders.name = "Responders"
	responders.sounds = sounds
	add_child(responders)
	responders.setup(layout, world)
	night.name = "NightLights"
	add_child(night)
	night.setup(layout, terminal, weather)
	sim_view.brigade = brigade
	sim_view.weather_view = weather
	sim_view.responders = responders
	sim_view.night = night
	sim_view.camera_rig = camera_rig
	sim_view.setup(layout, terminal, traffic, sounds, hud)
	sim_view.shift_over.connect(_on_shift_over)
	sim_view.menu_requested.connect(_to_menu)
	print("built in %d ms" % (Time.get_ticks_msec() - started))
	camera_rig.sun = $Sun
	# The fire station, hospital and police station must be clickable.
	camera_rig.bounds = Surroundings.site_rect(layout).grow(10.0).merge(world.fire_station).merge(world.hospital).merge(world.police)
	camera_rig.focus(layout.center())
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
		elif arg.begins_with("--events="):
			direct.events = value != "off"
		elif arg.begins_with("--start="):
			direct.start = int(value)
		elif arg.begins_with("--forecast="):
			direct.weather = value
		elif arg.begins_with("--tutorial="):
			direct.tutorial_step = int(value) - 1
		elif arg == "--menu":
			stay_on_menu = true
		elif arg.begins_with("--page="):
			stay_on_menu = true
			direct.page = value
	var screenshot := false
	for arg in args:
		screenshot = screenshot or arg.begins_with("--screenshot=")
	if stay_on_menu or (direct.is_empty() and not screenshot):
		_to_menu()
		if direct.has("page"):
			menu.show_page(direct.page)
	elif direct.has("tutorial_step"):
		_start_tutorial(menu.choices())
		for i in direct.tutorial_step:
			sim_view.tutorial.index += 1
			var enter: String = sim_view.tutorial.step().get("enter", "")
			if enter != "":
				sim_view.tutorial.call(enter)
	else:
		var options := {"difficulty": "normal", "door": "greedy", "rule": "edd", "events": true}
		options.merge(direct, true)
		_start(options)
	var sim := sim_view.sim
	for arg in args:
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
	sim_view.start({"difficulty": "normal", "door": "greedy", "rule": "edd", "events": false, "demo": true})
	camera_rig.focus(layout.center())
	camera_rig.set_zoom(MENU_ZOOM)
	# The hall in the open space right of the menu's logo column, above the setup card.
	camera_rig.camera.h_offset = -MENU_ZOOM * MENU_SHIFT.x / 720.0
	camera_rig.camera.v_offset = -MENU_ZOOM * MENU_SHIFT.y / 720.0
	camera_rig.orbit_speed = 5.0
	sounds.music("music_menu")


func _start(options: Dictionary) -> void:
	options = options.duplicate()
	options.speed = settings.speed
	_last_options = options
	_play(options)


## The 2D game's tutorial setup: Easy, manual doors, FIFO, random events (held back), seed 7, 1x.
func _start_tutorial(_choices: Dictionary) -> void:
	_last_options = {"difficulty": "easy", "door": "manual", "rule": "fifo", "events": true, "seed": Tutorial.SEED, "tutorial": true, "speed": 1}
	_play(_last_options)


func _play(options: Dictionary) -> void:
	menu.visible = false
	results.visible = false
	camera_rig.stop_orbit()
	camera_rig.camera.h_offset = 0.0
	camera_rig.camera.v_offset = 0.0
	camera_rig.focus(layout.center())
	camera_rig.set_zoom(PLAY_ZOOM)
	sim_view.start(options)
	sounds.music("music_shift")


func _again() -> void:
	results.visible = false
	sim_view.restart()


## The campaign's next day (or the lost day again, or the week summary after Friday).
func _play_day(choices: Dictionary = {}) -> void:
	if campaign.finished:
		_to_menu()
		menu.show_page("campaign")
		return
	if choices.is_empty():
		choices = menu.choices()
	var options := campaign.options_for_day(choices)
	options.speed = settings.speed
	_last_options = options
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
	if summary.record:
		rank = scores.add({
			"name": settings.player_name, "score": float(summary.results.score), "difficulty": summary.difficulty,
			"on_time_rate_pct": float(summary.results.on_time_rate_pct), "date": Time.get_date_string_from_system(),
		})
		if rank >= 0:
			sounds.play("depart")
	sounds.music("music_menu")
	results.show_results(summary, scores, rank, day_of, sim_view.replay_path)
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
