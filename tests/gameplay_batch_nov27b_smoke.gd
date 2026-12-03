extends SceneTree

## Lote de ajustes de 2026-11-27 (parte B): janelas da Fratura (Fragmento
## Instavel), PULAR nas conversas e no tutorial, relogio parado na oficina do
## Mercador + bonus de DNA, cordao da Pustula (recolher/relancar e
## desintegrar), setas das capsulas e da maquina de DNA, Verme-Rei
## rebalanceado, gatilho do pacto + 15 pactos novos e a ultimate do
## Caranguejo (relampagos perseguidores, 6 jatos d'agua, onda que acelera).

var game: Node
var failures: Array[String] = []

const R := preload("res://scripts/systems/phase/dimension_rupture_controller.gd")
const NEW_PACTS: Array[String] = ["mare_de_sangue", "relogio_partido", "eco_estilhacado", "pele_de_ambar", "olho_do_guardiao", "colheita_amarga", "corrente_viva", "medula_quente", "sombra_longa", "pulmao_de_vento", "dente_por_dente", "coroa_de_cinzas", "batimento_duplo", "salto_cego", "fome_do_abismo"]
const FX_KEYS: Array[String] = ["dmg", "boss_dmg", "atk", "move", "dash_cd", "pickup", "points", "heal", "dmg_taken", "crit", "defense", "lifesteal", "luck", "max_hp", "enemy_hp", "enemy_speed", "enemy_dmg"]
const MECH_KEYS: Array[String] = ["lightning", "darkness", "stillness", "drain", "heal_still", "blink", "meteors", "death_burst", "gust", "tremor"]


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error("GAMEPLAY_BATCH_NOV27B_FAIL " + message)


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _fresh_run() -> void:
	game.startup_thanks_done = true
	game._start_game()
	if game._tutorial_active():
		game._finish_tutorial(false)
	game.set_process(false)
	game.mode = "game"
	game.is_multiplayer = false
	game.run_tutorial_enabled = false
	game.player_start_down_fall_timer = 0.0
	game.player_start_down_landing_timer = 0.0
	game.enemies.clear()
	game.enemy_bullets.clear()
	game.player_hp_max = 1000.0
	game.player_hp = 1000.0


func _run() -> void:
	await process_frame
	_fresh_run()
	_check_fracture_windows()
	_fresh_run()
	_check_dialogue_and_tutorial_skip()
	_fresh_run()
	_check_merchant_clock_and_dna_bonus()
	_fresh_run()
	_check_pustule_cord_retract_and_dissolve()
	_fresh_run()
	_check_guides()
	_fresh_run()
	_check_parasitica_king_balance()
	_fresh_run()
	_check_pact_trigger_and_catalog()
	_fresh_run()
	_check_crab_tide_ult()
	game.mode = "menu"
	game._cleanup_runtime_resources()
	root.remove_child(game)
	game.free()
	game = null
	await process_frame
	if failures.is_empty():
		print("GAMEPLAY_BATCH_NOV27B_SMOKE_OK")
		quit(0)
	else:
		print("GAMEPLAY_BATCH_NOV27B_SMOKE_FAILED %d" % failures.size())
		quit(1)


# ---------------------------------------------------------------- 1. Fratura

func _check_fracture_windows() -> void:
	_check(is_equal_approx(R.FAST_WINDOW_SECONDS, 180.0) and is_equal_approx(R.STANDARD_WINDOW_SECONDS, 300.0) and is_equal_approx(R.COLLAPSE_TOTAL_SECONDS, 420.0), "fracture windows are not 3/5/7 min")
	_check(R.band_for_elapsed(179.0) == R.BAND_PERFECT and R.band_for_elapsed(181.0) == R.BAND_STABLE and R.band_for_elapsed(301.0) == R.BAND_WEAKENED, "fracture bands")
	_check(R.state_for_elapsed(299.0) == R.STATE_UNSTABLE and R.state_for_elapsed(301.0) == R.STATE_COLLAPSE and R.state_for_elapsed(420.0) == R.STATE_EMERGENCY, "fracture states")
	_check(RTDimensionRupturePresentation.clock_text(179.2) == "3:00" and RTDimensionRupturePresentation.clock_text(45.0) == "45s", "fracture HUD clock text")
	var talk: Array = RTMerchantNpc.rupture_talk(false)
	var all_text := ""
	for line in talk:
		all_text += " " + String(line["text"])
	_check(talk.size() <= 12 and "180" in all_text and "300" in all_text and "420" in all_text, "merchant explanation not short or with old numbers (%d lines)" % talk.size())


# ------------------------------------------------- 2. conversa e tutorial

