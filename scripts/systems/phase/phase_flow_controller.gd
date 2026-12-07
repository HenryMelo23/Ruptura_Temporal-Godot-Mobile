extends RefCounted

var core: Node


func configure(p_core: Node) -> void:
	core = p_core


func phase_region_name(phase: int) -> String:
	return String({
		1: "RUINAS COSMICAS",
		2: "FENDA GLACIAL",
		3: "CATEDRAL DO ESGOTO",
		4: "CORACAO DO NEXO",
		5: "MENTE DA UMBRA",
		6: "CHAGA DE AMBAR",
		7: "CINZAS DA RUPTURA",
		8: "SERTAO DAS TARTARUGAS",
		9: "CRIPTA DE SEDA",
		10: "BAILAO DA DONA BOLETA",
	}.get(phase, "REGIAO DESCONHECIDA"))


func _pick_initial_phase() -> int:
	if core.experimental_phase_active:
		return core.experimental_phase_controller.active_phase
	var forced_phase: = _sanitize_forced_initial_phase(core.forced_initial_phase)
	if core.force_phase6_start and forced_phase == 0:
		forced_phase = 6
	if forced_phase > 0:
		return forced_phase
	if core.INITIAL_PHASE_ROLL_POOL.is_empty():
		return 1
	var bias_target: = _sanitize_initial_phase_bias_target(core.initial_phase_bias_target)
	if bias_target > 0 and core.rng.randf() <= clampf(core.initial_phase_bias_strength, 0.0, 1.0):
		return bias_target
	var index: int = core.rng.randi_range(0, core.INITIAL_PHASE_ROLL_POOL.size() - 1)
	return int(core.INITIAL_PHASE_ROLL_POOL[index])


func _sanitize_initial_phase_bias_target(phase: int) -> int:
	return phase if phase in core.INITIAL_PHASE_ROLL_POOL else 0


func _sanitize_forced_initial_phase(phase: int) -> int:
	return phase if phase >= 1 and phase <= 10 else 0


func _forced_initial_phase_label() -> String:
	var phase: = _sanitize_forced_initial_phase(core.forced_initial_phase)
	return "AUTO" if phase == 0 else phase_region_name(phase)


func _begin_initial_phase_tracking(phase: int) -> void:
	if core.experimental_phase_active:
		core.run_initial_phase = 0
		core.run_phase6_completed = false
		_reset_dimension_route_state()
		core.initial_phase_current_run = 0
		core.initial_phase_current_recorded = true
		return
	var initial_phase: = _sanitize_initial_phase_bias_target(phase)
	core.run_initial_phase = initial_phase
	core.run_phase6_completed = false
	_reset_dimension_route_state()
	if initial_phase > 0:
		for next_phase in Array(core.DIMENSION_START_ROUTES.get(initial_phase, [])):
			core.dimension_route_queue.append(int(next_phase))
		# Proxima run comeca pelo outro inicio (1 <-> 6). Sair rapido repete o mesmo.
		_set_initial_phase_bias(6 if initial_phase == 1 else 1, 1.0)
	elif phase >= 1 and phase <= 10 and phase != core.DIMENSION_FINAL_PHASE:
		# Inicio forcado (dev/QA) fora de 1/6: segue a rota padrao sem a fase inicial.
		for next_phase in [1, 2, 6, 3, 4]:
			if next_phase != phase:
				core.dimension_route_queue.append(next_phase)
	core.initial_phase_current_run = initial_phase
	core.initial_phase_current_recorded = initial_phase == 0


func _reset_dimension_route_state() -> void:
	core.dimension_route_queue.clear()
	core.dimension_route_farm_cycles = 0
	core.dimension_route_completed_count = 0
	core.dimension_route_last_phase = 0
	core.run_extracted = false


func _set_initial_phase_bias(target_phase: int, strength: float, persist: = true) -> void:
	core.initial_phase_bias_target = _sanitize_initial_phase_bias_target(target_phase)
	core.initial_phase_bias_strength = clampf(strength, 0.0, 1.0) if core.initial_phase_bias_target > 0 else 0.0
	if persist:
		core._save_config()


func _record_initial_phase_attempt_before_new_run() -> void:
	if core.initial_phase_current_recorded:
		return
	var phase: = _sanitize_initial_phase_bias_target(core.initial_phase_current_run)
	if phase == 0:
		core.initial_phase_current_recorded = true
		return
	if core.run_finalized_result != "":
		core.initial_phase_current_recorded = true
		return
	# 02/12: sair cedo para trocar de mapa nao e mais punido (antes forcava o
	# MESMO mapa na proxima run). Agora a troca fica na sorte: o vies de
	# alternancia 1<->6 armado no inicio da run e desfeito e o sorteio e 50/50.
	if core.time_alive > 0.0 and core.time_alive <= core.INITIAL_PHASE_QUICK_EXIT_TIME and not core.boss_dead:
		_set_initial_phase_bias(0, 0.0)
	core.initial_phase_current_recorded = true


func _record_initial_phase_completed(phase: int) -> void:
	var completed_phase: = _sanitize_initial_phase_bias_target(phase)
	if completed_phase == 0 or completed_phase != _sanitize_initial_phase_bias_target(core.run_initial_phase):
		return
	_set_initial_phase_bias(6 if completed_phase == 1 else 1, 1.0)
	core.initial_phase_current_recorded = true


