class_name Sounds
extends Node
## Everything the game plays, on three buses: Master (the settings' volume and sound on/off),
## Music and SFX (their own volumes).
##   - The 2D game's cues (assets/audio/sfx, synthesised tones from the 2D game's
##     tools/make_assets.py): play("dock"), play("load"), play("miss"), play("depart").
##     for_event() maps simulation events to cues as the 2D game's playing screen does.
##   - The generated sounds and music listed in assets/audio/sounds.json and made by
##     tools/generate_audio.py: one-shots with play(), ambience loops with set_level() (rain, wind,
##     the warehouse), positional loops with player_3d() (the fire, the siren), music with music().
## A sound that has not been generated yet is simply silent, so the game runs without them.

const MANIFEST := "res://assets/audio/sounds.json"
const FILES := {
	"dock": "res://assets/audio/sfx/dock.wav",
	"load": "res://assets/audio/sfx/load.wav",
	"miss": "res://assets/audio/sfx/miss.wav",
	"depart": "res://assets/audio/sfx/depart.wav",
}
const FOR_EVENT := {
	"DOCKED": "dock", "LOADED": "load", "PALLET_MISSED": "miss", "TRUCK_DEPARTED": "horn",
	"INBOUND_DOOR_JAMMED": "miss", "OUTBOUND_DOOR_JAMMED": "miss", "FORKLIFT_BROKE_DOWN": "miss",
	"FORKLIFT_BATTERY_EMPTY": "miss", "FORKLIFT_CHARGED": "load",
	"FIRE_STARTED": "fire_alarm", "FIRE_DAMAGE": "miss", "FIRE_OUT": "dock",
	"DRIVER_INJURED": "alarm_injury", "THEFT_STARTED": "theft_alarm", "PALLET_STOLEN": "miss",
	"THIEVES_CAUGHT": "door_slam", "THIEVES_ESCAPED": "drive_off", "DRIVER_REPLACED": "door_suv",
	"TRUCK_ARRIVED": "gravel",
	"COLD_SPOILED": "miss", "PRIORITY_LOADED": "priority", "BREAK_STARTED": "break_bell",
	"BREAK_OVER": "break_bell", "FORKLIFT_TO_CHARGER": "forklift_beep", "PICKED": "",
	"GUST_STARTED": "miss", "GUST_OVER": "dock",
}
## A cue that has a stand-in among the 2D game's cues while it is not generated.
const FALLBACK := {"fire_alarm": "miss", "alarm_injury": "miss", "theft_alarm": "brake_short", "priority": "load",
	"break_bell": "", "forklift_beep": "", "ambulance_siren": "siren", "police_siren": "siren", "horn": "depart",
	"door_slam": "dock", "door_suv": "dock", "drive_off": "miss", "gravel": "", "pass_by": "depart", "brake": ""}
## Music that stands in while a track is not made: the menu's music plays through the shifts too.
const MUSIC_FALLBACK := {"music_shift": "music_menu"}
const MUSIC_BUS := "Music"
const SFX_BUS := "SFX"
const FADE_S := 1.5  ## loops and music fade in and out over this

var enabled := true:
	set(value):
		enabled = value
		_apply_bus(&"Master", volume, enabled)
var volume := 0.6:  ## master
	set(value):
		volume = clampf(value, 0.0, 1.0)
		_apply_bus(&"Master", volume, enabled)
var music_volume := 0.5:
	set(value):
		music_volume = clampf(value, 0.0, 1.0)
		_apply_bus(MUSIC_BUS, music_volume)
var sfx_volume := 0.8:
	set(value):
		sfx_volume = clampf(value, 0.0, 1.0)
		_apply_bus(SFX_BUS, sfx_volume)

var _streams := {}  ## key -> AudioStream, every sound that exists
var _sounds := {}  ## key -> its sounds.json entry
var _players := {}  ## key -> AudioStreamPlayer for one-shots
var _loops := {}  ## key -> {player, level, target}
var _music_key := ""
static var instance: Sounds  ## the game's player, for code without a reference (UiTheme's buttons)


func _ready() -> void:
	instance = self
	_ensure_bus(MUSIC_BUS)
	_ensure_bus(SFX_BUS)
	for key: String in FILES:
		_streams[key] = load(FILES[key])
	_load_generated()
	enabled = enabled
	volume = volume
	music_volume = music_volume
	sfx_volume = sfx_volume


## True when the sound exists (the 2D cues, and generated sounds once made).
func has(key: String) -> bool:
	return _streams.has(key)


