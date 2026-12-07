class_name RTLocalCoopSession
extends RefCounted

## Same-device co-op built on the existing online contracts: an in-process
## dedicated room plus two guest runtimes (Geovana = room owner and world
## authority, Henry = second client) joined over ENet loopback. Each guest has
## its own SubViewport and MultiplayerAPI branch, so every RPC, snapshot,
## selection and revive rule is the one the online mode already uses.
## The shell runtime (the one that opened the lobby) only routes input,
## drives both guests, shares the camera and draws their viewports.

const MAIN_SCENE := "res://scenes/Main.tscn"
const STATE_LOADING := "loading"
const STATE_CONNECTING := "connecting"
const STATE_SELECTION := "selection"
const STATE_GAME := "game"
const STATE_ENDED := "ended"
const SELECTION_MODES: Array[String] = ["multiplayer_preload", "manifest_mp", "mutation_select_mp", "effect_select_mp", "lobby_online_host", "lobby_online_client"]
const END_MODES: Array[String] = ["menu", "multiplayer_menu", "online_find_room", "online_create_room"]
const CONNECT_TIMEOUT_MS := 20000
const PAUSABLE_MODES: Array[String] = ["game", "shop_countdown", "boss_call"]
const PORT_FIRST := 47610
const PORT_TRIES := 24
## Inner margin (px) that keeps both players readable inside the shared view.
const VIEW_MARGIN := Vector2(64.0, 72.0)
const CAMERA_FOLLOW := 6.0

var shell: Node
var config: RTLocalCoopConfig
var geovana_device: Dictionary = {}
var henry_device: Dictionary = {}
var server: Node
var p1: Node
var p2: Node
var p1_viewport: SubViewport
var p2_viewport: SubViewport
var holders: Array[Node] = []
var state: String = STATE_LOADING
var state_started_ms: int = 0
var load_step: int = 0
var port: int = 0
var p2_connect_sent := false
var p2_ready_sent := false
var host_start_sent := false
var manifest_start_sent := false
var p2_settings_open := false
var camera_center := Vector2.ZERO
var camera_initialized := false
var fail_reason: String = ""
var drive_guests := true
## Smokes set this so no guest (not even Geovana) writes the real profile.
var suppress_all_persistence := false


func configure(shell_runtime: Node, coop_config: RTLocalCoopConfig, assignment: Dictionary) -> void:
	shell = shell_runtime
	config = coop_config
	geovana_device = Dictionary(assignment.get("geovana", {}))
	henry_device = Dictionary(assignment.get("henry", {}))
	_set_state(STATE_LOADING)


func _set_state(next: String) -> void:
	state = next
	state_started_ms = Time.get_ticks_msec()


func is_active() -> bool:
	return state != STATE_ENDED


## One heavy step per frame so the loading card is on screen before the three
## runtimes are instantiated.
func update(delta: float) -> void:
	match state:
		STATE_LOADING:
			_advance_loading()
		STATE_CONNECTING:
			_drive(delta)
			_advance_connection()
		STATE_SELECTION:
			_drive(delta)
			_advance_selection()
		STATE_GAME:
			_drive(delta)
			_advance_game(delta)


func _advance_loading() -> void:
	load_step += 1
	match load_step:
		1:
			for player in [shell.music_player, shell.music_crossfade_player]:
				if player != null:
					player.stop()
			return # Loading card frame.
		2:
			server = _spawn_guest("Server", RTLocalCoopController.ROLE_SERVER, Vector2i.ZERO, {})
		3:
			p1 = _spawn_guest("Geovana", RTLocalCoopController.ROLE_GEOVANA, _half_size(), geovana_device)
			p1_viewport = p1.get_parent() as SubViewport
		4:
			p2 = _spawn_guest("Henry", RTLocalCoopController.ROLE_HENRY, _half_size(), henry_device)
			p2_viewport = p2.get_parent() as SubViewport
			config.apply_player2(p2)
			shell.get_node("/root/AudioManager").bind_game(p1)
			shell.get_node("/root/TelemetrySystem").bind_game(p1)
		5:
			if not _start_room():
				fail("SALA LOCAL INDISPONIVEL")
				return
			p1.player_nickname = String(p1.player_nickname) if String(p1.player_nickname) != "" else "GEO"
			p1.online_room_owner = true
			p1.mode = "lobby_online_host"
			p1._connect_to_online_host("127.0.0.1", port)
			p2.player_nickname = "HENRY"
			p2.online_room_owner = false
			_set_state(STATE_CONNECTING)


