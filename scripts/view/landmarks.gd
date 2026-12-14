class_name Landmarks
extends RefCounted
## The city's buildings, parks and waterfront, built from simple low-poly shapes plus the
## city, props and fountain packs. Each kind has its own function, so a real model can replace
## it later. Repeated shapes go through the shared Instancer; signs and the lake are real nodes.

const BUILDING_COLOURS := [
	Color8(222, 210, 188), Color8(196, 206, 214), Color8(232, 190, 160), Color8(206, 178, 150),
	Color8(176, 196, 186), Color8(226, 222, 206), Color8(200, 160, 140),
]
const GLASS := Color8(70, 120, 170)
const GLASS_DARK := Color8(52, 74, 98)
const ROOF := Color8(84, 88, 96)
const HOUSE_BLOCKS := ["Block_2", "Block_4", "Block_3"]
const TREES := ["Block_4/Trees/Firtree", "Block_4/Trees/Firtree_1", "Block_4/Trees/Firtree_2", "Block_4/Trees/Firtree_4", "Block_4/Trees/Firtree_47"]
const CARS := ["Cars/CAR_03", "Cars/Car_04", "Cars/CAR_03_2", "Cars/Car_04_3", "Cars/CAR_03_1_2"]

const LIGHTHOUSE := "res://assets/fab/lighthouse/scene.gltf"
const FACADE_TEXTURES := {"brick": "brick", "school": "brick"}  ## bodies that get a wall texture

var root: Node3D
var inst: Instancer
var fire_station := Rect2()  ## the fire station's lot; the player clicks it to call the brigade
var fire_engine_home := Vector3.ZERO  ## where the fire engine stands, facing the street (+z)
var hospital := Rect2()  ## the hospital's lot; clicked to call the ambulance
var ambulance_home := Vector3.ZERO  ## the ambulance bay in front of it
var police := Rect2()  ## the police station's lot; clicked to call the police
var police_home := Vector3.ZERO  ## where the patrol car waits
var rng: RandomNumberGenerator
var _colours := {}  ## box key -> colour, for the facades


func _init(parent: Node3D, instancer: Instancer, random: RandomNumberGenerator) -> void:
	root = parent
	inst = instancer
	rng = random


func register_templates() -> void:
	for i in BUILDING_COLOURS.size():
		inst.register_box("wall%d" % i, Models.material(BUILDING_COLOURS[i]))
		_colours["wall%d" % i] = BUILDING_COLOURS[i]
	var colours := {
		"glass": GLASS, "glass_dark": GLASS_DARK, "roof": ROOF, "white": Color8(244, 244, 240),
		"red": Color8(200, 40, 40), "navy": Color8(30, 46, 90), "school": Color8(232, 168, 64),
		"brick": Color8(170, 70, 56), "lot": Color8(64, 66, 70), "park": Color8(116, 170, 86),
		"path": Color8(204, 202, 196), "sand": Color8(222, 204, 150), "wood": Color8(150, 106, 66),
		"court_green": Color8(70, 150, 80), "court_red": Color8(180, 76, 60), "bus": Color8(246, 196, 30),
		"dark": Color8(40, 42, 48), "blue_toy": Color8(50, 120, 220), "orange_toy": Color8(240, 120, 30),
	}
	for key in colours:
		inst.register_box(key, Models.material(colours[key]))
		_colours[key] = colours[key]
	_colours["brick"] = Color8(255, 236, 226)  # the brick texture brings its own colour
	_colours["school"] = Color8(255, 214, 150)
	inst.register_box("lawn", Materials.ground("lawn", Color8(225, 255, 190), 0.16))
	inst.register_box("stone", Materials.surface("stone", Color.WHITE, 0.2))
	_register_round_trees()
	_register_mesh("disc_asphalt", _cylinder(1.0, 1.0), Color8(60, 62, 66))
	_register_mesh("disc_grass", _cylinder(1.0, 1.0), Color8(110, 168, 84))
	for block in HOUSE_BLOCKS:
		inst.register(block, Models.city(block))
	for tree in TREES:
		inst.register(tree, Models.city(tree))
	for car in CARS:
		inst.register(car, _lengthwise(Models.city(car)))
	var police := _lengthwise(Models.city("Cars/Car_04"))
	for mesh: MeshInstance3D in police.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = Models.material(Color8(30, 46, 90))
	inst.register("police_car", police)
	for prop in ["Light", "BusStop", "ParkBenchLong", "ParkBenchShort", "TrashCanLarge", "FireHydrant", "PostBox", "Dumpster"]:
		inst.register(prop, Models.prop(prop))
	inst.register("fountain", Models.fountain(1.0))


