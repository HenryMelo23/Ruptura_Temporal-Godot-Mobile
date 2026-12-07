extends SceneTree

## Acorrentada (05/12): Agarrao (pequeno, grande, parede), Impulso (acumulo e teto),
## Parry (acerto, cedo, cedo demais, recusa na ult de chefe), troca Agarrao/Absorcao
## na ult, velocidade de ataque fora da ult, combo/giro, Pulo no lugar do TP (distancia,
## recarga, por cima de objeto e inimigo pequeno, barrado por grande, imune no ar a
## ult de chefe) e textos do catalogo.

const STEP: float = 1.0 / 60.0

var game: Node
var ctl: RTAcorrentadaController
var failures: int = 0


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error("ACORRENTADA_FAIL " + message)


func _initialize() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _run() -> void:
	await process_frame
	game.set_process(false)
	game.set_physics_process(false)
	var index: int = game._manifestation_index_for_key("acorrentada", -1)
	_check(index >= 0, "acorrentada fora do roster")
	game.active_character_key = game.CHARACTER_GEOVANA
	game.selected_manifestation = index
	game.unlocked_manifestation_ids["acorrentada"] = true
	game._start_game(false)
	_check(game.manifestation_key == "acorrentada", "start_key=" + String(game.manifestation_key))
	ctl = game._acorrentada()
	game.player_hp_max = 100000.0
	game.player_hp = 100000
	game.player_defense = 0.0
	game.boss_active = false
	_check_static_tables()
	_test_grapple_small()
	_test_grapple_large()
	_test_grapple_wall()
	_test_grapple_passive()
	_test_impulso()
	_test_attack_chain()
	_test_parry_windows()
	_test_parry_arrows()
	_test_ult_swap()
	_test_attack_speed()
	_test_jump()
	if failures == 0:
		print("ACORRENTADA_SMOKE_OK grapple=small,large,wall impulso=cap parry=success,early,too_early,boss_ult ult=absorb attack_speed=outside_ult jump=distance,cooldown,prop,small,large,boss_ult")
	_cleanup(1 if failures > 0 else 0)


# --- auxiliares ----------------------------------------------------------------------

func _reset_scene(center: Vector2) -> void:
	game.enemies.clear()
	game.enemy_bullets.clear()
	ctl.reset()
	game.player_pos = center
	game.last_facing = Vector2.RIGHT
	game.move_touch_index = -1
	game.touch_move = Vector2.ZERO
	game.player_stun_timer = 0.0
	game.run_retry_invulnerability_timer = 0.0
	game.trembo_invulnerability = 0.0
	game.mandamento_invulnerability = 0.0
	game.last_skill_time = -999.0
	game.last_attack_time = -999.0


func _spawn(offset: Vector2, large: bool) -> Dictionary:
	game._spawn_enemy(game.ENEMY_COMMON, game.player_pos + offset)
	var enemy: Dictionary = game.enemies[game.enemies.size() - 1]
	enemy["pos"] = game.player_pos + offset
	enemy["hp"] = 1.0e7
	enemy["max_hp"] = 1.0e7
	enemy["elite"] = large
	return enemy


func _tick(seconds: float) -> void:
	var steps: int = int(round(seconds / STEP))
	for i in range(steps):
		game.time_alive += STEP
		ctl.update(STEP)


func _center() -> Vector2:
	return Vector2(game.WORLD_SIZE) * 0.5


# --- testes ----------------------------------------------------------------------------