func _shell_size() -> Vector2i:
	var size: Vector2 = shell.get_viewport_rect().size
	return Vector2i(maxi(320, int(size.x)), maxi(240, int(size.y)))


func _half_size() -> Vector2i:
	var full := _shell_size()
	return Vector2i(full.x / 2, full.y)


func _spawn_guest(label: String, role: String, size: Vector2i, device: Dictionary) -> Node:
	var holder: Node
	if size == Vector2i.ZERO:
		holder = Node.new()
	else:
		var viewport := SubViewport.new()
		viewport.size = size
		viewport.handle_input_locally = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		holder = viewport
	holder.name = "LocalCoop" + label
	shell.add_child(holder)
	holders.append(holder)
	shell.get_tree().set_multiplayer(SceneMultiplayer.new(), holder.get_path())
	var game: Node = (load(MAIN_SCENE) as PackedScene).instantiate()
	game.local_coop.become_guest(role, device)
	game.local_coop.persistence_suppressed = game.local_coop.persistence_suppressed or suppress_all_persistence
	holder.add_child(game)
	_prepare_guest(game, role)
	return game


func _prepare_guest(game: Node, role: String) -> void:
	game._finish_startup_thanks()
	# Guests never sit on the main menu; mark the menu-only checks as done.
	for flag in ["app_update_checked", "content_update_checked", "umbra_mind_checked", "veteran_unlock_checked"]:
		game.set(flag, true)
	if role != RTLocalCoopController.ROLE_GEOVANA:
		# Only the profile owner talks to the progress backend.
		for request_name in ["player_progress_identity_request", "player_progress_sync_request", "veteran_unlock_request", "online_heartbeat_request"]:
			var request: Variant = game.get(request_name)
			if request is HTTPRequest:
				(request as HTTPRequest).cancel_request()
				(request as HTTPRequest).queue_free()
				game.set(request_name, null)
	if role == RTLocalCoopController.ROLE_SERVER:
		game.visible = false
	else:
		game.set_process(false) # Driven by the shell for ordering and audio.


func _start_room() -> bool:
	for i in range(PORT_TRIES):
		var candidate := PORT_FIRST + randi() % 900
		var probe := ENetMultiplayerPeer.new()
		if probe.create_server(candidate, 1) != OK:
			continue
		probe.close()
		port = candidate
		server.dedicated_room_code = "LOCALCOOP"
		server.dedicated_warm_standby = true # Never auto-shutdown (it would quit the app).
		server._start_dedicated_room_server(port)
		server.visible = false
		server.set_process_input(false)
		server.set_process_unhandled_input(false)
		return true
	return false


func _advance_connection() -> void:
	if not p2_connect_sent and bool(p1.online_connected):
		p2_connect_sent = true
		p2.mode = "lobby_online_client"
		p2._connect_to_online_host("127.0.0.1", port)
	if not p2_ready_sent and bool(p2.online_connected) and p2.mode == "lobby_online_client":
		p2_ready_sent = true
		p2._set_lobby_ready(true)
	if not host_start_sent and int(p1.online_lobby_connected_count) >= 2 and int(p1.online_lobby_ready_count) >= 1:
		host_start_sent = true
		p1._send_host_start_request()
	if String(p1.mode) in ["manifest_mp"] and String(p2.mode) in ["mutation_select_mp", "effect_select_mp", "manifest_mp"]:
		_set_state(STATE_SELECTION)
		return
	if Time.get_ticks_msec() - state_started_ms > CONNECT_TIMEOUT_MS:
		fail("FALHA AO CONECTAR OS DOIS JOGADORES")