## Fills one city block with a kind of landmark (see WorldMap._kind).
func block(lot: Rect2, kind: String) -> void:
	match kind:
		"bizcorp": _bizcorp(lot)
		"park": _park(lot, true)
		"offices": _offices(lot)
		"mall": _mall(lot)
		"hospital": _hospital(lot)
		"fire_station": _fire_station(lot)
		"police": _police(lot)
		"police_park": _police_park(lot)
		"school": _school(lot)
		"houses": _houses(lot)
		"playground": _playground(lot)
		"waterfront": _waterfront(lot)
		_: _apartments(lot)


func tree(at: Vector3, scale := 1.0) -> void:
	var key: String = TREES[rng.randi_range(0, TREES.size() - 1)]
	if rng.randf() < 0.75:  # mostly round, leafy trees, like the reference
		key = "round_tree%d" % rng.randi_range(0, 2)
	var s := rng.randf_range(0.8, 1.3) * scale
	inst.add(key, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), at), 0.0, 0.0, true)


# ------------------------------------------------------------------ landmarks


## The BIZCORP glass tower: 100 m, on a podium, with a helipad and its name near the top.
func _bizcorp(lot: Rect2) -> void:
	_base(lot, "path")
	var c := _centre(lot)
	_building(c, Vector3(56, 8, 48), "glass_dark")
	_building(c + Vector3(0, 8, 0), Vector3(34, 92, 30), "glass", "white")
	_helipad(c + Vector3(0, 100.6, 0), 11.0)
	_sign("BIZCORP", c + Vector3(0, 90, 15.4), 0.0, 26.0, GLASS_DARK, 3.4)
	_sign("BIZCORP", c + Vector3(17.4, 90, 0), PI / 2.0, 22.0, GLASS_DARK, 3.4)
	_trees_round(lot, 10)


func _offices(lot: Rect2) -> void:
	_base(lot, "path")
	var n := 3
	for i in n:
		var w := lot.size.x / n
		var at := Vector3(lot.position.x + w * (i + 0.5), 0, lot.get_center().y + rng.randf_range(-10, 10))
		var h := rng.randf_range(24.0, 56.0)
		_building(at, Vector3(w * 0.62, h, lot.size.y * 0.5), _wall(), "glass")
	_trees_round(lot, 8)


## The MEGA MALL: wide two-storey building on the north half, parking on the south half.
func _mall(lot: Rect2) -> void:
	_base(lot, "lot")
	var depth := lot.size.y * 0.5
	var at := Vector3(lot.get_center().x, 0, lot.position.y + depth / 2.0 + 4.0)
	var size := Vector3(lot.size.x * 0.85, 16.0, depth)
	_building(at, size, "wall3", "glass", 6.0)
	inst.add_box("glass", at + Vector3(0, 0, size.z / 2.0 + 0.1), Vector3(24, 10, 0.4))
	_sign("MEGA MALL", at + Vector3(0, 13.0, size.z / 2.0 + 0.4), 0.0, 30.0, Color8(30, 60, 140), 2.6)
	_parking(Rect2(lot.position.x + 6, at.z + size.z / 2.0 + 10.0, lot.size.x - 12, lot.end.y - at.z - size.z / 2.0 - 14.0), 0.7)


