class_name RTCatalogSpecterUpgrade
extends RefCounted

## Evoluir espectro direto no Catalogo (lote 03/12).
##
## Painel compacto na coluna da arte da ficha de um espectro: pips de nivel,
## barra de nucleos e botao EVOLUIR. A regra e o envio ao servidor sao os da
## tela de upgrade de fim de partida: seleciona o espectro e chama
## `_confirm_specter_upgrade` (custo AuraSystem, save, evento `specter_upgrade`
## do PlayerProgressSync). A animacao (contagem, pips, estouro "+1 NIVEL") e
## uma instancia propria de SpecterUpgradePresentation.

const BUTTON_KEY := "catalog_specter_upgrade"
const ACCENT := Color(0.0, 1.0, 0.82)
const GOLD := Color(1.0, 0.86, 0.28)
const MUTED := Color(0.42, 0.48, 0.54)
const MESSAGE_TIME := 3.2
const CatalogInterface := preload("res://scripts/catalog/catalog_interface.gd")
const SpecterUpgradePresentation := preload("res://scripts/presentation/specter_upgrade_presentation.gd")

static var _fx: SpecterUpgradePresentation = null
static var _message := ""
static var _message_key := ""
static var _message_until_msec := 0


static func fx() -> SpecterUpgradePresentation:
	if _fx == null:
		_fx = SpecterUpgradePresentation.new()
		_fx.finish()
	return _fx


static func aura_index(host: Node, key: String) -> int:
	for index in range(host.AURAS.size()):
		if String(host.AURAS[index].get("key", "")) == key:
			return index
	return -1


static func applies(host: Node, item: Dictionary) -> bool:
	return String(item.get("kind", "")) == "spectrum" and aura_index(host, String(item.get("key", ""))) >= 0


static func panel_rect(host: Node, viewport: Vector2) -> Rect2:
	var panel: Rect2 = CatalogInterface.detail_panel_rect(viewport)
	var art: Rect2 = CatalogInterface.detail_art_rect(viewport)
	var top: float = art.end.y + 86.0
	return Rect2(art.position.x, top, art.size.x, maxf(58.0, panel.end.y - 10.0 - top))


static func button_rect(panel: Rect2) -> Rect2:
	if panel.size.y >= 92.0:
		return Rect2(panel.position.x, panel.end.y - 38.0, panel.size.x, 38.0)
	var w: float = clampf(panel.size.x * 0.42, 120.0, 190.0)
	return Rect2(panel.end.x - w, panel.position.y + 18.0, w, 38.0)


static func _select(host: Node, key: String) -> void:
	host.specter_upgrade_selected_index = aura_index(host, key)
	host.spectral_coins = host.persistent_spectral_coins


static func status(host: Node, key: String) -> Dictionary:
	var level: int = int(host._specter_level(key))
	var max_level: int = int(host.AuraSystem.RUN_MAX_LEVEL)
	var unlocked: bool = bool(host.unlocked_spectrum_ids.get(key, false))
	var henry: bool = String(host.active_character_key) == String(host.CHARACTER_HENRY)
	var maxed: bool = level >= max_level
	var cost: int = 0 if maxed else int(host._specter_upgrade_cost_for_key(key))
	return {
		"level": level,
		"max_level": max_level,
		"unlocked": unlocked,
		"maxed": maxed,
		"henry": henry,
		"cost": cost,
		"coins": int(host.persistent_spectral_coins),
		"can": unlocked and not maxed and not henry and int(host.persistent_spectral_coins) >= cost,
	}


## Mesma regra/envio da tela de upgrade. Devolve true se subiu de nivel.
static func try_upgrade(host: Node, key: String) -> bool:
	if aura_index(host, key) < 0:
		return false
	if String(host.active_character_key) == String(host.CHARACTER_HENRY):
		_set_message(key, "Henry nao canaliza espectros.")
		host._play_sfx("ui_error")
		return false
	_select(host, key)
	var before: int = int(host._specter_level(key))
	host.specter_upgrade_message = ""
	host._confirm_specter_upgrade()
	var after: int = int(host._specter_level(key))
	_set_message(key, ("+1 NIVEL  ·  NIVEL %d ALCANCADO" % after) if after > before else String(host.specter_upgrade_message))
	return after > before


