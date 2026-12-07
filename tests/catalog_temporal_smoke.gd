extends SceneTree

var game: Node
var dummy_texture: Texture2D


func _fail(message: String) -> void:
	push_error("CATALOG_TEMPORAL_FAIL " + message)
	if game != null:
		game.textures.clear()
		game.audio_streams.clear()
		game.free()
	quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_fail(message)


func _initialize() -> void:
	game = load("res://scripts/main.gd").new()
	root.add_child(game)
	var image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 1.0, 0.82, 1.0))
	dummy_texture = ImageTexture.create_from_image(image)
	_seed_catalog_textures()
	call_deferred("_run")


func _seed_catalog_textures() -> void:
	for tab_index in range(game.CATALOG_TABS.size()):
		game._catalog_reset_tab(tab_index)
		for item in game._catalog_items():
			if item.has("key"):
				game.textures["manifestation_" + String(item["key"])] = dummy_texture
				game.textures["aura_" + String(item["key"])] = dummy_texture
			if item.has("texture"):
				game.textures[String(item["texture"])] = dummy_texture
			if String(item.get("kind", "")) == "card":
				game.textures["card_" + String(item["name"])] = dummy_texture
	game._catalog_reset_tab(0)


## 04/12: o leitor nao mostra o trecho do livro, a projecao de compra nem
## "copia" (o termo do jogo e "acumulo"); Espectros explicam as 4 partes.
func _check_reader_pages() -> void:
	var reader := preload("res://scripts/catalog/catalog_interface.gd")
	for aura in game.AURAS:
		game.unlocked_spectrum_ids[String(aura.get("key", ""))] = true
	for card in game.CARDS:
		game.unlocked_card_ids[game._card_id(card)] = true
	for tab_index in range(game.CATALOG_TABS.size()):
		game._catalog_reset_tab(tab_index)
		for item in game._catalog_items():
			var text: String = reader.reader_text(game, item)
			var label := String(item.get("name", ""))
			_check(not text.contains("DO LIVRO") and not text.contains("FRAGMENTO RECUPERADO"), "book_quote_in_reader_%s" % label)
			_check(not text.contains("Sem comprar") and not text.contains("Apos comprar"), "purchase_projection_in_reader_%s" % label)
			if game._catalog_item_kind(item) == "card":
				_check(not text.to_lower().contains("cópia") and not text.to_lower().contains("por copia"), "copy_wording_in_reader_%s" % label)
			if game._catalog_item_kind(item) == "spectrum":
				for tag in ["GATILHO", "EFEITO", "CUSTO", "ASCENSÃO"]:
					_check(text.contains(tag), "spectrum_without_%s_%s" % [tag, label])
	game._catalog_reset_tab(4)
	for item in game._catalog_items():
		if String(item.get("name", "")) == "Sanguinaria":
			_check(reader.reader_text(game, item).contains("Fúria por 10 s"), "sanguinaria_hunt_rule_missing")


func _run() -> void:
	var viewport := Vector2(1280, 720)
	_check(game.CATALOG_TABS.size() == 6, "unexpected_tab_count")
	_check(not game.CATALOG_TABS.has("Fracoes") and game._catalog_tab_label(3) == "DIMENSÕES", "arquivos_tab_still_present")
	for raw_phase in game._catalog_public_entries_for_tab(3):
		var phase: Dictionary = raw_phase
		var expected: String = game.DimensionNames.name_for(int(phase.get("phase_index", 0)))
		_check(String(phase.get("name", "")) == expected, "phase_not_named_as_dimension_%s" % String(phase.get("name", "")))
	for tab_index in range(game.CATALOG_TABS.size()):
		game._catalog_reset_tab(tab_index)
		var items: Array = game._catalog_items()
		_check(not items.is_empty(), "empty_tab_%d" % tab_index)
		_check(game.catalog_selected == 0, "selected_not_reset_%d" % tab_index)
		_check(game.catalog_scroll_index == 0, "scroll_not_reset_%d" % tab_index)
		for item in items:
			_check(String(item.get("name", "")) != "", "item_without_name_%d" % tab_index)
			_check(String(game._catalog_short_text(item)) != "", "item_without_summary_%s" % String(item.get("name", "")))
			_check(String(game._catalog_detail_description(item)) != "", "item_without_description_%s" % String(item.get("name", "")))
			_check(String(game._catalog_detail_lore(item)) != "", "item_without_lore_%s" % String(item.get("name", "")))
			_check(String(game._catalog_detail_mechanics(item)) != "", "item_without_mechanics_%s" % String(item.get("name", "")))
			_check(game._catalog_item_texture(item) != null, "item_without_texture_%s" % String(item.get("name", "")))
			if String(item.get("kind", "")) == "phase":
				_check(int(item.get("phase_index", 0)) > 0, "phase_without_index_%s" % String(item.get("name", "")))
		if items.size() > game._catalog_visible_count(viewport):
			game.catalog_selected = items.size() - 1
			game._catalog_ensure_selected_visible(viewport)
			_check(float(game.catalog_scroll_px) > 0.0, "scroll_did_not_advance_%d" % tab_index)
			game._catalog_page_relative(-1, viewport)
			_check(game.catalog_selected < items.size() - 1, "page_back_did_not_move_%d" % tab_index)
	game._catalog_reset_tab(1)
	game.catalog_selected = 3
	game.catalog_detail_open = true
	var detail_panel: Rect2 = game._catalog_detail_panel_rect(viewport)
	game._handle_catalog_touch(detail_panel.get_center(), viewport)
	_check(game.catalog_detail_open, "detail_inner_touch_closed")
	game._handle_catalog_touch(Vector2(viewport.x - 18.0, viewport.y * 0.5), viewport)
	_check(not game.catalog_detail_open, "detail_outside_touch_did_not_close")
	game.catalog_detail_open = true
	game._handle_catalog_touch(game._catalog_detail_back_rect(viewport).get_center(), viewport)
	_check(not game.catalog_detail_open, "detail_back_button_did_not_close")
	_check_reader_pages()
	print("CATALOG_TEMPORAL_SMOKE_OK tabs=%d enemies=%d cards=%d phases=true reader_clean=true" % [game.CATALOG_TABS.size(), game._catalog_enemy_items().size(), game.CARDS.size()])
	game.textures.clear()
	game.audio_streams.clear()
	game.free()
	game = null
	for _i in range(4):
		await process_frame
	quit(0)
