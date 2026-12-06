class_name Sounds
extends Node
## The 2D game's sound cues (assets/audio/sfx, synthesised tones from the 2D game's
## tools/make_assets.py): play("dock"), play("load"), play("miss"), play("depart").
## for_event() maps simulation events to cues as the 2D game's playing screen does.

const FILES := {
	"dock": "res://assets/audio/sfx/dock.wav",
	"load": "res://assets/audio/sfx/load.wav",
	"miss": "res://assets/audio/sfx/miss.wav",
	"depart": "res://assets/audio/sfx/depart.wav",
}
const FOR_EVENT := {
	"DOCKED": "dock", "LOADED": "load", "PALLET_MISSED": "miss", "TRUCK_DEPARTED": "depart",
	"INBOUND_DOOR_JAMMED": "miss", "OUTBOUND_DOOR_JAMMED": "miss", "FORKLIFT_BROKE_DOWN": "miss",
	"FORKLIFT_BATTERY_EMPTY": "miss", "FORKLIFT_CHARGED": "load",
	"FIRE_STARTED": "miss", "FIRE_DAMAGE": "miss", "FIRE_OUT": "dock",
}

var enabled := true
var volume := 0.6:
	set(value):
		volume = clampf(value, 0.0, 1.0)
		for player: AudioStreamPlayer in _players.values():
			player.volume_db = linear_to_db(maxf(volume, 0.0001))

var _players := {}


func _ready() -> void:
	for key: String in FILES:
		var player := AudioStreamPlayer.new()
		player.stream = load(FILES[key])
		player.volume_db = linear_to_db(maxf(volume, 0.0001))
		add_child(player)
		_players[key] = player


func play(key: String) -> void:
	if enabled and volume > 0.0 and _players.has(key):
		_players[key].play()


## The cue for a simulation event, or "".
static func for_event(event: String) -> String:
	return FOR_EVENT.get(event, "")
