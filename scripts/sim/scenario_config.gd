class_name ScenarioConfig
extends RefCounted
## Every parameter of one simulated shift, ported from the 2D game's dockflow/config.py.
## All times are simulated seconds. errors() lists what is wrong (the 2D game raises ValueError).

const DIFFICULTIES := ["easy", "normal", "rush_hour"]

var seed := 1
var shift_seconds := 8 * 3600
var inbound_doors := 4
var outbound_doors := 4
var forklifts := 3
var staging_slots := 24
var mean_interarrival_s := 360.0
var min_pallets_per_truck := 6
var max_pallets_per_truck := 14
var unload_time_s := 30
var handling_time_s := 15
var departure_interval_s := 3600
var departure_stagger_s := 600
var snapshot_interval_s := 60
var cell_length_m := 2.0
# Random events, batteries and the charging station.
var events_enabled := false
var door_failure_mtbf_s := 3600
var door_jam_min_s := 600
var door_jam_max_s := 1800
var forklift_failure_mtbf_s := 5400
var forklift_self_repair_s := 2700
var battery_capacity_s := 5400
var charge_time_s := 600
var charger_slots := 2
var charge_cost := 20
var repair_cost := 35
var door_repair_cost := 25
var credits_per_pallet := 1
var start_credits := 0
var star_goals := "standard"  ## Grading.GOALS: a custom shift can have easier or harder stars
# New in 3D: weather and fires, both part of the random events.
## Clear spells last this long on average before rain or snow comes.
var weather_clear_mean_s := 3600
var weather_min_s := 1200  ## a spell of rain or snow lasts from this ...
var weather_max_s := 3000  ## ... to this
var snow_chance_pct := 40  ## of the spells; the others are rain
## Rain: batteries drain faster, by this percentage of the normal rate.
var rain_battery_drain_pct := 175
## Snow: doors jam this many times as often.
var snow_door_failure_factor := 3
## A fire breaks out at a dock door about this often, but only while the player has more than
## fire_min_credits credits; the fire brigade costs fire_call_cost.
var fire_mtbf_s := 5400
var fire_min_credits := 50
var fire_call_cost := 40
var fire_response_s := 240  ## the fire engine's drive from the fire station
var fire_extinguish_s := 90  ## and the time it sprays
var fire_damage_s := 180  ## while it burns, the staged pallet nearest the fire is lost this often
var fire_burnout_s := 2400  ## left alone, the fire burns out by itself after this
## A campaign shift can fix the weather for the whole shift: "rain", "snow" or "clear"; "showers": rain spells at
## random times; "" = random rain and snow.
var forced_weather := ""
# New in 3D: the clock, night and floodlights.
var start_hour := 6  ## 6: the day shift, 06:00-14:00; 14: the late shift, 14:00-22:00
var sunset_hour := 19.5  ## dark from here ...
var sunrise_hour := 5.5  ## ... to here
var dark_unload_pct := 160  ## in the dark, unloading a pallet takes this percentage of the time ...
var floodlight_cost := 45  ## ... unless the yard's floodlights are bought at the market
# New in 3D: special cargo (priority and chilled pallets).
var special_cargo := false
var priority_pct := 10  ## of the pallets on ordinary trucks
var priority_bonus := 5  ## score points for each priority pallet loaded on time, besides the 10
var priority_lead_s := 900  ## priority pallets count as due this much earlier (for the rules)
var cold_truck_pct := 15  ## of the trucks are reefers, every pallet on them chilled
var cold_limit_s := 1500  ## a chilled pallet spoils after this long out of the cold
# New in 3D: drivers need breaks.
var breaks_enabled := false
var break_every_s := 10800  ## a driver needs a break after this much shift time ...
var break_s := 600  ## ... of this length, taken at the forklift's home bay
var break_grace_s := 1800  ## past due this long, the driver goes on break whatever they are doing
var tired_speed_pct := 75  ## a driver past due drives at this percentage of the speed
# New in 3D: emergencies besides fires (with the random events).
var emergencies := false
var injury_mtbf_s := 16200  ## a driver hurt in an accident: the forklift stops ...
var ambulance_cost := 30  ## ... until the player calls an ambulance from the hospital
var ambulance_response_s := 200
var treatment_s := 300  ## then a stand-in driver takes over
var theft_mtbf_s := 14400  ## thieves in the yard, while at least theft_min_staged pallets are staged
var theft_min_staged := 4
var theft_every_s := 180  ## they carry off a staged pallet this often ...
var theft_max_s := 1200  ## ... and drive off after this long, unless the police catch them
var police_cost := 30
var police_response_s := 150
# The harbour level (HarbourSim): inbound doors stand for the berth, outbound ones for the van bays.
var crane_lift_s := 110  ## one lift of 4 pallets from the ship to the quay
var moor_s := 240  ## from a free berth to the first lift: the old ship leaves, the new one ties up
var van_capacity := 10
var van_gap_s := 120  ## from one van leaving its bay to the next one standing there
var gust_mtbf_s := 9000  ## wind too strong for the crane, about this often (3 times as often in rain) ...
var gust_min_s := 300  ## ... for this long
var gust_max_s := 600
var crane_upgrade_cost := 80
var crane_upgrade_pct := 35
# The rail terminal (RailSim): the harbour's values where they fit, and these.
var wagon_unload_s := 80  ## one pallet from a wagon to the platform; every wagon has its own crew
var truck_capacity := 26  ## a 53 ft trailer, one layer of pallets
var van_interval_s := 1800  ## vans leave more often than trucks (departure_interval_s)
var late_train_pct := 30
# Protocols: the seed that draws the shift's best forklift protocol (Protocol); 0 for none.
var protocol_seed := 0
# Market station.
var speed_upgrade_cost := 60
var speed_upgrade_pct := 20
var extra_forklift_cost := 100
var max_extra_forklifts := 2
var battery_upgrade_cost := 50
var battery_upgrade_pct := 50
## Cells per 100 s of driving before upgrades: the 2D game's forklifts drive 1 cell (2 m) a second.
var forklift_speed_pct := 100
## Score points lost per metre driven, as in the 2D game.
var travel_penalty_per_m := 0.1

