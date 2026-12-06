extends "res://tests/suite.gd"
## dockflow tests/test_entities.py, test_arrivals.py, test_kpi.py, test_grading.py,
## test_config.py and test_pathfinding.py.


func _cells(list: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(list)
	return out


func test_forklift_cannot_carry_two_pallets() -> void:
	var f := Forklift.new(0, Vector2i.ZERO)
	check(f.pick_up(Pallet.new(1, 0), _cells([Vector2i.ZERO]), 0))
	check(not f.pick_up(Pallet.new(2, 0), _cells([Vector2i.ZERO]), 0))


func test_outbound_truck_loads_only_its_route() -> void:
	check(not OutboundTruck.new(0, 1, 100).load(Pallet.new(1, 2), 0))
	var pallet := Pallet.new(1, 1)
	check(OutboundTruck.new(0, 1, 100).load(pallet, 5))
	check(pallet.status == Pallet.Status.LOADED and pallet.loaded_s == 5)


func test_staging_area_slots() -> void:
	var staging := StagingArea.new(_cells([Vector2i(0, 0)]))
	staging.add(Pallet.new(1, 0), 0)
	check(not staging.has_space)
	var two := StagingArea.new(_cells([Vector2i(0, 0), Vector2i(1, 0)]))
	var pallet := Pallet.new(1, 0)
	check(two.add(pallet, 0) == Vector2i(0, 0))
	check(two.remove(pallet) and two.size() == 0)
	check(not two.remove(pallet))


func test_staging_uses_free_slot_nearest_the_door() -> void:
	var staging := StagingArea.new(_cells([Vector2i(0, 5), Vector2i(5, 5), Vector2i(9, 5)]))
	check(staging.add(Pallet.new(1, 0), 0, Vector2i(9, 0)) == Vector2i(9, 5))
	check(staging.add(Pallet.new(2, 0), 0, Vector2i(9, 0)) == Vector2i(5, 5))


func test_forklift_handling_time_delays_completion() -> void:
	var f := Forklift.new(0, Vector2i.ZERO)
	f.assign(Pallet.new(1, 0), _cells([Vector2i(0, 0), Vector2i(1, 0)]), 2)
	check(not f.advance() and not f.advance() and f.advance())
	check(f.position == Vector2i(1, 0) and f.cells_travelled == 1)


func test_door_holds_one_truck() -> void:
	var door := DockDoor.new(0, true, Vector2i.ZERO)
	var a: Array[Pallet] = [Pallet.new(1, 0)]
	check(door.dock(InboundTruck.new(0, 0, a)))
	check(not door.dock(InboundTruck.new(1, 0, a)))
	door.undock()
	check(door.is_free and door.undock() == null)


func test_empty_inbound_truck_cannot_be_unloaded() -> void:
	var load: Array[Pallet] = [Pallet.new(1, 0)]
	var truck := InboundTruck.new(0, 0, load)
	truck.take_pallet()
	check(truck.is_empty and truck.take_pallet() == null)


func test_forklift_state_machine() -> void:
	var f := Forklift.new(0, Vector2i.ZERO)
	var pallet := Pallet.new(1, 0)
	f.assign(pallet, _cells([Vector2i(0, 0), Vector2i(1, 0)]))
	check(f.state == Forklift.State.TO_PICKUP and pallet.claimed_by == 0)
	check(not f.assign(Pallet.new(2, 0), _cells([Vector2i.ZERO])))
	check(f.advance() and f.position == Vector2i(1, 0))
	f.pick_up(pallet, _cells([Vector2i(1, 0), Vector2i(2, 0)]), 3)
	check(f.state == Forklift.State.TO_DROP)
	f.advance()
	check(f.drop() == pallet and f.state == Forklift.State.IDLE)
	check(f.cells_travelled == 2 and f.drop() == null)


func test_speed_sets_the_seconds_to_drive_ten_cells() -> void:
	for case in [[100, 10], [120, 9], [150, 7], [250, 4]]:
		var f := Forklift.new(0, Vector2i.ZERO, case[0])
		for x in range(1, 11):
			f.path.append(Vector2i(x, 0))
		var ticks := 1
		while not f.advance():
			ticks += 1
		check(ticks == case[1] and f.position == Vector2i(10, 0), "speed %d: %d s" % [case[0], ticks])
		check(f.cells_travelled == 10 and f.move_credit == 0)


# ------------------------------------------------------------------ arrivals


func _signature(gen: ArrivalGenerator) -> Array:
	return gen.schedule.map(func(t: InboundTruck) -> Array: return [t.arrival_s, t.pallets.map(func(p: Pallet) -> Vector2i: return Vector2i(p.id, p.route))])


func test_same_seed_gives_same_schedule() -> void:
	var config := ScenarioConfig.make({"seed": 7})
	check(_signature(ArrivalGenerator.new(config)) == _signature(ArrivalGenerator.new(config)))
	check(_signature(ArrivalGenerator.new(ScenarioConfig.make({"seed": 1}))) != _signature(ArrivalGenerator.new(ScenarioConfig.make({"seed": 2}))))


func test_mean_interarrival_within_tolerance() -> void:
	var times: Array = ArrivalGenerator.new(ScenarioConfig.make({"seed": 3, "mean_interarrival_s": 100.0, "shift_seconds": 1000000})).schedule.map(func(t: InboundTruck) -> int: return t.arrival_s)
	check(times.size() > 9000, "%d trucks" % times.size())
	var mean := float(times[-1] - times[0]) / (times.size() - 1)
	check(absf(mean - 100.0) < 5.0, "mean %f" % mean)


func test_pallet_counts_and_routes_respect_config() -> void:
	var config := ScenarioConfig.make({"seed": 4, "min_pallets_per_truck": 2, "max_pallets_per_truck": 3})
	for t in ArrivalGenerator.new(config).schedule:
		check(t.pallets.size() >= 2 and t.pallets.size() <= 3)
		check(t.pallets.all(func(p: Pallet) -> bool: return p.route >= 0 and p.route < config.routes))


func test_release_returns_each_truck_once() -> void:
	var gen := ArrivalGenerator.new(ScenarioConfig.make({"seed": 5}))
	check(gen.release(1000000000).size() == gen.schedule.size())
	check(gen.release(1000000000).is_empty())


# ------------------------------------------------------------------ KPIs and grading


func test_hand_calculated_mini_scenario() -> void:
	# 2 trucks, 5 pallets: 4 loaded, 1 missed; dwell 10 and 20 min; 100 cells of 2 m.
	var kpi := KpiTracker.new(3600, 1, 2.0)
	kpi.unloaded = 5
	kpi.loaded = 4
	kpi.missed = 1
	kpi.dwell_times_s.assign([600, 1200])
	kpi.yard_waits_s.assign([0, 120])
	kpi.forklift_busy_s = 1800
	kpi.cells_travelled = 100
	var r := kpi.results(0)
	check(r.on_time_rate_pct == 80.0 and r.avg_dwell_min == 15.0 and r.p95_dwell_min == 20.0, str(r))
	check(r.avg_yard_wait_min == 1.0 and r.forklift_utilisation_pct == 50.0 and r.travel_m == 200.0, str(r))
	check(r.throughput_per_h == 4.0 and is_equal_approx(r.score, 10 * 4 - 25 * 1 - 0.1 * 200), str(r))


func test_empty_shift_has_zero_kpis() -> void:
	var r := KpiTracker.new(3600, 2, 2.0).results(0)
	check(r.on_time_rate_pct == 0.0 and r.avg_dwell_min == 0.0)


func test_grade_needs_both_conditions() -> void:
	for case in [[99.0, 0, 3], [98.0, 0, 3], [99.0, 1, 2], [95.0, 5, 2], [97.0, 6, 1], [90.0, 10, 1], [89.9, 0, 0], [99.0, 11, 0]]:
		var g := Grading.shift_grade(case[0], case[1])
		check(g.stars == case[2] and g.won == (case[2] > 0), str(case))
		check(g.star_text.length() == 3 and g.star_text.count("*") == case[2])


func test_failed_grade_and_goals() -> void:
	check(Grading.shift_grade(0.0, 0).title == Grading.FAILED)
	check(Grading.requirements().size() == Grading.RULES.size())
	check("90" in Grading.next_goal(Grading.shift_grade(50.0, 0)))
	check("98" in Grading.next_goal(Grading.shift_grade(96.0, 0)))
	check(Grading.next_goal(Grading.shift_grade(100.0, 0)) == "")


func test_never_docking_fails_the_shift() -> void:
	var sim := Simulation.new(ScenarioConfig.preset("normal", 1))
	sim.auto_doors = false
	sim.run()
	check(not sim.grade().won)


func test_good_automatic_play_wins_on_easy() -> void:
	var sim := Simulation.new(ScenarioConfig.preset("easy", 0), DoorStrategies.make("greedy"), DispatchRules.make("edd"))
	sim.run()
	check(sim.grade().stars >= 2, str(sim.grade()))


func test_live_grade_ignores_pallets_still_on_their_way() -> void:
	var sim := Simulation.new(ScenarioConfig.make({"seed": 2}))
	check(sim.grade().stars == 3)
	run_until(sim, func() -> bool: return sim.kpi.unloaded > 0)
	check(sim.kpi.loaded == 0 and sim.kpi.missed == 0 and sim.grade().won)


# ------------------------------------------------------------------ config


func test_non_positive_values_are_errors() -> void:
	for field in ["forklifts", "inbound_doors", "outbound_doors", "staging_slots"]:
		for value in [0, -1]:
			var errors := ScenarioConfig.make({field: value}).errors()
			check(errors.size() == 1 and field in errors[0], "%s = %d: %s" % [field, value, errors])


func test_other_config_errors() -> void:
	check("max_pallets_per_truck" in ScenarioConfig.make({"min_pallets_per_truck": 10, "max_pallets_per_truck": 5}).errors()[0])
	check("handling_time_s" in ScenarioConfig.make({"handling_time_s": -1}).errors()[0])
	check("speed_upgrade_cost" in ScenarioConfig.make({"speed_upgrade_cost": -5}).errors()[0])
	check(ScenarioConfig.new().errors().is_empty() and ScenarioConfig.game("rush_hour").errors().is_empty())


func test_presets_differ_in_arrivals_forklifts_and_slack() -> void:
	var e := ScenarioConfig.preset("easy")
	var n := ScenarioConfig.preset("normal")
	var r := ScenarioConfig.preset("rush_hour")
	check(e.mean_interarrival_s > n.mean_interarrival_s and n.mean_interarrival_s > r.mean_interarrival_s)
	check(e.forklifts > n.forklifts and n.forklifts > r.forklifts)
	check(e.departure_interval_s > n.departure_interval_s and n.departure_interval_s > r.departure_interval_s)


# ------------------------------------------------------------------ path-finding


func test_astar_matches_bfs_length_on_100_random_grids() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in 100:
		var grid: Array = []
		for y in 10:
			var row: Array = []
			for x in 12:
				row.append(rng.randf() > 0.25)
			grid.append(row)
		var start := Vector2i(rng.randi_range(0, 11), rng.randi_range(0, 9))
		var goal := Vector2i(rng.randi_range(0, 11), rng.randi_range(0, 9))
		var a := Pathfinder.new(grid).path(start, goal)
		var b := Pathfinder.bfs(grid, start, goal)
		check(a.size() == b.size(), "grid %d: %d vs %d" % [i, a.size(), b.size()])
		if not a.is_empty():
			var valid := a[0] == start and a[-1] == goal
			for k in range(1, a.size()):
				valid = valid and absi(a[k].x - a[k - 1].x) + absi(a[k].y - a[k - 1].y) == 1 and grid[a[k].y][a[k].x]
			check(valid, "invalid path")


func test_start_equals_goal_and_unreachable() -> void:
	var open := [[true, true, true], [true, true, true], [true, true, true]]
	check(Pathfinder.new(open).path(Vector2i(1, 1), Vector2i(1, 1)) == _cells([Vector2i(1, 1)]))
	var split := [[true, false, true], [true, false, true], [true, false, true]]
	check(Pathfinder.new(split).path(Vector2i(0, 0), Vector2i(2, 2)).is_empty())
	var blocked := [[false, true], [true, true]]
	check(Pathfinder.new(blocked).path(Vector2i(0, 0), Vector2i(1, 1)).is_empty())
	check(Pathfinder.new(blocked).path(Vector2i(1, 1), Vector2i(0, 0)).is_empty())
	check(Pathfinder.bfs(blocked, Vector2i(1, 1), Vector2i(0, 0)).is_empty())


func test_the_game_layout_connects_every_door_slot_home_and_the_charger() -> void:
	var hall := TerminalLayout.new(4, 4, 24)
	var paths := Pathfinder.new(hall.walkable)
	var start := hall.inbound_doors[0]
	var cells: Array[Vector2i] = []
	cells.append_array(hall.inbound_doors + hall.outbound_doors + hall.staging_cells + hall.forklift_homes)
	cells.append(hall.charger_cell)
	cells.append(hall.market_cell)
	check(hall.width == 15 and hall.height == 16 and hall.pillars.size() == 8, "%d x %d" % [hall.width, hall.height])
	for cell in cells:
		check(paths.distance(start, cell) >= 0, "%s unreachable" % cell)
