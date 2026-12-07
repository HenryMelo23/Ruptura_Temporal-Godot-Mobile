extends SceneTree

## Smoke do lote 03/12 (bosses): corpo pesado, clones do Pai-Rato, bolhas e
## volta no tempo do Caranguejo, curva dos itens de velocidade e a habilidade
## nova da Necrose da UMBRA.
## godot4 --headless --path . --audio-driver Dummy --script tests/boss_body_dec03_smoke.gd
## Roda na sandbox de user:// (UserDataSandbox liga sozinho com tests/).

const Body = preload("res://scripts/systems/bosses/boss_body_physics.gd")
const Burst = preload("res://scripts/systems/bosses/boss3_clone_burst.gd")
const SpeedCurve = preload("res://scripts/systems/cards/speed_item_curve.gd")
const Vigil = preload("res://scripts/systems/bosses/umbra_candle_vigil.gd")
const VigilFx = preload("res://scripts/presentation/umbra_candle_vigil_presentation.gd")

var game: Node
var failures: Array[String] = []


func _initialize() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	game.orientation_poll_timer = 9999.0
	root.add_child(game)
	call_deferred("_run")


func _check(ok: bool, msg: String) -> void:
	if not ok:
		failures.append(msg)
		push_error("BOSS_BODY_DEC03 FAIL: " + msg)


func _fresh_boss(phase: int) -> void:
	game.forced_initial_phase = phase
	game.run_tutorial_enabled = false
	game._start_game()
	if game._tutorial_active():
		game._finish_tutorial(false)
	game.set_process(false)
	game.tutorial_state = game.TUTORIAL_STATE_NONE
	game.player_start_down_fall_timer = 0.0
	game.player_start_down_landing_timer = 0.0
	game.mode = "game"
	game.is_multiplayer = false
	game.enemies.clear()
	game.spawn_timer = 9999.0
	game.arauto_spawned = true
	game.player_hp_max = 5000.0
	game.player_hp = 5000.0
	game.phase_started_at = game.time_alive
	game.boss_ready = true
	game.experimental_boss_altar_authorized = true
	game.experimental_boss_altar_used = true
	game.boss_call_timer = -1.0
	game._start_boss_call_local()
	game.boss_call_timer = 0.0
	game._update_boss_call(0.016)


func _settle_boss() -> bool:
	for i in range(240):
		if Body.solid(game):
			return true
		game.player_hp = game.player_hp_max
		game.player_pos = Vector2(game.boss_pos) + Vector2(0, 600)
		game._process(0.05)
	return Body.solid(game)


func _opaque_half_width() -> float:
	var tex: Texture2D = game._boss_texture()
	if tex == null:
		return 0.0
	var img: Image = tex.get_image()
	if img.is_compressed():
		img.decompress()
	var size: Vector2 = game._boss_draw_size()
	var sc: float = minf(size.x / img.get_width(), size.y / img.get_height())
	var lo := INF
	var hi := -INF
	for y in range(0, img.get_height(), 3):
		for x in range(0, img.get_width(), 3):
			if img.get_pixel(x, y).a > 0.5:
				lo = minf(lo, x)
				hi = maxf(hi, x)
	return (hi - lo) * 0.5 * sc


