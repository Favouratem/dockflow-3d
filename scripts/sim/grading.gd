class_name Grading
extends RefCounted
## What winning a shift means: 0 to 3 stars (dockflow/core/grading.py).
## Graded on the on-time rate and the trucks still waiting in the yard at the end, so leaving
## trucks outside cannot win. A grade is a Dictionary {stars, title, won, star_text}.

const RULES := [
	{"stars": 3, "title": "Excellent shift", "min_on_time_pct": 98.0, "max_trucks_waiting": 0},
	{"stars": 2, "title": "Good shift", "min_on_time_pct": 95.0, "max_trucks_waiting": 5},
	{"stars": 1, "title": "Shift passed", "min_on_time_pct": 90.0, "max_trucks_waiting": 10},
]
## How much easier or harder a custom shift's stars are: points added to the on-time rates above.
const GOALS := {"relaxed": -10.0, "standard": 0.0, "strict": 1.5}
const FAILED := "Shift failed"


static func grade(stars: int, title: String) -> Dictionary:
	return {"stars": stars, "title": title, "won": stars > 0, "star_text": "*".repeat(stars) + "-".repeat(3 - stars)}


## The best grade whose two conditions are both met, else a failed shift.
static func shift_grade(on_time_rate_pct: float, trucks_waiting: int, goals := "standard") -> Dictionary:
	var result := grade(0, FAILED)
	for rule in RULES:
		if on_time_rate_pct >= rule.min_on_time_pct + GOALS[goals] and trucks_waiting <= rule.max_trucks_waiting:
			result = grade(rule.stars, rule.title)
			break
	result.goals = goals
	return result


## What the next star needs, or "" at three stars.
static func next_goal(current: Dictionary) -> String:
	var lines := requirements(current.get("goals", "standard"))
	for i in RULES.size():
		if RULES[i].stars == current.stars + 1:
			return lines[i]
	return ""


## One line per grade, for the HUD and the results.
static func requirements(goals := "standard") -> PackedStringArray:
	var lines := PackedStringArray()
	for rule in RULES:
		var trucks := "no truck" if rule.max_trucks_waiting == 0 else "<= %d" % rule.max_trucks_waiting
		lines.append("%d star%s: on time >= %s %%, %s waiting at the end" % [rule.stars, "s" if rule.stars > 1 else "", String.num(rule.min_on_time_pct + GOALS[goals], 1).trim_suffix(".0"), trucks])
	return lines
