class_name Campaign
extends RefCounted
## A tour of the three levels (user://campaign.json). A round is SHIFTS: the warehouse, the harbour and the rail
## terminal, each by day in clear sky, rain and snow, at night in the same three, and once from day into night with
## rain showers at random times. The 21 shifts come in a random order, drawn anew each round from its number.
## A shift needs at least one star to move on; a lost shift is played again. Each level keeps its own credits (those
## left at the end of a won shift, times 10 plus its stars) and market upgrades for its next shift in the round.
## After the 21st shift a new round starts, one step harder (difficulty_for).

const PATH := "user://campaign.json"
const LEVELS: Array[Dictionary] = [
	{"key": "warehouse", "name": "Warehouse", "layout": {}},
	{"key": "harbour", "name": "Harbour", "layout": HarbourLayout.DATA},
	{"key": "rail", "name": "Rail terminal", "layout": RailLayout.RAIL_DATA},
]
## Each level's shifts: start hour, weather all shift ("showers": rain spells at random) and the words for it.
const KINDS: Array[Dictionary] = [
	{"start": 6, "weather": "clear", "words": "day, clear sky"},
	{"start": 6, "weather": "rain", "words": "day, rain all shift"},
	{"start": 6, "weather": "snow", "words": "day, snow all shift"},
	{"start": 21, "weather": "clear", "words": "night, clear sky"},
	{"start": 21, "weather": "rain", "words": "night, rain all shift"},
	{"start": 21, "weather": "snow", "words": "night, snow all shift"},
	{"start": 14, "weather": "showers", "words": "day into night, showers"},
]
static var SHIFTS: Array[Dictionary] = _shifts()

var week := 1  ## the round
var day := 0  ## how many shifts of the round are won: order[day] is the next, SHIFTS.size() when the round is over
var order: Array = []  ## the round's shifts (indices into SHIFTS) in the order they are played
var wallets := {}  ## level index (as a string, as JSON keeps it) -> {credits, upgrades} for its next shift
var days: Array[Dictionary] = []  ## the shifts won this round: {score, stars, on_time_rate_pct, shift}
var best_week := 0.0  ## the best round's score
var last_left := 0  ## the credits the last won shift ended with, before the multiplier
var last_multiplier := 0  ## and its multiplier: 10 plus its stars

var finished: bool:
	get:
		return day >= SHIFTS.size()

var round_score: float:
	get:
		var total := 0.0
		for d in days:
			total += float(d.score)
		return total


func _init() -> void:
	draw_order()


static func _shifts() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for level in LEVELS.size():
		for kind: Dictionary in KINDS:
			list.append({"level": level, "start": kind.start, "weather": kind.weather,
				"title": "%s: %s" % [LEVELS[level].name, kind.words]})
	return list


## Round 1 is easy, round 2 normal, every later one rush hour.
static func difficulty_for(round_number: int) -> String:
	return ["easy", "normal"][round_number - 1] if round_number <= 2 else "rush_hour"


## What a won shift's credits left are multiplied by: 10 plus its stars.
static func credit_multiplier(stars: int) -> int:
	return 10 + stars


## The round's order of shifts, the same every time for the same round.
func draw_order() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * week + 13
	order = range(SHIFTS.size())
	for i in range(order.size() - 1, 0, -1):  # Fisher-Yates
		var j := rng.randi_range(0, i)
		var swap: int = order[i]
		order[i] = order[j]
		order[j] = swap


## The next shift (the last one while the round is over).
func shift() -> Dictionary:
	return SHIFTS[order[mini(day, SHIFTS.size() - 1)]]


## What a level brings to its next shift: {credits, upgrades}; empty for its first shift of the round.
func wallet(level: int) -> Dictionary:
	return wallets.get(str(level), {})


