class_name GameSettings
extends RefCounted
## The player's settings, as in the 2D game (dockflow/persistence/settings.py): sound on or off,
## volume (and, new in 3D, the music and effects volumes), the speed a shift starts at and the name entered in the high scores. Stored as JSON in
## user://settings.json; a missing or broken file gives the defaults.

const PATH := "user://settings.json"
const SPEEDS := [1, 2, 4]  ## the 2D game's 1x, 2x and 4x
const NAME_LENGTH := 12

var sound_enabled := true
var volume := 0.6
var music_volume := 0.5
var sfx_volume := 0.8
var speed := 1
var player_name := "Player"


static func load_from(path := PATH) -> GameSettings:
	var s := GameSettings.new()
	if not FileAccess.file_exists(path):
		return s
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary:
		s.sound_enabled = bool(data.get("sound_enabled", true))
		s.volume = float(data.get("volume", 0.6))
		s.music_volume = float(data.get("music_volume", 0.5))
		s.sfx_volume = float(data.get("sfx_volume", 0.8))
		s.speed = int(data.get("speed", 1))
		s.player_name = str(data.get("player_name", "Player"))
	else:
		push_warning("settings file %s unusable; using defaults" % path)
	s.clean()
	return s


## Brings every value into range, as the 2D game's Settings.__post_init__ does.
func clean() -> void:
	volume = clampf(volume, 0.0, 1.0)
	music_volume = clampf(music_volume, 0.0, 1.0)
	sfx_volume = clampf(sfx_volume, 0.0, 1.0)
	if not SPEEDS.has(speed):
		speed = 1
	player_name = player_name.strip_edges().left(NAME_LENGTH)
	if player_name == "":
		player_name = "Player"


func save(path := PATH) -> void:
	clean()
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("cannot save settings to %s" % path)
		return
	file.store_string(JSON.stringify({"sound_enabled": sound_enabled, "volume": volume, "music_volume": music_volume, "sfx_volume": sfx_volume, "speed": speed, "player_name": player_name}, "  "))
