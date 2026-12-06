class_name WeatherView
extends Node3D
## The simulation's weather, drawn (Simulation.weather): rain falls as streaks of the Fab
## "Rain drops" texture, snow as soft flakes drifting down, round the part of the town in view.
## The sky darkens and greys for rain and turns pale for snow, and snow settles on the grass
## (Materials.set_snow) while it falls and melts slowly after. Changes fade in over a few seconds.
## It also draws the time of day (darkness, set by NightLights from the shift clock): an orange
## dusk, then a dark blue night under a pale moon.

const RAIN_TEXTURE := "res://assets/fab/rain/textures/_-_-_baseColor.png"
const FADE_S := 3.0  ## real seconds for the sky to change
const SETTLE_S := 25.0  ## real seconds for snow to cover the grass (it melts twice as slowly)
const HEIGHT := 34.0  ## where the drops start, above the ground

var camera_rig: IsoCameraRig
var environment: Environment
var sun: DirectionalLight3D
var sounds: Sounds  ## the rain and wind loops (when generated)
var weather := Simulation.Weather.CLEAR
var _rain: GPUParticles3D
var _snow: GPUParticles3D
var _rain_amount := 0.0
var _snow_amount := 0.0
var _snow_cover := 0.0
var _base := {}  ## the clear-sky values of what the weather changes
var darkness := 0.0  ## 0 by day .. 1 at night


func setup(rig: IsoCameraRig, env: Environment, sun_light: DirectionalLight3D) -> void:
	camera_rig = rig
	environment = env
	sun = sun_light
	var sky := env.sky.sky_material as ProceduralSkyMaterial
	_base = {
		"sun": sun.light_energy, "ambient": env.ambient_light_energy, "saturation": env.adjustment_saturation,
		"top": sky.sky_top_color, "horizon": sky.sky_horizon_color, "sun_colour": sun.light_color,
		"ground": sky.ground_horizon_color, "ground_bottom": sky.ground_bottom_color,
	}
	_rain = _make_rain()
	_snow = _make_snow()
	add_child(_rain)
	add_child(_snow)


## The weather to show (a Simulation.Weather); CLEAR when no shift has weather.
func show_weather(kind: Simulation.Weather) -> void:
	weather = kind


func _process(delta: float) -> void:
	if camera_rig == null:
		return
	var step := delta / FADE_S
	_rain_amount = move_toward(_rain_amount, 1.0 if weather == Simulation.Weather.RAIN else 0.0, step)
	_snow_amount = move_toward(_snow_amount, 1.0 if weather == Simulation.Weather.SNOW else 0.0, step)
	var settling := weather == Simulation.Weather.SNOW
	_snow_cover = move_toward(_snow_cover, 1.0 if settling else 0.0, delta / (SETTLE_S if settling else SETTLE_S * 2.0))
	Materials.set_snow(_snow_cover * 0.85)
	if sounds:
		sounds.set_level("rain", _rain_amount)
		sounds.set_level("rain_light", _rain_amount)
		sounds.set_level("wind_snow", _snow_amount)
		sounds.set_level("snow_fall", _snow_amount)
		sounds.set_level("snow_light", _snow_amount)
	# Drops fall round the view, wherever the camera looks and however far out it is.
	var reach := camera_rig.camera.size * 1.4
	for particles: GPUParticles3D in [_rain, _snow]:
		particles.global_position = Vector3(camera_rig.position.x, HEIGHT, camera_rig.position.z)
		(particles.process_material as ParticleProcessMaterial).emission_box_extents = Vector3(reach, 1.0, reach)
		particles.visibility_aabb = AABB(Vector3(-reach - 10, -HEIGHT - 5, -reach - 10), Vector3(reach * 2 + 20, HEIGHT + 10, reach * 2 + 20))
	_rain.emitting = _rain_amount > 0.01
	_rain.amount_ratio = _rain_amount
	_snow.emitting = _snow_amount > 0.01
	_snow.amount_ratio = _snow_amount
	# The sky: grey for rain, pale for snow.
	var grey := _rain_amount
	var pale := _snow_amount
	var night := darkness
	var dusk := 4.0 * night * (1.0 - night)  # 1 half way through the twilight
	sun.light_energy = _base.sun * (1.0 - 0.45 * grey - 0.3 * pale) * (1.0 - 0.82 * night)
	sun.light_color = (_base.sun_colour as Color).lerp(Color(1.0, 0.62, 0.38), dusk * 0.8).lerp(Color(0.62, 0.72, 1.0), night)
	environment.ambient_light_energy = _base.ambient * (1.0 - 0.15 * grey + 0.1 * pale) * (1.0 - 0.6 * night)
	environment.adjustment_saturation = _base.saturation * (1.0 - 0.3 * grey - 0.25 * pale)
	var sky := environment.sky.sky_material as ProceduralSkyMaterial
	sky.sky_top_color = (_base.top as Color).lerp(Color(0.42, 0.46, 0.52), grey).lerp(Color(0.78, 0.82, 0.88), pale) 		.lerp(Color(0.03, 0.05, 0.13), night)
	sky.sky_horizon_color = (_base.horizon as Color).lerp(Color(0.6, 0.62, 0.66), grey).lerp(Color(0.92, 0.93, 0.95), pale) 		.lerp(Color(0.95, 0.5, 0.28), dusk * 0.7).lerp(Color(0.1, 0.12, 0.22), night * night)
	sky.ground_horizon_color = (_base.ground as Color).lerp(Color(0.08, 0.09, 0.14), night)
	sky.ground_bottom_color = (_base.ground_bottom as Color).lerp(Color(0.03, 0.03, 0.05), night)
	environment.fog_enabled = grey + pale > 0.01
	environment.fog_light_color = Color(0.55, 0.58, 0.63).lerp(Color(0.9, 0.92, 0.95), pale / maxf(0.01, grey + pale))
	environment.fog_density = 0.00035 * grey + 0.0003 * pale  # a light haze: the camera is far off


func _make_rain() -> GPUParticles3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.billboard_keep_scale = true
	mat.albedo_texture = load(RAIN_TEXTURE)
	mat.albedo_color = Color(0.85, 0.9, 0.98, 0.5)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.uv1_scale = Vector3(0.04, 0.5, 1.0)  # a thin slice of the sheet: a few streaks per drop
	mat.uv1_offset = Vector3(0.3, 0.3, 0.0)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.22, 4.0)
	quad.material = mat
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.direction = Vector3(0.08, -1, 0.04)
	process.spread = 2.0
	process.initial_velocity_min = 30.0
	process.initial_velocity_max = 36.0
	process.gravity = Vector3(0, -9.8, 0)
	process.scale_min = 0.7
	process.scale_max = 1.2
	return _particles(6000, 1.05, quad, process)


func _make_snow() -> GPUParticles3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = FireBrigade._soft_dot()
	mat.albedo_color = Color(1, 1, 1, 0.95)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.3, 0.3)
	quad.material = mat
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.direction = Vector3(0.2, -1, 0.1)
	process.spread = 15.0
	process.initial_velocity_min = 2.6
	process.initial_velocity_max = 3.6
	process.gravity = Vector3(0.2, -0.4, 0.1)
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 1.4
	process.turbulence_noise_scale = 6.0
	process.scale_min = 0.6
	process.scale_max = 1.5
	return _particles(7000, 10.0, quad, process)


func _particles(amount: int, lifetime: float, mesh: Mesh, process: ParticleProcessMaterial) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = lifetime
	particles.preprocess = lifetime  # already falling when it starts
	particles.emitting = false
	particles.local_coords = false
	particles.process_material = process
	particles.draw_pass_1 = mesh
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles
