extends SceneTree

## Quadros dos GIFs do lote 03/12 (montar com PIL).
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/boss_body_dec03_gif_capture.gd [-- only=physics,clones,bubbles,umbra]
## Saida: .agent_logs/gifs/boss_body_dec03/<cena>/f####.png
## Roda na sandbox de user:// (UserDataSandbox liga sozinho com tests/).

const OUT := "res://.agent_logs/gifs/boss_body_dec03/"
const DT := 1.0 / 15.0
const Vigil = preload("res://scripts/systems/bosses/umbra_candle_vigil.gd")
var game: Node
var frame := 0
var scene_dir := ""


func _initialize() -> void:
	OS.low_processor_usage_mode = false
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(1280, 720)
	game = load("res://scenes/Main.tscn").instantiate()
	game.orientation_poll_timer = 9999.0
	root.add_child(game)
	call_deferred("_run")


func _begin_scene(name: String) -> void:
	scene_dir = OUT + name + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(scene_dir))
	for f in DirAccess.get_files_at(scene_dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(scene_dir + f))
	frame = 0


func _shot() -> void:
	game.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	frame += 1
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(scene_dir + "f%04d.png" % frame))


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
	game.enemy_bullets.clear()
	game.spawn_timer = 9999.0
	game.arauto_spawned = true
	game.player_hp_max = 5000.0
	game.player_hp = 5000.0
	game.event_alert_timer = 0.0
	game.phase_started_at = game.time_alive
	game.boss_ready = true
	game.experimental_boss_altar_authorized = true
	game.experimental_boss_altar_used = true
	game.boss_call_timer = -1.0
	game._start_boss_call_local()
	game.boss_call_timer = 0.0
	game._update_boss_call(0.016)
	for i in range(300):
		if game.boss_entry_timer <= 0.0 and game.boss_body_physics.solid(game):
			break
		game.player_hp = game.player_hp_max
		game._process(0.05)
	game.enemies.clear()


## Simula e grava. `walk(i)` devolve a direcao do jogador; `hold` segura o boss.
func _record(seconds: float, walk: Callable, hold: Callable = Callable()) -> void:
	for i in range(int(seconds / DT)):
		game.player_hp = game.player_hp_max
		game.spawn_timer = 9999.0
		game.enemies.clear()
		if hold.is_valid():
			hold.call(i)
		var dir: Vector2 = walk.call(i)
		if dir.length() > 0.01:
			game.last_facing = dir.normalized()
			game.player_pos = game._clamp_player_world(game.player_pos + dir.normalized() * float(game.player_speed) * DT)
		game._process(DT)
		await _shot()


func _toward(target: Vector2) -> Vector2:
	var d: Vector2 = target - game.player_pos
	return d if d.length() > 14.0 else Vector2.ZERO


func _hold_boss1(_i: int) -> void:
	game.boss_attack_timer = 999.0
	game.boss1_absorb_cooldown = 999.0
	game.boss1_rewind_cooldown = 999.0
	game.boss1_whirlpool_cooldown = 999.0


## Fisica: anda contra o Caranguejo (desliza pela borda) e ele cai em cima.
func _capture_physics() -> void:
	_begin_scene("physics")
	_fresh_boss(1)
	var anchor: Vector2 = game.boss_pos
	var hold := func(i: int) -> void:
		_hold_boss1(i)
		game.boss_pos = anchor
	game.player_pos = anchor + Vector2(-260, -40)
	# Empurra o boss em cheio e depois tenta contornar raspando na borda.
	await _record(1.6, func(i): return Vector2.RIGHT, hold)
	await _record(1.6, func(i): return Vector2(0.4, 1.0), hold)
	await _record(0.8, func(i): return Vector2.ZERO, hold)
	# O Caranguejo salta e cai em cima dela: cuspida.
	var target: Vector2 = game.player_pos
	var from: Vector2 = anchor
	var landing := func(i: int) -> void:
		_hold_boss1(i)
		var k: float = clampf(float(i) / 9.0, 0.0, 1.0)
		game.boss_pos = from.lerp(target, k)
		if i < 9:
			game.boss_entry_timer = 0.0
			game.boss_body_physics.was_solid = false
	await _record(1.6, func(i): return Vector2.ZERO, landing)
	# Tartaruga do Sertao: mesma regra no corpo grande.
	_fresh_boss(8)
	var b8: Vector2 = game.boss_pos
	game.player_pos = b8 + Vector2(-300, 30)
	var hold8 := func(_i: int) -> void:
		game.boss_pos = b8
		game.boss8_controller.attack_cd = 99.0
	await _record(2.2, func(i): return Vector2.RIGHT, hold8)


