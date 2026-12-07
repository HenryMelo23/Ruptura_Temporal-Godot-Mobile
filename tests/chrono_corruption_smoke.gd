extends SceneTree

## Corrupcao Cronologica (2026-11-30): relogio por fase (8 min), chance 35%
## -> teto de 80% aos 12 min, so inimigos comuns, aviso, e cada evolucao das
## fases 1, 2, 3, 4 e 6. Tambem confere o renome Guindin.

var game: Node
var chrono
var failures: Array[String] = []


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error("CHRONO_CORRUPTION_FAIL " + message)


func _initialize() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _fresh_run(phase: int, elapsed: float = 481.0) -> void:
	game._start_game()
	if game._tutorial_active():
		game._finish_tutorial(false)
	game.set_process(false)
	game.mode = "game"
	game.run_tutorial_enabled = false
	game.player_start_down_fall_timer = 0.0
	game.player_start_down_landing_timer = 0.0
	game.current_phase = phase
	game.enemies.clear()
	game.enemy_bullets.clear()
	game.phase3_miasma_zones.clear()
	game.phase4_enemy_hazards.clear()
	game.player_hp_max = 10000
	game.player_hp = 10000
	game.player_pos = Vector2(1600, 1200)
	game.player_stun_timer = 0.0
	game.trembo_invulnerability = 0.0
	game.save_controller.run_retry_invulnerability_timer = 0.0
	chrono = game.enemy_manager.chrono
	chrono.reset()
	game.phase_started_at = game.time_alive - elapsed
	chrono.update(0.016)


func _spawn(kind: String, offset: Vector2, corrupt: bool = true) -> Dictionary:
	game._spawn_enemy(kind, game.player_pos + offset)
	var e: Dictionary = game.enemies.back()
	if corrupt:
		_check(chrono.corrupt(e), "%s deveria sofrer mutacao" % kind)
	return e


func _tick(seconds: float, step: float = 1.0 / 30.0) -> void:
	var t := 0.0
	while t < seconds:
		chrono.update(step)
		game.time_alive += step
		t += step


func _run() -> void:
	await process_frame
	_check_clock_and_chance()
	_check_eligibility()
	_check_phase1()
	_check_phase2()
	_check_phase3()
	_check_phase4()
	_check_phase6()
	_check_guindin_name()
	if failures.is_empty():
		print("CHRONO_CORRUPTION_SMOKE_OK phases=1,2,3,4,6 evolutions=24")
		quit(0)
	else:
		print("CHRONO_CORRUPTION_SMOKE_FAILED %d" % failures.size())
		quit(1)


# ------------------------------------------------------------ relogio
func _check_clock_and_chance() -> void:
	var c = game.enemy_manager.chrono
	_check(is_zero_approx(c.chance_at(479.0)), "antes dos 8 min nao ha corrupcao")
	_check(is_equal_approx(c.chance_at(480.0), 0.35), "aos 8 min a chance e 35%")
	_check(absf(c.chance_at(600.0) - 0.575) < 0.001, "aos 10 min a chance e 57,5%")
	_check(is_equal_approx(c.chance_at(720.0), 0.8), "aos 12 min a chance e 80%")
	_check(is_equal_approx(c.chance_at(5000.0), 0.8), "a chance nunca passa de 80%")
	_fresh_run(1, 470.0)
	_check(not chrono.active, "corrupcao ativou antes dos 8 min")
	game.phase_started_at = game.time_alive - 481.0
	game.arauto_spawned = false
	game.event_alert_timer = 0.0
	chrono.update(0.016)
	_check(chrono.active, "corrupcao nao ativou aos 8 min")
	# O Arauto chega junto: o aviso espera a entrada dele.
	game.arauto_spawned = true
	_tick(1.0)
	_check(String(game.event_alert_text) != "CORRUPCAO CRONOLOGICA", "aviso deveria esperar a entrada do Arauto")
	_tick(3.0)
	_check(String(game.event_alert_text) == "CORRUPCAO CRONOLOGICA", "aviso de corrupcao nao apareceu")
	_check(chrono.alert_timer > 0.0, "vinheta de aviso nao ligou")
	# Relogio por fase: entrar numa fase nova zera.
	game.current_phase = 2
	game.phase_started_at = game.time_alive
	chrono.update(0.016)
	_check(not chrono.active, "trocar de fase deveria zerar a corrupcao")
	# Fases sem evolucoes (5 = UMBRA) nunca corrompem.
	_fresh_run(5, 900.0)
	_check(not chrono.active, "fase 5 nao tem corrupcao")