func _check_static_tables() -> void:
	_check(game.MANIFESTATION_UNLOCK_RULES.has("acorrentada"), "regra de desbloqueio ausente")
	var rule: Dictionary = game.MANIFESTATION_UNLOCK_RULES.get("acorrentada", {})
	_check(String(rule.get("metric", "")) == "damage_taken_events" and is_equal_approx(float(rule.get("target", 0.0)), 120.0), "regra 120 impactos")
	_check(RTCatalogLore.DATA.has("acorrentada"), "historia no catalogo")
	_check(not RTBuildChoiceDossier.manifestation("acorrentada").is_empty(), "dossie vazio")
	_check(not RTRangedAttackRange.is_ranged_primary(game), "acorrentada deveria ser corpo a corpo")
	_check(is_equal_approx(game._manifestation_attack_interval(), RTAcorrentadaController.ATTACK_INTERVAL), "intervalo base")
	_check(RTAcorrentadaSprites.start_down_texture(true, 0.0) != null, "quadros de queda ausentes")
	_check(RTAcorrentadaSprites.start_down_texture(false, 0.0) != null, "quadros de pouso ausentes")
	for mood in ["scared", "resigned", "stylish"]:
		_check(MerchantRiftTransitionPresentation._frames("acorrentada_" + mood, "dive").size() == 6, "fenda %s/dive incompleta" % mood)
		_check(MerchantRiftTransitionPresentation._frames("acorrentada_" + mood, "land").size() == 8, "fenda %s/land incompleta" % mood)
		_check(MerchantRiftTransitionPresentation._frames("acorrentada_" + mood, "exit_dive").size() == 5, "fenda %s/exit_dive incompleta" % mood)
		_check(MerchantRiftTransitionPresentation._frames("acorrentada_" + mood, "emerge").size() == 7, "fenda %s/emerge incompleta" % mood)
	_check(MerchantRiftTransitionPresentation._frames("acorrentada_ejected", "emerge").size() == 7, "fenda ejected/emerge incompleta")


func _test_grapple_small() -> void:
	_reset_scene(_center())
	var enemy: Dictionary = _spawn(Vector2(220.0, 0.0), false)
	var start: Vector2 = game.player_pos
	ctl.cast_skill(Vector2(enemy["pos"]))
	_tick(0.8)
	_check(ctl.grapple.last_result == "pull", "pequeno: resultado=" + ctl.grapple.last_result)
	_check(Vector2(enemy["pos"]).distance_to(game.player_pos) < 90.0, "pequeno nao veio ate ela: %.1f" % Vector2(enemy["pos"]).distance_to(game.player_pos))
	_check(Vector2(game.player_pos).distance_to(start) < 6.0, "pequeno: ela nao devia se mover")
	print("ACORRENTADA_GRAPPLE small dist=%.1f" % Vector2(enemy["pos"]).distance_to(game.player_pos))


func _test_grapple_large() -> void:
	_reset_scene(_center())
	var enemy: Dictionary = _spawn(Vector2(300.0, 0.0), true)
	var enemy_start: Vector2 = enemy["pos"]
	var start: Vector2 = game.player_pos
	ctl.cast_skill(enemy_start)
	_tick(0.9)
	_check(ctl.grapple.last_result == "zip_enemy_large", "grande: resultado=" + ctl.grapple.last_result)
	_check(Vector2(game.player_pos).distance_to(start) > 150.0, "grande: ela nao foi ate ele")
	# O golpe de chegada pode dar o empurrao normal de dano; puxado ele nao e.
	_check(Vector2(enemy["pos"]).distance_to(start) >= enemy_start.distance_to(start) - 4.0, "grande: o inimigo nao devia ser puxado (%s -> %s)" % [str(enemy_start), str(enemy["pos"])])
	print("ACORRENTADA_GRAPPLE large moved=%.1f gap=%.1f" % [Vector2(game.player_pos).distance_to(start), Vector2(game.player_pos).distance_to(enemy_start)])


func _test_grapple_wall() -> void:
	var world: Vector2 = game.WORLD_SIZE
	_reset_scene(Vector2(world.x - 260.0, world.y * 0.5))
	var start: Vector2 = game.player_pos
	ctl.cast_skill(start + Vector2(400.0, 0.0))
	_tick(0.9)
	_check(ctl.grapple.last_result == "zip_wall", "parede: resultado=" + ctl.grapple.last_result)
	_check(float(game.player_pos.x) > start.x + 150.0, "parede: ela nao se puxou ate a parede (x=%.1f)" % float(game.player_pos.x))
	print("ACORRENTADA_GRAPPLE wall moved=%.1f" % (float(game.player_pos.x) - start.x))