static func _set_message(key: String, text: String) -> void:
	_message = text
	_message_key = key
	_message_until_msec = Time.get_ticks_msec() + int(MESSAGE_TIME * 1000.0)


static func handle_touch(host: Node, item: Dictionary, pos: Vector2) -> bool:
	if not applies(host, item) or host._catalog_item_locked(item):
		return false
	var rect: Rect2 = Rect2(host.buttons.get(BUTTON_KEY, Rect2()))
	if not rect.has_point(pos):
		return false
	fx().finish()
	try_upgrade(host, String(item.get("key", "")))
	return true


## Avanca a animacao (contagem, pips, estouro) com o delta do jogo.
static func sync(host: Node, item: Dictionary, delta: float) -> void:
	if item.is_empty() or not applies(host, item) or host._catalog_item_locked(item):
		return
	_select(host, String(item.get("key", "")))
	fx().tick(host, delta)


## Desenha o painel no lugar dos "ecos" da ficha. Devolve false se o registro
## nao e um espectro aberto (a ficha desenha os ecos normalmente).
static func draw(host: Node2D, item: Dictionary, viewport: Vector2) -> bool:
	host.buttons.erase(BUTTON_KEY)
	if not applies(host, item) or host._catalog_item_locked(item):
		return false
	host.catalog_related_buttons.clear()
	var key: String = String(item.get("key", ""))
	_select(host, key)
	var now: int = Time.get_ticks_msec()
	var anim := fx()
	var info := status(host, key)
	var panel := panel_rect(host, viewport)
	var accent: Color = ACCENT if bool(info["unlocked"]) else MUTED
	var button := button_rect(panel)
	var stacked: bool = panel.size.y >= 92.0
	var bar_w: float = panel.size.x if stacked else panel.size.x - button.size.x - 10.0
	var header := "NIVEL %d/%d" % [maxi(1, roundi(anim.shown_level())), int(info["max_level"])]
	var showing_message: bool = _message_key == key and now < _message_until_msec and _message != ""
	if showing_message:
		host._draw_ui_text(_message, panel.position + Vector2(0.0, 10.0), 10, Color(GOLD, 0.95), bar_w)
	else:
		host._draw_ui_text("EVOLUCAO DO ESPECTRO", panel.position + Vector2(0.0, 10.0), 10, Color(accent, 0.9))
		host._draw_ui_text(header, panel.position + Vector2(bar_w - 86.0, 10.0), 11, Color.WHITE.lerp(GOLD, 1.0 if anim.burst_t >= 0.0 else 0.0), 86.0)
	# Pips e barra: as mesmas pecas da tela de fim de partida.
	var pip_box := Rect2(panel.position + Vector2(-12.0, 0.0), Vector2(bar_w + 24.0, 34.0))
	anim._draw_level_pips(host, pip_box, accent, int(info["max_level"]))
	var bar := Rect2(panel.position + Vector2(0.0, 38.0), Vector2(bar_w, 16.0))
	anim._draw_core_bar(host, bar, bool(info["unlocked"]), bool(info["maxed"]), int(info["cost"]))
	var label := "EVOLUIR  ·  %d NUCLEOS" % int(info["cost"])
	if bool(info["maxed"]):
		label = "NIVEL MAXIMO"
	elif not bool(info["unlocked"]):
		label = "ESPECTRO BLOQUEADO"
	elif bool(info["henry"]):
		label = "INDISPONIVEL COM HENRY"
	var can: bool = bool(info["can"])
	host.buttons[BUTTON_KEY] = button
	host.draw_rect(button, Color(0.02, 0.16, 0.14, 0.92) if can else Color(0.06, 0.07, 0.09, 0.82), true)
	var glow: float = 0.5 + 0.5 * sin(float(now) * 0.006) if can else 0.0
	host.draw_rect(button, Color(accent if can else MUTED, 0.7 + 0.3 * glow), false, 1.5 + glow)
	host._draw_centered_with_font(host.menu_ui_font, label, button.get_center() + Vector2(0, 4), 13 if button.size.x > 200.0 else 11, Color.WHITE if can else Color(0.55, 0.62, 0.66))
	if anim.burst_t >= 0.0:
		var art: Rect2 = CatalogInterface.detail_art_rect(viewport)
		anim._draw_level_burst(host, art.grow(-art.size.x * 0.18), accent)
	return true
