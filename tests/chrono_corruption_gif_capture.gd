extends SceneTree

## Quadros dos GIFs de 2026-11-30 (montar com PIL depois):
## - catalog: aba Itens (sprites dos itens) e aba Inimigos (sprites atuais);
## - activation: aviso da Corrupcao Cronologica e aura nos corrompidos;
## - p1..p6: evolucoes de cada fase com VFX novo.
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/chrono_corruption_gif_capture.gd [-- only=p1,p2]
## Saida: .agent_logs/gifs/chrono/<cena>/f####.png
## Saves: guarda o conteudo dos arquivos de user:// e regrava so se havia
## conteudo; arquivo novo criado aqui NAO e apagado (fica para ser movido).

const OUT := "res://.agent_logs/gifs/chrono/"
const DT := 1.0 / 15.0
const GUARDED := ["user://hud_config.save", "user://merchant_npc.cfg", "user://story_progress.cfg", "user://quantum_chips.cfg", "user://card_unlocks.save", "user://player_progress_cache.json", "user://tutorial_guide.cfg", "user://player_profile.save"]
var game: Node
var chrono
var frame := 0
var scene_dir := ""
var saved: Dictionary = {}
var actors: Dictionary = {}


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


func _shot() -> void:
	game.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	frame += 1
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(scene_dir + "f%04d.png" % frame))


func _record(seconds: float, step: Callable = Callable(), simulate := true) -> void:
	for i in range(int(seconds / DT)):
		if step.is_valid():
			step.call(i)
		if simulate:
			game.player_hp = game.player_hp_max
			game._process(DT)
		await _shot()


func _fresh_run(phase: int, elapsed: float = 20.0) -> void:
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
	# O Arauto (8 min nas fases 1 e 6) limparia os inimigos da cena.
	game.arauto_spawned = true
	game.player_hp_max = 5000.0
	game.player_hp = 5000.0
	chrono = game.enemy_manager.chrono
	chrono.reset()
	game.phase_started_at = game.time_alive - elapsed
	# Cenas das evolucoes: relogio de fase baixo (sem Sineiro, Suturador, Ritual
	# ou Arauto por tempo) e a corrupcao ligada a forca nos inimigos da cena.
	chrono._phase = phase
	chrono._last_elapsed = elapsed
	actors.clear()


func _spawn(key: String, kind: String, offset: Vector2, corrupt := true, tough := true) -> Dictionary:
	game._spawn_enemy(kind, game.player_pos + offset)
	var e: Dictionary = game.enemies.back()
	if tough:
		e["max_hp"] = 99999.0
		e["hp"] = 99999.0
	if corrupt:
		e["chrono_roll"] = true
		chrono.active = true
		chrono.corrupt(e)
	else:
		e["chrono_roll"] = true
	actors[key] = e
	return e


func _run() -> void:
	await process_frame
	game.startup_thanks_done = true
	game.vol_master = 0.0
	var only: Array = []
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("only="):
			only = String(arg).trim_prefix("only=").split(",")
	for scene in ["catalog", "activation", "p1a", "p1b", "p2", "p3a", "p3b", "p4", "p6"]:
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
	print("CHRONO_GIF_CAPTURE_DONE")
	quit(0)


# ------------------------------------------------------------ catalogo
func _capture_catalog() -> void:
	_begin_scene("catalog")
	game.mode = "catalog"
	game.ui_platform_override_unlocked = true
	game.ui_platform_override = "desktop"
	for tab in [6, 1]:
		game._catalog_reset_tab(tab)
		# Espera as artes carregarem em thread.
		for i in range(40):
			game._process(DT)
			await process_frame
		for i in range(60):
			game.catalog_scroll_px = float(i) * 14.0
			game._process(DT)
			await _shot()
	game.mode = "menu"


# ------------------------------------------------------------ ativacao
func _capture_activation() -> void:
	_begin_scene("activation")
	_fresh_run(1, 478.6)
	var kinds := [game.ENEMY_COMMON, game.ENEMY_COMMON, game.ENEMY_PROJECTOR, game.ENEMY_CRYSTAL, game.ENEMY_COMMON, game.ENEMY_STALKER, game.ENEMY_CURATER, game.ENEMY_COMMON, game.ENEMY_SHIELD_REFLECTOR, game.ENEMY_COUT_ATTACK_SPEED]
	for i in range(kinds.size()):
		var e := _spawn("a%d" % i, kinds[i], Vector2.from_angle(float(i) * TAU / kinds.size()) * 300.0, false)
		e.erase("chrono_roll")
	var forced := [2, 3, 6, 8]
	await _record(5.0, func(i: int) -> void:
		if i == 24:
			for k in forced:
				chrono.corrupt(actors["a%d" % k])
	)


# ------------------------------------------------------------ fase 1
func _capture_p1a() -> void:
	_begin_scene("p1a")
	_fresh_run(1)
	_spawn("errante", game.ENEMY_COMMON, Vector2(160, 0))
	var stalker := _spawn("stalker", game.ENEMY_STALKER, Vector2(-260, -60))
	stalker["chrono_leap_cd"] = 1.4
	var proj := _spawn("proj", game.ENEMY_PROJECTOR, Vector2(40, 330))
	proj["shoot_cd"] = 0.6
	await _record(6.0, func(i: int) -> void:
		game.player_pos += Vector2(sin(float(i) * 0.08) * 1.5, 0)
	)