func _advance_selection() -> void:
	# "Os dois entram juntos": nobody presses a separate start button.
	if both_confirmed() and not manifest_start_sent and p1._manifest_mp_start_available():
		manifest_start_sent = true
		p1._request_manifest_mp_start()
	if not both_confirmed():
		manifest_start_sent = false
	if not (String(p1.mode) in SELECTION_MODES):
		_enter_game_layout()
		_set_state(STATE_GAME)
	_check_end()


func confirmed(game: Node) -> bool:
	return game != null and bool(game.mp_local_ready)


func both_confirmed() -> bool:
	return confirmed(p1) and confirmed(p2)


func _enter_game_layout() -> void:
	var full := _shell_size()
	p1_viewport.size = full
	p2_viewport.size = full
	_set_p2_rendered(false)
	camera_initialized = false


func _set_p2_rendered(rendered: bool) -> void:
	p2.visible = rendered
	p2_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if rendered else SubViewport.UPDATE_DISABLED


func _advance_game(delta: float) -> void:
	_auto_accept_pause()
	_update_p2_settings()
	_update_shared_camera(delta)
	_check_end()


## Henry first (muted) and Geovana last, so the world authority and the
## visible runtime have the final word on cursor and audio state each frame.
func _drive(delta: float) -> void:
	if not drive_guests:
		return
	var audio: Node = shell.get_node("/root/AudioManager")
	audio.mute_depth += 1
	p2._process(delta)
	audio.mute_depth -= 1
	p1._process(delta)


func _auto_accept_pause() -> void:
	# Start pauses at once for both: the online vote is answered for them.
	for game in [p1, p2]:
		if game._pause_mp_request_visible() and bool(game.pause_mp_request_incoming):
			game._accept_pause_mp_request()


## Start pauses (or resumes) both runtimes at once, whoever pressed it. Both
## live in this process, so the online vote is skipped; Geovana's own pause
## menu still resumes through the vote, answered by `_auto_accept_pause`.
func toggle_pause() -> void:
	var pausing := not paused()
	for game in [p1, p2]:
		if pausing and String(game.mode) in PAUSABLE_MODES:
			game._apply_pause_state(true)
		elif not pausing and String(game.mode) == "paused":
			game._apply_pause_state(false)


func paused() -> bool:
	return state == STATE_GAME and (String(p1.mode) == "paused" or String(p2.mode) == "paused")


func open_p2_settings() -> void:
	if p2_settings_open:
		return
	p2_settings_open = true
	p2.settings_previous_mode = String(p2.mode)
	p2.settings_selected = 0
	p2.gamepad_mapping_action = ""
	p2.keyboard_mapping_action = ""
	p2.mode = "settings_keys" if String(henry_device.get("kind", "")) == RTLocalCoopLobby.KIND_KEYBOARD else "settings_gamepad"
	_set_p2_rendered(true)


func _update_p2_settings() -> void:
	if not p2_settings_open:
		return
	if String(p2.mode) in ["settings_gamepad", "settings_keys"]:
		return
	# Left the simplified screen (B / Esc / VOLTAR): store and close.
	config.capture_player2(p2)
	config.save_to_disk(shell.local_coop.config_path)
	p2_settings_open = false
	p2.mode = "paused" if String(p1.mode) == "paused" else "game"
	_set_p2_rendered(false)


func _update_shared_camera(delta: float) -> void:
	var viewport: Vector2 = p1.get_viewport_rect().size
	var a: Vector2 = p1.player_pos
	var b: Vector2 = p2.player_pos
	var a_alive: bool = not bool(p1.is_dead) and float(p1.player_hp) > 0.0
	var b_alive: bool = not bool(p2.is_dead) and float(p2.player_hp) > 0.0
	var target: Vector2 = (a + b) * 0.5
	if a_alive != b_alive:
		target = a if a_alive else b
	if not camera_initialized:
		camera_center = target
		camera_initialized = true
	else:
		camera_center = camera_center.lerp(target, 1.0 - exp(-CAMERA_FOLLOW * minf(delta, 0.1)))
	if a_alive and b_alive:
		camera_center = shared_center(camera_center, a, b, viewport)
	for game in [p1, p2]:
		game.local_coop.camera_active = true
		game.local_coop.camera_center = camera_center
		game.camera_follow_center = camera_center
		game.camera_follow_initialized = true
	var view := Rect2(p1._camera(viewport), viewport)
	var inner := view.grow_individual(-VIEW_MARGIN.x, -VIEW_MARGIN.y, -VIEW_MARGIN.x, -VIEW_MARGIN.y)
	for game in [p1, p2]:
		if not bool(game.is_dead):
			game.player_pos = clamp_to_view(game.player_pos, inner)