## The HOSPITAL: white block with a red cross, a rooftop helipad, ambulances and parking.
func _hospital(lot: Rect2) -> void:
	_base(lot, "path")
	var at := Vector3(lot.get_center().x, 0, lot.position.y + lot.size.y * 0.35)
	var size := Vector3(lot.size.x * 0.7, 26.0, lot.size.y * 0.42)
	_building(at, size, "white", "glass")
	_building(at + Vector3(-size.x * 0.35, 0, size.z * 0.6), Vector3(size.x * 0.3, 14.0, size.z * 0.5), "white", "glass")
	_helipad(at + Vector3(size.x * 0.2, 26.6, 0), 9.0)
	var face := at + Vector3(size.x * 0.25, 18.0, size.z / 2.0 + 0.3)
	inst.add_box("red", face + Vector3(0, -3, 0), Vector3(2.2, 6.0, 0.3))
	inst.add_box("red", face + Vector3(0, -1.1, 0), Vector3(6.0, 2.2, 0.3))
	_sign("HOSPITAL", at + Vector3(-size.x * 0.1, 21.0, size.z / 2.0 + 0.4), 0.0, 24.0, Color8(200, 30, 40), 2.4)
	var bay := at + Vector3(size.x * 0.25, 0, size.z / 2.0 + 8.0)
	for i in 2:
		_ambulance(bay + Vector3(i * 4.0, 0, 0))
	hospital = lot
	ambulance_home = bay + Vector3(-4.5, 0, 0)  # Responders' ambulance stands beside the parked two
	_parking(Rect2(lot.position.x + 6, lot.end.y - 30, lot.size.x - 12, 26), 0.5)


func _fire_station(lot: Rect2) -> void:
	_base(lot, "lot")
	var at := Vector3(lot.get_center().x, 0, lot.get_center().y - 8.0)
	var size := Vector3(lot.size.x * 0.6, 12.0, lot.size.y * 0.45)
	_building(at, size, "brick", "glass_dark", 4.0)
	for i in 3:
		var door := at + Vector3((i - 1) * size.x * 0.28, 0, size.z / 2.0 + 0.1)
		inst.add_box("red", door, Vector3(size.x * 0.2, 6.0, 0.3))
	_sign("FIRE STATION", at + Vector3(0, 9.0, size.z / 2.0 + 0.4), 0.0, 26.0, Color8(160, 20, 20), 2.2)
	# The engine itself is FireBrigade's: it stands here until the player calls it out.
	fire_station = lot
	fire_engine_home = at + Vector3(size.x * 0.28, 0, size.z / 2.0 + 7.0)
	inst.add_box("white", fire_engine_home, Vector3(4.0, 0.03, 11.0), 0.0, 0.0, 0.0, false)
	_trees_round(lot, 6)


func _police(lot: Rect2) -> void:
	_base(lot, "path")
	var at := Vector3(lot.get_center().x, 0, lot.get_center().y - 6.0)
	var size := Vector3(lot.size.x * 0.6, 14.0, lot.size.y * 0.42)
	_building(at, size, "navy", "glass", 4.0)
	inst.add_box("navy", at + Vector3(-size.x * 0.3, 14, 0), Vector3(8, 8, 8))  # tower with the badge
	_sign("POLICE", at + Vector3(0, 10.5, size.z / 2.0 + 0.4), 0.0, 20.0, Color8(20, 32, 70), 2.6)
	for i in 4:
		var car := at + Vector3(-size.x * 0.4 + i * 5.0, 0, size.z / 2.0 + 10.0)
		inst.add("police_car", Transform3D(Basis(Vector3.UP, PI / 2.0), car))
	police = lot
	police_home = at + Vector3(-size.x * 0.4 + 4 * 5.0, 0, size.z / 2.0 + 10.0)  # Responders' patrol car
	_trees_round(lot, 8)


## The picture's west side: a park with a fountain by the lake, and the POLICE station beside it.
func _police_park(lot: Rect2) -> void:
	var split := lot.position.x + lot.size.x * 0.45
	_park(Rect2(lot.position, Vector2(split - lot.position.x, lot.size.y)), true)
	_police(Rect2(split, lot.position.y, lot.end.x - split, lot.size.y))


## The SCHOOL: L-shaped three-storey building, football and basketball courts, buses.
func _school(lot: Rect2) -> void:
	_base(lot, "lawn")
	var at := Vector3(lot.position.x + lot.size.x * 0.3, 0, lot.position.y + lot.size.y * 0.3)
	_building(at, Vector3(lot.size.x * 0.45, 12.0, lot.size.y * 0.28), "school", "glass_dark", 4.0)
	_building(at + Vector3(-lot.size.x * 0.12, 0, lot.size.y * 0.25), Vector3(lot.size.x * 0.2, 12.0, lot.size.y * 0.3), "school", "glass_dark", 4.0)
	_sign("SCHOOL", at + Vector3(0, 9.0, lot.size.y * 0.14 + 0.4), 0.0, 18.0, Color8(130, 70, 20), 2.4)
	var courts := Vector3(lot.position.x + lot.size.x * 0.75, 0, lot.position.y + lot.size.y * 0.32)
	_court(courts, Vector2(32, 20), "court_green")
	_court(courts + Vector3(0, 0, 30), Vector2(28, 16), "court_red")
	for i in 3:
		_bus(Vector3(lot.position.x + 12 + i * 5.0, 0, lot.end.y - 12), PI / 2.0)