func _check_dialogue_and_tutorial_skip() -> void:
	var talk: RTDialogueController = game._dialogue()
	_check(RTDialogueController.TYPE_SPEED >= 70.0, "typewriter still slow")
	var picked := [""]
	talk.start([
		{"who": "mercador", "text": "um"}, {"who": "mercador", "text": "dois"}, {"who": "mercador", "text": "tres"},
		{"who": "mercador", "text": "escolha", "choices": [{"label": "A", "id": "a"}, {"label": "B", "id": "b"}]},
	], func(id: String) -> void: picked[0] = id)
	_check(talk.can_skip(), "skip not offered with lines ahead")
	talk.skip_rect = Rect2(Vector2(1000, 400), Vector2(118, 38))
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	tap.position = Vector2(1050, 420)
	talk.handle_input(tap)
	_check(talk.busy() and talk.awaiting_choice() and talk.full_text() == "escolha", "skip did not stop on the choice line")
	_check(not talk.can_skip(), "skip still offered on the choice")
	talk.grace = 0.0
	talk.choose(1)
	_check(picked[0] == "b", "choice after skip did not reach handler")
	talk.start([{"who": "mercador", "text": "a"}, {"who": "mercador", "text": "b"}, {"who": "mercador", "text": "c"}])
	var esc := InputEventKey.new()
	esc.pressed = true
	esc.keycode = KEY_ESCAPE
	talk.handle_input(esc)
	_check(not talk.busy(), "ESC did not end a conversation without choices")
	# Tutorial: botao PULAR em todo passo da run de tutorial (toque).
	game.tutorial_state = game.TUTORIAL_STATE_OFFER
	game._accept_tutorial_offer(true)
	game._continue_tutorial_story()
	_check(game.tutorial_state == game.TUTORIAL_STATE_ATTACK, "tutorial did not reach the attack step")
	var guide: RTTutorialGuide = game._tutorial_guide()
	var viewport := Vector2(1280, 720)
	_check(guide.skip_available(), "tutorial skip missing on practical step")
	var r: Rect2 = guide.skip_rect(viewport)
	_check(r.position.x >= game._tutorial_compact_panel_rect(viewport).end.x and r.end.x <= viewport.x, "tutorial skip button overlaps the panel or leaves the screen")
	var press := InputEventScreenTouch.new()
	press.pressed = true
	press.position = r.get_center()
	_check(game._handle_tutorial_input(press, viewport), "tutorial skip tap not consumed")
	_check(not game._tutorial_active(), "tutorial skip tap did not end the tutorial")


# ---------------------------------------- 3. oficina do Mercador (relogio)

func _check_merchant_clock_and_dna_bonus() -> void:
	var dim: RTMerchantDimension = game._merchant_dimension()
	game.time_alive = 300.0
	game.phase_started_at = 100.0
	var clock_before: float = dim.run_clock()
	var phase_before: float = game._phase_elapsed_time()
	var text_before: String = game._run_time_text()
	dim.dna.bank[1] = 2
	game.score = 0
	_check(dim.enter(), "could not enter the workshop")
	_check(is_equal_approx(dim.dna_bonus, 2.0 * RTMerchantDimension.DNA_BONUS_SECONDS), "DNA bonus not applied (%.1f)" % dim.dna_bonus)
	_check(is_equal_approx(dim.limit, maxf(float(RTMerchantDimension.MIN_BUDGET_CARDS) * RTMerchantDimension.SECONDS_PER_CARD, RTMerchantDimension.MIN_SECONDS) + 30.0), "workshop limit ignores DNA (%.1f)" % dim.limit)
	for i in range(60):
		game.time_alive += 0.5
		dim.hold_run_clock(0.5)
	_check(is_equal_approx(dim.run_clock(), clock_before), "run clock advanced inside the workshop")
	_check(is_equal_approx(game._phase_elapsed_time(), phase_before), "phase time advanced inside the workshop")
	_check(game._run_time_text() == text_before, "run time text advanced inside the workshop")
	dim.leave(false)
	game.time_alive += 2.0
	dim.hold_run_clock(2.0)
	_check(is_equal_approx(dim.run_clock(), clock_before + 2.0), "run clock did not resume outside")
	var saved: Dictionary = dim.save_state()
	dim.frozen_run_seconds = 0.0
	dim.load_state(saved)
	_check(is_equal_approx(dim.frozen_run_seconds, 30.0), "frozen run time not saved")
	var lore: String = String(Dictionary(RTCatalogLore.DATA.get("bussola", {})).get("h", ""))
	var about := ""
	for line in RTMerchantNpc.ABOUT_TALK:
		about += String(line["text"])
	_check("tempo não corre" in about, "merchant about-talk lacks the frozen-time lore")
	if lore != "":
		_check("relógio não anda" in lore, "catalog lore lacks the frozen-time line")


