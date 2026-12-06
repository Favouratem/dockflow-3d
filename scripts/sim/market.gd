class_name Market
extends RefCounted
## The market station: upgrades bought with credits, lasting until the end of the shift
## (dockflow/core/market.py). An item is a Dictionary {key, name, description, price, limit}.

const SPEED := "speed"
const FORKLIFT := "forklift"
const BATTERY := "battery"


## The goods on offer, in the order the market shows them (keys 1, 2, 3).
static func items(config: ScenarioConfig) -> Array[Dictionary]:
	return [
		{"key": SPEED, "name": "Turbo motors", "description": "All forklifts drive %d %% faster" % config.speed_upgrade_pct,
			"price": config.speed_upgrade_cost, "limit": 1},
		{"key": FORKLIFT, "name": "Extra forklift", "description": "One more forklift joins the fleet, fully charged",
			"price": config.extra_forklift_cost, "limit": config.max_extra_forklifts},
		{"key": BATTERY, "name": "Long-life batteries", "description": "Battery life of all forklifts +%d %%" % config.battery_upgrade_pct,
			"price": config.battery_upgrade_cost, "limit": 1},
	]
