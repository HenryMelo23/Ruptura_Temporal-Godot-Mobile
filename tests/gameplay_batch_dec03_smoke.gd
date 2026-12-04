extends SceneTree

## Lote 03/12: Suturador, fuga do Larapio, Estase 1,5 s, alcance do altar,
## spawns fora da tela, orbes de cura na luta, evolucao pelo catalogo e som 3D.

var game: Node
var failed := false
var notes: PackedStringArray = []


func _initialize() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failed = true
	push_error("GAMEPLAY_BATCH_DEC03_FAIL " + message)
	print("GAMEPLAY_BATCH_DEC03_FAIL %s" % message)


func _start_phase(phase: int) -> void:
	game.forced_initial_phase = phase
	game._start_game()
	game.set_process(false)
	game.set_physics_process(false)
	game.player_start_down_fall_timer = 0.0
	game.player_start_down_landing_timer = 0.0
	game.mode = "game"
	game.is_dead = false


func _run() -> void:
	await process_frame
	root.size = Vector2i(1280, 720)
	await process_frame
	_test_suturer()
	_test_larapio_escape()
	_test_estase()
	_test_altar_reach()
	_test_offscreen_spawns()
	_test_boss_heal_orbs()
	_test_catalog_specter_upgrade()
	_test_positional_audio()
	_test_map_edge_frame()
	if failed:
		quit(1)
		return
	print("GAMEPLAY_BATCH_DEC03_SMOKE_OK " + " ".join(notes))
	quit(0)


func _test_suturer() -> void:
	var controller: RTPhase6AmberSuturerController = game.amber_suturer_controller
	_check(controller != null, "suturer controller missing")
	if controller == null:
		return
	_check(is_equal_approx(controller.CRYSTAL_SUTURE_COOLDOWN, 85.0), "suture cooldown should be 85s (was 60)")
	_check(is_equal_approx(controller.OBSERVE_TIME, 2.9), "ability gap should be 2.9s (was 2.1)")
	_check(is_equal_approx(controller.ARMOR_BASE_REDUCTION, 0.55), "armor should be 55% (was 72%)")
	_start_phase(6)
	game.enemies.clear()
	var enemy: Dictionary = controller.spawn_now()
	_check(not enemy.is_empty(), "suturer did not spawn")
	if enemy.is_empty():
		return
	var expected_hp: float = maxf(2400.0, float(game.enemy_base_hp) * 12.0) * controller.hp_multiplier_for_party(1)
	_check(is_equal_approx(float(enemy.get("max_hp", 0.0)), expected_hp), "suturer HP %.0f != %.0f" % [float(enemy.get("max_hp", 0.0)), expected_hp])
	_check(RTOffscreenSpawnPolicy.is_offscreen(game, Vector2(enemy.get("pos", Vector2.ZERO))), "suturer spawned on screen")
	notes.append("suturer_hp=%.0f" % expected_hp)


func _test_larapio_escape() -> void:
	_check(is_equal_approx(float(game.LARAPIO_PORTAL_TIME), 16.0), "larapio escape should take 16s (was 10)")
	_start_phase(1)
	game.enemies.clear()
	game.player_pos = Vector2(400, 400)
	game.score = 0
	game._spawn_enemy(game.ENEMY_LARAPIO, Vector2(2400, 1600))
	var lar: Dictionary = game.enemies.back()
	lar["stolen"] = 120
	lar["hp"] = float(lar["max_hp"]) * 0.6
	lar["larapio_ult_cd"] = 999.0
	var elapsed := 0.0
	var step := 0.1
	while game.enemies.has(lar) and elapsed < 30.0:
		lar["hp"] = float(lar["max_hp"]) * 0.6
		lar["larapio_ult_cd"] = 999.0
		lar["pos"] = Vector2(2400, 1600)
		game._update_larapio(lar, step)
		elapsed += step
	_check(not game.enemies.has(lar), "larapio never escaped")
	_check(elapsed >= 15.85 and elapsed <= 16.6, "larapio escaped after %.2fs (expected ~16)" % elapsed)
	notes.append("larapio_escape=%.1fs" % elapsed)
	game.enemies.clear()


func _test_estase() -> void:
	game._reset_card_counts()
	game._apply_card(game._find_card_by_id(game.CARD_ESTASE_ID))
	game.mode = "game"
	game.is_dead = false
	game.estase_reparadora_anchor = game.player_pos
	game.estase_reparadora_timer = 0.0
	game.estase_reparadora_active = false
	for _i in range(14):
		game._update_estase_reparadora(0.1)
	_check(not game.estase_reparadora_active, "estase active before 1.5s")
	for _i in range(2):
		game._update_estase_reparadora(0.1)
	_check(game.estase_reparadora_active, "estase not active after 1.6s still")
	_check(is_equal_approx(float(game.ESTASE_REPARADORA_STILL_TIME), 1.5), "estase still time constant")
	notes.append("estase=1.5s")
	game._reset_card_counts()


