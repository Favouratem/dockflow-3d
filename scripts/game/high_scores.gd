class_name HighScores
extends RefCounted
## The best 10 shifts, highest score first, as in the 2D game (dockflow/persistence/highscores.py).
## Each entry is {name, score, difficulty, on_time_rate_pct, date}. Stored as JSON in
## a file (PATHS); a missing or broken file starts an empty table.

## One table per place. Shifts with a forklift protocol to find can double their pace, so they have tables
## of their own; OLD are the tables of the shifts before protocols, which are only shown.
const PATHS := {
	"warehouse": "user://highscores_protocols.json",
	"harbour": "user://harbour_highscores_protocols.json",
	"rail": "user://rail_highscores.json",
}
const OLD := {"warehouse": "user://highscores.json", "harbour": "user://harbour_highscores.json"}
const SIZE := 10

var path := ""
var entries: Array[Dictionary] = []


static func load_from(file_path: String) -> HighScores:
	var table := HighScores.new()
	table.path = file_path
	if FileAccess.file_exists(file_path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(file_path))
		if data is Array:
			for item: Variant in data:
				if item is Dictionary and item.has("score"):
					table.entries.append({
						"name": str(item.get("name", "Player")), "score": float(item.score),
						"difficulty": str(item.get("difficulty", "")),
						"on_time_rate_pct": float(item.get("on_time_rate_pct", 0.0)), "date": str(item.get("date", "")),
					})
		else:
			push_warning("high-score file %s unusable; starting empty" % file_path)
	table._sort()
	return table


func best() -> Variant:
	return entries[0].score if not entries.is_empty() else null


func qualifies(score: float) -> bool:
	return entries.size() < SIZE or score > entries[-1].score


## Inserts an entry and saves; returns its 0-based rank, or -1 if it did not qualify.
func add(entry: Dictionary) -> int:
	if not qualifies(entry.score):
		return -1
	entries.append(entry)
	_sort()
	save()
	return entries.find(entry)


func save() -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("cannot save high scores to %s" % path)
		return
	file.store_string(JSON.stringify(entries, "  "))


func _sort() -> void:
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
	entries = entries.slice(0, SIZE)
