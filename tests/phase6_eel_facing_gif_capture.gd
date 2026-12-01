extends SceneTree

## Quadros do GIF de 2026-11-30: Enguia do Miasma olhando para o lado certo.
## - facing: a jogadora passa de um lado para o outro das enguias, que viram
##   e cospem na direcao dela;
## - corrupt: enguia corrompida olha para o aliado que abencoa, a comum ao lado
##   continua olhando para a jogadora.
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/phase6_eel_facing_gif_capture.gd
## Saida: .agent_logs/gifs/eel_facing/<cena>/f####.png
## Saves: guarda o conteudo dos arquivos de user:// e regrava so se havia
## conteudo; arquivo novo criado aqui NAO e apagado (fica para ser movido).

const OUT := "res://.agent_logs/gifs/eel_facing/"
const DT := 1.0 / 15.0
const GUARDED := ["user://hud_config.save", "user://merchant_npc.cfg", "user://story_progress.cfg", "user://quantum_chips.cfg", "user://card_unlocks.save", "user://player_progress_cache.json", "user://tutorial_guide.cfg", "user://player_profile.save"]
var game: Node
var chrono
var frame := 0
var scene_dir := ""
var saved: Dictionary = {}
## Enguias acompanhadas: o GIF da zoom nelas (posicao na tela por quadro).
var tracked: Array = []
var track_lines: PackedStringArray = []


func _initialize() -> void:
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
	tracked.clear()
	track_lines.clear()


func _shot() -> void:
	game.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	frame += 1
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(scene_dir + "f%04d.png" % frame))
	var camera: Vector2 = game._camera(game.get_viewport_rect().size)
	var parts := PackedStringArray()
	for e in tracked:
		var sp: Vector2 = Vector2(e["pos"]) - camera
		parts.append("%d,%d,%d" % [int(sp.x), int(sp.y), 1 if game._enemy_should_flip(e) else 0])
	track_lines.append(";".join(parts))
	var file := FileAccess.open(scene_dir + "track.txt", FileAccess.WRITE)
	file.store_string("\n".join(track_lines))
	file.close()


func _record(seconds: float, step: Callable) -> void:
	for i in range(int(seconds / DT)):
		step.call(i)
		game.player_hp = game.player_hp_max
		game._process(DT)
		await _shot()


func _fresh_run(elapsed: float) -> void:
	game.forced_initial_phase = 6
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
	chrono = game.enemy_manager.chrono
	chrono.reset()
	game.phase_started_at = game.time_alive - elapsed
	chrono._phase = 6
	chrono._last_elapsed = elapsed


func _eel(offset: Vector2, corrupt: bool) -> Dictionary:
	game._spawn_enemy(game.ENEMY_MIASMA_EEL, game.player_pos + offset)
	var e: Dictionary = game.enemies.back()
	e["max_hp"] = 99999.0
	e["hp"] = 99999.0
	e["chrono_roll"] = true
	e["eel_relocate_timer"] = 999.0
	if corrupt:
		chrono.active = true
		chrono.corrupt(e)
	return e


func _run() -> void:
	await process_frame
	game.startup_thanks_done = true
	game.vol_master = 0.0
	await _capture_facing()
	await _capture_corrupt()
	game.mode = "menu"
	_restore_saves()
	game._cleanup_runtime_resources()
	root.remove_child(game)
	game.free()
	game = null
	await process_frame
	print("EEL_FACING_GIF_CAPTURE_DONE")
	quit(0)


func _capture_facing() -> void:
	_begin_scene("facing")
	_fresh_run(20.0)
	var center: Vector2 = game.player_pos
	var a := _eel(Vector2(-230, -120), false)
	var b := _eel(Vector2(230, 110), false)
	tracked.append(a)
	tracked.append(b)
	a["shoot_cd"] = 0.5
	b["shoot_cd"] = 1.2
	# A jogadora atravessa da direita para a esquerda e volta.
	await _record(9.0, func(i: int) -> void:
		var x: float = sin(float(i) * DT * TAU / 6.0) * 360.0
		game.player_pos = center + Vector2(x, 0.0)
		for e in [a, b]:
			e["eel_relocate_timer"] = 999.0
	)


func _capture_corrupt() -> void:
	_begin_scene("corrupt")
	_fresh_run(481.0)
	var center: Vector2 = game.player_pos
	var corrupt := _eel(Vector2(200, -90), true)
	var plain := _eel(Vector2(200, 130), false)
	game._spawn_enemy(game.ENEMY_LODARIO, center + Vector2(470, -60))
	var ally: Dictionary = game.enemies.back()
	ally["max_hp"] = 99999.0
	ally["hp"] = 40000.0
	ally["chrono_roll"] = true
	tracked.append(corrupt)
	tracked.append(plain)
	corrupt["shoot_cd"] = 0.4
	plain["shoot_cd"] = 0.9
	await _record(7.0, func(i: int) -> void:
		game.player_pos = center + Vector2(-60.0, sin(float(i) * DT * 1.3) * 90.0)
		ally["pos"] = center + Vector2(470, -60)
		ally["lodario_jump_timer"] = 9.0
		ally["chrono_jump_cd"] = 99.0
		for e in [corrupt, plain]:
			e["eel_relocate_timer"] = 999.0
	)
