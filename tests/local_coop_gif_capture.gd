extends SceneTree

## Frames for the same-device co-op GIFs (assembled with PIL afterwards):
## - lobby: arcade columns, devices moving, swap, variations (fallback art
##   until the Codex frames land);
## - split: Geo/Henry side-by-side selection, stamp, wait, back, enter together;
## - camera: shared camera with both players pulling to opposite edges.
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/local_coop_gif_capture.gd
## Output: .agent_logs/gifs/local_coop/<scene>/f####.png
## Saves: the shell and every guest run with persistence suppressed, so
## nothing is written to user:// (no restore step needed).

const OUT := "res://.agent_logs/gifs/local_coop/"
const DT := 1.0 / 15.0
const PAD_GEO := 0
const PAD_HENRY := 1

var game: Node
var coop: RTLocalCoopController
var frame := 0
var scene_dir := ""


func _initialize() -> void:
	OS.low_processor_usage_mode = false
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	root.size = Vector2i(1280, 720)
	game = load("res://scenes/Main.tscn").instantiate()
	game.orientation_poll_timer = 9999.0
	game.local_coop.persistence_suppressed = true
	game.local_coop.config_path = "res://.agent_logs/local_coop_capture.cfg"
	root.add_child(game)
	call_deferred("_run")


func _begin_scene(name: String) -> void:
	scene_dir = OUT + name + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(scene_dir))
	frame = 0


func _shot() -> void:
	game.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	frame += 1
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(scene_dir + "f%04d.png" % frame))


func _record(seconds: float, step: Callable = Callable()) -> void:
	for i in range(int(seconds / DT)):
		if step.is_valid():
			step.call(i)
		await _shot()


