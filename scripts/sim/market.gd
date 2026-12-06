class_name Market
extends RefCounted
## The market station: upgrades bought with credits, lasting until the end of the shift
## (dockflow/core/market.py). An item is a Dictionary {key, name, description, price, limit}.

const SPEED := "speed"
const FORKLIFT := "forklift"
const BATTERY := "battery"
const FLOODLIGHTS := "floodlights"  ## 3D: lights the yard, so unloading is not slower in the dark


## The goods on offer, in the order the market shows them (keys 1, 2, 3, and 4 when the shift runs
## into the dark).
static func items(config: ScenarioConfig) -> Array[Dictionary]:
	var list: Array[Dictionary] = [
		{"key": SPEED, "name": "Turbo motors", "description": "All forklifts drive %d %% faster" % config.speed_upgrade_pct,
			"price": config.speed_upgrade_cost, "limit": 1},
		{"key": FORKLIFT, "name": "Extra forklift", "description": "One more forklift joins the fleet, fully charged",
			"price": config.extra_forklift_cost, "limit": config.max_extra_forklifts},
		{"key": BATTERY, "name": "Long-life batteries", "description": "Battery life of all forklifts +%d %%" % config.battery_upgrade_pct,
			"price": config.battery_upgrade_cost, "limit": 1},
	]
	if has_night(config):
		list.append({"key": FLOODLIGHTS, "name": "Yard floodlights", "description": "Unloading keeps its speed after dark",
			"price": config.floodlight_cost, "limit": 1})
	return list


## True when part of the shift is in the dark.
static func has_night(config: ScenarioConfig) -> bool:
	var t := 0
	while t < config.shift_seconds:
		if is_dark_hour(config, config.start_hour + t / 3600.0):
			return true
		t += 600
	return false


static func is_dark_hour(config: ScenarioConfig, hour: float) -> bool:
	hour = fposmod(hour, 24.0)
	return hour >= config.sunset_hour or hour < config.sunrise_hour
