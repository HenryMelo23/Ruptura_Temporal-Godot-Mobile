extends SceneTree

## Quadros da tela de upgrade de espectro animada (montar o GIF com PIL):
## morte -> entrada em sequencia -> nucleos subindo -> evolucao com VFX.
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/specter_upgrade_gif_capture.gd
## Saida: .agent_logs/gifs/specter_upgrade/f####.png
## Nao chama _process nem _confirm_specter_upgrade: nada de save/sync real;
## a evolucao e simulada so em memoria.

const OUT := "res://.agent_logs/gifs/specter_upgrade/"
const DT := 1.0 / 20.0
var game: Node
var frame := 0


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
	game.startup_thanks_done = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	game.forced_initial_phase = 1
	game.run_tutorial_enabled = false
	game.is_multiplayer = false
	game.selected_aura = 0
	game.unlocked_spectrum_ids["racional"] = true
	game._start_game()
	if game._tutorial_active():
		game._finish_tutorial(false)
	game.set_process(false)
	game.tutorial_state = game.TUTORIAL_STATE_NONE
	game.player_start_down_fall_timer = 0.0
	game.player_start_down_landing_timer = 0.0
	game.mode = "game"
	game.enemies.clear()
	game.spawn_timer = 9999.0
	game.specter_levels["racional"] = 2
	var cost: int = int(game.AuraSystem.run_upgrade_cost(3))
	game.persistent_spectral_coins = cost + 4
	game.spectral_coins = cost + 4
	game.spectral_coins_collected = 9
	for i in range(4):
		await _shot()

	# Morte em camera lenta (sem _process, para nao fechar o relatorio da run).
	game._begin_death_screen_delay("Derrota", true)
	var slow: float = float(game.DEATH_SCREEN_SLOW_TIME)
	for i in range(16):
		game.death_screen_delay_timer = slow * (1.0 - float(i + 1) / 16.0) + 0.001
		await _shot()
	game.death_screen_delay_timer = 0.0
	load("res://scripts/presentation/death_camera.gd").clear(game)

	# Entrada animada + contagem dos nucleos.
	game._open_specter_upgrade("game_over", true)
	var fx: RefCounted = game.specter_upgrade_fx
	for i in range(44):
		fx.update(game, DT)
		await _shot()

	# Evolucao simulada em memoria: nivel 2 -> 3 e saldo debitado.
	game.spectral_coins -= cost
	game.specter_levels["racional"] = 3
	game.specter_upgrade_message = "RACIONAL // NIVEL 3 DESBLOQUEADO"
	for i in range(34):
		fx.update(game, DT)
		await _shot()
	for i in range(8):
		fx.update(game, DT)
		await _shot()
	print("SPECTER_UPGRADE_GIF_FRAMES ", frame)
	quit(0)
