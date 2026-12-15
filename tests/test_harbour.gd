extends "res://tests/suite.gd"
## The harbour's rules: the crane and its landing squares, stowing, vans, wind, and whole shifts.


func _sim(overrides := {}, events := false) -> HarbourSim:
	var c := ScenarioConfig.harbour("normal", 3, events)
	c.special_cargo = false
	c.breaks_enabled = false
	for key: String in overrides:
		c.set(key, overrides[key])
	return HarbourSim.new(c)


func test_the_quay_is_a_sound_floor_plan() -> void:
	var l := HarbourLayout.new()
	var reached := l._reachable(l.inbound_doors[0])
	for cell: Vector2i in l.staging_cells + l.outbound_doors + l.forklift_homes + ([l.charger_cell, l.market_cell] as Array[Vector2i]):
		check(reached.has(cell), str(cell))
	check(l.landing == 2 * HarbourSim.LIFT)
	for cell in l.staging_cells:
		check(l.world_to_cell(l.cell_to_world(cell)) == cell)
	check(l.cell_to_world(Vector2i.ZERO) == HarbourLayout.ORIGIN + Vector3(1, 0, 1))
	check(TerminalLayout.new().cell_to_world(Vector2i.ZERO) == Vector3(1, 0, 1), "the hall stays where it was")


func test_the_crane_lands_four_pallets_a_lift() -> void:
	var sim := _sim()
	run_until(sim, func() -> bool: return sim.ship != null)
	var start := sim.now
	var cargo := sim.ship.pallets.size()
	run_until(sim, func() -> bool: return sim.kpi.unloaded > 0)
	check(sim.kpi.unloaded == HarbourSim.LIFT and sim.ship.pallets.size() == cargo - HarbourSim.LIFT)
	check(absi(sim.now - start - sim.config.moor_s - sim.config.crane_lift_s) <= 2, str(sim.now - start))


func test_a_full_landing_stops_the_crane() -> void:
	var sim := _sim()
	for f in sim.forklifts:
		f.state = Forklift.State.DOWN  # nobody clears the squares
	run_until(sim, func() -> bool: return sim.holding)
	check(sim.kpi.unloaded == sim.quay.landing and sim.quay.landing_free() == 0)
	for i in 500:
		sim.step()
	check(sim.kpi.unloaded == sim.quay.landing, "still waiting")
	for f in sim.forklifts:
		f.state = Forklift.State.IDLE
	run_until(sim, func() -> bool: return sim.kpi.unloaded > sim.quay.landing, 1000)


func test_forklifts_stow_when_no_van_is_there() -> void:
	var sim := _sim()
	for route in 4:
		sim.van(route).ready_s = 100000
	run_until(sim, func() -> bool: return events(sim, "STOWED").size() >= 8)
	check(events(sim, "LOADED").is_empty())
	var stowed := sim.staging.pallets().filter(func(p: Pallet) -> bool: return not sim.quay.is_landing(p))
	check(stowed.size() >= 8 and sim.kpi.unloaded > sim.quay.landing, "the crane kept working")
	for p: Pallet in stowed:
		check(p.status == Pallet.Status.STAGED)


func test_a_full_van_leaves_and_the_next_one_pulls_in() -> void:
	var sim := _sim({"van_capacity": 3})
	run_until(sim, func() -> bool: return not events(sim, "TRUCK_DEPARTED").is_empty())
	var left: Dictionary = events(sim, "TRUCK_DEPARTED")[0]
	check(left.pallets == 3 and sim.kpi.missed == 0)
	var v := sim.van(left.door_id)
	check(v.pallets.is_empty() and not v.here(sim.now) and v.here(sim.now + sim.config.van_gap_s))


func test_only_pallets_booked_on_the_van_are_missed() -> void:
	var sim := _sim()
	for f in sim.forklifts:
		f.state = Forklift.State.DOWN
	var booked := Pallet.new(900, 0)
	booked.leaves_s = sim.van(0).deadline_s
	var later := Pallet.new(901, 0)
	later.leaves_s = booked.leaves_s + sim.config.departure_interval_s
	sim.staging.add(booked, 0)
	sim.staging.add(later, 0)
	run_until(sim, func() -> bool: return sim.now > booked.leaves_s + 1)
	check(booked.status == Pallet.Status.MISSED and later.status == Pallet.Status.STAGED)


func test_wind_and_breakdowns_stop_the_crane() -> void:
	var sim := _sim()
	run_until(sim, func() -> bool: return sim.kpi.unloaded > 0)
	var before := sim.kpi.unloaded
	sim.start_gust(400)
	for i in 399:
		sim.step()
	check(sim.kpi.unloaded == before and "WIND" in sim.crane_text())
	run_until(sim, func() -> bool: return sim.kpi.unloaded > before, 300)
	before = sim.kpi.unloaded
	sim.credits = 100
	sim.jam_door(sim.inbound_doors[0], 2000)
	check("crane" in sim.notices[-1])
	for i in 300:
		sim.step()
	check(sim.kpi.unloaded == before)
	check(sim.act("repair", [true, 0]))
	run_until(sim, func() -> bool: return sim.kpi.unloaded > before, 300)


