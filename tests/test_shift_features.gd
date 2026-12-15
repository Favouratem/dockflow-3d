extends "res://tests/suite.gd"
## New in 3D: the late shift and the dark, priority and chilled pallets, driver breaks, the
## ambulance and the police, the weather forecast and a campaign day's carry-over.

## Nothing happens by itself unless a test turns it on.
const CALM := {"door_failure_mtbf_s": 100000000, "forklift_failure_mtbf_s": 100000000,
	"weather_clear_mean_s": 100000000, "fire_mtbf_s": 100000000,
	"injury_mtbf_s": 100000000, "theft_mtbf_s": 100000000}


func _sim(overrides := {}) -> Simulation:
	var o := {"seed": 3, "events_enabled": true}
	o.merge(CALM, true)
	o.merge(overrides, true)
	return Simulation.new(ScenarioConfig.make(o))


## Every forklift works for the last exit only, so pallets for exit 1 stay in staging.
func _park_forklifts(sim: Simulation) -> void:
	for f in sim.forklifts:
		sim.assign_forklift(f, sim.outbound_doors.size() - 1)


func _steps(sim: Simulation, count: int) -> void:
	for i in count:
		sim.step()


func test_the_2d_rules_have_none_of_it_and_the_game_has_all() -> void:
	var plain := ScenarioConfig.make({})
	check(not plain.special_cargo and not plain.breaks_enabled and not plain.emergencies)
	check(plain.start_hour == 6)
	var game := ScenarioConfig.game("normal", 1, true, 14)
	check(game.special_cargo and game.breaks_enabled and game.emergencies and game.start_hour == 14)
	check(not ScenarioConfig.game("normal", 1, false).emergencies, "no emergencies without random events")
	check(ScenarioConfig.make({"start_hour": 30}).errors().size() > 0)
	check(ScenarioConfig.make({"forced_weather": "fog"}).errors().size() > 0)


func test_the_clock_starts_at_the_shift_hour() -> void:
	check(UiTheme.clock(0) == "06:00")
	check(UiTheme.clock(0, 14) == "14:00")
	check(UiTheme.clock(8 * 3600, 18) == "02:00", UiTheme.clock(8 * 3600, 18))
	var sim := _sim({"start_hour": 14})
	sim.now = 5400
	check(is_equal_approx(sim.clock_hour(), 15.5))


func test_the_dark_slows_unloading_until_the_floodlights_are_bought() -> void:
	check(Market.items(ScenarioConfig.make({})).size() == 3, "no floodlights on the day shift")
	var sim := _sim({"start_hour": 14})
	check(sim.market().size() == 4)
	check(not sim.is_dark())
	check(sim.unload_time_s() == sim.config.unload_time_s)
	sim.now = 6 * 3600  # 20:00
	check(sim.is_dark())
	check(sim.unload_time_s() == sim.config.unload_time_s * 160 / 100, str(sim.unload_time_s()))
	sim.credits = 100
	check(sim.buy(Market.FLOODLIGHTS))
	check(sim.unload_time_s() == sim.config.unload_time_s)
	check(not sim.can_buy(Market.FLOODLIGHTS), "one set of floodlights")


func test_priority_pallets_earn_a_bonus_when_loaded() -> void:
	var sim := _sim({"special_cargo": true, "priority_pct": 100, "cold_truck_pct": 0})
	sim.run()
	check(sim.kpi.loaded > 0)
	check(sim.kpi.priority_loaded == sim.kpi.loaded, "%d of %d" % [sim.kpi.priority_loaded, sim.kpi.loaded])
	check(sim.kpi.bonus == sim.kpi.loaded * sim.config.priority_bonus)
	check(events(sim, "PRIORITY_LOADED").size() == sim.kpi.loaded)
	var plain := _sim()
	plain.run()
	check(plain.kpi.priority_loaded == 0 and plain.kpi.bonus == 0, "no special cargo without the switch")


func test_reefer_trucks_bring_chilled_pallets() -> void:
	var sim := _sim({"special_cargo": true, "cold_truck_pct": 100})
	_steps(sim, 3600)
	var cold := 0
	for truck in sim.yard:
		check(truck.cold)
		for p in truck.pallets:
			cold += 1 if p.cold and not p.priority else 0
	check(cold > 0 or sim.kpi.unloaded > 0)


