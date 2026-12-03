extends SceneTree

## Lote 03/12: (1) curva de durabilidade dos chefes no inicio da run + alivio de
## armadura + Matriarca 4,5 -> 2,0; (2) Areia Movedica do Caranguejo removida e
## Pinca Enterrada no lugar (aviso, trava e esquiva); (3) Verme-Rei da Parasitica
## mais fraco em chefe e com respingo contra grupos.

const DurCurve := preload("res://scripts/systems/bosses/boss_durability_curve.gd")
const Pincer := preload("res://scripts/systems/bosses/boss1_buried_pincer.gd")
const STEP := 1.0 / 60.0

var game: Node
var failures: Array[String] = []


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error("BOSS_BALANCE_DEC03_FAIL " + message)


func _initialize() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _fresh_run(phase: int, minutes: float) -> void:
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
	game.time_alive = minutes * 60.0
	game.enemies.clear()
	game.enemy_bullets.clear()
	game.boss_attacks.clear()
	game.player_hp_max = 1000
	game.player_hp = 1000
	game.player_pos = Vector2(1600, 1200)
	game.player_stun_timer = 0.0
	game.trembo_invulnerability = 0.0
	game.save_controller.run_retry_invulnerability_timer = 0.0
	game.boss_dead = false
	game.boss_active = false
	game.boss_call_timer = -1.0
	game.is_multiplayer = false
	game._reset_boss_party_scaling_context(0)


func _run() -> void:
	await process_frame
	_check_scaling()
	_check_buried_pincer()
	_check_parasitica_king()
	await _cleanup_game()
	if failures.is_empty():
		print("BOSS_BALANCE_DEC03_SMOKE_OK curve=%.2f@8min armor_relief=%.2f boss6_scale=%.1f pincer=ok king_big=%.2f" % [DurCurve.hp_factor(480.0, 1), DurCurve.ARMOR_RELIEF, float(game.BOSS6_HP_SCALE) if game != null else 2.0, 0.35])
		quit(0)
	else:
		print("BOSS_BALANCE_DEC03_SMOKE_FAILED %d" % failures.size())
		for f in failures:
			print(" - " + f)
		quit(1)


func _cleanup_game() -> void:
	game.mode = "menu"
	game._cleanup_runtime_resources()
	game.music_player.stop()
	game.music_player.stream = null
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


# ------------------------------------------------------------------ 1. escala
func _check_scaling() -> void:
	_check(is_equal_approx(DurCurve.hp_factor(0.0, 1), DurCurve.EARLY_HP_FACTOR), "fator cheio no comeco")
	_check(is_equal_approx(DurCurve.hp_factor(7.0 * 60.0, 6), DurCurve.EARLY_HP_FACTOR), "fator cheio aos 7 min")
	var mid: float = DurCurve.hp_factor(16.5 * 60.0, 1)
	_check(mid > DurCurve.EARLY_HP_FACTOR and mid < 1.0, "fator sobe entre 8 e 25 min (%.2f)" % mid)
	_check(is_equal_approx(DurCurve.hp_factor(25.0 * 60.0, 2), 1.0) and is_equal_approx(DurCurve.hp_factor(60.0 * 60.0, 7), 1.0), "run longa mantem a durabilidade")
	_check(is_equal_approx(DurCurve.hp_factor(0.0, 5), 1.0) and is_zero_approx(DurCurve.armor_relief(5)), "UMBRA fica fora")
	_check(is_equal_approx(float(game.BOSS6_HP_SCALE), 2.0), "Matriarca com vida-base 2,0")

	_fresh_run(1, 7.0)
	var hp7: float = game._boss_hp_for_phase(1)
	var raw7: float = float(game.BOSS_BASE_HP) * game._boss_phase_durability_multiplier(1) * game._boss_time_hp_multiplier()
	_check(is_equal_approx(hp7, raw7 * DurCurve.EARLY_HP_FACTOR), "F1 aos 7 min com o fator (%.0f vs %.0f)" % [hp7, raw7])
	game.time_alive = 30.0 * 60.0
	game._reset_boss_party_scaling_context(0)
	var raw30: float = float(game.BOSS_BASE_HP) * game._boss_phase_durability_multiplier(1) * game._boss_time_hp_multiplier()
	_check(is_equal_approx(game._boss_hp_for_phase(1), raw30), "F1 aos 30 min sem alivio")
	game.time_alive = 7.0 * 60.0
	game._reset_boss_party_scaling_context(0)
	var hp6: float = game._boss_hp_for_phase(6)
	_check(hp6 < hp7 * 3.0 and hp6 > hp7, "Matriarca entre 1x e 3x o Caranguejo (%.1fx)" % (hp6 / hp7))
	var umbra: float = game._boss_hp_for_phase(5)
	_check(is_equal_approx(umbra, 35100.0 * game._boss_phase_durability_multiplier(5) * game._boss_time_hp_multiplier()), "UMBRA sem mudanca")

	# Armadura: 100 de dano no Caranguejo sai com o alivio de 5 pontos.
	game.boss_active = true
	game.boss_hp_max = 100000.0
	game.boss_hp = 100000.0
	game.boss_pos = game.player_pos + Vector2(300, 0)
	game.enemies_killed = 0
	game.boss1_attack_windup = {}
	game.boss1_absorb_timer = 0.0
	var armor: float = clampf(float(game.BOSS_ARMOR) + (game.time_alive / 60.0) * float(game.BOSS_ARMOR_TIME_PER_MIN) - DurCurve.ARMOR_RELIEF, 0.12, 0.84)
	var before: float = game.boss_hp
	game._damage_boss(100.0, "boss1_lightning", false, false, "environment", game.boss_pos)
	var dealt: float = before - game.boss_hp
	_check(absf(dealt - 100.0 * (1.0 - armor)) < 0.6, "armadura com alivio (%.2f vs %.2f)" % [dealt, 100.0 * (1.0 - armor)])
	game.boss_active = false