func _core_next_phase_after_boss(phase: int) -> int:
	_record_initial_phase_completed(phase)
	if phase == 6:
		core.run_phase6_completed = true
	return 0


func _next_phase_after_boss(phase: int) -> int:
	if core.experimental_phase_active:
		return 0
	if phase == core.DIMENSION_FINAL_PHASE:
		return 0
	_core_next_phase_after_boss(phase)
	if not core.dimension_route_queue.is_empty():
		return int(core.dimension_route_queue[0])
	return 0


func _consume_next_phase_after_boss(phase: int) -> int:
	if core.experimental_phase_active:
		return 0
	if phase == core.DIMENSION_FINAL_PHASE:
		return 0
	_core_next_phase_after_boss(phase)
	if not core.dimension_route_queue.is_empty():
		return int(core.dimension_route_queue.pop_front())
	return 0


func _commit_final_phase_victory_cleanup(phase: int) -> bool:
	if core.experimental_phase_active and core.run_finalized_result == "Vitoria":
		core.phase_fragment.clear()
		core.pending_phase = 0
		core.phase_transition_timer = 0.0
		return true
	if phase != core.DIMENSION_FINAL_PHASE or core.run_finalized_result != "Vitoria":
		return false
	core.phase_fragment.clear()
	core.pending_phase = 0
	core.phase_transition_timer = 0.0
	core.dimension_route_queue.clear()
	return true


func _register_dimension_phase_completed(phase: int) -> void:
	if phase == core.DIMENSION_FINAL_PHASE:
		return
	core.dimension_route_completed_count += 1
	core.dimension_route_last_phase = phase


func _should_offer_dimension_choice_after_boss(phase: int) -> bool:
	if core.experimental_phase_active:
		return false
	if phase == core.DIMENSION_FINAL_PHASE:
		return false
	# Rota fixa acabou (depois do 4) ou o ciclo de farm acabou: 5 x continuar farmando.
	return core.dimension_route_completed_count >= core.DIMENSION_CYCLE_LENGTH \
		and core.dimension_route_queue.is_empty()


func _dimension_extraction_available() -> bool:
	return core.dimension_route_completed_count > 0 and core.dimension_route_completed_count % core.DIMENSION_EXTRACTION_INTERVAL == 0


func _roll_dimension_route(count: int, last_phase: int, excluded: Array = [], pool: Array = []) -> Array[int]:
	var route: Array[int] = []
	var candidates: Array[int] = []
	for phase in (pool if not pool.is_empty() else core.DIMENSION_ROUTE_POOL):
		if phase == core.DIMENSION_FINAL_PHASE or phase in excluded:
			continue
		candidates.append(phase)
	if candidates.size() > 1 and last_phase in candidates:
		candidates.erase(last_phase)
		candidates.append(last_phase)
	for _index in range(mini(maxi(0, count), candidates.size())):
		var upper_bound: int = candidates.size() - 2 if candidates.size() > 1 and candidates.back() == last_phase else candidates.size() - 1
		var chosen_index: int = core.rng.randi_range(0, maxi(0, upper_bound))
		var chosen: int = candidates.pop_at(chosen_index)
		route.append(chosen)
	return route


## Novo ciclo: Floresta (7) e depois 3 sorteadas de DIMENSION_FARM_POOL, sem repetir.
## Em multiplayer o lider sorteia uma vez e manda junto da acao ("farm:2,9,1"), entao
## todos os jogadores seguem a MESMA rota.
func _begin_farm_dimension_cycle(route: Array = []) -> int:
	core.dimension_route_farm_cycles += 1
	var clean: Array[int] = _sanitize_farm_route(route)
	core.dimension_route_queue = clean if not clean.is_empty() else _roll_farm_route()
	return core.DIMENSION_FARM_ENTRY_PHASE


func _roll_farm_route() -> Array[int]:
	return _roll_dimension_route(core.DIMENSION_FARM_RANDOM_COUNT, core.dimension_route_last_phase, [core.DIMENSION_FARM_ENTRY_PHASE, core.DIMENSION_FINAL_PHASE], core.DIMENSION_FARM_POOL)


func _sanitize_farm_route(route: Array) -> Array[int]:
	var out: Array[int] = []
	for value in route:
		var phase: int = int(value)
		if phase in core.DIMENSION_FARM_POOL and not out.has(phase):
			out.append(phase)
	if out.size() != core.DIMENSION_FARM_RANDOM_COUNT:
		out.clear()
	return out


func _farm_action_with_route() -> String:
	var parts: PackedStringArray = []
	for phase in _roll_farm_route():
		parts.append(str(phase))
	return "farm:" + ",".join(parts)


func _farm_route_from_action(action: String) -> Array:
	var out: Array = []
	if not action.begins_with("farm:"):
		return out
	for part in action.substr(5).split(",", false):
		out.append(int(part))
	return out


func _complete_dimension_extraction() -> void:
	core.phase_fragment.clear()
	core.run_extracted = true
	core._stop_battle_music_for_screen_transition()
	core._add_text("EXTRACAO TEMPORAL", core.player_pos + Vector2(0, -118), Color(0.88, 1.0, 0.92), 2.4, 30)
	core._add_text("LINHA DO TEMPO ROMPIDA", core.player_pos + Vector2(0, -154), Color(1.0, 0.65, 0.22), 2.8, 24)
	core._finalize_run_report("Extracao")
	core.mode = "victory"


