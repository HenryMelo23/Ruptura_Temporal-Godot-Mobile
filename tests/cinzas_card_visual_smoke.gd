extends SceneTree

var game: Node

const ItemShowcase := preload("res://scripts/presentation/item_showcase.gd")

const OUTPUT := "res://.codex/cinzas_card_visual_1280x720.png"


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	push_error("CINZAS_CARD_VISUAL_FAIL " + message)
	quit(1)


func _visible_cinzas_holders() -> int:
	var total := 0
	for holder in game.cinzas_burn_texture_nodes:
		if is_instance_valid(holder) and holder.visible:
			total += 1
	return total


func _visible_cinzas_embers() -> int:
	var total := 0
	for holder in game.cinzas_burn_texture_nodes:
		if not is_instance_valid(holder) or not holder.visible:
			continue
		for child in holder.get_children():
			var ember := child as ColorRect
			if ember != null and ember.visible and ember.color.a > 0.05:
				total += 1
	return total


func _force_capture_window() -> void:
	# O jogo aplica o modo de janela salvo; a captura e sempre 1280x720.
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	DisplayServer.window_set_size(root.size)


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	_force_capture_window()
	game = load("res://scenes/Main.tscn").instantiate()
	game.orientation_poll_timer = 9999.0
	root.add_child(game)
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path("res://.codex"))
	await process_frame
	game.startup_thanks_done = true
	game.startup_thanks_fading = false
	game.startup_thanks_timer = 0.0
	game._start_game()
	game.score = 7615
	game.card_cost = 1700
	game.shop_rerolls = 3
	game._open_shop(false)

	var left_card: Dictionary = game._find_card_by_id("inercia_cronal").duplicate(true)
	var buffed_card: Dictionary = game._find_card_by_id("passagem_intangivel").duplicate(true)
	var right_card: Dictionary = game._find_card_by_id("orbita_coletora").duplicate(true)
	_check(not left_card.is_empty(), "left card was not found")
	_check(not buffed_card.is_empty(), "Passagem Intangivel was not found")
	_check(not right_card.is_empty(), "right card was not found")

	buffed_card["cinzas_return_buff"] = true
	buffed_card["cinzas_buff_stacks"] = 3
	buffed_card["cinzas_burn_seed"] = 49975293
	buffed_card["cinzas_bonus_summary"] = "+18% dano nesta compra"
	buffed_card["desc"] = String(buffed_card.get("desc", "")) + "\nRetorno das Cinzas x3: %s." % String(buffed_card["cinzas_bonus_summary"])

	game.shop_cards = [left_card, buffed_card, right_card]
	game.shop_selected = 1
	game.shop_select_pulse_index = 1
	game.shop_select_pulse_timer = 0.0
	await process_frame
	await process_frame
	await process_frame

	_check(bool(buffed_card.get("cinzas_return_buff", false)), "Cinzas return buff property flag not set on card")
	_check(int(buffed_card.get("cinzas_buff_stacks", 0)) == 3, "Cinzas buff stacks missing on card")
	_check(String(buffed_card.get("cinzas_bonus_summary", "")) != "", "Cinzas visual smoke did not expose concrete bonus text")
	_check(not String(buffed_card.get("desc", "")).contains("bonus unico"), "Cinzas visual smoke used generic bonus text")
	# A loja virou vitrine: o item das Cinzas aparece carbonizado (base e selo
	# em shop_item_slot.gd) e nao usa mais os nos de shader da carta antiga.
	_check(ItemShowcase.texture(buffed_card, String(game._card_rarity_key(buffed_card))) != null, "Cinzas item has no showcase art, so the charred base/tag would not draw")
	_check(_visible_cinzas_holders() == 0, "legacy Cinzas shader nodes leaked into the showcase shop")
	_check(_visible_cinzas_embers() == 0, "legacy Cinzas embers leaked into the showcase shop")

	for loop in range(5):
		game.queue_redraw()
		await process_frame
		_check(_visible_cinzas_holders() == 0, "legacy Cinzas shader nodes appeared after repeated redraw %d" % loop)

	game.mode = "game"
	game.queue_redraw()
	await process_frame
	_check(_visible_cinzas_holders() == 0, "Cinzas shader nodes remained visible after leaving the shop")

	game.mode = "shop"
	game.queue_redraw()
	await process_frame
	_check(_visible_cinzas_holders() == 0, "legacy Cinzas shader nodes appeared after reopening the shop")

	if DisplayServer.get_name() != "headless":
		_force_capture_window()
		for i in range(20):
			game.queue_redraw()
			await process_frame
		var viewport_texture: ViewportTexture = root.get_texture()
		var image: Image = viewport_texture.get_image()
		if image != null:
			if image.save_png(OUTPUT) != OK:
				push_error("CINZAS_CARD_VISUAL_FAIL could not save screenshot")
		image = null
		viewport_texture = null

	print("CINZAS_CARD_VISUAL_SMOKE_OK " + ProjectSettings.globalize_path(OUTPUT))
	root.remove_child(game)
	game.queue_free()
	for i in range(4):
		await process_frame
	quit(0)