func test_chilled_pallets_spoil_in_staging() -> void:
	var sim := _sim({"special_cargo": true, "cold_limit_s": 300})
	_park_forklifts(sim)
	var pallet := Pallet.new(900, 0)
	pallet.cold = true
	pallet.unloaded_s = 0
	sim.staging.add(pallet, 0)
	_steps(sim, 299)
	check(sim.staging.slot_of(pallet) >= 0, "still fresh")
	_steps(sim, 2)
	check(sim.staging.slot_of(pallet) < 0, "spoiled and gone")
	check(sim.kpi.spoiled == 1 and pallet.status == Pallet.Status.MISSED)
	check(events(sim, "COLD_SPOILED").size() == 1)


func test_a_driver_past_their_break_is_slower_and_can_be_sent() -> void:
	var sim := _sim({"breaks_enabled": true, "break_every_s": 100, "break_s": 50, "break_grace_s": 100000})
	var f := sim.forklifts[0]
	check(f.break_due_s == 100)
	check(not sim.is_tired(f))
	sim.now = 100
	check(sim.is_tired(f))
	sim.step()
	check(f.speed_pct == sim.speed_pct * sim.config.tired_speed_pct / 100, str(f.speed_pct))
	check(sim.send_on_break(f))
	check(f.state == Forklift.State.TO_BREAK)
	check(not sim.send_on_break(f), "already going")
	check(not sim.send_to_charger(f), "no charging on the way to a break")
	var started := -1
	for i in 400:
		sim.step()
		if started < 0 and f.state == Forklift.State.ON_BREAK:
			started = sim.now
		if f.state == Forklift.State.IDLE and started >= 0:
			break
	check(started >= 0, "reached the break room")
	check(events(sim, "BREAK_STARTED").size() == 1 and events(sim, "BREAK_OVER").size() == 1)
	check(f.break_due_s >= sim.now + 50, "the next break is later")
	check(not sim.is_tired(f))


func test_a_driver_far_past_their_break_takes_it_anyway() -> void:
	var sim := _sim({"breaks_enabled": true, "break_every_s": 300, "break_s": 60, "break_grace_s": 300})
	_steps(sim, 300 + 3 * 600 + 300 + 10)  # breaks are staggered 10 minutes apart
	check(events(sim, "DRIVER_TO_BREAK").size() >= sim.forklifts.size(), str(events(sim, "DRIVER_TO_BREAK").size()))
	check(events(sim, "BREAK_STARTED").size() > 0)


func test_no_breaks_without_the_switch() -> void:
	var sim := _sim({"break_every_s": 60})
	_steps(sim, 600)
	check(events(sim, "DRIVER_TO_BREAK").is_empty())
	check(not sim.send_on_break(sim.forklifts[0]))


func test_a_hurt_driver_waits_for_the_ambulance() -> void:
	var sim := _sim({"emergencies": true})
	var f := sim.forklifts[1]
	sim.injure(f)
	check(f.injured and f.state == Forklift.State.DOWN and sim.injured_forklift == f)
	check(events(sim, "DRIVER_INJURED").size() == 1)
	sim.credits = 10
	check(not sim.call_ambulance(), "too poor")
	_steps(sim, sim.config.forklift_self_repair_s + 10)
	check(f.state == Forklift.State.DOWN, "no recovery on their own")
	check(not sim.send_to_charger(f))
	sim.credits = 100
	check(sim.call_ambulance())
	check(sim.credits == 100 - sim.config.ambulance_cost)
	check(not sim.call_ambulance(), "called once")
	_steps(sim, sim.config.ambulance_response_s + sim.config.treatment_s + 1)
	check(not f.injured and f.state != Forklift.State.DOWN and sim.injured_forklift == null)
	check(events(sim, "DRIVER_REPLACED").size() == 1)


func test_thieves_steal_until_the_police_come() -> void:
	var sim := _sim({"emergencies": true, "theft_every_s": 20})
	_park_forklifts(sim)
	for i in 6:
		sim.staging.add(Pallet.new(900 + i, 0), 0)
	sim.start_theft(0)
	check(sim.theft_door == 0 and events(sim, "THEFT_STARTED").size() == 1)
	_steps(sim, 41)
	check(sim.kpi.stolen == 2, str(sim.kpi.stolen))
	sim.credits = 100
	check(sim.call_police())
	_steps(sim, sim.config.police_response_s + 1)
	check(sim.theft_door < 0)
	check(events(sim, "THIEVES_CAUGHT").size() == 1)
	var stolen := sim.kpi.stolen
	_steps(sim, 100)
	check(sim.kpi.stolen == stolen, "no more thefts")


