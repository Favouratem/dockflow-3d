class_name EmergencyPhone
extends PanelContainer
## The emergency phone (H): a keypad that dials 110 (police) or 112 (the dispatcher asks Feuer or
## Rettungsdienst, fire or ambulance). PhoneDial says what the dispatcher answers; the panel asks
## SimView to send the service (call_requested) and shows SimView's reply under the dispatcher's line.
## German lines carry their English below them.

signal call_requested(service: String)  ## "fire", "ambulance" or "police"

const MAX_DIGITS := 6
const KEYS := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "back", "0", ""]
const GREEN := Color8(46, 140, 70)
const RED := Color8(176, 48, 44)

var is_open := false
var sounds: Sounds

var _number := ""
var _asking := false  ## 112 was dialled and the dispatcher waits for Feuer or Rettungsdienst
var _display: Label
var _german: Label
var _english: Label
var _reply: Label
var _choices: HBoxContainer


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", _style())
	visible = false
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var head := UiTheme.label("Emergency phone", 16, UiTheme.ACCENT, true)
	box.add_child(head)
	_display = UiTheme.label("", 30, UiTheme.TEXT, true)
	_display.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_display.custom_minimum_size = Vector2(0, 36)
	box.add_child(_display)
	var pad := GridContainer.new()
	pad.columns = 3
	pad.add_theme_constant_override("h_separation", 6)
	pad.add_theme_constant_override("v_separation", 6)
	box.add_child(pad)
	for key: String in KEYS:
		if key == "":
			pad.add_child(Control.new())
			continue
		var b := _key_button("<" if key == "back" else key, key, 56)
		pad.add_child(b)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	var call := _key_button("Call", "call", 0, GREEN)
	call.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(call)
	var hang := _key_button("Hang up", "hangup", 0, RED)
	hang.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(hang)
	_choices = HBoxContainer.new()
	_choices.add_theme_constant_override("separation", 6)
	_choices.visible = false
	box.add_child(_choices)
	var fire := _key_button("1  Feuer", "feuer", 0)
	fire.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_choices.add_child(fire)
	var rescue := _key_button("2  Rettungsdienst", "rettung", 0)
	rescue.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_choices.add_child(rescue)
	_german = UiTheme.label("", 15, UiTheme.TEXT, true)
	_german.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_german.custom_minimum_size = Vector2(210, 0)
	box.add_child(_german)
	_english = UiTheme.label("", 13, UiTheme.TEXT_DIM)
	_english.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_english)
	_reply = UiTheme.label("", 14, UiTheme.HIGHLIGHT)
	_reply.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_reply)
	_show()


func open_phone() -> void:
	is_open = true
	visible = true
	_clear()


func close_phone() -> void:
	is_open = false
	visible = false
	_stop("phone_ring")
	_clear()


## The digit typed so far.
func number() -> String:
	return _number


func choices_visible() -> bool:
	return _asking


func reply_text() -> String:
	return _reply.text


func german_text() -> String:
	return _german.text


func english_text() -> String:
	return _english.text


## key: "0".."9", "call", "hangup", "back", "feuer", "rettung".
func press(key: String) -> void:
	if key.length() == 1 and key >= "0" and key <= "9":
		if _number.length() < MAX_DIGITS:
			_number += key
			_forget_call()
		_play("phone_key")
	elif key == "back":
		_number = _number.substr(0, _number.length() - 1)
		_forget_call()
		_play("phone_key")
	elif key == "hangup":
		_stop("phone_ring")
		_clear()
	elif key == "call":
		_call()
	elif _asking and key == "feuer":
		_order("fire")
	elif _asking and key == "rettung":
		_order("ambulance")
	_show()


## SimView's reply to the call, under the dispatcher's line.
func answer(text: String) -> void:
	_reply.text = text


func _call() -> void:
	var line := PhoneDial.dial(_number)
	_play("phone_ring")
	_play("phone_pickup")  # the dispatcher picks up
	_german.text = line.de
	_english.text = line.en
	_reply.text = ""
	_asking = line.service == "ask"
	if line.service == "police":
		call_requested.emit("police")


func _order(service: String) -> void:
	_asking = false
	_german.text = "Verstanden, wir prüfen das."  # what is sent is said in the reply: only SimView knows
	_english.text = "Understood, we are checking."
	call_requested.emit(service)


func _clear() -> void:
	_number = ""
	_forget_call()
	_show()


func _forget_call() -> void:
	_asking = false
	_german.text = ""
	_english.text = ""
	_reply.text = ""


func _show() -> void:
	_display.text = _number if _number != "" else "-"
	_choices.visible = _asking
	update_minimum_size()  # the Hud's offsets make it grow left and up from its corner


func _stop(key: String) -> void:
	if sounds != null and is_instance_valid(sounds):
		sounds.stop(key)


func _play(key: String) -> void:
	if sounds != null and is_instance_valid(sounds):
		sounds.play(key)


func _key_button(text: String, key: String, width: float, colour := UiTheme.PANEL_LIGHT) -> Button:
	var b := UiTheme.button(text, func() -> void: press(key), 17, width)
	for state in ["normal", "hover", "pressed"]:
		var style := UiTheme.panel_style(colour.lightened(0.15) if state != "normal" else colour, 1.0, 6)
		style.set_content_margin_all(4)  # slim keys: the phone must not reach the alert banner
		b.add_theme_stylebox_override(state, style)
	return b


func _style() -> StyleBoxFlat:
	var style := UiTheme.panel_style(UiTheme.PANEL, 0.96)
	style.border_color = UiTheme.ACCENT
	style.set_border_width_all(2)
	return style
