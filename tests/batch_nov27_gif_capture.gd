extends SceneTree

## Quadros dos visuais do lote 27/11 (montar o GIF com PIL depois):
## - loja: marcador forte na vaga pre-selecionada + etiqueta NOVO;
## - em jogo: aviso de desbloqueio so com o icone pequeno;
## - fim da partida: faixa "DESBLOQUEADO NESTA PARTIDA".
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/batch_nov27_gif_capture.gd
## Saida: .agent_logs/gifs/nov27/<cena>/f####.png

const UserFileGuard = preload("res://tests/support/user_file_guard.gd")
const ItemShowcase = preload("res://scripts/presentation/item_showcase.gd")
const OUT := "res://.agent_logs/gifs/nov27/"
const DT := 1.0 / 20.0
var game: Node
var frame := 0
var scene_dir := ""
var guards: Array = []


func _initialize() -> void:
	for path in ["user://hud_config.save", "user://interrupted_run.save", "user://merchant_npc.cfg", "user://story_progress.cfg", "user://quantum_chips.cfg", "user://card_unlocks.save", "user://unlock_news.cfg", "user://player_progress_cache.json"]:
		guards.append(UserFileGuard.new(path))
	root.size = Vector2i(1280, 720)
	game = load("res://scenes/Main.tscn").instantiate()
	game.orientation_poll_timer = 9999.0
	root.add_child(game)
	call_deferred("_run")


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


func _record(seconds: float, step: Callable = Callable()) -> void:
	for i in range(int(seconds / DT)):
		if step.is_valid():
			step.call(i)
		game._process(DT)
		await _shot()


func _fresh_run() -> void:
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


func _art_cards(count: int) -> Array:
	var out: Array = []
	for card in game.CARDS:
		if ItemShowcase.texture(card) != null and not game._is_rare_card(card):
			out.append(Dictionary(card).duplicate(true))
		if out.size() >= count:
			break
	return out


func _run() -> void:
	await process_frame
	game.startup_thanks_done = true
	game.vol_master = 0.0
	game.unlock_feed.save_path = "user://unlock_news_capture.cfg"
	await _capture_shop()
	await _capture_toast()
	await _capture_summary()
	game.mode = "menu"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://unlock_news_capture.cfg"))
	for guard in guards:
		guard.restore()
	print("NOV27_GIF_CAPTURE_DONE")
	quit(0)


func _capture_shop() -> void:
	_begin_scene("shop")
	_fresh_run()
	game.score = 9000
	game._open_shop(false)
	var cards: Array = _art_cards(3)
	game.shop_cards = cards
	game.shop_selected = 0
	# O item da direita acabou de ser desbloqueado: primeira vez na loja.
	game.unlock_feed.begin_shop_visit()
	game.unlock_feed.mark_card_new(RTUnlockFeed._id_of(cards[2]))
	game.shop_presentation.update(4.0)
	await _record(1.4)
	game.shop_controller.set_selection(1)
	await _record(1.4)
	game.shop_controller.set_selection(2)
	await _record(1.6)
	game.shop_controller.set_selection(0)
	await _record(1.0)
	game.shop_controller.finish()
	print("SHOP frames=", frame)


func _capture_toast() -> void:
	_begin_scene("toast")
	_fresh_run()
	await _record(0.6)
	var cards: Array = _art_cards(5)
	game._queue_unlock_card_notification(cards[3], "Teste de captura")
	await _record(1.6)
	game._queue_unlock_card_notification(cards[4], "Teste de captura")
	await _record(4.0, func(i: int) -> void: game.player_pos += Vector2(60.0, 0.0) * DT)
	print("TOAST frames=", frame)


func _capture_summary() -> void:
	_begin_scene("summary")
	_fresh_run()
	var cards: Array = _art_cards(6)
	for i in range(4):
		var card: Dictionary = cards[i]
		game.unlock_feed.record("ITEM DESBLOQUEADO", CardCatalogDefinitions.display_name(card).to_upper(), RTUnlockFeed.item_icon(game, card), Color(0.12, 0.82, 1.0))
	game.time_alive = 612.0
	game.enemies_killed = 438
	game.mode = "game_over"
	await _record(2.0)
	print("SUMMARY frames=", frame)
