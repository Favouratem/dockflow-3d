class_name Replays
extends RefCounted
## Recorded shifts (user://replays/*.json): the shift's options (difficulty, seed, door strategy,
## rule, start hour, weather, the seed of its best forklift protocol; a custom shift's setup and its terminal), what a campaign day brought along (credits and upgrades), the
## player's actions (Simulation.act, with the simulated second of each) and the result. The
## simulation is deterministic, so playing the actions again at the same seconds replays the shift.

const DIR := "user://replays"
const KEEP := 20  ## the newest replays kept
const VERSION := 1


## Writes a replay; returns its path, or "" on failure.
static func save(options: Dictionary, sim: Simulation, carry := {}, dir := DIR) -> String:
	DirAccess.make_dir_recursive_absolute(dir)
	var results := sim.results()
	var data := {
		"version": VERSION,
		"date": Time.get_datetime_string_from_system(false, true),
		"options": _plain(options),
		"carry": carry,
		"actions": sim.actions,
		"score": results.score,
		"on_time_rate_pct": results.on_time_rate_pct,
		"stars": sim.grade().stars,
	}
	var path := "%s/%s.json" % [dir, Time.get_datetime_string_from_system().replace(":", "-")]
	var n := 1
	while FileAccess.file_exists(path):
		n += 1
		path = "%s/%s-%d.json" % [dir, Time.get_datetime_string_from_system().replace(":", "-"), n]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("cannot write replay %s" % path)
		return ""
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	_prune(dir)
	return path


## The replays, newest first: each the saved Dictionary plus "path".
static func list(dir := DIR) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(dir):
		return found
	var names := Array(DirAccess.get_files_at(dir)).filter(func(n: String) -> bool: return n.ends_with(".json"))
	names.sort()
	names.reverse()
	for n: String in names:
		var data := load_file("%s/%s" % [dir, n])
		if not data.is_empty():
			found.append(data)
	return found


static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary) or data.get("version", 0) != VERSION:
		return {}
	data.path = path
	# JSON brings numbers back as floats: the simulated seconds and ids are whole.
	for a: Dictionary in data.get("actions", []):
		a.t = int(a.t)
		for i in a.args.size():
			if a.args[i] is float:
				a.args[i] = int(a.args[i])
	var opts: Dictionary = data.get("options", {})
	for key in ["seed", "start", "speed", "protocol"]:
		if opts.has(key):
			opts[key] = int(opts[key])
	var carry: Dictionary = data.get("carry", {})
	if carry.has("credits"):
		carry.credits = int(carry.credits)
	for key in carry.get("upgrades", {}):
		carry.upgrades[key] = int(carry.upgrades[key])
	return data


## One line for the menu.
static func describe(data: Dictionary) -> String:
	var o: Dictionary = data.get("options", {})
	return "%s  %s  seed %d  %s  %d pts  %.1f %%" % [
		str(data.get("date", "")).substr(0, 16).replace("T", " "),
		o.custom.get("name", "Custom") if o.has("custom") else ("Harbour " if o.get("layout", {}).has("harbour") else ("Rail " if o.get("layout", {}).has("rail") else "")) + SimView.DIFFICULTY_TITLES.get(o.get("difficulty", "normal"), "?"),
		o.get("seed", 0), "*".repeat(int(data.get("stars", 0))) + "-".repeat(3 - int(data.get("stars", 0))),
		int(data.get("score", 0)), float(data.get("on_time_rate_pct", 0.0))]


static func _plain(options: Dictionary) -> Dictionary:
	var plain := {}
	for key in ["difficulty", "door", "rule", "events", "seed", "start", "weather", "day", "custom", "layout", "protocol"]:
		if options.has(key):
			plain[key] = options[key]
	return plain


static func _prune(dir: String) -> void:
	var names := Array(DirAccess.get_files_at(dir)).filter(func(n: String) -> bool: return n.ends_with(".json"))
	names.sort()
	while names.size() > KEEP:
		DirAccess.remove_absolute("%s/%s" % [dir, names.pop_front()])
