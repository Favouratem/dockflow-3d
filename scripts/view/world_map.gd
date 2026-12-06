class_name WorldMap
extends Node3D
## The 4 km x 4 km world around the terminal, generated from a fixed seed (same map every run).
##
##  - Four highways (14 m, four lanes) frame the terminal site and run to the map edges.
##    Inbound trucks use the north highway from the west edge; outbound trucks leave on the
##    south highway to the east edge (see TruckTraffic).
##  - A street grid (7 m roads, 170 m blocks) out to 1.3 km from the terminal:
##    other industry within 600 m, city blocks beyond.
##  - Open land (fields and woods) from there to the map edge.
##
## Scenery only: nothing here takes part in the simulation.

const SIZE := 4000.0
const BLOCK := 170.0  ## street grid spacing
const CITY_REACH := 1300.0  ## grid and city out to this far (Chebyshev distance from the terminal)
const INDUSTRY_REACH := 600.0
const HIGHWAY_HALF := 7.0
const STREET_HALF := 3.5
const SIDEWALK := 3.0
const DETAIL_RANGE := 1400.0  ## camera distance beyond which city blocks become plain boxes
const TREE_RANGE := 5000.0
const SEED := 20261206

var layout: TerminalLayout
var centre: Vector3
var bounds: Rect2  ## the map, in world X/Z
var site: Rect2
var north_z: float  ## highway centre lines
var south_z: float
var west_x: float
var east_x: float

var _rng := RandomNumberGenerator.new()
var _streets: Array[Dictionary] = []  ## {ew, at, half, from, to}
var _inst := Instancer.new(800.0)
var _block_sizes := {}


func build(terminal: TerminalLayout) -> void:
	layout = terminal
	for child in get_children():
		child.queue_free()
	_rng.seed = SEED
	centre = layout.center()
	bounds = Rect2(centre.x - SIZE / 2.0, centre.z - SIZE / 2.0, SIZE, SIZE)
	site = Surroundings.site_rect(layout)
	north_z = site.position.y - SIDEWALK - HIGHWAY_HALF
	south_z = site.end.y + SIDEWALK + HIGHWAY_HALF
	west_x = site.position.x - 30.0 - SIDEWALK - HIGHWAY_HALF
	east_x = site.end.x + 30.0 + SIDEWALK + HIGHWAY_HALF
	_register_templates()
	_ground()
	_plan_streets()
	_pave_streets()
	_fill_blocks()
	_open_land()
	var drawn := _inst.build(self)
	print("world map: %d instances" % drawn)


## Lane centre on a highway for a truck driving east (or west). Traffic keeps to the right.
func lane_z(highway_z: float, eastbound: bool) -> float:
	return highway_z + (5.25 if eastbound else -5.25)


# ------------------------------------------------------------------ templates


func _register_templates() -> void:
	var road_textures := Models.ROADS + "Textures/"
	_inst.register_box("asphalt", _textured(road_textures + "T_Street_Asphalt_BC.png", 0.25))
	_inst.register_box("paving", _textured(road_textures + "T_Street_Paving_BC.png", 0.33))
	_inst.register_box("grass", Models.material(Surroundings.GRASS))
	_inst.register_box("park", Models.material(Color8(122, 168, 92)))
	_inst.register_box("yard", Models.material(Surroundings.ASPHALT))
	_inst.register_box("white", Models.material(Color8(235, 235, 225)))
	_inst.register_box("yellow", Models.material(Color8(240, 196, 40)))
	for i in FIELD_COLOURS.size():
		_inst.register_box("field%d" % i, Models.material(FIELD_COLOURS[i]))
	for i in BUILDING_COLOURS.size():
		_inst.register_box("building%d" % i, Models.material(BUILDING_COLOURS[i]))
	_inst.register_box("roof", Models.material(Color8(84, 88, 96)))
	_inst.register_box("dock", Models.material(Color8(52, 56, 62)))
	for block in CITY_BLOCKS:
		var model := Models.city(block)
		_block_sizes[block] = Models.bounds(model).size
		_inst.register(block, model)
	for tree in TREES:
		_inst.register(tree, Models.city(tree))
	for colour in ["White", "Gray", "Blue", "Red"]:
		_inst.register("truck_" + colour, Models.truck(colour))


const CITY_BLOCKS := ["Block_1", "Block_2", "Block_3", "Block_4"]
const TREES := ["Block_4/Trees/Firtree", "Block_4/Trees/Firtree_1", "Block_4/Trees/Firtree_2", "Block_4/Trees/Firtree_4", "Block_4/Trees/Firtree_47"]
const FIELD_COLOURS := [
	Color8(126, 160, 74), Color8(150, 172, 84), Color8(196, 180, 96),
	Color8(170, 140, 88), Color8(110, 140, 70), Color8(210, 196, 120),
]
const BUILDING_COLOURS := [
	Color8(214, 204, 186), Color8(186, 196, 206), Color8(226, 186, 160),
	Color8(170, 176, 186), Color8(200, 210, 196),
]


