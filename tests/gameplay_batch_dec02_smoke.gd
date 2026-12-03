extends SceneTree

## Lote de ajustes de 2026-12-02:
##  1. missao "estabilizar a fenda": 6 capsulas, caindo perto do jogador,
##     evento mais frequente com a missao aberta e capsula mais resistente;
##  2. sair cedo da run nao repete mais o mesmo mapa (troca na sorte);
##  3. reroll na bancada da +4 s na fenda, ate +20 s por visita;
##  4. escalada da horda comeca 2 min mais tarde (5 min, relogio da partida);
##  5. dobro de inimigos depois do chefe: cristal bonus e item do Drop +50%;
##  6. Prismatica: 2,5 s invulneravel ao fim da Coroa Espectral;
##  7. roda de emojis removida por completo.

var game: Node
var failures: Array[String] = []


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error("GAMEPLAY_BATCH_DEC02_FAIL " + message)


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _fresh_run() -> void:
	game.startup_thanks_done = true
	game.run_tutorial_enabled = false
	game._start_game()
	if game._tutorial_active():
		game._finish_tutorial(false)
	game.set_process(false)
	game.mode = "game"
	game.is_multiplayer = false
	game.player_start_down_fall_timer = 0.0
	game.player_start_down_landing_timer = 0.0
	game.enemies.clear()
	game.enemy_bullets.clear()
	game.player_hp_max = 1000.0
	game.player_hp = 1000.0
	game.run_retry_invulnerability_timer = 0.0


func _run() -> void:
	await process_frame
	_fresh_run()
	_check_capsule_mission()
	_fresh_run()
	_check_map_swap_luck()
	_fresh_run()
	_check_reroll_time()
	_fresh_run()
	_check_horde_delay()
	_fresh_run()
	_check_doubled_rewards()
	_fresh_run()
	_check_prismatica_guard()
	_check_no_emoji_wheel()
	if failures.is_empty():
		print("GAMEPLAY_BATCH_DEC02_OK capsules=%d ring=%.0f-%.0f reroll=+%.0fs/max%.0fs horde_delay=%.0fmin crystal=%.0f%%/%.0f%% drop_x%.1f prism_guard=%.1fs emoji_wheel=removed" % [RTMerchantNpc.CAPSULES_REQUIRED, RTBargainCapsuleBalance.NEAR_RING_MIN, RTBargainCapsuleBalance.NEAR_RING_MAX, RTMerchantDimension.REROLL_BONUS_SECONDS, RTMerchantDimension.REROLL_BONUS_MAX_SECONDS, RTHordePressureController.GROWTH_DELAY_MINUTES, RTBossInterferenceRewards.CRYSTAL_CHANCE_COMMON * 100.0, RTBossInterferenceRewards.CRYSTAL_CHANCE_SPECIAL * 100.0, RTBossInterferenceRewards.DROP_ITEM_MULT, RTPrismaticaPostUltGuard.DURATION])
	else:
		printerr("GAMEPLAY_BATCH_DEC02_FAILED %d" % failures.size())
	game._set_initial_phase_bias(0, 0.0, false)
	game._cleanup_runtime_resources()
	root.remove_child(game)
	game.free()
	for i in range(3):
		await process_frame
	quit(0 if failures.is_empty() else 1)


# ------------------------------------------------------------ 1. capsulas

func _check_capsule_mission() -> void:
	_check(RTMerchantNpc.CAPSULES_REQUIRED == 6, "mission still asks %d capsules" % RTMerchantNpc.CAPSULES_REQUIRED)
	var npc: RTMerchantNpc = game._merchant_npc()
	npc.mission_offered = true
	npc.mission_done = false
	npc.capsules_saved = 0
	var max_reach: float = RTBargainCapsuleBalance.NEAR_RING_MAX + 1.0
	var spots: Array[Vector2] = [Vector2(400, 380), game.WORLD_SIZE * 0.5, game.WORLD_SIZE - Vector2(380, 360), Vector2(2700, 420)]
	for spot in spots:
		game.bargain_capsule.clear()
		game.bargain_capsule_pending_discount.clear()
		game.shop_bargain_discount_session.clear()
		game.player_pos = spot
		var event: Dictionary = game._spawn_bargain_capsule()
		var capsules: Array = Array(event.get("capsules", []))
		_check(capsules.size() == game.BARGAIN_CAPSULE_COUNT, "event spawned %d capsules" % capsules.size())
		for c in capsules:
			var pos: Vector2 = Vector2(c["pos"])
			_check(pos.distance_to(spot) <= max_reach, "capsule fell %.0f px from the player at %s" % [pos.distance_to(spot), str(spot)])
			_check(Rect2(game.BARGAIN_CAPSULE_SAFE_MARGIN, game.WORLD_SIZE - game.BARGAIN_CAPSULE_SAFE_MARGIN * 2.0).grow(1.0).has_point(pos), "capsule left the safe area")
	game.bargain_capsule.clear()
	# Evento volta mais cedo com a missao aberta.
	for i in range(20):
		var delay: float = RTBargainCapsuleBalance.next_check_delay(game)
		_check(delay >= RTBargainCapsuleBalance.MISSION_CHECK_INTERVAL_MIN and delay <= RTBargainCapsuleBalance.MISSION_CHECK_INTERVAL_MAX, "mission check delay %.0f" % delay)
	_check(game.BARGAIN_CAPSULE_MISSION_SPAWN_CHANCE >= 0.7, "mission spawn chance not raised")
	# Capsula mais resistente: ~17 golpes tipicos (antes ~9).
	var hit := 100.0
	var hp_max: float = RTBargainCapsuleBalance.max_hp(170.0, 1.0, hit)
	var capsule := {"hp": hp_max, "max_hp": hp_max, "shield": RTBargainCapsuleBalance.shield_for(hp_max), "shield_max": RTBargainCapsuleBalance.shield_for(hp_max)}
	var hits := 0
	while float(capsule["hp"]) > 0.0 and hits < 200:
		RTBargainCapsuleBalance.apply_hit(capsule, hit)
		hits += 1
	_check(hits >= 15, "capsule breaks in %d typical hits" % hits)
	# Seis sobreviventes fecham a missao.
	npc.on_capsules_saved(3, game.player_pos)
	npc.on_capsules_saved(3, game.player_pos)
	_check(npc.capsules_saved == 6 and npc.capsules_missing() == 0, "6 saved capsules did not close the count (%d)" % npc.capsules_saved)


