extends Node3D
## Entry scene: builds the world, the site and the terminal, starts the shift, aims the camera.
##
## Check runs: `-- --screenshot=C:/path/shot.png` saves one frame and quits. Options before it:
##   --turn=2       turn the view 180 degrees
##   --zoom=800     metres visible vertically
##   --wait=600     let 600 simulated seconds pass first (run fast), then pause
##   --difficulty=easy, --seed=2, --doors=manual, --rule=fifo   the shift to play
##   --at=x,z       centre the view on a world point

@onready var camera_rig: IsoCameraRig = $CameraRig
@onready var terminal: TerminalView = $Terminal
@onready var surroundings: Surroundings = $Surroundings
@onready var world: WorldMap = $World
@onready var traffic: TruckTraffic = $Traffic
@onready var city_traffic: CityTraffic = $CityTraffic
@onready var sim_view: SimView = $Sim

var layout := TerminalLayout.hall()


func _ready() -> void:
	$Sun.rotation_degrees = Vector3(-38.0, -60.0, 0.0)  # warm late-afternoon sun, long shadows
	var started := Time.get_ticks_msec()
	world.build(layout)
	surroundings.build(layout)
	terminal.build(layout)
	traffic.setup(layout, world)
	city_traffic.setup(world)
	sim_view.setup(layout, terminal, traffic)
	print("built in %d ms" % (Time.get_ticks_msec() - started))
	camera_rig.sun = $Sun
	camera_rig.bounds = world.bounds
	camera_rig.focus(layout.center())
	var wait := 0.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--turn="):
			camera_rig.turn(int(arg.trim_prefix("--turn=")))
		elif arg.begins_with("--zoom="):
			camera_rig.set_zoom(float(arg.trim_prefix("--zoom=")))
		elif arg.begins_with("--at="):
			var xz := arg.trim_prefix("--at=").split(",")
			camera_rig.position = Vector3(float(xz[0]), 0, float(xz[1]))
		elif arg.begins_with("--wait="):
			wait = float(arg.trim_prefix("--wait="))
		elif arg.begins_with("--screenshot="):
			_screenshot(arg.trim_prefix("--screenshot="), wait)


func _screenshot(path: String, wait: float) -> void:
	camera_rig.set_process_unhandled_input(false)  # the window is on screen: ignore stray mouse/keys
	camera_rig.set_process(false)
	if wait > 0.0:
		var fast := maxf(60.0, wait / 60.0)  # the simulation (and its trucks) run fast: a minute at most
		sim_view.speed_override = fast
		city_traffic.time_scale = 10.0
		await get_tree().create_timer(wait / fast).timeout
		sim_view.speed_override = 0.0
		sim_view.paused = true  # a still frame of the moment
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