func _test_altar_reach() -> void:
	var controller: RTExperimentalPhaseController = game.experimental_phase_controller
	_check(is_equal_approx(controller.ALTAR_INTERACTION_RADIUS, 177.0), "altar radius should be 177 (118 +50%)")
	_start_phase(2)
	var altar: Vector2 = game.experimental_boss_altar_pos
	game.player_pos = altar + Vector2(170.0, 0.0)
	controller.update(0.05)
	_check(bool(game.experimental_boss_altar_near), "player 170px away should be within altar reach")
	game.player_pos = altar + Vector2(190.0, 0.0)
	controller.update(0.05)
	_check(not bool(game.experimental_boss_altar_near), "player 190px away should be out of altar reach")
	game.player_pos = altar + Vector2(0.0, 160.0)
	controller.update(controller.ALTAR_HOLD_TIME + 0.05)
	_check(bool(game.experimental_boss_altar_used) and (game.mode == "boss_call" or float(game.boss_call_timer) >= 0.0), "altar did not call boss from 160px")
	notes.append("altar=177")


func _test_offscreen_spawns() -> void:
	var checked := 0
	var phases := [1, 2, 3, 4, 6, 7, 8, 9, 10]
	for phase in phases:
		_start_phase(phase)
		game.enemies.clear()
		for sample in range(60):
			# Joga a camera por varios pontos, inclusive perto das bordas do mapa.
			var t := float(sample) / 60.0
			game.player_pos = Vector2(lerpf(120.0, game.WORLD_SIZE.x - 120.0, fmod(t * 7.3, 1.0)), lerpf(110.0, game.WORLD_SIZE.y - 110.0, fmod(t * 3.1, 1.0)))
			game.camera_follow_initialized = false
			var pos: Vector2 = game._spawn_point_on_edge() if sample % 2 == 0 else game._spawn_point_for_type(game.ENEMY_COMMON)
			_check(RTOffscreenSpawnPolicy.is_offscreen(game, pos), "phase %d spawn on screen at %s (player %s)" % [phase, pos, game.player_pos])
			_check(Rect2(Vector2.ZERO, game.WORLD_SIZE).has_point(pos), "phase %d spawn outside world %s" % [phase, pos])
			if RTMapPropColliders.active(game):
				_check(not RTMapPropColliders.blocked(game, pos, RTOffscreenSpawnPolicy.BODY_RADIUS * 0.9), "phase %d spawn inside map collision %s" % [phase, pos])
			checked += 1
			if failed:
				return
	notes.append("offscreen_spawns=%d" % checked)


func _test_boss_heal_orbs() -> void:
	_start_phase(1)
	game.heal_orbs.clear()
	game.player_pos = game.WORLD_SIZE * 0.5
	game.boss_active = true
	game.boss_hp = 5000.0
	game.boss_pos = game.player_pos + Vector2(300, 0)
	game.player_hp = int(game.player_hp_max * 0.5)
	var supply: RTBossHealSupply = game.boss_heal_supply
	supply.reset()
	var max_active := 0
	var spawned_positions: Array[Vector2] = []
	for frame in range(int(400.0 / 0.25)):
		game.time_alive += 0.25
		var before: int = supply.dropped
		supply.update(game, 0.25)
		if supply.dropped > before:
			var orb: Dictionary = game.heal_orbs.back()
			spawned_positions.append(Vector2(orb["pos"]))
			_check(bool(orb.get("boss_supply", false)) and String(orb.get("kind", "")) == "heal", "boss orb flags")
			_check(RTOffscreenSpawnPolicy.is_offscreen(game, Vector2(orb["pos"]), 0.0), "boss heal orb dropped on screen")
		max_active = maxi(max_active, supply.active_count(game))
		for orb in game.heal_orbs:
			orb["life"] = float(orb["life"]) - 0.25
		game.heal_orbs = game.heal_orbs.filter(func(o): return float(o["life"]) > 0.0)
	_check(supply.dropped == RTBossHealSupply.MAX_PER_FIGHT, "fight cap: dropped %d" % supply.dropped)
	_check(max_active <= RTBossHealSupply.MAX_ACTIVE, "more than one boss orb at once")
	_check(spawned_positions.size() > 0 and spawned_positions[0] != Vector2.ZERO, "no boss orb positions")
	# Ninguem ferido: nao cai.
	supply.reset()
	game.heal_orbs.clear()
	game.player_hp = game.player_hp_max
	game.time_alive += 5.0
	for _i in range(200):
		game.time_alive += 0.25
		supply.update(game, 0.25)
	_check(supply.dropped == 0, "boss orb dropped with full HP")
	game.boss_active = false
	game.boss_hp = 0.0
	game.heal_orbs.clear()
	notes.append("boss_orbs=%d" % RTBossHealSupply.MAX_PER_FIGHT)


