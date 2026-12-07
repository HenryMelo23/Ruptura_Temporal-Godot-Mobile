extends SceneTree
## Quadros para os GIFs dos servicos da oficina (03/12): tabela de
## atributos, cofre, HUD negativo e o Mercador cobrando o calote.
## Precisa de janela:
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/merchant_workshop_services_gif_capture.gd
## Saida: .agent_logs/gifs/frames/<cena>/NNN.png (o GIF e montado com PIL).

const UserFileGuard = preload("res://tests/support/user_file_guard.gd")
const OUT := "res://.agent_logs/gifs/frames/"
const DT := 1.0 / 30.0

var game: Node
var guards: Array = []
var frame_index := 0
var scene_name := ""


func _initialize() -> void:
	for path in ["user://hud_config.save", "user://interrupted_run.save", "user://merchant_npc.cfg", "user://story_progress.cfg", "user://quantum_chips.cfg"]:
		guards.append(UserFileGuard.new(path))
	OS.low_processor_usage_mode = false
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(1280, 720)
	game = load("res://scenes/Main.tscn").instantiate()
	game.orientation_poll_timer = 9999.0
	root.add_child(game)
	call_deferred("_run")


func _begin(name: String) -> void:
	# Cada cena comeca limpa e longe do balcao (o menu dele nao abre).
	game._dialogue().clear()
	game._merchant_dimension().counter_armed = false
	game._merchant_dimension().talked_this_visit = true
	scene_name = name
	frame_index = 0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + name))


func _shot() -> void:
	game.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "%s/%03d.png" % [scene_name, frame_index]))
	frame_index += 1


func _tick(seconds: float) -> void:
	for i in range(maxi(1, int(round(seconds / DT)))):
		game.time_alive += DT
		game.screen_shake_timer = maxf(0.0, float(game.screen_shake_timer) - DT)
		game.damage_flash_timer = maxf(0.0, float(game.damage_flash_timer) - DT)
		game._dialogue().update(DT)
		if game._merchant_dimension().active:
			game._merchant_dimension().update(DT)
		game._update_effects(DT)
		game._update_comfort_camera(DT)


## Grava `seconds` de cena a `fps` quadros por segundo.
func _record(seconds: float, fps: float = 12.0) -> void:
	var step: float = 1.0 / fps
	var count: int = int(round(seconds * fps))
	for i in range(count):
		_tick(step)
		await _shot()


func _reveal() -> void:
	var talk: RTDialogueController = game._dialogue()
	talk.grace = 0.0
	talk.revealed = 99999.0


func _walk_to(target: Vector2, seconds: float, fps: float = 12.0) -> void:
	var from: Vector2 = game.player_pos
	var count: int = int(round(seconds * fps))
	for i in range(count):
		game.player_pos = from.lerp(target, float(i + 1) / float(count))
		_tick(1.0 / fps)
		await _shot()


func _run() -> void:
	await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	game.startup_thanks_done = true
	game._start_game()
	if game._tutorial_active():
		game._finish_tutorial(false)
	game.set_process(false)
	game.mode = "game"
	game.is_multiplayer = false
	game.player_start_down_fall_timer = 0.0
	game.player_start_down_landing_timer = 0.0
	game.enemies.clear()
	var dim: RTMerchantDimension = game._merchant_dimension()
	var npc: RTMerchantNpc = game._merchant_npc()
	npc.seen["intro"] = true
	dim.reset_run()
	game.card_cost = 500
	dim.enter()
	game.player_pos = RTMerchantDimension.PLAYER_ENTRY
	game.camera_follow_initialized = false
	dim.talked_this_visit = true
	_tick(0.2)

	# ---------------------------------------------------- 1. tabela
	_begin("stats_board")
	game.player_crit_chance = 0.3
	game.player_damage = float(game._manifestation_base_damage()) * 2.4
	game.player_lifesteal = 0.06
	game.player_defense = 30.0
	game.cards_bought["Speed Boost"] = 3
	game._recalculate_common_card_stat_bonuses()
	game.player_pos = RTMerchantStatsBoard.POS + Vector2(-190.0, 170.0)
	game.camera_follow_initialized = false
	_tick(0.1)
	await _walk_to(RTMerchantStatsBoard.POS + Vector2(-50.0, 50.0), 1.2)
	await _record(2.6, 6.0)
	dim.stats_board.close()
	game.player_pos = RTMerchantDimension.PLAYER_ENTRY

	# ---------------------------------------------------- 2. cofre
	_begin("safe")
	game.score = 300
	npc.seen.erase(RTMerchantLoan.SEEN_KEY)
	npc.seen[RTMerchantLoan.SEEN_KEY] = true
	game.player_pos = RTMerchantLoan.SAFE_POS + Vector2(-260.0, 60.0)
	game.camera_follow_initialized = false
	_tick(0.1)
	await _walk_to(RTMerchantLoan.SAFE_POS + Vector2(-70.0, 20.0), 1.2)
	_tick(0.1)
	_reveal()
	await _record(1.5, 6.0)
	var labels: Array = game._dialogue().choice_labels()
	var pick := 0
	for i in range(labels.size()):
		if String(labels[i]).begins_with("PEGAR 100"):
			pick = i
	print("SAFE_CHOICES ", labels)
	game._dialogue().choose(pick)
	_reveal()
	await _record(1.2, 6.0)
	game._dialogue().advance_input()
	_reveal()
	await _record(1.0, 6.0)
	game._dialogue().clear()
	game.player_pos = RTMerchantDimension.PLAYER_ENTRY

	# ---------------------------------------------------- 3. HUD negativo
	_begin("hud_negative")
	dim.leave(false)
	game.mode = "game"
	game._rift_transition().phase = RTMerchantRiftTransition.PHASE_NONE
	game.camera_follow_initialized = false
	game.score = 0
	for i in range(30):
		game.score = int(game.score) + 50
		_tick(1.0 / 10.0)
		await _shot()

	# ---------------------------------------------------- 4. calote
	_begin("beat")
	game.score = 400
	game.cards_bought["Defesa"] = 1
	game.cards_bought["Sorte"] = 1
	game._recalculate_common_card_stat_bonuses()
	dim.enter()
	game.player_pos = Vector2(760.0, 720.0)
	game.camera_follow_initialized = false
	dim.talked_this_visit = true
	_tick(0.1)
	await _record(4.6, 15.0)
	_reveal()
	await _record(1.5, 6.0)
	game._dialogue().advance_input()
	_reveal()
	await _record(1.5, 6.0)

	for guard in guards:
		guard.restore()
	print("MERCHANT_WORKSHOP_GIF_FRAMES_OK")
	quit(0)
