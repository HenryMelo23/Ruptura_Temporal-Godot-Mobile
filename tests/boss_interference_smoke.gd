extends SceneTree

## Interferencia do chefe (2026-11-30): aos 10 min na mesma fase o chefe passa
## a atrapalhar de longe e escala por minuto; morrendo, a interferencia acaba e
## a fase gera o dobro de inimigos. Cobre: ativacao, escalada, mare fechando ate
## o circulo do altar (1), empurrao do sopro (2), golpes das fases 3/4/6/7/10,
## ponteiro (8), apagao (9), pausa com o chefe e o dobro depois dele.

const Fields := preload("res://scripts/systems/bosses/boss_interference_fields.gd")
const Strikes := preload("res://scripts/systems/bosses/boss_interference_strikes.gd")
const Ctl := preload("res://scripts/systems/bosses/boss_interference_controller.gd")
const STEP := 1.0 / 30.0

var game: Node
var ctl
var failures: Array[String] = []


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error("BOSS_INTERFERENCE_FAIL " + message)


func _initialize() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _fresh_run(phase: int, elapsed: float) -> void:
	game._start_game()
	if game._tutorial_active():
		game._finish_tutorial(false)
	game.set_process(false)
	game.mode = "game"
	game.run_tutorial_enabled = false
	game.player_start_down_fall_timer = 0.0
	game.player_start_down_landing_timer = 0.0
	game.current_phase = phase
	game.experimental_phase_controller.begin_definitive_phase(phase)
	game.enemies.clear()
	game.enemy_bullets.clear()
	game.player_hp_max = 10000
	game.player_hp = 10000
	game.player_pos = Vector2(1600, 1200)
	game.player_stun_timer = 0.0
	game.trembo_invulnerability = 0.0
	game.save_controller.run_retry_invulnerability_timer = 0.0
	game.boss_dead = false
	game.boss_active = false
	game.boss_call_timer = -1.0
	game.player_shove.reset()
	ctl = game.enemy_manager.interference
	ctl.reset()
	_set_elapsed(elapsed)
	ctl.update(0.016)


func _set_elapsed(elapsed: float) -> void:
	game.phase_started_at = game.time_alive - elapsed


func _tick(seconds: float, move_shove: bool = false) -> void:
	var t := 0.0
	while t < seconds:
		ctl.update(STEP)
		if move_shove:
			game.player_shove.update(game, STEP)
		game.time_alive += STEP
		t += STEP


func _run() -> void:
	await process_frame
	_check_clock()
	_check_tide()
	_check_wind()
	_check_strikes()
	_check_gnomon_and_blackout()
	_check_pause_and_double()
	await _cleanup_game()
	if failures.is_empty():
		print("BOSS_INTERFERENCE_SMOKE_OK phases=1,2,3,4,6,7,8,9,10")
		quit(0)
	else:
		print("BOSS_INTERFERENCE_SMOKE_FAILED %d" % failures.size())
		for f in failures:
			print(" - " + f)
		quit(1)


func _cleanup_game() -> void:
	game.mode = "menu"
	game._cleanup_runtime_resources()
	game.music_player.stop()
	game.music_player.stream = null
	game.rain_audio_player.stop()
	game.rain_audio_player.stream = null
	for player in game.sfx_players:
		player.stop()
		player.stream = null
	game.audio_streams.clear()
	game.textures.clear()
	root.remove_child(game)
	game.free()
	game = null
	for _frame in range(4):
		await process_frame


func _check_clock() -> void:
	_check(Ctl.level_at(599.0) == -1 and Ctl.level_at(600.0) == 0 and Ctl.level_at(659.0) == 0, "nivel 0 so a partir de 10:00")
	_check(Ctl.level_at(660.0) == 1 and Ctl.level_at(781.0) == 3, "um nivel por minuto")
	_check(Ctl.level_at(5000.0) == Ctl.MAX_LEVEL, "nivel tem teto")
	_fresh_run(3, 560.0)
	_check(not ctl.active, "nao ativa antes dos 9:30")
	_set_elapsed(575.0)
	_tick(0.1)
	_check(bool(ctl._prewarned) and float(ctl.alert_timer) > 0.0, "aviso aos 9:30")
	_check(not ctl.active, "ainda inativa aos 9:35")
	_set_elapsed(600.2)
	_tick(0.1)
	_check(ctl.active and ctl.running() and int(ctl.level) == 0, "ativa aos 10:00")
	game.event_alert_timer = 0.0
	_tick(0.6)
	_check(String(game.event_alert_text) == "RITUAL DO PAI-RATO", "alerta dos 10:00 com o nome da interferencia (%s)" % String(game.event_alert_text))
	_set_elapsed(661.0)
	_tick(0.1)
	_check(int(ctl.level) == 1, "nivel 1 aos 11:00")
	_check(Strikes.ritual_count(3) > Strikes.ritual_count(0) and Strikes.ritual_interval(3) < Strikes.ritual_interval(0), "ritual escala por minuto")
	_check(Strikes.tongue_count(4) > Strikes.tongue_count(0) and Strikes.tongue_warn(4) < Strikes.tongue_warn(0), "lingua escala por minuto")
	_check(Strikes.acid_rate(4) > Strikes.acid_rate(0) and Strikes.fire_width(4) > Strikes.fire_width(0), "chuva e fogo escalam")
	_check(Strikes.spot_count(3) > Strikes.spot_count(0) and Strikes.spot_every_beats(3) < Strikes.spot_every_beats(0), "holofotes escalam")
	_fresh_run(5, 900.0)
	_check(not ctl.active, "fase 5 / UMBRA e excecao")


func _check_tide() -> void:
	_fresh_run(1, 600.1)
	var altar: Vector2 = Fields.altar(game)
	_check(ctl.active and float(ctl.tide_full) > 600.0, "mare comeca cobrindo so a borda")
	var last := INF
	for lv in range(Fields.TIDE_STEPS):
		ctl.level = lv
		var target: float = Fields.tide_target(ctl)
		_check(target < last, "mare avanca a cada minuto (nivel %d)" % lv)
		last = target
	_check(is_equal_approx(last, Fields.TIDE_MIN_RADIUS), "no ultimo passo sobra o circulo do altar")
	ctl.level = 0
	var r0: float = float(ctl.tide_radius)
	_tick(3.0)
	_check(float(ctl.tide_radius) < r0, "a mare sobe aos poucos depois dos 10:00")
	_set_elapsed(600.0 + 60.0 * float(Fields.TIDE_STEPS - 1) + 1.0)
	_tick(60.0)
	_check(is_equal_approx(float(ctl.tide_radius), Fields.TIDE_MIN_RADIUS), "mare fecha num circulo perfeito em volta do altar (%.1f)" % float(ctl.tide_radius))
	game.player_pos = altar + Vector2(Fields.TIDE_MIN_RADIUS - 60.0, 0)
	_tick(0.1)
	_check(not bool(ctl.in_water) and is_equal_approx(ctl.player_move_mult(), 1.0), "perto do altar o chao fica seco")
	game.player_pos = altar + Vector2(0, Fields.TIDE_MIN_RADIUS + 80.0)
	_tick(0.1)
	_check(bool(ctl.in_water) and is_equal_approx(ctl.player_move_mult(), Fields.TIDE_SLOW), "na agua o jogador fica muito lento")
	_check(is_equal_approx(float(game._environment_player_slow_mult()), Fields.TIDE_SLOW), "lentidao da agua chega ao movimento do core")


func _check_wind() -> void:
	_fresh_run(2, 600.1)
	game.last_facing = Vector2.RIGHT
	ctl.reset()
	ctl.update(STEP)
	_check(ctl.active and Vector2(ctl.wind_dir).dot(Vector2.RIGHT) < 0.0, "sopro vem contra o movimento")
	var start: Vector2 = Vector2(game.player_pos)
	_tick(1.0, true)
	var moved: float = (Vector2(game.player_pos) - start).dot(Vector2(ctl.wind_dir))
	_check(moved > 60.0, "sopro empurra o jogador (%.1f px/s)" % moved)
	_check(Fields.wind_strength(4) > Fields.wind_strength(0) and Fields.wind_period(4) < Fields.wind_period(0), "sopro fica mais forte por minuto")
	_check(Fields.wind_strength(ctl.MAX_LEVEL) < float(game.PLAYER_BASE_SPEED), "no teto ainda da para andar contra o vento")
	ctl.wind_timer = 0.01
	_tick(0.1)
	_check(float(ctl.wind_turn) > 0.0, "o vento avisa antes de virar")
	_tick(Fields.WIND_TURN_WARN + 0.1)
	_check(float(ctl.wind_turn) <= 0.0, "virada concluida")