func _test_catalog_specter_upgrade() -> void:
	game.mode = "catalog"
	game.active_character_key = game.CHARACTER_GEOVANA if "CHARACTER_GEOVANA" in game else String(game.active_character_key)
	var key: String = String(game.AURAS[0].get("key", ""))
	game.unlocked_spectrum_ids[key] = true
	game.specter_levels[key] = 1
	var cost: int = game._specter_upgrade_cost_for_key(key)
	game.persistent_spectral_coins = cost + 7
	game.spectral_coins = game.persistent_spectral_coins
	var events_before: int = game.player_progress_pending_events.size()
	var ok: bool = RTCatalogSpecterUpgrade.try_upgrade(game, key)
	_check(ok, "catalog upgrade failed with enough coins")
	_check(int(game._specter_level(key)) == 2, "catalog upgrade did not raise level")
	_check(int(game.persistent_spectral_coins) == 7, "catalog upgrade cost mismatch: %d" % int(game.persistent_spectral_coins))
	var last_event: Dictionary = game.player_progress_pending_events.back() if game.player_progress_pending_events.size() > events_before else {}
	_check(not last_event.is_empty() and JSON.stringify(last_event).contains("specter_upgrade"), "catalog upgrade did not queue specter_upgrade event")
	var again: bool = RTCatalogSpecterUpgrade.try_upgrade(game, key)
	_check(not again and int(game._specter_level(key)) == 2, "upgrade without coins went through")
	notes.append("catalog_upgrade=lv2 cost=%d" % cost)
	game.mode = "game"


func _test_positional_audio() -> void:
	var audio: Node = root.get_node("AudioManager")
	game.vol_master = 1.0
	game.vol_sfx = 1.0
	var viewport: Vector2 = game.get_viewport_rect().size
	var cam: Vector2 = game._camera(viewport)
	var center: Vector2 = cam + viewport * 0.5
	audio.play_sfx_at("Larapio-Dead.mp3", center + Vector2(500, 0))
	var right: Dictionary = audio.last_positional
	_check(float(Vector2(right.get("offset", Vector2.ZERO)).x) > 400.0, "positional offset right")
	_check(audio.positional_pan_estimate(Vector2(right["offset"])) > 0.5, "positional pan right")
	audio.play_sfx_at("Larapio-Dead.mp3", center + Vector2(-500, 0))
	_check(audio.positional_pan_estimate(Vector2(audio.last_positional["offset"])) < -0.5, "positional pan left")
	notes.append("audio3d=true")


func _test_map_edge_frame() -> void:
	_start_phase(6)
	game.player_pos = game.WORLD_SIZE * 0.5
	_check(RTMapEdgeFramePresentation.max_intensity(game) == 0.0, "edge frame drawn in the middle of the map")
	game.player_pos = Vector2(400.0, game.WORLD_SIZE.y * 0.5)
	_check(RTMapEdgeFramePresentation.max_intensity(game) == 0.0, "edge frame visible 400px away")
	game.player_pos = Vector2(150.0, game.WORLD_SIZE.y * 0.5)
	var mid: float = RTMapEdgeFramePresentation.max_intensity(game)
	_check(mid > 0.2 and mid < 0.9, "edge frame should be partial at 150px (%.2f)" % mid)
	game.player_pos = Vector2(4.0, game.WORLD_SIZE.y * 0.5)
	_check(RTMapEdgeFramePresentation.max_intensity(game) > 0.97, "edge frame should be full at the border")
	_check(RTMapEdgeFramePresentation.phase_color(game) == RTMapEdgeFramePresentation.PHASE_COLORS[6], "edge frame should use the phase 6 palette")
	game.time_alive += 5.0
	var viewport: Vector2 = game.get_viewport_rect().size
	RTMapEdgeFramePresentation._update_pulse(game, RTMapEdgeFramePresentation.edge_distances(game))
	_check(RTMapEdgeFramePresentation.pulse_ratio(game) > 0.9, "touching the border did not pulse")
	_check(viewport.x > 0.0, "viewport")
	# EX7 (mapa classico experimental) tambem tem limite e cor.
	game.experimental_phase_active = true
	game.current_phase = 7
	game.WORLD_SIZE = game.DEFAULT_WORLD_SIZE
	game.player_pos = Vector2(game.WORLD_SIZE.x - 10.0, 300.0)
	_check(RTMapEdgeFramePresentation.max_intensity(game) > 0.9, "EX7 border frame")
	game.experimental_phase_active = false
	notes.append("edge_frame=true")
