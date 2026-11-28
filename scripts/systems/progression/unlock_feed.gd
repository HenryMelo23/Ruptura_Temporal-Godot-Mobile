class_name RTUnlockFeed
extends RefCounted

## Desbloqueios vistos pelo jogador (27/11):
## - o aviso em jogo e so o som + o icone pequeno (RTUnlockFeedPresentation);
## - cada desbloqueio da partida fica guardado para o resumo do fim da partida;
## - item desbloqueado ganha a etiqueta "NOVO" na primeira loja em que aparece.
##
## Os ids ainda nao vistos na loja ficam num arquivo local pequeno: e so um
## aviso visual, nao vai para o relay nem para o multiplayer.

const ItemShowcase := preload("res://scripts/presentation/item_showcase.gd")
const SAVE_PATH := "user://unlock_news.cfg"
const SECTION := "unseen_cards"
## Limite do resumo (a tela de fim de partida mostra no maximo isso).
const RUN_LIMIT := 12

## Desbloqueios desta partida: {kind, name, icon, accent}.
var run_unlocks: Array[Dictionary] = []
## Itens desbloqueados que ainda nao apareceram na loja (persistido).
var unseen_card_ids: Dictionary = {}
## Itens que estao aparecendo pela primeira vez na visita atual da loja.
var new_in_shop: Dictionary = {}
var save_path := SAVE_PATH
var _loaded := false


## Icone do aviso: a arte do item (vitrine) quando existe, senao a carta.
static func item_icon(core: Node, card: Dictionary) -> Texture2D:
	var art: Texture2D = ItemShowcase.texture(card)
	return art if art != null else core._card_texture(card)


## Aviso em jogo (27/11): so o som e o icone pequeno; o desbloqueio tambem
## entra no resumo da partida.
func queue_notice(core: Node, title: String, item_name: String, challenge_text: String, icon: Texture2D, accent: Color) -> void:
	var challenge := challenge_text.strip_edges()
	var notices: Array = core.unlock_notifications
	notices.append({
		"title": title,
		"name": item_name,
		"challenge": challenge if challenge != "" else "Desafio concluido",
		"icon": icon,
		"accent": accent,
		"life": core.UNLOCK_NOTIFICATION_LIFETIME,
		"max": core.UNLOCK_NOTIFICATION_LIFETIME,
		"age": 0.0,
	})
	while notices.size() > int(core.UNLOCK_NOTIFICATION_MAX_VISIBLE):
		notices.pop_front()
	record(title, item_name, icon, accent)
	core._play_sfx("unlock_notification", 0.015, 0.72, 1.0)
	core._vibrate(80, 0.18)


func update_notices(core: Node, delta: float) -> void:
	var notices: Array = core.unlock_notifications
	for i in range(notices.size() - 1, -1, -1):
		var notice: Dictionary = notices[i]
		notice["life"] = float(notice.get("life", 0.0)) - delta
		notice["age"] = float(notice.get("age", 0.0)) + delta
		if float(notice["life"]) <= 0.0:
			notices.remove_at(i)


func reset_run() -> void:
	run_unlocks.clear()


func record(kind: String, item_name: String, icon: Texture2D, accent: Color) -> void:
	if run_unlocks.size() >= RUN_LIMIT:
		return
	run_unlocks.append({"kind": kind, "name": item_name, "icon": icon, "accent": accent})


func mark_card_new(card_id: String) -> void:
	if card_id == "":
		return
	_ensure_loaded()
	if unseen_card_ids.has(card_id):
		return
	unseen_card_ids[card_id] = true
	_save()


## Abertura da loja: a etiqueta vale so para a visita em que o item aparece.
func begin_shop_visit() -> void:
	new_in_shop.clear()


## Chamado a cada quadro da loja: item ainda nao visto vira "NOVO" nesta visita
## e deixa de ser novo para as proximas.
func note_shop_cards(cards: Array) -> void:
	_ensure_loaded()
	if unseen_card_ids.is_empty():
		return
	var changed := false
	for card in cards:
		if not card is Dictionary:
			continue
		var card_id := _id_of(card)
		if card_id != "" and unseen_card_ids.has(card_id):
			unseen_card_ids.erase(card_id)
			new_in_shop[card_id] = true
			changed = true
	if changed:
		_save()


func is_new_in_shop(card: Dictionary) -> bool:
	return new_in_shop.has(_id_of(card))


## Mesmo criterio de RuntimeProgressionController.card_id.
static func _id_of(card: Dictionary) -> String:
	return String(card.get("id", String(card.get("name", ""))))


func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	unseen_card_ids.clear()
	var cfg := ConfigFile.new()
	if cfg.load(save_path) != OK or not cfg.has_section(SECTION):
		return
	for key in cfg.get_section_keys(SECTION):
		if bool(cfg.get_value(SECTION, key, false)):
			unseen_card_ids[String(key)] = true


func _save() -> void:
	var cfg := ConfigFile.new()
	for card_id in unseen_card_ids.keys():
		cfg.set_value(SECTION, String(card_id), true)
	cfg.save(save_path)