func test_the_market_sells_a_faster_crane() -> void:
	var sim := _sim({}, true)
	sim.credits = 500
	var slow := sim.lift_s()
	check(sim.market().size() <= 4)
	check(sim.act("buy", [HarbourSim.CRANE]) and sim.lift_s() < slow)
	check(not sim.act("buy", [HarbourSim.CRANE]), "one is enough")
	var fleet := sim.forklifts.size()
	check(sim.act("buy", [Market.FORKLIFT]) and sim.forklifts.size() == fleet + 1)


## Whole shifts on every difficulty with everything on: no pallet vanishes, vans are never overfull,
## and the automatic rules get a fair grade.
func test_whole_shifts() -> void:
	for difficulty: String in ScenarioConfig.DIFFICULTIES:
		for seed_value in [1, 2, 5]:
			var sim := HarbourSim.new(ScenarioConfig.harbour(difficulty, seed_value, true), null, DispatchRules.make("edd"))
			while not sim.finished:
				sim.step()
				for route in 4:
					if sim.van(route).pallets.size() > sim.config.van_capacity:
						check(false, "an overfull van")
			var r := sim.results()
			var carried := sim.forklifts.filter(func(f: Forklift) -> bool: return f.carried != null).size()
			check(r.pallets_unloaded == r.pallets_loaded + r.pallets_missed + sim.staging.size() + carried, str(r))
			check(r.pallets_loaded > 100, str(r))
			check(sim.grade().won, "%s %d: %s" % [difficulty, seed_value, r])


func test_the_crane_reaches_the_ship_and_the_landing_squares() -> void:
	var quay := QuayView.new()
	quay.build(HarbourLayout.new())
	for target: Array in [[quay._land, HarbourLayout.landing_middle()], [quay._ship, HarbourLayout.berth()]]:
		quay._hook = Vector3(target[0].x, target[0].y, QuayView.LOAD_DROP)
		quay._pose_hook()
		var crane := quay._spreader.get_parent() as Node3D
		var at: Vector3 = crane.position + quay._spreader.position
		check(Vector2(at.x - target[1].x, at.z - target[1].z).length() < 0.05, "%s %s" % [at, target[1]])
		# The trolley of the model hangs right above the spreader.
		var trolley := Vector3.ZERO
		var node: Node3D = quay._trolley
		while node != quay:
			trolley = node.transform * trolley
			node = node.get_parent()
		check(Vector2(at.x - trolley.x, at.z - trolley.z).length() < 0.05 and absf(trolley.y - QuayView.BOOM_Y) < 0.05, "%s %s" % [at, trolley])
	quay.free()


func test_every_route_has_its_van() -> void:
	for route in 4:
		var colour: String = TerminalView.ROUTES[route].truck
		var van := HarbourModels.van(colour)
		var box := Models.bounds(van)
		check(absf(box.size.z - HarbourModels.VANS[colour].length) < 0.05 and absf(box.position.z) < 0.05 and absf(box.position.y) < 0.05, "%s %s" % [colour, box])
		check(van.wheels.size() == 4 and not van.wheels.has(null) and van.doors.all(func(d: Array) -> bool: return d[0] != null), colour)
		for part: MeshInstance3D in van.find_children("*", "MeshInstance3D", true, false):
			var material := part.get_active_material(0) as BaseMaterial3D
			check(material.vertex_color_use_as_albedo, "%s %s shows the model's own colours" % [colour, part.name])
		van.free()


func test_the_same_actions_give_the_same_shift() -> void:
	var scores := []
	for i in 2:
		var sim := HarbourSim.new(ScenarioConfig.harbour("rush_hour", 8, true), null, DispatchRules.make("nearest"))
		while not sim.finished:
			if sim.now == 4000:
				sim.credits += 100
				sim.act("charge", [0])
			sim.step()
		scores.append(sim.results().score)
	check(scores[0] == scores[1], str(scores))


func test_the_faster_crane_carries_over() -> void:
	var sim := HarbourSim.new(ScenarioConfig.harbour("normal", 1, true), null, DispatchRules.make("edd"))
	var slow := sim.lift_s()
	sim.carry_over(100, {HarbourSim.CRANE: 1, Market.SPEED: 1})
	check(sim.upgrades[HarbourSim.CRANE] == 1 and sim.upgrades[Market.SPEED] == 1 and sim.credits == 100)
	check(sim.lift_s() < slow, "the crane lifts faster")
	var rail := RailSim.new(ScenarioConfig.rail("normal", 1, true), null, DispatchRules.make("edd"), RailLayout.new())
	rail.carry_over(0, {HarbourSim.CRANE: 1})
	check(rail.upgrades[HarbourSim.CRANE] == 1, "the faster wagon crew too")