func _check_eligibility() -> void:
	_fresh_run(1, 481.0)
	var corrupted := 0
	for i in range(400):
		var e := _spawn(game.ENEMY_COMMON, Vector2(900 + i, 0), false)
		chrono.update_enemy(e, 0.016)
		if e.has("chrono"):
			corrupted += 1
	var ratio := float(corrupted) / 400.0
	_check(ratio > 0.27 and ratio < 0.43, "aos 8 min ~35%% deveriam mutar (veio %.2f)" % ratio)
	_fresh_run(1, 900.0)
	corrupted = 0
	for i in range(400):
		var e := _spawn(game.ENEMY_COMMON, Vector2(900 + i, 0), false)
		chrono.update_enemy(e, 0.016)
		if e.has("chrono"):
			corrupted += 1
	ratio = float(corrupted) / 400.0
	_check(ratio > 0.72 and ratio < 0.88, "depois dos 12 min o teto e 80%% (veio %.2f)" % ratio)
	game.enemies.clear()
	for kind in [game.ENEMY_LARAPIO, game.ENEMY_AGGLOMERATOR, game.ENEMY_SINEIRO_BOREAL]:
		var e := _spawn(kind, Vector2(800, 0), false)
		_check(not chrono.corrupt(e), "%s nao deveria sofrer mutacao" % kind)
	_fresh_run(4, 900.0)
	var common4 := _spawn(game.ENEMY_COMMON, Vector2(600, 0), false)
	_check(not chrono.corrupt(common4), "comum da fase 4 nao tem evolucao")