## Clones do Pai-Rato: tiro no clone, aviso em linha, explosao; ela sai de lado.
func _capture_clones() -> void:
	_begin_scene("clones")
	_fresh_boss(3)
	game._end_boss3_miasma(true)
	game._start_boss3_miasma(1)
	var clone: Vector2 = game.boss3_miasma_clone_positions[0]
	game.player_pos = game._clamp_player_world(clone + Vector2(-260, 60))
	var hold := func(_i: int) -> void:
		game.boss_attack_timer = 999.0
		game.boss3_miasma_timer = maxf(game.boss3_miasma_timer, 8.0)
	await _record(0.6, func(i): return Vector2.ZERO, hold)
	game._register_boss3_clone_hit(clone)
	await _record(0.55, func(i): return Vector2.ZERO, hold)
	await _record(1.4, func(i): return Vector2(0, -1), hold)
	# Segundo clone: fica parada e leva.
	if not game.boss3_miasma_clone_positions.is_empty():
		var clone2: Vector2 = game.boss3_miasma_clone_positions[0]
		game.player_pos = game._clamp_player_world(clone2 + Vector2(-240, 0))
		game._register_boss3_clone_hit(clone2)
		await _record(1.8, func(i): return Vector2.ZERO, hold)


## Bolhas da devolucao depois de parar o tempo (menores).
func _capture_bubbles() -> void:
	_begin_scene("bubbles")
	_fresh_boss(1)
	var anchor: Vector2 = game.boss_pos
	game.player_pos = anchor + Vector2(-360, 80)
	game.boss_attacks.append({"kind": "absorb_retaliation", "age": 0.0, "duration": 4.2, "absorbed": 900.0, "bursts": 18, "shots_per_burst": 3, "fired": 0, "spawn_cd": 0.0, "spin": 0.0})
	var holdb := func(i: int) -> void:
		_hold_boss1(i)
		game.boss_pos = anchor
	await _record(3.2, func(i): return Vector2(0, -1) if (i / 12) % 2 == 0 else Vector2(0, 1), holdb)


## UMBRA: Vigilia das Velas (fallback ate os quadros do Codex chegarem).
## A UMBRA puxa a Necrose (velas nascem pelo mapa), o sino toca, algumas
## acendem; a Geovana pega uma (passa a emitir luz) e leva ate a UMBRA. No 2o
## toque ela fica parada e a luz apaga (EXPOSTA).
func _capture_umbra() -> void:
	_begin_scene("umbra")
	_fresh_boss(5)
	game.phase5_hazards.clear()
	var hold := func(_i: int) -> void:
		game.boss5_action_timer = 99.0
		game.boss5_decision_timer = 99.0
		game.boss5_transmute_cooldown = 99.0
		game.enemy_bullets.clear()
	game._transmute_umbra_dimension("TRANSMUTAR_NECROSE")
	await _record(2.0, func(i): return Vector2.ZERO, hold)
	game.boss5_ability_cooldowns["MIASMA"] = 0.0
	game._spawn_umbra_action("MIASMA")
	var h: Dictionary = Vigil.active(game)
	var walk1 := func(_i: int) -> Vector2:
		var st: String = String(h.get("state", ""))
		if st == "wait" and float(h.get("state_t", 0.0)) > 0.8:
			var best: Vector2 = Vector2.INF
			for c in Vigil.field(game):
				if String(c["state"]) == "lit" and (best == Vector2.INF or Vector2(c["pos"]).distance_to(game.player_pos) < best.distance_to(game.player_pos)):
					best = Vector2(c["pos"])
			return _toward(best) if best != Vector2.INF else Vector2.ZERO
		if st == "carry":
			return _toward(game.boss_pos)
		return Vector2.ZERO
	await _record(9.0, walk1, hold)
	await _record(9.0, func(i): return Vector2.ZERO, hold)


func _run() -> void:
	await process_frame
	game.startup_thanks_done = true
	game.vol_master = 0.0
	var only: Array = []
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("only="):
			only = String(arg).trim_prefix("only=").split(",")
	for scene in ["physics", "clones", "bubbles", "umbra"]:
		if only.is_empty() or only.has(scene):
			await call("_capture_" + scene)
			print("GIF_SCENE %s frames=%d" % [scene, frame])
	game.mode = "menu"
	game._cleanup_runtime_resources()
	root.remove_child(game)
	game.free()
	quit(0)
