extends "res://tests/suite.gd"
## dockflow tests/test_events.py and the simulation half of test_market.py: random events,
## batteries, the charging station, credits and the market.


func _sim(events_on := true, overrides := {}) -> Simulation:
	var o := {"seed": 3, "events_enabled": events_on}
	o.merge(overrides, true)
	return Simulation.new(ScenarioConfig.make(o))


## Events on, but no random events: only what the test triggers.
func _quiet(overrides := {}) -> Simulation:
	var sim := _sim(true, overrides)
	sim.random_events = false
	return sim


func _in_state(sim: Simulation, state: Forklift.State) -> Forklift:
	return first(sim.forklifts, func(f: Forklift) -> bool: return f.state == state)


func test_events_off_changes_nothing() -> void:
	var sim := _sim(false)
	sim.run()
	check(sim.forklifts.all(func(f: Forklift) -> bool: return f.battery_s == INF))
	check(not sim.events.any(func(e: Dictionary) -> bool: return "JAM" in e.event or "FORKLIFT" in e.event))
	check(sim.credits == sim.kpi.loaded)


func test_arrivals_are_the_same_with_and_without_events() -> void:
	var on := _sim()
	var off := _sim(false)
	for i in 4 * 3600:
		on.step()
		off.step()
	var ids := func(s: Simulation) -> Array: return events(s, "TRUCK_ARRIVED").map(func(e: Dictionary) -> int: return e.truck_id)
	check(ids.call(on) == ids.call(off))


func test_charging_needs_events() -> void:
	var sim := _sim(false)
	sim.credits = 1000
	check(not sim.send_to_charger(sim.forklifts[0]))


# ------------------------------------------------------------------ doors


func test_jammed_inbound_door_takes_no_truck_and_unjams_itself() -> void:
	var sim := _quiet()
	sim.auto_doors = false
	var door := sim.inbound_doors[0]
	sim.jam_door(door, 600)
	run_until(sim, func() -> bool: return not sim.yard.is_empty())
	check(not sim.request_dock(sim.yard[0], door))
	check("IN 1" in sim.notices[-1])
	run_until(sim, func() -> bool: return not door.is_jammed)
	check(sim.now >= 600 and sim.request_dock(sim.yard[0], door))
	check(events(sim, "INBOUND_DOOR_FIXED").size() == 1)


func test_automatic_doors_skip_jammed_doors() -> void:
	var sim := _quiet()
	for door in sim.inbound_doors.slice(1):
		sim.jam_door(door, 10000)
	run_until(sim, func() -> bool: return sim.inbound_doors.any(func(d: DockDoor) -> bool: return not d.is_free))
	check(sim.inbound_doors[0].truck != null)
	check(sim.inbound_doors.slice(1).all(func(d: DockDoor) -> bool: return d.is_free))


func test_jam_on_a_docked_truck_pauses_unloading() -> void:
	var sim := _quiet()
	var door := sim.inbound_doors[0]
	run_until(sim, func() -> bool: return door.truck != null)
	var on_truck: int = door.truck.pallets.size()
	sim.jam_door(door, 300)
	for i in 299:
		sim.step()
	check(door.truck.pallets.size() == on_truck)


func test_jammed_outbound_door_holds_the_forklift_until_fixed() -> void:
	var sim := _quiet()
	run_until(sim, func() -> bool: return _in_state(sim, Forklift.State.TO_DROP) != null)
	var forklift := _in_state(sim, Forklift.State.TO_DROP)
	var pallet := forklift.carried
	var door := sim.outbound_doors[pallet.route]
	door.truck.deadline_s = sim.now + 100000  # its truck stays while the test runs
	sim.jam_door(door, 10000)
	var loaded: int = door.truck.pallets.size()
	for i in 200:
		sim.step()
	check(forklift.carried != null, "delivered through a jammed door")
	check(door.truck.pallets.size() == loaded, "loaded through a jammed door")
	sim.credits = sim.config.door_repair_cost
	check(sim.repair_door(door) and sim.credits == 0, "repair refused")
	run_until(sim, func() -> bool: return forklift.carried == null)
	# Other forklifts waiting at the same door may unload in the same second.
	check(pallet.status == Pallet.Status.LOADED and door.truck.pallets.has(pallet), "pallet not loaded")


