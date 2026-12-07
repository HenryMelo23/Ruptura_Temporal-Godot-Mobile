extends SceneTree

## Quadros dos GIFs da Interferencia do chefe (2026-11-30); montar com PIL depois.
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/boss_interference_gif_capture.gd [-- only=p1,p2]
## Saida: .agent_logs/gifs/interference/<cena>/f####.png
## Saves: guarda o conteudo dos arquivos de user:// e regrava so se havia
## conteudo; arquivo novo criado aqui NAO e apagado (fica para ser movido).

const OUT := "res://.agent_logs/gifs/interference/"
const DT := 1.0 / 15.0
const GUARDED := ["user://hud_config.save", "user://merchant_npc.cfg", "user://story_progress.cfg", "user://quantum_chips.cfg", "user://card_unlocks.save", "user://player_progress_cache.json", "user://tutorial_guide.cfg", "user://player_profile.save"]
const Fields := preload("res://scripts/systems/bosses/boss_interference_fields.gd")
var game: Node
var ctl
var frame := 0
var scene_dir := ""
var saved: Dictionary = {}


func _initialize() -> void:
	# user:// vai para a sandbox de testes; a pasta real de saves nao e escrita.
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


## Simula e grava; o jogador anda na direcao `walk` com a lentidao do ambiente.
func _record(seconds: float, walk: Callable = Callable()) -> void:
	for i in range(int(seconds / DT)):
		game.player_hp = game.player_hp_max
		game.spawn_timer = 9999.0
		game.enemy_manager.chrono._alert_pending = false
		game.enemy_manager.chrono.alert_timer = 0.0
		if walk.is_valid():
			var dir: Vector2 = walk.call(i)
			if dir.length() > 0.01:
				game.last_facing = dir.normalized()
				game.player_pos = game._clamp_player_world(game.player_pos + dir.normalized() * float(game.player_speed) * float(game._environment_player_slow_mult()) * DT)
		game._process(DT)
		await _shot()


func _fresh_run(phase: int, elapsed: float) -> void:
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
	ctl = game.enemy_manager.interference
	ctl.reset()
	_set_elapsed(elapsed)


func _set_elapsed(elapsed: float) -> void:
	game.phase_started_at = game.time_alive - elapsed


func _run() -> void:
	await process_frame
	game.startup_thanks_done = true
	game.vol_master = 0.0
	var only: Array = []
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("only="):
			only = String(arg).trim_prefix("only=").split(",")
	for scene in ["p1a", "p1b", "p2", "p3", "p4", "p6", "p7", "p8", "p9", "p10"]:
		if only.is_empty() or only.has(scene):
			await call("_capture_" + scene)
	game.mode = "menu"
	_restore_saves()
	game._cleanup_runtime_resources()
	game.music_player.stop()
	game.music_player.stream = null
	game.rain_audio_player.stop()
	game.rain_audio_player.stream = null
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
	print("INTERFERENCE_GIF_CAPTURE_DONE")
	quit(0)


func _toward(target: Vector2) -> Vector2:
	var d: Vector2 = target - Vector2(game.player_pos)
	return d if d.length() > 12.0 else Vector2.ZERO


# ------------------------------------------------------------ 1: mare
## 10:00: aviso e a agua chegando pela borda; a Geovana corre lenta na agua.
func _capture_p1a() -> void:
	_begin_scene("p1a")
	_fresh_run(1, 598.2)
	var altar: Vector2 = Fields.altar(game)
	var ws: Vector2 = Vector2(game.WORLD_SIZE)
	var corner := Vector2(0.0 if altar.x > ws.x * 0.5 else ws.x, 0.0 if altar.y > ws.y * 0.5 else ws.y)
	game.player_pos = altar + (corner - altar).normalized() * (altar.distance_to(corner) - 520.0)
	await _record(2.0)
	# Adianta a mare ate a Geovana (nivel 2): ela anda a 30% na agua, quase no ritmo da mare.
	_set_elapsed(600.0 + 60.0 * 2.0 + 5.0)
	ctl.update(DT)
	ctl.tide_radius = maxf(Fields.tide_target(ctl) + 200.0, altar.distance_to(game.player_pos) - 110.0)
	game.player_pos = altar + (Vector2(game.player_pos) - altar).normalized() * (float(ctl.tide_radius) + 110.0)
	await _record(8.0, func(_i: int) -> Vector2: return _toward(altar + (Vector2(game.player_pos) - altar).normalized() * 260.0))


