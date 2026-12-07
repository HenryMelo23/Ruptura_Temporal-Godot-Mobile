extends SceneTree

## Boss 2: quem congela, quem so empilha geada, e as duas habilidades so de dano
## (Estalactites do Palacio e Toboga Imperial).

const Skills = preload("res://scripts/systems/bosses/boss2_frost_skills.gd")
const DT := 1.0 / 60.0

var game: Node
var checks := 0


func _initialize() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		push_error("BOSS2_CHILL_SKILLS_FAIL " + msg)
		quit(1)


func _setup_player(pos: Vector2 = Vector2.INF) -> void:
	game.mode = "game"
	game.is_dead = false
	game.player_hp_max = 1000
	game.player_hp = 1000
	game.player_stun_timer = 0.0
	game.player_control_immunity_timer = 0.0
	game.player_freeze_visual_timer = 0.0
	game.player_frost_stacks = 0
	game.player_frost_timer = 0.0
	game.run_retry_invulnerability_timer = 0.0
	game.trembo_invulnerability = 0.0
	game.mandamento_invulnerability = 0.0
	if pos.is_finite():
		game.player_pos = pos


func _setup_boss() -> void:
	game.current_phase = 2
	game.boss_active = true
	game.boss_dead = false
	game.boss_entry_timer = 0.0
	game.boss_hp_max = 6000.0
	game.boss_hp = 6000.0
	game.boss_pos = game.experimental_phase_controller.boss_encounter_rect().get_center() + Vector2(-380, 0)
	game.boss_attacks.clear()
	game.enemy_bullets.clear()
	game._reset_boss2_state()