func _check_strikes() -> void:
	# Ritual (3): circulo sob o jogador explode e fere.
	_fresh_run(3, 600.1)
	game.player_pos = Vector2(1600, 1200)
	ctl.strike_timer = 0.0
	var hp: int = int(game.player_hp)
	_tick(0.05)
	_check(Strikes.count_kind(ctl, "ritual") >= 1, "ritual cria circulos")
	_tick(Strikes.RITUAL_WARN + 0.1)
	_check(int(game.player_hp) < hp, "circulo do ritual fere quem ficou dentro")
	# Lingua (4): acerta e puxa para a borda.
	_fresh_run(4, 600.1)
	ctl.strike_timer = 0.0
	_tick(0.05)
	var tongue: Dictionary = {}
	for h in ctl.hazards:
		if String(h["kind"]) == "tongue":
			tongue = h
			break
	_check(not tongue.is_empty(), "lingua avisada")
	if not tongue.is_empty():
		var before: Vector2 = Vector2(game.player_pos)
		hp = int(game.player_hp)
		_tick(float(tongue["warn"]) + 0.05, true)
		_tick(0.4, true)
		_check(int(game.player_hp) < hp, "lingua fere")
		_check((Vector2(game.player_pos) - before).dot(Vector2(tongue["origin"]) - before) > 0.0, "lingua puxa para a borda")
	# Chuva (6): gota vira poca.
	_fresh_run(6, 600.1)
	_tick(3.0)
	_check(Strikes.count_kind(ctl, "acid_pool") >= 1, "chuva acida deixa pocas")
	# Fenix (7): faixa queima.
	_fresh_run(7, 600.1)
	ctl.strike_timer = 0.0
	_tick(0.05)
	var fire: Dictionary = {}
	for h in ctl.hazards:
		if String(h["kind"]) == "fire":
			fire = h
	_check(not fire.is_empty() and Strikes.in_strip(fire, Vector2(game.player_pos)), "sobrevoo marca uma faixa no jogador")
	hp = int(game.player_hp)
	_tick(Strikes.FIRE_WARN + 1.2)
	_check(int(game.player_hp) < hp, "faixa de fogo queima")
	# Voo da Fenix: no minimo 7 passagens seguidas (pedido de 02/12), depois descanso.
	var passes: Dictionary = {}
	var elapsed_flight := 0.0
	while elapsed_flight < float(Strikes.FIRE_MIN_PASSES) * Strikes.fire_pass_gap(0) + 0.5:
		_tick(STEP)
		elapsed_flight += STEP
		for h in ctl.hazards:
			if String(h["kind"]) == "fire":
				passes[int(h.get("pass", -1))] = true
	_check(passes.size() >= Strikes.FIRE_MIN_PASSES, "fenix passa pelo menos 7 vezes no voo (%d)" % passes.size())
	_check(int(ctl.fire_passes_left) == 0 and float(ctl.strike_timer) > 0.0, "voo termina e a fenix descansa")
	_check(Strikes.fire_passes(6) > Strikes.fire_passes(0) and Strikes.fire_passes(0) >= 7, "mais passagens com o tempo")
	# Holofote (10): trava e o rojao cai.
	_fresh_run(10, 600.1)
	hp = int(game.player_hp)
	var saw_spot := false
	var saw_lock := false
	var t := 0.0
	while t < 12.0:
		if game.get("baile_controller") != null:
			game.baile_controller.beat.update(STEP)
		_tick(STEP)
		for h in ctl.hazards:
			if String(h["kind"]) == "spot":
				saw_spot = true
				if String(h["state"]) == "lock":
					saw_lock = true
		t += STEP
	_check(saw_spot and saw_lock, "holofote segue e trava")
	_check(int(game.player_hp) < hp, "rojao cai no circulo travado")


