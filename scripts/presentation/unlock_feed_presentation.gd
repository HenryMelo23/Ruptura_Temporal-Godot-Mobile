class_name RTUnlockFeedPresentation
extends RefCounted

## Desenho dos desbloqueios (27/11). So le estado:
## - draw_toasts: o icone pequeno do item, no canto de cima a direita, abaixo
##   do painel de pontos (o som sai em _queue_unlock_notification);
## - draw_run_strip: faixa "DESBLOQUEADO NESTA PARTIDA" do fim da partida;
## - draw_new_tag: etiqueta "NOVO" na vaga da loja.

const TOAST_SIZE := 46.0
const TOAST_GAP := 10.0
## Distancia do topo: abaixo do painel de pontos do HUD (com folga).
const TOAST_TOP := 100.0
const TOAST_MARGIN := 20.0
const NEW_COLOR := Color(1.0, 0.86, 0.2)


static func draw_toasts(game: Node2D, viewport: Vector2) -> void:
	var notices: Array = game.unlock_notifications
	if notices.is_empty():
		return
	var enter_time: float = game.UNLOCK_NOTIFICATION_ENTER_TIME
	var exit_time: float = game.UNLOCK_NOTIFICATION_EXIT_TIME
	for i in range(notices.size()):
		var notice: Dictionary = notices[i]
		var life: float = float(notice.get("life", 0.0))
		var age: float = float(notice.get("age", 0.0))
		var enter: float = clampf(age / enter_time, 0.0, 1.0)
		var alpha: float = clampf(enter * clampf(life / exit_time, 0.0, 1.0), 0.0, 1.0)
		if alpha <= 0.01:
			continue
		# Entrada com um "pop" curto (passa um pouco do tamanho e volta).
		var pop: float = 1.0 + 0.22 * sin(enter * PI) if enter < 1.0 else 1.0
		var side: float = TOAST_SIZE * lerpf(0.55, 1.0, enter) * pop
		var slot: int = notices.size() - 1 - i
		var center := Vector2(viewport.x - TOAST_MARGIN - TOAST_SIZE * 0.5 - float(slot) * (TOAST_SIZE + TOAST_GAP), TOAST_TOP + TOAST_SIZE * 0.5)
		var accent: Color = notice.get("accent", Color(0.12, 0.82, 1.0))
		# Um anel unico se abre na chegada e some.
		if age < 0.7:
			var ring_t: float = age / 0.7
			game.draw_arc(center, TOAST_SIZE * (0.5 + 0.55 * ring_t), 0.0, TAU, 32, Color(accent, (1.0 - ring_t) * 0.7 * alpha), 2.0, true)
		game.draw_circle(center, side * 0.56, Color(0.01, 0.02, 0.035, 0.78 * alpha))
		game.draw_arc(center, side * 0.56, 0.0, TAU, 32, Color(accent, 0.9 * alpha), 2.0, true)
		var icon: Texture2D = notice.get("icon", null)
		if icon != null:
			var r := Rect2(center - Vector2(side, side) * 0.38, Vector2(side, side) * 0.76)
			game._draw_texture_contain(icon, r, Color(1.0, 1.0, 1.0, alpha))
		else:
			game.draw_circle(center, side * 0.18, Color(accent, alpha))


## Faixa do fim da partida com icone + nome de cada desbloqueio. Retorna a
## altura usada (0 sem desbloqueios).
static func draw_run_strip(game: Node2D, rect: Rect2, accent: Color) -> float:
	var unlocks: Array[Dictionary] = game.unlock_feed.run_unlocks
	if unlocks.is_empty():
		return 0.0
	var font: Font = game.font
	game.draw_rect(rect, Color(0.01, 0.015, 0.025, 0.86), true)
	game.draw_rect(rect, Color(NEW_COLOR, 0.7), false, 1.4)
	var title := "DESBLOQUEADO NESTA PARTIDA (%d)" % unlocks.size()
	game.draw_string(font, rect.position + Vector2(12.0, 18.0), title, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 24.0, 12, NEW_COLOR)
	var chip_h: float = clampf(rect.size.y - 32.0, 26.0, 40.0)
	var x: float = rect.position.x + 10.0
	var y: float = rect.position.y + 26.0
	var size: int = 13 if chip_h >= 34.0 else 11
	for i in range(unlocks.size()):
		var entry: Dictionary = unlocks[i]
		var label := String(entry.get("name", "?"))
		var text_w: float = minf(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x, 190.0)
		var chip_w: float = chip_h + 8.0 + text_w + 12.0
		var remaining: int = unlocks.size() - i
		if x + chip_w > rect.end.x - (46.0 if remaining > 1 else 10.0):
			game.draw_string(font, Vector2(x + 2.0, y + chip_h * 0.5 + 5.0), "+%d" % remaining, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
			break
		var chip := Rect2(x, y, chip_w, chip_h)
		var tone: Color = entry.get("accent", accent)
		game.draw_rect(chip, Color(tone.r * 0.16, tone.g * 0.16, tone.b * 0.16, 0.92), true)
		game.draw_rect(chip, Color(tone, 0.8), false, 1.0)
		var icon: Texture2D = entry.get("icon", null)
		if icon != null:
			game._draw_texture_contain(icon, Rect2(chip.position + Vector2(3.0, 3.0), Vector2(chip_h - 6.0, chip_h - 6.0)), Color.WHITE)
		game.draw_string(font, Vector2(chip.position.x + chip_h + 6.0, chip.get_center().y + 5.0), label, HORIZONTAL_ALIGNMENT_LEFT, text_w, size, Color.WHITE)
		x += chip_w + 8.0
	return rect.size.y


## Etiqueta "NOVO" na vaga da loja (canto de cima a direita, abaixo do selo
## de Cinzas quando ele existe).
static func draw_new_tag(g, rect: Rect2, now: float, below_charred: bool) -> void:
	var face: Font = g.menu_ui_font
	var size: int = 13
	var label := "NOVO"
	var w: float = face.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 18.0
	var y: float = rect.position.y + (34.0 if below_charred else 10.0)
	var tag := Rect2(Vector2(rect.end.x - w - 8.0, y), Vector2(w, 22.0))
	var pulse: float = 0.5 + 0.5 * sin(now * 6.0)
	g.draw_rect(tag.grow(2.0 + pulse * 2.0), Color(NEW_COLOR, 0.18 + 0.2 * pulse), true)
	g.draw_rect(tag, NEW_COLOR, true)
	g.draw_rect(tag, Color(0.2, 0.12, 0.0), false, 1.5)
	g.draw_string(face, Vector2(tag.position.x + 9.0, tag.get_center().y + 5.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.12, 0.06, 0.0))
