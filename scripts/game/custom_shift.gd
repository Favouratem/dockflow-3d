class_name CustomShift
extends RefCounted
## A shift the player sets up (the menu's Customise page): a terminal and a choice for every field
## below. Saved as plain {name, terminal, field: value} by Library; config() turns it into the
## simulation's ScenarioConfig. A value that is not one of a field's choices becomes its default, so
## an edited or old file always gives a shift that can be played.

const FIELDS: Array[Dictionary] = [
	{"key": "forklifts", "title": "Forklifts", "default": 3, "values": [1, 2, 3, 4, 5, 6], "label": "%d"},
	{"key": "hours", "title": "Shift length", "default": 8, "values": [2, 4, 6, 8, 10, 12], "label": "%d hours"},
	{"key": "start", "title": "Starts at", "default": 6, "values": [0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22], "label": "%02d:00"},
	{"key": "arrival_min", "title": "A truck every", "default": 6, "values": [3, 4, 5, 6, 7, 9, 12, 15], "label": "%d min"},
	{"key": "pallets", "title": "Pallets per truck", "default": "6-14", "values": ["4-8", "6-14", "10-18", "14-24"], "label": "%s"},
	{"key": "departure_min", "title": "Trucks leave every", "default": 60, "values": [30, 45, 60, 75, 90], "label": "%d min"},
	{"key": "special", "title": "Special cargo", "default": "some", "values": ["none", "some", "a lot"], "label": "%s"},
	{"key": "weather", "title": "Weather", "default": "forecast", "values": ["forecast", "clear", "rain", "snow"], "label": "%s"},
	{"key": "breakdowns", "title": "Batteries, faults", "default": "on", "values": ["on", "off"], "label": "%s"},
	{"key": "emergencies", "title": "Emergencies", "default": "normal", "values": ["none", "rare", "normal", "often"], "label": "%s"},
	{"key": "breaks", "title": "Driver breaks", "default": "on", "values": ["on", "off"], "label": "%s"},
	{"key": "credits", "title": "Starting credits", "default": 0, "values": [0, 50, 100, 200, 500], "label": "%d"},
	{"key": "stars", "title": "Star goals", "default": "standard", "values": ["relaxed", "standard", "strict"], "label": "%s"},
]
const SPECIAL := {"none": [0, 0], "some": [10, 15], "a lot": [25, 35]}  ## priority %, reefer trucks %
const EMERGENCY_GAP := {"rare": 2.0, "normal": 1.0, "often": 0.4}  ## times the usual time between them
const NEVER_S := 1000000000


## Every field with a usable value, whatever data holds (numbers come back from JSON as floats).
static func clean(data: Dictionary) -> Dictionary:
	var out := {"name": str(data.get("name", "Custom shift")), "terminal": str(data.get("terminal", Library.STANDARD))}
	for field in FIELDS:
		out[field.key] = field.values[index_of(field, data.get(field.key, field.default))]
	return out


## The index of a value among the field's choices; its default's when it is not one.
static func index_of(field: Dictionary, value: Variant) -> int:
	var wanted := str(int(value)) if value is float else str(value)
	for i in field.values.size():
		if str(field.values[i]) == wanted:
			return i
	return field.values.find(field.default)


static func labels(field: Dictionary) -> Array:
	return field.values.map(func(v: Variant) -> String: return field.label % v)


## One line for the menu.
static func describe(data: Dictionary) -> String:
	var d := clean(data)
	return "%s, %d forklift%s, %d h from %02d:00" % [d.terminal, d.forklifts, "" if d.forklifts == 1 else "s", d.hours, d.start]


## The simulation's parameters. The doors and the staging come from the terminal (SimView.start).
static func config(data: Dictionary, seed_value: int) -> ScenarioConfig:
	var d := clean(data)
	var c := ScenarioConfig.game("normal", seed_value, d.breakdowns == "on", d.start)
	c.forklifts = d.forklifts
	c.shift_seconds = d.hours * 3600
	c.mean_interarrival_s = d.arrival_min * 60.0
	c.min_pallets_per_truck = int(d.pallets.get_slice("-", 0))
	c.max_pallets_per_truck = int(d.pallets.get_slice("-", 1))
	c.departure_interval_s = d.departure_min * 60
	c.special_cargo = d.special != "none"
	c.priority_pct = SPECIAL[d.special][0]
	c.cold_truck_pct = SPECIAL[d.special][1]
	c.forced_weather = "" if d.weather == "forecast" else d.weather
	if d.emergencies == "none":
		c.emergencies = false
		c.fire_mtbf_s = NEVER_S
	else:
		var gap: float = EMERGENCY_GAP[d.emergencies]
		c.fire_mtbf_s = int(c.fire_mtbf_s * gap)
		c.injury_mtbf_s = int(c.injury_mtbf_s * gap)
		c.theft_mtbf_s = int(c.theft_mtbf_s * gap)
	c.breaks_enabled = d.breaks == "on"
	c.start_credits = d.credits
	c.star_goals = d.stars
	return c
