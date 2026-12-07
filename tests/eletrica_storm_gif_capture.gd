extends SceneTree

## Quadros da tempestade do Anel de Tesla (03/12) para o GIF (montar com PIL).
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/eletrica_storm_gif_capture.gd
## Saida: .agent_logs/gifs/eletrica_storm/f####.png
## Roteiro: liga o anel no meio de inimigos parados; raios caem em volta; a
## Eletrica corre para pegar alguns raios e o anel cresce a cada um.
## Roda na sandbox de user:// (UserDataSandbox liga sozinho com tests/).

const OUT := "res://.agent_logs/gifs/eletrica_storm/"
const DT := 1.0 / 15.0
var game: Node
var frame := 0
var pins: Array = []


func _initialize() -> void:
	OS.low_processor_usage_mode = false
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(1280, 720)
	game = load("res://scenes/Main.tscn").instantiate()
	game.orientation_poll_timer = 9999.0
	root.add_child(game)
	call_deferred("_run")


func _shot() -> void:
	game.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	frame += 1
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "f%04d.png" % frame))


func _run() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	game.startup_thanks_done = true
	game.vol_master = 0.0
	game.forced_initial_phase = 1
	game.selected_manifestation = 0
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
	game.player_hp_max = 5000.0
	game.player_hp = 5000.0
	game.player_pos = Vector2(1500, 1200)
	for i in range(16):
		var p: Vector2 = game.player_pos + Vector2.from_angle(float(i) * TAU / 16.0) * (180.0 + float(i % 3) * 140.0)
		game._spawn_enemy(game.ENEMY_COMMON, p)
		game.enemies[-1]["hp"] = 60000.0
		game.enemies[-1]["max_hp"] = 60000.0
		pins.append(p)
	game.last_secondary_time = -999.0
	game._use_secondary_skill(game.player_pos)
	for i in range(int(9.0 / DT)):
		_step(i)
		game._process(DT)
		await _shot()
	var sec: Dictionary = game._active_eletrica_secondary()
	print("ELETRICA_STORM_GIF frames=%d stacks=%d" % [frame, int(sec.get("storm_stacks", -1))])
	game.mode = "menu"
	quit(0)


func _step(_i: int) -> void:
	game.player_hp = game.player_hp_max
	game.spawn_timer = 9999.0
	for k in range(mini(pins.size(), game.enemies.size())):
		game.enemies[k]["pos"] = pins[k]
	var sec: Dictionary = game._active_eletrica_secondary()
	if sec.is_empty():
		return
	sec["active_time"] = minf(float(sec.get("active_time", 0.0)), 10.0)
	# Vai buscar o raio marcado mais perto (quer crescer o anel).
	var best: Vector2 = Vector2.INF
	for b in sec.get("storm_bolts", []):
		if float(b["t"]) < 0.9 and Vector2(b["pos"]).distance_to(game.player_pos) < 360.0:
			if best == Vector2.INF or Vector2(b["pos"]).distance_to(game.player_pos) < best.distance_to(game.player_pos):
				best = Vector2(b["pos"])
	if best != Vector2.INF:
		var to: Vector2 = best - game.player_pos
		var step: float = float(game.player_speed) * DT
		game.player_pos = game._clamp_player_world(game.player_pos + (to if to.length() <= step else to.normalized() * step))