func _phase1_is_after_phase6() -> bool:
	return core.current_phase == 1 and int(core.run_initial_phase) == 6 and bool(core.run_phase6_completed)


func _apply_initial_phase_setup(phase: int, multiplayer_enemy_hp_scale: float = 1.0) -> void:
	var scaled_enemy_hp: float = core.ENEMY_BASE_HP * (multiplayer_enemy_hp_scale if core.is_multiplayer else 1.0)
	core._reset_boss_party_scaling_context(phase)
	if phase == 10:
		_setup_baile(scaled_enemy_hp)
		core._add_text("INICIO: BAILAO DA DONA BOLETA", core.player_pos + Vector2(0, -112), core.boss_title_color, 2.2, 28)
		return
	if phase == 9:
		_setup_cripta(scaled_enemy_hp)
		core._add_text("INICIO: CRIPTA DE SEDA", core.player_pos + Vector2(0, -112), core.boss_title_color, 2.2, 28)
		return
	if phase == 8:
		_setup_sertao(scaled_enemy_hp)
		core._add_text("INICIO: SERTAO DAS TARTARUGAS", core.player_pos + Vector2(0, -112), core.boss_title_color, 2.2, 28)
		return
	if phase == 7:
		core.enemy_base_hp = scaled_enemy_hp * 1.18
		core.enemy_speed_base = core.ENEMY_BASE_SPEED * 1.08
		core.boss_ready = false
		core.boss_hp_max = 0.0
		core.boss_hp = 0.0
		core.boss_name = "FENIX"
		core.boss_title_color = Color(1.0, 0.38, 0.18)
		core.next_larapio_spawn_time = INF
		core._spawn_enemy(core.ENEMY_CINERIDO, core._spawn_point_on_edge())
		core._add_text("INICIO: CINZAS DA RUPTURA", core.player_pos + Vector2(0, -112), core.boss_title_color, 2.2, 28)
		return
	if phase == 6:
		core.enemy_base_hp = scaled_enemy_hp
		core.enemy_speed_base = core.ENEMY_BASE_SPEED
		core.boss_hp_max = core._boss_hp_for_phase(6)
		core.boss_hp = core.boss_hp_max
		core.boss_pos = Vector2(core.WORLD_SIZE.x + 220.0, core.WORLD_SIZE.y * 0.36)
		core.boss1_walk_previous_pos = core.boss_pos
		core.boss_name = "MATRIARCA DA CHAGA"
		core.boss_title_color = Color(1.0, 0.64, 0.18)
		core.next_larapio_spawn_time = INF
		core._spawn_enemy(core.ENEMY_LODARIO, core._spawn_point_on_edge())
		core._add_text("INICIO: CHAGA DE AMBAR", core.player_pos + Vector2(0, -112), core.boss_title_color, 2.2, 28)
		return
	if phase == 5:
		core.enemy_base_hp = scaled_enemy_hp * 4.15
		core.enemy_speed_base = core.ENEMY_BASE_SPEED * 1.24
		core.boss_hp_max = core._boss_hp_for_phase(5)
		core.boss_hp = core.boss_hp_max
		core.boss_name = "UMBRA"
		core.boss_title_color = Color(0.42, 1.0, 0.55)
		# Mente da Umbra: sem inimigos comuns nem mini chefe. A cena de chegada
		# (RTUmbraIntro) leva direto para a UMBRA.
		core.next_larapio_spawn_time = INF
		core._load_umbra_mobile_memory()
		core._umbra_intro().reset_for_phase()
		core._add_text("INICIO: MENTE DA UMBRA", core.player_pos + Vector2(0, -112), core.boss_title_color, 2.2, 28)
		return
	if phase == 4:
		core.enemy_base_hp = scaled_enemy_hp * 2.75
		core.enemy_speed_base = core.ENEMY_BASE_SPEED * 1.18
		core.boss_hp_max = core._boss_hp_for_phase(4)
		core.boss_hp = core.boss_hp_max
		core.boss_name = "NEXO ANFIBIO"
		core.boss_title_color = Color(1.0, 0.76, 0.18)
		core.next_larapio_spawn_time = core._larapio_base_spawn_time()
		core._spawn_enemy(core._choose_phase4_enemy_type(), core._spawn_point_on_edge())
		core._spawn_enemy(core._choose_phase4_enemy_type(), core._spawn_point_on_edge())
		core._add_text("INICIO: CORACAO DO NEXO", core.player_pos + Vector2(0, -112), core.boss_title_color, 2.2, 28)
		return
	if phase == 3:
		core.enemy_base_hp = scaled_enemy_hp * 2.05
		core.enemy_speed_base = core.ENEMY_BASE_SPEED * 1.12
		core.boss_hp_max = core._boss_hp_for_phase(3)
		core.boss_hp = core.boss_hp_max
		core.boss_name = "PAI-RATO"
		core.boss_title_color = Color(0.72, 0.92, 0.24)
		core.next_larapio_spawn_time = core._larapio_base_spawn_time()
		core._spawn_enemy(core.ENEMY_COMMON, core._spawn_point_on_edge())
		core._spawn_enemy(core.ENEMY_COMMON, core._spawn_point_on_edge())
		core._add_text("INICIO: CATEDRAL DO ESGOTO", core.player_pos + Vector2(0, -112), core.boss_title_color, 2.2, 28)
		return
	if phase == 2:
		core.enemy_base_hp = scaled_enemy_hp * 1.65
		core.enemy_speed_base = core.ENEMY_BASE_SPEED * 1.08
		core.boss_hp_max = core._boss_hp_for_phase(2)
		core.boss_hp = core.boss_hp_max
		core.boss_name = "SENTINELA GLACIAL"
		core.boss_title_color = Color(0.5, 0.86, 1.0)
		core.next_larapio_spawn_time = core._larapio_base_spawn_time()
		core._spawn_enemy(core.ENEMY_COMMON, core._spawn_point_on_edge())
		core._spawn_enemy(core.ENEMY_COMMON, core._spawn_point_on_edge())
		core._add_text("INICIO: FENDA GLACIAL", core.player_pos + Vector2(0, -112), core.boss_title_color, 2.2, 28)
		return
	core.enemy_base_hp = scaled_enemy_hp
	core.enemy_speed_base = core.ENEMY_BASE_SPEED
	core.boss_hp_max = core.BOSS_BASE_HP
	core.boss_hp = core.boss_hp_max
	core.boss_pos = Vector2(1240, 410)
	core.boss1_walk_previous_pos = core.boss_pos
	core.boss_name = "CARANGUEJO COSMICO GIGANTE"
	core.boss_title_color = Color(1.0, 0.52, 0.16)
	core.next_larapio_spawn_time = core.time_alive + core._larapio_spawn_delay()
	core._spawn_enemy(core.ENEMY_COMMON, core._spawn_point_on_edge())


