extends SceneTree

## Quadros do GIF de 2026-11-30: Enguia do Miasma olhando para o lado certo.
## - facing: a jogadora passa de um lado para o outro das enguias, que viram
##   e cospem na direcao dela;
## - corrupt: enguia corrompida olha para o aliado que abencoa, a comum ao lado
##   continua olhando para a jogadora.
## - pustule: Pustula andando (coracao batendo) e lancando o cordao, comum e
##   corrompida (2x), virando atras da jogadora (quadros do Codex, 02/12);
## - eel_cycle: Enguia ondulando, cuspindo, mergulhando e emergindo.
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/phase6_eel_facing_gif_capture.gd [-- only=pustule,eel_cycle]
## Saida: .agent_logs/gifs/eel_facing/<cena>/f####.png
## Saves: guarda o conteudo dos arquivos de user:// e regrava so se havia
## conteudo; arquivo novo criado aqui NAO e apagado (fica para ser movido).

const Anim = preload("res://scripts/presentation/phase6_creature_animation.gd")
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
		var wp: Vector2 = Vector2(e["pos"])
		# Mergulho: o sprite fica no ponto de partida nos primeiros 0,4 s.
		var reloc: float = float(e.get("eel_relocating", 0.0))
		if reloc > 0.0 and reloc * float(e.get("eel_relocate_duration", 1.0)) < Anim.EEL_DIVE_TIME:
			wp = Vector2(e.get("eel_relocate_from", wp))
		var sp: Vector2 = wp - camera
		parts.append("%d,%d,%d,%s,%.1f" % [int(sp.x), int(sp.y), 1 if game._enemy_should_flip(e) else 0, _anim_label(e), float(e.get("chrono_scale", 1.0))])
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
	var only: Array = []
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("only="):
			only = String(arg).trim_prefix("only=").split(",")
	for scene in ["facing", "corrupt", "pustule", "eel_cycle"]:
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


## Nome da animacao e quadro em uso (para a legenda do GIF).
func _anim_label(e: Dictionary) -> String:
	var tex: Texture2D = game._enemy_texture(e)
	var reloc: float = float(e.get("eel_relocating", 0.0))
	if reloc > 0.0:
		var el: float = reloc * float(e.get("eel_relocate_duration", 1.0))
		if el < Anim.EEL_DIVE_TIME:
			return "mergulho_%d" % int(el / Anim.EEL_DIVE_TIME * 4.0)
		return "subterraneo"
	var names := {Anim.PUSTULE_WALK: "andar", Anim.PUSTULE_ATTACK: "ataque", Anim.EEL_IDLE: "ondular", Anim.EEL_SPIT: "cuspe", Anim.EEL_DIVE: "emersao"}
	for key in names:
		var idx: int = Anim.frames(game, key).find(tex)
		if idx >= 0:
			return "%s_%d" % [names[key], idx]
	return "antigo"


func _capture_pustule() -> void:
	_begin_scene("pustule")
	_fresh_run(481.0)
	var center: Vector2 = game.player_pos
	var plain := _pustule(center + Vector2(240, -60), false)
	var big := _pustule(center + Vector2(-260, 80), true)
	tracked.append(plain)
	tracked.append(big)
	plain["pustule_spit_cd"] = 1.4
	big["pustule_spit_cd"] = 2.6
	await _record(9.0, func(i: int) -> void:
		var t: float = float(i) * DT
		game.player_pos = center + Vector2(sin(t * TAU / 6.0) * 330.0, cos(t * TAU / 6.0) * 90.0)
		game.player_stun_timer = 0.0
		for e in [plain, big]:
			e["pustule_mature_time"] = 999.0
	)


func _pustule(at: Vector2, corrupt: bool) -> Dictionary:
	game._spawn_enemy(game.ENEMY_FOSSIL_PUSTULE, at)
	var e: Dictionary = game.enemies.back()
	e["max_hp"] = 99999.0
	e["hp"] = 99999.0
	e["chrono_roll"] = true
	e["pustule_mature_time"] = 999.0
	if corrupt:
		chrono.active = true
		chrono.corrupt(e)
	return e


func _capture_eel_cycle() -> void:
	_begin_scene("eel_cycle")
	_fresh_run(20.0)
	var center: Vector2 = game.player_pos
	var eel := _eel(Vector2(230, -20), false)
	tracked.append(eel)
	eel["shoot_cd"] = 0.9
	await _record(9.0, func(i: int) -> void:
		game.player_pos = center + Vector2(-40.0, sin(float(i) * DT * 1.1) * 80.0)
		if i == 42:
			# Mergulha e emerge perto, para o mergulho e a emersao caberem no GIF.
			game._start_miasma_eel_relocate(eel)
			var from: Vector2 = eel["eel_relocate_from"]
			eel["eel_relocate_to"] = from + Vector2(-60, 150)
			eel["eel_relocate_duration"] = 1.6
			eel["facing_dir"] = Vector2(-60, 150).normalized()
		elif float(eel.get("eel_relocating", 0.0)) <= 0.0:
			eel["eel_relocate_timer"] = 999.0
		if i == 80:
			eel["shoot_cd"] = 0.5
	)