func _test_grapple_passive() -> void:
	_reset_scene(_center())
	ctl.cast_skill(Vector2(game.player_pos) + Vector2(0.0, 300.0))
	_check(is_equal_approx(ctl.move_speed_multiplier(), 1.0 + RTAcorrentadaController.GRAPPLE_SPEED_BUFF), "passiva: sem impulso de velocidade")
	_check(ctl.damage_multiplier() > 1.0, "passiva: sem dano extra")
	_tick(RTAcorrentadaController.GRAPPLE_SPEED_TIME + 0.05)
	_check(is_equal_approx(ctl.move_speed_multiplier(), 1.0), "passiva: velocidade devia acabar em 1,5 s")


func _run_for(seconds: float, speed: float) -> void:
	var steps: int = int(round(seconds / STEP))
	for i in range(steps):
		game.player_pos += Vector2(speed * STEP, 0.0)
		game.time_alive += STEP
		ctl.update(STEP)


func _test_impulso() -> void:
	_reset_scene(_center() - Vector2(900.0, 0.0))
	game.player_speed = float(game.PLAYER_BASE_SPEED)
	ctl.update(STEP)
	_run_for(0.5, game.player_speed)
	var half: float = ctl.impulso_ratio()
	_check(half > 0.4 and half < 0.6, "impulso meio: %.2f" % half)
	_run_for(1.5, game.player_speed)
	_check(is_equal_approx(ctl.impulso_ratio(), 1.0), "impulso teto: %.2f" % ctl.impulso_ratio())
	var capped: float = ctl.impulso
	_check(absf(capped - game.player_speed * RTAcorrentadaController.IMPULSO_CAP_SECONDS) < 1.0, "teto = velocidade maxima x 1 s (%.1f)" % capped)
	var mult_base: float = ctl.impulso_damage_multiplier()
	_check(absf(mult_base - (1.0 + RTAcorrentadaController.IMPULSO_DAMAGE_PER_BASE_SPEED)) < 0.02, "dano no teto base: %.3f" % mult_base)
	# Mais velocidade maxima = teto maior (sem limite fixo).
	game.player_speed = float(game.PLAYER_BASE_SPEED) * 1.6
	_run_for(1.5, game.player_speed)
	_check(ctl.impulso > capped + 100.0, "teto devia subir com a velocidade (%.1f)" % ctl.impulso)
	_check(ctl.impulso_damage_multiplier() > mult_base + 0.3, "dano devia passar do teto base")
	var fast_mult: float = ctl.impulso_damage_multiplier()
	# Parada: o Impulso escorre.
	_tick(1.0)
	_check(ctl.impulso < 1.0, "parada devia zerar o impulso (%.1f)" % ctl.impulso)
	# Golpe consome o Impulso acumulado e leva o multiplicador.
	_run_for(1.5, game.player_speed)
	game.last_attack_time = -999.0
	_check(ctl.try_attack(), "ataque nao saiu")
	_check(absf(float(ctl.move["impulso_mult"]) - fast_mult) < 0.05, "golpe sem o impulso acumulado")
	_check(ctl.impulso < 1.0, "golpe devia consumir o impulso")
	game.player_speed = float(game.PLAYER_BASE_SPEED)
	print("ACORRENTADA_IMPULSO base_mult=%.2f fast_mult=%.2f cap=%.0f" % [mult_base, fast_mult, capped])