# ------------------------------------------------------ 4. cordao da Pustula

func _pustule(pos: Vector2) -> Dictionary:
	game._spawn_enemy(game.ENEMY_FOSSIL_PUSTULE, pos)
	var p: Dictionary = game.enemies[-1]
	p["pos"] = pos
	p["speed"] = 0.0
	p["pustule_mature_time"] = 99.0
	return p


func _cord() -> Dictionary:
	for b in game.enemy_bullets:
		if String(b.get("type", "")) == RTFossilPustuleTether.SPIT_TYPE and float(b.get("life", 0.0)) > 0.0:
			return b
	return {}


func _check_pustule_cord_retract_and_dissolve() -> void:
	var tether: RTFossilPustuleTether = game.fossil_pustule_tether
	tether.configure(game)
	game.player_pos = Vector2(1100, 500)
	var pustule := _pustule(Vector2(600, 500))
	game._fire_fossil_pustule_spit(pustule, game.player_pos)
	_check(not _cord().is_empty() and float(_cord().get("aim_dist", 0.0)) > 400.0, "cord did not store aim distance")
	# Sai da linha: o cordao passa do ponto mirado sem pegar ninguem.
	game.player_pos = Vector2(1100, 900)
	var hp_before: float = float(game.player_hp)
	var retracted := false
	var returned := false
	for i in range(400):
		tether.update(1.0 / 60.0)
		game._update_enemy_bullets(1.0 / 60.0)
		var cord := _cord()
		if not cord.is_empty() and bool(cord.get("retract", false)):
			retracted = true
			_check(float(cord.get("hit_radius", 1.0)) == 0.0, "retracting cord can still hit")
		if retracted and cord.is_empty():
			returned = true
			break
	_check(retracted, "cord did not retract after passing the aim point")
	_check(returned, "retracted cord did not reach the pustule")
	_check(float(pustule.get("pustule_spit_cd", 9.0)) <= RTFossilPustuleTether.RELAUNCH_DELAY + 0.001, "pustule did not rearm after retract (cd %.2f)" % float(pustule.get("pustule_spit_cd", 9.0)))
	_check(float(game.player_hp) == hp_before, "missed cord damaged the player")
	# Morte: o cordao em voo se desintegra (visual) e sai do jogo.
	game._fire_fossil_pustule_spit(pustule, game.player_pos)
	for i in range(10):
		tether.update(1.0 / 60.0)
		game._update_enemy_bullets(1.0 / 60.0)
	pustule["hp"] = 0.0
	tether.update(1.0 / 60.0)
	_check(_cord().is_empty(), "orphan cord kept flying")
	_check(tether.dissolving.size() == 1, "orphan cord did not dissolve (%d)" % tether.dissolving.size())
	for i in range(60):
		tether.update(1.0 / 60.0)
	_check(tether.dissolving.is_empty(), "dissolve effect did not expire")
	# Morte durante o puxao: o cordao preso tambem se desintegra.
	game.enemies.clear()
	game.enemy_bullets.clear()
	var puller := _pustule(Vector2(500, 500))
	game.player_pos = Vector2(820, 500)
	_check(tether.begin(puller), "pull did not begin")
	tether.update(1.0 / 60.0)
	puller["hp"] = 0.0
	tether.update(1.0 / 60.0)
	_check(not tether.is_pulling() and tether.dissolving.size() == 1, "pull cord did not dissolve on death")


# ------------------------------------------------------------ 5. setas

func _check_guides() -> void:
	var npc: RTMerchantNpc = game._merchant_npc()
	npc.mission_offered = true
	npc.mission_done = false
	game.player_pos = Vector2(400, 400)
	game._spawn_bargain_capsule(Vector2(2400, 1600))
	var targets: Array = RTObjectiveGuidesPresentation.capsule_targets(game)
	_check(not targets.is_empty(), "no capsule marker during the stabilize mission")
	if not targets.is_empty():
		# 02/12: as outras capsulas caem perto do jogador; a seta testada e a
		# da capsula forcada longe (a mais distante da lista).
		var far: Dictionary = targets[-1]
		var want: Vector2 = Vector2(far.get("target_pos", far.get("pos")))
		print("NOV27B_CAPSULE state=%s marker=%s target=%s" % [String(far.get("state", "")), str(RTObjectiveGuidesPresentation.capsule_world_pos(far, Vector2.ZERO)), str(want)])
		_check(RTObjectiveGuidesPresentation.capsule_world_pos(far, Vector2.ZERO).distance_to(want) < 1.0 and want.distance_to(game.player_pos) > 600.0, "capsule marker points to the wrong place")
	npc.mission_done = true
	_check(RTObjectiveGuidesPresentation.capsule_targets(game).is_empty(), "capsule marker after the mission is done")
	var dim: RTMerchantDimension = game._merchant_dimension()
	dim.active = true
	dim.dna.bank.clear()
	_check(not RTObjectiveGuidesPresentation.dna_machine_guide_visible(game), "DNA guide without DNA")
	dim.dna.bank[3] = 1
	_check(RTObjectiveGuidesPresentation.dna_machine_guide_visible(game), "DNA guide missing with DNA in the bank")
	dim.active = false
	dim.dna.bank.clear()