## Suburban houses from the city pack, with gardens and trees.
func _houses(lot: Rect2) -> void:
	_base(lot, "lawn")
	var cols := maxi(1, int(lot.size.x / 26.0))
	var rows := maxi(1, int(lot.size.y / 26.0))
	for i in cols:
		for j in rows:
			var at := Vector3(lot.position.x + lot.size.x * (i + 0.5) / cols, 0, lot.position.y + lot.size.y * (j + 0.5) / rows)
			if rng.randf() < 0.15:
				tree(at)
				continue
			var key: String = HOUSE_BLOCKS[rng.randi_range(0, HOUSE_BLOCKS.size() - 1)]
			inst.add(key, Transform3D(Basis(Vector3.UP, rng.randi_range(0, 3) * PI / 2.0), at))
	_trees_round(lot, 10)


func _apartments(lot: Rect2) -> void:
	_base(lot, "lawn")
	var n := 2 if lot.size.x < 90 else 3
	for i in n:
		var w := lot.size.x / n
		var at := Vector3(lot.position.x + w * (i + 0.5), 0, lot.get_center().y + rng.randf_range(-8, 8))
		var size := Vector3(w * rng.randf_range(0.5, 0.7), rng.randf_range(18.0, 42.0), lot.size.y * rng.randf_range(0.35, 0.55))
		_building(at, size, _wall(), "glass_dark")
	_trees_round(lot, 12)
	_props_along(lot, 3)


func _park(lot: Rect2, fountain: bool) -> void:
	_base(lot, "lawn")
	var c := _centre(lot)
	inst.add_box("path", c + Vector3(0, 0.0, 0), Vector3(lot.size.x, 0.1, 5.0), 0.0, 0.0, 0.0, false)
	inst.add_box("path", c + Vector3(0, 0.0, 0), Vector3(5.0, 0.1, lot.size.y), 0.0, 0.0, 0.0, false)
	if fountain:
		inst.add_box("path", c, Vector3(26, 0.11, 26), 0.0, 0.0, 0.0, false)
		inst.add("fountain", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 14.0), c + Vector3(0, 0.1, 0)))
	for n in int(lot.get_area() / 500.0):
		var p := Vector3(rng.randf_range(lot.position.x + 4, lot.end.x - 4), 0, rng.randf_range(lot.position.y + 4, lot.end.y - 4))
		if absf(p.x - c.x) > 6 and absf(p.z - c.z) > 6 and p.distance_to(c) > 16:
			tree(p)
	for sgn: float in [-1.0, 1.0]:
		inst.add("ParkBenchLong", Transform3D(Basis.IDENTITY, c + Vector3(sgn * 18.0, 0.1, 4.5)))
		inst.add("Light", Transform3D(Basis.IDENTITY, c + Vector3(sgn * 15.0, 0.1, -4.0)))
		inst.add("TrashCanLarge", Transform3D(Basis.IDENTITY, c + Vector3(sgn * 20.0, 0.1, -3.5)))


## Playground with slides and swings, a fountain, benches and trees.
func _playground(lot: Rect2) -> void:
	_park(lot, true)
	var c := _centre(lot) + Vector3(-lot.size.x * 0.25, 0, lot.size.y * 0.22)
	inst.add_box("sand", c, Vector3(22, 0.12, 16), 0.0, 0.0, 0.0, false)
	for i in 2:  # slides: tower and chute
		var s := c + Vector3(-6 + i * 12, 0, -2)
		inst.add_box("blue_toy", s, Vector3(2.5, 3.0, 2.5))
		inst.add_box("orange_toy", s + Vector3(2.8, 1.2, 0), Vector3(4.0, 0.25, 1.2), deg_to_rad(0.0))
	var swing := c + Vector3(0, 0, 5)
	for dx: float in [-3.0, 3.0]:
		inst.add_box("red", swing + Vector3(dx, 0, 0), Vector3(0.25, 3.2, 0.25))
	inst.add_box("red", swing + Vector3(0, 3.2, 0), Vector3(6.4, 0.25, 0.25))