func _advance_to_phase(phase: int) -> void:
	var rain_should_become_snow = phase == 2 and core.boss1_rain_active and core.weather_kind == "rain"
	var carried_enemy_hp: float = max(float(core.enemy_base_hp), core.ENEMY_BASE_HP)
	var carried_enemy_speed: float = max(float(core.enemy_speed_base), core.ENEMY_BASE_SPEED)
	var cycle_hp_mult := 1.0 + float(core.dimension_route_farm_cycles) * 0.32
	var cycle_speed_mult := 1.0 + float(core.dimension_route_farm_cycles) * 0.055
	var previous_enemy_cap: int = core._enemy_limit()
	core.current_phase = phase
	core.experimental_phase_controller.begin_definitive_phase(phase)
	core.camera_follow_initialized = false
	core._prepare_phase_texture_assets(phase)
	core.pending_phase = 0
	core.phase_started_at = core.time_alive
	core.enemy_manager.prepare_phase_density_carry(previous_enemy_cap)
	core.enemy_manager.prepare_phase_special_pacing()
	if core.is_multiplayer and core._is_world_authority():
		core._confirm_card_unlock_progress_for_active_players("phase_reached", float(phase), true)
	else:
		core._set_card_unlock_progress_max("phase_reached", float(phase))
	if core.mode != "phase_transition":
		core.mode = "game"
	core._play_phase_music()
	if core.mode != "phase_transition":
		core.phase_transition_timer = 0.0
	core.phase_fragment.clear()
	core._dimension_rupture().on_phase_entered(phase)
	core.player_pos = core.PLAYER_START
	core.petro_pos = core.player_pos + Vector2(-64, 32)
	core.spawn_timer = 0.0
	core.last_attack_time = -10.0
	core.last_skill_time = -10.0
	core.last_dash_time = -10.0
	core.last_secondary_time = -999.0
	core.last_damage_time = -10.0
	core.boss_wave_slow_timer = 0.0
	core.miasma_eel_slow_timer = 0.0
	core.miasma_eel_slow_stacks = 0
	core.pustule_spit_slow_timer = 0.0
	core.pustule_spit_slow_grace_timer = 0.0
	core.player_silence_timer = 0.0
	core.boss_parasite_seeds = 0
	core.boss_parasite_mark_time = 0.0
	core.damage_flash_timer = 0.0
	core.hud_feedback.reset(core)
	core.low_health_heartbeat_timer = 0.0
	core.low_health_heartbeat_double = false
	core.secondary_drain_flash_timer = 0.0
	core.screen_shake_timer = 0.0
	core.screen_shake_strength = 0.0
	core.lacerante_preparing = false
	core.lacerante_prepare_stage = 0
	core.lacerante_prepare_frame = 0
	core.lacerante_prepare_timer = 0.0
	core.lacerante_prepare_dir = core.last_facing if core.last_facing.length() > 0.05 else Vector2.RIGHT
	core.forced_shop_timer = -1.0
	core.forced_shop_triggered = false
	core.shop_rift_controller.on_phase_changed()
	core.next_forced_shop_time = max(0.0, core.shop_auto_interval - core.shop_auto_elapsed) if core.shop_auto_enabled else INF
	core.shop_opening_timer = 0.0
	core.shop_opening_forced = false
	core.boss_ready = true
	core.boss_call_timer = -1.0
	core.boss_active = false
	core.boss_dead = false
	core._reset_boss_party_scaling_context(phase)
	core.boss_phase = 0.0
	core.boss_attack_timer = 0.0
	core.boss_entry_timer = 0.0
	core.boss_stage_timer = 0.0
	core.boss_stage_approaching = false
	core.boss_stage_60_done = false
	core.boss_stage_40_done = false
	core.boss_stage_30_done = false
	core.boss_attacks.clear()
	core.boss_transition_waves.clear()
	core._reset_boss1_rewind_state()
	core.boss_empurrou_player = false
	core.larapio_spawned = false
	core.next_larapio_spawn_time = core._larapio_base_spawn_time()
	core.alert_stalker_done = false
	core.alert_projector_done = false
	core.alert_crystal_done = false
	core.alert_agglomerator_done = false
	core.alert_curater_done = false
	core.event_alert_text = ""
	core.event_alert_timer = 0.0
	core.event_alert_seed = 0
	core.insane_echo_visuals.clear()
	core.rational_trail_points.clear()
	core.rational_trail_sample_timer = 0.0
	core.rational_dilation_flash = 0.0
	core._clear_attack_lock()
	if bool(core.sineiro_boreal_state.get("active", false)):
		core.sineiro_boreal_controller.cleanup("phase_transition")
	core.enemies.clear()
	core.bullets.clear()
	core.remote_bullets.clear()
	core.enemy_bullets.clear()
	core.eletrica_waves.clear()
	core.eletrica_chains.clear()
	core.eletrica_recoil_velocity = Vector2.ZERO
	core.larapio_coin_drops.clear()
	core.shockwaves.clear()
	core.effects.clear()
	core.heal_orbs.clear()
	core.slashes.clear()
	core.prisms.clear()
	core.orbitals.clear()
	core.gravitante_vfx_events.clear()
	core.seed_links.clear()
	core.parasite_spit_zones.clear()
	core._parasitica().clear_all()
	core.manifestation_secondaries.clear()
	core._reset_advanced_manifestation_state()
	core._reset_arauto_state(true)
	core._reset_phase3_state()
	core._reset_phase4_state()
	core._reset_phase5_state()
	core._reset_phase6_state()
	if phase == 1:
		core._clear_environment_weather(true)
	elif rain_should_become_snow:
		core._convert_rain_to_snow()
	elif phase != 2:
		core._clear_environment_weather(true)
	if core.current_phase == 6:
		core.enemy_base_hp = max(carried_enemy_hp, core.ENEMY_BASE_HP * cycle_hp_mult)
		core.enemy_speed_base = max(carried_enemy_speed, core.ENEMY_BASE_SPEED * cycle_speed_mult)
		core.boss_hp_max = core._boss_hp_for_phase(6)
		core.boss_hp = core.boss_hp_max
		core.boss_name = "MATRIARCA DA CHAGA"
		core.boss_title_color = Color(1.0, 0.64, 0.18)
		core._spawn_enemy(core.ENEMY_LODARIO, core._spawn_point_on_edge())
		core._spawn_enemy(core.ENEMY_LODARIO, core._spawn_point_on_edge())
		core._add_text("CHAGA DE AMBAR", core.player_pos + Vector2(0, -110), core.boss_title_color, 2.4, 30)
	elif core.current_phase == 10:
		_setup_baile(max(carried_enemy_hp, core.ENEMY_BASE_HP * 1.3 * cycle_hp_mult))
		core._add_text("BAILAO DA DONA BOLETA", core.player_pos + Vector2(0, -110), core.boss_title_color, 2.4, 30)
		core._add_text("dance no ritmo", core.player_pos + Vector2(0, -76), Color(1.0, 0.7, 0.9), 2.4, 18)
	elif core.current_phase == 9:
		_setup_cripta(max(carried_enemy_hp, core.ENEMY_BASE_HP * 1.3 * cycle_hp_mult))
		core._add_text("CRIPTA DE SEDA", core.player_pos + Vector2(0, -110), core.boss_title_color, 2.4, 30)
		core._add_text("nao olhe so para a frente", core.player_pos + Vector2(0, -76), Color(0.85, 0.85, 0.95), 2.4, 18)
	elif core.current_phase == 8:
		_setup_sertao(max(carried_enemy_hp, core.ENEMY_BASE_HP * 1.3 * cycle_hp_mult))
		core.enemy_speed_base = max(carried_enemy_speed, core.ENEMY_BASE_SPEED * cycle_speed_mult)
		core._add_text("SERTAO DAS TARTARUGAS", core.player_pos + Vector2(0, -110), core.boss_title_color, 2.4, 30)
		core._add_text("aqui o tempo anda devagar", core.player_pos + Vector2(0, -76), Color(1.0, 0.9, 0.7), 2.4, 18)
	elif core.current_phase == 7:
		core.enemy_base_hp = max(carried_enemy_hp, core.ENEMY_BASE_HP * 1.18 * cycle_hp_mult)
		core.enemy_speed_base = max(carried_enemy_speed, core.ENEMY_BASE_SPEED * 1.08 * cycle_speed_mult)
		core.boss_ready = false
		core.boss_hp_max = 0.0
		core.boss_hp = 0.0
		core.boss_name = "FENIX"
		core.boss_title_color = Color(1.0, 0.38, 0.18)
		core.next_larapio_spawn_time = INF
		core._spawn_enemy(core.ENEMY_CINERIDO, core._spawn_point_on_edge())
		core._spawn_enemy(core.ENEMY_CINERIDO, core._spawn_point_on_edge())
		core._add_text("CINZAS DA RUPTURA", core.player_pos + Vector2(0, -110), core.boss_title_color, 2.4, 30)
	elif core.current_phase == 5:
		core.enemy_base_hp = max(carried_enemy_hp, core.ENEMY_BASE_HP * 4.15 * cycle_hp_mult)
		core.enemy_speed_base = max(carried_enemy_speed, core.ENEMY_BASE_SPEED * 1.24 * cycle_speed_mult)
		core.boss_hp_max = core._boss_hp_for_phase(5)
		core.boss_hp = core.boss_hp_max
		core.boss_name = "UMBRA"
		core.boss_title_color = Color(0.42, 1.0, 0.55)
		core._load_umbra_mobile_memory()
		core.next_larapio_spawn_time = INF
		core.experimental_boss_altar_authorized = true
		core.experimental_boss_altar_used = true
		core._umbra_intro().reset_for_phase()
		core._add_text("MENTE DA UMBRA", core.player_pos + Vector2(0, -110), core.boss_title_color, 2.4, 30)
	elif core.current_phase == 4:
		core.enemy_base_hp = max(carried_enemy_hp, core.ENEMY_BASE_HP * 2.75 * cycle_hp_mult)
		core.enemy_speed_base = max(carried_enemy_speed, core.ENEMY_BASE_SPEED * 1.18 * cycle_speed_mult)
		core.boss_hp_max = core._boss_hp_for_phase(4)
		core.boss_hp = core.boss_hp_max
		core.boss_name = "NEXO ANFIBIO"
		core.boss_title_color = Color(1.0, 0.76, 0.18)
		core._spawn_enemy(core._choose_phase4_enemy_type(), core._spawn_point_on_edge())
		core._spawn_enemy(core._choose_phase4_enemy_type(), core._spawn_point_on_edge())
		core._add_text("CORACAO DO NEXO", core.player_pos + Vector2(0, -110), core.boss_title_color, 2.4, 30)
	elif core.current_phase == 3:
		core.enemy_base_hp = max(carried_enemy_hp, core.ENEMY_BASE_HP * 2.05 * cycle_hp_mult)
		core.enemy_speed_base = max(carried_enemy_speed, core.ENEMY_BASE_SPEED * 1.12 * cycle_speed_mult)
		core.boss_hp_max = core._boss_hp_for_phase(3)
		core.boss_hp = core.boss_hp_max
		core.boss_name = "PAI-RATO"
		core.boss_title_color = Color(0.72, 0.92, 0.24)
		core._spawn_enemy(core.ENEMY_COMMON, core._spawn_point_on_edge())
		core._spawn_enemy(core.ENEMY_COMMON, core._spawn_point_on_edge())
		core._add_text("CATEDRAL DO ESGOTO", core.player_pos + Vector2(0, -110), core.boss_title_color, 2.4, 30)
	elif core.current_phase == 2:
		core.enemy_base_hp = max(carried_enemy_hp, core.ENEMY_BASE_HP * 1.65 * cycle_hp_mult)
		core.enemy_speed_base = max(carried_enemy_speed, core.ENEMY_BASE_SPEED * 1.08 * cycle_speed_mult)
		core.boss_hp_max = core._boss_hp_for_phase(2)
		core.boss_hp = core.boss_hp_max
		core.boss_name = "SENTINELA GLACIAL"
		core.boss_title_color = Color(0.5, 0.86, 1.0)
		core._spawn_enemy(core.ENEMY_COMMON, core._spawn_point_on_edge())
		core._spawn_enemy(core.ENEMY_COMMON, core._spawn_point_on_edge())
		core._add_text("FENDA GLACIAL", core.player_pos + Vector2(0, -110), core.boss_title_color, 2.4, 30)
	else:
		var secondary_phase1: = _phase1_is_after_phase6()
		core.enemy_base_hp = max(carried_enemy_hp, core.ENEMY_BASE_HP * (1.12 if secondary_phase1 else 1.0) * cycle_hp_mult)
		core.enemy_speed_base = max(carried_enemy_speed, core.ENEMY_BASE_SPEED * (1.03 if secondary_phase1 else 1.0) * cycle_speed_mult)
		core.boss_hp_max = core.BOSS_BASE_HP
		core.boss_hp = core.boss_hp_max
		core.boss_name = "CARANGUEJO COSMICO GIGANTE"
		core.boss_title_color = Color(1.0, 0.52, 0.16)
		core.next_larapio_spawn_time = core.time_alive + core._larapio_spawn_delay()
		core._spawn_enemy(core.ENEMY_COMMON, core._spawn_point_on_edge())
		core._add_text("RUINAS COSMICAS" if not secondary_phase1 else "RUINAS REABERTAS", core.player_pos + Vector2(0, -110), core.boss_title_color, 2.4, 30)
	core._spawn_phase_point_crystals_for_phase(phase)


