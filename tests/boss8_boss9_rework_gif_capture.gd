extends SceneTree

## Quadros dos GIFs do rework dos chefes 8 e 9 (02/12/2026); montar com PIL depois.
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/boss8_boss9_rework_gif_capture.gd [-- only=b8,b9]
## Saida: .agent_logs/gifs/boss89_rework/<cena>/f####.png
## user:// vai para a sandbox de testes (UserDataSandbox); os saves guardados sao
## regravados no fim so se havia conteudo.

const OUT := "res://.agent_logs/gifs/boss89_rework/"
const DT := 1.0 / 15.0
const GUARDED := ["user://hud_config.save", "user://merchant_npc.cfg", "user://story_progress.cfg", "user://quantum_chips.cfg", "user://card_unlocks.save", "user://player_progress_cache.json", "user://tutorial_guide.cfg", "user://player_profile.save"]
var game: Node
var frame := 0
var scene_dir := ""
var saved: Dictionary = {}


func _initialize() -> void:
	preload("res://scripts/systems/save/user_data_sandbox.gd").activate_if_requested()
	OS.low_processor_usage_mode = false
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for path in GUARDED:
		if FileAccess.file_exists(path):
			var bytes := FileAccess.get_file_as_bytes(path)
			if bytes.size() > 0:
				saved[path] = bytes
	root.size = Vector2i(1280, 720)
	game = load("res://scenes/Main.tscn").instantiate()
	game.orientation_poll_timer = 9999.0
	root.add_child(game)
	call_deferred("_run")


func _restore_saves() -> void:
	for path in saved.keys():
		var file := FileAccess.open(String(path), FileAccess.WRITE)
		if file != null:
			file.store_buffer(saved[path])
			file.close()


func _begin_scene(name: String) -> void:
	scene_dir = OUT + name + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(scene_dir))
	frame = 0


func _shot() -> void:
	game.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	frame += 1
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(scene_dir + "f%04d.png" % frame))


## Simula e grava. `walk(i)` devolve a direcao do jogador; `face` (opcional) para onde ela olha parada.
func _record(seconds: float, walk: Callable = Callable(), until: Callable = Callable()) -> void:
	for i in range(int(seconds / DT)):
		game.player_hp = game.player_hp_max
		game.spawn_timer = 9999.0
		game.enemy_manager.chrono._alert_pending = false
		game.enemy_manager.chrono.alert_timer = 0.0
		var dir := Vector2.ZERO
		if walk.is_valid():
			dir = walk.call(i)
		if dir.length() > 0.01:
			game.last_facing = dir.normalized()
			game.player_pos = game._clamp_player_world(game.player_pos + dir.normalized() * float(game.player_speed) * DT)
		elif game.boss_active:
			game.last_facing = (Vector2(game.boss_pos) - game.player_pos).normalized()
		game._process(DT)
		await _shot()
		if until.is_valid() and bool(until.call()):
			return


func _toward(target: Vector2) -> Vector2:
	var d: Vector2 = target - game.player_pos
	return d if d.length() > 14.0 else Vector2.ZERO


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


func _run() -> void:
	await process_frame
	game.startup_thanks_done = true
	game.vol_master = 0.0
	var only: Array = []
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("only="):
			only = String(arg).trim_prefix("only=").split(",")
	for scene in ["b8", "b9"]:
		if only.is_empty() or only.has(scene):
			await call("_capture_" + scene)
	game.mode = "menu"
	_restore_saves()
	game._cleanup_runtime_resources()
	game.music_player.stop()
	game.music_player.stream = null
	game.rain_audio_player.stop()
	root.remove_child(game)
	game.free()
	for _f in range(2):
		await process_frame
	print("BOSS89_GIF_CAPTURE_DONE")
	quit(0)


# ------------------------------------------------------------ Casco-de-Sol
func _capture_b8() -> void:
	_begin_scene("b8")
	_fresh_boss(8)
	var b8: RTBoss8Controller = game.boss8_controller
	var sk: RTBoss8SundialSkills = b8.sk
	var home: Vector2 = game.boss_pos
	game.player_pos = home + Vector2(330, 40)
	await _record(2.6)
	# Hora Marcada (estagio 2, pares opostos): espera a primeira hora acender e foge.
	game.boss_pos = home
	b8.stage = 2
	b8.attack_cd = 99.0
	game.sertao_controller.bullets.clear()
	sk.start_hora(b8)
	var safe_h := 1
	for h in range(1, 13):
		var used := false
		for step in sk.hours:
			if h in step:
				used = true
		if not used and absi(h - int(sk.hours[0][0])) % 12 <= 3:
			safe_h = h
			break
	var safe: Vector2 = sk.dial_center + Vector2.from_angle(RTBoss8SundialSkills.hour_angle(safe_h)) * 360.0
	var dodge_at: float = sk.reveal_total() + 0.35
	await _record(6.5, func(i: int) -> Vector2: return _toward(safe) if float(i) * DT > dodge_at else Vector2.ZERO, func() -> bool: return b8.mode == "walk")
	# Piao do Sol (estagio 3: 3 ricochetes).
	b8.stage = 3
	b8.attack_cd = 99.0
	sk.start_piao(b8)
	var sidestep := func(i: int) -> Vector2:
		if sk.path.size() >= 2 and i < 30:
			var d: Vector2 = (Vector2(sk.path[1]) - Vector2(sk.path[0])).normalized()
			return d.orthogonal() * (1.0 if d.orthogonal().dot(game.player_pos - Vector2(sk.path[0])) >= 0.0 else -1.0)
		return Vector2.ZERO
	await _record(5.5, sidestep, func() -> bool: return b8.mode == "walk")
	# Eclipse Rebobinado: aos 30%, tudo para, volta ao casco e o casco racha.
	game.player_pos = Vector2(game.boss_pos) + Vector2(-430, 60)
	b8.stage = 2
	b8.attack_cd = 99.0
	game.boss_hp = game.boss_hp_max * 0.29
	var circle := func(_i: int) -> Vector2:
		if b8.mode == "eclipse" and sk.ecl_phase == 1:
			return (game.player_pos - Vector2(game.boss_pos)).orthogonal()
		return Vector2.ZERO
	await _record(13.0, circle, func() -> bool: return b8.mode == "walk")
	await _record(0.6)