## Promenade along the lake shore: paving, trees, benches.
func _waterfront(lot: Rect2) -> void:
	var land := lot
	var shore: float = (root as WorldMap).lake_z + 6.0
	if land.position.y < shore:
		land.size.y = land.end.y - shore
		land.position.y = shore
	if land.size.y < 10.0:
		return
	_houses(land) if land.size.y > 40.0 else _base(land, "path")


# ------------------------------------------------------------------ lake, roundabouts


## The lake in the north-west corner, its shore, the arched bridge carrying the north main
## road over it, a lighthouse island, a yacht and a pier.
func lake(area: Rect2, road_z: float, road_half: float) -> void:
	var water := Materials.water()
	var sand := Models.material(Color8(222, 204, 150))
	var corner := minf(40.0, area.size.x * 0.25)
	var body := Rect2(area.position, area.size - Vector2(0, corner))
	var tail := Rect2(area.position.x, area.end.y - corner, area.size.x - corner, corner)
	var round_at := Vector3(area.end.x - corner, 0, area.end.y - corner)
	for pass_ in [[sand, 4.0, -0.16], [water, 0.0, -0.1]]:
		var mat: Material = pass_[0]
		var grow: float = pass_[1]
		var top: float = pass_[2]
		for r in [body, tail]:
			var g: Rect2 = r.grow(grow)
			_mesh_box(Vector3(g.get_center().x, top - 0.05, g.get_center().y), Vector3(g.size.x, 0.1, g.size.y), mat)
		var disc := MeshInstance3D.new()
		disc.mesh = _cylinder(corner + grow, 0.1)
		disc.material_override = mat
		disc.position = round_at + Vector3(0, top - 0.05, 0)
		root.add_child(disc)
	_bridge(area, road_z, road_half)
	# The lake opens to the sea in the west.
	var sea := Rect2(area.position.x - 700.0, area.position.y - 500.0, 700.0, area.size.y + 500.0)
	_mesh_box(Vector3(sea.get_center().x, -0.15, sea.get_center().y), Vector3(sea.size.x, 0.1, sea.size.y), water)
	_mesh_box(Vector3(sea.get_center().x, -0.21, sea.end.y + 2.0), Vector3(sea.size.x, 0.1, 4.0), sand)
	# North of the road the lighthouse island, yachts and a pier; the harbour's quay lies south of it.
	_lighthouse(Vector3(area.position.x + area.size.x * 0.45, 0, area.position.y + area.size.y * 0.3))
	_yacht(Vector3(area.position.x + area.size.x * 0.8, 0, area.position.y + area.size.y * 0.25), deg_to_rad(40), 0.6)
	_yacht(Vector3(area.position.x + area.size.x * 0.6, 0, area.position.y + area.size.y * 0.47), deg_to_rad(-25), 0.8)
	_pier(Vector3(area.end.x, 0, area.position.y + area.size.y * 0.36), minf(70.0, area.size.x * 0.25))


func _bridge(area: Rect2, road_z: float, road_half: float) -> void:
	var x0 := area.position.x + 60.0
	var x1 := area.end.x - 6.0
	for side: float in [-1.0, 1.0]:
		var z := road_z + side * (road_half + 4.2)
		inst.add_box("white", Vector3((x0 + x1) / 2.0, 0.1, z), Vector3(x1 - x0, 1.1, 0.3))
		# The arch: a white semicircle of short beams, with hangers down to the deck.
		var span := x1 - x0
		var rise := minf(24.0, span * 0.4)
		var steps := 24
		for i in steps:
			var t0 := float(i) / steps
			var t1 := float(i + 1) / steps
			var a := Vector3(x0 + span * t0, sin(PI * t0) * rise, z)
			var b := Vector3(x0 + span * t1, sin(PI * t1) * rise, z)
			var mid := (a + b) / 2.0
			var length := a.distance_to(b)
			var basis := Basis(Vector3.BACK, atan2(b.y - a.y, b.x - a.x)).scaled_local(Vector3(length + 0.4, 1.2, 1.2))
			inst.add("white", Transform3D(basis, mid))
			if i % 2 == 0 and i > 0:
				inst.add_box("white", Vector3(a.x, 0.0, z), Vector3(0.25, a.y, 0.25))


