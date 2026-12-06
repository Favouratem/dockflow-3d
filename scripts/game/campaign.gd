class_name Campaign
extends RefCounted
## A week of shifts (user://campaign.json): Monday calm, Tuesday normal, Wednesday snow, Thursday the
## late shift into the night, Friday rush hour. The credits left at the end of a won day are
## multiplied by 10 plus the day's stars (credit_multiplier) and carry over to the next day with the
## market upgrades bought. A day needs at least one star to move on; a lost day
## is played again. After Friday the week's score is the sum of its days, and a new week starts.

const PATH := "user://campaign.json"
const DAYS: Array[Dictionary] = [
	{"name": "Monday", "title": "Monday: a calm start", "difficulty": "easy", "start": 6, "weather": "clear"},
	{"name": "Tuesday", "title": "Tuesday: a normal day", "difficulty": "normal", "start": 6, "weather": ""},
	{"name": "Wednesday", "title": "Wednesday: snow all day", "difficulty": "normal", "start": 6, "weather": "snow"},
	{"name": "Thursday", "title": "Thursday: the late shift", "difficulty": "normal", "start": 14, "weather": ""},
	{"name": "Friday", "title": "Friday: rush hour", "difficulty": "rush_hour", "start": 6, "weather": ""},
]

var week := 1
var day := 0  ## the next day to play, 0 (Monday) .. DAYS.size() (the week is over)
var credits := -1  ## brought into the next day; -1: the difficulty's starting credits
var upgrades := {}  ## Market key -> count, brought into the next day
var days: Array[Dictionary] = []  ## the days played this week: {score, stars, on_time_rate_pct}
var best_week := 0.0
var last_left := 0  ## the credits the last won day ended with, before the multiplier
var last_multiplier := 0  ## and its multiplier: 10 plus its stars

var finished: bool:
	get:
		return day >= DAYS.size()

var week_score: float:
	get:
		var total := 0.0
		for d in days:
			total += float(d.score)
		return total


static func load_from(path := PATH) -> Campaign:
	var c := Campaign.new()
	if not FileAccess.file_exists(path):
		return c
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary):
		push_warning("campaign file %s unusable; starting a new week" % path)
		return c
	c.week = maxi(1, int(data.get("week", 1)))
	c.day = clampi(int(data.get("day", 0)), 0, DAYS.size())
	c.credits = int(data.get("credits", -1))
	c.best_week = float(data.get("best_week", 0.0))
	var bought: Dictionary = data.get("upgrades", {})
	for key in bought:
		c.upgrades[key] = int(bought[key])
	for d: Dictionary in data.get("days", []):
		c.days.append({"score": float(d.get("score", 0)), "stars": int(d.get("stars", 0)), "on_time_rate_pct": float(d.get("on_time_rate_pct", 0))})
	return c


func save(path := PATH) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("cannot save the campaign to %s" % path)
		return
	file.store_string(JSON.stringify({"week": week, "day": day, "credits": credits, "upgrades": upgrades,
		"days": days, "best_week": best_week}, "\t"))
	file.close()


## What a won day's credits left are multiplied by: 10 plus its stars.
static func credit_multiplier(stars: int) -> int:
	return 10 + stars


## The shift options of the next day: door control and forklift rule as the menu has them.
func options_for_day(menu_choices: Dictionary) -> Dictionary:
	var d: Dictionary = DAYS[mini(day, DAYS.size() - 1)]
	var options := {
		"difficulty": d.difficulty, "door": menu_choices.get("door", "greedy"), "rule": menu_choices.get("rule", "edd"),
		"events": true, "seed": week * 100 + day + 1, "start": d.start, "weather": d.weather,
		"day": day, "day_title": "Week %d, %s" % [week, d.title],
	}
	if day > 0:
		options.carry = {"credits": maxi(credits, 0), "upgrades": upgrades.duplicate()}
	return options


## After a campaign day: a won day moves the week on and carries its credits and upgrades.
## Returns true when the day was won.
func finish_day(sim: Simulation) -> bool:
	var grade := sim.grade()
	if not grade.won:
		return false
	var results := sim.results()
	days.append({"score": float(results.score), "stars": int(grade.stars), "on_time_rate_pct": float(results.on_time_rate_pct)})
	last_left = maxi(sim.credits, 0)
	last_multiplier = credit_multiplier(int(grade.stars))
	credits = last_left * last_multiplier
	upgrades = {}
	for key in sim.upgrades:
		if sim.upgrades[key] > 0:
			upgrades[key] = sim.upgrades[key]
	day += 1
	if finished:
		best_week = maxf(best_week, week_score)
	return true


func new_week() -> void:
	if finished:
		week += 1
	day = 0
	credits = -1
	upgrades = {}
	days.clear()


## One line per day for the menu: done (stars and score), next, or still to come.
func day_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	for i in DAYS.size():
		var d: Dictionary = DAYS[i]
		if i < days.size():
			var r: Dictionary = days[i]
			lines.append("%s   %s   %.0f pts" % [d.title, "*".repeat(r.stars) + "-".repeat(3 - r.stars), r.score])
		elif i == day:
			lines.append("> %s" % d.title)
		else:
			lines.append("   %s" % d.title)
	return lines
