extends SceneTree

## 02/12: o chip Corruptor Mercantil e a unica forma de ligar o modo Drop.
## Cobre: escolha LOJA/DROP removida da UI, chip ativo => Drop, chip inativo =>
## Loja, save antigo com Drop volta para Loja (e so mantem o Drop com o chip),
## e a escala dos retratos da selecao de personagem.

const UserFileGuard = preload("res://tests/support/user_file_guard.gd")
const CORRUPTOR := RTQuantumChipController.CORRUPTOR

var game: Node
var failed := false
var save_guard: RefCounted


func _initialize() -> void:
	save_guard = UserFileGuard.new("user://interrupted_run.save")
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failed = true
	push_error("DROP_MODE_CHIP_ONLY_FAIL " + message)


func _chips() -> RTQuantumChipController:
	return game._quantum_chips()


func _select_chips(ids: Array) -> void:
	_chips().selected.clear()
	_chips().random_mode = false
	for id in ids:
		_chips().selected[id] = true


func _draw_mode(mode_name: String) -> void:
	game.mode = mode_name
	game.buttons.clear()
	game.queue_redraw()
	await process_frame
	await process_frame


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	return event


func _run() -> void:
	await process_frame
	game.set_process(false)
	await _test_choice_removed()
	_test_chip_decides_mode()
	_test_old_save_back_to_shop()
	_test_portrait_scale()
	save_guard.restore()
	print("DROP_MODE_CHIP_ONLY_SMOKE_%s" % ("FAILED" if failed else "OK"))
	quit(1 if failed else 0)


func _test_choice_removed() -> void:
	_select_chips([])
	game._set_run_mode_local(game.RUN_MODE_SHOP)
	game.henry_cheat_unlocked = true
	game.character_select_index = 0
	await _draw_mode("character_select")
	_check(game.buttons.has("character_geovana") and game.buttons.has("character_henry"), "character select did not draw")
	_check(not game.buttons.has("journey_mode_shop") and not game.buttons.has("journey_mode_drop"), "solo LOJA/DROP choice still drawn")
	for code in [KEY_W, KEY_S, KEY_UP, KEY_DOWN]:
		game._handle_character_selection_key(_key(code))
	_check(game.selected_run_mode == game.RUN_MODE_SHOP, "W/S still switches the run mode")

	game.online_connected = false
	game.online_room_owner = true
	game.online_room_code = "CHIP02"
	game.online_lobby_connected_count = 2
	await _draw_mode("lobby_online_host")
	_check(game.buttons.has("lobby_mode"), "lobby mode label missing")
	game._handle_lobby_online_host_touch(Rect2(game.buttons["lobby_mode"]).get_center(), Vector2(1280, 720))
	_check(not RTQuantumChipUI.open, "lobby mode label opened something")
	game.buttons.clear()
	game.queue_redraw()
	await process_frame
	_check(not game.buttons.has("lobby_mode_shop") and not game.buttons.has("lobby_mode_drop"), "lobby mode popup still exists")
	_check(game.selected_run_mode == game.RUN_MODE_SHOP, "lobby tap changed the run mode")
	RTQuantumChipUI.open = false
	game.online_room_owner = false
	game.online_room_code = ""
	game.mode = "menu"

	var corruptor: Dictionary = RTQuantumChipController.chip_def(CORRUPTOR)
	_check(String(corruptor.get("buff", "")).contains("Ativa o modo Drop"), "chip text does not say it activates Drop")
	_check(RTQuantumChipController.activates_drop_mode(CORRUPTOR), "Corruptor is not the Drop switch")


