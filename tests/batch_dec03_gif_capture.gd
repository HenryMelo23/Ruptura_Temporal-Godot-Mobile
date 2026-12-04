extends SceneTree

## Quadros dos visuais do lote 03/12 (montar os GIFs com PIL depois):
## - orbes: orbes de cura surgindo (queda, pilar de luz, cruz, brilho);
## - orbes_boss: luta contra o boss, orbe cai fora da tela, seta de borda verde,
##   a Geovana vai buscar e coleta;
## - catalogo: ficha de um espectro no Catalogo, botao EVOLUIR e o estouro;
## - previas: janela de previa da selecao de manifestacao com os atlas novos.
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/batch_dec03_gif_capture.gd [-- --scene=orbes]
## Saida: .agent_logs/gifs/dec03/<cena>/f####.png

const OUT := "res://.agent_logs/gifs/dec03/"
const DT := 1.0 / 15.0
var game: Node
var frame := 0
var scene_dir := ""
var only := ""


func _initialize() -> void:
	OS.low_processor_usage_mode = false
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(1280, 720)
	game = load("res://scenes/Main.tscn").instantiate()
	game.orientation_poll_timer = 9999.0
	root.add_child(game)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--scene="):
			only = argument.trim_prefix("--scene=")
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


func _fresh_run(phase: int = 1) -> void:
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
	game.heal_orbs.clear()
	game.spawn_timer = 9999.0
	game.shop_auto_enabled = false
	game.shop_rift_controller.allow_rift = false
	game.bargain_capsule_next_check_time = 1.0e9
	game.next_larapio_spawn_time = 1.0e9
	game.player_hp_max = 5000.0
	game.player_hp = 5000.0


func _wanted(name: String) -> bool:
	return only == "" or only == name


func _run() -> void:
	await process_frame
	game.startup_thanks_done = true
	game.vol_master = 0.0
	if _wanted("orbes"):
		await _capture_orbs()
	if _wanted("orbes_boss"):
		await _capture_boss_orbs()
	if _wanted("catalogo"):
		await _capture_catalog()
	if _wanted("moldura"):
		await _capture_frame()
	if _wanted("previas"):
		await _capture_previews()
	game.mode = "menu"
	print("DEC03_GIF_CAPTURE_DONE frames_dir=%s" % OUT)
	quit(0)


# ------------------------------------------------------------ orbes
func _capture_orbs() -> void:
	_fresh_run(1)
	_begin_scene("orbes")
	game.player_pos = Vector2(900.0, 800.0)
	game.camera_follow_initialized = false
	game.player_hp = 2600.0
	await _record(0.3, _hold)
	var spots := [Vector2(170, -40), Vector2(-150, 60), Vector2(60, 150), Vector2(-40, -150)]
	for index in range(spots.size()):
		game._spawn_heal_orb(game.player_pos + spots[index], 0.25)
		await _record(0.55, _hold)
	await _record(1.4, _hold)
	# Vai ate o primeiro orbe e coleta.
	await _record(1.6, _walk_to_first_orb)


func _hold(_i: int) -> void:
	game.player_hp = minf(game.player_hp, 2600.0)


func _walk_to_first_orb(_i: int) -> void:
	for orb in game.heal_orbs:
		var target: Vector2 = Vector2(orb["pos"])
		var to: Vector2 = target - game.player_pos
		if to.length() > 4.0:
			game.player_pos += to.normalized() * minf(to.length(), 260.0 * DT)
		return


# ------------------------------------------------------------ orbes na luta
func _capture_boss_orbs() -> void:
	_fresh_run(1)
	_begin_scene("orbes_boss")
	var altar: Vector2 = game.experimental_boss_altar_pos
	game.player_pos = altar
	game.camera_follow_initialized = false
	game.experimental_phase_controller.update(game.experimental_phase_controller.ALTAR_HOLD_TIME + 0.05)
	var guard := 0
	while not game.boss_active and guard < 600:
		game._process(DT)
		guard += 1
	game.player_hp = 2400.0
	game.boss_heal_supply.reset()
	game.boss_heal_supply._last_update_time = game.time_alive
	game.boss_heal_supply.timer = 0.6
	await _record(1.4, _boss_hold)
	await _record(5.5, _boss_fetch)


func _boss_hold(_i: int) -> void:
	game.player_hp = minf(maxf(game.player_hp, 2200.0), 2600.0)


func _boss_fetch(_i: int) -> void:
	_boss_hold(_i)
	for orb in game.heal_orbs:
		if not bool(orb.get("boss_supply", false)):
			continue
		var to: Vector2 = Vector2(orb["pos"]) - game.player_pos
		if to.length() > 4.0:
			game.player_pos += to.normalized() * minf(to.length(), 300.0 * DT)
		return


# ------------------------------------------------------------ catalogo
func _capture_catalog() -> void:
	game.mode = "menu"
	game.is_multiplayer = false
	game.active_character_key = game.CHARACTER_GEOVANA
	var key: String = String(game.AURAS[0].get("key", ""))
	game.unlocked_spectrum_ids[key] = true
	game.specter_levels[key] = 3
	game.persistent_spectral_coins = int(game._specter_upgrade_cost_for_key(key)) * 2 + 40
	game.spectral_coins = game.persistent_spectral_coins
	game.mode = "catalog"
	game.catalog_cache.clear()
	game._catalog_reset_tab(5)
	var items: Array = game._catalog_items()
	for index in range(items.size()):
		if String(Dictionary(items[index]).get("key", "")) == key:
			game.catalog_selected = index
	game.catalog_detail_open = true
	_begin_scene("catalogo")
	await _record(1.0)
	RTCatalogSpecterUpgrade.try_upgrade(game, key)
	await _record(1.8)
	RTCatalogSpecterUpgrade.try_upgrade(game, key)
	await _record(1.8)


# ------------------------------------------------------------ previas
func _capture_previews() -> void:
	game.mode = "manifest"
	game.manifest_preview_open = true
	_begin_scene("previas")
	for key in ["lacerante", "prismatica", "eletrica"]:
		game.selected_manifestation = game._manifestation_index_for_key(key, 0)
		for kind in ["skill", "ultimate"]:
			game.manifest_preview_kind = kind
			game.manifest_preview_time = 0.0
			await _record(1.4)
	game.manifest_preview_open = false


# ------------------------------------------------------------ moldura
var walk_dir := Vector2.ZERO


func _capture_frame() -> void:
	_fresh_run(6)
	_begin_scene("moldura")
	game.player_pos = Vector2(560.0, game.WORLD_SIZE.y * 0.5)
	game.camera_follow_initialized = false
	walk_dir = Vector2.LEFT
	await _record(2.6, _frame_walk)
	walk_dir = Vector2.ZERO
	await _record(0.8, _frame_walk)
	walk_dir = Vector2.RIGHT
	await _record(1.2, _frame_walk)
	_fresh_run(2)
	game.player_pos = Vector2(game.WORLD_SIZE.x * 0.5, 520.0)
	game.camera_follow_initialized = false
	walk_dir = Vector2.UP
	await _record(2.4, _frame_walk)
	walk_dir = Vector2.ZERO
	await _record(0.8, _frame_walk)


func _frame_walk(_i: int) -> void:
	game.player_hp = game.player_hp_max
	if walk_dir != Vector2.ZERO:
		game.last_facing = walk_dir
		game.player_pos = (game.player_pos + walk_dir * 230.0 * DT).clamp(Vector2.ZERO, game.WORLD_SIZE)