func _lighthouse(at: Vector3) -> void:
	for ring in [[18.0, -0.13, "stone"], [13.0, -0.05, "grass"]]:
		var disc := MeshInstance3D.new()
		disc.mesh = _cylinder(ring[0], 0.3)
		disc.material_override = Materials.surface("stone", Color.WHITE, 0.2) if ring[2] == "stone" else Materials.ground("lawn", Color8(225, 255, 190), 0.16)
		disc.position = at + Vector3(0, ring[1], 0)
		root.add_child(disc)
	var model := Models.scene(LIGHTHOUSE)
	var height := Models.bounds(model).size.y
	model.scale = Vector3.ONE * (24.0 / height)
	model.rotation.x = PI  # the pack's model stands on its lamp room
	var holder := Node3D.new()
	holder.add_child(model)
	var tower := Models.pivot(holder)
	tower.position = at + Vector3(0, 0.1, 0)
	tower.rotation.y = PI * 0.75
	root.add_child(tower)


func _yacht(at: Vector3, yaw: float, scale := 1.0) -> void:
	var boat := Node3D.new()
	boat.position = at
	boat.rotation.y = yaw
	boat.scale = Vector3.ONE * scale
	root.add_child(boat)
	var white := Models.material(Color8(248, 248, 246))
	var dark := Models.material(Color8(40, 52, 70))
	_mesh_box(Vector3(0, 0.6, 0), Vector3(16, 1.8, 5.0), white, boat)
	var bow := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(5.0, 4.0, 1.8)
	bow.mesh = prism
	bow.material_override = white
	bow.rotation_degrees = Vector3(90, 0, -90)
	bow.position = Vector3(10, 0.6, 0)
	boat.add_child(bow)
	_mesh_box(Vector3(-1, 2.2, 0), Vector3(9, 1.6, 4.0), white, boat)
	_mesh_box(Vector3(-1, 2.2, 0), Vector3(9.1, 0.7, 4.1), dark, boat)
	_mesh_box(Vector3(-2, 3.6, 0), Vector3(5, 1.2, 3.4), white, boat)


func _pier(shore: Vector3, length: float) -> void:
	var deck := shore + Vector3(-length / 2.0, 0.5, 0)
	inst.add_box("wood", deck, Vector3(length, 0.3, 5.0))
	var x := shore.x - 4.0
	while x > shore.x - length:
		for dz: float in [-2.3, 2.3]:
			inst.add_box("wood", Vector3(x, -0.3, shore.z + dz), Vector3(0.4, 1.2, 0.4))
		x -= 6.0
	inst.add("ParkBenchLong", Transform3D(Basis(Vector3.UP, PI / 2.0), shore + Vector3(-length + 3.0, 0.8, 0)))


## A roundabout over a junction: asphalt ring and a planted island with a fountain.
func roundabout(at: Vector3) -> void:
	inst.add("disc_asphalt", Transform3D(Basis.IDENTITY.scaled(Vector3(19, 0.3, 19)), at + Vector3(0, -0.08, 0)), 0.0, 0.0, false)
	inst.add("disc_grass", Transform3D(Basis.IDENTITY.scaled(Vector3(8, 0.5, 8)), at + Vector3(0, 0.0, 0)), 0.0, 0.0, false)
	inst.add("fountain", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 6.0), at + Vector3(0, 0.25, 0)))


# ------------------------------------------------------------------ pieces


