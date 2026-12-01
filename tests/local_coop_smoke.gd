extends SceneTree

## Same-device co-op flow with simulated devices: detection, columns, swap,
## exit, split selection with stamp/wait/back, shared camera, Start pause and
## the second player's simplified settings. Nothing is written to the real
## profile: the shell and every guest run with persistence suppressed and the
## co-op config goes to a smoke-only file.

## Outside user:// so the smoke never adds files next to the real saves.
const SMOKE_CONFIG := "res://.agent_logs/local_coop_smoke.cfg"
const PAD_GEO := 0
const PAD_HENRY := 1

var game: Node
var coop: RTLocalCoopController


func _initialize() -> void:
	call_deferred("_run")


func _fail(message: String) -> void:
	push_error("LOCAL_COOP_SMOKE_FAIL " + message)
	print("LOCAL_COOP_SMOKE_FAIL " + message)
	quit(1)


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_fail(message)
	return condition


func _pad(device: int, button: JoyButton, pressed: bool = true) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = button
	event.pressed = pressed
	return event


func _key(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	return event


func _tap(device: int, button: JoyButton) -> void:
	game._unhandled_input(_pad(device, button, true))
	game._unhandled_input(_pad(device, button, false))


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _wait_for(condition: Callable, timeout_ms: int) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await process_frame
	return bool(condition.call())


func _run() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	coop = game.local_coop
	coop.persistence_suppressed = true # before _ready: nothing reaches user://
	coop.config_path = SMOKE_CONFIG
	root.add_child(game)
	await process_frame
	game._finish_startup_thanks()
	coop.simulated_desktop = true

	# --- detection ---------------------------------------------------------
	coop.simulated_joypads = []
	game.mode = "menu"
	game._activate_menu_option("start")
	if not _check(game.mode != coop.MODE_LOBBY, "lobby opened with only the keyboard"): return
	coop.simulated_desktop = false
	coop.simulated_joypads = [PAD_GEO, PAD_HENRY]
	game.mode = "menu"
	if not _check(not coop.try_open_lobby(game), "lobby opened on a touch/mobile runtime"): return
	coop.simulated_desktop = true
	game.mode = "menu"
	game._activate_menu_option("start")
	if not _check(game.mode == coop.MODE_LOBBY, "two devices + A did not open the column lobby"): return
	if not _check(coop.lobby.devices.size() == 3, "keyboard + two pads should be three lobby devices"): return
	if not _check(coop.lobby.devices_in(RTLocalCoopLobby.COLUMN_CENTER).size() == 3, "devices must start neutral in the center"): return

	# --- columns, one per side, swap ---------------------------------------
	coop.lobby.rng.seed = 7
	game._unhandled_input(_key(KEY_A))
	if not _check(String(coop.lobby.occupant(RTLocalCoopLobby.COLUMN_GEOVANA).get("id", "")) == "kb", "keyboard did not take the GEO column"): return
	_tap(PAD_GEO, JOY_BUTTON_DPAD_LEFT)
	if not _check(int(coop.lobby.device("joy:0").get("column", 9)) == RTLocalCoopLobby.COLUMN_CENTER, "a second device entered the occupied GEO column"): return
	_tap(PAD_GEO, JOY_BUTTON_DPAD_RIGHT)
	if not _check(String(coop.lobby.occupant(RTLocalCoopLobby.COLUMN_HENRY).get("id", "")) == "joy:0", "pad 1 did not take the HENRY column"): return
	var stick := InputEventJoypadMotion.new()
	stick.device = PAD_HENRY
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = 0.9
	game._unhandled_input(stick)
	if not _check(int(coop.lobby.device("joy:1").get("column", 9)) == RTLocalCoopLobby.COLUMN_CENTER, "stick moved a pad into the occupied HENRY column"): return
	# Swap who plays: pad 1 leaves (B), pad 2 takes Henry, pad 1 takes Geo
	# after the keyboard leaves.
	_tap(PAD_GEO, JOY_BUTTON_B)
	stick.axis_value = 0.0
	game._unhandled_input(stick)
	stick.axis_value = 0.92
	game._unhandled_input(stick)
	if not _check(String(coop.lobby.occupant(RTLocalCoopLobby.COLUMN_HENRY).get("id", "")) == "joy:1", "swap: pad 2 did not take HENRY after pad 1 left"): return
	game._unhandled_input(_key(KEY_D))
	_tap(PAD_GEO, JOY_BUTTON_DPAD_LEFT)
	if not _check(String(coop.lobby.occupant(RTLocalCoopLobby.COLUMN_GEOVANA).get("id", "")) == "joy:0", "swap: pad 1 did not take GEO after the keyboard left"): return
	for entry in coop.lobby.devices:
		var column: int = int(entry["column"])
		var variation: String = String(entry["variation"])
		if column == RTLocalCoopLobby.COLUMN_CENTER:
			if not _check(variation == "", "center device kept an animation"): return
		elif column == RTLocalCoopLobby.COLUMN_GEOVANA:
			if not _check(variation == "" or variation in RTLocalCoopLobby.GEOVANA_VARIATIONS, "GEO rolled a Henry variation"): return
		else:
			if not _check(variation == "" or variation in RTLocalCoopLobby.HENRY_VARIATIONS, "HENRY rolled a Geo variation"): return
	var rolls := {}
	for i in range(80):
		rolls[coop.lobby.roll_variation(RTLocalCoopLobby.COLUMN_GEOVANA)] = true
	if not _check(rolls.has("") and rolls.size() >= 4, "variation roll never yields 'none' or too few variations"): return
	game.queue_redraw()
	await process_frame

	# --- exit (Select / configured keyboard key) ---------------------------
	_tap(PAD_HENRY, JOY_BUTTON_BACK)
	if not _check(game.mode == "character_select", "Select did not leave co-op to the solo character screen"): return
	game.mode = "menu"
	game._activate_menu_option("start")
	coop.config.exit_keycode = KEY_TAB
	game._unhandled_input(_key(KEY_BACKSPACE))
	if not _check(game.mode == coop.MODE_LOBBY, "Backspace still exited after rebinding the exit key"): return
	game._unhandled_input(_key(KEY_TAB))
	if not _check(game.mode == "character_select", "configured exit key did not leave the lobby"): return
	coop.config.exit_keycode = RTLocalCoopConfig.DEFAULT_EXIT_KEY

	# --- start the session --------------------------------------------------
	game.mode = "menu"
	game._activate_menu_option("start")
	_tap(PAD_GEO, JOY_BUTTON_DPAD_LEFT)
	_tap(PAD_HENRY, JOY_BUTTON_DPAD_RIGHT)
	_tap(PAD_GEO, JOY_BUTTON_A)
	if not _check(game.mode == coop.MODE_SESSION and coop.session != null, "A with both columns filled did not start the session"): return
	var session: RTLocalCoopSession = coop.session
	var t0 := Time.get_ticks_msec()
	if not await _wait_for(func() -> bool: return session.state == RTLocalCoopSession.STATE_SELECTION or not session.is_active(), 60000):
		_fail("session never reached the split selection (state=%s)" % session.state); return
	if not _check(session.is_active(), "session ended while connecting: " + session.fail_reason): return
	print("LOCAL_COOP_SMOKE selection_ms=%d" % (Time.get_ticks_msec() - t0))
	var p1: Node = session.p1
	var p2: Node = session.p2
	if not _check(p1.active_character_key == p1.CHARACTER_GEOVANA and p2.active_character_key == p2.CHARACTER_HENRY, "characters not assigned Geo left / Henry right"): return
	if not _check(p2.local_coop.persistence_suppressed and session.server.local_coop.persistence_suppressed, "guest runtimes may write the shared profile"): return
	if not _check(p1.local_coop.joy_device == PAD_GEO and not p1.local_coop.keyboard_allowed and p2.local_coop.joy_device == PAD_HENRY, "guest input profiles do not match their pads"): return
	if not _check(session.viewport_rect_for(p1).position.x == 0.0 and session.viewport_rect_for(p2).position.x > 0.0, "selection is not split Geo left / Henry right"): return

	# --- Henry confirms through his own pad; stamp; B takes it back ----------
	await _frames(20)
	p2.selected_mutation = 1
	p2.selected_effect = 1
	if p2.mode == "mutation_select_mp":
		p2.mode = "effect_select_mp"
		p2.manifest_select_stage = p2.MANIFEST_STAGE_AURA
	p2._toggle_henry_multiplayer_ready()
	await _frames(4)
	if not _check(session.confirmed(p2) and not session.confirmed(p1), "Henry confirmation did not mark only his half"): return
	game.queue_redraw()
	await process_frame
	_tap(PAD_HENRY, JOY_BUTTON_B)
	await _frames(2)
	if not _check(not session.confirmed(p2), "B did not take back Henry's confirmation while Geo was choosing"): return
	p2._toggle_henry_multiplayer_ready()
	await _frames(3)

	# --- Geovana confirms: both enter together ------------------------------
	p1._set_selected_manifestation(1, false)
	p1._confirm_manifest_mp_selection()
	for attempt in range(40):
		if p1.mp_local_ready:
			break
		await _frames(15)
		if p1.manifest_select_stage == p1.MANIFEST_STAGE_AURA and not p1.mp_local_ready:
			p1._set_selected_aura(1, false)
			p1._confirm_manifest_mp_selection()
	if not _check(p1.mp_local_ready, "Geovana could not confirm her spectrum"): return
	if not await _wait_for(func() -> bool: return session.state == RTLocalCoopSession.STATE_GAME or not session.is_active(), 30000):
		_fail("both confirmed but the run never started (p1=%s stage=%s ready=%s p2=%s ready=%s all=%s can=%s pending=%s msg=%s states=%s)" % [p1.mode, p1.manifest_select_stage, p1.mp_local_ready, p2.mode, p2.mp_local_ready, p1._manifest_all_players_ready(), p1._manifest_mp_local_can_start(), p1.mp_manifest_start_pending, p1.mp_manifest_rejection_message, p1.mp_manifest_state_by_peer]); return
	if not _check(session.is_active(), "session ended at match start: " + session.fail_reason): return
	if not await _wait_for(func() -> bool: return p1.mode == "game" and p2.mode == "game", 30000):
		_fail("guests did not both reach gameplay (p1=%s p2=%s)" % [p1.mode, p2.mode]); return
	if not _check(not p2.visible and session.p1_viewport.size == session.p2_viewport.size, "game layout still splits / renders Henry"): return

	# --- shared camera: nobody leaves the view ------------------------------
	var view: Vector2 = p1.get_viewport_rect().size
	var mid := Vector2(p1.WORLD_SIZE) * 0.5
	p1.player_pos = mid
	p2.player_pos = mid + Vector2(view.x * 2.0, 0.0)
	await _frames(3)
	var rect := Rect2(p1._camera(view), view)
	if not _check(rect.has_point(p1.player_pos) and rect.has_point(p2.player_pos), "a player left the shared camera (p1=%s p2=%s rect=%s)" % [p1.player_pos, p2.player_pos, rect]): return
	var lean := RTLocalCoopSession.shared_center(mid + Vector2(500, 0), mid, mid + Vector2(300, 0), Vector2(1280, 720))
	if not _check(lean.x > mid.x + 150.0 and lean.x - (1280.0 * 0.5 - RTLocalCoopSession.VIEW_MARGIN.x) <= mid.x, "camera lean dropped the other player out of view"): return

	# --- Start pauses at once, whoever pressed it; Henry's simplified settings
	_tap(PAD_HENRY, JOY_BUTTON_START)
	if not await _wait_for(func() -> bool: return p1.mode == "paused" and p2.mode == "paused", 4000):
		_fail("Henry's Start did not pause both (p1=%s p2=%s)" % [p1.mode, p2.mode]); return
	_tap(PAD_HENRY, JOY_BUTTON_A)
	if not _check(session.p2_settings_open and p2.mode == "settings_gamepad" and p2.visible, "Henry's A in pause did not open his control settings"): return
	await _wait_for(func() -> bool: return not p2._ui_input_blocked(), 2000)
	p2.gamepad_bindings["shop"] = "AXIS_4"
	var confirm_button := -1
	for action in ["attack", "dash", "skill"]:
		var binding := str(p2.gamepad_bindings.get(action, ""))
		if binding.is_valid_int():
			confirm_button = int(binding)
			break
	if not _check(confirm_button >= 0, "no pad button confirms menus for Henry"): return
	p2.settings_selected = p2._gamepad_action_order().size()
	game._unhandled_input(_pad(PAD_HENRY, confirm_button as JoyButton))
	await _frames(3)
	if not _check(not session.p2_settings_open and p2.mode == "paused", "leaving Henry's settings did not return to the pause (mode=%s)" % p2.mode): return
	var saved := RTLocalCoopConfig.new()
	saved.load_from_disk(SMOKE_CONFIG)
	if not _check(String(saved.p2_gamepad_bindings.get("shop", "")) == "AXIS_4", "Henry's control settings were not saved on leaving"): return
	_tap(PAD_GEO, JOY_BUTTON_START)
	if not await _wait_for(func() -> bool: return p1.mode == "game" and p2.mode == "game", 4000):
		_fail("Start did not resume both (p1=%s p2=%s)" % [p1.mode, p2.mode]); return

	# --- teardown -----------------------------------------------------------
	session.fail("")
	await _frames(4)
	game._process(0.016)
	if not _check(game.mode == "menu" and coop.session == null, "teardown did not return the shell to the menu"): return
	print("LOCAL_COOP_SMOKE_OK detection=true columns=true swap=true exit=true split=true stamp_back=true together=true camera=true start_pause=true p2_settings=true")
	root.remove_child(game)
	game._cleanup_runtime_resources()
	game.free()
	await _frames(2)
	quit(0)