# ------------------------------------------------------------ fase 1
func _check_phase1() -> void:
	_fresh_run(1)
	# Errante: poeira lenta no toque.
	var errante := _spawn(game.ENEMY_COMMON, Vector2(20, 0))
	chrono.on_contact_hit(errante)
	_check(chrono.slow_timer > 0.0, "Errante: poeira nao deixou lento")
	_check(is_equal_approx(chrono.player_move_mult(), 0.65), "Errante: lentidao deveria ser 35%")
	_check(game._environment_player_slow_mult() <= 0.651, "Errante: lentidao nao chegou ao movimento do core")
	_check(_has_hazard("dust"), "Errante: sem nuvem de poeira")
	# Espreitador: mais invisivel e salto.
	_fresh_run(1)
	var stalker := _spawn(game.ENEMY_STALKER, Vector2(220, 0))
	stalker["alpha"] = 0.75
	stalker["invisible"] = false
	stalker["chrono_leap_cd"] = 0.0
	chrono.update_enemy(stalker, 0.016)
	_check(float(stalker["alpha"]) <= 0.31, "Espreitador: deveria ficar mais invisivel")
	_check(String(stalker.get("chrono_leap", "")) == "wind", "Espreitador: salto nao preparou")
	for i in range(40):
		chrono.update_enemy(stalker, 1.0 / 40.0)
	_check(Vector2(stalker["pos"]).distance_to(game.player_pos) < 90.0, "Espreitador: salto nao chegou perto (%.0f)" % Vector2(stalker["pos"]).distance_to(game.player_pos))
	# Projetador: Necrose Temporal.
	_fresh_run(1)
	var projector := _spawn(game.ENEMY_PROJECTOR, Vector2(250, 0))
	projector["shoot_cd"] = 0.0
	chrono.before_enemy(projector)
	game._update_projector(projector, 0.016)
	chrono.update_enemy(projector, 0.016)
	_check(chrono.tracked.size() == 1 and String(chrono.tracked[0]["tag"]) == "necrose", "Projetador: disparo nao foi marcado")
	if not game.enemy_bullets.is_empty():
		game.enemy_bullets[0]["pos"] = game.player_pos
		game.enemy_bullets[0]["life"] = 0.0
	var hp0: int = game.player_hp
	chrono.update(0.016)
	_check(chrono.necrose_timer > 0.0, "Projetador: Necrose Temporal nao aplicou")
	_tick(2.0)
	_check(game.player_hp < hp0, "Projetador: Necrose nao causou dano continuo")
	# Cristalizador: maior e armadura.
	_fresh_run(1)
	var crystal := _spawn(game.ENEMY_CRYSTAL, Vector2(300, 0))
	var plain := _spawn(game.ENEMY_CRYSTAL, Vector2(340, 0), false)
	_check(float(crystal.get("chrono_scale", 1.0)) >= 1.5, "Cristalizador: nao ficou maior")
	var c_hp: float = float(crystal["hp"])
	var p_hp: float = float(plain["hp"])
	game._damage_enemy(crystal, 100.0, "eletrica")
	game._damage_enemy(plain, 100.0, "eletrica")
	var c_loss: float = c_hp - float(crystal["hp"])
	var p_loss: float = p_hp - float(plain["hp"])
	_check(c_loss > 0.0 and c_loss < p_loss * 0.5, "Cristalizador: armadura fraca (%.1f vs %.1f)" % [c_loss, p_loss])
	# Curater: cura de longe.
	_fresh_run(1)
	var curater := _spawn(game.ENEMY_CURATER, Vector2(-300, 0))
	var ally := _spawn(game.ENEMY_COMMON, Vector2(150, 0), false)
	ally["hp"] = float(ally["max_hp"]) * 0.3
	curater["chrono_heal_cd"] = 0.0
	chrono.update_enemy(curater, 0.016)
	_check(_has_hazard("heal_bolt"), "Curater: cura de longe nao saiu")
	var ally_hp: float = float(ally["hp"])
	_tick(1.5)
	_check(float(ally["hp"]) > ally_hp, "Curater: aliado distante nao foi curado")
	# Rebobinador: segunda vida + 4 Errantes.
	_fresh_run(1)
	var rewinder := _spawn(game.ENEMY_COUT_ATTACK_SPEED, Vector2(260, 0))
	var count_before: int = game.enemies.size()
	rewinder["hp"] = 0.0
	game._kill_enemy(rewinder)
	_check(game.enemies.has(rewinder), "Rebobinador: nao ganhou segunda vida")
	_check(is_equal_approx(float(rewinder["hp"]), float(rewinder["max_hp"])), "Rebobinador: nao reviveu com a vida cheia")
	chrono.update(0.016)
	var summoned := 0
	for e in game.enemies:
		if bool(e.get("chrono_summoned", false)) and String(e["type"]) == game.ENEMY_COMMON:
			summoned += 1
			_check(not e.has("chrono"), "Errante convocado nao deveria vir corrompido")
	_check(summoned == 4 and game.enemies.size() == count_before + 4, "Rebobinador: deveria convocar 4 Errantes (veio %d)" % summoned)
	rewinder["hp"] = 0.0
	game._kill_enemy(rewinder)
	_check(not game.enemies.has(rewinder), "Rebobinador: a segunda morte deveria ser definitiva")
	# Briguer: escudo acumula e solta laser.
	_fresh_run(1)
	var briguer := _spawn(game.ENEMY_SHIELD_REFLECTOR, Vector2(260, 0))
	briguer["shield_active"] = true
	briguer["facing_dir"] = Vector2.LEFT
	game._damage_enemy(briguer, 50.0, "eletrica", true, true, game.player_pos)
	_check(float(briguer.get("chrono_absorb", 0.0)) > 0.0, "Briguer: escudo nao acumulou dano")
	briguer["chrono_absorb"] = float(briguer["max_hp"]) * 0.6
	chrono.update_enemy(briguer, 0.016)
	_check(_has_hazard("laser"), "Briguer: rajada de laser nao saiu")
	var hp1: int = game.player_hp
	_tick(0.8)
	_check(game.player_hp < hp1, "Briguer: laser nao acertou a jogadora na linha")
	_check(not bool(briguer.get("shield_active", true)), "Briguer: escudo deveria quebrar apos a rajada")