## 1. Corpo pesado: desliza, nao empurra, cospe quando cai em cima.
## (Matriarca e outros com desenho proprio ficam maiores que a textura base;
## a conferencia visual fica em .agent_logs/gifs/boss_body_dec03_overlay.png.)
func _check_body(phase: int) -> void:
	_fresh_boss(phase)
	if not _settle_boss():
		_check(false, "phase %d: corpo nunca ficou solido" % phase)
		return
	var physics = game.boss_body_physics
	var ext: Vector2 = Body.extents(phase)
	var half: float = _opaque_half_width()
	_check(half <= 0.0 or (ext.x >= half * 0.4 and ext.x <= half * 1.5), "phase %d: meia-largura %.0f incoerente com sprite (%.0f)" % [phase, ext.x, half])
	var center: Vector2 = Body.body_center(game)
	var boss_before: Vector2 = game.boss_pos
	# Encostando de lado: desliza para a borda, sem empurrar o boss.
	physics.reset()
	physics.last_boss_pos = game.boss_pos
	physics.was_solid = true
	game.player_pos = center + (Body.edge_point(game, Vector2(1, 0.08).normalized()) - center) * 0.85
	physics.update(game, 0.016)
	_check(absf(Body.norm_distance(game, game.player_pos) - 1.0) < 0.02, "phase %d: nao deslizou para a borda (%.2f)" % [phase, Body.norm_distance(game, game.player_pos)])
	_check(Vector2(game.boss_pos).is_equal_approx(boss_before), "phase %d: jogador empurrou o boss" % phase)
	_check(Body.touching(game, game.player_pos), "phase %d: borda nao conta como contato" % phase)
	# Andando contra o boss por 1 s (de varios lados): nunca entra.
	var deepest := INF
	for side in [Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		game.player_pos = game._clamp_player_world(Body.edge_point(game, side, 160.0))
		for i in range(40):
			game.player_pos = game._clamp_player_world(game.player_pos + (center - game.player_pos).normalized() * float(game.player_speed) / 60.0)
			physics.update(game, 1.0 / 60.0)
			deepest = minf(deepest, Body.norm_distance(game, game.player_pos))
	_check(deepest >= 0.98, "phase %d: atravessou o corpo (%.2f)" % [phase, deepest])
	_check(Vector2(game.boss_pos).is_equal_approx(boss_before), "phase %d: boss mudou de lugar" % phase)
	# Boss chega em cima (teleporte/pouso): a jogadora e cuspida.
	physics.reset()
	physics.last_boss_pos = game.boss_pos + Vector2(400, 0)
	physics.was_solid = true
	game.player_pos = center + Vector2(4, 3)
	var spits_before: int = physics.spits
	for i in range(20):
		physics.update(game, 1.0 / 60.0)
	_check(physics.spits == spits_before + 1, "phase %d: nao cuspiu" % phase)
	_check(Body.norm_distance(game, game.player_pos) >= 1.0, "phase %d: ficou dentro depois de cuspida (%.2f)" % [phase, Body.norm_distance(game, game.player_pos)])
	_check(game.player_pos.y >= center.y - 1.0, "phase %d: cuspida para tras do sprite" % phase)
	_check(game._clamp_player_world(game.player_pos).distance_to(game.player_pos) < 1.0, "phase %d: cuspida para dentro de parede" % phase)
	print("BODY phase=%d ext=%s sprite_half=%.0f spit_to=%s" % [phase, ext, half, game.player_pos - center])


## Cuspida no canto do mapa: escolhe a saida livre.
func _check_corner_spit() -> void:
	_fresh_boss(1)
	_settle_boss()
	var physics = game.boss_body_physics
	game.boss_attack_timer = 999.0
	game.boss_pos = Vector2(game.PLAYER_WORLD_MARGIN) + Vector2(30, 30)
	physics.reset()
	physics.last_boss_pos = game.boss_pos + Vector2(500, 500)
	physics.was_solid = true
	game.player_pos = game._clamp_player_world(Body.body_center(game) - Vector2(10, 10))
	for i in range(20):
		physics.update(game, 1.0 / 60.0)
	_check(Body.norm_distance(game, game.player_pos) >= 1.0, "canto: continuou dentro do boss")
	_check(game._clamp_player_world(game.player_pos).distance_to(game.player_pos) < 1.0, "canto: saiu para fora do mundo")


## Desenho: o boss vem depois dos jogadores.
func _check_draw_order() -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/presentation/combat_effects_presentation.gd")
	var player_at: int = src.find("game._draw_player(camera)")
	var phantom_at: int = src.find("game._draw_phantom_player(camera)")
	var boss_at: int = src.find("game._draw_boss_world(camera)")
	_check(player_at > 0 and phantom_at > 0 and boss_at > phantom_at and boss_at > player_at, "boss nao e desenhado por cima dos jogadores")
	_check(src.count("game._draw_boss_world(camera)") == 1, "boss desenhado duas vezes")


## 2. Pai-Rato: troca mais lenta e explosao do clone.
func _check_boss3_clones() -> void:
	_fresh_boss(3)
	_settle_boss()
	_check(is_equal_approx(game.BOSS3_MIASMA_CLONE_SWAP, 5.0), "troca entre clones deveria ser 5 s")
	game._end_boss3_miasma(true)
	game._start_boss3_miasma(1)
	_check(game.boss3_miasma_clone_positions.size() == 4, "miasma variante 1 sem 4 clones")
	var boss_start: Vector2 = game.boss_pos
	game._update_boss3_miasma(4.6)
	_check(Vector2(game.boss_pos).is_equal_approx(boss_start), "trocou de lugar antes de 5 s")
	game._update_boss3_miasma(0.5)
	_check(not Vector2(game.boss_pos).is_equal_approx(boss_start), "nao trocou depois de 5 s")
	var clone: Vector2 = game.boss3_miasma_clone_positions[0]
	game.player_pos = game._clamp_player_world(clone + Vector2(230, 0))
	var hp_before: float = game.player_hp
	_check(game._register_boss3_clone_hit(clone), "tiro no clone nao registrou")
	_check(game.boss3_miasma_clone_positions.size() == 3, "clone acertado nao se desfez")
	var burst_data: Dictionary = game.boss3_clone_burst.bursts[-1]
	var dir: Vector2 = Vector2(burst_data["dir"])
	_check(dir.dot((game.player_pos - clone).normalized()) > 0.95, "explosao nao aponta para o jogador")
	_check(int(burst_data["count"]) >= Burst.BLAST_MIN, "explosao com poucos circulos")
	# Aviso antes: nada de dano durante o aviso.
	game.boss3_clone_burst.update(game, Burst.WARN * 0.9)
	_check(game.player_hp == hp_before, "dano antes do aviso acabar")
	game.boss3_clone_burst.update(game, Burst.WARN)
	_check(game.player_hp < hp_before, "explosao nao acertou quem ficou na linha")
	# Quem sai de lado nao toma dano.
	var clone2: Vector2 = game.boss3_miasma_clone_positions[0]
	game.player_pos = game._clamp_player_world(clone2 + Vector2(0, 220))
	game._register_boss3_clone_hit(clone2)
	game.player_pos += Vector2(180, 0)
	game.player_hp = game.player_hp_max
	game.boss3_clone_burst.update(game, Burst.WARN + 1.0)
	_check(game.player_hp == game.player_hp_max, "explosao acertou quem saiu da linha")
	print("BOSS3_CLONES swap=%.1f burst_warn=%.2f blasts=%d" % [game.BOSS3_MIASMA_CLONE_SWAP, Burst.WARN, int(burst_data["count"])])


## 3. Caranguejo: bolhas menores e pedagio crescente na volta no tempo.
func _check_boss1() -> void:
	_fresh_boss(1)
	_settle_boss()
	game.enemy_bullets.clear()
	game.boss_attacks.append({"kind": "absorb_retaliation", "age": 0.0, "duration": 4.2, "absorbed": 400.0, "bursts": 2, "shots_per_burst": 3, "fired": 0, "spawn_cd": 0.0, "spin": 0.0})
	game._update_boss_attacks(0.01)
	var bubbles: Array = game.enemy_bullets.filter(func(b): return String(b.get("type", "")) == "boss_pressure_bubble")
	_check(not bubbles.is_empty(), "devolucao nao soltou bolhas")
	var biggest := 0.0
	for b in bubbles:
		biggest = maxf(biggest, float(b["radius"]))
	_check(biggest <= 22.0 * game.BOSS1_ABSORB_BUBBLE_SCALE + 0.01 and biggest < 14.0, "bolhas da devolucao ainda grandes (%.1f)" % biggest)
	# Pedagio da volta no tempo.
	var tide: RTBoss1TideUlt = game.early_boss_controller.tide_ult
	tide.reset_fight()
	_check(is_equal_approx(game.BOSS1_REWIND_BOSS_HEAL, 0.25), "boss deveria curar 25% da vida perdida")
	var tolls: Array = []
	for n in range(1, 6):
		tolls.append(RTBoss1TideUlt.rewind_toll(n))
	_check(tolls[0] < tolls[1] and tolls[1] < tolls[2] and is_equal_approx(tolls[4], RTBoss1TideUlt.REWIND_TOLL_MAX), "pedagio nao cresce por captura")
	tide.on_rewind_started()
	_check(tide.rewind_player_final_hp(1000.0, 1000.0) == 940, "1a captura deveria cobrar 6%")
	tide.on_rewind_started()
	_check(tide.rewind_player_final_hp(1000.0, 1000.0) == 900, "2a captura deveria cobrar 10%")
	_check(tide.rewind_player_final_hp(50.0, 1000.0) == 1, "volta no tempo nao pode matar")
	game.early_boss_controller.reset_boss1_environmental_mechanics()
	_check(tide.rewind_catches == 0, "capturas nao zeram na luta nova")
	print("BOSS1 bubble_max=%.1f tolls=%s" % [biggest, tolls])


## 4. Curva dos itens de velocidade.
func _check_speed_curve() -> void:
	_check(is_equal_approx(SpeedCurve.sample(SpeedCurve.IMPULSO, 1.0), 0.18), "impulso 1 copia")
	_check(SpeedCurve.sample(SpeedCurve.BOTAS, 1.0) < 0.15 and SpeedCurve.sample(SpeedCurve.BOTAS, 5.0) >= 0.6, "botas: comeca baixo, cresce com copias")
	_check(is_equal_approx(SpeedCurve.sample(SpeedCurve.BOTAS, 9.0), 0.6), "botas sem teto")
	_check(is_equal_approx(SpeedCurve.sample(SpeedCurve.VEU, 1.0), 0.25), "veu 1 copia")
	_check(is_equal_approx(SpeedCurve.sample(SpeedCurve.IMPULSO, 1.5), 0.23), "meia copia (Cinzas) nao interpola")
	for curve in [SpeedCurve.IMPULSO, SpeedCurve.BOTAS, SpeedCurve.VEU]:
		for i in range(curve.size() - 1):
			_check(float(curve[i + 1]) > float(curve[i]), "curva nao cresce")
	_check(is_equal_approx(SpeedCurve.cap_total(3.0), 1.0 + SpeedCurve.TOTAL_CAP), "teto total")
	# Pelo runtime: Botas com 1 copia fora de combate.
	_fresh_boss(1)
	game.cards_bought["botas_veludo"] = 1
	var sk = game.skirmish_items_controller
	sk.combat_quiet = 5.0
	_check(absf(float(sk.movement_speed_bonus()) - 0.12) < 0.001, "botas 1 copia no runtime: %.3f" % float(sk.movement_speed_bonus()))
	game.cards_bought["botas_veludo"] = 8
	game.cards_bought["ultimo_impulso"] = 6
	sk.impulso_timer = sk.impulso_duration if sk.impulso_duration > 0.0 else 0.6
	sk.impulso_duration = maxf(0.01, sk.impulso_duration)
	sk.impulso_timer = sk.impulso_duration
	_check(game._new_common_speed_multiplier() <= 1.0 + SpeedCurve.TOTAL_CAP + 0.001, "teto total nao aplicado no runtime")
	game.cards_bought.erase("botas_veludo")
	game.cards_bought.erase("ultimo_impulso")
	print("SPEED impulso=%s botas=%s veu=%s cap=%.2f" % [SpeedCurve.IMPULSO, SpeedCurve.BOTAS, SpeedCurve.VEU, SpeedCurve.TOTAL_CAP])


## 5. UMBRA: Vigilia das Velas (substitui a Missa do Ninho).
func _check_umbra() -> void:
	_fresh_boss(5)
	_settle_boss()
	game.phase5_hazards.clear()
	game.boss_hp_max = 10000.0
	game.boss_hp = 8000.0
	game.boss_pos = game.experimental_phase_controller.boss_encounter_center()
	game.player_pos = game.boss_pos + Vector2(-300, 0)
	# Puxar a Necrose cria o campo de velas apagadas espalhadas pelo mapa.
	game.boss5_dimension = "necrose"
	Vigil.on_necrose_transmute(game)
	var field: Array = Vigil.field(game)
	_check(field.size() == Vigil.FIELD_COUNT, "campo com %d velas" % field.size())
	_check(field.all(func(c): return String(c["state"]) == "unlit"), "velas nascem apagadas")
	var spread := 0.0
	for c in field:
		spread = maxf(spread, Vector2(c["pos"]).distance_to(game.boss_pos))
	_check(spread > 400.0, "velas nao estao espalhadas (%.0f)" % spread)
	game.boss5_ability_cooldowns["MIASMA"] = 0.0
	game._spawn_umbra_action("MIASMA")
	var h: Dictionary = Vigil.active(game)
	_check(not h.is_empty(), "acao MIASMA nao criou a vigilia")
	_check(RTUmbraNecroseMass.active(game).is_empty(), "missa antiga ainda nasce")
	if h.is_empty():
		return
	_check(Vigil.field(game).size() == Vigil.FIELD_COUNT, "a habilidade recriou o campo (deveria reusar)")
	_check(is_equal_approx(Vigil.boss_damage_mult(game, "eletrica"), Vigil.OTHER_DAMAGE_MULT), "outras fontes deveriam render menos na vigilia")
	# 1o toque: so algumas acendem.
	Vigil.update(game, h, Vigil.TOLL_LEAD + 0.01)
	var lit: Array = Vigil.field(game).filter(func(c): return String(c["state"]) == "lit")
	_check(String(h["state"]) == "wait" and lit.size() == Vigil.LIT_PER_TOLL, "1o toque acendeu %d velas" % lit.size())
	_check(Vigil.objective(game) == "PEGUE UMA VELA ACESA", "objetivo errado: " + Vigil.objective(game))
	# Ninguem perto: a chama pula para outras velas.
	var first_lit: Array = lit.map(func(c): return c["pos"])
	game.player_pos = game.boss_pos + Vector2(0, 2000)
	game.player_pos = game._clamp_player_world(game.player_pos)
	for i in range(int((Vigil.HOP_EVERY + 0.1) / 0.05)):
		game.time_alive += 0.05
		Vigil.update(game, h, 0.05)
	var lit2: Array = Vigil.field(game).filter(func(c): return String(c["state"]) == "lit")
	_check(int(h["hops"]) == 1 and lit2.size() >= 1 and not lit2.all(func(c): return first_lit.has(c["pos"])), "chama nao pulou")
	# Pega a luz: a vela vira toco, as outras apagam, ela emite luz.
	game.time_alive += Vigil.IGNITE_TIME + 0.05
	game.player_pos = lit2[0]["pos"]
	Vigil.update(game, h, 0.05)
	_check(String(h["state"]) == "carry", "nao pegou a luz")
	_check(String(lit2[0]["state"]) == "spent", "vela pega nao virou toco")
	_check(Vigil.field(game).filter(func(c): return String(c["state"]) == "lit").is_empty(), "outras velas continuaram acesas")
	_check(Vigil.objective(game).begins_with("LEVE A LUZ À UMBRA"), "objetivo de levar errado")
	var umbra_before: Vector2 = game.boss_pos
	game.player_pos = game.boss_pos + Vector2(-260, 0)
	for i in range(20):
		game._move_umbra(0.05)
		Vigil.update(game, h, 0.05)
	var fled: float = game.boss_pos.distance_to(umbra_before)
	_check(fled > 10.0 and fled <= Vigil.FLEE_SPEED * 1.0 + 1.0 and game.boss_pos.x > umbra_before.x, "UMBRA nao fugiu devagar (%.1f)" % fled)
	var hp_before: float = game.boss_hp
	game.player_pos = game.boss_pos + Vector2(-60, 0)
	Vigil.update(game, h, 0.05)
	_check(int(h["delivered"]) == 1, "entrega nao contou")
	_check(absf(hp_before - game.boss_hp - game.boss_hp_max * Vigil.CANDLE_DAMAGE) < 1.0, "dano da vela errado")
	_check(game.boss_tp_stun_timer > 0.0, "luz nao atordoou")
	# 2o toque: ninguem pega -> apaga, EXPOSTA e UMBRA cura um pouco.
	game.player_pos = game._clamp_player_world(game.boss_pos + Vector2(0, 2000))
	Vigil.update(game, h, Vigil.ROUND_GAP + 0.01)
	var hp_mid: float = game.boss_hp
	for i in range(int((Vigil.TOLL_LEAD + Vigil.WAIT_LIMIT + 0.2) / 0.05)):
		game.time_alive += 0.05
		Vigil.update(game, h, 0.05)
	_check(int(h["failed"]) == 1, "luz 2 nao apagou")
	_check(game.boss_hp > hp_mid, "UMBRA nao se curou com a falha")
	_check(is_equal_approx(Vigil.exposure_mult(game), Vigil.EXPOSE_BASE), "exposicao 1 errada")
	_check(Vigil.player_damage_amount(game, 100, "umbra_plasma") == 135, "EXPOSTA nao aumenta dano da UMBRA")
	_check(Vigil.player_damage_amount(game, 100, "phase5_enemy") == 100, "exposicao vazou para outras fontes")
	# 3o toque: pega e nao entrega em 6 s -> apaga, exposicao acumula.
	Vigil.update(game, h, Vigil.ROUND_GAP + 0.01)
	Vigil.update(game, h, Vigil.TOLL_LEAD + 0.01)
	game.time_alive += Vigil.IGNITE_TIME + 0.05
	var lit3: Array = Vigil.field(game).filter(func(c): return String(c["state"]) == "lit")
	_check(not lit3.is_empty(), "3o toque nao acendeu")
	if not lit3.is_empty():
		game.player_pos = lit3[0]["pos"]
		Vigil.update(game, h, 0.05)
	_check(String(h["state"]) == "carry", "luz 3 nao foi pega")
	for i in range(int((Vigil.CARRY_TIME + 0.1) / 0.05)):
		game.player_pos = game._clamp_player_world(game.boss_pos + Vector2(-900, 0))
		Vigil.update(game, h, 0.05)
	_check(int(h["failed"]) == 2, "luz 3 nao apagou com 6 s")
	_check(is_equal_approx(Vigil.exposure_mult(game), Vigil.EXPOSE_BASE + Vigil.EXPOSE_STEP), "exposicao nao acumulou")
	Vigil.update(game, h, Vigil.ROUND_GAP + 0.01)
	_check(float(h["life"]) <= 0.0, "vigilia nao terminou depois de 3 toques")
	_check(Vigil.field(game).filter(func(c): return String(c["state"]) == "spent").size() == 2, "tocos gastos errados")
	# As velas nunca matam: piso de vida.
	var h2: Dictionary = Vigil.create(game, game.player_pos + Vector2(300, 0), game.rng)
	game.phase5_hazards.append(h2)
	game.boss_hp = game.boss_hp_max * 0.11
	Vigil.update(game, h2, Vigil.TOLL_LEAD + 0.01)
	game.time_alive += Vigil.IGNITE_TIME + 0.05
	var lit4: Array = Vigil.field(game).filter(func(c): return String(c["state"]) == "lit")
	if not lit4.is_empty():
		game.player_pos = lit4[0]["pos"]
		Vigil.update(game, h2, 0.05)
	game.player_pos = game.boss_pos + Vector2(-60, 0)
	Vigil.update(game, h2, 0.05)
	_check(game.boss_hp >= game.boss_hp_max * Vigil.HP_FLOOR - 0.5, "luz desceu a UMBRA abaixo do piso")
	_check(Vigil.CANDLE_DAMAGE * Vigil.ROUNDS <= 0.12 + 0.0001, "velas somam dano demais")
	# Sair da Necrose limpa o campo.
	game.boss5_dimension = "base"
	_check(Vigil.field(game).is_empty(), "campo ficou fora da Necrose")
	print("UMBRA_VIGIL field=%d delivered=%d failed=%d expose=%.2f fled=%.0f frames=%s" % [Vigil.FIELD_COUNT, int(h["delivered"]), int(h["failed"]), Vigil.exposure_mult(game), fled, "sim" if not VigilFx.frames("candle_lit").is_empty() else "fallback"])


func _run() -> void:
	await process_frame
	game.startup_thanks_done = true
	game.vol_master = 0.0
	_check_draw_order()
	for phase in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]:
		_check_body(phase)
	_check_corner_spit()
	_check_boss3_clones()
	_check_boss1()
	_check_speed_curve()
	_check_umbra()
	game.mode = "menu"
	game._cleanup_runtime_resources()
	root.remove_child(game)
	game.free()
	if failures.is_empty():
		print("BOSS_BODY_DEC03_SMOKE_OK")
		quit(0)
	else:
		print("BOSS_BODY_DEC03_SMOKE_FAIL %d: %s" % [failures.size(), failures])
		quit(1)