# ------------------------------------------------------ 6. Verme-Rei

func _king_on_boss(boss_hp: float) -> float:
	var ctl: RTParasiticaController = game._parasitica()
	ctl.clear_all()
	game.manifestation_key = "parasitica"
	game.aura_state = {}
	game.player_damage = 100.0
	game.player_attack_interval = game.PLAYER_BASE_ATTACK_INTERVAL
	game.player_pos = Vector2(1600, 1200)
	game.boss_active = true
	game.boss_dead = false
	game.boss_hp = boss_hp
	game.boss_hp_max = boss_hp
	game.boss_pos = game.player_pos + Vector2(260, 0)
	game.boss_parasite_seeds = 5
	game.boss_parasite_mark_time = 8.0
	if not ctl.cast_king():
		return -1.0
	var t := 0.0
	while ctl.king_active() and t < 60.0:
		game.boss_parasite_mark_time = 8.0
		ctl.update(1.0 / 60.0)
		t += 1.0 / 60.0
	return boss_hp - float(game.boss_hp)


func _check_parasitica_king_balance() -> void:
	game.time_alive = 200.0
	var small: float = _king_on_boss(100000.0)
	var big: float = _king_on_boss(1000000.0)
	_check(small > 0.0 and absf(small - big) < 1.0, "king damage still scales with boss hp (%.0f vs %.0f)" % [small, big])
	# Referencia: ataque basico no mesmo chefe (mesma reducao de dano).
	game.boss_hp = 1000000.0
	var hp0: float = game.boss_hp
	game._damage_boss(100.0, "bullet", true, true, "attack", game.player_pos)
	var basic_dps: float = (hp0 - float(game.boss_hp)) / game._current_attack_interval()
	var basic_equiv: float = small / maxf(0.01, basic_dps)
	# 2026-12-03: Rei x0.35 em alvo grande (lote 03/12) -> faixa de ~20-30 s.
	_check(basic_equiv >= 12.0 and basic_equiv <= 35.0, "king cast outside ~20-30 s of basic attack (%.0f s)" % basic_equiv)
	var ctl: RTParasiticaController = game._parasitica()
	ctl.king = {"active": true, "consumed": 5, "fed": 40}
	_check(ctl.fed_stacks() == RTParasiticaController.KING_FED_MAX, "Alimentado not capped")
	ctl.clear_all()
	game.boss_active = false
	print("NOV27B_KING cast=%.0f basic_dps=%.1f equiv=%.0fs" % [small, basic_dps, basic_equiv])


# ------------------------------------------------------------- 7. pactos

func _check_pact_trigger_and_catalog() -> void:
	var pacts: RTBossPactController = game._boss_pacts()
	pacts.reset()
	_check(pacts.roll_after_boss(0.0), "first boss with a low roll did not offer")
	_check(not pacts.roll_after_boss(0.0), "two pacts in a row")
	_check(not pacts.roll_after_boss(0.99), "high roll offered")
	_check(pacts.roll_after_boss(0.99), "no guarantee after two bosses without pact")
	var offers := 0
	pacts.reset()
	for i in range(400):
		if pacts.roll_after_boss():
			offers += 1
	_check(offers > 400 * 0.3 and offers < 400 * 0.5, "pact frequency off (%d/400)" % offers)
	pacts.reset()
	var ids := {}
	for pact in RTBossPactCatalog.PACTS:
		_check(not ids.has(String(pact["id"])), "duplicate pact id " + String(pact["id"]))
		ids[String(pact["id"])] = true
	for id in NEW_PACTS:
		var pact: Dictionary = RTBossPactCatalog.by_id(id)
		_check(not pact.is_empty(), "new pact missing: " + id)
		if pact.is_empty():
			continue
		for key in Dictionary(pact.get("fx", {})).keys():
			_check(FX_KEYS.has(String(key)), "pact %s uses unknown fx %s" % [id, key])
		for key in Dictionary(pact.get("mech", {})).keys():
			_check(MECH_KEYS.has(String(key)), "pact %s uses unknown mech %s" % [id, key])
		for field in ["name", "buff", "debuff", "lore"]:
			_check(String(pact.get(field, "")).length() > 3, "pact %s without %s" % [id, field])
		_check("{hero}" in String(pact["lore"]), "pact %s lore without {hero}" % id)
		pacts.apply(pact)
	_check(RTBossPactCatalog.count() >= 49, "catalog did not grow by 15 (%d)" % RTBossPactCatalog.count())
	_check(pacts.taken.size() == NEW_PACTS.size(), "new pacts did not apply")
	for i in range(240):
		pacts.update(0.05)
	pacts.reset()
	# Queue pos-chefe respeita o gatilho.
	pacts.bosses_without_pact = 0
	pacts.last_boss_offered = true
	game._run_choice().reset()
	game._queue_post_boss_choice(3)
	_check(game._run_choice().pending_kind == "", "pact queued right after another pact")