## Ultimo minuto: a mare fecha num circulo em volta do altar.
func _capture_p1b() -> void:
	_begin_scene("p1b")
	_fresh_run(1, 600.0 + 60.0 * float(Fields.TIDE_STEPS - 1) + 46.0)
	ctl.update(DT)
	var altar: Vector2 = Fields.altar(game)
	ctl.tide_radius = 620.0
	game.player_pos = altar + Vector2(520, 60)
	await _record(8.0, func(i: int) -> Vector2: return _toward(altar + Vector2(200, 40)) if i > 30 else Vector2.ZERO)


# ------------------------------------------------------------ 2: sopro
func _capture_p2() -> void:
	_begin_scene("p2")
	_fresh_run(2, 599.0)
	game.last_facing = Vector2.RIGHT
	await _record(2.0)
	_set_elapsed(600.0 + 60.0 * 3.0 + 2.0)
	await _record(4.0, func(_i: int) -> Vector2: return Vector2.RIGHT)
	# Vira para baixo e o vento vira contra o novo caminho (com aviso amarelo).
	await _record(1.0, func(_i: int) -> Vector2: return Vector2.DOWN)
	ctl.wind_timer = 0.01
	await _record(4.0, func(_i: int) -> Vector2: return Vector2.DOWN)


# ------------------------------------------------------------ golpes
func _strike_scene(name: String, phase: int, level: int, seconds: float) -> void:
	_begin_scene(name)
	_fresh_run(phase, 598.6)
	await _record(1.6)
	_set_elapsed(600.0 + 60.0 * float(level) + 2.0)
	var start: Vector2 = Vector2(game.player_pos)
	await _record(seconds, func(i: int) -> Vector2:
		var goal: Vector2 = start + Vector2(cos(float(i) * 0.05), sin(float(i) * 0.05)) * 160.0
		return _toward(goal)
	)


func _capture_p3() -> void:
	await _strike_scene("p3", 3, 3, 6.0)


func _capture_p4() -> void:
	await _strike_scene("p4", 4, 4, 6.0)


func _capture_p6() -> void:
	await _strike_scene("p6", 6, 4, 6.0)


func _capture_p7() -> void:
	# Um voo inteiro: no minimo 7 passagens seguidas (nivel 0).
	await _strike_scene("p7", 7, 0, 11.0)


func _capture_p10() -> void:
	await _strike_scene("p10", 10, 3, 7.0)


# ------------------------------------------------------------ 8: ponteiro
func _capture_p8() -> void:
	_begin_scene("p8")
	_fresh_run(8, 598.6)
	var altar: Vector2 = Fields.altar(game)
	game.player_pos = altar + Vector2(260, 220)
	await _record(1.6)
	_set_elapsed(600.0 + 60.0 * 3.0 + 2.0)
	ctl.gnomon_angle = (Vector2(game.player_pos) - altar).angle() - 1.2
	await _record(7.0, func(i: int) -> Vector2: return Vector2.RIGHT.rotated(float(i) * 0.03) * (1.0 if i % 60 < 40 else 0.0))


# ------------------------------------------------------------ 9: apagao
func _capture_p9() -> void:
	_begin_scene("p9")
	_fresh_run(9, 598.0)
	await _record(3.5, func(i: int) -> Vector2: return Vector2.RIGHT.rotated(float(i) * 0.04))
	_set_elapsed(600.0 + 60.0 * 3.0 + 2.0)
	await _record(4.0, func(i: int) -> Vector2: return Vector2.RIGHT.rotated(float(i) * 0.04))