func _setup_sertao(enemy_hp: float) -> void:
	core.enemy_base_hp = enemy_hp
	core.enemy_speed_base = core.ENEMY_BASE_SPEED
	core.boss_hp_max = core._boss_hp_for_phase(8)
	core.boss_hp = core.boss_hp_max
	core.boss_name = "CASCO-DE-SOL"
	core.boss_title_color = Color(1.0, 0.78, 0.3)
	core.next_larapio_spawn_time = INF
	core.sertao_controller.reset()
	core.boss8_controller.reset()
	core._spawn_enemy(core.sertao_controller.JABUTI, core._spawn_point_on_edge())
	core._spawn_enemy(core.sertao_controller.JABUTI, core._spawn_point_on_edge())


func _setup_cripta(enemy_hp: float) -> void:
	core.enemy_base_hp = enemy_hp
	core.enemy_speed_base = core.ENEMY_BASE_SPEED
	core.boss_hp_max = core._boss_hp_for_phase(9)
	core.boss_hp = core.boss_hp_max
	core.boss_name = "MATRIARCA DOS OITO OLHOS"
	core.boss_title_color = Color(1.0, 0.3, 0.35)
	core.next_larapio_spawn_time = INF
	core.cripta_controller.reset()
	core.boss9_controller.reset()
	core._spawn_enemy(core.cripta_controller.LOBO, core._spawn_point_on_edge())


