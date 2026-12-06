extends "res://tests/suite.gd"
## New in 3D: the weather (rain drains batteries faster, snow jams doors more often) and fires at
## the dock doors, put out by the fire brigade.

## Only weather and fires happen (the 2D game's events almost never).
const CALM := {"door_failure_mtbf_s": 100000000, "forklift_failure_mtbf_s": 100000000,
	"weather_clear_mean_s": 100000000, "fire_mtbf_s": 100000000}


func _sim(overrides := {}) -> Simulation:
	var o := {"seed": 3, "events_enabled": true}
	o.merge(CALM, true)
	o.merge(overrides, true)
	return Simulation.new(ScenarioConfig.make(o))


func test_rain_drains_batteries_faster_and_clears() -> void:
	var sim := _sim()
	check(sim.battery_drain() == 1.0)
	sim.set_weather(Simulation.Weather.RAIN, 5)
	check(sim.battery_drain() == 1.75, str(sim.battery_drain()))
	check(events(sim, "WEATHER_CHANGED")[0].weather == "rain")
	var f := sim.forklifts[0]
	var pallet := Pallet.new(900, 0)
	sim.staging.add(pallet, 0)
	f.assign(pallet, sim.path(f.position, sim.staging.cell_of(pallet)), sim.handling_time_s)
	var before := f.battery_s
	sim.step()
	check(is_equal_approx(before - f.battery_s, 1.75), "a working second in the rain: %s" % (before - f.battery_s))
	for i in 6:
		sim.step()
	check(sim.weather == Simulation.Weather.CLEAR, "the rain stops after its time")


func test_weather_comes_and_goes_by_itself() -> void:
	var sim := _sim({"weather_clear_mean_s": 600})
	sim.run()
	var changes := events(sim, "WEATHER_CHANGED").map(func(e: Dictionary) -> String: return e.weather)
	check(changes.has("rain") and changes.has("snow") and changes.has("clear"), str(changes))


func test_snow_jams_doors_more_often() -> void:
	var jams := func(snow: bool) -> int:
		var total := 0
		for seed_value in [1, 2, 3]:
			var sim := Simulation.new(ScenarioConfig.make({"seed": seed_value, "events_enabled": true,
				"forklift_failure_mtbf_s": 100000000, "fire_mtbf_s": 100000000,
				"weather_clear_mean_s": 1 if snow else 100000000, "snow_chance_pct": 100,
				"weather_min_s": 30000, "weather_max_s": 30000}))
			sim.run()
			total += events(sim, "INBOUND_DOOR_JAMMED").size() + events(sim, "OUTBOUND_DOOR_JAMMED").size()
		return total
	var clear: int = jams.call(false)
	var snowy: int = jams.call(true)
	check(snowy > clear * 2, "snow %d jams, clear %d" % [snowy, clear])


func test_weather_stays_away_without_random_events() -> void:
	var sim := Simulation.new(ScenarioConfig.make({"seed": 3, "weather_clear_mean_s": 1, "fire_mtbf_s": 1}))
	sim.credits = 500
	for i in 600:
		sim.step()
	check(events(sim, "WEATHER_CHANGED").is_empty() and events(sim, "FIRE_STARTED").is_empty())


func test_fires_only_start_above_50_credits() -> void:
	var sim := _sim({"fire_mtbf_s": 1})
	sim.credits = 50
	for i in 300:
		sim.step()
	check(sim.fire_door == null, "no fire at 50 credits")
	sim.credits = 51
	sim.step()
	check(sim.fire_door != null and sim.fire_door.burning, "a fire above 50 credits")
	check(events(sim, "FIRE_STARTED").size() == 1)
	sim.step()
	check(sim.fires == 1, "one fire at a time")


func test_a_burning_door_takes_no_truck_and_the_brigade_puts_it_out() -> void:
	var sim := _sim()
	sim.credits = 100
	var door := sim.inbound_doors[1]
	sim.start_fire(door)
	check(not door.available and door.blocked)
	check(sim.call_fire_brigade(), "called")
	check(sim.credits == 60 and sim.credits_spent == 40, "the call costs 40: %d" % sim.credits)
	check(not sim.call_fire_brigade(), "already on its way")
	var out_at := sim.now + sim.config.fire_response_s + sim.config.fire_extinguish_s
	check(sim.fire_out_s == out_at, "%d %d" % [sim.fire_out_s, out_at])
	check(run_until(sim, func() -> bool: return sim.fire_door == null))
	check(sim.now - 1 == out_at, "out when the engine has sprayed: %d" % sim.now)
	check(not door.burning and door.available)
	check(events(sim, "FIRE_OUT")[0].brigade)


func test_the_brigade_needs_credits_and_a_fire() -> void:
	var sim := _sim()
	sim.credits = 100
	check(not sim.call_fire_brigade(), "no fire")
	sim.start_fire(sim.outbound_doors[0])
	sim.credits = 39
	check(not sim.call_fire_brigade(), "too few credits")
	check(sim.credits == 39)


func test_a_fire_left_alone_destroys_pallets_then_burns_out() -> void:
	var sim := _sim()
	sim.random_events = false
	var door := sim.inbound_doors[0]
	for f in sim.forklifts:
		sim.assign_forklift(f, 3)  # busy elsewhere: nobody fetches these route 1 pallets
	for i in 3:
		sim.staging.add(Pallet.new(900 + i, 0), 0, door.position)
	sim.start_fire(door)
	for i in sim.config.fire_damage_s * 2 + 1:
		sim.step()
	check(sim.fire_losses == 2 and sim.kpi.missed == 2, "two pallets lost: %d" % sim.fire_losses)
	check(run_until(sim, func() -> bool: return sim.fire_door == null))
	check(sim.now - 1 == sim.config.fire_burnout_s, "burnt out at %d" % sim.now)
	check(not events(sim, "FIRE_OUT")[0].brigade)


func test_a_burning_exit_door_holds_the_loading() -> void:
	var sim := _sim()
	sim.random_events = false
	var door := sim.outbound_doors[0]
	sim.start_fire(door)
	var f := sim.forklifts[0]
	var pallet := Pallet.new(900, 0)
	sim.staging.add(pallet, 0)
	f.assign(pallet, sim.path(f.position, sim.staging.cell_of(pallet)), sim.handling_time_s)
	for i in 200:
		sim.step()
	check(f.carried == pallet and sim.kpi.loaded == 0, "waits at the burning door")
