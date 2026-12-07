extends SceneTree

## Capturas do leitor do Catalogo (pagina de um Espectro e de um Item), em janela.
## Uso (com tela): godot --path . --script res://tests/catalog_reader_capture.gd -- [prefixo]
## Saida: res://.codex/catalog_reader/<prefixo>_<rotulo>.png e <prefixo>_<rotulo>.txt (texto do leitor).

const UI := preload("res://scripts/catalog/catalog_interface.gd")
const SPECTRUM_TAB := 5
const ITEM_TAB := 6

var game: Node
var prefix := "atual"
var targets := {"espectro_sanguinaria": [SPECTRUM_TAB, "Sanguinaria"], "espectro_avarento": [SPECTRUM_TAB, "Avarento"], "item_tributo": [ITEM_TAB, "tributo_da_dor"], "item_fe": [ITEM_TAB, "fe_emaculada"], "item_tornozeleira": [ITEM_TAB, "tornozeleira_chumbo"]}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("-") and a != "test_sandbox":
			prefix = a
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _shot(label: String, scroll: float) -> void:
	for i in range(4):
		game.queue_redraw()
		await process_frame
	if is_instance_valid(game.catalog_detail_text):
		game.catalog_detail_text.modulate.a = 1.0
		game.catalog_detail_text.get_v_scroll_bar().value = scroll
	for i in range(3):
		game.queue_redraw()
		await process_frame
	var dir := ProjectSettings.globalize_path("res://.codex/catalog_reader")
	DirAccess.make_dir_recursive_absolute(dir)
	root.get_texture().get_image().save_png(dir + "/%s_%s.png" % [prefix, label])


func _select(tab: int, key: String) -> bool:
	game._catalog_reset_tab(tab)
	var items: Array = game._catalog_items()
	for i in range(items.size()):
		var item: Dictionary = items[i]
		if String(item.get("id", "")) == key or String(item.get("name", "")) == key or String(item.get("key", "")) == key:
			game.catalog_selected = i
			return true
	return false


func _run() -> void:
	await process_frame
	game._finish_startup_thanks()
	for aura in game.AURAS:
		game.unlocked_spectrum_ids[String(aura.get("key", ""))] = true
	for card in game.CARDS:
		game.unlocked_card_ids[game._card_id(card)] = true
	game.mode = "catalog"
	for label in targets.keys():
		var spec: Array = targets[label]
		if not _select(int(spec[0]), String(spec[1])):
			push_error("catalog target missing: %s" % spec[1])
			continue
		game.catalog_detail_open = true
		await _shot(label, 0.0)
		await _shot(label + "_fim", 99999.0)
		var dir := ProjectSettings.globalize_path("res://.codex/catalog_reader")
		var f := FileAccess.open(dir + "/%s_%s.txt" % [prefix, label], FileAccess.WRITE)
		f.store_string(UI.reader_text(game, game._catalog_items()[game.catalog_selected]))
		f.close()
		game.catalog_detail_open = false
	print("CATALOG_READER_CAPTURE_OK prefix=%s" % prefix)
	quit(0)