func test_door_repair_needs_credits_and_a_jam() -> void:
	var sim := _quiet()
	var door := sim.inbound_doors[2]
	sim.credits = 100
	check(not sim.repair_door(door), "not jammed")
	sim.jam_door(door, 900)
	sim.credits = sim.config.door_repair_cost - 1
	check(not sim.repair_door(door) and door.is_jammed)
	sim.credits += 1
	check(sim.repair_door(door) and not door.is_jammed)
	check(sim.credits_spent == sim.config.door_repair_cost)


# ------------------------------------------------------------------ forklifts


func test_breakdown_returns_the_pallet_to_staging() -> void:
	var sim := _quiet()
	run_until(sim, func() -> bool: return sim.forklifts.any(func(f: Forklift) -> bool: return f.carried != null))
	var forklift: Forklift = first(sim.forklifts, func(f: Forklift) -> bool: return f.carried != null)
	var pallet := forklift.carried
	sim.break_forklift(forklift)
	check(forklift.state == Forklift.State.DOWN and forklift.broken)
	check(pallet.status == Pallet.Status.STAGED and pallet.claimed_by == -1 and sim.staging.pallets().has(pallet))
	sim.step()
	check(forklift.state == Forklift.State.DOWN, "took new work")


func test_breakdown_with_full_staging_misses_the_pallet() -> void:
	var sim := _quiet()
	run_until(sim, func() -> bool: return sim.forklifts.any(func(f: Forklift) -> bool: return f.carried != null))
	var forklift: Forklift = first(sim.forklifts, func(f: Forklift) -> bool: return f.carried != null)
	var pallet := forklift.carried
	while sim.staging.has_space:
		sim.staging.add(Pallet.new(-1, 0), sim.now)
	var missed := sim.kpi.missed
	sim.break_forklift(forklift)
	check(pallet.status == Pallet.Status.MISSED and sim.kpi.missed == missed + 1)


func test_broken_forklift_repairs_itself_after_the_set_time() -> void:
	var sim := _quiet()
	var forklift := sim.forklifts[0]
	sim.break_forklift(forklift)
	run_until(sim, func() -> bool: return forklift.state != Forklift.State.DOWN)
	check(sim.now >= sim.config.forklift_self_repair_s and not forklift.broken)


func test_repair_at_the_charger_costs_more_and_takes_time() -> void:
	var sim := _quiet()
	var forklift := sim.forklifts[0]
	sim.break_forklift(forklift)
	sim.credits = sim.config.repair_cost
	check(sim.charge_price(forklift) == sim.config.repair_cost)
	check(sim.send_to_charger(forklift) and sim.credits == 0)
	run_until(sim, func() -> bool: return forklift.state == Forklift.State.CHARGING)
	var arrived := sim.now
	run_until(sim, func() -> bool: return forklift.state == Forklift.State.IDLE)
	check(sim.now - arrived >= sim.config.charge_time_s / 4)
	check(not forklift.broken and forklift.battery_s == sim.config.battery_capacity_s)
	check(not events(sim, "FORKLIFT_CHARGED").is_empty())


func test_battery_drains_with_work_and_stops_the_forklift_at_zero() -> void:
	var sim := _quiet({"battery_capacity_s": 300})
	var flat := sim.forklifts[0]
	run_until(sim, func() -> bool: return flat.state == Forklift.State.DOWN)
	check(flat.flat and not flat.broken)
	check(not events(sim, "FORKLIFT_BATTERY_EMPTY").is_empty())
	check("battery empty" in " ".join(sim.notices))
	sim.credits = sim.config.charge_cost
	check(sim.charge_price(flat) == sim.config.charge_cost and sim.send_to_charger(flat))
	run_until(sim, func() -> bool: return flat.state == Forklift.State.IDLE)
	check(flat.battery_s == 300)


