extends SceneTree

## Desafios de manifestacoes e espectros (04/12):
## - matar o Pai-Rato (chefe 3) libera a Parasitica;
## - matar o Capitao (chefe 4) libera a Gravitante e a Voraz;
## - desvios na Sapopeia (dimensao 4) liberam a Prismatica;
## - tiro que acerta, tiro longe e tiro fora da Sapopeia nao contam;
## - abates seguidos sem dano liberam a Impulsiva; dano so zera a contagem;
## - pontos guardados de uma vez liberam a Avarenta; gastar baixa o saldo;
## - jogador novo comeca sem espectro: a selecao pula a etapa, a partida roda
##   sem aura e a Impulsiva libera com a sequencia curta;
## - a nota "o que e um espectro" aparece uma vez so por save;
## - a Vanguarda aparece como Colerica sem mudar a chave;
## - desbloqueio antigo do save continua valendo.
## Uso: godot4 --headless --path . --audio-driver Dummy --script tests/manifestation_unlock_challenges_smoke.gd

const Tracker := preload("res://scripts/systems/progression/unlock_challenge_tracker.gd")
const STEP := 1.0 / 60.0

var game: Node
var failed := false


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failed = true
	push_error("MANIFESTATION_UNLOCK_CHALLENGES_FAIL " + message)


func _initialize() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _reset_unlocks() -> void:
	game.unlocked_manifestation_ids.clear()
	game.unlocked_spectrum_ids.clear()
	game.card_unlock_progress.clear()
	game.card_unlock_rules_by_metric.clear()
	game._ensure_card_unlock_defaults()
	game._ensure_card_unlock_rule_metric_index()
	game._rebuild_card_unlock_next_thresholds()


func _unlocked(key: String) -> bool:
	return bool(game.unlocked_manifestation_ids.get(key, false))


func _spectrum(key: String) -> bool:
	return bool(game.unlocked_spectrum_ids.get(key, false))


func _kill_commons(count: int) -> void:
	for i in range(count):
		game._spawn_enemy(game.ENEMY_COMMON, game.player_pos + Vector2(220.0 + float(i % 6) * 30.0, -120.0 + float(i % 5) * 50.0))
		var enemy: Dictionary = game.enemies.back()
		enemy["killed_by_peer_id"] = game._mp_unique_id()
		game._kill_enemy(enemy)


func _kill_boss(phase: int) -> void:
	game.mode = "game"
	game.current_phase = phase
	game.boss_active = true
	game.boss_dead = false
	game.boss_hp_max = 6000.0
	game.boss_hp = 1.0
	game._damage_boss(100000.0, "manifestation_unlock_smoke", false, false)
	_check(game.boss_dead, "boss_%d_did_not_die" % phase)


## Um tiro da Sapopeia que cruza a tela na horizontal, `offset_y` acima/abaixo
## da Geovana. Devolve se ele acertou.
func _fire_across(offset_y: float, phase: int = Tracker.SAPOPEIA_PHASE) -> bool:
	game.current_phase = phase
	game.is_dead = false
	game.player_hp_max = 999999
	game.player_hp = 999999
	game.player_pos = Vector2(1200.0, 900.0)
	game.enemy_bullets.clear()
	var bullet := {
		"pos": game.player_pos + Vector2(-260.0, offset_y),
		"dir": Vector2.RIGHT,
		"life": 6.0,
		"damage": 1,
		"phase": 0.0,
		"type": "phase4_magic",
		"speed_mult": game.BOSS4_ENEMY_PROJECTILE_SPEED / 210.0,
	}
	game.enemy_bullets.append(bullet)
	var anchor: Vector2 = game.player_pos
	for _frame in range(240):
		if game.enemy_bullets.is_empty():
			break
		# O tiro comum da Sapopeia teleporta a Geovana ao acertar: segura
		# a posicao para os proximos quadros medirem do mesmo ponto.
		game.player_pos = anchor
		game._update_enemy_bullets(STEP)
	return bool(bullet.get(Tracker.KEY_DONE, false)) and float(bullet.get("life", 1.0)) <= 0.0 and bullet["pos"].x < anchor.x


