extends SceneTree

const UserFileGuard = preload("res://tests/support/user_file_guard.gd")

var game: Node
var config_guard: RefCounted


func _initialize() -> void:
	config_guard = UserFileGuard.new("user://hud_config.save")
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if ok:
		return
	printerr("RUNTIME_SAVE_CONTROLLER_SMOKE_FAIL " + message)
	_cleanup(1)


func _remove_user_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _write_user_text(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "could not write " + path)
	file.store_string(content)
	file.close()


func _cleanup(code := 0) -> void:
	if game != null:
		game.mode = "menu"
		game.visible = false
		game.set_process(false)
		game.set_physics_process(false)
		game._cleanup_runtime_resources()
		root.remove_child(game)
		game.free()
		game = null
	if config_guard != null:
		config_guard.restore()
	quit(code)


func _prepare_solo_run() -> void:
	game.is_multiplayer = false
	game.dedicated_server_mode = false
	game.online_connected = false
	game.is_dead = false
	game.player_hp = max(1.0, float(game.player_hp_max))
	game.mode = "game"


func _assert_interrupted_save_blocked(flag_name: String) -> void:
	_remove_user_file(game.INTERRUPTED_RUN_SAVE_PATH)
	_prepare_solo_run()
	game.set(flag_name, true)
	game._save_interrupted_run(true)
	_check(not FileAccess.file_exists(game.INTERRUPTED_RUN_SAVE_PATH), "interrupted run persisted with " + flag_name)
	game.set(flag_name, false)