func _step_attacks(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		game._update_boss2_attacks(DT)
		t += DT


func _no_control() -> bool:
	return game.player_stun_timer <= 0.0 and game.player_frost_stacks == 0 and game.player_freeze_visual_timer <= 0.0


func _run() -> void:
	await process_frame
	game._start_game()
	if game._tutorial_active():
		game._finish_tutorial(false)
	game.set_process(false)
	_setup_boss()
	var center: Vector2 = game.experimental_phase_controller.boss_encounter_rect().get_center()

	# ------------------------------------------------ quem congela / quem gela
	for source in ["boss2_flash_freeze", "boss2_ice_pillar", "frost_shard"]:
		_setup_player(center)
		game._damage_player(10, source)
		_check(game.player_stun_timer > 0.0, "%s deveria congelar" % source)
		_check(game.player_frost_stacks == 0, "%s nao deveria empilhar geada" % source)
	for source in Skills.CHILL_STACKS.keys():
		_setup_player(center)
		game._damage_player(10, source)
		_check(game.player_stun_timer <= 0.0 and game.player_freeze_visual_timer <= 0.0, "%s nao deveria congelar" % source)
		_check(game.player_frost_stacks == int(Skills.CHILL_STACKS[source]), "%s deveria dar %d de geada (deu %d)" % [source, Skills.CHILL_STACKS[source], game.player_frost_stacks])

	# Caminho real: o Pisao Glacial so gela (antes atordoava 0,45 s).
	_setup_player(center)
	game.boss_attacks.clear()
	game._boss2_start_glacial_stomp()
	var crack: Dictionary = game.boss_attacks[0]["cracks"][0]
	game.player_pos = Vector2(crack["a"]).lerp(Vector2(crack["b"]), 0.5)
	_step_attacks(game.BOSS2_STOMP_WARN + 0.1)
	_check(game.player_hp < 1000, "o pisao nao acertou no caminho real")
	_check(game.player_frost_stacks == 2 and game.player_stun_timer <= 0.0, "pisao deveria dar 2 de geada sem atordoar (geada %d, stun %.2f)" % [game.player_frost_stacks, game.player_stun_timer])
	# Escudo de Cristal: lascas que so gelam e pilares com fonte propria.
	_setup_player(center)
	game.boss_attacks.clear()
	game.enemy_bullets.clear()
	game._boss2_start_crystal_shield()
	_step_attacks(1.0)
	var chips: Array = game.enemy_bullets.filter(func(b): return String(b.get("type", "")) == Skills.FROST_CHIP_BULLET)
	_check(chips.size() >= 3, "escudo nao disparou lascas de geada")
	_check(game.enemy_bullets.all(func(b): return String(b.get("type", "")) != "frost_shard"), "escudo ainda dispara estilhaco que congela")
	var pillars: Array = game.boss_attacks.filter(func(a): return String(a.get("kind", "")) == "ice_pillar")
	_check(not pillars.is_empty() and pillars.all(func(a): return String(a.get("source", "")) == "boss2_shield_pillar"), "pilar do escudo sem fonte propria")
	_check(game.NET_BULLET_TYPES.has(Skills.FROST_CHIP_BULLET), "lasca de geada fora do contrato de rede")
	# O Sopro continua congelando (estilhacos grandes).
	_setup_player(center)
	game.boss_attacks.clear()
	game.enemy_bullets.clear()
	game.player_pos = game.boss_pos + Vector2(600, 0)
	game._boss2_start_freezing_breath()
	_step_attacks(game.BOSS2_WARNING_TIME + 0.3)
	_check(game.enemy_bullets.any(func(b): return String(b.get("type", "")) == "frost_shard"), "sopro deixou de soltar estilhacos que congelam")

	# ------------------------------------------------ pilhas de geada
	_setup_player(center)
	game.boss_attacks.clear()
	game.enemy_bullets.clear()
	var free_mult: float = game._environment_player_slow_mult()
	game._damage_player(10, "boss2_spin_spit")
	_check(game.player_frost_stacks == 1, "1 acerto = 1 carga")
	var one_mult: float = game._environment_player_slow_mult()
	_check(one_mult < free_mult - 0.05, "1 carga deveria deixar lento (%.2f)" % one_mult)
	game._damage_player(10, "boss2_glacial_stomp")
	_check(game.player_frost_stacks == 3, "as cargas nao somaram (%d)" % game.player_frost_stacks)
	game._damage_player(10, "boss2_ice_prison")
	_check(game.player_frost_stacks == game.FROST_MAX_STACKS, "nao chegou ao teto")
	game._damage_player(10, "boss2_ice_prison")
	_check(game.player_frost_stacks == game.FROST_MAX_STACKS, "passou do teto")
	_check(game.player_stun_timer <= 0.0, "geada do chefe no teto nao pode congelar")
	var cap_mult: float = game._environment_player_slow_mult()
	_check(absf(cap_mult - (1.0 - game.FROST_SLOW_PER_STACK * game.FROST_MAX_STACKS)) < 0.01, "teto deveria ser -40%% (%.2f)" % cap_mult)
	game._update_frost(game.FROST_DECAY_TIME + 0.05)
	_check(game.player_frost_stacks == game.FROST_MAX_STACKS - 1, "uma carga deveria cair sem acerto")
	game._update_frost(1.0)
	game._damage_player(10, "boss2_hunt_mark")
	_check(game.player_frost_stacks == game.FROST_MAX_STACKS and absf(game.player_frost_timer - game.FROST_DECAY_TIME) < 0.01, "acerto deveria renovar a duracao")
	for i in range(game.FROST_MAX_STACKS):
		game._update_frost(game.FROST_DECAY_TIME + 0.05)
	_check(game.player_frost_stacks == 0, "geada nao decaiu ate zerar")
	# Imunidade pos-congelamento bloqueia a geada como bloqueia o congelar.
	_setup_player(center)
	game.player_control_immunity_timer = 2.0
	game._damage_player(10, "boss2_blizzard_wave")
	_check(game.player_frost_stacks == 0, "geada ignorou a imunidade de controle")
	# Invulnerabilidade: nem dano nem geada (o pilar do escudo fura o dano, nao o controle).
	_setup_player(center)
	game.run_retry_invulnerability_timer = 2.0
	game._damage_player(10, "boss2_shield_pillar")
	_check(game.player_frost_stacks == 0, "geada ignorou a invulnerabilidade")
	_setup_player(center)
	game.run_retry_invulnerability_timer = 2.0
	game._damage_player(10, "boss2_flash_freeze")
	_check(game.player_stun_timer <= 0.0, "referencia: congelar respeita invulnerabilidade")

	# ------------------------------------------------ Estalactites do Palacio
	_setup_player(center)
	game.boss_attacks.clear()
	game._boss2_start_attack(Skills.ICICLE_KIND)
	_check(game.boss2_state == Skills.STATE_ICICLES, "estado das estalactites")
	var curtain: Dictionary = game.boss_attacks[0]
	_check(String(curtain.get("kind", "")) == Skills.ICICLE_KIND and curtain["icicles"].size() == Skills.ICICLE_GRID * Skills.ICICLE_GRID, "grade de estalactites")
	var under: Dictionary = {}
	for icicle in curtain["icicles"]:
		if Vector2(icicle["pos"]).distance_to(game.player_pos) <= Skills.ICICLE_RADIUS:
			under = icicle
	_check(not under.is_empty(), "nenhuma estalactite sob a Geovana")
	var hit_at: float = Skills.icicle_hit_time(curtain, under)
	_check(float(curtain["warn"]) >= 1.0, "aviso curto demais")
	_step_attacks(hit_at - 0.05)
	_check(game.player_hp == 1000, "estalactite feriu antes do aviso acabar")
	var pos_before: Vector2 = game.player_pos
	_step_attacks(0.12)
	_check(game.player_hp < 1000, "estalactite nao feriu quem ficou")
	_check(_no_control(), "estalactite nao pode congelar nem gelar (geada %d, stun %.2f)" % [game.player_frost_stacks, game.player_stun_timer])
	_check(game.player_pos == pos_before, "estalactite nao pode empurrar")
	# Desvio: na quina entre 4 casas nada acerta.
	_setup_player(center)
	game.boss_attacks.clear()
	game._boss2_skills().reset()
	game._boss2_start_attack(Skills.ICICLE_KIND)
	curtain = game.boss_attacks[0]
	game.player_pos = Vector2(curtain["center"]) + Vector2(Skills.ICICLE_CELL, Skills.ICICLE_CELL) * 0.5
	_step_attacks(float(curtain["duration"]))
	_check(game.player_hp == 1000, "a quina entre as casas deveria ser segura")

	# ------------------------------------------------ Toboga Imperial
	_setup_player(center)
	game.boss_attacks.clear()
	game._boss2_skills().reset()
	game._boss2_start_attack(Skills.TOBOGGAN_KIND)
	_check(game.boss2_state == Skills.STATE_TOBOGGAN, "estado do toboga")
	var slide: Dictionary = game.boss_attacks[0]
	_check(String(slide.get("kind", "")) == Skills.TOBOGGAN_KIND and slide["sliders"].size() >= 5, "faixas do toboga")
	var lane: Dictionary = slide["sliders"][0]
	var lane_dir := Vector2(lane["dir"])
	# Geovana no meio da faixa 0.
	var on_lane: Vector2 = Vector2(lane["a"]) + lane_dir * float(lane["length"]) * 0.5
	game.player_pos = on_lane
	_step_attacks(Skills.slider_launch_age(slide, lane) - 0.02)
	_check(game.player_hp == 1000, "toboga feriu antes de sair")
	pos_before = game.player_pos
	_step_attacks(float(slide["duration"]))
	var lost := 1000 - int(game.player_hp)
	_check(lost > 0, "pinguim nao feriu quem ficou na faixa")
	_check(_no_control(), "toboga nao pode congelar nem gelar")
	_check(game.player_pos == pos_before, "toboga nao pode empurrar")
	# Desvio: no vao entre duas faixas vizinhas.
	_setup_player(center)
	game.boss_attacks.clear()
	game._boss2_skills().reset()
	game._boss2_start_attack(Skills.TOBOGGAN_KIND)
	slide = game.boss_attacks[0]
	var across := Vector2(slide["sliders"][0]["dir"]).orthogonal().abs()
	var lanes: Array = []
	for s in slide["sliders"]:
		lanes.append(Vector2(s["a"]).dot(across))
	lanes.sort()
	var gap_across: float = (float(lanes[1]) + float(lanes[2])) * 0.5
	var along_dir := Vector2(slide["sliders"][0]["dir"]).abs()
	game.player_pos = across * gap_across + along_dir * center.dot(along_dir)
	_step_attacks(float(slide["duration"]))
	_check(game.player_hp == 1000, "o vao entre faixas deveria ser seguro")

	# ------------------------------------------------ rodizio
	_setup_boss()
	var seen := {}
	for hp_ratio in [1.0, 0.5, 0.3]:
		game.boss_hp = game.boss_hp_max * hp_ratio
		for i in range(400):
			game._boss2_skills().reset()
			game.boss2_last_attack = ""
			seen[game._boss2_pick_weighted_attack()] = true
	_check(seen.has(Skills.ICICLE_KIND) and seen.has(Skills.TOBOGGAN_KIND), "rodizio nunca sorteou as duas (%s)" % str(seen.keys()))
	game.boss_hp = game.boss_hp_max
	game._boss2_skills().start(Skills.ICICLE_KIND)
	var opts: Array = game._boss2_skills().rotation_options(1.0)
	_check(opts.all(func(o): return String(o[0]) != Skills.ICICLE_KIND), "recarga nao tirou a habilidade do rodizio")
	game._boss2_skills().tick(Skills.SKILL_COOLDOWN + 0.1)
	opts = game._boss2_skills().rotation_options(1.0)
	_check(opts.any(func(o): return String(o[0]) == Skills.ICICLE_KIND), "recarga nao voltou")
	# A ultimate limpa os ataques em andamento: nunca coincidem.
	_check(not game.boss_attacks.is_empty(), "preparo da checagem da ultimate")
	game._start_boss2_ultimate()
	_check(game.boss_attacks.all(func(a): return not Skills.is_skill(String(a.get("kind", "")))), "habilidade nova sobreviveu a ultimate")
	game._end_boss2_ultimate()

	print("BOSS2_CHILL_SKILLS_OK checks=%d" % checks)
	quit(0)
