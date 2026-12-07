class_name RTLocalCoopController
extends RefCounted

## Owner of same-device co-op. Every runtime has one: on the normal runtime
## (the "shell") it runs the column lobby and the session; on a guest runtime
## it only carries the guest's input profile (which pad, keyboard or not),
## the shared camera and the persistence switch read by the save owner.
## Core hooks are one line each: update / handle_input / draw / try_open_lobby
## / camera_target.

const MODE_LOBBY := "local_coop_lobby"
const MODE_SESSION := "local_coop"
const ROLE_NONE := ""
const ROLE_SERVER := "server"
const ROLE_GEOVANA := "geovana"
const ROLE_HENRY := "henry"
const AXIS_PRESS := 0.6
const AXIS_RELEASE := 0.3

# Guest input profile. Defaults keep solo/online behaviour unchanged.
var role: String = ROLE_NONE
var joy_device: int = 0
var keyboard_allowed: bool = true
var persistence_suppressed: bool = false
var camera_active: bool = false
var camera_center: Vector2 = Vector2.ZERO

# Shell state.
var lobby := RTLocalCoopLobby.new()
var session: RTLocalCoopSession
var config := RTLocalCoopConfig.new()
var config_path: String = RTLocalCoopConfig.PATH
var config_loaded := false
var lobby_opened_ms: int = 0
var axis_latch: Dictionary = {}
var notice: String = ""
var notice_until_ms: int = 0
## Tests inject devices here; null means "ask the Input singleton".
var simulated_joypads: Variant = null
var simulated_desktop: Variant = null


func is_guest() -> bool:
	return role != ROLE_NONE


func become_guest(guest_role: String, device: Dictionary) -> void:
	role = guest_role
	persistence_suppressed = guest_role != ROLE_GEOVANA
	if device.is_empty():
		joy_device = -1
		keyboard_allowed = false
		return
	var keyboard: bool = String(device.get("kind", "")) == RTLocalCoopLobby.KIND_KEYBOARD
	keyboard_allowed = keyboard
	joy_device = -1 if keyboard else int(device.get("joy", 0))


## Camera hook for `_camera_target_position`.
func camera_override() -> bool:
	return camera_active


# --- device discovery -----------------------------------------------------

func connected_joypads() -> Array:
	if simulated_joypads != null:
		return Array(simulated_joypads)
	return Input.get_connected_joypads()


func desktop_supported(core: Node) -> bool:
	if simulated_desktop != null:
		return bool(simulated_desktop)
	return not core._is_mobile_runtime() and core._uses_desktop_ui()


func device_count(core: Node) -> int:
	return connected_joypads().size() + (1 if desktop_supported(core) else 0)


func _ensure_config() -> void:
	if config_loaded:
		return
	config_loaded = true
	config.load_from_disk(config_path)


# --- core hooks -------------------------------------------------------------

## "start" on the main menu: with two or more devices the column lobby opens
## instead of the solo character screen. Mobile never sees it.
func try_open_lobby(core: Node) -> bool:
	if is_guest() or not desktop_supported(core) or device_count(core) < 2:
		return false
	_ensure_config()
	lobby.reset()
	lobby.sync_devices(connected_joypads(), true, Time.get_ticks_msec())
	lobby_opened_ms = Time.get_ticks_msec()
	axis_latch.clear()
	core.mode = MODE_LOBBY
	core._block_ui_input()
	return true


## Returns true while the shell is fully owned by co-op (lobby or session),
## so the normal frame is skipped.
func update(core: Node, delta: float) -> bool:
	if is_guest():
		return false
	if core.mode == MODE_LOBBY:
		lobby.sync_devices(connected_joypads(), desktop_supported(core), Time.get_ticks_msec())
		if device_count(core) < 2:
			leave_lobby(core)
			return false
		core.queue_redraw()
		return true
	if session == null:
		return false
	session.update(delta)
	if not session.is_active():
		_finish_session(core)
		return false
	core.queue_redraw()
	return true


func draw(core: Node) -> bool:
	if is_guest():
		return false
	if core.mode == MODE_LOBBY:
		RTLocalCoopPresentation.draw_lobby(core, self, core.get_viewport_rect().size)
		return true
	if core.mode == MODE_SESSION and session != null:
		RTLocalCoopPresentation.draw_session(core, self, core.get_viewport_rect().size)
		return true
	return false


func handle_input(core: Node, event: InputEvent) -> bool:
	if is_guest():
		return false
	if core.mode == MODE_LOBBY:
		_handle_lobby_input(core, event)
		return true
	if core.mode == MODE_SESSION and session != null:
		_route_session_input(event)
		return true
	return false


# --- lobby -----------------------------------------------------------------

