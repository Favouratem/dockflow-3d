class_name EventLog
extends RefCounted
## Writes a shift's events to a CSV file, one row per event, as the 2D game's CsvEventLogger:
## user://logs/events_game_<stamp>_s<seed>.csv with columns
## sim_time_s, event, truck_id, pallet_id, door_id, forklift_id (empty where an id does not apply).

const COLUMNS := ["sim_time_s", "event", "truck_id", "pallet_id", "door_id", "forklift_id"]

var path := ""
var _file: FileAccess


## Opens a new log for a shift with this seed; false (and no log) when it cannot be written.
func open(seed_value: int, folder := "user://logs") -> bool:
	DirAccess.make_dir_recursive_absolute(folder)
	var stamp := Time.get_datetime_string_from_system().replace("-", "").replace(":", "").replace("T", "_")
	path = "%s/events_game_%s_s%d.csv" % [folder, stamp, seed_value]
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		push_warning("cannot write game log %s; logging disabled" % path)
		return false
	_file.store_line(",".join(COLUMNS))
	return true


func write(event: Dictionary) -> void:
	if _file == null:
		return
	var row := PackedStringArray()
	for column: String in COLUMNS:
		row.append(str(event[column]) if event.has(column) and event[column] != null else "")
	_file.store_line(",".join(row))


func close() -> void:
	if _file != null:
		_file.close()
		_file = null
