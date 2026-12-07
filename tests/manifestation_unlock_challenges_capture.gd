extends SceneTree

## Capturas (com tela) dos desafios de Parasitica, Gravitante e Prismatica:
## selecao de manifestacao, catalogo e o aviso de desvio na Sapopeia.
## Uso: godot4 --path . --script tests/manifestation_unlock_challenges_capture.gd
## Saida: res://.codex/unlock_challenges/

const OUT := "res://.codex/unlock_challenges"
const Tracker := preload("res://scripts/systems/progression/unlock_challenge_tracker.gd")

var game: Node
var shots: Array[String] = []


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	game = load("res://scenes/Main.tscn").instantiate()
	game.orientation_poll_timer = 9999.0
	root.add_child(game)
	call_deferred("_run")


func _capture(label: String, size: Vector2i = Vector2i(1280, 720)) -> void:
	root.size = size
	for _frame in range(12):
		game.queue_redraw()
		await process_frame
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path(OUT) + "/" + label + ".png"
	if root.get_texture().get_image().save_png(path) == OK:
		shots.append(path)


func _index_for_key(items: Array, key: String) -> int:
	for index in range(items.size()):
		if String(Dictionary(items[index]).get("key", "")) == key:
			return index
	return -1


func _selection(key: String, label: String, size: Vector2i) -> void:
	game.mode = "menu"
	game._open_manifest_select()
	# A abertura volta para uma forma liberada; o jogador navega ate a lacrada.
	game.selected_manifestation = _index_for_key(game.MANIFESTATIONS, key)
	game.manifest_scroll_pos = float(game._manifest_selection_slot_for_index(game.selected_manifestation, false))
	await _capture(label, size)


func _specter(key: String, label: String) -> void:
	game.mode = "menu"
	game.selected_manifestation = 0
	game._open_manifest_select()
	game._start_spectrum_reveal()
	game.spectrum_onboarding.open = false
	game.manifest_transition_elapsed = game.MANIFEST_SPECTRUM_TRANSITION_TIME
	game._update_manifest_selection_flow(0.016)
	game.selected_aura = _index_for_key(game.AURAS, key)
	game.aura_scroll_pos = float(game._manifest_selection_slot_for_index(game.selected_aura, true))
	await _capture(label)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	await process_frame
	game.startup_thanks_done = true
	game.startup_thanks_fading = false
	game.startup_thanks_timer = 0.0
	game.ui_platform_override_unlocked = true
	game.ui_platform_override = game.UI_PLATFORM_DESKTOP
	game.unlocked_manifestation_ids.clear()
	game.card_unlock_progress.clear()
	game._ensure_card_unlock_defaults()
	game.unlocked_manifestation_ids["lacerante"] = true
	game.card_unlock_progress[Tracker.METRIC_DODGES] = 7.0

	for key in ["prismatica", "parasitica", "gravitante"]:
		await _selection(key, "selecao_%s_1280x720" % key, Vector2i(1280, 720))
	game.ui_platform_override = game.UI_PLATFORM_ANDROID
	await _selection("prismatica", "selecao_prismatica_960x540", Vector2i(960, 540))
	game.ui_platform_override = game.UI_PLATFORM_DESKTOP

	# Espectros: a Impulsiva fica lacrada aqui so para mostrar o desafio.
	game.unlocked_spectrum_ids.clear()
	game.unlocked_spectrum_ids["racional"] = true
	game.card_unlock_progress[Tracker.METRIC_STREAK] = 12.0
	game.card_unlock_progress[Tracker.METRIC_HOARD] = 3250.0
	for key in ["impulsiva", "voraz", "avarento"]:
		await _specter(key, "espectro_%s_1280x720" % key)
	game.unlocked_spectrum_ids["vanguarda"] = true
	await _specter("vanguarda", "espectro_colerica_1280x720")

	# Jogador novo: nenhum espectro liberado.
	game.unlocked_spectrum_ids.clear()
	game.mode = "menu"
	game._open_manifest_select()
	await _capture("selecao_sem_espectro_1280x720")
	game.ui_platform_override = game.UI_PLATFORM_ANDROID
	await _capture("selecao_sem_espectro_960x540", Vector2i(960, 540))
	game.ui_platform_override = game.UI_PLATFORM_DESKTOP

	# Primeiro espectro liberado: a nota aparece ao abrir a etapa de espectro.
	game.unlocked_spectrum_ids["impulsiva"] = true
	var intro_path := "user://spectrum_intro_capture.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(intro_path))
	game.spectrum_onboarding.save_path = intro_path
	game.spectrum_onboarding._loaded = false
	game.mode = "menu"
	game._open_manifest_select()
	game._start_spectrum_reveal()
	game.manifest_transition_elapsed = game.MANIFEST_SPECTRUM_TRANSITION_TIME
	game._update_manifest_selection_flow(0.016)
	await _capture("nota_espectros_1280x720")
	game.ui_platform_override = game.UI_PLATFORM_ANDROID
	await _capture("nota_espectros_960x540", Vector2i(960, 540))
	game.ui_platform_override = game.UI_PLATFORM_DESKTOP
	game.spectrum_onboarding.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(intro_path))
	game.unlocked_spectrum_ids.clear()

	# Catalogo: lista de manifestacoes lacradas e a ficha da Prismatica.
	game.mode = "catalog"
	game.catalog_cache.clear()
	game._catalog_reset_tab(0)
	await _capture("catalogo_manifestacoes_1280x720")
	var items: Array = game._catalog_items()
	for i in range(items.size()):
		if String(Dictionary(items[i]).get("key", "")) == "prismatica":
			game.catalog_selected = i
	game.catalog_detail_open = true
	await _capture("catalogo_prismatica_lacrada_1280x720")
	game.catalog_detail_open = false

	# Partida sem espectro: sem painel de aura no HUD.
	game.forced_initial_phase = 1
	game.mode = "menu"
	game._open_manifest_select()
	game._start_spectrum_reveal()
	game.player_hp_max = 999999
	game.player_hp = 999999
	await _capture("partida_sem_espectro_1280x720")

	# Em jogo: um raspao na Sapopeia mostra o aviso de desvio.
	game.forced_initial_phase = Tracker.SAPOPEIA_PHASE
	game.force_phase6_start = false
	game._start_game()
	game.mode = "game"
	game.current_phase = Tracker.SAPOPEIA_PHASE
	game.enemies.clear()
	game.player_hp_max = 999999
	game.player_hp = 999999
	game.unlock_challenges.run_dodges = 6
	var anchor: Vector2 = game.player_pos
	game.enemy_bullets.append({"pos": anchor + Vector2(-220.0, 58.0), "dir": Vector2.RIGHT, "life": 6.0, "damage": 1, "phase": 0.0, "type": "phase4_magic", "speed_mult": game.BOSS4_ENEMY_PROJECTILE_SPEED / 210.0})
	for _frame in range(150):
		game.player_pos = anchor
		game._update_enemy_bullets(1.0 / 60.0)
		if game.unlock_challenges.run_dodges >= 7:
			break
	# A janela de captura roda abaixo de 60 fps: segura o aviso na tela.
	for effect in game.effects:
		if String(effect.get("text", "")).begins_with("DESVIO"):
			effect["life"] = 3.0
			effect["max"] = 3.0
	await _capture("sapopeia_aviso_desvio_1280x720")

	for path in shots:
		print("SHOT " + path)
	print("MANIFESTATION_UNLOCK_CHALLENGES_CAPTURE_OK shots=%d" % shots.size())
	root.remove_child(game)
	game.queue_free()
	for _frame in range(4):
		await process_frame
	quit(0)