func test_thieves_left_alone_get_away() -> void:
	var sim := _sim({"emergencies": true, "theft_every_s": 50, "theft_max_s": 200})
	_park_forklifts(sim)
	for i in 6:
		sim.staging.add(Pallet.new(900 + i, 0), 0)
	sim.start_theft(1)
	_steps(sim, 201)
	check(events(sim, "THIEVES_ESCAPED").size() == 1 and sim.theft_door < 0)
	check(sim.kpi.stolen >= 3, str(sim.kpi.stolen))


func test_emergencies_come_by_themselves() -> void:
	var sim := _sim({"emergencies": true, "injury_mtbf_s": 1200, "theft_mtbf_s": 1200, "theft_min_staged": 1})
	sim.run()
	check(not events(sim, "DRIVER_INJURED").is_empty())
	check(not events(sim, "THEFT_STARTED").is_empty())
	var calm := _sim({"injury_mtbf_s": 1, "theft_mtbf_s": 1})
	_steps(calm, 600)
	check(events(calm, "DRIVER_INJURED").is_empty(), "not without the switch")


func test_the_forecast_shows_the_planned_weather() -> void:
	var sim := _sim({"weather_clear_mean_s": 3000})
	check(not sim.weather_plan.is_empty())
	var first: Dictionary = sim.weather_plan[0]
	check(sim.forecast() == first)
	var again := _sim({"weather_clear_mean_s": 3000})
	check(again.weather_plan == sim.weather_plan, "the same plan for the same seed")
	sim.run()
	var changes := events(sim, "WEATHER_CHANGED")
	check(changes[0].sim_time_s == first.start_s, "%d vs %d" % [changes[0].sim_time_s, first.start_s])
	check(changes[0].weather == Simulation.WEATHER_NAMES[first.kind])


func test_forced_weather_lasts_all_shift() -> void:
	var sim := _sim({"forced_weather": "snow"})
	sim.step()
	check(sim.weather == Simulation.Weather.SNOW)
	_steps(sim, 5000)
	check(sim.weather == Simulation.Weather.SNOW)
	check(_sim({"forced_weather": "clear", "weather_clear_mean_s": 10}).weather_plan.is_empty())


func test_showers_come_and_go_and_are_all_rain() -> void:
	var sim := _sim({"forced_weather": "showers", "weather_clear_mean_s": 1800, "start_hour": 14})
	check(sim.weather_plan.size() >= 2, str(sim.weather_plan.size()))
	for spell: Dictionary in sim.weather_plan:
		check(spell.kind == Simulation.Weather.RAIN)
	check(sim.weather_plan[0].start_s > 0, "the shift starts dry")
	check(FleetDashboard.shift_name(21, 8 * 3600) == "Night shift 21:00 - 05:00")
	check(FleetDashboard.shift_name(14, 8 * 3600) == "Late shift 14:00 - 22:00")
	check(FleetDashboard.shift_name(6, 8 * 3600) == "Day shift 06:00 - 14:00")


func test_a_campaign_day_carries_credits_and_upgrades() -> void:
	var sim := _sim({"start_hour": 14})
	var fleet := sim.forklifts.size()
	sim.carry_over(77, {Market.FORKLIFT: 1, Market.SPEED: 1, Market.FLOODLIGHTS: 1})
	check(sim.credits == 77)
	check(sim.forklifts.size() == fleet + 1)
	check(sim.upgrades[Market.SPEED] == 1 and sim.upgrades[Market.FLOODLIGHTS] == 1)
	for f in sim.forklifts:
		check(f.speed_pct == sim.speed_pct)
	check(not sim.can_buy(Market.SPEED), "already owned")


func test_the_fleet_panel_texts() -> void:
	var sim := _sim({"breaks_enabled": true, "emergencies": true, "break_every_s": 100, "break_s": 50, "break_grace_s": 100000})
	var f := sim.forklifts[0]
	check(FleetPanel.task_text(sim, f)[0] == "Idle")
	check(FleetPanel.health_text(sim, f)[0] == "Healthy")
	check(FleetPanel.driver_text(sim, f)[0].begins_with("Break due in"))
	sim.now = 100
	check(FleetPanel.driver_text(sim, f)[0].begins_with("Tired"))
	sim.send_on_break(f)
	sim.step()
	check(FleetPanel.task_text(sim, f)[0] == "Parked: driver on break", FleetPanel.task_text(sim, f)[0])
	check(FleetPanel.driver_text(sim, f)[0].begins_with("On break"))
	var hurt := sim.forklifts[1]
	sim.injure(hurt)
	check(FleetPanel.task_text(sim, hurt)[0] == "Stopped: driver hurt")
	check(FleetPanel.health_text(sim, hurt)[0] == "Injured: call HOSPITAL")
	check(FleetPanel.driver_text(sim, hurt)[0] == "Off: hurt")
	sim.credits = 100
	sim.call_ambulance()
	check(FleetPanel.health_text(sim, hurt)[0].begins_with("Injured: ambulance"))


