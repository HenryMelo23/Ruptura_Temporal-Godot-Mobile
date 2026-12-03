extends SceneTree

## Quadros da Pinca Enterrada do Caranguejo (03/12) para o GIF (montar com PIL).
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/boss1_buried_pincer_gif_capture.gd
## Saida: .agent_logs/gifs/boss1_buried_pincer/f####.png
## Roteiro: o caranguejo crava as garras; 1a pinca: a Geovana anda depois da
## trava e esquiva; 2a: fica parada e leva o golpe; 3a: esquiva de novo.
## Roda na sandbox de user:// (UserDataSandbox liga sozinho com tests/).

const OUT := "res://.agent_logs/gifs/boss1_buried_pincer/"
const DT := 1.0 / 15.0
var game: Node
var frame := 0
var dodged := 0
var next_order := 0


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
	game.boss_active = true
	game.boss_dead = false
	game.boss_entry_timer = 0.0
	game.boss_hp_max = 20000.0
	game.boss_hp = 12000.0
	game.boss_pos = Vector2(1500, 1000)
	game.player_pos = Vector2(1500, 1330)
	_hold_boss()
	game._start_boss1_attack_windup("buried_pincer", game.player_pos)
	for i in range(int(8.6 / DT)):
		_step(i)
		game._process(DT)
		await _shot()
	print("BURIED_PINCER_GIF frames=%d dodged=%d" % [frame, dodged])
	game.mode = "menu"
	quit(0)


func _hold_boss() -> void:
	game.boss_attack_timer = 999.0
	game.boss1_absorb_cooldown = 999.0
	game.boss1_rewind_cooldown = 999.0
	game.boss1_whirlpool_cooldown = 999.0
	game.boss_pos = Vector2(1500, 1000)


func _step(_i: int) -> void:
	_hold_boss()
	game.player_hp = game.player_hp_max
	var pincer = game.early_boss_controller.buried_pincer
	var move := Vector2.ZERO
	var locked: Dictionary = {}
	for c in pincer.claws:
		if not c.has("order"):
			c["order"] = next_order
			next_order += 1
		if String(c["state"]) == "follow":
			# Anda devagar de lado enquanto o montinho vem.
			move = Vector2.ZERO if int(c["order"]) == 1 else Vector2(0.45, 0.0).rotated(float(int(c["order"])) * 2.1)
		elif String(c["state"]) == "lock":
			locked = c
	if not locked.is_empty():
		if int(locked["order"]) == 1:
			move = Vector2.ZERO
		else:
			# Esquiva: sai correndo do anel travado.
			var away: Vector2 = game.player_pos - Vector2(locked["pos"])
			move = away.normalized() if away.length() > 1.0 else Vector2.RIGHT
	for c in pincer.claws:
		if String(c["state"]) == "snap" and not c.has("counted"):
			c["counted"] = true
			if not bool(c.get("hit", false)):
				dodged += 1
	game.player_pos = game._clamp_player_world(game.player_pos + move * float(game.player_speed) * DT)
