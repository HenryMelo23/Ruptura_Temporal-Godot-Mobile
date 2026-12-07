extends SceneTree

## Quadros dos GIFs do lote 04/12 (montar com PIL).
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/batch_dec04_gif_capture.gd [-- only=bubbles,tide,chest size=960x540 tag=_960]
## Saida: .agent_logs/gifs/batch_dec04/<cena><tag>/f####.png
## Roda na sandbox de user:// (UserDataSandbox liga sozinho com tests/).

const OUT := "res://.agent_logs/gifs/batch_dec04/"
const DT := 1.0 / 15.0
var game: Node
var frame := 0
var scene_dir := ""
var tag := ""


func _initialize() -> void:
	OS.low_processor_usage_mode = false
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game = load("res://scenes/Main.tscn").instantiate()
	game.orientation_poll_timer = 9999.0
	root.add_child(game)
	call_deferred("_run")


func _args() -> Dictionary:
	var out := {}
	for arg in OS.get_cmdline_user_args():
		var parts := String(arg).split("=", true, 1)
		if parts.size() == 2:
			out[parts[0]] = parts[1]
	return out


func _run() -> void:
	await process_frame
	game.startup_thanks_done = true
	var args := _args()
	# O jogo abre em tela cheia no _ready; a captura precisa do tamanho pedido.
	var view := Vector2i(1280, 720)
	var wanted := String(args.get("size", "1280x720")).split("x")
	if wanted.size() == 2:
		view = Vector2i(int(wanted[0]), int(wanted[1]))
	for i in range(3):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
		DisplayServer.window_set_size(view)
		root.size = view
		await process_frame
	tag = String(args.get("tag", ""))
	var only: Array = String(args.get("only", "bubbles,tide,chest")).split(",")
	if only.has("bubbles"):
		await _capture_bubbles()
	if only.has("tide"):
		await _capture_tide()
	if only.has("chest"):
		await _capture_chest()
	print("BATCH_DEC04_GIF_CAPTURE_DONE")
	quit(0)


func _begin_scene(name: String) -> void:
	scene_dir = OUT + name + tag + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(scene_dir))
	for f in DirAccess.get_files_at(scene_dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(scene_dir + f))
	frame = 0


func _shot() -> void:
	game.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	frame += 1
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(scene_dir + "f%04d.png" % frame))


func _fresh(phase: int) -> void:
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
	game.arauto_spawned = true
	game.player_hp_max = 5000.0
	game.player_hp = 5000.0
	game.event_alert_timer = 0.0
	game.phase_started_at = game.time_alive


func _fresh_boss1() -> void:
	_fresh(1)
	game.boss_ready = true
	game.experimental_boss_altar_authorized = true
	game.experimental_boss_altar_used = true
	game.boss_call_timer = -1.0
	game._start_boss_call_local()
	game.boss_call_timer = 0.0
	game._update_boss_call(0.016)
	for i in range(300):
		if game.boss_entry_timer <= 0.0 and game.boss_body_physics.solid(game):
			break
		game.player_hp = game.player_hp_max
		game._process(0.05)
	game.enemies.clear()


func _record(seconds: float, walk: Callable, hold: Callable = Callable()) -> void:
	for i in range(int(seconds / DT)):
		game.player_hp = game.player_hp_max
		game.spawn_timer = 9999.0
		if hold.is_valid():
			hold.call(i)
		var dir: Vector2 = walk.call(i)
		if dir.length() > 0.01 and game.mode == "game":
			game.last_facing = dir.normalized()
			game.player_pos = game._clamp_player_world(game.player_pos + dir.normalized() * float(game.player_speed) * DT)
		game._process(DT)
		await _shot()


func _hold_boss1(_i: int) -> void:
	game.boss_attack_timer = 999.0
	game.boss1_rewind_cooldown = 999.0
	game.boss1_whirlpool_cooldown = 999.0


## Boss 1 para o tempo (absorcao) e devolve as bolhas, agora 1,5x mais rapidas
## e sem sumir em 2,7 s: atravessam a tela inteira.
func _capture_bubbles() -> void:
	_begin_scene("bubbles")
	_fresh_boss1()
	var anchor: Vector2 = game.boss_pos
	game.player_pos = game._clamp_player_world(anchor + Vector2(-300, 60))
	game.enemy_bullets.clear()
	game.boss1_absorb_cooldown = 0.0
	game._start_boss1_absorb()
	game.boss1_absorb_timer = 1.4
	var hold := func(i: int) -> void:
		_hold_boss1(i)
		game.boss1_absorb_cooldown = maxf(game.boss1_absorb_cooldown, 0.0)
		game.boss_pos = anchor
	await _record(5.6, func(i): return Vector2(0, -1) if (i / 14) % 2 == 0 else Vector2(0, 1), hold)


## Mare Cosmica do DNA: ela anda para os lados e para baixo; a mare fica no
## chao do mundo (o chao e a mare andam juntos na tela) e mais opaca.
func _capture_tide() -> void:
	_begin_scene("tide")
	_fresh(1)
	var dna: RTBossDnaController = game._merchant_dimension().dna
	dna.owned["mare_cosmica"] = 1
	dna.slow_all_timer = 60.0
	game.player_pos = game.WORLD_SIZE * 0.5
	var hold := func(_i: int) -> void:
		dna.slow_all_timer = 60.0
		game.enemies.clear()
	var path := func(i: int) -> Vector2:
		var leg: int = (i / 22) % 4
		return [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP][leg]
	await _record(5.8, path, hold)


## Bau raro: chega no Mercador, proposta, roleta desacelerando, carta grande
## esperando o PEGAR, toque e volta para a oficina.
func _capture_chest() -> void:
	_begin_scene("chest")
	_fresh(1)
	game._merchant_npc().seen["intro"] = true
	var dim: RTMerchantDimension = game._merchant_dimension()
	var chest: RTMerchantRareChest = dim.chest
	chest.reset_run()
	if chest.rare_pool().is_empty():
		for card in game.CARDS:
			if game._is_rare_card(card):
				game.unlocked_card_ids[game._card_id(card)] = true
	dim.enter()
	game.mode = "game"
	game.dimension_route_completed_count = 4
	game.score = chest.price() + 1800
	dim.talked_this_visit = true
	dim.counter_armed = true
	game.player_pos = RTMerchantDimension.MERCHANT_POS + Vector2(150, 150)
	for i in range(40):
		game._process(DT)
		if not game._rift_transition().busy_in_dimension():
			break
	var to_merchant := func(_i: int) -> Vector2:
		var d: Vector2 = RTMerchantDimension.MERCHANT_POS - game.player_pos
		return d if d.length() > 20.0 else Vector2.ZERO
	await _record(1.8, to_merchant)
	var talk: RTDialogueController = game._dialogue()
	# Le a proposta (as falas aparecem e avancam).
	var guard := 0
	while talk.busy() and not talk.awaiting_choice() and guard < 6:
		guard += 1
		await _record(0.8, func(_i): return Vector2.ZERO)
		talk.revealed = 99999.0
		if not talk.awaiting_choice():
			talk.grace = 0.0
			talk.advance_input()
	talk.grace = 0.0
	talk.revealed = 99999.0
	await _record(1.0, func(_i): return Vector2.ZERO)
	talk.choose(0)
	await _record(RTMerchantRareChest.SPIN_TIME + 2.0, func(_i): return Vector2.ZERO)
	var press := InputEventScreenTouch.new()
	press.pressed = true
	press.position = chest.take_rect.get_center()
	chest.handle_input(press)
	await _record(1.4, func(_i): return Vector2.ZERO)
