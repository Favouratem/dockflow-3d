class_name WorldMap
extends Node3D
## The small town around the warehouse site, about 320 m across, after the user's reference
## picture and spec, scaled to the 2D game's hall.
##
##  - Four 22 m main roads frame the warehouse site and run to the town edges. Inbound trucks
##    come along the north main road from the north end of the west one; outbound trucks
##    leave on the south main road to the east edge (see TruckTraffic).
##  - One ring of blocks between the main roads and the edge, split by 10 m streets.
##  - Landmarks where the picture has them: the lake with its lighthouse, yachts and pier
##    to the west; offices and the mega mall to the north; the hospital north-east; the fire
##    station east; the school south; houses, apartments and a playground round the rest.
##
## The rail terminal (RailView) stands in the fields west of the south main road.
##
## Scenery only: nothing here takes part in the simulation. Same city every run (fixed seed).

const SIZE := 320.0
const SPACING := 125.0  ## streets beyond the main roads (none fit in the small town)
const MAIN_HALF := 11.0  ## main roads: 22 m, three lanes each way
const STREET_HALF := 5.0  ## streets: 10 m
const SIDEWALK := 4.0
const NORTH_ROAD := 90.0  ## the west main road runs this far past the north edge: inbound trucks queue on it
const SEED := 20261207

var layout: TerminalLayout
var centre: Vector3
var bounds: Rect2  ## the city, in world X/Z
var site: Rect2
var north_z: float  ## main road centre lines
var south_z: float
var west_x: float
var east_x: float
var lake_x: float  ## the lake fills the north-west corner west of this ...
var lake_z: float  ## ... and north of this
var streets: Array[Dictionary] = []  ## {ew, at, half, from, to, main}; read by CityTraffic

var _rng := RandomNumberGenerator.new()
var _inst := Instancer.new(250.0)
var _landmarks: Landmarks
var roundabouts: Array[Vector2] = []  ## junction centres with a roundabout; read by CityTraffic

## The fire station's lot and the spot its engine stands on (FireBrigade).
var fire_station: Rect2:
	get:
		return _landmarks.fire_station

var fire_engine_home: Vector3:
	get:
		return _landmarks.fire_engine_home

## The hospital and police station lots and where their ambulance and patrol car stand (Responders).
var hospital: Rect2:
	get:
		return _landmarks.hospital

var ambulance_home: Vector3:
	get:
		return _landmarks.ambulance_home

var police: Rect2:
	get:
		return _landmarks.police

var police_home: Vector3:
	get:
		return _landmarks.police_home

## The east-west streets half way down the site; the fire station faces the eastern one.
var mid_z: float:
	get:
		return (north_z + south_z) / 2.0


func build(terminal: TerminalLayout) -> void:
	layout = terminal
	for child in get_children():
		child.queue_free()
	_rng.seed = SEED
	centre = layout.center()
	bounds = Rect2(centre.x - SIZE / 2.0, centre.z - SIZE / 2.0, SIZE, SIZE)
	site = Surroundings.site_rect(layout)
	var edge := Surroundings.VERGE + SIDEWALK + MAIN_HALF
	north_z = site.position.y - edge
	south_z = site.end.y + edge
	west_x = site.position.x - edge
	east_x = site.end.x + edge
	lake_x = west_x - MAIN_HALF - SIDEWALK - 8.0  # a strip of shore beside the west main road
	lake_z = (north_z + south_z) / 2.0 - STREET_HALF - SIDEWALK - 4.0  # up to the street west of the site
	_landmarks = Landmarks.new(self, _inst, _rng)
	_register_templates()
	_ground()
	_plan_streets()
	_pave_streets()
	_driveways()
	var lake := Rect2(bounds.position.x - 40.0, bounds.position.y - 40.0, lake_x - bounds.position.x + 40.0, lake_z - bounds.position.y + 40.0)
	_landmarks.lake(lake)
	_fill_blocks()
	_edge_trees()
	var drawn := _inst.build(self)
	print("city: %d instances" % drawn)


## Lane centre on a main road for a vehicle driving east (or west); traffic keeps right.
## Trucks use the kerb-side lane.
func lane_z(road_z: float, eastbound: bool) -> float:
	return road_z + (9.25 if eastbound else -9.25)