func _setup_baile(enemy_hp: float) -> void:
	core.enemy_base_hp = enemy_hp
	core.enemy_speed_base = core.ENEMY_BASE_SPEED
	core.boss_hp_max = core._boss_hp_for_phase(10)
	core.boss_hp = core.boss_hp_max
	core.boss_name = "DONA BOLETA"
	core.boss_title_color = Color(1.0, 0.36, 0.72)
	core.next_larapio_spawn_time = INF
	core.baile_controller.reset()
	core.boss10_controller.reset()
	core.boss10_controller.mode = "idle"
	core._spawn_enemy(core.baile_controller.MONARCA, core._spawn_point_on_edge())
	core._spawn_enemy(core.baile_controller.MONARCA, core._spawn_point_on_edge())


func _clear_phase_mp_request() -> void:
	core.phase_mp_request_timer = 0.0
	core.phase_mp_request_incoming = false
	core.phase_mp_request_outgoing = false
	core.phase_mp_target = 0
	core.phase_mp_action = "phase"
	core.phase_mp_vote_count = 0
	core.phase_mp_expected_count = 1
	core.buttons.erase("phase_mp_accept")


func _start_phase_mp_request_overlay(incoming: bool, target_phase: int, action: String = "phase", vote_count: int = 1, expected_count: int = 2) -> void:
	core.phase_mp_request_timer = core.PHASE_MP_REQUEST_TIME
	core.phase_mp_request_incoming = incoming
	core.phase_mp_request_outgoing = not incoming
	core.phase_mp_target = target_phase
	core.phase_mp_action = action
	core.phase_mp_vote_count = vote_count
	core.phase_mp_expected_count = maxi(1, expected_count)