func _run() -> void:
	_remove_user_file("user://hud_config.save")
	_remove_user_file(game.INTERRUPTED_RUN_SAVE_PATH)

	game.interrupted_run_available = true
	_check(game.save_controller.interrupted_run_available, "interrupted availability adapter did not write controller state")
	game.save_controller.interrupted_run_available = false
	_check(not game.interrupted_run_available, "interrupted availability adapter did not read controller state")
	game.retry_charges_used = 2
	_check(game.save_controller.retry_charges_used == 2, "retry charge adapter did not write controller state")
	game.save_controller.retry_charges_used = 0
	_check(game.retry_charges_used == 0, "retry charge adapter did not read controller state")

	game._load_config()
	_check(not game.qa_streaming_enabled, "missing config should keep qa streaming disabled")

	game.hud_joy_pos = Vector2(101, 202)
	game.hud_attack_pos = Vector2(303, 404)
	game.vol_master = 0.42
	game.online_mode_unlocked = true
	game.desktop_teleport_mode = game.DESKTOP_TELEPORT_LAST_DIRECTION
	game.geovana_bark_scale = 1.3
	game.camera_comfort_enabled = false
	game.keyboard_bindings["attack"] = game._key_input_binding(KEY_Z)
	game.keyboard_bindings["shop"] = game._key_input_binding(KEY_L)
	game._save_config()
	game.hud_joy_pos = Vector2.ZERO
	game.hud_attack_pos = Vector2.ZERO
	game.vol_master = 1.0
	game.online_mode_unlocked = false
	game.desktop_teleport_mode = game.DESKTOP_TELEPORT_CURSOR
	game.geovana_bark_scale = 0.5
	game.camera_comfort_enabled = true
	game._reset_keyboard_bindings()
	game._load_config()
	_check(game.hud_joy_pos == Vector2(101, 202), "config joy_pos was not restored")
	_check(game.hud_attack_pos == Vector2(303, 404), "config attack_pos was not restored")
	_check(is_equal_approx(game.vol_master, 0.42), "config volume was not restored")
	_check(game.online_mode_unlocked, "config unlock flag was not restored")
	_check(game.desktop_teleport_mode == game.DESKTOP_TELEPORT_LAST_DIRECTION, "last-direction teleport config was not restored")
	_check(is_equal_approx(game.geovana_bark_scale, 1.3), "Geovana bark scale config was not restored")
	_check(not game.camera_comfort_enabled, "camera comfort preference was not restored")
	_check(game.keyboard_bindings.get("attack") == game._key_input_binding(KEY_Z), "custom attack binding was not restored")
	_check(game.keyboard_bindings.get("shop") == game._key_input_binding(KEY_L), "custom shop binding was not restored")

	_write_user_text("user://hud_config.save", "not_config\nbad=line=with=extra\n")
	game.online_mode_unlocked = true
	game._load_config()
	_check(not game.online_mode_unlocked, "corrupt config should fall back to locked online")

	_write_user_text(game.INTERRUPTED_RUN_SAVE_PATH, "not a snapshot")
	game._load_interrupted_run_summary()
	_check(not game.interrupted_run_available, "corrupt interrupted snapshot should not be available")
	_check(not game._resume_interrupted_run(), "corrupt interrupted snapshot should not resume")
	_check(not FileAccess.file_exists(game.INTERRUPTED_RUN_SAVE_PATH), "corrupt interrupted snapshot should be cleared on resume")

	var legacy_snapshot := {
		"schema": 1,
		"saved_at": "2026-10-21 12:00:00",
		"saved_unix": 1792580400,
		"fields": {"mode": "game", "current_phase": 2, "time_alive": 75.0}
	}
	_write_user_text(game.INTERRUPTED_RUN_SAVE_PATH, var_to_str(legacy_snapshot))
	var loaded_legacy: Dictionary = game._load_interrupted_run_snapshot()
	_check(int(loaded_legacy.get("schema", 0)) == 1, "legacy text snapshot was not migrated by the binary reader")
	_remove_user_file(game.INTERRUPTED_RUN_SAVE_PATH)

	game._start_game()
	game.mode = "game"
	game.current_phase = 3
	game.time_alive = 123.0
	game._set_run_mode_local(game.RUN_MODE_DROP)
	game.score = 987
	game.player_pos = Vector2(555, 444)
	game.cards_bought[game.CARD_TREGUA_ID] = 2
	game.tregua_regenerativa_timer = 4.25
	var expected_tregua_regen: float = game._tregua_regen_per_second()
	game.cinzas_burn_marks = [{"card_id": game.CARD_TREGUA_ID, "stacks": 3, "return_buff": true}]
	game.cinzas_card_bonuses[game.CARD_TREGUA_ID] = 3
	game.pointer_down = true
	game.move_touch_index = 7
	game.attack_touch_index = 8
	game._update_interrupted_run_autosave(game.INTERRUPTED_RUN_AUTOSAVE_INTERVAL)
	while game.save_controller.interrupted_run_save_thread != null:
		await process_frame
		game.save_controller._poll_interrupted_run_save(false)
	_check(FileAccess.file_exists(game.INTERRUPTED_RUN_SAVE_PATH), "autosave did not create interrupted run snapshot")
	_check(game.interrupted_run_available, "autosave did not mark interrupted run available")
	game.pointer_down = true
	game.move_touch_index = 7
	game.attack_touch_index = 8
	game.cards_bought[game.CARD_TREGUA_ID] = 0
	game.tregua_regenerativa_timer = 0.0
	game._set_run_mode_local(game.RUN_MODE_SHOP)
	_check(game._resume_interrupted_run(), "interrupted run did not resume")
	_check(game.current_phase == 3, "resume did not restore phase")
	_check(game.score == 987, "resume did not restore score")
	_check(game.player_pos == Vector2(555, 444), "resume did not restore player position")
	# 02/12: o Drop so volta com o chip Corruptor ativo; save antigo com Drop vira Loja.
	_check(game.selected_run_mode == game.RUN_MODE_SHOP, "resume kept Drop without the Corruptor chip")
	_check(game._card_count_by_id(game.CARD_TREGUA_ID) == 2, "resume did not restore Trégua copies")
	_check(is_equal_approx(game.tregua_regenerativa_timer, 4.25), "resume did not restore Trégua timer")
	_check(is_equal_approx(game._tregua_regen_per_second(), expected_tregua_regen), "legacy Cinzas state changed Trégua regeneration after resume")
	_check(game._cinzas_mark_index(game.CARD_TREGUA_ID) < 0, "legacy Trégua Cinzas mark survived resume")
	_check(not game.cinzas_card_bonuses.has(game.CARD_TREGUA_ID), "legacy Trégua Cinzas bonus survived resume")
	_check(not game.pointer_down and game.move_touch_index == -1 and game.attack_touch_index == -1, "resume did not reset transient input")

	game._capture_retry_run_snapshot()
	game.is_dead = true
	game.player_hp = 0.0
	game.mode = "game_over"
	_check(game._retry_available(), "retry snapshot should be available")
	_check(game._use_run_retry(), "retry snapshot did not restore")
	_check(not game.is_dead and game.mode == "game", "retry did not return to active game")

	_assert_interrupted_save_blocked("is_multiplayer")
	_assert_interrupted_save_blocked("dedicated_server_mode")
	_assert_interrupted_save_blocked("online_connected")

	game._clear_interrupted_run_save()
	print("RUNTIME_SAVE_CONTROLLER_SMOKE_OK config=true corrupt=true legacy_text=true autosave=true resume=true tregua_rare_migration=true retry=true blocks=true")
	_cleanup(0)