func _test_attack_chain() -> void:
	_reset_scene(_center())
	var enemy: Dictionary = _spawn(Vector2(150.0, 0.0), false)
	var hp_before: float = float(enemy["hp"])
	var kinds: Array[String] = []
	for i in range(3):
		game.last_attack_time = -999.0
		_check(ctl.try_attack(), "combo %d nao saiu" % i)
		kinds.append(String(ctl.move["kind"]))
		_tick(0.5)
	_check(kinds == ["whip_l", "whip_r", "arc_snap"], "combo parado: " + str(kinds))
	_check(float(enemy["hp"]) < hp_before, "golpe nao acertou o inimigo na frente")
	# Andando com pouco Impulso: segue o combo (o salto do ataque saiu, 05/12).
	game.move_touch_index = 0
	game.touch_move = Vector2(0.0, 1.0)
	var start: Vector2 = game.player_pos
	game.last_attack_time = -999.0
	ctl.impulso = 0.0
	_check(ctl.try_attack(), "golpe andando nao saiu")
	_check(String(ctl.move["kind"]) in RTAcorrentadaController.COMBO, "andando devia seguir o combo: " + String(ctl.move.get("kind", "")))
	_check(not ctl.locks_movement(), "golpe andando nao deve travar o analogico")
	_check(is_zero_approx(ctl.hop_height()), "golpe andando nao deve pular")
	_tick(0.5)
	_check(Vector2(game.player_pos).distance_to(start) < 1.0, "golpe andando nao deve mover a Geovana")
	# Correndo com Impulso alto: giro 360.
	ctl.feed_run(ctl.impulso_cap())
	game.last_attack_time = -999.0
	_check(ctl.try_attack(), "giro nao saiu")
	_check(String(ctl.move["kind"]) == "spin", "correndo com impulso devia girar: " + String(ctl.move.get("kind", "")))
	_tick(0.6)
	game.move_touch_index = -1
	game.touch_move = Vector2.ZERO
	print("ACORRENTADA_ATTACKS combo=%s moving=combo spin=ok" % str(kinds))


func _parry_hit(source: String) -> int:
	var hp_before: int = int(game.player_hp)
	game._damage_player(40, source)
	return hp_before - int(game.player_hp)


func _test_parry_windows() -> void:
	_reset_scene(_center())
	var parry: RTAcorrentadaParry = ctl.parry
	# Acerto: dentro da janela.
	_check(game._try_arm_lacerante_empower(), "reforco devia armar o parry")
	_tick(0.12)
	var lost: int = _parry_hit("projetador")
	_check(lost == 0, "parry certo deixou passar %d de dano" % lost)
	_check(parry.last_outcome == "success", "parry certo: " + parry.last_outcome)
	_check(parry.cine_active(), "parry certo sem close/camera lenta")
	var slow: float = ctl.world_time_scale(0.1)
	_check(slow < 0.5, "camera lenta fraca: %.2f" % slow)
	_check(ctl.invulnerable(), "parry certo sem invulnerabilidade curta")
	_check(String(ctl.move.get("kind", "")).begins_with("parry_"), "parry sem contra-golpe")
	_tick(1.0)
	ctl.world_time_scale(1.0)
	# Um pouco cedo: toma o golpe e fica atordoada.
	parry.cooldown = 0.0
	parry.iframes = 0.0
	game.player_stun_timer = 0.0
	_check(game._try_arm_lacerante_empower(), "parry cedo nao armou")
	_tick(0.45)
	lost = _parry_hit("projetador")
	_check(lost > 0, "parry cedo devia tomar o golpe")
	_check(parry.last_outcome == "early_stun" and float(game.player_stun_timer) > 0.0, "parry cedo: %s stun=%.2f" % [parry.last_outcome, float(game.player_stun_timer)])
	# Cedo demais, nada vindo: um pouco de armadura.
	parry.cooldown = 0.0
	game.player_stun_timer = 0.0
	_check(game._try_arm_lacerante_empower(), "parry cedo demais nao armou")
	_tick(RTAcorrentadaParry.LATE_END + 0.05)
	_check(parry.last_outcome == "too_early_armor", "cedo demais: " + parry.last_outcome)
	_check(is_equal_approx(ctl.armor(), RTAcorrentadaParry.WHIFF_ARMOR), "cedo demais sem armadura (%.1f)" % ctl.armor())
	_tick(RTAcorrentadaParry.WHIFF_ARMOR_TIME + 0.1)
	_check(is_equal_approx(ctl.armor(), 0.0), "armadura devia acabar")
	# Ultimate de chefe: nao apara e o aperto continua valendo.
	parry.cooldown = 0.0
	_check(game._try_arm_lacerante_empower(), "parry na ult nao armou")
	_tick(0.12)
	_check(game._damage_source_is_boss_ultimate("boss_wave"), "boss_wave devia ser ult de chefe")
	lost = _parry_hit("boss_wave")
	_check(lost > 0, "ult de chefe nao pode ser aparada")
	_check(parry.last_outcome == "refused_boss_ult", "ult de chefe: " + parry.last_outcome)
	_check(parry.press_t >= 0.0, "a recusa nao devia gastar o parry")
	_tick(0.05)
	lost = _parry_hit("projetador")
	_check(lost == 0 and parry.last_outcome == "success", "depois da recusa o parry devia aparar o golpe comum")
	_tick(1.0)
	ctl.world_time_scale(1.0)
	print("ACORRENTADA_PARRY success=ok early=stun too_early=armor boss_ult=refused")