func _test_chip_decides_mode() -> void:
	# Menu: ligar/desligar o chip ja muda o modo pedido.
	_select_chips([])
	_chips().toggle(CORRUPTOR)
	_check(game.selected_run_mode == game.RUN_MODE_DROP, "toggling the chip on did not request Drop")
	_chips().toggle(CORRUPTOR)
	_check(game.selected_run_mode == game.RUN_MODE_SHOP, "toggling the chip off did not return to Shop")

	# Chip ativo => Drop, mesmo vindo de Loja.
	_select_chips([CORRUPTOR])
	game._set_run_mode_local(game.RUN_MODE_SHOP)
	game._start_game()
	game.set_process(false)
	_check(_chips().corruptor_active(), "Corruptor did not turn on")
	_check(game._is_drop_game_mode(), "active Corruptor did not start Drop mode")
	_check(not game._manual_shop_available(), "shop still available with the Corruptor")

	# Chip inativo => Loja, mesmo com um Drop velho no estado.
	_select_chips([RTQuantumChipController.SEDENTA])
	game._set_run_mode_local(game.RUN_MODE_DROP)
	game._start_game()
	game.set_process(false)
	_check(not game._is_drop_game_mode(), "Drop survived without the Corruptor")

	# Aleatorio nunca sorteia o Corruptor (nao troca o modo sozinho).
	_select_chips([])
	_chips().random_mode = true
	for _i in range(30):
		_chips().on_run_started()
		_check(_chips().random_rolled != CORRUPTOR and not game._is_drop_game_mode(), "random chip turned on Drop")
	_chips().random_mode = false

	# Online: a configuracao da equipe decide o modo em todos os pares.
	var team: Dictionary = RTQuantumChipController.validated_team_config({"active": [CORRUPTOR], "random_rolled": ""})
	_check(Array(team["active"]).has(CORRUPTOR), "team config dropped the Corruptor")
	_select_chips([])
	game._set_run_mode_local(game.RUN_MODE_SHOP)
	game.is_multiplayer = true
	_chips().on_run_started(team)
	_check(game._is_drop_game_mode(), "team Corruptor did not start Drop on the peer")
	_chips().on_run_started(RTQuantumChipController.validated_team_config({"active": [], "random_rolled": ""}))
	_check(not game._is_drop_game_mode(), "peer kept Drop without the team Corruptor")
	game.is_multiplayer = false


func _write_snapshot_with(selected_mode: String, active_chips: Dictionary) -> void:
	_select_chips([])
	game._start_game()
	game.set_process(false)
	game.mode = "game"
	var snapshot: Dictionary = game.save_controller._build_interrupted_run_snapshot()
	var fields: Dictionary = snapshot["fields"]
	fields["selected_run_mode"] = selected_mode
	fields["quantum_chip_state"] = {"active": active_chips, "tokens": {}, "random_rolled": ""}
	_check(game.save_controller._write_interrupted_run_snapshot(snapshot), "could not write the test snapshot")


func _test_old_save_back_to_shop() -> void:
	# Save antigo: modo Drop escolhido a mao, sem Corruptor => volta para Loja.
	_write_snapshot_with(game.RUN_MODE_DROP, {})
	_select_chips([])
	game._set_run_mode_local(game.RUN_MODE_SHOP)
	_check(game._resume_interrupted_run(), "old Drop snapshot did not resume")
	game.set_process(false)
	_check(game.selected_run_mode == game.RUN_MODE_SHOP and not game._is_drop_game_mode(), "old Drop save still forces Drop")

	# Com o Corruptor ativo na run salva, o Drop continua.
	_write_snapshot_with(game.RUN_MODE_DROP, {CORRUPTOR: true})
	_select_chips([])
	_check(game._resume_interrupted_run(), "Corruptor snapshot did not resume")
	game.set_process(false)
	_check(game._is_drop_game_mode(), "Corruptor run lost Drop on resume")
	game.save_controller._clear_interrupted_run_save()


func _test_portrait_scale() -> void:
	var geo_tex: Texture2D = game._frame_texture("player_idle", 160, "player_fire")
	var henry_tex: Texture2D = game._frame_texture("henry_idle", 165, "player_idle")
	_check(geo_tex != null and henry_tex != null, "portrait textures missing")
	if geo_tex == null or henry_tex == null:
		return
	var geo: Dictionary = RTCharacterSelectPresentation.portrait_metrics(game, geo_tex, false)
	var henry: Dictionary = RTCharacterSelectPresentation.portrait_metrics(game, henry_tex, true)
	var ratio: float = float(henry["visible"]) / float(geo["visible"])
	# No mapa: Geovana 80 px, Henry 88 * 237 / 256 = 81,5 px (razao ~1,02).
	_check(ratio > 0.92 and ratio < 1.12, "Henry/Geovana portrait ratio %.2f is off" % ratio)
	print("PORTRAIT_METRICS geo=%s henry=%s ratio=%.3f" % [str(geo), str(henry), ratio])
