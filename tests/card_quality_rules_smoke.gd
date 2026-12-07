extends SceneTree

var game: Node


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	push_error("CARD_QUALITY_RULES_FAIL " + message)
	quit(1)


func _initialize() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _has_rare(cards: Array) -> bool:
	for card in cards:
		if game._is_rare_card(card):
			return true
	return false


func _run() -> void:
	await process_frame
	game._start_game()
	game.cards_bought.clear()
	game.common_card_stat_cache = game._common_card_stat_defaults()
	game._recalculate_common_card_stat_bonuses()

	_check(not game._rare_cards_unlocked(), "rare cards unlocked without Sorte")
	_check(is_equal_approx(game._chance_carta_rara(), 0.0), "rare chance was not zero without Sorte")
	_check(not _has_rare(game._available_card_drop_pool()), "drop pool contained rare cards without Sorte")
	for i in range(18):
		var rolled: Array = game._roll_shop_cards()
		_check(not _has_rare(rolled), "shop rolled a rare card without Sorte")

	var sorte: Dictionary = game._find_card_by_id("Sorte")
	_check(not sorte.is_empty(), "Sorte card was not found by id")
	game.cards_bought["Sorte"] = 1
	game._recalculate_common_card_stat_bonuses()
	_check(game._rare_cards_unlocked(), "rare cards did not unlock after buying Sorte")
	_check(game._chance_carta_rara() > 0.0, "rare chance did not become positive after Sorte")
	_check(_has_rare(game._available_card_drop_pool()), "drop pool did not include rares after Sorte")

	var fratura: Dictionary = game._find_card_by_id("fratura_cronal")
	_check(not fratura.is_empty(), "new card Fratura Cronal was not found")
	game.cards_bought["fratura_cronal"] = 2
	var report: String = game._cards_report_text()
	_check(report.find("Fratura Cronal x2") >= 0, "webhook report did not include new card id count")
	var projection: Array = game._card_projection_lines(fratura)
	_check(projection.size() == 2 and String(projection[0]).find("Sem comprar agora") >= 0 and String(projection[1]).find("Apos comprar") >= 0, "card projection lines were incomplete")
	# Catalogo mostra so a descricao; a projecao de compra fica na loja (04/12).
	_check(game._catalog_detail_description(fratura) == String(fratura.get("desc", "")), "catalog card detail must show only the item description")
	_check(game._catalog_detail_mechanics(fratura).find(game._card_effect_snapshot(fratura, 1)) < 0, "catalog card detail repeated the effect snapshot")
	var damage_card: Dictionary = game._find_card_by_id("Disparo crescente")
	_check(not damage_card.is_empty(), "damage card was not found")
	game.cards_bought["Disparo crescente"] = 1
	game._recalculate_common_card_stat_bonuses()
	var expected_damage_one: float = game._manifestation_base_damage() * 0.20
	_check(is_equal_approx(float(game.common_card_stat_cache.get("damage_bonus", 0.0)), expected_damage_one), "damage card did not grant 20% damage for one copy")
	var damage_projection: Array = game._card_projection_lines(damage_card)
	_check(String(damage_projection[0]).find("+20.0%") >= 0 and String(damage_projection[1]).find("+44.0%") >= 0, "stacking card projection did not show the real next total")
	game.cards_bought["Disparo crescente"] = 2
	game._recalculate_common_card_stat_bonuses()
	var expected_damage_two: float = game._manifestation_base_damage() * (pow(game.COMMON_DISPARO_DAMAGE_GROWTH, 2.0) - 1.0)
	_check(is_equal_approx(float(game.common_card_stat_cache.get("damage_bonus", 0.0)), expected_damage_two), "damage card did not compound to 44% for two copies")
	
	game.arauto_card_drops.clear()
	game._spawn_random_card_drops(game.player_pos + Vector2(120, 0), 8, 1)
	_check(game.arauto_card_drops.size() > 0, "random card drops did not spawn")
	for drop in game.arauto_card_drops:
		var drop_card: Dictionary = drop.get("card", {})
		_check(not drop_card.is_empty(), "card drop stored an empty card")
		_check(game._card_drop_texture_available(drop_card), "card drop stored a card without a texture")
	game.arauto_card_drops.append({"card": {}, "pos": game.player_pos, "vel": Vector2.ZERO, "life": 10.0, "age": 0.0, "phase": 0.0})
	game._update_arauto_card_drops(0.016)
	for drop in game.arauto_card_drops:
		_check(game._card_drop_texture_available(Dictionary(drop.get("card", {}))), "invalid card drop was not discarded")

	print("CARD_QUALITY_RULES_SMOKE_OK rare_gate=true sorte=true webhook_new_cards=true projections=true card_drops=true")
	quit(0)