# ------------------------------------------------------------ 2. Pinca Enterrada
func _pincer():
	return game.early_boss_controller.buried_pincer


func _start_pincer_fight() -> void:
	_fresh_run(1, 7.0)
	game.boss_active = true
	game.boss_hp_max = 50000.0
	game.boss_hp = 50000.0
	game.boss_pos = game.player_pos + Vector2(-420, 0)
	game.boss1_attack_windup = {}
	game.early_boss_controller.reset_boss1_environmental_mechanics()


func _tick_pincer(seconds: float, move: Vector2 = Vector2.ZERO) -> void:
	var t := 0.0
	while t < seconds:
		game.player_pos += move * STEP
		_pincer().update(STEP)
		t += STEP


func _check_buried_pincer() -> void:
	_check(not game.has_method("_add_boss_sand"), "_add_boss_sand removido")
	var src: String = FileAccess.get_file_as_string("res://scripts/main_runtime_core.gd")
	_check(src.find("\"sand\", \"rush\"") < 0 and src.find("\"buried_pincer\", \"rush\"") >= 0, "pool do Caranguejo troca areia pela pinca")
	_check(src.find("_add_boss_sand(") < 0, "nenhum combo chama a areia")
	var vfx: String = FileAccess.get_file_as_string("res://scripts/vfx/boss1_vfx.gd")
	_check(vfx.find("Areia movedica") < 0, "VFX da areia removido")

	# Emissao pelo caminho real do core + pose de garras na areia.
	_start_pincer_fight()
	game._emit_boss1_attack("buried_pincer", game.player_pos)
	_check(_pincer().claws.size() == 1 and _pincer().queued == 2, "lanca 3 pincas, uma por vez")
	_check(_pincer().casting(), "pose de garras na areia ao lancar")
	var c: Dictionary = _pincer().claws[0]
	_check(Vector2(c["pos"]).distance_to(game.player_pos) > Pincer.RADIUS, "pinca nasce longe da Geovana (aviso)")
	_check(not game.boss_attacks.any(func(a): return String(Dictionary(a).get("kind", "")) == "sand"), "nenhum poco de areia")

	# Parada: a pinca alcanca, trava e fecha nela.
	var hp0: float = game.player_hp
	_tick_pincer(Pincer.EMERGE + Pincer.FOLLOW + 0.05)
	_check(String(c["state"]) == "lock", "trava depois de seguir (%s)" % String(c["state"]))
	_check(is_equal_approx(game.player_hp, hp0), "sem dano durante aviso e trava")
	_check(_pincer().claws.size() == 2, "a proxima so nasce quando a anterior trava")
	var locked_at: Vector2 = Vector2(c["pos"])
	_tick_pincer(Pincer.LOCK * 0.5)
	_check(Vector2(c["pos"]) == locked_at, "anel travado nao se mexe")
	_tick_pincer(Pincer.LOCK * 0.5 + 0.05)
	_check(bool(c["hit"]) and game.player_hp < hp0, "fecha em quem ficou parado")
	var lost: float = hp0 - game.player_hp
	_tick_pincer(Pincer.SNAP * 0.9)
	_check(is_equal_approx(hp0 - game.player_hp, lost), "um golpe so por pinca, sem dano continuo")

	# Esquiva pelo toque: andar depois que trava escapa.
	_start_pincer_fight()
	_pincer().start(1)
	var d: Dictionary = _pincer().claws[0]
	game.player_hp = game.player_hp_max
	_tick_pincer(Pincer.EMERGE + Pincer.FOLLOW + 0.05)
	_check(String(d["state"]) == "lock", "segunda pinca trava")
	_tick_pincer(Pincer.LOCK + 0.1, Vector2(float(game.player_speed), 0.0))
	_check(not bool(d["hit"]) and is_equal_approx(game.player_hp, float(game.player_hp_max)), "andar depois da trava esquiva")
	_check(_pincer().follow_speed() < float(game.player_speed), "montinho mais lento que a Geovana")

	# Combos e saida da luta.
	_start_pincer_fight()
	game._emit_boss1_attack("tide_combo", game.player_pos)
	_check(_pincer().active(), "combo de mare usa a pinca")
	game.boss_dead = true
	_pincer().update(STEP)
	_check(not _pincer().active(), "pinca some com o boss morto")
	game.boss_dead = false
	game.boss_active = false