## Camera centre nearest to `desired` that still keeps both players inside the
## inner view. When one pushes an edge the midpoint leans toward them, but never
## far enough to drop the other one out of frame.
static func shared_center(desired: Vector2, a: Vector2, b: Vector2, viewport: Vector2) -> Vector2:
	var half: Vector2 = viewport * 0.5 - VIEW_MARGIN
	var lo := Vector2(maxf(a.x, b.x) - half.x, maxf(a.y, b.y) - half.y)
	var hi := Vector2(minf(a.x, b.x) + half.x, minf(a.y, b.y) + half.y)
	var result := desired
	result.x = clampf(desired.x, lo.x, hi.x) if lo.x <= hi.x else (a.x + b.x) * 0.5
	result.y = clampf(desired.y, lo.y, hi.y) if lo.y <= hi.y else (a.y + b.y) * 0.5
	return result


static func clamp_to_view(pos: Vector2, inner: Rect2) -> Vector2:
	return Vector2(clampf(pos.x, inner.position.x, inner.end.x), clampf(pos.y, inner.position.y, inner.end.y))


func _check_end() -> void:
	if String(p1.mode) in END_MODES or String(p2.mode) in END_MODES:
		fail("")
		return
	if state != STATE_CONNECTING and (not bool(p1.online_connected) or not bool(p2.online_connected)):
		fail("CONEXAO LOCAL PERDIDA")


func guest_for_device(device_id: String) -> Node:
	if device_id == "":
		return null
	if String(geovana_device.get("id", "")) == device_id:
		return p1
	if String(henry_device.get("id", "")) == device_id:
		return p2
	return null


func viewport_rect_for(game: Node) -> Rect2:
	var full := Vector2(_shell_size())
	if state == STATE_SELECTION or state == STATE_CONNECTING:
		var half := Vector2(full.x * 0.5, full.y)
		return Rect2(Vector2.ZERO if game == p1 else Vector2(half.x, 0.0), half)
	return Rect2(Vector2.ZERO, full)


## Sends one shell event into the guest's viewport (positions made local).
func push_event(game: Node, event: InputEvent) -> void:
	if game == null or not is_instance_valid(game):
		return
	var viewport := game.get_parent() as SubViewport
	if viewport == null:
		return
	var routed: InputEvent = event
	if event is InputEventMouse:
		routed = event.duplicate()
		var origin: Vector2 = viewport_rect_for(game).position
		(routed as InputEventMouse).position -= origin
		(routed as InputEventMouse).global_position -= origin
	var audio: Node = shell.get_node("/root/AudioManager")
	var muted := game == p2
	if muted:
		audio.mute_depth += 1
	viewport.push_input(routed, true)
	if muted:
		audio.mute_depth -= 1


func fail(reason: String) -> void:
	if state == STATE_ENDED:
		return
	fail_reason = reason
	teardown()


func teardown() -> void:
	_set_state(STATE_ENDED)
	for game in [p1, p2, server]:
		if game == null or not is_instance_valid(game):
			continue
		var api: MultiplayerAPI = game.multiplayer
		if api != null and api.multiplayer_peer != null:
			api.multiplayer_peer.close()
		game.local_coop.camera_active = false
		game._cleanup_runtime_resources()
	for holder in holders:
		if is_instance_valid(holder):
			shell.get_tree().set_multiplayer(null, holder.get_path())
			holder.queue_free()
	holders.clear()
	var audio: Node = shell.get_node("/root/AudioManager")
	audio.mute_depth = 0
	audio.bind_game(shell)
	shell.get_node("/root/TelemetrySystem").bind_game(shell)
	# Geovana's runtime may have saved progress: pick it up before the shell
	# writes anything again.
	shell._load_config()
	shell._load_player_profile()
	shell._load_card_unlocks()
	p1 = null
	p2 = null
	server = null
