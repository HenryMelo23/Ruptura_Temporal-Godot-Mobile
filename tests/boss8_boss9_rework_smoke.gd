extends SceneTree

## Smoke do rework dos chefes 8 e 9 (02/12/2026):
## CASCO-DE-SOL: Hora Marcada (anuncio, setor, pares, hora adiantada), Piao do Sol
## (caminho com ricochetes dentro da arena, brasas, tonto) e Eclipse Rebobinado
## (para, inverte, volta ao casco, casco rachado).
## MATRIARCA: Farol dos Oito Olhos (passos, pre-linha, 8 feixes, bote), Tear da
## Cripta (fios, vibracao, corrida pelo fio, luz queima), Escuta no Apagao (parado
## = silencio, andando = queda) e Mil Olhos em Orbita (anel, giro, 2 olhos = bote,
## cega ao quebrar). Mais o pacote de replica dos dois.

var game: Node
var failed := false
var checks := 0


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failed = true
	push_error("BOSS89_REWORK_FAIL " + message)


func _initialize() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _step8(seconds: float, clear_bullets: bool = false, pin: Vector2 = Vector2.INF) -> void:
	var dt := 1.0 / 30.0
	for i in range(int(round(seconds / dt))):
		game.time_alive += dt
		game.sertao_controller.update(dt)
		game._update_boss(dt)
		if clear_bullets:
			game.sertao_controller.bullets.clear()
		if pin != Vector2.INF:
			game.player_pos = pin


func _until8(want: String, seconds: float, pin: Vector2 = Vector2.INF) -> void:
	for i in range(int(seconds * 30.0)):
		_step8(1.0 / 30.0, true, pin)
		if game.boss8_controller.mode == want:
			return


func _step9(seconds: float, pin: Vector2 = Vector2.INF, drift: Vector2 = Vector2.ZERO) -> void:
	var dt := 1.0 / 30.0
	for i in range(int(round(seconds / dt))):
		game.time_alive += dt
		if pin != Vector2.INF:
			pin += drift * dt
			game.player_pos = pin
		game.cripta_controller.update(dt)
		game._update_boss(dt)
		if pin != Vector2.INF:
			game.player_pos = pin


func _call_boss() -> void:
	game.boss_ready = true
	game.experimental_boss_altar_authorized = true
	game.experimental_boss_altar_used = true
	game.boss_call_timer = -1.0
	game.boss_active = false
	game.boss_dead = false
	game._start_boss_call_local()
	game.boss_call_timer = 0.0
	game._update_boss_call(0.016)


func _tex_is(prefix: String) -> bool:
	var tex: Texture2D = game._boss_texture()
	return tex != null and tex.resource_path.get_file().begins_with(prefix)


func _fresh_hp() -> void:
	game.player_hp = game.player_hp_max
	game.save_controller.run_retry_invulnerability_timer = 0.0
	game.sertao_controller.hit_lock = 0.0
	game.sertao_controller.hit_lock_by_peer.clear()


func _run() -> void:
	await process_frame
	game._start_game()
	game.mode = "game"
	_boss8()
	_boss9()
	game._cleanup_runtime_resources()
	root.remove_child(game)
	game.queue_free()
	for _frame in range(3):
		await process_frame
	if not failed:
		print("BOSS89_REWORK_SMOKE_OK checks=%d" % checks)
	quit(1 if failed else 0)