# -------------------------------------------------------- 8. Caranguejo

func _check_crab_tide_ult() -> void:
	_check(RTBoss1TideUlt.wave_speed(800.0) > RTBoss1TideUlt.wave_speed(100.0) and RTBoss1TideUlt.wave_speed(100.0) > 0.0, "wave does not speed up with distance")
	game.current_phase = 1
	game.boss_active = true
	game.boss_dead = false
	game.boss_entry_timer = 0.0
	game.boss_hp_max = 10000.0
	game.boss_hp = 2000.0
	game.boss1_rewind_cooldown = 0.0
	game.boss_pos = Vector2(1600, 1100)
	game.player_pos = Vector2(1600, 1500)
	var ebc = game.early_boss_controller
	var ult: RTBoss1TideUlt = ebc.tide_ult
	ebc.start_boss1_time_wave()
	_check(not game.boss1_time_wave.is_empty(), "time wave did not start")
	# Mede a onda: na ida, mais longe = passo maior.
	var steps: Array[float] = []
	var strike_positions: Array[Vector2] = []
	game.boss1_time_wave["age"] = game.BOSS1_TIME_WAVE_WARNING
	game.player_pos = Vector2(200, 200) # longe da onda nos primeiros quadros
	for i in range(120):
		var r0: float = float(game.boss1_time_wave.get("radius", 0.0))
		ult.update(1.0 / 60.0)
		game.boss1_time_wave["radius"] = r0 + RTBoss1TideUlt.wave_speed(r0) / 60.0
		steps.append(float(game.boss1_time_wave["radius"]) - r0)
		for s in ult.strikes:
			if not strike_positions.has(Vector2(s["pos"])):
				strike_positions.append(Vector2(s["pos"]))
		game.player_pos += Vector2(4.0, 0.0)
	_check(steps[-1] > steps[0] * 1.5, "wave step did not grow with radius")
	_check(strike_positions.size() >= 3, "chase lightning did not keep striking (%d)" % strike_positions.size())
	if strike_positions.size() >= 2:
		_check(strike_positions[-1].x > strike_positions[0].x + 60.0, "chase lightning did not follow the player")
	# Onda volta sem pegar: 6 jatos com 0,8-1,0 s entre eles.
	game.boss1_time_wave.clear()
	ebc.tide_ult.on_wave_evaded()
	var fire_times: Array[float] = []
	var t := 0.0
	var last_aims := 0
	game.player_pos = game.boss_pos + Vector2(500, 0)
	var hp_before: float = float(game.player_hp)
	while t < 9.0:
		ult.update(1.0 / 60.0)
		t += 1.0 / 60.0
		if ult.volleys_fired > last_aims:
			last_aims = ult.volleys_fired
			fire_times.append(t)
	_check(fire_times.size() == RTBoss1TideUlt.JET_VOLLEYS, "water jet volleys != 6 (%d)" % fire_times.size())
	for i in range(1, fire_times.size()):
		var gap: float = fire_times[i] - fire_times[i - 1]
		_check(gap >= RTBoss1TideUlt.JET_INTERVAL_MIN - 0.05 and gap <= RTBoss1TideUlt.JET_INTERVAL_MAX + 0.05, "jet gap %.2f outside 0.8-1.0 s" % gap)
	_check(float(game.player_hp) < hp_before, "standing still in the jet line did not hurt")
	# Chefe morto limpa tudo.
	game.boss_dead = true
	ult.update(0.016)
	_check(not ult.active(), "tide ult survived the boss")
	game.boss_active = false
	game.current_phase = 1