# ------------------------------------------------------------ fase 2
func _check_phase2() -> void:
	# Guindin: zona de deslize.
	_fresh_run(2)
	var guindin := _spawn(game.ENEMY_COMMON, Vector2(250, 0))
	guindin["shoot_cd"] = 0.0
	game.enemy_manager._refresh_phase2_common_shooters()
	chrono.before_enemy(guindin)
	game._update_phase2_common_penguin(guindin, 0.016)
	chrono.update_enemy(guindin, 0.016)
	_check(chrono.tracked.size() == 1 and String(chrono.tracked[0]["tag"]) == "slide", "Guindin: disparo nao foi marcado")
	if not game.enemy_bullets.is_empty():
		game.enemy_bullets[0]["pos"] = game.player_pos + Vector2(30, 0)
		game.enemy_bullets[0]["life"] = 0.0
	chrono.update(0.016)
	_check(_has_hazard("slide_zone"), "Guindin: area de deslize nao apareceu")
	game.last_facing = Vector2.UP
	game.player_ice_slip_timer = 0.0
	game.player_ice_slip_dir = Vector2.ZERO
	chrono.update(0.016)
	_check(game.player_ice_slip_timer > 0.0, "Guindin: jogadora nao desliza na area")
	_check(Vector2(game.player_ice_slip_dir).dot(Vector2.UP) > 0.9, "Guindin: deslize deveria seguir a direcao em que andava")
	_tick(5.0)
	_check(not _has_hazard("slide_zone"), "Guindin: area deveria sumir com o tempo")
	# Kamikaze: pula e explode sem tocar.
	_fresh_run(2)
	var kami := _spawn(game.ENEMY_KAMIKAZE, Vector2(230, 0))
	var hp0: int = game.player_hp
	for i in range(40):
		chrono.update_enemy(kami, 1.0 / 40.0)
		if float(kami["hp"]) <= 0.0:
			break
	_check(float(kami["hp"]) <= 0.0, "Kamikaze: nao explodiu")
	_check(Vector2(kami["pos"]).distance_to(game.player_pos) > 60.0, "Kamikaze: deveria explodir sem tocar")
	_check(game.player_hp < hp0, "Kamikaze: explosao de area media nao acertou")
	# Fireguin: rastro que cresce e some.
	_fresh_run(2)
	var pyro := _spawn(game.ENEMY_PYRO_PENGUIN, Vector2(300, 0))
	pyro["shoot_cd"] = 0.0
	chrono.before_enemy(pyro)
	game._update_pyro_penguin(pyro, 0.016)
	chrono.update_enemy(pyro, 0.016)
	_check(chrono.tracked.size() == 1, "Fireguin: semente de fogo nao foi marcada")
	if not game.enemy_bullets.is_empty():
		var seed: Dictionary = game.enemy_bullets[0]
		for i in range(10):
			seed["pos"] = Vector2(seed["pos"]) + Vector2(-60, 0)
			chrono.update(0.05)
	var patch := _first_hazard("fire_patch")
	_check(not patch.is_empty(), "Fireguin: rastro de fogo nao apareceu")
	if not patch.is_empty():
		var r0: float = float(patch["r"])
		_tick(2.2)
		_check(float(patch["r"]) > r0 + 20.0, "Fireguin: rastro nao cresceu (%.0f -> %.0f)" % [r0, float(patch["r"])])
		_tick(4.5)
		_check(not _has_hazard("fire_patch"), "Fireguin: rastro deveria sumir")