# ================================================================ CASCO-DE-SOL
func _boss8() -> void:
	var s8: RTSertaoController = game.sertao_controller
	var b8: RTBoss8Controller = game.boss8_controller
	game._advance_to_phase(8)
	game.mode = "game"
	game.enemies.clear()
	_call_boss()
	_check(game.boss_active and b8.mode == "entry", "chefe 8 nao entrou")
	_step8(3.0, true)
	_check(b8.mode != "entry", "chefe 8 preso na entrada")
	var sk: RTBoss8SundialSkills = b8.sk
	var home: Vector2 = game.boss_pos

	# ---- Hora Marcada, estagio 1: primeira hora = onde o jogador esta.
	b8.stage = 1
	game.boss_pos = home
	var pin: Vector2 = home + Vector2(0, 320)   # VI horas
	game.player_pos = pin
	b8._set_mode("walk", "walk")
	sk.start_hora(b8)
	_check(b8.mode == "hora" and sk.hours.size() == 3, "hora marcada: 3 horas no estagio 1")
	_check(b8.anim == "chime" and _tex_is("boss8_chime_"), "badalada no casco deveria usar boss8_chime")
	_check(int(sk.hours[0][0]) == 6 and RTBoss8SundialSkills.hour_at(sk.dial_center, pin) == 6, "primeira hora deveria ser a do jogador (VI): %s" % str(sk.hours))
	_check(RTBoss8SundialSkills.sector_has(sk.dial_center, 6, pin) and not RTBoss8SundialSkills.sector_has(sk.dial_center, 12, pin), "setor VI contem o jogador")
	for i in range(1, sk.hours.size()):
		var gap: int = absi(int(sk.hours[i][0]) - int(sk.hours[i - 1][0]))
		_check(mini(gap, 12 - gap) >= 2, "horas seguidas deveriam ficar longe: %s" % str(sk.hours))
	_step8(0.2, false, pin)
	_check(s8.bullets.size() > 0, "badalada do anuncio deveria soltar o anel")
	s8.bullets.clear()
	_fresh_hp()
	var hp0: int = int(game.player_hp)
	_step8(sk.reveal_total() + RTBoss8SundialSkills.HORA_CHARGE - 0.15 - 0.2, true, pin)
	_check(sk.blasted == 0 and int(game.player_hp) == hp0, "setor nao pode ferir antes de encher")
	_step8(0.3, true, pin)
	_check(sk.blasted >= 1 and int(game.player_hp) < hp0, "setor VI deveria explodir no jogador")
	# Fugindo para uma hora fora da sequencia: nada.
	var safe_h := 1
	for h in range(1, 13):
		var used := false
		for step in sk.hours:
			if h in step:
				used = true
		if not used:
			safe_h = h
			break
	var safe: Vector2 = sk.dial_center + Vector2.from_angle(RTBoss8SundialSkills.hour_angle(safe_h)) * 400.0
	_fresh_hp()
	hp0 = int(game.player_hp)
	_until8("walk", 4.0, safe)
	_check(int(game.player_hp) == hp0, "hora fora da sequencia deveria ser segura")
	_check(b8.mode == "walk", "hora marcada deveria terminar (modo %s)" % b8.mode)
	# Estagio 2: pares opostos. Estagio 3: 4 passos e hora adiantada.
	b8.stage = 2
	sk.start_hora(b8)
	_check(Array(sk.hours[0]).size() == 2 and RTBoss8SundialSkills.wrap_hour(int(sk.hours[0][0]) + 6) == int(sk.hours[0][1]), "estagio 2 deveria usar horas opostas")
	b8.stage = 3
	sk.start_hora(b8)
	_check(sk.hours.size() == 4, "estagio 3: 4 horas")
	_step8(sk.reveal_total() + RTBoss8SundialSkills.HORA_CHARGE_S3 + 0.05, true, safe)
	_check(sk.echoes.size() >= 1, "estagio 3: a hora deveria adiantar")
	var first: int = int(sk.hours[0][0])
	var adv := false
	for e in sk.echoes:
		if int(e["h"]) == RTBoss8SundialSkills.wrap_hour(first + 1):
			adv = true
	_check(adv, "hora adiantada deveria ser +1 (%d)" % first)
	_until8("walk", 6.0, safe)
	_check(b8.mode == "walk", "hora do estagio 3 deveria terminar")

	# ---- Piao do Sol.
	b8.stage = 2
	game.boss_pos = home
	b8._set_mode("walk", "walk")
	sk.start_piao(b8)
	_check(b8.mode == "retract", "piao comeca recolhendo")
	_step8(RTBoss8SundialSkills.PIAO_RETRACT + 0.05, true, home + Vector2(300, 120))
	_check(b8.mode == "roll_prep" and sk.path.size() >= 3, "piao deveria mostrar o caminho com ricochete: %d pontos" % sk.path.size())
	var arena: Rect2 = game.experimental_phase_controller.boss_encounter_rect().grow(-RTBoss8SundialSkills.PIAO_MARGIN + 2.0)
	var inside := true
	for p in sk.path:
		inside = inside and arena.has_point(Vector2(p))
	_check(inside, "caminho do piao fora da arena")
	var rect_path: Array = RTBoss8SundialSkills.build_path(Rect2(0, 0, 1000, 600), Vector2(500, 300), Vector2(1, 0.2).normalized(), 2, 5000.0)
	_check(rect_path.size() == 4 and is_equal_approx(Vector2(rect_path[1]).x, 1000.0), "ricochete na parede direita: %s" % str(rect_path))
	_step8(RTBoss8SundialSkills.PIAO_TELEGRAPH + 0.05)
	_check(b8.mode == "roll", "piao deveria rolar")
	var start: Vector2 = game.boss_pos
	_step8(0.4)
	var embers := 0
	for bullet in s8.bullets:
		if String(bullet["src"]) == "boss8_brasa" and float(bullet["delay"]) > 0.0:
			embers += 1
	# Uma brasa a cada PIAO_EMBER_STEP percorridos (com ricochete ele pode voltar perto do inicio).
	_check(Vector2(game.boss_pos) != start and embers >= 6, "piao deveria andar e deixar brasas (%d)" % embers)
	var saw_dizzy := false
	for i in range(150):
		_step8(1.0 / 30.0, true)
		if b8.mode == "dizzy":
			saw_dizzy = true
			_check(b8.damage_taken_multiplier() > 1.0, "tonto deveria levar mais dano")
			_check(_tex_is("boss8_dizzy_"), "tonto deveria usar boss8_dizzy")
			break
	_check(saw_dizzy, "piao deveria terminar tonto")
	_until8("walk", RTBoss8SundialSkills.PIAO_DIZZY + 0.2)
	_check(b8.mode == "walk", "piao deveria terminar")

	# ---- Eclipse Rebobinado.
	game.boss_pos = home
	b8._set_mode("walk", "walk")
	b8.attack_cd = 99.0
	b8.stage = 2
	game.boss_hp = game.boss_hp_max * 0.25
	_step8(0.05, false, home + Vector2(0, 360))
	_check(b8.mode == "eclipse" and b8.eclipse_done and b8.stage == 3, "eclipse deveria comecar aos 30%")
	_step8(RTBoss8SundialSkills.ECL_EMIT_END + 0.05, false, home + Vector2(0, 600))
	var frozen := 0
	for bullet in s8.bullets:
		if bool(bullet.get("rewind", false)) and float(bullet["delay"]) > 0.0 and int(bullet["fc"]) == RTSertaoController.COL_FROZEN:
			frozen += 1
	_check(sk.ecl_phase == 1 and frozen > 40 and frozen == s8.bullets.size(), "tempo deveria parar e inverter tudo (%d/%d)" % [frozen, s8.bullets.size()])
	var shell: Vector2 = b8.shell_center()
	var probe: Dictionary = s8.bullets[0]
	var d0: float = Vector2(probe["p"]).distance_to(shell)
	_step8(RTBoss8SundialSkills.ECL_FREEZE + 0.5, false, home + Vector2(1200, 600))
	_check(sk.ecl_phase == 2 and (not s8.bullets.has(probe) or Vector2(probe["p"]).distance_to(shell) < d0 - 60.0), "balas deveriam voltar para o casco")
	var saw_cracked := false
	for i in range(150):
		_step8(1.0 / 30.0, false, home + Vector2(1200, 600))
		if b8.mode == "cracked":
			saw_cracked = true
			break
	_check(saw_cracked and is_equal_approx(b8.damage_taken_multiplier(), RTBoss8SundialSkills.ECL_CRACKED_TAKEN), "casco rachado deveria levar 1,5x")
	_check(_tex_is("boss8_cracked_"), "casco rachado deveria usar boss8_cracked")
	_until8("walk", RTBoss8SundialSkills.ECL_CRACKED + 0.2)
	_check(b8.mode == "walk", "eclipse deveria terminar")

	# ---- Replica do 8.
	b8.stage = 2
	sk.start_hora(b8)
	var snap: Dictionary = b8.visual_snapshot()
	var copy := RTBoss8SundialSkills.new()
	copy.apply_snapshot(Dictionary(snap["sk"]))
	_check(str(copy.hours) == str(sk.hours) and copy.dial_center == sk.dial_center, "replica do mostrador")
	game._damage_boss(game.boss_hp_max * 10.0, "teste")
	_check(game.boss_dead and s8.bullets.is_empty(), "chefe 8 deveria morrer limpo")