## A building: body, a band of windows on every floor, a roof cap.
func _building(at: Vector3, size: Vector3, body: String, windows := "glass_dark", floor_height := 3.6) -> void:
	var key := "facade %s %s %.1f" % [body, windows, floor_height]
	if not inst.has(key):
		var curtain := body == "glass" or body == "glass_dark"
		var glass: Color = _colours[windows] if not curtain else (GLASS if body == "glass" else GLASS_DARK)
		inst.register_box(key, Materials.facade(_colours[body], glass, floor_height, curtain, FACADE_TEXTURES.get(body, "")))
	inst.add_box(key, at, size)
	inst.add_box("roof", at + Vector3(0, size.y, 0), Vector3(size.x + 0.5, 0.6, size.z + 0.5))
	# Rooftop plant on taller blocks, as in the reference.
	if size.y > 14.0 and size.x > 14.0 and size.z > 14.0:
		inst.add_box("dark", at + Vector3(size.x * 0.2, size.y + 0.6, -size.z * 0.15), Vector3(4.0, 1.8, 3.0))


func _helipad(at: Vector3, radius: float) -> void:
	inst.add_box("dark", at, Vector3(radius * 2, 0.2, radius * 2), 0.0, 0.0, 0.0, false)
	inst.add_box("white", at + Vector3(-2.2, 0.2, 0), Vector3(0.8, 0.05, 6.0), 0.0, 0.0, 0.0, false)
	inst.add_box("white", at + Vector3(2.2, 0.2, 0), Vector3(0.8, 0.05, 6.0), 0.0, 0.0, 0.0, false)
	inst.add_box("white", at + Vector3(0, 0.2, 0), Vector3(4.4, 0.05, 0.8), 0.0, 0.0, 0.0, false)


func _parking(area: Rect2, fill: float) -> void:
	inst.add_box("lot", Vector3(area.get_center().x, -0.2, area.get_center().y), Vector3(area.size.x, 0.22, area.size.y), 0.0, 0.0, 0.0, false)
	var row_z := area.position.y + 4.0
	while row_z < area.end.y - 3.0:
		var x := area.position.x + 2.0
		while x < area.end.x - 2.0:
			inst.add_box("white", Vector3(x, 0.02, row_z), Vector3(0.12, 0.02, 5.0), 0.0, 0.0, 0.0, false)
			if rng.randf() < fill:
				var car: String = CARS[rng.randi_range(0, CARS.size() - 1)]
				inst.add(car, Transform3D(Basis(Vector3.UP, PI / 2.0 + PI * rng.randi_range(0, 1)), Vector3(x + 1.4, 0.02, row_z)))
			x += 2.8
		row_z += 13.0


func _court(at: Vector3, size: Vector2, key: String) -> void:
	inst.add_box(key, at, Vector3(size.x, 0.12, size.y), 0.0, 0.0, 0.0, false)
	for edge in [Vector3(0, 0, -size.y / 2.0 + 0.5), Vector3(0, 0, size.y / 2.0 - 0.5)]:
		inst.add_box("white", at + edge + Vector3(0, 0.12, 0), Vector3(size.x - 1, 0.02, 0.15), 0.0, 0.0, 0.0, false)
	for edge in [Vector3(-size.x / 2.0 + 0.5, 0, 0), Vector3(0, 0, 0), Vector3(size.x / 2.0 - 0.5, 0, 0)]:
		inst.add_box("white", at + edge + Vector3(0, 0.12, 0), Vector3(0.15, 0.02, size.y - 1), 0.0, 0.0, 0.0, false)


func _bus(at: Vector3, yaw: float) -> void:
	inst.add_box("bus", at, Vector3(10.5, 3.0, 2.5), yaw)
	inst.add_box("glass_dark", at + Vector3(0, 1.6, 0), Vector3(2.55, 0.9, 10.0) if absf(yaw - PI / 2.0) < 0.1 else Vector3(10.0, 0.9, 2.55))


func _ambulance(at: Vector3) -> void:
	inst.add_box("white", at, Vector3(2.3, 2.6, 5.6))
	inst.add_box("red", at + Vector3(0, 1.2, 0), Vector3(2.35, 0.3, 5.65))
	inst.add_box("glass_dark", at + Vector3(0, 1.8, 2.4), Vector3(2.2, 0.7, 0.9))


func _fire_truck(at: Vector3) -> void:
	inst.add_box("red", at, Vector3(2.6, 3.0, 9.0))
	inst.add_box("white", at + Vector3(0, 3.0, -0.5), Vector3(0.5, 0.4, 7.0))
	inst.add_box("glass_dark", at + Vector3(0, 1.9, 4.0), Vector3(2.5, 0.8, 1.1))