func _textured(path: String, scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(path)
	m.roughness = 0.9
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	return m


# ------------------------------------------------------------------ ground and streets


func _ground() -> void:
	var margin := 2500.0  # grass well past the edge, so the map never ends in the sky
	var size := Vector3(SIZE + margin * 2.0, 0.2, SIZE + margin * 2.0)
	_inst.add_box("grass", Vector3(centre.x, -0.4, centre.z), size, 0.0, 0.0, 0.0, false)


func _plan_streets() -> void:
	var xs: Array[float] = [west_x, east_x]
	var zs: Array[float] = [north_z, south_z]
	var x := west_x - BLOCK
	while x > centre.x - CITY_REACH:
		xs.append(x)
		x -= BLOCK
	x = east_x + BLOCK
	while x < centre.x + CITY_REACH:
		xs.append(x)
		x += BLOCK
	var z := north_z - BLOCK
	while z > centre.z - CITY_REACH:
		zs.append(z)
		z -= BLOCK
	z = south_z + BLOCK
	while z < centre.z + CITY_REACH:
		zs.append(z)
		z += BLOCK
	xs.sort()
	zs.sort()
	for line in zs:
		var highway := line == north_z or line == south_z
		_streets.append({
			"ew": true, "at": line, "half": HIGHWAY_HALF if highway else STREET_HALF,
			"from": bounds.position.x if highway else xs[0], "to": bounds.end.x if highway else xs[-1],
		})
	for line in xs:
		var highway := line == west_x or line == east_x
		_streets.append({
			"ew": false, "at": line, "half": HIGHWAY_HALF if highway else STREET_HALF,
			"from": bounds.position.y if highway else zs[0], "to": bounds.end.y if highway else zs[-1],
		})


## Streets running east-west are laid whole; north-south ones stop at every crossing.
## Sidewalks stop wherever a crossing street continues on their side.
func _pave_streets() -> void:
	for street in _streets:
		var crossings := _crossings(street)
		var at: float = street.at
		var half: float = street.half
		# Road surface.
		var cuts: Array = []
		if not street.ew:
			for c in crossings:
				cuts.append(Vector2(c.at - c.half, c.at + c.half))
		var start: float = street.from
		var finish: float = street.to
		for c in crossings:
			if absf(c.at - street.from) < 0.5:
				start = c.at - c.half
			if absf(c.at - street.to) < 0.5:
				finish = c.at + c.half
		for span in _spans(start, finish, cuts):
			_strip(street, "asphalt", span, 0.0, half * 2.0, -0.2, 0.2)
		# Markings, kept out of the junctions.
		var all_cuts: Array = []
		for c in crossings:
			all_cuts.append(Vector2(c.at - c.half - 1.0, c.at + c.half + 1.0))
		for span in _spans(street.from, street.to, all_cuts):
			if half > STREET_HALF:
				for off in [-0.15, 0.15]:
					_strip(street, "yellow", span, off, 0.12, 0.0, 0.02)
				for off in [-3.5, 3.5]:
					_dashes(street, span, off)
			else:
				_dashes(street, span, 0.0)
		# Sidewalks on both sides.
		for side in [-1.0, 1.0]:
			var side_cuts: Array = []
			for c in crossings:
				if (side < 0 and c.from < at - 0.5) or (side > 0 and c.to > at + 0.5):
					var reach: float = c.half + (0.0 if street.ew else SIDEWALK)
					side_cuts.append(Vector2(c.at - reach, c.at + reach))
			for span in _spans(start, finish, side_cuts):
				_strip(street, "paving", span, side * (half + SIDEWALK / 2.0), SIDEWALK, -0.2, 0.26, false)


func _crossings(street: Dictionary) -> Array:
	var found: Array = []
	for other in _streets:
		if other.ew == street.ew:
			continue
		var inside_other: bool = street.at >= other.from - 0.5 and street.at <= other.to + 0.5
		var inside_street: bool = other.at >= street.from - 0.5 and other.at <= street.to + 0.5
		if inside_other and inside_street:
			found.append(other)
	return found


## The parts of [start, finish] left after removing the cut intervals.
func _spans(start: float, finish: float, cuts: Array) -> Array:
	var spans: Array = [Vector2(start, finish)]
	for cut: Vector2 in cuts:
		var next: Array = []
		for s: Vector2 in spans:
			if cut.y <= s.x or cut.x >= s.y:
				next.append(s)
				continue
			if cut.x > s.x:
				next.append(Vector2(s.x, cut.x))
			if cut.y < s.y:
				next.append(Vector2(cut.y, s.y))
		spans = next
	return spans.filter(func(s: Vector2) -> bool: return s.y - s.x > 0.05)


## A box along a street: span is the stretch along it, offset is across it from the centre line.
func _strip(street: Dictionary, key: String, span: Vector2, offset: float, width: float, bottom: float, height: float, shadows := false) -> void:
	var length := span.y - span.x
	var mid := (span.x + span.y) / 2.0
	var at: Vector3
	var size: Vector3
	if street.ew:
		at = Vector3(mid, bottom, street.at + offset)
		size = Vector3(length, height, width)
	else:
		at = Vector3(street.at + offset, bottom, mid)
		size = Vector3(width, height, length)
	_inst.add_box(key, at, size, 0.0, 0.0, 0.0, shadows)


func _dashes(street: Dictionary, span: Vector2, offset: float) -> void:
	var pos := span.x + 2.0
	while pos + 3.0 < span.y:
		_strip(street, "white", Vector2(pos, pos + 3.0), offset, 0.15, 0.0, 0.02)
		pos += 9.0


# ------------------------------------------------------------------ blocks: industry and city


func _fill_blocks() -> void:
	var xs: Array = []
	var zs: Array = []
	var halves := {}
	for s in _streets:
		(zs if s.ew else xs).append(s.at)
		halves[("z%s" if s.ew else "x%s") % s.at] = s.half
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			var x0: float = xs[i] + halves["x%s" % xs[i]] + SIDEWALK
			var x1: float = xs[i + 1] - halves["x%s" % xs[i + 1]] - SIDEWALK
			var z0: float = zs[j] + halves["z%s" % zs[j]] + SIDEWALK
			var z1: float = zs[j + 1] - halves["z%s" % zs[j + 1]] - SIDEWALK
			if xs[i] == west_x and xs[i + 1] == east_x and zs[j] == north_z and zs[j + 1] == south_z:
				continue  # the terminal's own block
			var lot := Rect2(x0, z0, x1 - x0, z1 - z0)
			var mid := lot.get_center()
			var reach := maxf(absf(mid.x - centre.x), absf(mid.y - centre.z))
			if reach < INDUSTRY_REACH:
				_industry(lot)
			else:
				_city(lot)


## A neighbouring distribution centre: a yard, one or two sheds with dock doors, parked trailers.
func _industry(lot: Rect2) -> void:
	_inst.add_box("yard", Vector3(lot.get_center().x, -0.2, lot.get_center().y), Vector3(lot.size.x, 0.19, lot.size.y), 0.0, 0.0, 0.0, false)
	var columns := 2 if _rng.randf() < 0.6 else 1
	var rows := 2
	for k in columns * rows:
		var cell_w := lot.size.x / columns
		var cell_d := lot.size.y / rows
		var row := Rect2(lot.position.x + (k % columns) * cell_w, lot.position.y + floori(float(k) / columns) * cell_d, cell_w, cell_d)
		if _rng.randf() < 0.15:
			continue  # an empty plot
		var w := _rng.randf_range(0.5, 0.8) * row.size.x
		var d := _rng.randf_range(0.3, 0.45) * row.size.y
		var h := _rng.randf_range(7.0, 11.0)
		var at := Vector3(row.get_center().x, 0.0, row.position.y + 5.0 + d / 2.0)
		var colour := "building%d" % _rng.randi_range(0, BUILDING_COLOURS.size() - 1)
		_inst.add_box(colour, at, Vector3(w, h, d))
		_inst.add_box("roof", at + Vector3(0, h, 0), Vector3(w + 0.6, 0.5, d + 0.6))
		# Dock doors on the yard side, and some trailers backed up to them.
		var doors := int(w / 7.0)
		var dock_z := at.z + d / 2.0
		for n in doors:
			var x := at.x - w / 2.0 + 3.5 + n * 7.0
			_inst.add_box("dock", Vector3(x, 0.0, dock_z + 0.05), Vector3(4.0, 4.4, 0.2), 0.0, 0.0, 0.0, false)
			if _rng.randf() < 0.45 and dock_z + 13.0 < row.end.y:
				var colour_name: String = ["White", "Gray", "Blue", "Red"][_rng.randi_range(0, 3)]
				_inst.add("truck_" + colour_name, Transform3D(Basis.IDENTITY, Vector3(x, 0.0, dock_z + 0.6)), 0.0, DETAIL_RANGE)


## A city block: paved, with up to nine city-pack blocks in a 3 x 3 layout and trees.
## Far away every block is drawn as one plain box instead (cheaper when zoomed out).
func _city(lot: Rect2) -> void:
	_inst.add_box("park", Vector3(lot.get_center().x, -0.2, lot.get_center().y), Vector3(lot.size.x, 0.21, lot.size.y), 0.0, 0.0, 0.0, false)
	var cell := lot.size / 3.0
	# Trees along the edge of the block.
	for n in 12:
		var t := float(n) / 12.0
		var edge := _rng.randi_range(0, 3)
		var p := lot.position + Vector2(lot.size.x * t, 2.0) if edge == 0 else lot.position + Vector2(2.0, lot.size.y * t)
		_tree(Vector3(p.x, 0, p.y), DETAIL_RANGE * 2.0)
	for i in 3:
		for j in 3:
			var spot := lot.position + cell * Vector2(i + 0.5, j + 0.5)
			if _rng.randf() < 0.15:
				_trees_at(Vector3(spot.x, 0, spot.y), minf(cell.x, cell.y) * 0.4, 6, DETAIL_RANGE)
				continue
			var block: String = CITY_BLOCKS[_rng.randi_range(0, CITY_BLOCKS.size() - 1)]
			var yaw := _rng.randi_range(0, 3) * PI / 2.0
			var at := Vector3(spot.x, 0.0, spot.y)
			_inst.add(block, Transform3D(Basis(Vector3.UP, yaw), at), 0.0, DETAIL_RANGE)
			var size: Vector3 = _block_sizes[block]
			var colour := "building%d" % _rng.randi_range(0, BUILDING_COLOURS.size() - 1)
			_inst.add_box(colour, at, Vector3(size.x * 0.75, size.y, size.z * 0.75), yaw, DETAIL_RANGE, 0.0, false)


# ------------------------------------------------------------------ open land


## Fields and woods in 150 m patches everywhere outside the street grid, clear of the highways.
func _open_land() -> void:
	var grid := Rect2(centre.x - CITY_REACH, centre.z - CITY_REACH, CITY_REACH * 2.0, CITY_REACH * 2.0).grow(10.0)
	var patch := 150.0
	var x := bounds.position.x
	while x < bounds.end.x:
		var z := bounds.position.y
		while z < bounds.end.y:
			var r := Rect2(x, z, patch, patch)
			if not r.intersects(grid):
				r = _clear_of_highways(r)
				if r.size.x > 20.0 and r.size.y > 20.0:
					_land_patch(r.grow(-3.0))
			z += patch
		x += patch


func _clear_of_highways(r: Rect2) -> Rect2:
	var keep := HIGHWAY_HALF + SIDEWALK + 6.0
	for hz in [north_z, south_z]:
		if r.position.y < hz + keep and r.end.y > hz - keep:
			if hz - r.position.y > r.end.y - hz:
				r.end.y = hz - keep
			else:
				r.position.y = hz + keep
	for hx in [west_x, east_x]:
		if r.position.x < hx + keep and r.end.x > hx - keep:
			if hx - r.position.x > r.end.x - hx:
				r.end.x = hx - keep
			else:
				r.position.x = hx + keep
	return r


func _land_patch(r: Rect2) -> void:
	var mid := Vector3(r.get_center().x, 0.0, r.get_center().y)
	if _rng.randf() < 0.3:
		_trees_at(mid, minf(r.size.x, r.size.y) * 0.45, _rng.randi_range(20, 45), TREE_RANGE)
		return
	var colour := "field%d" % _rng.randi_range(0, FIELD_COLOURS.size() - 1)
	_inst.add_box(colour, mid + Vector3(0, -0.3, 0), Vector3(r.size.x, 0.12, r.size.y), 0.0, 0.0, 0.0, false)
	# A few trees along one edge, like a hedgerow.
	if _rng.randf() < 0.5:
		var count := _rng.randi_range(4, 10)
		for n in count:
			var t := Vector3(r.position.x + r.size.x * (n + 0.5) / count, 0, r.position.y)
			_tree(t, TREE_RANGE)


func _trees_at(mid: Vector3, radius: float, count: int, range_end: float) -> void:
	for n in count:
		var angle := _rng.randf() * TAU
		var dist := sqrt(_rng.randf()) * radius
		_tree(mid + Vector3(cos(angle) * dist, 0, sin(angle) * dist), range_end)


func _tree(at: Vector3, range_end: float) -> void:
	var tree: String = TREES[_rng.randi_range(0, TREES.size() - 1)]
	var s := _rng.randf_range(0.8, 1.3)
	var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s)
	_inst.add(tree, Transform3D(basis, at), 0.0, range_end, range_end < TREE_RANGE)