func _capture_p1b() -> void:
	_begin_scene("p1b")
	_fresh_run(1)
	_spawn("crystal", game.ENEMY_CRYSTAL, Vector2(-220, 40))
	var cur := _spawn("curater", game.ENEMY_CURATER, Vector2(320, -160))
	cur["chrono_heal_cd"] = 0.5
	var hurt := _spawn("hurt", game.ENEMY_COMMON, Vector2(-120, -260), false)
	hurt["hp"] = 30000.0
	var hurt2 := _spawn("hurt2", game.ENEMY_COMMON, Vector2(-320, -160), false)
	hurt2["hp"] = 20000.0
	var rew := _spawn("rew", game.ENEMY_COUT_ATTACK_SPEED, Vector2(260, 160))
	var brig := _spawn("brig", game.ENEMY_SHIELD_REFLECTOR, Vector2(-80, 300))
	brig["shield_active"] = true
	brig["shield_cycle"] = 14.0
	await _record(7.0, func(i: int) -> void:
		if i == 20:
			rew["hp"] = 0.0
			game._kill_enemy(rew)
		if i == 45:
			brig["chrono_absorb"] = float(brig["max_hp"]) * 0.6
		for e in game.enemies:
			if bool(e.get("chrono_summoned", false)):
				e["speed"] = 0.0
	)


# ------------------------------------------------------------ fase 2
func _capture_p2() -> void:
	_begin_scene("p2")
	_fresh_run(2)
	var g1 := _spawn("guindin", game.ENEMY_COMMON, Vector2(300, -60))
	g1["shoot_cd"] = 0.2
	var g2 := _spawn("guindin2", game.ENEMY_COMMON, Vector2(-300, 60))
	g2["shoot_cd"] = 0.9
	var pyro := _spawn("pyro", game.ENEMY_PYRO_PENGUIN, Vector2(-360, -260))
	pyro["shoot_cd"] = 0.3
	var kami := _spawn("kami", game.ENEMY_KAMIKAZE, Vector2(520, 260))
	await _record(7.0, func(i: int) -> void:
		game.last_facing = Vector2.RIGHT
		if i > 20 and i < 60:
			game.player_pos += Vector2(70.0 * DT, 0)
	)


# ------------------------------------------------------------ fase 3
func _capture_p3a() -> void:
	_begin_scene("p3a")
	_fresh_run(3)
	_spawn("devoto", game.ENEMY_DEVOTO, Vector2(120, 0))
	var flag := _spawn("flag", game.ENEMY_FLAGELANTE, Vector2(-240, 120))
	flag["chrono_whip_cd"] = 0.8
	var inc := _spawn("inc", game.ENEMY_INCENSARIO, Vector2(260, -220))
	inc["shoot_cd"] = 0.3
	await _record(6.0)


func _capture_p3b() -> void:
	_begin_scene("p3b")
	_fresh_run(3)
	var relic := _spawn("relic", game.ENEMY_RELICARIO, Vector2(220, 40))
	relic["chrono_wave_cd"] = 0.8
	relic["phase3_relic_cd"] = 0.4
	_spawn("ally1", game.ENEMY_DEVOTO, Vector2(300, 140), false)
	_spawn("ally2", game.ENEMY_DEVOTO, Vector2(320, -80), false)
	var guard := _spawn("guard", game.ENEMY_GUARDIAO, Vector2(-420, -120))
	guard["chrono_charge_cd"] = 2.4
	var salmo := _spawn("salmo", game.ENEMY_SALMODIANTE, Vector2(-260, 260))
	salmo["shoot_cd"] = 1.2
	await _record(7.0)


# ------------------------------------------------------------ fase 4
func _capture_p4() -> void:
	_begin_scene("p4")
	_fresh_run(4)
	var carto := _spawn("carto", game.ENEMY_NEXUS_CARTOGRAPHER, Vector2(-320, 0))
	carto["nexus_cast_cd"] = 0.4
	var crono := _spawn("crono", game.ENEMY_NEXUS_CHRONOPHAGE, Vector2(260, -200))
	crono["nexus_cast_cd"] = 1.6
	var refr := _spawn("refr", game.ENEMY_NEXUS_REFRACTOR, Vector2(380, 160))
	refr["nexus_cast_cd"] = 0.8
	var weaver := _spawn("weaver", game.ENEMY_NEXUS_WEAVER, Vector2(-200, 280))
	weaver["nexus_cast_cd"] = 3.0
	var echo := _spawn("echo", game.ENEMY_NEXUS_ECHO, Vector2(-260, -260))
	echo["nexus_cast_cd"] = 2.2
	await _record(8.0, func(i: int) -> void:
		game.player_pos += Vector2(cos(float(i) * 0.05), sin(float(i) * 0.05)) * 40.0 * DT
	)


# ------------------------------------------------------------ fase 6
func _capture_p6() -> void:
	_begin_scene("p6")
	_fresh_run(6)
	_spawn("eel", game.ENEMY_MIASMA_EEL, Vector2(300, -140))
	var friend := _spawn("friend", game.ENEMY_LODARIO, Vector2(420, 80), false)
	friend["hp"] = 40000.0
	var lod := _spawn("lod", game.ENEMY_LODARIO, Vector2(-520, 120))
	lod["chrono_jump_cd"] = 0.6
	var pus := _spawn("pus", game.ENEMY_FOSSIL_PUSTULE, Vector2(-260, -280))
	pus["pustule_spit_cd"] = 1.8
	await _record(8.0, func(i: int) -> void:
		if i > 30:
			game.player_pos += Vector2(0, 60.0 * DT) if (i / 20) % 2 == 0 else Vector2(0, -60.0 * DT)
	)