func _phase_mp_request_visible() -> bool:
	return core.is_multiplayer and core.mode == "game" and core.phase_mp_request_timer > 0.0 and (core.phase_mp_request_incoming or core.phase_mp_request_outgoing)


func _update_phase_mp_request(delta: float) -> void:
	if not _phase_mp_request_visible():
		return
	core.phase_mp_request_timer = maxf(0.0, core.phase_mp_request_timer - delta)
	if core.phase_mp_request_timer <= 0.0:
		_clear_phase_mp_request()


func _request_phase_mp_consensus(target_phase: int, action: String = "phase") -> void:
	if target_phase <= 0 and action == "phase":
		return
	if not core._run_choice().multiplayer_ready():
		if float(core.phase_fragment.get("choice_warn_cd", 0.0)) <= 0.0:
			core._add_text("AGUARDANDO ESCOLHA DA EQUIPE", core.player_pos + Vector2(-140, -90), Color(1.0, 0.85, 0.35), 1.0, 16)
			core.phase_fragment["choice_warn_cd"] = 1.2
		return
	if core.phase_mp_request_outgoing and core.phase_mp_target == target_phase and core.phase_mp_action == action:
		return
	_start_phase_mp_request_overlay(false, target_phase, action, 1, core._active_run_player_count())
	if core._shop_rpc_available():
		core.rpc("_rpc_request_phase_transfer", target_phase, action)


func _accept_phase_mp_request() -> void:
	if not core.phase_mp_request_incoming or not core._run_choice().multiplayer_ready():
		return
	var target_phase: int = core.phase_mp_target
	var action: String = core.phase_mp_action
	core.phase_mp_request_incoming = false
	core.phase_mp_request_outgoing = true
	if core._shop_rpc_available():
		core.rpc("_rpc_accept_phase_transfer", target_phase, action)


func _commit_phase_mp_transfer(target_phase: int, action: String = "phase") -> void:
	# Ejeção repetida (RPC duplicado ou snapshot + RPC) não inicia 2 transições.
	if not core._dimension_rupture().on_group_transfer_committed(target_phase, action):
		return
	_clear_phase_mp_request()
	core.phase_fragment.clear()
	if action == "extract":
		_complete_dimension_extraction()
		return
	var next_phase: int = target_phase
	if action == "farm" or action.begins_with("farm:"):
		next_phase = _begin_farm_dimension_cycle(_farm_route_from_action(action))
	if next_phase > 0:
		_start_phase_transition(next_phase)


func _update_phase_transition(delta: float) -> void:
	core.phase_transition_timer -= delta
	core._update_environment_weather(delta)
	core._update_effects(delta)
	if core.phase_transition_timer <= core.PHASE_TRANSITION_WIPE_TIME and core.pending_phase > 0:
		var target_phase: int = core.pending_phase
		core.pending_phase = 0
		_advance_to_phase(target_phase)
		core.mode = "phase_transition"
	elif core.phase_transition_timer <= 0.0:
		core.mode = "game"
		core._reset_phase_transition_nodes()


