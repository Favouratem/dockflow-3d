extends "res://tests/suite.gd"
## The rail terminal: trains, wagon crews, trucks and vans.


func _sim(seed_value := 1, events := false, protocol_seed := 0) -> RailSim:
	var c := ScenarioConfig.rail("normal", seed_value, events)
	c.breaks_enabled = events
	c.protocol_seed = protocol_seed
	return RailSim.new(c, null, DispatchRules.make("edd"))


func _docked(sim: RailSim) -> void:
	run_until(sim, func() -> bool: return sim.ship != null and sim.moor_left == 0, 3000)


func test_the_floor_plan() -> void:
	var l := RailLayout.new()
	check(l.outbound_doors.size() == 4 and l.inbound_doors.size() == 1)
	check(l.landing == RailLayout.WAGONS * RailLayout.SQUARES)
	for cell in l.staging_cells + l.forklift_homes:
		check(cell.x > 0 and cell.x < l.width - 1 and cell.y > 0 and cell.y < l.height - 1, str(cell))
		check(not cell in l.outbound_doors)
	var seen := {}
	for cell in l.staging_cells:
		check(not seen.has(cell), "one square per cell")
		seen[cell] = true


func test_all_cargo_comes_in_and_leaves() -> void:
	var sim := _sim()
	var r := sim.run()
	check(r.pallets_unloaded > 400, str(r.pallets_unloaded))
	check(r.pallets_loaded + r.pallets_missed >= r.pallets_unloaded - sim.staging.size() - 8)
	check(r.on_time_rate_pct > 95.0, str(r.on_time_rate_pct))


func test_every_wagon_uses_its_own_squares() -> void:
	var sim := _sim()
	var checked := 0
	for i in 12000:
		sim.step()
		for slot in sim.quay.landing:
			var p := sim.quay.pallet_at(slot)
			if p != null and p.unloaded_s >= sim.now - 1:
				check(p.wagon == slot / RailLayout.SQUARES, "wagon %d on square %d" % [p.wagon, slot])
				checked += 1
	check(checked > 60, str(checked))


func test_a_stuck_wagon_stops_alone() -> void:
	var sim := _sim()
	_docked(sim)
	sim.credits = 100
	sim.jam_door(sim.inbound_doors[0], 5000)
	var stuck := sim.stuck_wagon
	var had := RailSim.wagon_cargo(sim.ship, stuck).size()
	var all := sim.ship.pallets.size()
	check(had > 0, "a wagon with cargo")
	for i in 400:
		sim.step()
	check(RailSim.wagon_cargo(sim.ship, stuck).size() == had)
	check(sim.ship.pallets.size() < all - 6, "the others go on")
	check(sim.act("repair", [true, 0]))
	for i in 400:
		sim.step()
	check(sim.ship == null or RailSim.wagon_cargo(sim.ship, stuck).size() < had)


func test_doors_only_stick_on_a_train() -> void:
	for s in 12:
		var sim := _sim(s + 1, true)
		while not sim.finished:
			var jammed := sim.inbound_doors[0].is_jammed
			sim.step()
			if sim.inbound_doors[0].is_jammed and not jammed:
				check(sim.ship != null, "seed %d" % (s + 1))


func test_trucks_take_more_and_leave_less_often() -> void:
	var sim := _sim()
	check(sim.van(0).capacity == 26 and sim.van(1).capacity == 26)
	check(sim.van(2).capacity == 10 and sim.van(3).capacity == 10)
	check(sim.interval(0) == 2 * sim.interval(2))
	var cargo := [0, 0, 0, 0]
	for train in sim.arrivals.schedule:
		check(train.pallets.size() % RailLayout.WAGONS == 0)
		for p in train.pallets:
			cargo[p.route] += 1
	check(mini(cargo[0], cargo[1]) > maxi(cargo[2], cargo[3]), str(cargo))


func test_late_trains_are_announced_and_do_come() -> void:
	var sim: RailSim = null
	for s in 20:
		sim = _sim(s + 1, true)
		if not sim.late.is_empty():
			break
	check(not sim.late.is_empty(), "some train is late")
	var id: int = sim.late.keys()[0]
	run_until(sim, func() -> bool: return not events(sim, "TRAIN_LATE").is_empty(), sim.config.shift_seconds)
	check(sim.now <= sim.late[id].due + 1)
	check(sim.arrivals.schedule[id].arrival_s == sim.late[id].due + sim.late[id].late_s)


func test_the_same_seed_is_the_same_shift() -> void:
	var a := _sim(4, true, 9)
	var b := _sim(4, true, 9)
	check(a.run() == b.run())
	check(a.credits == b.credits)


func test_the_market_sells_bigger_crews() -> void:
	var sim := _sim(1, true)
	check(sim.market()[-1].name == RailSim.CREW_TITLE)
	var was := sim.lift_s()
	sim.credits = 500
	sim.act("buy", [HarbourSim.CRANE])
	check(sim.lift_s() < was)