## Plays a one-shot (its stand-in when it is not generated yet).
func play(key: String) -> void:
	if not enabled or volume <= 0.0:
		return
	if not has(key):
		key = FALLBACK.get(key, "")
		if key == "" or not has(key):
			return
	if not _players.has(key):
		var player := AudioStreamPlayer.new()
		player.stream = _streams[key]
		player.bus = SFX_BUS
		add_child(player)
		_players[key] = player
	_players[key].play()


## Stops a one-shot that is playing (the phone's ring when the call ends).
func stop(key: String) -> void:
	if _players.has(key):
		(_players[key] as AudioStreamPlayer).stop()


## Fades an ambience loop to a level from 0 (stopped) to 1 (its full level).
func set_level(key: String, level: float) -> void:
	if not has(key):
		return
	if not _loops.has(key):
		var player := AudioStreamPlayer.new()
		player.stream = _streams[key]
		player.bus = MUSIC_BUS if _kind(key) == "music" else SFX_BUS
		player.volume_db = -80.0
		add_child(player)
		_loops[key] = {"player": player, "level": 0.0, "target": 0.0}
	_loops[key].target = clampf(level, 0.0, 1.0)


## The shift's music: one of the place's tracks (music_warehouse_1, music_harbour_2 ...), or one of the Christmas
## tracks (music_snow_n) when it snows all shift; pick chooses which (any number, e.g. randi()). music_shift, or
## the menu's music, while a place has none.
func shift_track(place: String, snow_all_shift: bool, pick: int) -> String:
	var prefix := "music_snow_" if snow_all_shift else "music_%s_" % place
	var found: Array[String] = []
	for key: String in _streams:
		if key.begins_with(prefix):
			found.append(key)
	if found.is_empty():
		return "music_shift"
	found.sort()
	return found[posmod(pick, found.size())]


## Cross-fades to a music track; "" fades the music out.
func music(key: String) -> void:
	if key != "" and not has(key):
		key = MUSIC_FALLBACK.get(key, key)
	if key == _music_key:
		return
	if _music_key != "":
		set_level(_music_key, 0.0)
	_music_key = key
	if key != "":
		set_level(key, 1.0)


## A positional loop for a moving or fixed thing (the fire, the fire engine); null when the sound
## does not exist. The caller adds it as a child of that thing and turns it on with .playing.
func player_3d(key: String, unit_size := 25.0) -> AudioStreamPlayer3D:
	if not has(key):
		return null
	var player := AudioStreamPlayer3D.new()
	player.stream = _streams[key]
	player.bus = SFX_BUS
	player.unit_size = unit_size
	player.max_distance = 400.0
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP
	return player


## The sounds.json entries, for the settings and tests.
func manifest() -> Dictionary:
	return _sounds


## The button click, from anywhere (no-op before the game's Sounds is ready).
static func click() -> void:
	if instance != null and is_instance_valid(instance):
		instance.play("ui_click")


## A vehicle pulls up at the scene: tyres, then a door a moment later.
func arrive(door := "door_suv") -> void:
	play("brake")
	get_tree().create_timer(1.1).timeout.connect(func() -> void: play(door))


## The cue for a simulation event, or "".
static func for_event(event: String) -> String:
	return FOR_EVENT.get(event, "")


func _process(delta: float) -> void:
	for key: String in _loops:
		var loop: Dictionary = _loops[key]
		loop.level = move_toward(loop.level, loop.target, delta / FADE_S)
		var player: AudioStreamPlayer = loop.player
		if loop.level <= 0.001:
			if player.playing:
				player.stop()
			continue
		if not player.playing:
			player.play()
		player.volume_db = linear_to_db(loop.level)


func _load_generated() -> void:
	if not FileAccess.file_exists(MANIFEST):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	if not (data is Dictionary):
		push_warning("%s is not valid JSON" % MANIFEST)
		return
	for entry: Dictionary in data.get("sounds", []):
		_sounds[entry.key] = entry
		var path := "res://assets/audio/%s/%s.ogg" % [entry.kind, entry.key]
		if not ResourceLoader.exists(path):
			continue
		var stream: AudioStream = load(path)
		if entry.get("loop", false):
			if stream is AudioStreamOggVorbis:
				stream.loop = true
			elif stream is AudioStreamMP3:
				stream.loop = true
		_streams[entry.key] = stream


func _kind(key: String) -> String:
	return _sounds.get(key, {}).get("kind", "sfx")


func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, &"Master")


func _apply_bus(bus_name: StringName, level: float, on := true) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(level, 0.0001)))
	AudioServer.set_bus_mute(index, not on or level <= 0.0)