# ------------------------------------------------------------ fase 3
func _check_phase3() -> void:
	_fresh_run(3)
	var devoto := _spawn(game.ENEMY_DEVOTO, Vector2(20, 0))
	chrono.on_contact_hit(devoto)
	var v1: float = chrono.vision_radius()
	chrono.on_contact_hit(devoto)
	var v2: float = chrono.vision_radius()
	_check(v1 > 0.0 and v2 < v1, "Devoto: golpes seguidos deveriam aumentar a cegueira (%.0f -> %.0f)" % [v1, v2])
	_check(chrono.blind_timer > 3.0, "Devoto: golpe deveria reiniciar o tempo da nevoa")
	# Incensario: nuvem dura mais e deixa lento.
	_fresh_run(3)
	var incense := _spawn(game.ENEMY_INCENSARIO, Vector2(260, 0))
	chrono.before_enemy(incense)
	game._add_phase3_miasma(game.player_pos, 64.0, 3.0, 0.015)
	chrono.update_enemy(incense, 0.016)
	var zone: Dictionary = game.phase3_miasma_zones.back()
	_check(float(zone["life"]) > 5.0 and bool(zone.get("chrono_slow", false)), "Incensario: nuvem deveria durar mais")
	chrono.update(0.016)
	_check(chrono.slow_timer > 0.0, "Incensario: tocar na nuvem deveria deixar lento")
	# Flagelante: chicote de longe com aviso.
	_fresh_run(3)
	var flag := _spawn(game.ENEMY_FLAGELANTE, Vector2(220, 0))
	flag["chrono_whip_cd"] = 0.0
	chrono.update_enemy(flag, 0.016)
	_check(_has_hazard("whip"), "Flagelante: aviso do chicote nao apareceu")
	var hp0: int = game.player_hp
	_tick(0.8)
	_check(game.player_hp < hp0, "Flagelante: chicote nao acertou a posicao marcada")
	# Salmodiante: salmo atordoa.
	_fresh_run(3)
	var salmo := _spawn(game.ENEMY_SALMODIANTE, Vector2(300, 0))
	salmo["shoot_cd"] = 0.0
	salmo["phase3_chant_prepare"] = 0.01
	chrono.before_enemy(salmo)
	game.phase3_enemy_controller.update_enemy(salmo, 0.05)
	chrono.update_enemy(salmo, 0.016)
	_check(chrono.tracked.size() >= 1 and String(chrono.tracked[0]["tag"]) == "psalm", "Salmodiante: salmo nao foi marcado")
	if not game.enemy_bullets.is_empty():
		game.enemy_bullets[0]["pos"] = game.player_pos
		game.enemy_bullets[0]["life"] = 0.0
	chrono.update(0.016)
	_check(game.player_stun_timer >= 0.9, "Salmodiante: salmo deveria atordoar")
	# Relicario: onda que empurra + Fervor 5x.
	_fresh_run(3)
	var relic := _spawn(game.ENEMY_RELICARIO, Vector2(200, 0))
	var follower := _spawn(game.ENEMY_DEVOTO, Vector2(260, 30), false)
	relic["chrono_wave_cd"] = 0.0
	relic["phase3_relic_cd"] = 0.0
	chrono.before_enemy(relic)
	game.phase3_enemy_controller.update_enemy(relic, 0.016)
	chrono.update_enemy(relic, 0.016)
	_check(_has_hazard("relic_wave"), "Relicario: onda nao saiu")
	var fervor_mult: float = game.phase3_enemy_controller.movement_speed_multiplier(follower)
	_check(absf(fervor_mult - (1.0 + (game.PHASE3_RELIC_FERVOR_SPEED_MULT - 1.0) * 5.0)) < 0.01, "Relicario: Fervor deveria ser 5x (veio %.2f)" % fervor_mult)
	var wave := _first_hazard("relic_wave")
	_tick(0.6)
	_check(bool(wave.get("hit", false)), "Relicario: onda nao empurrou a Geovana")
	_check(float(relic["chrono_wave_cd"]) > 25.0, "Relicario: recarga da onda deveria ser 30 s")
	# Guardiao: investida feroz.
	_fresh_run(3)
	var guard := _spawn(game.ENEMY_GUARDIAO, Vector2(320, 0))
	guard["chrono_charge_cd"] = 0.0
	var hp1: int = game.player_hp
	for i in range(90):
		chrono.update_enemy(guard, 1.0 / 40.0)
		if game.player_hp < hp1:
			break
	_check(game.player_hp < hp1, "Guardiao: investida nao alcancou")
	_check(game.player_stun_timer > 0.5, "Guardiao: investida deveria atordoar")