func _base(lot: Rect2, key: String) -> void:
	inst.add_box(key, Vector3(lot.get_center().x, -0.2, lot.get_center().y), Vector3(lot.size.x, 0.27, lot.size.y), 0.0, 0.0, 0.0, false)


func _trees_round(lot: Rect2, count: int) -> void:
	for n in count:
		var t := float(n) / count
		var p: Vector2
		match n % 4:
			0: p = Vector2(lot.position.x + lot.size.x * t, lot.position.y + 3)
			1: p = Vector2(lot.position.x + lot.size.x * t, lot.end.y - 3)
			2: p = Vector2(lot.position.x + 3, lot.position.y + lot.size.y * t)
			_: p = Vector2(lot.end.x - 3, lot.position.y + lot.size.y * t)
		tree(Vector3(p.x, 0.07, p.y))


## Bins, hydrants and post boxes along a block's front.
func _props_along(lot: Rect2, count: int) -> void:
	var kinds := ["TrashCanLarge", "FireHydrant", "PostBox"]
	for n in count:
		var x := lot.position.x + lot.size.x * (n + 0.5) / count
		inst.add(kinds[n % kinds.size()], Transform3D(Basis.IDENTITY, Vector3(x, 0.07, lot.end.y - 1.2)))


func _sign(text: String, at: Vector3, yaw: float, width: float, colour: Color, height := 2.4) -> void:
	var holder := Node3D.new()
	holder.position = at
	holder.rotation.y = yaw
	root.add_child(holder)
	_mesh_box(Vector3.ZERO, Vector3(width, height, 0.3), Models.material(colour), holder)
	var label := Label3D.new()
	label.text = text
	label.font_size = 200
	label.pixel_size = height / 300.0
	label.outline_size = 0
	label.position = Vector3(0, 0, 0.17)
	holder.add_child(label)


func _centre(lot: Rect2) -> Vector3:
	return Vector3(lot.get_center().x, 0, lot.get_center().y)


func _wall() -> String:
	return "wall%d" % rng.randi_range(0, BUILDING_COLOURS.size() - 1)


## Turns a model so its long side runs along X (so parked cars line up).
func _lengthwise(model: Node3D) -> Node3D:
	var size := Models.bounds(model).size
	if size.z > size.x:
		var holder := Node3D.new()
		holder.add_child(model)
		holder.rotation.y = PI / 2.0
		return Models.pivot(holder)
	return model


## Three round, low-poly trees: a trunk and a crown of faceted spheres with the foliage shader.
func _register_round_trees() -> void:
	var leaves := Materials.foliage(Color8(70, 140, 48), Color8(128, 178, 58))
	var bark := Models.material(Color8(110, 78, 52))
	var crowns := [[[0, 6.0, 0, 3.2]], [[0, 5.4, 0, 2.6], [0.9, 7.4, 0.4, 2.0]], [[0, 5.0, 0, 2.4], [-1.2, 6.6, 0.3, 2.1], [1.0, 7.0, -0.6, 1.8]]]
	for i in crowns.size():
		var tree_node := Node3D.new()
		var trunk := MeshInstance3D.new()
		var trunk_mesh := CylinderMesh.new()
		trunk_mesh.top_radius = 0.22
		trunk_mesh.bottom_radius = 0.32
		trunk_mesh.height = 4.6
		trunk_mesh.radial_segments = 6
		trunk.mesh = trunk_mesh
		trunk.material_override = bark
		trunk.position.y = 2.3
		tree_node.add_child(trunk)
		for c in crowns[i]:
			var crown := MeshInstance3D.new()
			var ball := SphereMesh.new()
			ball.radius = c[3]
			ball.height = c[3] * 1.8
			ball.radial_segments = 8
			ball.rings = 5
			crown.mesh = ball
			crown.material_override = leaves
			crown.position = Vector3(c[0], c[1], c[2])
			tree_node.add_child(crown)
		inst.register("round_tree%d" % i, tree_node)


func _cylinder(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 32
	return mesh


func _register_mesh(key: String, mesh: Mesh, colour: Color) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = Models.material(colour)
	var holder := Node3D.new()
	holder.add_child(node)
	inst.register(key, holder)


func _mesh_box(at: Vector3, size: Vector3, material: Material, parent: Node3D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	(parent if parent else root).add_child(node)
	return node
