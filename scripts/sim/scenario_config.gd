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
## and the market) on or off as chosen in the menu.
static func game(difficulty: String, seed_value := 1, events := true) -> ScenarioConfig:
	var c := preset(difficulty, seed_value)
	c.events_enabled = events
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
			"fire_extinguish_s", "fire_damage_s", "fire_burnout_s"]:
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
			"fire_min_credits", "fire_call_cost"]:
		if get(name) < 0:
			out.append("%s must be >= 0, got %s" % [name, get(name)])
	if inbound_doors > 10 or outbound_doors > 10:
		out.append("at most 10 inbound and 10 outbound doors fit the terminal layout")
	return out