# ------------------------------------------------------------ 2. troca de mapa

func _check_map_swap_luck() -> void:
	game.force_phase6_start = false
	game.forced_initial_phase = 0
	game.run_finalized_result = ""
	game.boss_dead = false
	game.time_alive = 12.0
	game.initial_phase_current_run = 6
	game.initial_phase_current_recorded = false
	game._set_initial_phase_bias(1, 1.0, false)
	game._record_initial_phase_attempt_before_new_run()
	_check(int(game.initial_phase_bias_target) == 0 and is_zero_approx(float(game.initial_phase_bias_strength)), "quick exit still biases the next map (%d %.2f)" % [int(game.initial_phase_bias_target), float(game.initial_phase_bias_strength)])
	var seen := {}
	for seed_value in range(1, 60):
		game.rng.seed = seed_value * 977 + 3
		seen[int(game._pick_initial_phase())] = true
	_check(seen.has(1) and seen.has(6), "initial map is not left to luck after a quick exit: %s" % str(seen.keys()))
	game.initial_phase_current_recorded = true


# ------------------------------------------------------------ 3. reroll

func _check_reroll_time() -> void:
	var dim: RTMerchantDimension = game._merchant_dimension()
	game._merchant_npc().mission_done = false
	game.score = 0
	_check(dim.enter(), "could not enter the workshop")
	var base_limit: float = dim.limit
	game.shop_rerolls = 1
	game.shop_cards = game._roll_shop_cards("open")
	game.shop_controller.reroll()
	_check(is_equal_approx(dim.limit, base_limit + RTMerchantDimension.REROLL_BONUS_SECONDS), "shop reroll did not add time (%.1f -> %.1f)" % [base_limit, dim.limit])
	for i in range(8):
		dim.on_shop_reroll()
	_check(is_equal_approx(dim.limit, base_limit + RTMerchantDimension.REROLL_BONUS_MAX_SECONDS), "reroll bonus ignored the cap (%.1f)" % (dim.limit - base_limit))
	dim.leave(false)
	_check(is_zero_approx(dim.on_shop_reroll()), "reroll outside the workshop gave time")
	_check(dim.enter(), "could not re-enter the workshop")
	_check(is_zero_approx(dim.reroll_bonus), "reroll bonus carried to the next visit")
	dim.leave(false)


# ------------------------------------------------------------ 4. horda

func _check_horde_delay() -> void:
	var horde: RTHordePressureController = game.enemy_manager.horde
	_check(is_equal_approx(RTHordePressureController.GROWTH_DELAY_MINUTES, 5.0), "horde delay is not 5 min")
	_check(RTHordePressureController.growth_for_minutes(5.0) == 0, "horde grows before 5 min")
	_check(RTHordePressureController.growth_for_minutes(7.0) > 0, "horde does not grow after 5 min")
	var dim: RTMerchantDimension = game._merchant_dimension()
	game.time_alive = 6.5 * 60.0
	dim.frozen_run_seconds = 0.0
	_check(horde.extra_enemies() > 0, "no growth at 6.5 min")
	# Tempo na oficina do Mercador nao conta para a escalada.
	dim.frozen_run_seconds = 2.0 * 60.0
	_check(horde.extra_enemies() == 0, "workshop time counted for the horde growth")
	dim.frozen_run_seconds = 0.0


# ------------------------------------------------------------ 5. dobro