# ------------------------------------------------------------ fase 4
func _check_phase4() -> void:
	_fresh_run(4)
	var carto := _spawn(game.ENEMY_NEXUS_CARTOGRAPHER, Vector2(20, 0))
	chrono.on_contact_hit(carto)
	_check(chrono.root_timer > 1.0 and is_zero_approx(chrono.player_move_mult()), "Cartografo: golpe deveria prender ao chao")
	chrono.root_timer = 0.0
	chrono.before_enemy(carto)
	game._spawn_phase4_rift(carto)
	chrono.update_enemy(carto, 0.016)
	var rift: Dictionary = game.phase4_enemy_hazards.back()
	_check(bool(rift.get("chrono_root", false)), "Cartografo: fenda nao foi marcada")
	rift["triggered"] = true
	chrono.update(0.016)
	_check(chrono.root_timer > 1.0, "Cartografo: fenda que acerta deveria prender")
	# Cronofago: raio bem maior.
	var crono := _spawn(game.ENEMY_NEXUS_CHRONOPHAGE, Vector2(300, 0))
	chrono.before_enemy(crono)
	game._spawn_phase4_chrono_pulse(crono)
	chrono.update_enemy(crono, 0.016)
	_check(float(game.phase4_enemy_hazards.back()["radius"]) > 360.0, "Cronofago: raio deveria aumentar bastante")
	# Tecelao: rasgo com alcance maior.
	var weaver := _spawn(game.ENEMY_NEXUS_WEAVER, Vector2(300, 0))
	chrono.before_enemy(weaver)
	game._spawn_phase4_vector_field(weaver)
	chrono.update_enemy(weaver, 0.016)
	_check(float(game.phase4_enemy_hazards.back()["radius"]) >= game.PHASE4_VECTOR_FIELD_RADIUS * 1.6, "Tecelao: alcance deveria crescer")
	# Refrator: prisma maior e disparos com curva.
	var refr := _spawn(game.ENEMY_NEXUS_REFRACTOR, Vector2(300, 0))
	chrono.before_enemy(refr)
	game._spawn_phase4_hostile_prism(refr)
	chrono.update_enemy(refr, 0.016)
	var prism: Dictionary = game.phase4_enemy_hazards.back()
	_check(bool(prism.get("chrono_big", false)), "Refrator: prisma nao cresceu")
	game.enemy_bullets.clear()
	game._spawn_phase4_prism_volley(prism)
	chrono.update(0.016)
	var curving := 0
	var dir0 := Vector2.ZERO
	for b in game.enemy_bullets:
		if b.has("chrono_curve"):
			curving += 1
	_check(curving == 3, "Refrator: disparos deveriam fazer curvas (%d)" % curving)
	if not game.enemy_bullets.is_empty():
		dir0 = Vector2(game.enemy_bullets[0]["dir"])
		_tick(0.5)
		_check(Vector2(game.enemy_bullets[0]["dir"]).angle_to(dir0) != 0.0, "Refrator: direcao do disparo nao curvou")
	# Eco: 3 explosoes de nivel crescente.
	_fresh_run(4)
	var echo := _spawn(game.ENEMY_NEXUS_ECHO, Vector2(300, 0))
	chrono.before_enemy(echo)
	game._spawn_phase4_echo_sequence(echo)
	chrono.update_enemy(echo, 0.016)
	var core_echoes := 0
	for hz in game.phase4_enemy_hazards:
		if String(hz.get("kind", "")) == "echo":
			core_echoes += 1
	var echoes: Array = []
	for h in chrono.hazards:
		if String(h["kind"]) == "echo3":
			echoes.append(h)
	_check(core_echoes == 0 and echoes.size() == 3, "Eco: deveria trocar as marcas por 3 explosoes")
	if echoes.size() == 3:
		_check(float(echoes[2]["r"]) > float(echoes[1]["r"]) and float(echoes[1]["r"]) > float(echoes[0]["r"]), "Eco: raio deveria crescer por nivel")
		_check(float(echoes[2]["warn"]) > float(echoes[1]["warn"]) and float(echoes[1]["warn"]) > float(echoes[0]["warn"]), "Eco: explosoes deveriam ser em tempos diferentes")
		_check(float(echoes[2]["ratio"]) > float(echoes[0]["ratio"]), "Eco: a terceira deveria ter o maior dano")
		game.player_pos = Vector2(echoes[2]["pos"])
		var hp0: int = game.player_hp
		_tick(2.2)
		_check(game.player_hp < hp0, "Eco: a explosao final nao acertou")


