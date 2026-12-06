class_name Materials
extends RefCounted
## The shader materials and Fab surface textures (assets/fab/materials, from
## tools/copy_fab_materials.py). Each is made once and shared.

const FACADE := preload("res://shaders/facade.gdshader")
const WATER := preload("res://shaders/water.gdshader")
const FOLIAGE := preload("res://shaders/foliage.gdshader")
const GROUND := preload("res://shaders/ground.gdshader")
const SURFACES := "res://assets/fab/materials/"

static var _cache := {}


## A building facade: windows on every floor_height, in glass_colour, on a body_colour wall.
## curtain: a glass tower. texture: a surface from assets/fab/materials ("brick"), or "".
static func facade(body_colour: Color, glass_colour: Color, floor_height := 3.6, curtain := false, texture := "") -> ShaderMaterial:
	var key := "facade %s %s %.1f %s %s" % [body_colour.to_html(), glass_colour.to_html(), floor_height, curtain, texture]
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = FACADE
		m.set_shader_parameter("wall_color", body_colour)
		m.set_shader_parameter("glass_color", glass_colour)
		m.set_shader_parameter("floor_height", floor_height)
		m.set_shader_parameter("curtain", 1.0 if curtain else 0.0)
		if curtain:
			m.set_shader_parameter("bay_width", 2.4)
		if texture != "":
			m.set_shader_parameter("wall_tex", load(SURFACES + texture + "/albedo.png"))
			m.set_shader_parameter("tex_scale", 0.25)
		_cache[key] = m
	return _cache[key]


static func water() -> ShaderMaterial:
	if not _cache.has("water"):
		var m := ShaderMaterial.new()
		m.shader = WATER
		m.set_shader_parameter("ripples_a", _ripples(3))
		m.set_shader_parameter("ripples_b", _ripples(11))
		_cache["water"] = m
	return _cache["water"]


## Tree crowns, varying between two greens.
static func foliage(a: Color, b: Color) -> ShaderMaterial:
	var key := "foliage %s %s" % [a.to_html(), b.to_html()]
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = FOLIAGE
		m.set_shader_parameter("colour", a)
		m.set_shader_parameter("colour_b", b)
		_cache[key] = m
	return _cache[key]


## Grass ground from a surface in assets/fab/materials ("grass_flowers", "lawn").
static func ground(surface: String, tint := Color.WHITE, scale := 0.12) -> ShaderMaterial:
	var key := "ground %s %s %.3f" % [surface, tint.to_html(), scale]
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = GROUND
		m.set_shader_parameter("albedo_tex", load(SURFACES + surface + "/albedo.png"))
		m.set_shader_parameter("normal_tex", load(SURFACES + surface + "/normal.png"))
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("scale", scale)
		_cache[key] = m
	return _cache[key]


## Snow lying on every grass ground, 0 (none) to 1 (white).
static func set_snow(amount: float) -> void:
	for key: String in _cache:
		if key.begins_with("ground "):
			(_cache[key] as ShaderMaterial).set_shader_parameter("snow", amount)


## The glowing head of a street lamp: dark by day, bright after dark (set_night).
static func lamp_glow() -> StandardMaterial3D:
	if not _cache.has("lamp glow"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color8(230, 226, 210)
		m.emission_enabled = true
		m.emission = Color8(255, 214, 150)
		m.emission_energy_multiplier = 0.0
		_cache["lamp glow"] = m
	return _cache["lamp glow"]


## 0 by day .. 1 at night: the lamps glow and the lit rooms in the facades shine.
static func set_night(amount: float) -> void:
	lamp_glow().emission_energy_multiplier = amount * 4.0
	RenderingServer.global_shader_parameter_set(&"night", amount)


## A textured surface (stone, metal_panel ...) laid in world space, with its normal map.
static func surface(surface_name: String, tint := Color.WHITE, scale := 0.25) -> StandardMaterial3D:
	var key := "surface %s %s %.3f" % [surface_name, tint.to_html(), scale]
	if not _cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(SURFACES + surface_name + "/albedo.png")
		m.albedo_color = tint
		m.normal_enabled = true
		m.normal_texture = load(SURFACES + surface_name + "/normal.png")
		m.roughness = 0.8
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * scale
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_cache[key] = m
	return _cache[key]


static func _ripples(seed_value: int) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.02
	noise.fractal_octaves = 3
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.as_normal_map = true
	tex.bump_strength = 6.0
	tex.generate_mipmaps = true
	return tex
