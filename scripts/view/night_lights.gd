class_name NightLights
extends Node3D
## The time of day, drawn from the shift clock (Simulation.clock_hour): the sky and sun darken
## through an orange dusk (WeatherView.darkness), and after dark the street lamps and lit rooms
## glow (Materials.set_night), lamps light the yards, the hall's ceiling lamps come on and the
## forklifts drive with headlights. The yard floodlights stand on masts at the hall's corners once
## the player buys them at the market (Market.FLOODLIGHTS); they keep unloading at full speed.

const TWILIGHT_H := 1.0  ## hours the dusk and the dawn take
const WARM := Color8(255, 214, 160)
const FLOOD := Color8(236, 242, 255)

var weather_view: WeatherView
var terminal: TerminalView
var _yard_lamps: Array[Light3D] = []
var _hall_lamps: Array[Light3D] = []
var _masts: Node3D
var _floods: Array[SpotLight3D] = []
var _darkness := -1.0


func setup(layout: TerminalLayout, terminal_view: TerminalView, weather: WeatherView) -> void:
	terminal = terminal_view
	weather_view = weather
	var site := Surroundings.site_rect(layout)
	var hall := Vector2(layout.width, layout.height) * TerminalLayout.CELL_SIZE
	var post := Models.material(Color8(70, 74, 80))
	# Lamp posts along the yard fences, north and south.
	for z: float in [site.position.y + 1.5, site.end.y - 1.5]:
		var x := site.position.x + 5.0
		while x < site.end.x - 4.0:
			_box(Vector3(0.25, 8.0, 0.25), Vector3(x, 4.0, z), post)
			_box(Vector3(1.4, 0.22, 0.7), Vector3(x, 8.0, z + (1.0 if z < 0 else -1.0) * 0.4), Materials.lamp_glow())
			var light := OmniLight3D.new()
			light.light_color = WARM
			light.omni_range = 24.0
			light.light_energy = 1.6
			light.position = Vector3(x, 7.4, z + (3.0 if z < 0 else -3.0))
			add_child(light)
			_yard_lamps.append(light)
			x += 22.0
	# The hall's ceiling lamps.
	for i in 2:
		for j in 2:
			var light := OmniLight3D.new()
			light.light_color = Color8(244, 246, 255)
			light.omni_range = 16.0
			light.light_energy = 1.3
			light.position = Vector3(hall.x * (0.25 + 0.5 * i), 7.5, hall.y * (0.25 + 0.5 * j))
			add_child(light)
			_hall_lamps.append(light)
	# Floodlight masts at the hall's corners, lighting the yards.
	_masts = Node3D.new()
	_masts.name = "Floodlights"
	add_child(_masts)
	for corner: Vector2 in [Vector2(-3, -3), Vector2(hall.x + 3, -3), Vector2(-3, hall.y + 3), Vector2(hall.x + 3, hall.y + 3)]:
		var top := Vector3(corner.x, 14.0, corner.y)
		_box(Vector3(0.45, 14.0, 0.45), Vector3(corner.x, 7.0, corner.y), post, _masts)
		_box(Vector3(2.4, 0.9, 0.4), top + Vector3(0, 0.2, 0), Materials.lamp_glow(), _masts)
		var spot := SpotLight3D.new()
		spot.light_color = FLOOD
		spot.light_energy = 6.0
		spot.spot_range = 70.0
		spot.spot_angle = 48.0
		spot.spot_attenuation = 0.6
		spot.position = top
		var yard := Vector3(corner.x + (8.0 if corner.x < hall.x / 2.0 else -8.0), 0, -20.0 if corner.y < 0 else hall.y + 20.0)
		_masts.add_child(spot)
		spot.look_at_from_position(top, yard, Vector3.UP)
		_floods.append(spot)
	_masts.visible = false
	show_darkness(0.0)


## Lamp posts of another yard, lit with the hall's (the harbour's quay).
func add_lamps(places: Array[Vector3]) -> void:
	for at in places:
		_box(Vector3(0.25, 8.0, 0.25), at + Vector3(0, 4.0, 0), Models.material(Color8(70, 74, 80)))
		_box(Vector3(1.2, 0.22, 1.2), at + Vector3(0, 8.0, 0), Materials.lamp_glow())
		var light := OmniLight3D.new()
		light.light_color = WARM
		light.omni_range = 26.0
		light.light_energy = 1.6
		light.position = at + Vector3(0, 7.4, 0)
		light.visible = false
		add_child(light)
		_yard_lamps.append(light)


## Each frame during a shift: the darkness at the simulated time, and whether the floodlights stand.
func sync(sim: Simulation, frac: float) -> void:
	var cfg := sim.config
	show_darkness(darkness_at(sim.clock_hour() + frac / 3600.0, cfg.sunrise_hour, cfg.sunset_hour))
	_masts.visible = sim.upgrades.get(Market.FLOODLIGHTS, 0) > 0
	for s in _floods:
		s.visible = _darkness > 0.2
	var lights_on := _darkness > 0.3
	for node in terminal.forklifts:
		var lamp := node.get_node_or_null("Headlight") as SpotLight3D
		if lamp == null:
			lamp = _headlight(node)
		lamp.visible = lights_on


func show_darkness(amount: float) -> void:
	if is_equal_approx(amount, _darkness):
		return
	_darkness = amount
	if weather_view:
		weather_view.darkness = amount
	Materials.set_night(amount)
	for light in _yard_lamps + _hall_lamps:
		light.visible = amount > 0.25
		light.light_energy = (1.6 if light in _yard_lamps else 1.3) * clampf((amount - 0.25) / 0.5, 0.0, 1.0)


## 0 by day .. 1 at night, with a twilight of TWILIGHT_H round sunset and sunrise.
static func darkness_at(hour: float, sunrise: float, sunset: float) -> float:
	hour = fposmod(hour, 24.0)
	var dusk := smoothstep(sunset - TWILIGHT_H / 2.0, sunset + TWILIGHT_H / 2.0, hour)
	var dawn := 1.0 - smoothstep(sunrise - TWILIGHT_H / 2.0, sunrise + TWILIGHT_H / 2.0, hour)
	return maxf(dusk, dawn)


func _headlight(forklift: Node3D) -> SpotLight3D:
	var lamp := SpotLight3D.new()
	lamp.name = "Headlight"
	lamp.light_color = Color8(255, 246, 220)
	lamp.light_energy = 3.0
	lamp.spot_range = 9.0
	lamp.spot_angle = 34.0
	lamp.position = Vector3(0, 1.8, 0.8)
	lamp.rotation = Vector3(-0.35, PI, 0)  # forwards (+z) and a little down
	forklift.add_child(lamp)
	return lamp


func _box(size: Vector3, at: Vector3, material: Material, parent: Node3D = null) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	(parent if parent else self).add_child(node)