func _check_doubled_rewards() -> void:
	var interference = game.enemy_manager.interference
	var rewards: RTBossInterferenceRewards = interference.rewards
	game._spawn_enemy(game.ENEMY_COMMON, game.player_pos + Vector2(500, 0))
	var common: Dictionary = game.enemies[-1]
	interference.doubled = false
	_check(is_zero_approx(rewards.crystal_chance(common)), "crystal bonus without doubled enemies")
	_check(not rewards.on_enemy_killed(common, game.player_pos + Vector2(300, 0), 50, 0.0), "crystal dropped without doubled enemies")
	interference.doubled = true
	interference._phase = int(game.current_phase)
	_check(interference.enemy_multiplier() == 2, "doubled state not active")
	_check(is_equal_approx(rewards.crystal_chance(common), RTBossInterferenceRewards.CRYSTAL_CHANCE_COMMON), "common crystal chance mismatch")
	var special := common.duplicate()
	special["type"] = game.ENEMY_STALKER
	_check(rewards.crystal_chance(special) > rewards.crystal_chance(common), "specials do not drop more crystals")
	var before: int = game._enemy_point_orbs().size()
	_check(rewards.on_enemy_killed(common, game.player_pos + Vector2(300, 0), 50, 0.0), "doubled kill did not drop the bonus crystal")
	var after: Array = game._enemy_point_orbs()
	_check(after.size() == before + 1, "bonus crystal orb missing")
	if not after.is_empty():
		var orb: Dictionary = after[-1]
		_check(bool(orb.get("large_prism_shard", false)) and int(orb.get("score_value", 0)) == 50, "bonus crystal has the wrong look/value")
	_check(not rewards.on_enemy_killed(common, game.player_pos, 50, 0.99), "roll above the chance still dropped")
	# Modo Drop (chip Corruptor Mercantil): chance de item +50%.
	var dm = game._drop_mode()
	var saved_mode: String = String(game.selected_run_mode)
	game.selected_run_mode = dm.MODE_DROP
	dm.pity_bonus = 0.0
	game.time_alive = 60.0
	interference.doubled = false
	var normal: float = dm.kill_drop_chance(common)
	interference.doubled = true
	var boosted: float = dm.kill_drop_chance(common)
	_check(is_equal_approx(boosted, normal * RTBossInterferenceRewards.DROP_ITEM_MULT), "drop mode chance not boosted (%.3f -> %.3f)" % [normal, boosted])
	game.selected_run_mode = saved_mode
	interference.doubled = false


# ------------------------------------------------------------ 6. Prismatica

func _check_prismatica_guard() -> void:
	game.manifestation_key = "prismatica"
	game.time_alive = 100.0
	game.prismatica_post_ult_guard.clear()
	game._spawn_secondary_prismatica()
	var sec: Dictionary = game._active_prismatica_secondary()
	_check(not sec.is_empty(), "prismatica ultimate did not start")
	game._finish_toggle_secondary(sec, "COROA ENCERRADA", Color.WHITE, false)
	game.manifestation_secondaries = game.manifestation_secondaries.filter(func(s): return float(s.get("life", 0.0)) > 0.0)
	_check(game._active_prismatica_secondary().is_empty(), "crown still active after finishing")
	_check(game._player_invulnerable(), "no invulnerability right after the crown")
	var hp: float = game.player_hp
	game._damage_player(50, "test_post_ult")
	_check(is_equal_approx(game.player_hp, hp), "took damage inside the 2.5 s window")
	game.time_alive += 2.4
	_check(game._player_invulnerable(), "window ended before 2.5 s")
	game.time_alive += 0.2
	_check(not game._player_invulnerable(), "window lasted more than 2.5 s")
	game._damage_player(50, "test_post_ult")
	_check(game.player_hp < hp, "damage blocked after the window")
	# Nova run com relogio zerado nao herda a janela.
	game.prismatica_post_ult_guard.start(500.0)
	game.time_alive = 1.0
	_check(not game.prismatica_post_ult_guard.active(game.time_alive), "a fresh run inherited the window")


# ------------------------------------------------------------ 7. roda de emojis

func _check_no_emoji_wheel() -> void:
	for method in ["_toggle_player_dance", "_draw_dance_wheel", "_draw_player_dance_emote", "_update_dance_state"]:
		_check(not game.has_method(method), "core still has %s" % method)
	for prop in ["dance_wheel_active", "dance_wheel_touch_index", "dance_wheel_start_pos", "dance_wheel_hold_timer", "player_dancing", "player_dance_timer"]:
		_check(not (prop in game), "core still has %s" % prop)
	_check(not ("dance" in Array(game._keyboard_action_order())), "dance is still a keyboard action")
	_check(String(RTKeyboardBindingDefaults.defaults().get("dance", "")) == "", "legacy dance slot still has a key")
	var needles: Array[String] = ["dance_wheel", "player_dancing", "player_dance_timer", "_toggle_player_dance", "DANCA / EMOTE", "DANCA PRISMATICA", "\U0001F483"]
	for path in _gd_files("res://scripts"):
		var text := FileAccess.get_file_as_string(path)
		for needle in needles:
			_check(text.find(needle) < 0, "%s still references %s" % [path, needle])


func _gd_files(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		var full := dir_path.path_join(name)
		if dir.current_is_dir():
			if not name.begins_with("."):
				out.append_array(_gd_files(full))
		elif name.ends_with(".gd"):
			out.append(full)
		name = dir.get_next()
	return out