func _run() -> void:
	await process_frame
	game._start_game()
	game.mode = "game"
	_reset_unlocks()

	# Regras e textos.
	var prism: Dictionary = game.MANIFESTATION_UNLOCK_RULES["prismatica"]
	_check(String(prism.get("metric", "")) == Tracker.METRIC_DODGES, "prismatica_metric")
	_check(int(prism.get("target", 0)) == Tracker.DODGE_TARGET and Tracker.DODGE_TARGET >= 15 and Tracker.DODGE_TARGET <= 25, "prismatica_target")
	_check(String(game.MANIFESTATION_UNLOCK_RULES["parasitica"].get("metric", "")) == Tracker.METRIC_PAI_RATO, "parasitica_metric")
	_check(String(game.MANIFESTATION_UNLOCK_RULES["gravitante"].get("metric", "")) == Tracker.METRIC_CAPITAO, "gravitante_metric")
	var prism_text: String = game._manifestation_unlock_challenge_text("prismatica")
	_check(prism_text.contains("Sapopeia") and prism_text.contains("raspando") and prism_text.contains("sem acertar") and prism_text.contains(str(Tracker.DODGE_TARGET)), "prismatica_text=" + prism_text)
	_check(game._manifestation_unlock_challenge_text("parasitica").contains("Pai-Rato"), "parasitica_text")
	_check(game._manifestation_unlock_challenge_text("gravitante").contains("Capitão"), "gravitante_text")
	for key in ["prismatica", "parasitica", "gravitante"]:
		var text: String = game._manifestation_unlock_objective_text(key)
		_check(not text.contains("{dim_") and not text.contains("Fase "), "objective_has_phase_code_" + key)
		print("DESAFIO %s: %s" % [key, text])

	# 1) Pai-Rato -> Parasitica (e so ela).
	_kill_boss(Tracker.PAI_RATO_PHASE)
	_check(_unlocked("parasitica"), "pai_rato_did_not_unlock_parasitica")
	_check(not _spectrum("voraz"), "pai_rato_unlocked_voraz")
	_check(not _unlocked("gravitante") and not _unlocked("prismatica"), "pai_rato_unlocked_other_manifestation")

	# Outro chefe nao conta para o Capitao.
	_kill_boss(2)
	_check(not _unlocked("gravitante"), "other_boss_unlocked_gravitante")

	# 2) Capitao -> Gravitante.
	_kill_boss(Tracker.CAPITAO_PHASE)
	_check(_unlocked("gravitante"), "capitao_did_not_unlock_gravitante")
	_check(_spectrum("voraz"), "capitao_did_not_unlock_voraz")
	_check(not _unlocked("prismatica"), "capitao_unlocked_prismatica")

	# 3) Desvios na Sapopeia -> Prismatica.
	game._start_game()
	game.mode = "game"
	_reset_unlocks()
	var tracker: RefCounted = game.unlock_challenges
	_check(tracker.run_dodges == 0, "run_dodges_not_reset_on_start")
	# Tiro que acerta nao conta.
	_check(_fire_across(0.0), "direct_shot_did_not_hit")
	_check(tracker.run_dodges == 0, "hit_counted_as_dodge")
	# Tiro que passa longe nao conta.
	_fire_across(160.0)
	_check(tracker.run_dodges == 0, "far_shot_counted_as_dodge")
	# Raspao fora da Sapopeia nao conta.
	_fire_across(60.0, 2)
	_check(tracker.run_dodges == 0, "dodge_outside_sapopeia_counted")
	# Raspao na Sapopeia conta, dos dois lados.
	_fire_across(60.0)
	_check(tracker.run_dodges == 1, "graze_not_counted run_dodges=%d" % tracker.run_dodges)
	_fire_across(-70.0)
	_check(tracker.run_dodges == 2, "graze_below_not_counted")
	_check(not _unlocked("prismatica"), "prismatica_unlocked_too_early")
	for i in range(Tracker.DODGE_TARGET - 2):
		_fire_across(55.0 if i % 2 == 0 else -55.0)
	_check(tracker.run_dodges == Tracker.DODGE_TARGET, "dodge_total=%d" % tracker.run_dodges)
	_check(_unlocked("prismatica"), "dodges_did_not_unlock_prismatica")
	_check(int(game.card_unlock_progress.get(Tracker.METRIC_DODGES, 0)) == Tracker.DODGE_TARGET, "dodge_progress_not_saved")
	print("PROGRESSO prismatica: %s" % game._manifestation_unlock_objective_text("prismatica"))

	# Melhor partida: uma partida nova comeca do zero e nao rebaixa o recorde.
	game._start_game()
	_check(tracker.run_dodges == 0, "run_dodges_not_reset_on_new_run")
	_check(int(game.card_unlock_progress.get(Tracker.METRIC_DODGES, 0)) == Tracker.DODGE_TARGET, "new_run_lowered_best_dodges")

	# 5) Impulsiva: sequencia sem dano; o dano so zera a contagem.
	game._start_game()
	game.mode = "game"
	_reset_unlocks()
	game.unlocked_spectrum_ids.erase("impulsiva")
	game._rebuild_card_unlock_next_thresholds()
	game.player_hp_max = 999999
	game.player_hp = 999999
	_check(String(game._spectrum_unlock_challenge_text("impulsiva")).contains("só zera a contagem"), "impulsiva_text")
	_kill_commons(Tracker.STREAK_TARGET - 1)
	_check(tracker.kill_streak == Tracker.STREAK_TARGET - 1, "streak_count=%d" % tracker.kill_streak)
	_check(not _spectrum("impulsiva"), "short_streak_unlocked_impulsiva")
	game._damage_player(40, "manifestation_unlock_smoke")
	_check(tracker.kill_streak == 0, "damage_did_not_reset_streak")
	_kill_commons(Tracker.STREAK_TARGET - 1)
	_check(not _spectrum("impulsiva"), "two_short_streaks_added_up")
	game._damage_player(40, "manifestation_unlock_smoke")
	_kill_commons(Tracker.STREAK_TARGET)
	_check(_spectrum("impulsiva"), "full_streak_after_damage_did_not_unlock_impulsiva")
	print("PROGRESSO impulsiva: %s" % game._spectrum_unlock_objective_text("impulsiva"))

	# 7) Jogador novo: nenhum espectro, selecao pula a etapa, partida sem aura.
	_reset_unlocks()
	_check(game.SPECTRUM_UNLOCK_ALWAYS_AVAILABLE.is_empty() and game.unlocked_spectrum_ids.is_empty(), "new_player_has_spectrum")
	game.mode = "menu"
	game._open_manifest_select()
	_check(game.SpectrumOnboarding.no_spectrum_run(game), "no_spectrum_not_detected")
	# Fase 3 no inicio libera a Peregrina por phase_reached: mesmo assim a
	# partida que o jogador iniciou sem espectro segue sem espectro.
	game.forced_initial_phase = 3
	game._start_spectrum_reveal()
	game.forced_initial_phase = 0
	_check(game.mode == "game", "selection_did_not_skip_spectrum_stage mode=%s" % game.mode)
	_check(String(game.aura_state.get("name", "x")) == "", "run_started_with_aura=%s" % String(game.aura_state.get("name", "")))
	game.player_hp_max = 999999
	game.player_hp = 999999
	for _frame in range(30):
		await process_frame
	_check(game.mode == "game" and not game.is_dead, "run_without_spectrum_broke")
	_kill_commons(Tracker.STREAK_TARGET - 1)
	game._damage_player(40, "manifestation_unlock_smoke")
	_check(not _spectrum("impulsiva"), "new_player_short_streak_unlocked")
	_kill_commons(Tracker.STREAK_TARGET)
	_check(_spectrum("impulsiva"), "new_player_did_not_unlock_impulsiva")

	# 8) Nota dos espectros: abre na primeira etapa de espectro, uma vez por save.
	var intro_path := "user://spectrum_intro_smoke.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(intro_path))
	var onboarding: RefCounted = game.spectrum_onboarding
	onboarding.save_path = intro_path
	onboarding._loaded = false
	onboarding.open = false
	game.mode = "menu"
	game._open_manifest_select()
	game._start_spectrum_reveal()
	_check(game.mode == "manifest" and onboarding.open, "spectrum_intro_did_not_open")
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	_check(onboarding.handle_key(enter) and not onboarding.open, "spectrum_intro_did_not_close")
	game._reset_manifest_selection_stage()
	game._start_spectrum_reveal()
	_check(not onboarding.open, "spectrum_intro_opened_twice")
	var fresh: RefCounted = game.SpectrumOnboarding.new()
	fresh.save_path = intro_path
	_check(fresh.seen(), "spectrum_intro_flag_not_saved")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(intro_path))

	# 9) Vanguarda -> Colerica so no texto.
	_check(game.AuraSystem.display_name("Vanguarda") == "Colérica" and game._spectrum_key(3) == "vanguarda", "vanguarda_display")
	for raw in game._catalog_public_entries_for_tab(4):
		if String(Dictionary(raw).get("id", "")) == "vanguarda":
			game.unlocked_spectrum_ids["vanguarda"] = true
			_check(game._catalog_display_title(raw) == "Colérica", "catalog_vanguarda_title=%s" % game._catalog_display_title(raw))
	_check(String(game.AuraSystem.create("Vanguarda", 1).get("name", "")) == "Vanguarda", "vanguarda_internal_name_changed")

	# 6) Avarenta: saldo guardado de uma vez; gastar na loja baixa o saldo.
	game._start_game()
	game.mode = "game"
	_reset_unlocks()
	game.score = 0
	game._apply_score_delta(Tracker.HOARD_TARGET - 500)
	game._apply_score_delta(-3000)
	game._apply_score_delta(2000)
	_check(not _spectrum("avarento"), "spent_points_still_counted")
	_check(int(game.card_unlock_progress.get(Tracker.METRIC_HOARD, 0)) == Tracker.HOARD_TARGET - 500, "hoard_best=%s" % str(game.card_unlock_progress.get(Tracker.METRIC_HOARD, 0)))
	game._apply_score_delta(Tracker.HOARD_TARGET - int(game.score))
	_check(_spectrum("avarento"), "hoard_did_not_unlock_avarento")
	print("PROGRESSO avarento: %s" % game._spectrum_unlock_objective_text("avarento"))

	# 4) Desbloqueio antigo (regra velha) continua valendo, no save local e
	# no snapshot do servidor.
	_reset_unlocks()
	game.unlocked_manifestation_ids["gravitante"] = true
	game.card_unlock_progress["phase_reached"] = 4.0
	game._check_card_unlock_rules(false)
	_check(_unlocked("gravitante"), "old_local_unlock_lost")
	game._apply_player_progress_snapshot({"unlocked_manifestations": ["eletrica", "parasitica"], "progress": {"phase_reached": 6.0}}, false, true)
	_check(_unlocked("parasitica"), "old_server_unlock_lost")
	_check(not _unlocked("prismatica"), "snapshot_unlocked_prismatica_without_progress")
	game.unlocked_spectrum_ids["impulsiva"] = true
	game.unlocked_spectrum_ids["voraz"] = true
	game.unlocked_spectrum_ids["avarento"] = true
	game.card_unlock_progress["enemy_kills"] = 420.0
	game._check_card_unlock_rules(false)
	_check(_spectrum("impulsiva") and _spectrum("voraz") and _spectrum("avarento"), "old_spectrum_unlock_lost")
	game._apply_player_progress_snapshot({"unlocked_specters": ["impulsiva"], "progress": {}}, false, true)
	_check(_spectrum("impulsiva"), "old_server_impulsiva_lost")

	game.textures.clear()
	game.audio_streams.clear()
	game.free()
	game = null
	if failed:
		quit(1)
		return
	print("MANIFESTATION_UNLOCK_CHALLENGES_SMOKE_OK dodges=%d streak=%d hoard=%d" % [Tracker.DODGE_TARGET, Tracker.STREAK_TARGET, Tracker.HOARD_TARGET])
	quit(0)
