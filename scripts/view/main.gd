extends Node3D
## Entry scene: builds the terminal and points the camera at it.
## Run with `-- --screenshot=C:/path/shot.png` to save one frame and quit (used for checks).

@onready var camera_rig: IsoCameraRig = $CameraRig
@onready var terminal: TerminalView = $Terminal

var layout := TerminalLayout.new()


func _ready() -> void:
	$Sun.rotation_degrees = Vector3(-55.0, 30.0, 0.0)  # late-morning sun, shadows to the north-east
	terminal.build(layout)
	camera_rig.focus(layout.center())
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			_screenshot(arg.trim_prefix("--screenshot="))


func _screenshot(path: String) -> void:
	for i in 30:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var error := get_viewport().get_texture().get_image().save_png(path)
	print("screenshot ", path, " ", error_string(error))
	get_tree().quit()