# ------------------------------------------------------------------ templates


func _register_templates() -> void:
	_inst.register_box("asphalt", Materials.surface("asphalt", Color.WHITE, 0.25))
	_inst.register_box("paving", Materials.surface("paving", Color.WHITE, 0.33))
	_inst.register_box("grass", Materials.ground("grass_flowers", Color8(235, 255, 205), 0.1))
	_inst.register_box("white", Models.material(Color8(240, 240, 232)))
	_inst.register_box("yellow", Models.material(Color8(240, 196, 40)))
	_inst.register_box("lamp", Models.material(Color8(70, 74, 80)))
	_inst.register_box("lamp_head", Materials.lamp_glow())
	_landmarks.register_templates()


# ------------------------------------------------------------------ ground and streets


func _ground() -> void:
	var margin := 600.0  # grass well past the edge so the town never ends in the sky
	_inst.add_box("grass", Vector3(centre.x, -0.4, centre.z), Vector3(SIZE + margin * 2.0, 0.2, SIZE + margin * 2.0), 0.0, 0.0, 0.0, false)


func _plan_streets() -> void:
	var b := bounds
	var mid_x := (west_x + east_x) / 2.0
	# Main roads, edge to edge.
	_street(true, north_z, MAIN_HALF, west_x, b.end.x, true)  # the lake lies west of it
	_street(true, south_z, MAIN_HALF, b.position.x, b.end.x, true)
	_street(false, west_x, MAIN_HALF, b.position.y - NORTH_ROAD, b.end.y, true)
	_street(false, east_x, MAIN_HALF, b.position.y, b.end.y, true)
	# Streets every 125 m outwards from the main roads; none across the lake.
	var z := north_z - SPACING
	while z > b.position.y + 20.0:
		_street(true, z, STREET_HALF, west_x - SPACING, b.end.x, false)
		z -= SPACING
	z = south_z + SPACING
	while z < b.end.y - 20.0:
		_street(true, z, STREET_HALF, b.position.x, b.end.x, false)
		z += SPACING
	var x := west_x - SPACING
	while x > b.position.x + 20.0:
		var lake_side := x < lake_x
		_street(false, x, STREET_HALF, mid_z if lake_side else b.position.y, b.end.y, false)
		x -= SPACING
	x = east_x + SPACING
	while x < b.end.x - 20.0:
		_street(false, x, STREET_HALF, b.position.y, b.end.y, false)
		x += SPACING
	# Split the long blocks beside the site.
	_street(false, mid_x, STREET_HALF, b.position.y, north_z, false)
	_street(false, mid_x, STREET_HALF, south_z, b.end.y, false)
	_street(true, mid_z, STREET_HALF, b.position.x, west_x, false)
	_street(true, mid_z, STREET_HALF, east_x, b.end.x, false)
	roundabouts.clear()
	for r in [Vector2(mid_x, north_z - SPACING), Vector2(mid_x, south_z + SPACING)]:
		if b.grow(-20.0).has_point(r):
			roundabouts.append(r)


func _street(ew: bool, at: float, half: float, from: float, to: float, main: bool) -> void:
	streets.append({"ew": ew, "at": at, "half": half, "from": from, "to": to, "main": main})