func test_batteries_start_at_staggered_levels() -> void:
	var levels: Array = _quiet().forklifts.map(func(f: Forklift) -> float: return f.battery_s)
	var sorted := levels.duplicate()
	sorted.sort()
	sorted.reverse()
	check(levels == sorted and levels[0] > levels[-1], str(levels))


func test_send_to_charger_refusals() -> void:
	var sim := _quiet()
	var forklift := sim.forklifts[0]
	check(not sim.send_to_charger(forklift), "no credits")
	sim.credits = 100
	check(sim.send_to_charger(forklift))
	check(not sim.send_to_charger(forklift), "already going")
	check(sim.credits == 100 - sim.config.charge_cost)


func test_loaded_forklift_delivers_before_charging() -> void:
	var sim := _quiet()
	run_until(sim, func() -> bool: return _in_state(sim, Forklift.State.TO_DROP) != null)
	var forklift := _in_state(sim, Forklift.State.TO_DROP)
	var pallet := forklift.carried
	sim.credits = 100
	check(sim.send_to_charger(forklift) and forklift.charge_requested)
	run_until(sim, func() -> bool: return forklift.state == Forklift.State.TO_CHARGER or forklift.state == Forklift.State.CHARGING)
	check(pallet.status == Pallet.Status.LOADED)


func test_forklift_on_its_way_to_a_pallet_leaves_it_for_others() -> void:
	var sim := _quiet()
	run_until(sim, func() -> bool: return _in_state(sim, Forklift.State.TO_PICKUP) != null)
	var forklift := _in_state(sim, Forklift.State.TO_PICKUP)
	var pallet := forklift.target
	sim.credits = 100
	check(sim.send_to_charger(forklift))
	check(forklift.state == Forklift.State.TO_CHARGER and pallet.claimed_by != forklift.id)


func test_breakdown_after_paying_still_goes_to_the_charger() -> void:
	var sim := _quiet()
	run_until(sim, func() -> bool: return _in_state(sim, Forklift.State.TO_DROP) != null)
	var forklift := _in_state(sim, Forklift.State.TO_DROP)
	sim.credits = 100
	sim.send_to_charger(forklift)
	sim.break_forklift(forklift)
	check(forklift.state == Forklift.State.TO_CHARGER)


func test_charger_serves_two_forklifts_at_a_time() -> void:
	var sim := _quiet({"forklifts": 3, "charge_time_s": 1200})
	for f in sim.forklifts:
		f.battery_s = 0
		f.position = sim.charger_cell
		f.state = Forklift.State.CHARGING
	check(sim.forklifts.map(func(f: Forklift) -> int: return sim.station_spot(f)) == [0, 1, 2])
	sim.step()
	check(sim.forklifts.filter(func(f: Forklift) -> bool: return f.battery_s > 0).size() == sim.config.charger_slots)
	check(sim.is_charging(sim.forklifts[1]) and not sim.is_charging(sim.forklifts[2]))


func test_random_events_happen_and_are_logged() -> void:
	var sim := _sim(true, {"door_failure_mtbf_s": 600, "forklift_failure_mtbf_s": 900})
	sim.run()
	check(not events(sim, "FORKLIFT_BROKE_DOWN").is_empty())
	check(not (events(sim, "INBOUND_DOOR_JAMMED") + events(sim, "OUTBOUND_DOOR_JAMMED")).is_empty())


func test_pallets_are_conserved_with_events_and_charging() -> void:
	for difficulty in ScenarioConfig.DIFFICULTIES:
		var config := ScenarioConfig.preset(difficulty, 5)
		config.events_enabled = true
		var sim := Simulation.new(config, DoorStrategies.make("greedy"), DispatchRules.make("edd"))
		while not sim.finished:
			sim.step()
			for f in sim.forklifts:
				if f.state == Forklift.State.DOWN:
					sim.send_to_charger(f)
		var r := sim.results()
		check(conserved(r), difficulty)
		check(sim.credits_earned == r.pallets_loaded, difficulty)
		check(sim.credits == sim.credits_earned - sim.credits_spent and sim.credits >= 0, difficulty)
		check(sim.credits_spent > 0, difficulty)


