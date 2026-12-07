class_name RTMerchantRareChestPresentation
extends RefCounted

## Bau raro do Bussola (04/12): o bau ao lado do Mercador na oficina e a tela
## da roleta (modo "merchant_chest"). Usa as artes de item do ItemShowcase.
## Legivel em 1280x720 e 960x540: tudo escala pelo viewport, botao PEGAR com
## no minimo 56 px de altura para o dedo.

const ItemShowcase := preload("res://scripts/presentation/item_showcase.gd")
const GOLD := Color(1.0, 0.76, 0.12)
const BRASS := Color(0.85, 0.70, 0.34)
const INK := Color(0.04, 0.05, 0.09)
const WOOD := Color(0.36, 0.2, 0.1)
const WOOD_DARK := Color(0.2, 0.11, 0.06)
## Tempo da fita sumindo e da carta crescendo depois da parada.
const REVEAL_GROW := 0.35


# ================================================================ mundo
static func draw_world(game: Node2D, camera: Vector2, talking: bool) -> void:
	var chest: RTMerchantRareChest = game._merchant_dimension().chest
	if not chest.available():
		return
	var t: float = float(game.time_alive)
	var foot: Vector2 = RTMerchantRareChest.POS - camera
	_draw_chest_prop(game, foot, t)
	if not talking:
		RTMerchantWorkshopServicesPresentation._prompt(game, camera, RTMerchantRareChest.POS, "BAÚ RARO · %s" % String(game._format_points(chest.price())), GOLD, t)


static func _draw_chest_prop(game: Node2D, foot: Vector2, t: float) -> void:
	var pulse: float = 0.5 + 0.5 * sin(t * 3.2)
	var glow_size := Vector2(150.0, 90.0) * (1.0 + pulse * 0.08)
	game.draw_texture_rect(RTWorldLighting.light_texture(), Rect2(foot - Vector2(glow_size.x * 0.5, glow_size.y * 0.78), glow_size), false, Color(GOLD, 0.32 + 0.18 * pulse))
	game.draw_texture_rect(RTWorldLighting.light_texture(), Rect2(foot - Vector2(40.0, 9.0), Vector2(80.0, 18.0)), false, Color(0.0, 0.0, 0.0, 0.5))
	var body := Rect2(foot + Vector2(-32.0, -38.0), Vector2(64.0, 36.0))
	game.draw_rect(body, WOOD, true)
	for k in range(1, 3):
		game.draw_line(Vector2(body.position.x, body.position.y + body.size.y * float(k) / 3.0), Vector2(body.end.x, body.position.y + body.size.y * float(k) / 3.0), WOOD_DARK, 1.5)
	# Tampa arredondada.
	var lid := PackedVector2Array()
	for i in range(13):
		var a: float = PI + PI * float(i) / 12.0
		lid.append(Vector2(foot.x + cos(a) * 32.0, body.position.y + sin(a) * 18.0))
	game.draw_colored_polygon(lid, WOOD.lightened(0.08))
	game.draw_polyline(lid, WOOD_DARK, 2.0)
	# Cintas e fecho dourados.
	for x in [-22.0, 22.0]:
		game.draw_rect(Rect2(Vector2(foot.x + x - 3.0, body.position.y - 16.0), Vector2(6.0, body.size.y + 16.0)), BRASS, true)
	game.draw_rect(Rect2(body.position + Vector2(0.0, -2.0), Vector2(body.size.x, 4.0)), BRASS, true)
	game.draw_rect(body, WOOD_DARK, false, 2.0)
	var lock := Rect2(Vector2(foot.x - 7.0, body.position.y - 4.0), Vector2(14.0, 16.0))
	game.draw_rect(lock, GOLD, true)
	game.draw_circle(lock.get_center() + Vector2(0.0, -1.0), 2.4, Color(1.0, 1.0, 0.8, 0.6 + 0.4 * pulse))
	# Faiscas subindo da fresta.
	for s in range(4):
		var k: float = fposmod(t * 0.7 + float(s) * 0.25, 1.0)
		var at := Vector2(foot.x + sin(float(s) * 2.1 + t) * 22.0, body.position.y - 12.0 - k * 46.0)
		game.draw_circle(at, 2.6 * (1.0 - k) + 0.6, Color(1.0, 0.92, 0.5, 0.9 * (1.0 - k)))