## East-west roads are laid whole; north-south ones stop at every crossing.
## Sidewalks stop wherever a crossing road continues on their side.
func _pave_streets() -> void:
	for street in streets:
		var crossings := crossings_of(street)
		var at: float = street.at
		var half: float = street.half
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
		# Markings and zebra crossings, kept out of the junctions.
		var junctions: Array = []
		for c in crossings:
			junctions.append(Vector2(c.at - c.half - 4.5, c.at + c.half + 4.5))
		for span in _spans(street.from, street.to, junctions):
			if street.main:
				for off in [-0.15, 0.15]:
					_strip(street, "yellow", span, off, 0.12, 0.0, 0.02)
				for off in [-3.75, -7.25, 3.75, 7.25]:
					_dashes(street, span, off)
			else:
				_dashes(street, span, 0.0)
		for c in crossings:
			for sgn in [-1.0, 1.0]:
				var along: float = c.at + sgn * (c.half + 2.5)
				if along > street.from and along < street.to:
					_zebra(street, along, half)
		# Sidewalks, and street lights along the main roads.
		for side in [-1.0, 1.0]:
			var side_cuts: Array = []
			for c in crossings:
				if (side < 0 and c.from < at - 0.5) or (side > 0 and c.to > at + 0.5):
					var reach: float = c.half + (0.0 if street.ew else SIDEWALK)
					side_cuts.append(Vector2(c.at - reach, c.at + reach))
			for span in _spans(start, finish, side_cuts):
				_strip(street, "paving", span, side * (half + SIDEWALK / 2.0), SIDEWALK, -0.2, 0.26, false)
				if street.main:
					var p: float = span.x + 6.0
					while p < span.y - 4.0:
						_lamp(street, p, side * (half + 0.8))
						p += 32.0
				_street_trees(street, span, side * (half + SIDEWALK + 1.6))
	for r in roundabouts:
		_landmarks.roundabout(Vector3(r.x, 0, r.y))


## A row of trees just inside the block, along a sidewalk, as in the reference picture.
func _street_trees(street: Dictionary, span: Vector2, offset: float) -> void:
	var p: float = span.x + 9.0
	while p < span.y - 9.0:
		var at := Vector3(p, 0.07, street.at + offset) if street.ew else Vector3(street.at + offset, 0.07, p)
		var in_lake := at.x < lake_x + 6.0 and at.z < lake_z + 6.0
		var on_site := site.grow(4.0).has_point(Vector2(at.x, at.z))
		if not in_lake and not on_site:
			_landmarks.tree(at, 1.15)
		p += _rng.randf_range(14.0, 19.0)


## The roads crossing this one, within both their stretches.
func crossings_of(street: Dictionary) -> Array:
	var found: Array = []
	for other in streets:
		if other.ew == street.ew:
			continue
		var inside_other: bool = street.at >= other.from - 0.5 and street.at <= other.to + 0.5
		var inside_street: bool = other.at >= street.from - 0.5 and other.at <= street.to + 0.5
		if inside_other and inside_street:
			found.append(other)
	return found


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


func _strip(street: Dictionary, key: String, span: Vector2, offset: float, width: float, bottom: float, height: float, shadows := false) -> void:
	var length := span.y - span.x
	var mid := (span.x + span.y) / 2.0
	if street.ew:
		_inst.add_box(key, Vector3(mid, bottom, street.at + offset), Vector3(length, height, width), 0.0, 0.0, 0.0, shadows)
	else:
		_inst.add_box(key, Vector3(street.at + offset, bottom, mid), Vector3(width, height, length), 0.0, 0.0, 0.0, shadows)


func _dashes(street: Dictionary, span: Vector2, offset: float) -> void:
	var pos := span.x + 2.0
	while pos + 3.0 < span.y:
		_strip(street, "white", Vector2(pos, pos + 3.0), offset, 0.15, 0.0, 0.02)
		pos += 9.0


## Zebra stripes across a road at position `along` on it.
func _zebra(street: Dictionary, along: float, half: float) -> void:
	var across := -half + 1.0
	while across < half - 0.5:
		_strip(street, "white", Vector2(along - 1.5, along + 1.5), across + 0.3, 0.6, 0.0, 0.025)
		across += 1.2


func _lamp(street: Dictionary, along: float, offset: float) -> void:
	var at := Vector3(along, 0, street.at + offset) if street.ew else Vector3(street.at + offset, 0, along)
	_inst.add_box("lamp", at, Vector3(0.2, 7.0, 0.2), 0.0, 0.0, 0.0, false)
	_inst.add_box("lamp_head", at + Vector3(0, 7.0, 0), Vector3(0.9, 0.2, 0.9), 0.0, 0.0, 0.0, false)


## Driveways from the main roads through the verge to the two truck gates.
func _driveways() -> void:
	for side in [-1, 1]:
		var g := Surroundings.gate(layout, side)
		var depth := Surroundings.VERGE + SIDEWALK + 0.5
		var at := g + Vector3(0, -0.2, side * depth / 2.0)
		_inst.add_box("asphalt", at, Vector3(Surroundings.GATE + 6.0, 0.27, depth), 0.0, 0.0, 0.0, false)