func test_the_fleet_dashboard_helpers() -> void:
	var sim := _sim({"breaks_enabled": true, "emergencies": true, "break_every_s": 5000, "break_s": 50, "break_grace_s": 500000})
	var f := sim.forklifts[0]
	check(FleetPanel.status(sim, f) == ["Idle", FleetPanel.WARN])
	check(FleetPanel.can_work(f))
	check(FleetPanel.location(sim, f) == "Bay 1", FleetPanel.location(sim, f))
	check(FleetPanel.code(0) == "FLK-001" and FleetPanel.code(11) == "FLK-012")
	check(FleetPanel.alerts(sim).is_empty(), str(FleetPanel.alerts(sim)))
	sim.now = 4100  # the first break is due in under half an hour
	var found := FleetPanel.alerts(sim)
	check(found.size() >= 1 and found[0].forklift == 0 and found[0].text.contains("Break due"), str(found))
	var hurt := sim.forklifts[1]
	sim.injure(hurt)
	check(FleetPanel.status(sim, hurt)[0] == "Hurt" and not FleetPanel.can_work(hurt))
	found = FleetPanel.alerts(sim)
	check(found[0].forklift == 1 and found[0].colour == FleetPanel.BAD, "the worst comes first: %s" % str(found))
	var door := sim.inbound_doors[0]
	door.jammed_until = sim.now + 100
	check(FleetPanel.alerts(sim).any(func(a: Dictionary) -> bool: return a.forklift == -1 and a.text.contains("jammed")))
	f.position = door.position
	check(FleetPanel.location(sim, f) == "IN 1 dock", FleetPanel.location(sim, f))
	sim.send_on_break(f)
	sim.step()
	check(FleetPanel.status(sim, f)[0] == "Break" and not FleetPanel.can_work(f))
	check(FleetDashboard.shift_name(6, 8 * 3600) == "Day shift 06:00 - 14:00")
	check(FleetDashboard.shift_name(14, 8 * 3600) == "Late shift 14:00 - 22:00")
	check(FleetDashboard.operator_name(0) != FleetDashboard.operator_name(1))


func test_forklifts_keep_a_record_of_the_shift() -> void:
	var sim := Simulation.new(ScenarioConfig.game("normal", 4))
	for i in 1200:
		sim.step()
	# Jam the door a forklift is carrying a pallet to: it waits there with the pallet.
	var carrier: Forklift = null
	for i in 600:
		for f in sim.forklifts:
			if f.state == Forklift.State.TO_DROP and f.carried != null and not f.injured:
				carrier = f
		if carrier != null:
			break
		sim.step()
	check(carrier != null, "someone carries a pallet")
	var door := sim.outbound_doors[carrier.carried.route]
	door.jammed_until = sim.now + 400
	for i in 300:
		sim.step()
	check(carrier.door_stops == 1 and carrier.waiting_at_door, "stuck once at %s" % sim.door_name(door))
	check(FleetPanel.status(sim, carrier)[0] == "Stuck" and FleetPanel.location(sim, carrier).begins_with("Stuck at"))
	check(FleetPanel.alerts(sim).any(func(a: Dictionary) -> bool: return a.text.contains("Stuck")))
	for i in 200:
		sim.step()
	check(not carrier.waiting_at_door and carrier.door_stops == 1, "free again once the door opens")
	var moved := 0
	for f in sim.forklifts:
		check(FleetPanel.moved(f) == f.moved_normal + f.moved_priority + f.moved_cold)
		moved += FleetPanel.moved(f)
	check(moved == sim.kpi.loaded, "%d forklift loads, %d loaded" % [moved, sim.kpi.loaded])
	var hurt := sim.forklifts[0]
	sim.injure(hurt)
	check(hurt.injuries == 1 and not hurt.waiting_at_door)
	var rested: Forklift = null
	for f in sim.forklifts:
		if f != hurt and rested == null and sim.send_on_break(f):
			rested = f
	check(rested != null, "a driver can be sent on break")
	var before := rested.breaks_taken
	for i in 3000:
		sim.step()
		if rested.state == Forklift.State.ON_BREAK:
			break
	check(rested.breaks_taken >= before + 1, "break counted")