# ================================================================ MATRIARCA
func _boss9() -> void:
	var c: RTCriptaController = game.cripta_controller
	var b9: RTBoss9Controller = game.boss9_controller
	game._advance_to_phase(9)
	game.mode = "game"
	game.enemies.clear()
	_call_boss()
	_check(game.boss_active and b9.mode == "entry", "chefe 9 nao entrou")
	var home: Vector2 = game.boss_pos
	var pin: Vector2 = home + Vector2(0, 320)
	_step9(2.0, pin)
	var sk: RTBoss9SilkSkills = b9.sk
	c.pillars = []
	for l in c.lamps:
		l["on"] = false

	# ---- Farol dos Oito Olhos.
	b9.stage = 1
	b9._set_mode("walk", "walk")
	sk.start_farol(b9, Vector2.RIGHT)
	_check(b9.mode == "olhar" and b9.beam_dirs().size() == 4, "farol: 4 feixes no estagio 1")
	var a0: float = Vector2(b9.beam_dirs()[0]).angle()
	var far: Vector2 = b9.eye_pos() + Vector2.from_angle(a0 + PI * 0.125) * 400.0   # entre dois feixes
	_step9(RTBoss9SilkSkills.FAROL_STEP - RTBoss9SilkSkills.FAROL_WARN + 0.05, far)
	_check(not sk.next_dirs(b9).is_empty(), "pre-linha do proximo passo")
	_step9(RTBoss9SilkSkills.FAROL_WARN, far)
	var a1: float = Vector2(b9.beam_dirs()[0]).angle()
	_check(absf(wrapf(a1 - a0 - PI * 0.25, -PI, PI)) < 0.01, "farol deveria girar 45 graus por passo")
	var caught_at: Vector2 = b9.eye_pos() + Vector2(b9.beam_dirs()[0]) * 300.0
	_step9(0.5, caught_at)
	_check(b9.mode == "pounce_warn" or b9.mode == "pounce", "visto no feixe deveria levar bote (modo %s)" % b9.mode)
	b9.stage = 2
	sk.start_farol(b9, Vector2.RIGHT)
	_check(b9.beam_dirs().size() == 8, "farol: 8 feixes no estagio 2")
	_step9(RTBoss9SilkSkills.FAROL_STEPS * RTBoss9SilkSkills.FAROL_STEP_S2 + 0.2, b9.eye_pos() + Vector2(1500, 0))
	_check(b9.mode != "olhar", "farol deveria acabar")
	b9.daze = 0.0
	b9.stage = 1

	# ---- Tear da Cripta.
	game.boss_pos = home
	b9._set_mode("walk", "walk")
	c.threads.clear()
	sk.start_tear(b9)
	_check(b9.anim == "weave" and _tex_is("boss9_weave_"), "tear deveria usar boss9_weave")
	b9.attack_cd = 99.0
	b9.ambush_cd = 99.0
	_step9(1.3, pin)
	var tear: Array = c.threads.filter(func(th): return bool(th.get("tear", false)))
	_check(tear.size() == 3, "tear deveria estender 3 fios: %d" % tear.size())
	_check(b9.mode == "walk", "tear deveria terminar")
	var th: Dictionary = tear[0]
	var mid: Vector2 = Vector2(th["a"]).lerp(Vector2(th["b"]), 0.5)
	game.boss_pos = Vector2(th["a"]) + (Vector2(th["a"]) - Vector2(th["b"])).normalized() * 200.0
	sk.ride_cd = 0.0
	b9.attack_cd = 99.0
	b9.ambush_cd = 99.0
	var foot_pin: Vector2 = mid - Vector2(0, 30)
	_step9(0.05, foot_pin)
	_check(b9.mode == "ride_warn" and sk.ride_pulse(b9) != Vector2.INF, "encostar no fio deveria fazer a teia vibrar (modo %s)" % b9.mode)
	var touch: Vector2 = sk.ride_path[2]
	_check(touch.distance_to(mid) < 40.0, "ela deveria mirar o ponto tocado")
	game.player_hp = game.player_hp_max
	game.save_controller.run_retry_invulnerability_timer = 0.0
	var hp0: int = int(game.player_hp)
	_step9(RTBoss9SilkSkills.RIDE_WARN + 0.05, touch)
	_check(b9.mode == "ride" and _tex_is("boss9_ride_"), "depois do aviso ela corre pelo fio (boss9_ride)")
	for i in range(60):
		_step9(1.0 / 30.0, touch)
		if b9.mode != "ride":
			break
	_check(Vector2(game.boss_pos).distance_to(touch) < 2.0 and int(game.player_hp) < hp0 and b9.daze > 0.0, "corrida deveria acabar no ponto tocado e ferir")
	_check(sk.ride_cd > 0.0, "corrida com recarga")
	# A luz queima o fio.
	var lamp: Dictionary = c.lamps[0]
	var th2: Dictionary = tear[1]
	lamp["pos"] = Vector2(th2["a"]).lerp(Vector2(th2["b"]), 0.5) + Vector2(0, 40)
	lamp["on"] = true
	lamp["t"] = 0.0
	lamp["life"] = 30.0
	b9.daze = 0.0
	_step9(RTBoss9SilkSkills.TEAR_BURN + 0.3, home + Vector2(-900, -500))
	_check(not c.threads.has(th2), "a luz deveria queimar o fio")
	for l in c.lamps:
		l["on"] = false
	c.threads.clear()

	# ---- Escuta no Apagao.
	game.boss_pos = home
	b9.daze = 0.0
	b9._set_mode("walk", "walk")
	b9.blackout_done = true
	sk.start_escuta(b9)
	_check(b9.mode == "escuta" and b9.blackout > 0.0, "escuta comeca no apagao")
	var still: Vector2 = home + Vector2(250, 250)
	_step9(RTBoss9SilkSkills.ESCUTA_CLIMB + RTBoss9SilkSkills.ESCUTA_HUNT + RTBoss9SilkSkills.ESCUTA_BEAT + 0.1, still)
	_check(sk.esc_sub == "hiss" and sk.esc_heard.is_empty(), "parada, ela nao deveria ouvir (%s)" % sk.esc_sub)
	_check(b9.damage_taken_multiplier() < 0.5, "no teto quase nao leva dano")
	_step9(0.7, still)
	_check(sk.esc_sub == "hunt", "depois do silencio volta a cacar")
	game.player_hp = game.player_hp_max
	hp0 = int(game.player_hp)
	var walker: Vector2 = still
	var saw_drop := false
	for i in range(int(30 * (RTBoss9SilkSkills.ESCUTA_HUNT + RTBoss9SilkSkills.ESCUTA_BEAT + 0.2))):
		_step9(1.0 / 30.0, walker, Vector2(120, 0))
		walker = game.player_pos
		if sk.esc_sub == "drop":
			saw_drop = true
			break
	_check(saw_drop and not sk.esc_heard.is_empty(), "andando na batida, ela deveria ouvir")
	var drop_at: Vector2 = sk.esc_target
	_step9(RTBoss9SilkSkills.ESCUTA_DROP + 0.05, drop_at)
	_check(Vector2(game.boss_pos).distance_to(drop_at) < 1.0 and int(game.player_hp) < hp0, "queda no ultimo som deveria ferir")
	_step9(8.0, still)
	_check(b9.mode != "escuta" and b9.blackout <= 1.0, "escuta deveria terminar (modo %s, sub %s)" % [b9.mode, sk.esc_sub])
	_check(sk.esc_cycle >= RTBoss9SilkSkills.ESCUTA_CYCLES, "3 escutas")

	# ---- Mil Olhos em Orbita.
	b9.daze = 0.0
	b9.blind = 0.0
	b9.height = 0.0
	b9.blackout = 0.0
	game.enemies.clear()
	game.boss_pos = home
	game.player_pos = home + Vector2(0, 300)
	b9._set_mode("walk", "walk")
	b9._start_mil_olhos()
	var eyes: Array = b9.watchers()
	_check(eyes.size() == 6 and sk.orbit_on, "6 olhos em orbita")
	var center: Vector2 = sk.orbit_center
	var outside: Vector2 = center + Vector2(0, -RTBoss9SilkSkills.ORBIT_RADIUS - 500.0)
	_step9(0.6, outside)
	var on_ring := true
	for e in eyes:
		on_ring = on_ring and absf(Vector2(e["pos"]).distance_to(center) - RTBoss9SilkSkills.ORBIT_RADIUS) < 30.0
	_check(on_ring, "olhos deveriam ficar no anel")
	var ang0: float = sk.orbit_angle
	_step9(RTBoss9SilkSkills.ORBIT_STEP, outside)
	_check(is_equal_approx(wrapf(sk.orbit_angle - ang0, -PI, PI), RTBoss9SilkSkills.ORBIT_TURN), "anel deveria girar 30 graus a cada 2 s")
	var seen: Dictionary = sk.seen_by_eyes(b9, eyes)
	_check(int(seen.get("n", 0)) < 2, "longe do anel, atras dos olhos: nao deveria ser vista por 2")
	b9.eye_watch = 0.0
	_step9(0.1, center)
	_check(int(sk.seen_by_eyes(b9, eyes).get("n", 0)) >= 2 and (b9.mode == "pounce_warn" or b9.mode == "pounce"), "no centro, 2 olhos = bote na hora (modo %s)" % b9.mode)
	for e in eyes:
		e["hp"] = -1.0
	game.enemies = game.enemies.filter(func(e): return float(e.get("hp", 0.0)) > 0.0)
	_step9(3.0, outside)
	_check(not sk.orbit_on and b9.blind > 0.0, "quebrou os olhos: ela fica cega")

	# ---- Replica do 9.
	sk.start_farol(b9, Vector2.UP)
	var snap: Dictionary = b9.visual_snapshot()
	var copy := RTBoss9SilkSkills.new()
	copy.apply_snapshot(Dictionary(snap["sk"]))
	_check(is_equal_approx(copy.farol_base, sk.farol_base) and copy.esc_cycle == sk.esc_cycle, "replica da matriarca")
	game._damage_boss(game.boss_hp_max * 10.0, "teste")
	_check(game.boss_dead and c.threads.filter(func(t): return bool(t.get("tear", false))).is_empty(), "chefe 9 deveria morrer limpo")
