extends SceneTree

## Quadros dos GIFs da sombra com blur (2026-12-02): troncos/tocos da fase 7 com o
## recorte preciso e pilastras da Cripta (fase 9). Montar com PIL depois.
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/map_prop_shadow_gif_capture.gd [-- only=f7,f9 --low]
## Saida: .agent_logs/gifs/prop_shadows/<cena>/f####.png

var OUT := "res://.agent_logs/gifs/prop_shadows%s/" % ("_flat" if "--flat-props" in OS.get_cmdline_user_args() else "")
const DT := 1.0 / 15.0
var game: Node
var frame := 0
var scene_dir := ""


func _initialize() -> void:
	# user:// vai para a sandbox de testes; a pasta real de saves nao e escrita.
	preload("res://scripts/systems/save/user_data_sandbox.gd").activate_if_requested()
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
	for old in DirAccess.get_files_at(scene_dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(scene_dir + old))
	frame = 0


func _shot() -> void:
	if "--flat-props" in OS.get_cmdline_user_args():
		var layer := game.get_node_or_null("MapPropLayer") as CanvasItem
		if layer != null:
			layer.modulate.a = 0.0
	game.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	frame += 1
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(scene_dir + "f%04d.png" % frame))


func _record(seconds: float, path: Array[Vector2], look: Vector2 = Vector2.INF) -> void:
	var steps := int(seconds / DT)
	for i in range(steps):
		game.player_hp = game.player_hp_max
		game.spawn_timer = 9999.0
		game.enemies.clear()
		game.enemy_bullets.clear()
		var t := float(i) / float(maxi(steps - 1, 1)) * float(path.size() - 1)
		var k := mini(int(t), path.size() - 2)
		var target: Vector2 = path[k].lerp(path[k + 1], t - float(k))
		var dir: Vector2 = target - Vector2(game.player_pos)
		if dir.length() > 0.5:
			game.last_facing = dir.normalized()
		game.player_pos = target
		if look != Vector2.INF:
			game.last_facing = (look - target).normalized()
		game._process(DT)
		await _shot()


func _fresh_run(phase: int) -> void:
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
	game.spawn_timer = 9999.0
	game.arauto_spawned = true
	game.player_hp_max = 5000.0
	game.player_hp = 5000.0
	game.event_alert_timer = 0.0
	game.gfx_low_resource = "--low" in OS.get_cmdline_user_args()
	if phase != int(game.current_phase):
		game._advance_to_phase(phase)
		game.mode = "game"


func _run() -> void:
	await process_frame
	game.startup_thanks_done = true
	game.qa_data_unlocked = true
	game.vol_master = 0.0
	var only: Array = []
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("only="):
			only = String(arg).trim_prefix("only=").split(",")
	for scene in ["f7", "f9", "f9_dark"]:
		if only.is_empty() or only.has(scene):
			await call("_capture_" + scene)
	print("PROP_SHADOW_GIF_CAPTURE_DONE")
	quit(0)


func _cell_with_tile(tile: int) -> Vector2i:
	var ctrl = game.experimental_phase_controller
	for y in range(1, 6):
		for x in range(1, 9):
			if ctrl.tile_at_cell(Vector2i(x, y)) == tile:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## Fase 7: Geovana passa rente a um tronco (T3) e depois a um toco (T8).
func _capture_f7() -> void:
	_fresh_run(7)
	var size: float = game.experimental_phase_controller.CHUNK_SIZE
	for tile in [3, 11, 13, 8]:
		var cell := _cell_with_tile(tile)
		if cell.x < 0:
			push_error("PROP_SHADOW_CAPTURE tile %d nao achado" % tile)
			continue
		_begin_scene("f7_t%d" % tile)
		var origin := Vector2(cell) * size
		var path: Array[Vector2] = []
		if tile != 8:
			# Troncos refeitos (atlas 2026-12-02): inteiros no meio da celula.
			path = [origin + Vector2(40, 320), origin + Vector2(190, 315), origin + Vector2(340, 250)]
		else:
			path = [origin + Vector2(-20, 300), origin + Vector2(130, 330), origin + Vector2(260, 250)]
		game.player_pos = path[0]
		game.camera_follow_initialized = false
		for i in range(4):
			game._process(DT)
		await _record(3.2, path)


