class_name IsoCameraRig
extends Node3D
## Isometric camera: an orthographic Camera3D on a pivot that turns in 90 degree steps.
##   Q / E          rotate the view
##   mouse wheel    zoom, from one forklift up to the whole 1 km city
##   W A S D        pan (relative to the view)
##   middle drag    pan
##   Home           back to the terminal

@export var pitch_degrees := -40.0  ## -35.264 is true isometric; a little steeper shows more floor.
@export var zoom := 280.0  ## Orthographic size: metres visible vertically.
@export var min_zoom := 10.0
@export var max_zoom := 1300.0  ## enough to see the whole 1 km city at once
@export var zoom_step := 1.15
@export var pan_speed := 24.0  ## Metres per second at zoom 34.
@export var turn_speed := 8.0
@export var sun: DirectionalLight3D  ## its shadow distance follows the zoom
@export var bounds := Rect2()  ## pan limit in world X/Z (empty = no limit)

@onready var camera: Camera3D = $Camera3D

var home := Vector3.ZERO
var _yaw := 45.0
var _yaw_target := 45.0
var _dragging := false


func _ready() -> void:
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = zoom
	_place_camera()


## Centre the view on a point; Home comes back here.
func focus(point: Vector3) -> void:
	home = point
	position = point


## Turn the view by steps of 90 degrees at once (no animation).
func turn(steps: int) -> void:
	_yaw_target += steps * 90.0
	_yaw = _yaw_target
	_place_camera()


func set_zoom(size: float) -> void:
	zoom = clampf(size, min_zoom, max_zoom)
	camera.size = zoom
	_place_camera()


## The camera backs away as it zooms out, so the whole map stays between near and far,
## and the sun's shadows always reach the ground in view.
func _place_camera() -> void:
	var distance := camera.size * 1.5 + 150.0
	rotation_degrees = Vector3(0.0, _yaw, 0.0)
	camera.rotation_degrees = Vector3(pitch_degrees, 0.0, 0.0)
	camera.position = Vector3(0.0, 0.0, distance).rotated(Vector3.RIGHT, deg_to_rad(pitch_degrees))
	camera.near = 1.0
	camera.far = distance + camera.size * 3.0 + 500.0
	if sun:
		sun.directional_shadow_max_distance = distance + camera.size * 1.2


func _process(delta: float) -> void:
	_yaw = lerpf(_yaw, _yaw_target, clampf(turn_speed * delta, 0.0, 1.0))
	var pan := Vector2.ZERO
	if Input.is_key_pressed(KEY_W):
		pan.y -= 1.0
	if Input.is_key_pressed(KEY_S):
		pan.y += 1.0
	if Input.is_key_pressed(KEY_A):
		pan.x -= 1.0
	if Input.is_key_pressed(KEY_D):
		pan.x += 1.0
	if pan != Vector2.ZERO:
		_pan(pan.normalized() * pan_speed * (camera.size / 34.0) * delta)
	camera.size = exp(lerpf(log(camera.size), log(zoom), clampf(10.0 * delta, 0.0, 1.0)))
	_place_camera()


func _pan(amount: Vector2) -> void:
	var right := global_basis.x
	var forward := -global_basis.z
	right.y = 0.0
	forward.y = 0.0
	position += right.normalized() * amount.x - forward.normalized() * amount.y
	if bounds.has_area():
		position.x = clampf(position.x, bounds.position.x, bounds.end.x)
		position.z = clampf(position.z, bounds.position.y, bounds.end.y)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			zoom = clampf(zoom / zoom_step, min_zoom, max_zoom)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			zoom = clampf(zoom * zoom_step, min_zoom, max_zoom)
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		var metres_per_pixel := camera.size / get_viewport().get_visible_rect().size.y
		_pan(Vector2(-event.relative.x, -event.relative.y) * metres_per_pixel)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_Q:
			_yaw_target -= 90.0
		elif event.keycode == KEY_E:
			_yaw_target += 90.0
		elif event.keycode == KEY_HOME:
			position = home