# ================================================================ roleta
static func draw(game: Node2D, viewport: Vector2) -> void:
	var chest: RTMerchantRareChest = game._merchant_dimension().chest
	var now: float = float(Time.get_ticks_msec()) * 0.001
	var compact: bool = viewport.y < 620.0
	game.draw_rect(Rect2(Vector2.ZERO, viewport), Color(0.0, 0.0, 0.02, 0.74), true)
	var title_y: float = 34.0 if compact else 46.0
	game._draw_centered("BAÚ RARO DO BÚSSOLA", Vector2(viewport.x * 0.5, title_y), 22 if compact else 28, Color(1.0, 0.9, 0.62))
	var reveal_k: float = clampf((chest.spin_t - RTMerchantRareChest.SPIN_TIME) / REVEAL_GROW, 0.0, 1.0)
	if reveal_k < 1.0 and chest.reel.size() > RTMerchantRareChest.STOP_INDEX:
		_draw_reel(game, chest, viewport, now, compact, 1.0 - reveal_k)
	if chest.revealed():
		_draw_reveal(game, chest, viewport, now, compact, reveal_k)
	else:
		chest.take_rect = Rect2()
		game._draw_centered("TOQUE PARA PARAR", Vector2(viewport.x * 0.5, viewport.y - (26.0 if compact else 34.0)), 14 if compact else 16, Color(1.0, 0.9, 0.62, 0.7))


static func slot_size(viewport: Vector2) -> Vector2:
	var w: float = clampf(viewport.x * 0.15, 124.0, 196.0)
	return Vector2(w, minf(w * 1.3, viewport.y * 0.46))


static func _draw_reel(game: Node2D, chest: RTMerchantRareChest, viewport: Vector2, now: float, compact: bool, fade: float) -> void:
	var slot: Vector2 = slot_size(viewport)
	var gap: float = 12.0
	var step: float = slot.x + gap
	var center := Vector2(viewport.x * 0.5, viewport.y * 0.5)
	var pos: float = RTMerchantRareChest.reel_position(chest.spin_t)
	var band := Rect2(Vector2(0.0, center.y - slot.y * 0.5 - 14.0), Vector2(viewport.x, slot.y + 28.0))
	game.draw_rect(band, Color(0.05, 0.035, 0.03, 0.9 * fade), true)
	game.draw_line(band.position, Vector2(band.end.x, band.position.y), Color(GOLD, 0.8 * fade), 3.0)
	game.draw_line(Vector2(0.0, band.end.y), band.end, Color(GOLD, 0.8 * fade), 3.0)
	var half: int = int(ceil(viewport.x / step * 0.5)) + 1
	var base: int = int(floor(pos))
	var font: Font = game.menu_ui_font
	var name_size: int = 12 if compact else 14
	for i in range(base - half, base + half + 2):
		if i < 0 or i >= chest.reel.size():
			continue
		var x: float = center.x + (float(i) - pos) * step
		var rect := Rect2(Vector2(x - slot.x * 0.5, center.y - slot.y * 0.5), slot)
		var dist: float = absf(float(i) - pos)
		var alpha: float = clampf(1.15 - dist * 0.24, 0.22, 1.0) * fade
		var card: Dictionary = chest.reel[i]
		var tex: Texture2D = ItemShowcase.texture(card, "rare")
		var focused: bool = dist < 0.5
		ItemShowcase.draw_slot_back(game, rect, GOLD, focused, alpha, true, now)
		ItemShowcase.draw_item(game, tex, rect, 2, GOLD, alpha, now, float(i) * 1.3, focused, false, 0)
		game.draw_string(font, Vector2(rect.position.x + 6.0, rect.end.y - 14.0), String(card.get("name", "")), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 12.0, name_size, Color(1.0, 0.94, 0.78, alpha))
	# Ponteiro no centro.
	var top: float = band.position.y
	var bottom: float = band.end.y
	game.draw_colored_polygon(PackedVector2Array([Vector2(center.x - 14.0, top - 12.0), Vector2(center.x + 14.0, top - 12.0), Vector2(center.x, top + 8.0)]), Color(GOLD, fade))
	game.draw_colored_polygon(PackedVector2Array([Vector2(center.x - 14.0, bottom + 12.0), Vector2(center.x + 14.0, bottom + 12.0), Vector2(center.x, bottom - 8.0)]), Color(GOLD, fade))
	game.draw_rect(Rect2(center - slot * 0.5 - Vector2(4.0, 4.0), slot + Vector2(8.0, 8.0)), Color(1.0, 0.92, 0.5, 0.85 * fade), false, 3.0)


