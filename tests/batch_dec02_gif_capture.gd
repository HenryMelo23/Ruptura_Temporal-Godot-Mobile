extends SceneTree

## Quadros dos visuais do lote 02/12 (montar os GIFs com PIL depois):
## - capsulas: missao "estabilizar a fenda", as 3 capsulas caindo perto da
##   Geovana (anel de 170-300 px) e a horda indo para cima delas;
## - prismatica: fim da Coroa Espectral e os 2,5 s de invulnerabilidade com o
##   halo prismatico, inimigos batendo sem tirar vida.
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/batch_dec02_gif_capture.gd
## Saida: .agent_logs/gifs/dec02/<cena>/f####.png (a sandbox de user:// liga
## sozinha para scripts em tests/).

const OUT := "res://.agent_logs/gifs/dec02/"
const DT := 1.0 / 15.0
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
	for old in DirAccess.get_files_at(ProjectSettings.globalize_path(scene_dir)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(scene_dir + old))
	frame = 0


func _shot() -> void:
	root.size = Vector2i(1280, 720)
	game.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	frame += 1
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(scene_dir + "f%04d.png" % frame))


func _record(seconds: float, step: Callable = Callable()) -> void:
	for i in range(int(seconds / DT)):
		if step.is_valid():
			step.call(i)
		game._process(DT)
		await _shot()


func _fresh_run(manifestation: String = "") -> void:
	game.forced_initial_phase = 1
	game.run_tutorial_enabled = false
	if manifestation != "":
		game.selected_manifestation = game._manifestation_index_for_key(manifestation, game.selected_manifestation)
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
	game.spawn_timer = 9999.0
	game.shop_auto_enabled = false
	game.shop_rift_controller.allow_rift = false
	game.bargain_capsule_next_check_time = 1.0e9
	game.player_hp_max = 5000.0
	game.player_hp = 5000.0


func _run() -> void:
	await process_frame
	game.startup_thanks_done = true
	game.vol_master = 0.0
	await _capture_capsules()
	await _capture_prismatica()
	game.mode = "menu"
	print("DEC02_GIF_CAPTURE_DONE frames_dir=%s" % OUT)
	quit(0)


# ------------------------------------------------------------ capsulas
func _capture_capsules() -> void:
	_fresh_run()
	_begin_scene("capsulas")
	var npc: RTMerchantNpc = game._merchant_npc()
	npc.mission_offered = true
	npc.mission_done = false
	npc.capsules_saved = 2
	game.time_alive = 240.0
	game.player_pos = Vector2(820.0, 760.0)
	game.camera_follow_initialized = false
	for i in range(7):
		game._spawn_enemy(game.ENEMY_COMMON, game.player_pos + Vector2.from_angle(TAU * float(i) / 7.0) * 560.0)
	await _record(0.6, _hold_player)
	game._spawn_bargain_capsule()
	await _record(7.0, _capsule_step)


func _hold_player(_i: int) -> void:
	game.player_hp = game.player_hp_max


func _capsule_step(i: int) -> void:
	game.player_hp = game.player_hp_max
	# Patrulha curta entre as capsulas, atacando.
	var live: Array = game._bargain_live_capsules()
	if not live.is_empty():
		var target: Vector2 = Vector2(live[(i / 30) % live.size()]["pos"])
		var to: Vector2 = target - game.player_pos
		if to.length() > 80.0:
			game.player_pos += to.normalized() * minf(to.length() - 70.0, float(game.player_speed) * DT)
	game._try_attack()


# ------------------------------------------------------------ Prismatica
func _capture_prismatica() -> void:
	_fresh_run("prismatica")
	_begin_scene("prismatica")
	game.time_alive = 300.0
	game.next_larapio_spawn_time = 1.0e9
	game.player_hp_max = 600.0
	game.player_hp = 600.0
	game.player_pos = Vector2(1600.0, 1100.0)
	game.camera_follow_initialized = false
	game._spawn_secondary_prismatica()
	var sec: Dictionary = game._active_prismatica_secondary()
	# Pula para o final da coroa: 1 s de danca, a horda chega colada e a
	# janela de 2,5 s segura os golpes; depois a vida volta a cair.
	sec["life"] = 1.0
	await _record(1.0, _prism_step)
	for i in range(8):
		game._spawn_enemy(game.ENEMY_COMMON, game.player_pos + Vector2.from_angle(TAU * float(i) / 8.0) * 60.0)
		game.enemies[-1]["damage"] = 40.0
	await _record(3.8, _prism_step)


func _prism_step(_i: int) -> void:
	# Nada de cura: a vida so nao cai porque ela esta protegida.
	for enemy in game.enemies:
		if Vector2(enemy["pos"]).distance_to(game.player_pos) > 70.0:
			enemy["pos"] = Vector2(enemy["pos"]).move_toward(game.player_pos, 120.0 * DT)
