extends "res://tests/suite.gd"
## dockflow tests/test_simulation.py, test_forklift_control.py and test_manual_docking.py.


func _short() -> ScenarioConfig:
	return ScenarioConfig.make({"seed": 11, "shift_seconds": 2 * 3600})


func test_pallet_conservation_after_every_step() -> void:
	var sim := Simulation.new(_short())
	var ok := true
	while not sim.finished:
		sim.step()
		ok = ok and sim.kpi.unloaded == sim.kpi.loaded + sim.kpi.missed + sim.pallets_in_process()
	check(ok, "pallets lost or made up")


func test_same_seed_and_config_give_identical_kpis() -> void:
	check(Simulation.new(_short()).run() == Simulation.new(_short()).run())


func test_clock_never_goes_backwards_and_stops_at_shift_end() -> void:
	var sim := Simulation.new(ScenarioConfig.make({"shift_seconds": 50}))
	var previous := -1
	while not sim.finished:
		sim.step()
		check(sim.now > previous)
		previous = sim.now
	sim.step()
	check(sim.now == 50, "now %d" % sim.now)


func test_full_shift_runs_headless_for_each_difficulty() -> void:
	for difficulty in ScenarioConfig.DIFFICULTIES:
		var r := Simulation.new(ScenarioConfig.preset(difficulty, 1)).run()
		check(r.pallets_unloaded > 0 and r.pallets_loaded > 0, difficulty)
		check(r.on_time_rate_pct >= 0 and r.on_time_rate_pct <= 100, difficulty)


func test_tight_deadlines_cause_missed_pallets() -> void:
	var config := ScenarioConfig.make({"seed": 2, "forklifts": 1, "mean_interarrival_s": 120.0, "departure_interval_s": 600, "shift_seconds": 7200})
	check(Simulation.new(config).run().pallets_missed > 0)


func test_full_staging_blocks_unloading() -> void:
	var sim := Simulation.new(ScenarioConfig.make({"seed": 3, "staging_slots": 1, "forklifts": 1, "shift_seconds": 3600}))
	var ok := true
	while not sim.finished:
		sim.step()
		ok = ok and sim.staging.size() <= 1
	check(ok)


func test_events_are_logged_in_time_order() -> void:
	var sim := Simulation.new(_short())
	sim.run()
	var kinds := {}
	var times: Array = []
	for e in sim.events:
		kinds[e.event] = true
		times.append(e.sim_time_s)
	for kind in ["TRUCK_ARRIVED", "DOCKED", "PALLET_UNLOADED", "PICKED", "LOADED", "TRUCK_EMPTY", "TRUCK_DEPARTED"]:
		check(kinds.has(kind), kind)
	var sorted := times.duplicate()
	sorted.sort()
	check(times == sorted)


func test_snapshots_every_interval() -> void:
	var sim := Simulation.new(_short())
	sim.run()
	check(sim.kpi.snapshots.size() == sim.config.shift_seconds / sim.config.snapshot_interval_s)


func test_restart_gives_identical_initial_state() -> void:
	var states: Array = []
	for i in 20:
		var sim := Simulation.new(_short())
		states.append([sim.forklifts.map(func(f: Forklift) -> Vector2i: return f.position),
			sim.arrivals.schedule.map(func(t: InboundTruck) -> Vector2i: return Vector2i(t.arrival_s, t.pallets.size())),
			sim.snapshot()])
	check(states.all(func(s: Array) -> bool: return s == states[0]))


func test_every_strategy_pair_conserves_pallets() -> void:
	for door in DoorStrategies.NAMES:
		for rule in DispatchRules.NAMES:
			var config := ScenarioConfig.preset("rush_hour", 4)
			config.shift_seconds = 3 * 3600
			var r := Simulation.new(config, DoorStrategies.make(door), DispatchRules.make(rule)).run()
			check(conserved(r), "%s + %s" % [door, rule])


func test_switching_dispatch_rule_mid_shift() -> void:
	var sim := Simulation.new(_short())
	for i in 1800:
		sim.step()
	sim.dispatch_rule = DispatchRules.make("edd")
	sim.run()
	check(sim.finished)


