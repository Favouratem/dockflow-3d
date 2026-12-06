extends RefCounted
## The charging rules, ported from the 2D game's tests/test_events.py.

const DT := 0.1

var runner: Object


func check(condition: bool, message: String) -> void:
	runner.call("check", condition, message)


func _quiet(count := 4) -> Fleet:
	var fleet := Fleet.new(TerminalLayout.hall(), count)
	fleet.random_events = false
	fleet.auto_charge_below = 0.0
	return fleet


func _run_until(fleet: Fleet, condition: Callable, limit_s := 2000.0) -> bool:
	var t := 0.0
	while t < limit_s:
		if condition.call():
			return true
		fleet.step(DT)
		t += DT
	check(false, "condition never met")
	return false


func test_charging_needs_events() -> void:
	var fleet := _quiet()
	fleet.events_enabled = false
	fleet.credits = 1000
	check(not fleet.send_to_charger(fleet.forklifts[0]), "sent with events off")


func test_batteries_start_at_staggered_levels() -> void:
	var levels: Array = []
	for f in _quiet().forklifts:
		levels.append(f.battery_s)
	var sorted := levels.duplicate()
	sorted.sort()
	sorted.reverse()
	check(levels == sorted and levels[0] > levels[3], "levels %s" % [levels])


func test_battery_drains_with_work_and_stops_the_forklift_at_zero() -> void:
	var fleet := _quiet()
	var flat := fleet.forklifts[3]  # starts at 40 %
	var idle := Fleet.new(TerminalLayout.hall(), 1)
	idle.demo_work = false
	var start := idle.forklifts[0].battery_s
	idle.step(10.0)
	check(idle.forklifts[0].battery_s == start, "an idle forklift used its battery")
	_run_until(fleet, func() -> bool: return flat.state == Fleet.State.DOWN)
	check(flat.flat and not flat.broken, "stopped without being flat")
	check(" ".join(fleet.notices).contains("battery empty"), "no notice")
	fleet.credits = Fleet.CHARGE_COST
	check(fleet.charge_price(flat) == Fleet.CHARGE_COST, "price")
	check(fleet.send_to_charger(flat), "refused")
	_run_until(fleet, func() -> bool: return flat.state == Fleet.State.IDLE)
	check(is_equal_approx(flat.battery_s, fleet.battery_capacity_s), "not full: %f" % flat.battery_s)


func test_repair_at_the_charger_costs_more_and_takes_time() -> void:
	var fleet := _quiet()
	var f := fleet.forklifts[0]
	fleet.break_forklift(f)
	fleet.credits = Fleet.REPAIR_COST
	check(fleet.charge_price(f) == Fleet.REPAIR_COST, "price")
	check(fleet.send_to_charger(f) and fleet.credits == 0, "not paid")
	_run_until(fleet, func() -> bool: return f.state == Fleet.State.CHARGING)
	var arrived := fleet.now
	_run_until(fleet, func() -> bool: return f.state == Fleet.State.IDLE)
	check(fleet.now - arrived >= fleet.charge_time_s / 4.0 - DT, "repair too quick")
	check(not f.broken and is_equal_approx(f.battery_s, fleet.battery_capacity_s), "not repaired")


func test_broken_forklift_repairs_itself_after_the_set_time() -> void:
	var fleet := _quiet()
	var f := fleet.forklifts[0]
	fleet.break_forklift(f)
	_run_until(fleet, func() -> bool: return f.state != Fleet.State.DOWN)
	check(fleet.now >= fleet.self_repair_s - DT and not f.broken, "recovered at %f" % fleet.now)


func test_send_to_charger_refusals() -> void:
	var fleet := _quiet()
	var f := fleet.forklifts[0]
	check(not fleet.send_to_charger(f), "sent without credits")
	fleet.credits = 100
	check(fleet.send_to_charger(f), "refused")
	check(not fleet.send_to_charger(f), "sent twice")
	check(fleet.credits == 100 - Fleet.CHARGE_COST, "credits %d" % fleet.credits)


func test_loaded_forklift_delivers_before_charging() -> void:
	var fleet := _quiet()
	_run_until(fleet, func() -> bool: return fleet.forklifts.any(func(x: Fleet.Forklift) -> bool: return x.state == Fleet.State.TO_DROP))
	var f: Fleet.Forklift = fleet.forklifts.filter(func(x: Fleet.Forklift) -> bool: return x.state == Fleet.State.TO_DROP)[0]
	fleet.credits = 100
	var before := fleet.credits
	check(fleet.send_to_charger(f) and f.charge_requested, "not requested")
	_run_until(fleet, func() -> bool: return f.state == Fleet.State.TO_CHARGER or f.state == Fleet.State.CHARGING)
	check(fleet.credits >= before - Fleet.CHARGE_COST + Fleet.CREDITS_PER_PALLET, "pallet not delivered")


func test_forklift_on_its_way_to_a_pallet_leaves_it_for_others() -> void:
	var fleet := _quiet()
	var f := fleet.forklifts[0]
	_run_until(fleet, func() -> bool: return f.state == Fleet.State.TO_PICKUP)
	var pallet := f.pickup
	fleet.credits = 100
	check(fleet.send_to_charger(f), "refused")
	check(f.state == Fleet.State.TO_CHARGER and not fleet._claimed.has(pallet), "pallet still claimed")


func test_breakdown_after_paying_still_goes_to_the_charger() -> void:
	var fleet := _quiet()
	_run_until(fleet, func() -> bool: return fleet.forklifts.any(func(x: Fleet.Forklift) -> bool: return x.state == Fleet.State.TO_DROP))
	var f: Fleet.Forklift = fleet.forklifts.filter(func(x: Fleet.Forklift) -> bool: return x.state == Fleet.State.TO_DROP)[0]
	fleet.credits = 100
	fleet.send_to_charger(f)
	fleet.break_forklift(f)
	check(f.state == Fleet.State.TO_CHARGER, "state %d" % f.state)


func test_charger_serves_two_forklifts_at_a_time() -> void:
	var fleet := _quiet(3)
	fleet.demo_work = false
	for f in fleet.forklifts:
		f.battery_s = 0.0
		fleet.credits = 100
		fleet.send_to_charger(f)
	_run_until(fleet, func() -> bool: return fleet.forklifts.all(func(x: Fleet.Forklift) -> bool: return x.state == Fleet.State.CHARGING))
	fleet.step(1.0)
	var charged := fleet.forklifts.filter(func(x: Fleet.Forklift) -> bool: return x.battery_s > 0.0)
	check(charged.size() == Fleet.CHARGER_SLOTS, "%d charging" % charged.size())
	var spots: Array = fleet.forklifts.map(func(x: Fleet.Forklift) -> int: return fleet.station_spot(x))
	spots.sort()
	check(spots == [0, 1, 2], "spots %s" % [spots])
	_run_until(fleet, func() -> bool: return fleet.forklifts.all(func(x: Fleet.Forklift) -> bool: return x.state == Fleet.State.IDLE))
	check(fleet.forklifts.all(func(x: Fleet.Forklift) -> bool: return fleet.station_spot(x) == -1), "spots not freed")


func test_auto_charge_pays_and_sends_low_forklifts() -> void:
	var fleet := _quiet()
	fleet.auto_charge_below = 0.5
	fleet.credits = 100
	fleet.step(DT)
	var low := fleet.forklifts[3]  # 40 %
	check(low.state == Fleet.State.TO_CHARGER or low.charge_requested, "not sent")
	check(fleet.forklifts[0].state != Fleet.State.TO_CHARGER, "a full forklift was sent")