## Each outbound door serves exactly one destination route.
var routes: int:
	get:
		return outbound_doors


## Overrides by name, e.g. ScenarioConfig.make({"seed": 2, "forklifts": 1}).
static func make(overrides := {}) -> ScenarioConfig:
	var c := ScenarioConfig.new()
	for key: String in overrides:
		assert(key in c, "unknown config field " + key)
		c.set(key, overrides[key])
	return c


## The difficulty presets of the 2D game: "easy", "normal" or "rush_hour".
static func preset(difficulty: String, seed_value := 1) -> ScenarioConfig:
	var c := make({"seed": seed_value})
	match difficulty:
		"easy":
			c.mean_interarrival_s = 540.0
			c.forklifts = 4
			c.departure_interval_s = 4500
		"rush_hour":
			c.mean_interarrival_s = 270.0
			c.forklifts = 2
			c.departure_interval_s = 2700
	return c


## The 3D game: a 2D difficulty preset, with random events (batteries, breakdowns, jams, credits
## and the market; weather, fires and emergencies) on or off as chosen in the menu, and the 3D
## game's special cargo and driver breaks. start_hour 14 plays the late shift into the night.
static func game(difficulty: String, seed_value := 1, events := true, start := 6) -> ScenarioConfig:
	var c := preset(difficulty, seed_value)
	c.events_enabled = events
	c.emergencies = events
	c.special_cargo = true
	c.breaks_enabled = true
	c.start_hour = start
	return c


## The harbour level on a difficulty: big ships instead of trucks, no fires, accidents or thieves.
static func harbour(difficulty: String, seed_value := 1, events := true) -> ScenarioConfig:
	var c := game("normal", seed_value, events)
	c.inbound_doors = 1
	c.staging_slots = HarbourLayout.new().staging_cells.size()
	c.min_pallets_per_truck = 36
	c.max_pallets_per_truck = 52
	c.mean_interarrival_s = {"easy": 3100.0, "normal": 2400.0, "rush_hour": 1900.0}[difficulty]
	c.forklifts = {"easy": 4, "normal": 4, "rush_hour": 3}[difficulty]
	c.forced_weather = ""
	c.departure_stagger_s = 900
	c.emergencies = false
	c.fire_mtbf_s = 1000000000
	c.snow_chance_pct = 0
	return c


