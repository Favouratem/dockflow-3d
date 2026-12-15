extends "res://tests/suite.gd"
## The game around the simulation, as the 2D game's tests/test_persistence.py and the tutorial's
## step table: settings, high scores, the CSV event log.

const DIR := "user://test_tmp"


func _path(file: String) -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	return DIR + "/" + file


## Deletes a test file, and the test folder once it is empty.
func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	if DirAccess.get_files_at(DIR).is_empty():
		DirAccess.remove_absolute(DIR)


func test_settings_round_trip_and_clean_values() -> void:
	var path := _path("settings.json")
	var s := GameSettings.new()
	s.sound_enabled = false
	s.volume = 1.7
	s.music_volume = -2.0
	s.sfx_volume = 0.3
	s.speed = 3
	s.player_name = "  A very long player name  "
	s.save(path)
	var back := GameSettings.load_from(path)
	check(not back.sound_enabled and back.volume == 1.0 and back.speed == 1, "%s %s %s" % [back.sound_enabled, back.volume, back.speed])
	check(back.player_name == "A very long", "trimmed, cut to 12, trimmed: '%s'" % back.player_name)
	check(back.music_volume == 0.0 and is_equal_approx(back.sfx_volume, 0.3), "%s %s" % [back.music_volume, back.sfx_volume])
	_remove(path)


func test_missing_or_broken_settings_give_defaults() -> void:
	var path := _path("broken.json")
	check(GameSettings.load_from(path).player_name == "Player")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{not json")
	file.close()
	var s := GameSettings.load_from(path)
	check(s.sound_enabled and s.speed == 1 and s.player_name == "Player")
	_remove(path)


func test_high_scores_keep_the_best_ten_in_order() -> void:
	_remove(DIR + "/scores.json")
	var path := _path("scores.json")
	var table := HighScores.load_from(path)
	for score in [50.0, 10.0, 90.0, 30.0, 70.0, 20.0, 80.0, 40.0, 60.0, 100.0]:
		table.add({"name": "P", "score": score, "difficulty": "easy", "on_time_rate_pct": 99.0, "date": "2026-12-06"})
	check(table.entries.size() == 10 and table.entries[0].score == 100.0 and table.entries[-1].score == 10.0)
	check(table.add({"name": "Low", "score": 5.0, "difficulty": "easy", "on_time_rate_pct": 50.0, "date": ""}) == -1, "too low to enter")
	check(table.add({"name": "Mid", "score": 55.0, "difficulty": "normal", "on_time_rate_pct": 97.0, "date": ""}) == 5, "ranked 6th")
	var back := HighScores.load_from(path)
	check(back.entries.size() == 10 and back.entries[5].name == "Mid" and back.best() == 100.0, "saved and loaded")
	_remove(path)


func test_event_log_writes_the_2d_columns() -> void:
	var log := EventLog.new()
	check(log.open(42, DIR))
	log.write({"sim_time_s": 66, "event": "DOCKED", "truck_id": 0, "door_id": 1})
	log.write({"sim_time_s": 95, "event": "PALLET_UNLOADED", "truck_id": 0, "pallet_id": 3, "door_id": 1})
	log.close()
	var lines := FileAccess.get_file_as_string(log.path).strip_edges().split("\n")
	check(lines.size() == 3, str(lines))
	check(lines[0].strip_edges() == "sim_time_s,event,truck_id,pallet_id,door_id,forklift_id", lines[0])
	check(lines[1].strip_edges() == "66,DOCKED,0,,1,", lines[1])
	check(lines[2].strip_edges() == "95,PALLET_UNLOADED,0,3,1,", lines[2])
	check(log.path.get_file().begins_with("events_game_") and log.path.ends_with("_s42.csv"), log.path)
	_remove(log.path)


func test_tutorial_steps_name_real_checks_and_places() -> void:
	var view := SimView.new()
	var tutorial := Tutorial.new(view)
	check(Tutorial.STEPS.size() == 20, "the 2D game's 20 steps, got %d" % Tutorial.STEPS.size())
	var doing := 0
	for step in Tutorial.STEPS:
		for key in ["done", "world", "enter"]:
			var method: String = step.get(key, "")
			check(method == "" or tutorial.has_method(method), "%s: no method %s" % [step.title, method])
		if step.get("done", "") != "":
			doing += 1
			check(step.get("goal", "") != "", step.title + " has a check but no goal")
	check(doing == 13, "13 steps wait for the player, got %d" % doing)
	check(Tutorial.STEPS[-1].title == "Your shift" and not Tutorial.STEPS[-1].has("done"))
	view.free()


func test_the_sound_list_is_complete_and_missing_sounds_stay_quiet() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Sounds.MANIFEST))
	var keys := {}
	for entry: Dictionary in data.sounds:
		check(not keys.has(entry.key), "twice: " + entry.key)
		keys[entry.key] = true
		check(data.models.has(entry.kind), entry.key + " has no model for " + entry.kind)
		check(entry.prompt != "" and entry.duration > 0, entry.key)
	for needed in ["rain", "wind_snow", "warehouse", "fire", "fire_alarm", "siren", "hose", "music_menu", "music_shift"]:
		check(keys.has(needed), "the game uses " + needed)
	var sounds := Sounds.new()
	sounds._load_generated()
	sounds.set_level("no_such_sound", 1.0)
	sounds.music("no_such_music")
	check(sounds.player_3d("no_such_sound") == null)
	check(sounds.manifest().size() == data.sounds.size())
	sounds.free()


func test_each_place_has_its_music_and_snow_has_christmas() -> void:
	var sounds := Sounds.new()
	sounds._load_generated()
	for place: String in ["warehouse", "harbour", "rail"]:
		var heard := {}
		for pick in 12:
			var key := sounds.shift_track(place, false, pick)
			check(key.begins_with("music_%s_" % place) and sounds.has(key), key)
			heard[key] = true
		check(heard.size() >= 2, place + " has more than one track")
		var snow := sounds.shift_track(place, true, 1)
		check(snow.begins_with("music_snow_") and sounds.has(snow), snow)
	check(sounds.shift_track("warehouse", true, 0) != sounds.shift_track("warehouse", true, 1), "both Christmas tracks play")
	check(sounds.shift_track("moon", false, 0) == "music_shift", "a place without tracks")
	sounds.free()


func test_menu_choices_are_the_2d_game_s() -> void:
	check(MenuScreen.DIFFICULTIES == ScenarioConfig.DIFFICULTIES)
	check(MenuScreen.RULES == Array(DispatchRules.NAMES), str(DispatchRules.NAMES))
	check(MenuScreen.DOORS.slice(1) == Array(DoorStrategies.NAMES), str(DoorStrategies.NAMES))