# --------------------------------------------------------- 3. Verme-Rei
func _check_parasitica_king() -> void:
	_fresh_run(1, 7.0)
	game.manifestation_key = "parasitica"
	game.player_damage = 100.0
	var ctl = game._parasitica()
	ctl.clear_all()
	game.aura_state = {}
	_check(is_equal_approx(float(ctl.KING_BIG_TARGET_MULT), 0.35), "Rei x0.35 em alvo grande")

	# Dano em chefe durante a vida inteira do Rei, em segundos de basico.
	game.boss_active = true
	game.boss_dead = false
	game.boss_hp_max = 1.0e7
	game.boss_hp = 1.0e7
	game.boss_pos = game.player_pos + Vector2(260, 0)
	game.boss1_attack_windup = {}
	game.boss1_absorb_timer = 0.0
	game.boss_parasite_seeds = 5
	game.boss_parasite_mark_time = 8.0
	_check(ctl.cast_king(), "Rei conjura em chefe com larvas")
	var t := 0.0
	while ctl.king_active() and t < 60.0:
		game.boss_parasite_mark_time = 8.0
		ctl.update(STEP)
		t += STEP
	var dealt: float = 1.0e7 - game.boss_hp
	var hp_ref: float = game.boss_hp
	game._damage_boss(100.0, "bullet", true, true, "attack", game.player_pos)
	var factor: float = (hp_ref - game.boss_hp) / 100.0
	var basic_dps: float = game.player_damage * factor / maxf(0.14, game._current_attack_interval())
	var basic_s: float = dealt / maxf(1.0, basic_dps)
	print("KING_BOSS dealt=%.0f basic_dps=%.1f basic_equiv_s=%.1f life=%.1fs" % [dealt, basic_dps, basic_s, t])
	_check(basic_s >= 12.0 and basic_s <= 35.0, "Rei em chefe na faixa nova de 12-35 s de basico (%.1f)" % basic_s)
	game.boss_active = false

	# Respingo do Devorar em comum.
	ctl.clear_all()
	game.enemies.clear()
	var center: Vector2 = game.player_pos + Vector2(200, 0)
	for i in range(6):
		game._spawn_enemy(game.ENEMY_COMMON, center + Vector2.from_angle(float(i) * TAU / 6.0) * (0.0 if i == 0 else 90.0))
	for e in game.enemies:
		e["hp"] = 5000.0
		e["max_hp"] = 5000.0
	var host: Dictionary = game.enemies[0]
	var others: Array = game.enemies.slice(1)
	ctl.king = {"active": true, "state": "attack", "pos": center, "consumed": 5, "fed": 0, "life": 10.0, "max_life": 10.0}
	ctl._devour(ctl.enemy_ref(host))
	var splashed := 0
	var infested := 0
	for e in others:
		if float(e["hp"]) < 5000.0:
			splashed += 1
		if int(e.get("seeds", 0)) > 0:
			infested += 1
	_check(splashed == others.size(), "Devorar respinga em todos por perto (%d/%d)" % [splashed, others.size()])
	_check(infested == others.size(), "respingo espalha larva (%d/%d)" % [infested, others.size()])
	_check(ctl.events.any(func(ev): return String(ev.get("kind", "")) == "splash"), "evento visual do respingo")
	game.manifestation_key = "eletrica"