## The rail terminal on a difficulty: freight trains, trucks and vans; no fires, accidents or thieves.
static func rail(difficulty: String, seed_value := 1, events := true) -> ScenarioConfig:
	var c := harbour(difficulty, seed_value, events)
	c.staging_slots = RailLayout.new().staging_cells.size()
	c.min_pallets_per_truck = 40
	c.max_pallets_per_truck = 56
	c.moor_s = 90
	c.departure_interval_s = 3600
	c.gust_mtbf_s = 1000000000
	return c


func copy() -> ScenarioConfig:
	var c := ScenarioConfig.new()
	for p in get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.name != "routes":
			c.set(p.name, get(p.name))
	return c


## What is wrong with this configuration; empty when it is valid.
func errors() -> PackedStringArray:
	var out := PackedStringArray()
	for name in ["shift_seconds", "inbound_doors", "outbound_doors", "forklifts", "staging_slots",
			"mean_interarrival_s", "min_pallets_per_truck", "unload_time_s", "departure_interval_s",
			"snapshot_interval_s", "cell_length_m", "door_failure_mtbf_s", "door_jam_min_s",
			"forklift_failure_mtbf_s", "forklift_self_repair_s", "battery_capacity_s",
			"charge_time_s", "charger_slots", "forklift_speed_pct", "weather_clear_mean_s", "weather_min_s",
			"rain_battery_drain_pct", "snow_door_failure_factor", "fire_mtbf_s", "fire_response_s",
			"fire_extinguish_s", "fire_damage_s", "fire_burnout_s", "dark_unload_pct", "cold_limit_s",
			"break_every_s", "break_s", "tired_speed_pct", "injury_mtbf_s", "ambulance_response_s", "treatment_s",
			"theft_mtbf_s", "theft_every_s", "theft_max_s", "police_response_s",
			"crane_lift_s", "van_capacity", "gust_mtbf_s", "wagon_unload_s", "truck_capacity", "van_interval_s"]:
		if get(name) <= 0:
			out.append("%s must be positive, got %s" % [name, get(name)])
	if max_pallets_per_truck < min_pallets_per_truck:
		out.append("max_pallets_per_truck must be >= min_pallets_per_truck, got %d < %d" % [max_pallets_per_truck, min_pallets_per_truck])
	if weather_max_s < weather_min_s:
		out.append("weather_max_s must be >= weather_min_s")
	if snow_chance_pct < 0 or snow_chance_pct > 100:
		out.append("snow_chance_pct must be 0 to 100, got %d" % snow_chance_pct)
	if door_jam_max_s < door_jam_min_s:
		out.append("door_jam_max_s must be >= door_jam_min_s")
	for name in ["charge_cost", "repair_cost", "door_repair_cost", "credits_per_pallet",
			"speed_upgrade_cost", "speed_upgrade_pct", "extra_forklift_cost", "max_extra_forklifts",
			"battery_upgrade_cost", "battery_upgrade_pct", "handling_time_s", "departure_stagger_s", "travel_penalty_per_m",
			"start_credits", "fire_min_credits", "fire_call_cost", "floodlight_cost", "priority_pct", "priority_bonus",
			"priority_lead_s", "cold_truck_pct", "break_grace_s", "ambulance_cost", "police_cost", "theft_min_staged"]:
		if get(name) < 0:
			out.append("%s must be >= 0, got %s" % [name, get(name)])
	if not Grading.GOALS.has(star_goals):
		out.append("star_goals must be one of %s, got %s" % [Grading.GOALS.keys(), star_goals])
	if start_hour < 0 or start_hour > 23:
		out.append("start_hour must be 0 to 23, got %d" % start_hour)
	if not ["", "rain", "snow", "clear", "showers"].has(forced_weather):
		out.append("forced_weather must be rain, snow, clear, showers or empty, got " + forced_weather)
	if inbound_doors > 10 or outbound_doors > 10:
		out.append("at most 10 inbound and 10 outbound doors fit the terminal layout")
	return out
