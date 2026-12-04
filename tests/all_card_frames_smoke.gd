extends SceneTree

const ItemShowcase := preload("res://scripts/presentation/item_showcase.gd")

var game: Node


func _initialize() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _fail(message: String) -> void:
	push_error(message)
	print("ALL_CARD_FRAMES_SMOKE_FAIL %s" % message)
	quit(1)


## Cartas viraram itens: card_<nome> precisa ser a sprite do item. Item sem
## sprite cai no marcador neutro da raridade e entra na lista ITEMS_WITHOUT_ART.
func _run() -> void:
	game._start_game()
	var missing: Array = []
	for card in game.CARDS:
		var name := String(card.get("name", ""))
		if card.has("icon") or card.has("frame_2"):
			_fail("card_art_path_left_%s" % name)
		var key := "card_" + name
		var tex: Texture2D = game._get_texture(key)
		if tex == null:
			_fail("missing_item_texture_%s" % name)
		var item_path: String = ItemShowcase.texture_path(card)
		if item_path == "":
			missing.append(name)
		elif tex.resource_path != item_path:
			_fail("card_texture_is_not_item_%s" % name)
	print("ITEMS_WITHOUT_ART %s" % ", ".join(missing))
	print("ALL_CARD_FRAMES_SMOKE_OK cards=%d item_art=%d placeholder=%d" % [game.CARDS.size(), game.CARDS.size() - missing.size(), missing.size()])
	quit(0)