func _tap(device: int, button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = button
	event.pressed = true
	game._unhandled_input(event)
	var release := event.duplicate() as InputEventJoypadButton
	release.pressed = false
	game._unhandled_input(release)


func _key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	game._unhandled_input(event)


func _wait_for(condition: Callable, timeout_ms: int) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await process_frame
	return bool(condition.call())


func _run() -> void:
	await process_frame
	game._finish_startup_thanks()
	coop = game.local_coop
	coop.simulated_desktop = true
	coop.simulated_joypads = [PAD_GEO, PAD_HENRY, 2]
	game.mode = "menu"
	game._activate_menu_option("start")
	coop.lobby.rng.seed = 11

	_begin_scene("lobby")
	await _record(0.8)
	_key(KEY_A) # keyboard -> GEO
	await _record(1.6)
	_tap(PAD_GEO, JOY_BUTTON_DPAD_RIGHT) # pad 1 -> HENRY
	await _record(1.6)
	_tap(PAD_HENRY, JOY_BUTTON_DPAD_RIGHT) # blocked: HENRY taken
	await _record(0.6)
	_tap(PAD_GEO, JOY_BUTTON_B) # pad 1 back to center
	await _record(0.8)
	_tap(PAD_HENRY, JOY_BUTTON_DPAD_RIGHT) # pad 2 -> HENRY (swap)
	await _record(1.4)
	_key(KEY_D) # keyboard back to center
	await _record(0.6)
	_tap(PAD_GEO, JOY_BUTTON_DPAD_LEFT) # pad 1 -> GEO
	await _record(3.2) # lacerante cuts appear after a few seconds

	# Showcase: every variation, on the keyboard and on a pad.
	_begin_scene("variations")
	var geo: Dictionary = coop.lobby.occupant(RTLocalCoopLobby.COLUMN_GEOVANA)
	var henry: Dictionary = coop.lobby.occupant(RTLocalCoopLobby.COLUMN_HENRY)
	for round_index in range(2):
		# Round 0: pads; round 1: keyboard on GEO, pad on HENRY... then swapped.
		for i in range(RTLocalCoopLobby.GEOVANA_VARIATIONS.size()):
			var now := Time.get_ticks_msec()
			geo["variation"] = RTLocalCoopLobby.GEOVANA_VARIATIONS[i]
			geo["changed_ms"] = now
			henry["variation"] = RTLocalCoopLobby.HENRY_VARIATIONS[i % RTLocalCoopLobby.HENRY_VARIATIONS.size()]
			henry["changed_ms"] = now
			await _record(3.4 if geo["variation"] == "lacerante" else 1.6)
		geo["kind"] = RTLocalCoopLobby.KIND_KEYBOARD if round_index == 0 else RTLocalCoopLobby.KIND_GAMEPAD
		henry["kind"] = RTLocalCoopLobby.KIND_KEYBOARD if round_index == 0 else RTLocalCoopLobby.KIND_GAMEPAD
	if "--lobby-only" in OS.get_cmdline_user_args():
		print("LOCAL_COOP_GIF_CAPTURE_OK lobby_only=true")
		root.remove_child(game)
		game._cleanup_runtime_resources()
		game.free()
		quit(0)
		return
	for entry in coop.lobby.devices:
		entry["kind"] = RTLocalCoopLobby.KIND_KEYBOARD if String(entry["id"]) == "kb" else RTLocalCoopLobby.KIND_GAMEPAD

	_tap(PAD_GEO, JOY_BUTTON_A)
	var session: RTLocalCoopSession = coop.session
	_begin_scene("split")
	await _shot()
	await _wait_for(func() -> bool: return session.state == RTLocalCoopSession.STATE_SELECTION, 60000)
	var p1: Node = session.p1
	var p2: Node = session.p2
	await _record(1.6)
	p2.selected_mutation = 1
	p2.selected_effect = 1
	if p2.mode == "mutation_select_mp":
		p2.mode = "effect_select_mp"
		p2.manifest_select_stage = p2.MANIFEST_STAGE_AURA
	await _record(0.8)
	p2._toggle_henry_multiplayer_ready()
	await _record(1.8) # Henry stamped, waiting for Geo
	_tap(PAD_HENRY, JOY_BUTTON_B)
	await _record(1.0) # took it back
	p2._toggle_henry_multiplayer_ready()
	await _record(0.6)
	p1._set_selected_manifestation(1, false)
	p1._confirm_manifest_mp_selection()
	await _record(1.4)
	for attempt in range(40):
		if p1.mp_local_ready:
			break
		if p1.manifest_select_stage == p1.MANIFEST_STAGE_AURA:
			p1._set_selected_aura(1, false)
			p1._confirm_manifest_mp_selection()
		await _shot()
	await _record(1.4) # both stamped -> enter together
	await _wait_for(func() -> bool: return p1.mode == "game" and p2.mode == "game", 30000)

	_begin_scene("camera")
	var view: Vector2 = p1.get_viewport_rect().size
	var mid := Vector2(p1.WORLD_SIZE) * 0.5
	p1.player_pos = mid - Vector2(80, 0)
	p2.player_pos = mid + Vector2(80, 0)
	await _record(0.8)
	# Henry pulls right while Geo stands: the camera leans to him.
	await _record(2.0, func(i: int) -> void: p2.player_pos += Vector2(14.0, 2.0))
	# Geo pulls left too: both reach the edges and are held inside the view.
	await _record(2.4, func(i: int) -> void:
		p2.player_pos += Vector2(14.0, 0.0)
		p1.player_pos -= Vector2(14.0, -1.0))
	_tap(PAD_HENRY, JOY_BUTTON_START)
	await _record(1.2) # Start: paused for both, Henry's card
	_tap(PAD_HENRY, JOY_BUTTON_START)
	await _record(0.6)
	print("LOCAL_COOP_GIF_CAPTURE_OK view=%s" % view)
	session.fail("")
	await process_frame
	root.remove_child(game)
	game._cleanup_runtime_resources()
	game.free()
	quit(0)