## Fase 9: lamparina acesa perto de uma pilastra isolada; Geovana contorna a
## pilastra do lado oposto a luz, olhando para ela (a sombra cai na direcao dela).
func _capture_f9() -> void:
	_fresh_run(9)
	var c: RTCriptaController = game.cripta_controller
	var best_lamp: Dictionary = c.lamps[0]
	var best_pillar: Dictionary = c.pillars[0]
	var best_score := INF
	for pl in c.pillars:
		var pp: Vector2 = pl["pos"]
		var world := Vector2(game.WORLD_SIZE)
		var crowded := pp.x < 700.0 or pp.y < 450.0 or pp.x > world.x - 700.0 or pp.y > world.y - 450.0
		for other in c.pillars:
			if other != pl and Vector2(other["pos"]).distance_to(pp) < 300.0:
				crowded = true
		if crowded:
			continue
		for lamp in c.lamps:
			var d: float = Vector2(lamp["pos"]).distance_to(pp)
			# Luz de lado: a sombra deita no chao visivel, nao atras da pilastra.
			if absf(pp.x - Vector2(lamp["pos"]).x) < d * 0.7:
				continue
			if d > 90.0 and d < 300.0 and absf(d - 170.0) < best_score:
				best_score = absf(d - 170.0)
				best_lamp = lamp
				best_pillar = pl
	_begin_scene("f9")
	var pp: Vector2 = best_pillar["pos"]
	var away: Vector2 = (pp - Vector2(best_lamp["pos"])).normalized()
	var path: Array[Vector2] = []
	for k in range(4):
		path.append(pp + away.rotated(lerpf(-0.9, 0.9, float(k) / 3.0)) * 210.0)
	game.player_pos = path[0]
	game.camera_follow_initialized = false
	for i in range(4):
		c._light(best_lamp, 30.0)
		game._process(DT)
	print("PROP_SHADOW_F9 pillar=%s lamp=%s" % [str(pp), str(best_lamp["pos"])])
	await _record(4.0, path, pp)


## Fase 9 sem lamparina perto: so a luz do olhar dela. Geovana passa por baixo da
## pilastra olhando para cima (a sombra vai para tras, sem cobrir a pilastra).
func _capture_f9_dark() -> void:
	_fresh_run(9)
	var c: RTCriptaController = game.cripta_controller
	var world := Vector2(game.WORLD_SIZE)
	var best: Dictionary = c.pillars[0]
	var best_far := -1.0
	for pl in c.pillars:
		var pp: Vector2 = pl["pos"]
		if pp.x < 700.0 or pp.y < 600.0 or pp.x > world.x - 700.0 or pp.y > world.y - 450.0:
			continue
		var crowded := false
		for other in c.pillars:
			if other != pl and Vector2(other["pos"]).distance_to(pp) < 320.0:
				crowded = true
		if crowded:
			continue
		var far := INF
		for lamp in c.lamps:
			far = minf(far, Vector2(lamp["pos"]).distance_to(pp))
		if far > best_far:
			best_far = far
			best = pl
	for lamp in c.lamps:
		lamp["on"] = false
	_begin_scene("f9_dark")
	var pp: Vector2 = best["pos"]
	var path: Array[Vector2] = [pp + Vector2(-190, 110), pp + Vector2(-60, 150), pp + Vector2(70, 150), pp + Vector2(200, 100)]
	game.player_pos = path[0]
	game.camera_follow_initialized = false
	for i in range(4):
		game._process(DT)
	print("PROP_SHADOW_F9_DARK pillar=%s lamp_far=%d" % [str(pp), int(best_far)])
	await _record(4.0, path, pp)