func _test_parry_arrows() -> void:
	_reset_scene(_center())
	_check(RTAcorrentadaParry.threat_tier(0.02) == 2, "seta vermelha")
	_check(RTAcorrentadaParry.threat_tier(0.2) == 1, "seta amarela forte")
	_check(RTAcorrentadaParry.threat_tier(0.7) == 0, "seta amarela fraca")
	game.enemy_bullets.append({"pos": Vector2(game.player_pos) + Vector2(-120.0, 0.0), "dir": Vector2.RIGHT, "life": 2.0, "damage": 10, "radius": 20.0, "type": "projetador"})
	game.enemy_bullets.append({"pos": Vector2(game.player_pos) + Vector2(0.0, -120.0), "dir": Vector2.DOWN, "life": 2.0, "damage": 10, "radius": 20.0, "type": "boss_wave"})
	_tick(STEP)
	_check(ctl.parry.threats.size() == 1, "setas: so o golpe aparavel (%d)" % ctl.parry.threats.size())
	if not ctl.parry.threats.is_empty():
		_check(Vector2(ctl.parry.threats[0]["from"]).x < -0.9, "seta devia vir da esquerda")
	game.enemy_bullets.clear()


func _test_ult_swap() -> void:
	_reset_scene(_center())
	var enemy: Dictionary = _spawn(Vector2(120.0, 0.0), false)
	ctl.cast_skill(Vector2(enemy["pos"]))
	_check(ctl.grapple.phase != "" and not ctl.grapple.absorbing(), "fora da ult o Q devia ser Agarrao")
	_tick(0.6)
	game.last_secondary_time = game.time_alive
	ctl.begin_ultimate()
	_check(ctl.ult_active(), "ult nao ativou")
	_check(is_equal_approx(ctl.armor(), RTAcorrentadaController.ULT_ARMOR), "ult sem armadura")
	_check(is_equal_approx(ctl.skill_cooldown(), RTAcorrentadaController.ABSORB_COOLDOWN), "recarga da Absorcao")
	enemy["pos"] = Vector2(game.player_pos) + Vector2(100.0, 0.0)
	game.player_hp = 50000
	var hp_before: float = float(enemy["hp"])
	ctl.cast_skill(Vector2(enemy["pos"]))
	_check(ctl.grapple.absorbing() and ctl.grapple.phase == "", "na ult o Q devia virar Absorcao")
	_tick(RTAcorrentadaGrapple.ABSORB_DURATION + 0.1)
	_check(float(enemy["hp"]) < hp_before, "Absorcao nao causou dano")
	_check(int(game.player_hp) > 50000, "Absorcao nao curou (%d)" % int(game.player_hp))
	_check(ctl.burns.has(int(enemy.get("uid", -1))), "golpe na ult devia queimar")
	_tick(RTAcorrentadaController.ULT_DURATION)
	_check(not ctl.ult_active(), "ult devia acabar")
	_check(is_equal_approx(ctl.skill_cooldown(), RTAcorrentadaController.SKILL_COOLDOWN), "depois da ult volta o Agarrao")
	print("ACORRENTADA_ULT swap=absorb heal=%d" % (int(game.player_hp) - 50000))