static func _draw_reveal(game: Node2D, chest: RTMerchantRareChest, viewport: Vector2, now: float, compact: bool, k: float) -> void:
	var card: Dictionary = chest.prize
	if card.is_empty():
		return
	var ease_k: float = 1.0 - pow(1.0 - k, 3.0)
	var top: float = 64.0 if compact else 84.0
	var bottom_room: float = 30.0 if compact else 40.0
	var size := Vector2(minf(viewport.x - 40.0, 980.0), minf(viewport.y - top - bottom_room, 520.0))
	var panel := Rect2(Vector2((viewport.x - size.x) * 0.5, top), size)
	game.draw_rect(panel, Color(0.08, 0.06, 0.04, 0.97 * ease_k), true)
	game.draw_rect(panel, Color(GOLD, 0.95 * ease_k), false, 3.0)
	game.draw_rect(panel.grow(-6.0), Color(GOLD, 0.28 * ease_k), false, 1.0)
	var pad: float = 16.0 if compact else 24.0
	# Arte grande a esquerda: cresce da vaga da roleta ate o tamanho final.
	var art_side: float = minf(panel.size.y - pad * 2.0, panel.size.x * 0.42)
	var art_rect := Rect2(panel.position + Vector2(pad, (panel.size.y - art_side) * 0.5), Vector2(art_side, art_side))
	var from := Rect2(viewport * 0.5 - slot_size(viewport) * 0.5, slot_size(viewport))
	var shown := Rect2(from.position.lerp(art_rect.position, ease_k), from.size.lerp(art_rect.size, ease_k))
	var tex: Texture2D = ItemShowcase.texture(card, "rare")
	var glow: float = 0.5 + 0.5 * sin(now * 2.4)
	game.draw_texture_rect(RTWorldLighting.light_texture(), shown.grow(shown.size.x * 0.25), false, Color(GOLD, (0.35 + 0.2 * glow) * ease_k))
	game.draw_texture_rect(tex, shown.grow(-shown.size.x * 0.06), false, Color(1.0, 1.0, 1.0, ease_k))
	# Texto a direita.
	var font: Font = game.menu_ui_font
	var text_x: float = art_rect.end.x + pad
	var text_w: float = panel.end.x - pad - text_x
	ItemShowcase.draw_rarity_pill(game, Rect2(Vector2(text_x - 8.0, panel.position.y + pad - 10.0), Vector2(text_w, 24.0)), "RARO", GOLD, ease_k)
	var y: float = panel.position.y + pad + (38.0 if compact else 48.0)
	game.draw_string(font, Vector2(text_x, y), String(card.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, text_w, 24 if compact else 32, Color(1.0, 0.92, 0.6, ease_k))
	var item_name: String = ItemShowcase.item_name(card)
	if item_name != "":
		y += 24.0 if compact else 30.0
		game.draw_string(font, Vector2(text_x, y), item_name, HORIZONTAL_ALIGNMENT_LEFT, text_w, 14 if compact else 17, Color(0.86, 0.82, 0.74, ease_k))
	y += 14.0 if compact else 20.0
	var button_size := Vector2(minf(text_w, 220.0 if compact else 260.0), 56.0 if compact else 66.0)
	var button := Rect2(Vector2(panel.end.x - pad - button_size.x, panel.end.y - pad - button_size.y), button_size)
	var desc_rect := Rect2(Vector2(text_x, y), Vector2(text_w, button.position.y - y - 12.0))
	game._draw_wrapped_clamped(String(card.get("desc", "")), desc_rect, 15 if compact else 19, Color(0.92, 0.92, 0.96, ease_k), 6 if compact else 7)
	game.draw_string(font, Vector2(text_x, button.get_center().y + 6.0), "PAGO %s" % String(game._format_points(chest.price_paid)), HORIZONTAL_ALIGNMENT_LEFT, maxf(10.0, button.position.x - text_x - 8.0), 14 if compact else 16, Color(GOLD, 0.85 * ease_k))
	# Botao PEGAR (toque) + tecla no desktop.
	var ready: bool = chest.can_take()
	var pulse: float = (0.5 + 0.5 * sin(now * 5.0)) if ready else 0.0
	var fill := Color(0.42, 0.28, 0.04, 0.95 * ease_k).lerp(Color(0.62, 0.44, 0.08, 0.95 * ease_k), pulse)
	if not ready:
		fill = Color(0.18, 0.14, 0.08, 0.9 * ease_k)
	game.draw_rect(button, fill, true)
	game.draw_rect(button, Color(GOLD, (0.95 if ready else 0.4) * ease_k), false, 3.0)
	game._draw_centered("PEGAR", button.get_center() + Vector2(0.0, -4.0 if compact else -6.0), 22 if compact else 28, Color(1.0, 0.96, 0.82, (1.0 if ready else 0.5) * ease_k))
	game._draw_centered("E · ENTER · ESPAÇO", button.get_center() + Vector2(0.0, 16.0 if compact else 20.0), 11 if compact else 13, Color(1.0, 0.9, 0.62, (0.85 if ready else 0.35) * ease_k))
	chest.take_rect = button
