extends SceneTree

## Quadros do GIF de 2026-12-02 (sem quadrinhos, arte de carta trocada por item):
## - start: a run comeca direto no mapa (nenhuma cena em HQ);
## - drops: itens caidos no mapa com a sprite do item;
## - bolso: o Bolso passando pelos itens comprados.
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/no_comics_items_gif_capture.gd
## Saida: .agent_logs/gifs/no_comics/<cena>/f####.png (montar com PIL depois).

const OUT := "res://.agent_logs/gifs/no_comics/"
const DT := 1.0 / 15.0
const CARD_IDS := ["Speed Boost", "Porcao", "Disparo crescente", "Tempestade", "Roubo de Vida", "Defesa", "Sorte", "Poison"]
var game: Node
var frame := 0
var scene_dir := ""
var modes_seen: Dictionary = {}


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
		modes_seen[String(game.mode)] = true
		await _shot()


func _card(name: String) -> Dictionary:
	for card in game.CARDS:
		if String(card.get("name", "")) == name:
			return card
	return {}


func _run() -> void:
	await process_frame
	game.startup_thanks_done = true
	game.run_tutorial_enabled = false
	game.forced_initial_phase = 1
	game._start_game()
	if game._tutorial_active():
		game._finish_tutorial(false)
	game.set_process(false)
	game.is_multiplayer = false
	_begin_scene("start")
	await _record(4.5)
	print("NO_COMICS_START modes=%s" % ", ".join(modes_seen.keys()))
	_begin_scene("drops")
	game.enemies.clear()
	var picks := ["Speed Boost", "Tempestade", "Poison"]
	for k in range(picks.size()):
		var card: Dictionary = _card(String(picks[k]))
		game._get_texture("card_" + String(card["name"]))
		game.arauto_card_drops.append({"drop_id": "gif_%d" % k, "owner_peer": 0, "card": card.duplicate(true), "pos": game.player_pos + Vector2(-190 + 190 * k, -150), "vel": Vector2.ZERO, "life": 30.0, "age": 0.0, "phase": float(k)})
	await _record(2.0, func(_i: int) -> void: game.player_pos += Vector2(0, -2.0))
	game.arauto_card_drops.clear()
	_begin_scene("bolso")
	for name in CARD_IDS:
		var card: Dictionary = _card(String(name))
		if not card.is_empty():
			game._apply_card(card)
			if name in ["Speed Boost", "Disparo crescente"]:
				game._apply_card(card)
	for card in game.CARDS:
		game._get_texture("card_" + String(card["name"]))
	game._open_deck("paused")
	var owned: int = game._owned_deck_cards_from_counts(game._deck_view_counts()).size()
	await _record(6.0, func(i: int) -> void: game.deck_scroll_pos = clampf(float(i - 8) / 10.0, 0.0, float(owned - 1)), false)
	print("NO_COMICS_GIF_OK owned=%d frames_last=%d" % [owned, frame])
	quit(0)
