class_name Protocol
extends RefCounted
## The forklift protocol (dispatch rule) that works best in one shift, drawn at random from the shift's
## protocol seed. While the forklifts follow it they work BOOST times as fast and their pallets earn
## BOOST times the credits (Simulation.boost). Finding it is the player's job:
##   - a clue at the start fits two protocols, the best one and one other;
##   - a protocol has to settle for SETTLE_S before the shift shows whether it matches;
##   - half way through the shift the manager suggests one, and is right ADVICE_PCT % of the time.

const SETTLE_S := 600
const BOOST := 2
const ADVICE_PCT := 30
## Both protocols of a pair fit its clue. Keys: the two names in DispatchRules.NAMES order.
const CLUES := {
	"fifo+edd": "The clock matters most today, not the distance.",
	"fifo+nearest": "Keep it simple today: forget the departure times.",
	"fifo+weighted": "Neither the next departure alone nor the shortest drive alone wins today.",
	"edd+nearest": "Look at one thing only today: the departures or the distance.",
	"edd+weighted": "Keep an eye on the departure times today.",
	"nearest+weighted": "Long drives cost too much today.",
}

var best := ""
var clue := ""
var advice := ""  ## what the manager will suggest
var since_s := 0  ## when the forklifts took up their present protocol
var tried := {}  ## protocol -> did it match, once settled
var matched_s := 0  ## seconds of the shift spent with the right protocol


func _init(protocol_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = protocol_seed * 48271 + 101
	var names := DispatchRules.NAMES
	var pick := rng.randi_range(0, names.size() - 1)
	best = names[pick]
	var others := [0, 1, 2, 3].filter(func(i: int) -> bool: return i != pick)
	var decoy: int = others[rng.randi_range(0, 2)]
	clue = CLUES["%s+%s" % [names[mini(pick, decoy)], names[maxi(pick, decoy)]]]
	advice = best if rng.randi_range(1, 100) <= ADVICE_PCT else names[others[rng.randi_range(0, 2)]]


func settled(now: int) -> bool:
	return now - since_s >= SETTLE_S


func matches(rule: String, now: int) -> bool:
	return rule == best and settled(now)


## The manager knows what was tried: instead of a protocol already ruled out they name another one, which is
## no better, so they are still right just ADVICE_PCT % of the time.
func advise() -> String:
	if advice != best and tried.has(advice):
		for rule: String in DispatchRules.NAMES:
			if rule != best and not tried.has(rule):
				advice = rule
				break
	return advice


## The line under the forklift rule on the dashboard.
func status(rule: String, now: int) -> String:
	if matches(rule, now) and tried.has(rule):
		return "MATCH: speed and credits x%d" % BOOST
	var left := maxi(SETTLE_S - (now - since_s), 0)
	var text := "No match today" if tried.get(rule, true) == false else "Settling in: %02d:%02d" % [left / 60, left % 60]
	var out := tried.keys().filter(func(r: String) -> bool: return r != rule and not tried[r])
	return text + ("   Not: " + ", ".join(out) if not out.is_empty() else "")