func test_door_cost_counts_pallets_times_distance() -> void:
	var sim := Simulation.new(_short())
	var truck := sim.arrivals.schedule[0]
	var door := sim.inbound_doors[0]
	var expected := 0
	for p in truck.pallets:
		expected += sim.distance(door.position, sim.drop_cell(p.route))
	check(sim.door_cost(truck, door) == expected)


func test_the_hall_runs_a_game_shift() -> void:
	var sim := Simulation.new(ScenarioConfig.game("normal", 1), DoorStrategies.make("greedy"), DispatchRules.make("edd"), TerminalLayout.hall())
	sim.random_events = false
	for i in 3 * 3600:
		sim.step()
	var r := sim.results()
	check(conserved(r) and r.pallets_loaded > 0, str(r))


# ------------------------------------------------------------------ the player's forklift control


func _control() -> Simulation:
	return Simulation.new(ScenarioConfig.make({"seed": 4, "shift_seconds": 7200}))


func test_dedicated_forklift_only_carries_its_route() -> void:
	var sim := _control()
	var forklift := sim.forklifts[0]
	check(sim.assign_forklift(forklift, 2))
	var routes := {}
	while not sim.finished:
		sim.step()
		var job := forklift.target if forklift.target != null else forklift.carried
		if job != null:
			routes[job.route] = true
	check(routes.keys() == [2], str(routes.keys()))


func test_dedicated_forklift_waits_when_its_route_has_no_pallets() -> void:
	var sim := _control()
	var forklift := sim.forklifts[0]
	sim.assign_forklift(forklift, 0)
	run_until(sim, func() -> bool: return not sim.staging.unclaimed().is_empty())
	for p in sim.staging.pallets():  # pretend staging holds only other routes
		p.route = 1
	sim._dispatch()
	check(forklift.target == null)
	var waiting := sim.staging.unclaimed()
	check(not waiting.is_empty(), "somebody else took them")
	waiting[0].route = 0
	sim._dispatch()
	check(forklift.target == waiting[0])


func test_release_returns_forklift_to_the_rule() -> void:
	var sim := _control()
	sim.assign_forklift(sim.forklifts[1], 3)
	check(sim.forklift_routes == {1: 3})
	check(sim.assign_forklift(sim.forklifts[1], -1) and sim.forklift_routes.is_empty())


func test_invalid_assignments_are_refused() -> void:
	var sim := _control()
	check(not sim.assign_forklift(sim.forklifts[0], sim.outbound_doors.size()))
	check(not sim.assign_forklift(Forklift.new(99, Vector2i.ZERO), 0))
	check(sim.forklift_routes.is_empty())


func test_dedication_keeps_pallet_conservation() -> void:
	var sim := _control()
	for f in sim.forklifts:
		sim.assign_forklift(f, 0)
	check(conserved(sim.run()))


# ------------------------------------------------------------------ manual docking


func _waiting_truck() -> Simulation:
	var sim := Simulation.new(ScenarioConfig.make({"seed": 5}))
	sim.auto_doors = false
	while sim.yard.is_empty():
		sim.step()
	return sim


func test_without_auto_doors_trucks_wait_in_the_yard() -> void:
	var sim := _waiting_truck()
	for i in 600:
		sim.step()
	check(not sim.yard.is_empty() and sim.inbound_doors.all(func(d: DockDoor) -> bool: return d.is_free))


func test_request_dock_docks_on_next_step() -> void:
	var sim := _waiting_truck()
	var truck := sim.yard[0]
	var door := sim.inbound_doors[2]
	check(sim.request_dock(truck, door))
	sim.step()
	check(door.truck == truck and not sim.yard.has(truck))


func test_invalid_requests_are_refused() -> void:
	var sim := _waiting_truck()
	var truck := sim.yard[0]
	check(not sim.request_dock(truck, sim.outbound_doors[0]))
	check(sim.request_dock(truck, sim.inbound_doors[0]))
	check(not sim.request_dock(truck, sim.inbound_doors[1]), "same truck twice")
	sim.step()
	check(not sim.request_dock(truck, sim.inbound_doors[1]), "no longer waiting")


func test_live_kpis_track_progress() -> void:
	var sim := Simulation.new(ScenarioConfig.make({"seed": 1, "shift_seconds": 3600}))
	sim.run()
	var live := sim.live_kpis()
	check(live.on_time == sim.kpi.loaded)
	check(live.utilisation_pct >= 0 and live.utilisation_pct <= 100)