func _test_attack_speed() -> void:
	_reset_scene(_center())
	game.last_secondary_time = game.time_alive
	var cooldown_interval: float = game._current_attack_interval()
	_check(is_equal_approx(ctl.attack_speed_multiplier(), 1.0 + RTAcorrentadaController.ATTACK_SPEED_BONUS), "recarga: sem bonus")
	game.last_secondary_time = game.time_alive - 999.0
	_check(ctl.ult_ready(), "ult devia estar pronta")
	_check(is_equal_approx(ctl.attack_speed_multiplier(), 1.0 + RTAcorrentadaController.ATTACK_SPEED_BONUS), "pronta: sem bonus")
	game.last_secondary_time = game.time_alive
	ctl.begin_ultimate()
	var ult_interval: float = game._current_attack_interval()
	_check(is_equal_approx(ctl.attack_speed_multiplier(), 1.0), "na ult o bonus devia sumir")
	_check(ult_interval > cooldown_interval * 1.2, "intervalo na ult %.3f vs fora %.3f" % [ult_interval, cooldown_interval])
	print("ACORRENTADA_ATTACK_SPEED outside=%.3f ult=%.3f" % [cooldown_interval, ult_interval])


# --- Pulo (TP) ---------------------------------------------------------------------------

## Trecho livre de objetos para pular para a direita (ponto de partida).
func _free_lane() -> Vector2:
	var world: Vector2 = Vector2(game.WORLD_SIZE)
	var feet: Vector2 = RTMapPropColliders.PLAYER_FEET
	var y: float = 400.0
	while y < world.y - 400.0:
		var x: float = 400.0
		while x < world.x - 800.0:
			var ok: bool = true
			var d: float = 0.0
			while d <= 420.0:
				if RTMapPropColliders.distance_at(game, Vector2(x + d, y) + feet) < 40.0:
					ok = false
					break
				d += 16.0
			if ok:
				return Vector2(x, y)
			x += 96.0
		y += 96.0
	return _center()


## Ponto de partida a esquerda de um objeto solido, com pouso livre depois dele.
## Vector2.INF se o mapa nao tem objeto que caiba no pulo.
func _prop_lane(jump_len: float) -> Vector2:
	if not RTMapPropColliders.active(game):
		return Vector2.INF
	var world: Vector2 = Vector2(game.WORLD_SIZE)
	var feet: Vector2 = RTMapPropColliders.PLAYER_FEET
	var y: float = 300.0
	while y < world.y - 300.0:
		var x: float = 300.0
		while x < world.x - 600.0:
			var start := Vector2(x, y)
			if RTMapPropColliders.distance_at(game, start + feet) > 30.0 and RTMapPropColliders.distance_at(game, start + Vector2(jump_len, 0.0) + feet) > 30.0:
				var d: float = 40.0
				while d < jump_len - 40.0:
					if RTMapPropColliders.distance_at(game, start + Vector2(d, 0.0) + feet) < -4.0:
						return start
					d += 8.0
			x += 48.0
		y += 48.0
	return Vector2.INF


func _jump_right() -> void:
	game.tp_cooldown_pending = false
	game.last_dash_time = -999.0
	game._execute_teleport(Vector2(game.player_pos) + Vector2.RIGHT * float(game.PLAYER_DASH_DISTANCE))