static func load_from(path := PATH) -> Campaign:
	var c := Campaign.new()
	if not FileAccess.file_exists(path):
		return c
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary):
		push_warning("campaign file %s unusable; starting a new round" % path)
		return c
	c.week = maxi(1, int(data.get("week", 1)))
	c.draw_order()
	c.best_week = float(data.get("best_week", 0.0))
	if not data.has("wallets"):  # the old Monday-to-Friday week: its days were not these shifts
		return c
	c.day = clampi(int(data.get("day", 0)), 0, SHIFTS.size())
	var saved: Dictionary = data.get("wallets", {})  # an old week's credits and upgrades are not of any level here
	for level in saved:
		var w: Dictionary = saved[level]
		var bought := {}
		for key in w.get("upgrades", {}):
			bought[key] = int(w.upgrades[key])
		c.wallets[str(level)] = {"credits": int(w.get("credits", 0)), "upgrades": bought}
	var played: Array = data.get("days", [])
	for i in mini(played.size(), c.day):
		var d: Dictionary = played[i]
		c.days.append({"score": float(d.get("score", 0)), "stars": int(d.get("stars", 0)),
			"on_time_rate_pct": float(d.get("on_time_rate_pct", 0)), "shift": int(d.get("shift", c.order[i]))})
	c.day = c.days.size()
	return c


func save(path := PATH) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("cannot save the campaign to %s" % path)
		return
	file.store_string(JSON.stringify({"week": week, "day": day, "wallets": wallets, "days": days,
		"best_week": best_week}, "\t"))
	file.close()


## The next shift's options: door control and forklift rule as the menu has them.
func options_for_day(menu_choices: Dictionary) -> Dictionary:
	var s := shift()
	var options := {
		"difficulty": difficulty_for(week), "door": menu_choices.get("door", "greedy"), "rule": menu_choices.get("rule", "edd"),
		"events": true, "seed": week * 100 + order[mini(day, SHIFTS.size() - 1)] + 1, "start": s.start, "weather": s.weather,
		"layout": LEVELS[s.level].layout, "day": day,
		"day_title": "Round %d (%d/%d)  %s  |  %s" % [week, mini(day, SHIFTS.size() - 1) + 1, SHIFTS.size(), LEVELS[s.level].name,
			difficulty_for(week).replace("_", " ").capitalize()],
	}
	var w := wallet(s.level)
	if not w.is_empty():
		options.carry = {"credits": maxi(int(w.credits), 0), "upgrades": (w.upgrades as Dictionary).duplicate()}
	return options


## After a campaign shift: a won shift moves the round on and leaves its credits and upgrades with its level.
## Returns true when the shift was won.
func finish_day(sim: Simulation) -> bool:
	var grade := sim.grade()
	if not grade.won:
		return false
	var results := sim.results()
	days.append({"score": float(results.score), "stars": int(grade.stars), "on_time_rate_pct": float(results.on_time_rate_pct),
		"shift": order[day]})
	last_left = maxi(sim.credits, 0)
	last_multiplier = credit_multiplier(int(grade.stars))
	var bought := {}
	for key in sim.upgrades:
		if sim.upgrades[key] > 0:
			bought[key] = sim.upgrades[key]
	wallets[str(shift().level)] = {"credits": last_left * last_multiplier, "upgrades": bought}
	day += 1
	if finished:
		best_week = maxf(best_week, round_score)
	return true


## Starts the next round after a finished one, or this round again.
func new_week() -> void:
	if finished:
		week += 1
	day = 0
	wallets.clear()
	days.clear()
	draw_order()


## One line per shift of a level, in the list's order: won (stars and score), next, or still to come.
func day_lines(level: int) -> PackedStringArray:
	var won := {}
	for d in days:
		won[d.shift] = d
	var lines := PackedStringArray()
	for i in SHIFTS.size():
		var s: Dictionary = SHIFTS[i]
		if s.level != level:
			continue
		var words: String = s.title.split(": ")[1]
		if won.has(i):
			lines.append("%s  %s  %.0f" % ["*".repeat(won[i].stars) + "-".repeat(3 - won[i].stars), words, won[i].score])
		elif not finished and order[day] == i:
			lines.append("> " + words)
		else:
			lines.append("     " + words)
	return lines