# ------------------------------------------------------------------ blocks


func _fill_blocks() -> void:
	var xs: Array = []
	var zs: Array = []
	for s in streets:
		var list: Array = zs if s.ew else xs
		if not list.has(s.at):
			list.append(s.at)
	xs.append(bounds.position.x - 20.0)
	xs.append(bounds.end.x + 20.0)
	zs.append(bounds.position.y - 20.0)
	zs.append(bounds.end.y + 20.0)
	xs.sort()
	zs.sort()
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			var lot := Rect2(xs[i], zs[j], xs[i + 1] - xs[i], zs[j + 1] - zs[j])
			if lot.grow(1.0).encloses(site) or site.encloses(lot) or lot.intersects(site.grow(5.0)):
				continue  # the warehouse site
			lot = _inside_sidewalks(lot)
			if lot.size.x < 15.0 or lot.size.y < 15.0:
				continue
			if lot.get_center().x < lake_x and lot.get_center().y < lake_z:
				continue  # under the lake
			_landmarks.block(lot, _kind(lot))


## Shrinks a block to the land between the sidewalks of the roads around it.
func _inside_sidewalks(lot: Rect2) -> Rect2:
	var x0 := lot.position.x
	var x1 := lot.end.x
	var z0 := lot.position.y
	var z1 := lot.end.y
	var mid := lot.get_center()
	for s in streets:
		var reach: float = s.half + SIDEWALK
		if s.ew and s.from <= mid.x and s.to >= mid.x:
			if absf(s.at - z0) < 0.5:
				z0 += reach
			if absf(s.at - z1) < 0.5:
				z1 -= reach
		if not s.ew and s.from <= mid.y and s.to >= mid.y:
			if absf(s.at - x0) < 0.5:
				x0 += reach
			if absf(s.at - x1) < 0.5:
				x1 -= reach
	return Rect2(x0, z0, x1 - x0, z1 - z0)


## Which landmark goes in a block, by where it lies around the site, as in the reference picture:
## the lake north-west with BIZCORP beside it, the MEGA MALL north, the HOSPITAL north-east, the
## FIRE STATION east, POLICE and a park west, the SCHOOL south-west, houses south and a
## playground south-east.
func _kind(lot: Rect2) -> String:
	var c := lot.get_center()
	var west := c.x < west_x
	var east := c.x > east_x
	var north := c.y < north_z
	var south := c.y > south_z
	var mid_x := (west_x + east_x) / 2.0
	if c.x < lake_x and c.y < lake_z:
		return "waterfront"
	if north and not west and not east:
		return "bizcorp" if c.x < mid_x else "mall"
	if north and east:
		return "hospital"
	if east and not south:
		return "fire_station" if c.y < mid_z else "apartments"
	if west and not north and not south:
		return "police_park"
	if south and west:
		return "school"
	if south and east:
		return "playground"
	if south:
		return "houses" if c.x < mid_x else "apartments"
	return "houses"


## A belt of trees just outside the city edge, so it fades into green.
func _edge_trees() -> void:
	var b := bounds.grow(25.0)
	for n in roundi(420 * SIZE / 1000.0):
		var t := _rng.randf()
		var p: Vector2
		match n % 4:
			0: p = Vector2(b.position.x + b.size.x * t, b.position.y - _rng.randf() * 30.0)
			1: p = Vector2(b.position.x + b.size.x * t, b.end.y + _rng.randf() * 30.0)
			2: p = Vector2(b.position.x - _rng.randf() * 30.0, b.position.y + b.size.y * t)
			_: p = Vector2(b.end.x + _rng.randf() * 30.0, b.position.y + b.size.y * t)
		if p.x < lake_x and p.y < lake_z:
			continue
		if Rect2(b.position.x - 70.0, south_z - 80.0, 95.0, 95.0).has_point(p):
			continue  # the rail terminal
		if absf(p.x - west_x) < MAIN_HALF + SIDEWALK + 3.0 and p.y < north_z:
			continue
		_landmarks.tree(Vector3(p.x, 0, p.y))