# ------------------------------------------------------------ fase 6
func _check_phase6() -> void:
	_fresh_run(6)
	var eel := _spawn(game.ENEMY_MIASMA_EEL, Vector2(300, 0))
	var friend := _spawn(game.ENEMY_LODARIO, Vector2(500, 60), false)
	friend["hp"] = float(friend["max_hp"]) * 0.5
	var bullets_before: int = game.enemy_bullets.size()
	chrono.before_enemy(eel)
	game._fire_miasma_eel_spit(eel, game.player_pos)
	chrono.update_enemy(eel, 0.016)
	_check(game.enemy_bullets.size() == bullets_before, "Enguia: disparo ainda mira na jogadora")
	_check(_has_hazard("eel_bolt"), "Enguia: bencao para o aliado nao saiu")
	_tick(1.0)
	_check(float(friend.get("chrono_eel_buff", 0.0)) > float(game.time_alive), "Enguia: aliado nao recebeu buff")
	_check(chrono.damage_taken_multiplier(friend, 10.0) < 0.7, "Enguia: buff deveria reduzir o dano recebido")
	# Lodario: salto longo com aviso de 700 ms.
	_fresh_run(6)
	var lod := _spawn(game.ENEMY_LODARIO, Vector2(500, 0))
	lod["chrono_jump_cd"] = 0.0
	chrono.update_enemy(lod, 0.016)
	_check(bool(lod.get("chrono_long", false)), "Lodario: salto longo nao comecou")
	var near_lod := _spawn(game.ENEMY_LODARIO, Vector2(200, 0))
	near_lod["chrono_jump_cd"] = 0.0
	chrono.update_enemy(near_lod, 0.016)
	_check(not bool(near_lod.get("chrono_long", false)), "Lodario: perto demais nao deveria saltar (distancia minima)")
	var warn_left := -1.0
	var hp0: int = game.player_hp
	for i in range(80):
		game._update_lodario(lod, 1.0 / 40.0)
		chrono.update_enemy(lod, 1.0 / 40.0)
		chrono.update(1.0 / 40.0)
		var w := _first_hazard("land_warn")
		if warn_left < 0.0 and not w.is_empty():
			warn_left = float(w["life"])
		if not bool(lod.get("chrono_long", false)):
			break
	_check(warn_left > 0.6 and warn_left <= 0.71, "Lodario: aviso deveria surgir 700 ms antes (%.2f)" % warn_left)
	_check(game.player_hp < hp0, "Lodario: queda nao acertou a jogadora")
	# Pustula: dobro do tamanho e gancho-cobra.
	_fresh_run(6)
	var pus := _spawn(game.ENEMY_FOSSIL_PUSTULE, Vector2(320, 0))
	_check(is_equal_approx(float(pus.get("chrono_scale", 1.0)), 2.0), "Pustula: deveria dobrar de tamanho")
	chrono.before_enemy(pus)
	game._fire_fossil_pustule_spit(pus, game.player_pos)
	chrono.update_enemy(pus, 0.016)
	_check(chrono.tracked.size() == 1 and String(chrono.tracked[0]["tag"]) == "snake", "Pustula: gancho nao foi marcado")
	if chrono.tracked.size() == 1:
		var cord: Dictionary = chrono.tracked[0]["b"]
		game.player_pos += Vector2(0, 260)
		var d0: Vector2 = Vector2(cord["dir"])
		_tick(0.5)
		_check(is_inf(float(cord.get("aim_dist", 0.0))), "Pustula: gancho deveria perseguir (sem recolher)")
		_check(Vector2(cord["dir"]).dot(d0) < 0.98, "Pustula: gancho deveria curvar atras da jogadora")
		_tick(1.6)
		_check(is_zero_approx(float(cord.get("aim_dist", -1.0))), "Pustula: no limite o gancho deveria voltar")
	# Sanguessuga: ataca de mais longe; ao pegar, lentidao + sangramento.
	_fresh_run(6)
	var leech := _spawn(game.ENEMY_CHRONAL_LEECH, Vector2(0, 0))
	leech["pos"] = game.player_pos + Vector2(280, 0)
	leech["leech_state"] = game.SANGUESSUGA_STATE_DORMANT
	leech["leech_timer"] = 10.0
	leech["leech_arm_timer"] = 0.0
	leech["alpha"] = 0.22
	chrono.update_enemy(leech, 0.016)
	_check(String(leech["leech_state"]) == game.SANGUESSUGA_STATE_TRIGGERED, "Sanguessuga: alcance de ataque deveria aumentar")
	_check(float(leech["alpha"]) <= 0.31, "Sanguessuga: deveria continuar escondida de longe")
	leech["leech_state"] = game.SANGUESSUGA_STATE_ATTACHED
	chrono.update_enemy(leech, 0.016)
	_check(chrono.slow_timer > 0.0 and chrono.bleed_timer > 0.0, "Sanguessuga: pegar deveria deixar lenta e sangrando")
	_check(game.boss6_heal_cut_timer > 0.0, "Sanguessuga: sangramento deveria cortar a cura")


func _check_guindin_name() -> void:
	for e in game._catalog_public_entries_for_tab(1):
		if String(e.get("id", "")) == "pinguim_atirador":
			_check(String(e.get("name", "")) == "Guindin", "catalogo ainda chama de %s" % String(e.get("name", "")))
			return
	_check(false, "entrada pinguim_atirador sumiu do catalogo")


func _has_hazard(kind: String) -> bool:
	return not _first_hazard(kind).is_empty()


func _first_hazard(kind: String) -> Dictionary:
	for h in chrono.hazards:
		if String(h["kind"]) == kind:
			return h
	return {}
