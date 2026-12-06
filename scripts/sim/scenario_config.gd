class_name ScenarioConfig
extends RefCounted
## Every parameter of one simulated shift, ported from the 2D game's dockflow/config.py.
## All times are simulated seconds. errors() lists what is wrong (the 2D game raises ValueError).

const DIFFICULTIES := ["easy", "normal", "rush_hour"]
## The 3D game's fleets. The hall's trips are about twice as long as the 2D game's, so Easy and
## Normal get twice the 2D fleet; Rush hour gets as many as Normal. Checked with tools/balance.gd:
## automatic play gets 2 stars on Easy and Normal, and on Rush hour FIFO fails while greedy + EDD
## mostly passes with 1 star, as in the 2D game.
const GAME_FORKLIFTS := {"easy": 8, "normal": 6, "rush_hour": 6}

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
# Market station.
var speed_upgrade_cost := 60
var speed_upgrade_pct := 20
var extra_forklift_cost := 100
var max_extra_forklifts := 2
var battery_upgrade_cost := 50
var battery_upgrade_pct := 50
## 3D only: cells per 100 s of driving before upgrades. The 2D game drives 1 cell (2 m) a second;
## the 3D hall is ten times larger, so its forklifts drive 5 m/s (250).
var forklift_speed_pct := 100
## Score points lost per metre driven. The 2D game's 0.1 suits its small floor; the 3D hall's trips
## are about ten times longer, so its game uses 0.01.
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


## The 3D game: a preset on the big hall, with events, batteries and the market on.
static func game(difficulty: String, seed_value := 1) -> ScenarioConfig:
	var c := preset(difficulty, seed_value)
	c.events_enabled = true
	c.staging_slots = 72
	c.forklift_speed_pct = 250
	c.travel_penalty_per_m = 0.01
	c.forklifts = GAME_FORKLIFTS[difficulty]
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
			"charge_time_s", "charger_slots", "forklift_speed_pct"]:
		if get(name) <= 0:
			out.append("%s must be positive, got %s" % [name, get(name)])
	if max_pallets_per_truck < min_pallets_per_truck:
		out.append("max_pallets_per_truck must be >= min_pallets_per_truck, got %d < %d" % [max_pallets_per_truck, min_pallets_per_truck])
	if door_jam_max_s < door_jam_min_s:
		out.append("door_jam_max_s must be >= door_jam_min_s")
	for name in ["charge_cost", "repair_cost", "door_repair_cost", "credits_per_pallet",
			"speed_upgrade_cost", "speed_upgrade_pct", "extra_forklift_cost", "max_extra_forklifts",
			"battery_upgrade_cost", "battery_upgrade_pct", "handling_time_s", "departure_stagger_s", "travel_penalty_per_m"]:
		if get(name) < 0:
			out.append("%s must be >= 0, got %s" % [name, get(name)])
	if inbound_doors > 10 or outbound_doors > 10:
		out.append("at most 10 inbound and 10 outbound doors fit the terminal layout")
	return out