# ------------------------------------------------------------------ the market


func _shop(events_on := true, credits := 1000) -> Simulation:
	var sim := Simulation.new(ScenarioConfig.make({"seed": 6, "events_enabled": events_on}))
	sim.random_events = false
	sim.credits = credits
	return sim


func test_turbo_speeds_up_every_forklift_including_new_ones() -> void:
	var sim := _shop()
	check(sim.buy(Market.SPEED) and sim.forklifts.all(func(f: Forklift) -> bool: return f.speed_pct == 120))
	check(sim.buy(Market.FORKLIFT) and sim.forklifts[-1].speed_pct == 120)
	check(not sim.buy(Market.SPEED), "one per shift")


func test_turbo_delivers_more_in_the_same_time() -> void:
	var plain := _shop()
	var turbo := _shop()
	turbo.buy(Market.SPEED)
	for sim in [plain, turbo]:
		for i in 3 * 3600:
			sim.step()
	check(turbo.kpi.loaded > plain.kpi.loaded, "%d vs %d" % [turbo.kpi.loaded, plain.kpi.loaded])


func test_extra_forklifts_join_and_work_up_to_the_limit() -> void:
	var sim := _shop()
	var fleet := sim.forklifts.size()
	check(sim.buy(Market.FORKLIFT) and sim.buy(Market.FORKLIFT))
	check(not sim.buy(Market.FORKLIFT), "max_extra_forklifts = 2")
	check(sim.forklifts.size() == fleet + 2 and sim.kpi.forklifts == fleet + 2)
	var new := sim.forklifts[-1]
	check(new.id == fleet + 1 and new.battery_s == sim.battery_capacity_s)
	for i in 3 * 3600:
		sim.step()
	check(new.busy_s > 0 and new.cells_travelled > 0)
	check(sim.live_kpis().utilisation_pct <= 100)
	check(not events(sim, "FORKLIFT_BOUGHT").is_empty())


func test_long_life_batteries_raise_capacity_and_charge() -> void:
	var sim := _shop()
	var before: Array = sim.forklifts.map(func(f: Forklift) -> float: return f.battery_s)
	var capacity := sim.battery_capacity_s
	check(sim.buy(Market.BATTERY) and sim.battery_capacity_s == capacity * 1.5)
	var after: Array = sim.forklifts.map(func(f: Forklift) -> float: return f.battery_s)
	for i in before.size():
		check(after[i] == before[i] + capacity * 0.5)
	var flat := sim.forklifts[0]
	flat.battery_s = 0
	flat.state = Forklift.State.CHARGING
	while flat.state == Forklift.State.CHARGING:
		sim.step()
	check(flat.battery_s == sim.battery_capacity_s)


func test_buying_costs_credits_and_refuses_when_short_or_off() -> void:
	var sim := _shop(true, 59)
	check(not sim.can_buy(Market.SPEED) and not sim.buy(Market.SPEED))
	sim.credits = 60
	check(sim.buy(Market.SPEED) and sim.credits == 0 and sim.credits_spent == 60)
	check("Turbo motors" in sim.notices[-1])
	var off := _shop(false)
	check(not off.buy(Market.BATTERY) and off.upgrades[Market.BATTERY] == 0)


func test_prices_and_limits_come_from_the_config() -> void:
	var sim := Simulation.new(ScenarioConfig.make({"events_enabled": true, "extra_forklift_cost": 7, "max_extra_forklifts": 1}))
	var item: Dictionary = sim.market().filter(func(i: Dictionary) -> bool: return i.key == Market.FORKLIFT)[0]
	check(item.price == 7 and item.limit == 1)