static func device_id_of(event: InputEvent) -> String:
	if event is InputEventKey or event is InputEventMouse:
		return RTLocalCoopLobby.KEYBOARD_ID
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		return RTLocalCoopLobby.joy_id(event.device)
	return ""


## Converts an event into a lobby verb: "left", "right", "start", "back",
## "exit" or "".
func lobby_verb(event: InputEvent) -> String:
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_LEFT:
				return "left"
			JOY_BUTTON_DPAD_RIGHT:
				return "right"
			JOY_BUTTON_A, JOY_BUTTON_START:
				return "start"
			JOY_BUTTON_B:
				return "back"
			JOY_BUTTON_BACK:
				return "exit"
		return ""
	if event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_X:
		var id := device_id_of(event)
		var latched: int = int(axis_latch.get(id, 0))
		if absf(event.axis_value) < AXIS_RELEASE:
			axis_latch[id] = 0
			return ""
		if latched == 0 and absf(event.axis_value) >= AXIS_PRESS:
			axis_latch[id] = int(signf(event.axis_value))
			return "left" if event.axis_value < 0.0 else "right"
		return ""
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.keycode
		if key == config.exit_keycode:
			return "exit"
		match key:
			KEY_A, KEY_LEFT:
				return "left"
			KEY_D, KEY_RIGHT:
				return "right"
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				return "start"
			KEY_ESCAPE:
				return "back"
	return ""


func _handle_lobby_input(core: Node, event: InputEvent) -> void:
	var verb := lobby_verb(event)
	if verb == "":
		return
	var id := device_id_of(event)
	var now := Time.get_ticks_msec()
	match verb:
		"left":
			if lobby.move(id, -1, now):
				core._play_sfx("ui_manifest_switch", 0.02, 0.4)
		"right":
			if lobby.move(id, 1, now):
				core._play_sfx("ui_manifest_switch", 0.02, 0.4)
		"back":
			if lobby.release(id, now):
				core._play_sfx("ui_manifest_switch", 0.02, 0.3, 0.86)
		"exit":
			leave_lobby(core)
		"start":
			if lobby.can_start():
				start_session(core)
			else:
				show_notice("GEO E HENRY PRECISAM DE UM JOGADOR CADA")


func show_notice(text: String, duration_ms: int = 1600) -> void:
	notice = text
	notice_until_ms = Time.get_ticks_msec() + duration_ms


## Select / exit key: leave co-op and fall back to the solo character screen.
func leave_lobby(core: Node) -> void:
	if core.mode != MODE_LOBBY:
		return
	core._reset_multiplayer_session_for_solo()
	core._open_character_select("solo")
	core._block_ui_input()


func start_session(core: Node) -> void:
	session = RTLocalCoopSession.new()
	session.suppress_all_persistence = persistence_suppressed
	session.configure(core, config, lobby.assignment())
	core.mode = MODE_SESSION


func _finish_session(core: Node) -> void:
	var reason: String = session.fail_reason
	session = null
	core.mode = "menu"
	core._block_ui_input()
	if reason != "":
		show_notice(reason, 2600)


# --- session input -----------------------------------------------------------

static func is_back_press(event: InputEvent) -> bool:
	if event is InputEventJoypadButton:
		return event.pressed and event.button_index == JOY_BUTTON_B
	return event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE


static func is_confirm_press(event: InputEvent) -> bool:
	if event is InputEventJoypadButton:
		return event.pressed and event.button_index == JOY_BUTTON_A
	return event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]


static func is_pause_press(guest: Node, event: InputEvent) -> bool:
	if event is InputEventJoypadButton:
		return event.pressed and (event.button_index == JOY_BUTTON_START or str(event.button_index) == str(guest.gamepad_bindings.get("pause", -1)))
	return event is InputEventKey and event.pressed and not event.echo and guest._is_escape_or_pause_key(event)


func _route_session_input(event: InputEvent) -> void:
	var guest: Node = session.guest_for_device(device_id_of(event))
	if guest == null:
		return
	var from_p2: bool = guest == session.p2
	match session.state:
		RTLocalCoopSession.STATE_LOADING, RTLocalCoopSession.STATE_CONNECTING:
			return
		RTLocalCoopSession.STATE_SELECTION:
			# B while only you confirmed: take the protocol back and choose again.
			if is_back_press(event) and session.confirmed(guest) and not session.both_confirmed():
				guest._cancel_manifest_mp_ready()
				return
		RTLocalCoopSession.STATE_GAME:
			if session.p2_settings_open:
				if from_p2:
					session.push_event(guest, event)
				return
			if is_pause_press(guest, event) and String(guest.mode) in ["game", "shop_countdown", "boss_call", "paused"]:
				session.toggle_pause()
				return
			if from_p2 and session.paused():
				if is_confirm_press(event):
					session.open_p2_settings()
				return
	session.push_event(guest, event)