func _check_gnomon_and_blackout() -> void:
	_fresh_run(8, 600.1)
	var center: Vector2 = Vector2(ctl.tide_center)
	game.player_pos = center + Vector2(500, 0)
	ctl.gnomon_angle = -0.01
	_tick(0.1)
	_check(float(ctl.slow_timer) > 0.0 and is_equal_approx(ctl.player_move_mult(), Fields.GNOMON_SLOW), "sombra do ponteiro deixa o tempo lento")
	_check(Fields.gnomon_speed(4) > Fields.gnomon_speed(0) and Fields.gnomon_width(4) > Fields.gnomon_width(0), "ponteiro acelera e engrossa")
	ctl.level = Fields.GNOMON_SECOND_LEVEL
	_check(Fields.gnomon_angles(ctl).size() == 2, "segundo ponteiro a partir do nivel 3")
	_fresh_run(9, 600.1)
	_check(ctl.cripta_lamp_want(2) == 1 and ctl.cripta_vision_mult() < 1.0, "apagao: uma lamparina a menos e visao menor")
	var vis0: float = ctl.cripta_vision_mult()
	_set_elapsed(661.0)
	_tick(0.1)
	_check(ctl.cripta_lamp_want(2) == 0 and ctl.cripta_vision_mult() < vis0, "apagao escala por minuto")


func _check_pause_and_double() -> void:
	_fresh_run(1, 700.0)
	var altar: Vector2 = Fields.altar(game)
	game.player_pos = Vector2(40.0 if altar.x > game.WORLD_SIZE.x * 0.5 else game.WORLD_SIZE.x - 40.0, 40.0 if altar.y > game.WORLD_SIZE.y * 0.5 else game.WORLD_SIZE.y - 40.0)
	_tick(12.0)
	_check(ctl.player_move_mult() < 1.0, "agua ativa antes do chefe")
	game.boss_call_timer = 2.0
	_tick(0.1)
	_check(ctl.paused and is_equal_approx(ctl.player_move_mult(), 1.0), "interferencia pausa com o chefe sendo chamado")
	game.boss_call_timer = -1.0
	game.boss_active = true
	_tick(0.1)
	_check(ctl.paused and ctl.hazards.is_empty(), "interferencia pausa na luta")
	var limit_before: int = int(game.enemy_manager.get_desired_enemy_limit())
	var interval_before: float = float(game.enemy_manager.horde.spawn_interval(game.enemy_manager.get_enemy_spawn_interval()))
	game.boss_active = false
	game.boss_dead = true
	_tick(0.1)
	_check(ctl.ended and not ctl.running() and ctl.doubled, "chefe morto encerra a interferencia")
	_check(is_equal_approx(ctl.player_move_mult(), 1.0), "agua some com o chefe morto")
	_check(ctl.enemy_multiplier() == 2, "dobro de inimigos depois do chefe")
	_check(int(game.enemy_manager.get_desired_enemy_limit()) == limit_before * 2, "limite desejado dobra (%d -> %d)" % [limit_before, int(game.enemy_manager.get_desired_enemy_limit())])
	game.spawn_timer = 0.0
	game.enemy_manager.spawn_wave()
	_check(float(game.spawn_timer) <= interval_before * 0.5 / float(game._quantum_chips().enemy_count_multiplier()) + 0.001, "intervalo de spawn cai pela metade")
	_set_elapsed(1500.0)
	_tick(0.1)
	_check(ctl.enemy_multiplier() == 2, "dobro vale ate sair da fase")
	_check(ctl.carry_cap(80) <= 80 and ctl.carry_cap(80) >= 40, "dobro nao passa para a proxima fase")
	game.current_phase = 2
	_check(ctl.enemy_multiplier() == 1, "outra fase volta ao normal")
	ctl.update(STEP)
	_check(not ctl.doubled, "troca de fase zera o estado")
	# Chefe morto antes dos 10 min: sem dobro.
	_fresh_run(3, 300.0)
	game.boss_dead = true
	_tick(0.1)
	_set_elapsed(700.0)
	_tick(0.1)
	_check(not ctl.active and not ctl.doubled, "chefe morto antes dos 10 min: sem interferencia e sem dobro")
