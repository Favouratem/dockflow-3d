extends "res://tests/suite.gd"
## The emergency phone: 110 and 112 (fire or ambulance), the replies, and the keys while it is open.

const CALM := {"door_failure_mtbf_s": 100000000, "forklift_failure_mtbf_s": 100000000,
	"weather_clear_mean_s": 100000000, "fire_mtbf_s": 100000000}


## A SimView with a simulation, a HUD with its phone, sounds and responders.
func _view(replay := {}) -> SimView:
	var o := {"seed": 3, "events_enabled": true}
	o.merge(CALM, true)
	var view := SimView.new()
	view.sim = Simulation.new(ScenarioConfig.make(o))
	view.sounds = Sounds.new()
	view.hud = Hud.new()
	view.hud.view = view
	view.hud._build_phone()  # _ready is not run outside the tree
	view.responders = Responders.new()
	view.replay = replay
	view.hud.phone.call_requested.connect(func(service: String) -> void: view.hud.phone.answer(view.call_service(service)))
	return view


func _drop(view: SimView) -> void:
	view.hud.free()
	view.sounds.free()
	view.responders.free()
	view.free()


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	return e


func test_the_numbers() -> void:
	check(PhoneDial.dial("110").service == "police")
	check(PhoneDial.dial("110").de == "Polizei, Notruf" and PhoneDial.dial("110").en == "Police emergency line")
	check(PhoneDial.dial("112").service == "ask")
	check(PhoneDial.dial("112").de == "Feuerwehr und Rettungsdienst. Feuer oder Rettungsdienst?")
	check(PhoneDial.dial("112").en == "Fire and rescue. Fire or ambulance?")
	check(PhoneDial.dial("911").service == "")
	check(PhoneDial.dial("911").de == "Kein Anschluss unter dieser Nummer")
	check(PhoneDial.dial("911").en == "There is no line at this number")
	check(PhoneDial.dial("").service == "")


func test_112_asks_fire_or_ambulance() -> void:
	var phone := EmergencyPhone.new()
	var calls: Array[String] = []
	phone.call_requested.connect(func(service: String) -> void: calls.append(service))
	phone.open_phone()
	for k in ["1", "1", "2", "call"]:
		phone.press(k)
	check(calls.is_empty(), "112 asks first")
	check(phone.choices_visible(), "Feuer and Rettungsdienst are offered")
	phone.press("rettung")
	check(calls == ["ambulance"], str(calls))
	check(not phone.choices_visible(), "the question is answered")
	phone.free()


func test_110_calls_the_police_and_a_wrong_number_nobody() -> void:
	var phone := EmergencyPhone.new()
	var calls: Array[String] = []
	phone.call_requested.connect(func(service: String) -> void: calls.append(service))
	for k in ["9", "1", "1", "call"]:
		phone.press(k)
	check(calls.is_empty() and not phone.choices_visible(), "no line at 911")
	phone.press("hangup")
	for k in ["1", "1", "0", "call"]:
		phone.press(k)
	check(calls == ["police"], str(calls))
	check(phone.number() == "110")
	for k in ["1", "2", "3", "4", "5", "6", "7"]:
		phone.press(k)
	check(phone.number().length() == 6, "the display holds 6 digits")
	phone.press("back")
	check(phone.number().length() == 5)
	phone.free()


func test_the_phone_answers_like_the_buildings() -> void:
	var view := _view()
	var cost := view.sim.config.ambulance_cost
	check(view.call_service("ambulance") == "Nobody is hurt: the ambulance stays at the hospital")
	view.sim.credits = 100
	view.sim.injure(view.sim.forklifts[0])
	check(view.call_service("ambulance") == "The ambulance is on its way")
	check(view.sim.credits == 100 - cost, "charged once: %d" % view.sim.credits)
	check(view.call_service("ambulance") == "The ambulance is on its way")
	check(view.sim.credits == 100 - cost, "not charged twice")
	var poor := _view()
	poor.sim.credits = 0
	poor.sim.injure(poor.sim.forklifts[0])
	check(poor.call_service("ambulance") == "The ambulance costs %d credits, you have 0" % cost)
	check(poor.sim.ambulance_called_s < 0)
	# The police and the brigade say what the buildings say.
	check(view.call_service("police") == "No thieves: the police stay at the station")
	check(view.call_service("fire") == "No fire: the fire brigade stays at the station")
	_drop(view)
	_drop(poor)


func test_the_phone_runs_through_the_view() -> void:
	var view := _view()
	view.sim.credits = 100
	view.sim.injure(view.sim.forklifts[0])
	var phone := view.hud.phone
	phone.open_phone()
	for code: Key in [KEY_1, KEY_1, KEY_2, KEY_ENTER]:
		check(view._key(_key(code)), "the phone takes it")
	check(phone.choices_visible())
	phone.press("rettung")
	check(view.sim.ambulance_called_s >= 0, "the ambulance was sent")
	check(phone.reply_text().contains("The ambulance is on its way"), phone.reply_text())
	_drop(view)