# ------------------------------------------------------------ Matriarca
func _capture_b9() -> void:
	_begin_scene("b9")
	_fresh_boss(9)
	var b9: RTBoss9Controller = game.boss9_controller
	var sk: RTBoss9SilkSkills = b9.sk
	var c: RTCriptaController = game.cripta_controller
	var home: Vector2 = game.boss_pos
	game.player_pos = home + Vector2(320, 60)
	await _record(1.6)
	# Farol dos Oito Olhos (estagio 2: 8 feixes em passos).
	b9.stage = 2
	b9.ambush_cd = 99.0
	sk.start_farol(b9, (game.player_pos - Vector2(game.boss_pos)).normalized())
	await _record(5.5, Callable(), func() -> bool: return b9.mode == "walk")
	# Tear da Cripta: fios e a corrida pelo fio.
	b9.daze = 0.0
	b9.ambush_cd = 99.0
	sk.start_tear(b9)
	await _record(1.2)
	b9.attack_cd = 99.0
	var tear: Array = c.threads.filter(func(th): return bool(th.get("tear", false)))
	if not tear.is_empty():
		# Fio ao alcance da corrida; a Geovana para ao lado dele e cruza na perpendicular.
		var best: Dictionary = tear[0]
		var best_d := INF
		for cand in tear:
			var d: float = minf(Vector2(game.boss_pos).distance_to(cand["a"]), Vector2(game.boss_pos).distance_to(cand["b"])) + Vector2(cand["a"]).distance_to(cand["b"]) * 0.5
			if d < best_d:
				best_d = d
				best = cand
		var mid: Vector2 = Vector2(best["a"]).lerp(Vector2(best["b"]), 0.5)
		var n: Vector2 = (Vector2(best["b"]) - Vector2(best["a"])).orthogonal().normalized()
		if n.dot(game.player_pos - mid) < 0.0:
			n = -n
		game.player_pos = mid + n * 110.0 - Vector2(0, 30)
		# Ela espera perto da ponta do fio, dentro da vista da Geovana.
		var end: Vector2 = best["a"] if Vector2(best["a"]).distance_to(game.player_pos) < Vector2(best["b"]).distance_to(game.player_pos) else best["b"]
		game.boss_pos = end + (end - mid).normalized() * 120.0 + n * 60.0
		sk.ride_cd = 0.0
		await _record(0.5)
		var cross := func(_i: int) -> Vector2: return -n if b9.mode == "walk" else Vector2.ZERO
		await _record(5.0, cross, func() -> bool: return b9.daze > 0.0 and b9.mode == "walk")
	await _record(0.8)
	c.threads = c.threads.filter(func(th): return not bool(th.get("tear", false)))
	# Escuta no Apagao: para na batida (silencio), anda na batida (queda).
	b9.daze = 0.0
	b9.blackout_done = true
	b9.ambush_cd = 99.0
	game.boss_pos = home
	game.player_pos = home + Vector2(0, 280)
	sk.start_escuta(b9)
	var sneak := func(i: int) -> Vector2:
		var moving: bool = sk.esc_cycle == 1 or sk.esc_sub != "listen"
		return Vector2.RIGHT.rotated(float(i) * 0.05) if moving else Vector2.ZERO
	await _record(11.0, sneak, func() -> bool: return b9.mode != "escuta")
	await _record(1.0)
	# Mil Olhos em Orbita: fora do anel, depois atravessa o meio (2 olhos = bote).
	b9.daze = 0.0
	b9.blind = 0.0
	b9.stage = 3
	b9.thousand_done = true
	b9.ambush_cd = 99.0
	game.boss_pos = home + Vector2(0, -200)
	game.player_pos = home + Vector2(0, 260)
	b9._start_mil_olhos()
	var center: Vector2 = sk.orbit_center
	var outside: Vector2 = center + Vector2(0, RTBoss9SilkSkills.ORBIT_RADIUS + 140.0)
	game.player_pos = outside
	await _record(4.2)
	await _record(3.0, func(i: int) -> Vector2: return _toward(center), func() -> bool: return b9.mode == "pounce")
	await _record(1.6)
	for e in b9.watchers():
		e["hp"] = -1.0
	await _record(2.2)