func _test_jump() -> void:
	var jump: RTAcorrentadaJump = ctl.jump
	var expected_len: float = float(game.PLAYER_DASH_DISTANCE) * RTAcorrentadaJump.DISTANCE_RATIO
	# Recarga menor que a do teleporte comum (mesmos multiplicadores de aura e pacto).
	var mults: float = float(game.AuraSystem.dash_cooldown_multiplier(game.aura_state, 0)) * float(game._boss_pacts().m("dash_cd"))
	var plain_cd: float = float(game.player_dash_cooldown) * mults
	var jump_cd: float = float(game._current_dash_cooldown())
	_check(jump_cd < plain_cd - 0.1, "recarga do pulo %.2f nao e menor que a do TP %.2f" % [jump_cd, plain_cd])
	_check(is_equal_approx(jump_cd, RTAcorrentadaJump.cooldown_from(float(game.player_dash_cooldown)) * mults), "recarga do pulo fora da conta")
	# Distancia: 75% do teleporte, com altura e imune no meio do pulo.
	_reset_scene(_free_lane())
	var start: Vector2 = game.player_pos
	_jump_right()
	_check(jump.active, "pulo nao comecou")
	_check(ctl.locks_movement(), "pulo devia travar o analogico")
	_check(not ctl.try_attack(), "nao deve atacar no ar")
	_tick(RTAcorrentadaJump.DURATION * 0.5)
	_check(ctl.airborne() and ctl.hop_height() > 30.0, "meio do pulo devia estar no ar e alto (h=%.1f)" % ctl.hop_height())
	# Ult do caranguejo (onda) no ar: nem dano nem efeito.
	var hp_air: int = int(game.player_hp)
	game._damage_player(400, "boss1_wave")
	_check(int(game.player_hp) == hp_air, "no ar tomou dano da ult do caranguejo")
	_tick(RTAcorrentadaJump.DURATION)
	_check(not jump.active and jump.last_result == "landed", "pulo nao pousou: " + jump.last_result)
	var moved: float = Vector2(game.player_pos).distance_to(start)
	_check(absf(moved - expected_len) < 2.0, "distancia do pulo %.1f (esperado %.1f)" % [moved, expected_len])
	var hp_ground: int = int(game.player_hp)
	game._damage_player(40, "contact")
	_check(int(game.player_hp) < hp_ground, "no chao depois do pulo devia tomar dano")
	# Inimigo pequeno no caminho: passa por cima e pousa do outro lado.
	_reset_scene(_free_lane())
	var small: Dictionary = _spawn(Vector2(expected_len * 0.5, 0.0), false)
	_jump_right()
	_tick(RTAcorrentadaJump.DURATION + 0.1)
	_check(jump.last_result == "landed" and float(game.player_pos.x) > float(small["pos"].x) + 40.0, "pequeno: nao passou por cima (%s x=%.1f)" % [jump.last_result, float(game.player_pos.x)])
	# Inimigo grande no caminho: barra o pulo antes dele.
	_reset_scene(_free_lane())
	var large: Dictionary = _spawn(Vector2(expected_len * 0.5, 0.0), true)
	_jump_right()
	_tick(RTAcorrentadaJump.DURATION + 0.1)
	_check(jump.last_result == "bumped", "grande: devia barrar, resultado=" + jump.last_result)
	_check(float(game.player_pos.x) < float(large["pos"].x), "grande: passou por cima (x=%.1f)" % float(game.player_pos.x))
	# Objeto solido (pedra, cacto, cerca): passa por cima e cai fora dele. A fase 2 tem
	# objetos solidos (map_props_collision_smoke); a 1 nao.
	game._advance_to_phase(2)
	game.mode = "game"
	game.enemies.clear()
	var prop_note: String = "none"
	var lane: Vector2 = _prop_lane(expected_len)
	_check(lane != Vector2.INF, "objeto: nenhum objeto solido da fase 2 cabe no pulo")
	if lane != Vector2.INF:
		_reset_scene(lane)
		_jump_right()
		_tick(RTAcorrentadaJump.DURATION + 0.1)
		var feet: Vector2 = Vector2(game.player_pos) + RTMapPropColliders.PLAYER_FEET
		_check(float(game.player_pos.x) > lane.x + expected_len * 0.8, "objeto: ficou preso antes (x=%.1f)" % (float(game.player_pos.x) - lane.x))
		_check(RTMapPropColliders.distance_at(game, feet) >= RTMapPropColliders.PLAYER_RADIUS - 1.0, "objeto: pousou dentro do solido")
		prop_note = "crossed"
	print("ACORRENTADA_JUMP len=%.1f cd=%.2f/%.2f prop=%s" % [expected_len, jump_cd, plain_cd, prop_note])
	_reset_scene(_center())


func _cleanup(code: int) -> void:
	if game != null:
		game.mode = "menu"
		game.visible = false
		game.set_process(false)
		game.set_physics_process(false)
		game._cleanup_runtime_resources()
		root.remove_child(game)
		game.free()
		game = null
	quit(code)