func test_open_phone_takes_the_digits() -> void:
	var view := _view()
	var left := [false]
	view.menu_requested.connect(func() -> void: left[0] = true)
	view.speed = 1
	view.hud.phone.open_phone()
	check(view._key(_key(KEY_2)), "digit taken")
	check(view.speed == 1, "KEY_2 did not set the speed")
	check(view.hud.phone.number() == "2")
	check(view._key(_key(KEY_BACKSPACE)) and view.hud.phone.number() == "")
	check(view._key(_key(KEY_ESCAPE)), "Esc taken")
	check(not view.hud.phone.is_open and not left[0], "Esc closed the phone, not the shift")
	check(view._key(_key(KEY_H)) and view.hud.phone.is_open, "H opens it")
	check(view._key(_key(KEY_H)) and not view.hud.phone.is_open, "H closes it")
	_drop(view)


func test_the_phone_stays_shut_in_a_replay() -> void:
	var view := _view({"actions": []})
	check(not view._key(_key(KEY_H)) or not view.hud.phone.is_open, "H does not open it")
	check(not view.hud.phone.is_open)
	check(view.call_service("ambulance") == "", "no call from a replay")
	_drop(view)
	var shut := _view()
	shut.responders.free()
	shut.responders = null  # the harbour and the rail terminal have no responders
	shut._key(_key(KEY_H))
	check(not shut.hud.phone.is_open, "no phone without responders")
	shut.responders = Responders.new()
	shut.demo = true
	shut._key(_key(KEY_H))
	check(not shut.hud.phone.is_open, "no phone in the demo")
	shut.demo = false
	shut.sim.now = shut.sim.config.shift_seconds
	shut._key(_key(KEY_H))
	check(not shut.hud.phone.is_open, "no phone after the shift")
	_drop(shut)


func test_112_choice_by_digit_and_never_f_or_r() -> void:
	var view := _view()
	view.sim.credits = 100
	view.sim.injure(view.sim.forklifts[0])
	var phone := view.hud.phone
	phone.open_phone()
	for code: Key in [KEY_1, KEY_1, KEY_2, KEY_ENTER]:
		view._key(_key(code))
	check(phone.choices_visible())
	check(not view._phone_key(KEY_F) and not view._phone_key(KEY_R), "F and R stay the shift's")
	check(view.sim.ambulance_called_s < 0 and phone.choices_visible(), "F and R chose nothing")
	check(view._key(_key(KEY_2)), "2 answers Rettungsdienst")
	check(view.sim.ambulance_called_s >= 0, "the ambulance was sent")
	_drop(view)


func test_the_phone_is_put_away_on_pause_market_and_the_end() -> void:
	for state in ["pause", "market", "fleet", "end"]:
		var view := _view()
		view.sim.credits = 100
		view.sim.injure(view.sim.forklifts[0])
		view.hud.phone.open_phone()
		for code: Key in [KEY_1, KEY_1, KEY_2, KEY_ENTER]:
			view._key(_key(code))
		match state:
			"pause": view.paused = true
			"market": view.market_open = true
			"fleet": view.fleet_open = true
			"end": view.sim.now = view.sim.config.shift_seconds
		if state == "pause":
			view._key(_key(KEY_2))  # the key itself puts it away
		else:
			view._put_phone_away_if_unfit()  # (a digit would go on to the market's or the fleet's own keys)
		check(not view.hud.phone.is_open, state + ": the phone is closed")
		check(view.sim.ambulance_called_s < 0, state + ": no call went out")
		_drop(view)


func test_the_dispatcher_does_not_promise_help_nobody_needs() -> void:
	var view := _view()
	var phone := view.hud.phone
	phone.open_phone()
	for k in ["1", "1", "2", "call", "rettung"]:
		phone.press(k)
	check(not phone.german_text().contains("kommt") and not phone.english_text().contains("sending"), phone.german_text())
	check(phone.reply_text() == "Nobody is hurt: the ambulance stays at the hospital", phone.reply_text())
	check(view.sim.ambulance_called_s < 0)
	_drop(view)


func test_112_feuer_calls_the_fire_brigade() -> void:
	var view := _view()
	view.sim.credits = 100
	view.sim.start_fire(view.sim.inbound_doors[1])
	var phone := view.hud.phone
	phone.open_phone()
	for k in ["1", "1", "2", "call"]:
		phone.press(k)
	phone.press("feuer")
	check(view.sim.brigade_called_s >= 0, "the brigade was sent")
	check(phone.reply_text().begins_with("The fire engine is on its way"), phone.reply_text())
	_drop(view)