func _spawn_phase_fragment(pos: Vector2, next_phase: int) -> void:
	core.phase_fragment = {
		"pos": pos,
		"next_phase": next_phase,
		"pulse": 0.0,
		"life": 0.0
	}
	core._dimension_rupture().activate(RTDimensionRuptureController.SOURCE_OBJECTIVE, int(core.current_phase))


func _spawn_phase_choice_portals(pos: Vector2) -> void:
	var center: Vector2 = pos.clamp(Vector2(180.0, 140.0), core.WORLD_SIZE - Vector2(180.0, 140.0))
	var farm_pos: Vector2 = (center + Vector2(-96.0, 18.0)).clamp(Vector2(90.0, 90.0), core.WORLD_SIZE - Vector2(90.0, 90.0))
	var umbra_pos: Vector2 = (center + Vector2(96.0, 18.0)).clamp(Vector2(90.0, 90.0), core.WORLD_SIZE - Vector2(90.0, 90.0))
	var choices: Array[Dictionary] = [
		{"pos": farm_pos, "next_phase": 0, "kind": "farm", "action": "farm", "label": "CINZAS DA RUPTURA" if core.dimension_route_farm_cycles == 0 else "CONTINUAR FARMANDO"},
		{"pos": umbra_pos, "next_phase": core.DIMENSION_FINAL_PHASE, "kind": "umbra", "action": "phase", "label": "MENTE DA UMBRA"}
	]
	core.phase_fragment = {
		"pos": center,
		"next_phase": 0,
		"pulse": 0.0,
		"life": 0.0,
		"choices": choices
	}
	core._add_text("FARMAR NAS CINZAS OU ENFRENTAR UMBRA", center + Vector2(-238, -132), Color(0.62, 1.0, 0.92), 2.1, 25)
	core._dimension_rupture().activate(RTDimensionRuptureController.SOURCE_OBJECTIVE, int(core.current_phase))


func _start_phase_transition(next_phase: int) -> void:
	if next_phase == core.DIMENSION_FINAL_PHASE and core.dimension_route_completed_count < core.DIMENSION_CYCLE_LENGTH:
		core.event_alert_text = "UMBRA EXIGE QUATRO REGIOES CONCLUIDAS"
		core.event_alert_timer = 1.8
		return
	core._cleanup_phase_point_crystals()
	core._dimension_rupture().on_transition_started(next_phase)
	core.pending_phase = next_phase
	core.mode = "phase_transition"
	core.phase_transition_timer = core.PHASE_TRANSITION_TIME
	core._add_text("FRATURA DIMENSIONAL", core.player_pos + Vector2(0, -120), Color(0.64, 0.92, 1.0), 1.8, 30)


func _update_phase_fragment(delta: float) -> void:
	if core.phase_fragment.is_empty():
		return
	core.phase_fragment["life"] = float(core.phase_fragment.get("life", 0.0)) + delta
	core.phase_fragment["pulse"] = float(core.phase_fragment.get("pulse", 0.0)) + delta * 4.0
	core.phase_fragment["choice_warn_cd"] = maxf(0.0, float(core.phase_fragment.get("choice_warn_cd", 0.0)) - delta)
	var choices: Array = Array(core.phase_fragment.get("choices", []))
	if not choices.is_empty():
		for choice in choices:
			var choice_pos: Vector2 = Vector2(choice.get("pos", core.phase_fragment.get("pos", core.player_pos)))
			if core.player_pos.distance_to(choice_pos) <= core.BOSS_FRAGMENT_PICKUP_RADIUS * 1.15:
				if core.is_multiplayer and not core._is_local_run_leader():
					var warn_cd: float = maxf(0.0, float(core.phase_fragment.get("leader_warn_cd", 0.0)) - delta)
					if warn_cd <= 0.0:
						core.phase_fragment["leader_warn_cd"] = 1.2
						core._add_text("LIDER DA RUN: %s" % core._run_leader_name(), choice_pos + Vector2(0, -86), Color(1.0, 0.86, 0.18), 0.95, 16)
					else:
						core.phase_fragment["leader_warn_cd"] = warn_cd
					return
				var action: String = String(choice.get("action", "phase"))
				var choice_phase: int = int(choice.get("next_phase", 0))
				if core.is_multiplayer:
					if action == "farm":
						# Sorteia a rota UMA vez por portal (o pedido repete a mesma string).
						if not choice.has("farm_action"):
							choice["farm_action"] = _farm_action_with_route()
						action = String(choice["farm_action"])
					_request_phase_mp_consensus(choice_phase, action)
					return
				if action == "farm":
					choice_phase = _begin_farm_dimension_cycle()
				core.phase_fragment.clear()
				if action == "extract":
					_complete_dimension_extraction()
				elif choice_phase > 0:
					_start_phase_transition(choice_phase)
				return
		return
	var fragment_pos: Vector2 = Vector2(core.phase_fragment["pos"])
	if core.player_pos.distance_to(fragment_pos) <= core.BOSS_FRAGMENT_PICKUP_RADIUS:
		var next_phase = int(core.phase_fragment.get("next_phase", 0))
		if core.is_multiplayer:
			if not core._is_local_run_leader():
				core._add_text("APENAS O LIDER ATRAVESSA", fragment_pos + Vector2(0, -72), Color(1.0, 0.86, 0.18), 0.9, 16)
				return
			_request_phase_mp_consensus(next_phase, "phase")
			return
		core.phase_fragment.clear()
		if next_phase > 0:
			_start_phase_transition(next_phase)
