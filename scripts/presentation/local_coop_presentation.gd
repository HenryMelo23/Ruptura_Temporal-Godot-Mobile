class_name RTLocalCoopPresentation
extends RefCounted

## Draws the same-device co-op screens on the shell runtime: the arcade column
## lobby, the loading card, the split selection with the "PROTOCOLO
## CONFIRMADO" stamp, and the shared-screen overlays. Device art comes from
## Codex frames in ART_DIR; until they exist a plain coded fallback is used.

const ART_DIR := "res://assets/sprites/local_coop/"
const FRAME_FPS := 10.0
const MAX_FRAMES := 8
const LACERANTE_CUTS_DELAY := 2.5
const BG := Color(0.025, 0.03, 0.045)
const INK := Color(0.93, 0.9, 0.82)
const DIM := Color(0.55, 0.58, 0.62)
const GEO := Color(0.16, 0.86, 1.0)
const HENRY := Color(1.0, 0.52, 0.16)
const STAMP := Color(0.92, 0.16, 0.2)
const VARIATION_TINT := {
	"eletrica": Color(0.35, 0.7, 1.0),
	"lacerante": Color(1.0, 0.16, 0.2),
	"prisma": Color(0.85, 0.95, 1.0),
	"verme": Color(0.55, 1.0, 0.3),
	"orbes": Color(0.3, 1.0, 0.9),
	"fogo": Color(1.0, 0.45, 0.08),
	"nuvem": Color(0.85, 0.9, 0.98),
	"musculo": Color(0.45, 1.0, 0.25),
}
## Variations whose frames replace the device itself (one set per device kind);
## the others are overlays drawn on top of the base device.
const SHAPE_VARIATIONS: Array[String] = ["verme", "nuvem", "musculo"]
## The first Codex shape frames draw the body at ~140 px inside 384 px, against
## ~200 px for the base device: scale those up so entering a column keeps size.
## Redrawn variations (v2 request) already match the base and use 1.0.
const SHAPE_FRAME_SCALE := {"verme": 1.4, "nuvem": 1.4, "musculo": 1.4}

static var _textures: Dictionary = {}


# --- art loading ---------------------------------------------------------------

static func texture(file_name: String) -> Texture2D:
	var path := ART_DIR + file_name
	if _textures.has(path):
		return _textures[path]
	var result: Texture2D = null
	if ResourceLoader.exists(path):
		result = load(path) as Texture2D
	elif FileAccess.file_exists(path):
		var image := Image.load_from_file(ProjectSettings.globalize_path(path))
		if image != null and not image.is_empty():
			result = ImageTexture.create_from_image(image)
	_textures[path] = result
	return result


static func frames(prefix: String) -> Array[Texture2D]:
	var result: Array[Texture2D] = []
	for i in range(MAX_FRAMES):
		var tex := texture("%s_%d.png" % [prefix, i])
		if tex == null:
			break
		result.append(tex)
	return result


## Overlay frame prefixes (first art pass) drawn over the base device; used
## only while a variation has no device-integrated frames.
static func animation_prefixes(column: int, variation: String, _kind: String, elapsed: float) -> Array[String]:
	if variation == "" or variation in SHAPE_VARIATIONS:
		return []
	if variation == "lacerante":
		var result: Array[String] = ["geo_lacerante_aura"]
		if elapsed >= LACERANTE_CUTS_DELAY:
			result.append("geo_lacerante_cortes")
		return result
	return ["%s_%s" % [_side(column), variation]]


# --- text helpers ---------------------------------------------------------------

static func _text(game: Node2D, font: Font, center_x: float, baseline: float, text: String, size: int, color: Color, width: float = 900.0) -> void:
	game.draw_string(font, Vector2(center_x - width * 0.5, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, width, size, color)


static func _title_font(game: Node2D) -> Font:
	return game.menu_title_font if game.menu_title_font != null else game.font


static func _body_font(game: Node2D) -> Font:
	return game.menu_button_font if game.menu_button_font != null else game.font


# --- lobby -----------------------------------------------------------------------

static func column_rects(viewport: Vector2) -> Dictionary:
	var top := 92.0
	var bottom := viewport.y - 78.0
	var gap := 18.0
	var side_w := (viewport.x - 48.0 - gap * 2.0) * 0.355
	var center_w := viewport.x - 48.0 - gap * 2.0 - side_w * 2.0
	var left := Rect2(24.0, top, side_w, bottom - top)
	var center := Rect2(left.end.x + gap, top, center_w, bottom - top)
	var right := Rect2(center.end.x + gap, top, side_w, bottom - top)
	return {RTLocalCoopLobby.COLUMN_GEOVANA: left, RTLocalCoopLobby.COLUMN_CENTER: center, RTLocalCoopLobby.COLUMN_HENRY: right}


static func draw_lobby(game: Node2D, controller: RTLocalCoopController, viewport: Vector2) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	game.draw_rect(Rect2(Vector2.ZERO, viewport), BG)
	for y in range(0, int(viewport.y), 4):
		game.draw_line(Vector2(0, y), Vector2(viewport.x, y), Color(1, 1, 1, 0.018), 1.0)
	_text(game, _body_font(game), viewport.x * 0.5, 44.0, "CO-OP LOCAL", 22, Color(INK, 0.8))
	_text(game, _body_font(game), viewport.x * 0.5, 70.0, "CADA LADO ACEITA UM JOGADOR", 13, Color(DIM, 0.85))
	var rects := column_rects(viewport)
	var lobby: RTLocalCoopLobby = controller.lobby
	_draw_column(game, rects[RTLocalCoopLobby.COLUMN_GEOVANA], "GEO", GEO, lobby.occupant(RTLocalCoopLobby.COLUMN_GEOVANA), RTLocalCoopLobby.COLUMN_GEOVANA, t)
	_draw_column(game, rects[RTLocalCoopLobby.COLUMN_HENRY], "HENRY", HENRY, lobby.occupant(RTLocalCoopLobby.COLUMN_HENRY), RTLocalCoopLobby.COLUMN_HENRY, t)
	_draw_center(game, rects[RTLocalCoopLobby.COLUMN_CENTER], lobby.devices_in(RTLocalCoopLobby.COLUMN_CENTER), t)
	var footer_y := viewport.y - 40.0
	if lobby.can_start():
		var pulse := 0.65 + 0.35 * sin(t * 4.0)
		_text(game, _body_font(game), viewport.x * 0.5, footer_y - 4.0, "A / ENTER  ·  COMEÇAR", 20, Color(INK, pulse))
	var exit_label := controller.config.exit_key_label()
	_text(game, game.font, viewport.x * 0.5, viewport.y - 14.0, "◀ ▶  ESCOLHER LADO     B / ESC  VOLTAR AO CENTRO     SELECT / %s  SAIR" % exit_label, 13, Color(DIM, 0.9), viewport.x - 40.0)
	if controller.notice != "" and Time.get_ticks_msec() < controller.notice_until_ms:
		_text(game, _body_font(game), viewport.x * 0.5, viewport.y * 0.5, controller.notice, 18, STAMP, viewport.x - 80.0)


static func _draw_column(game: Node2D, rect: Rect2, title: String, accent: Color, device: Dictionary, column: int, t: float) -> void:
	var filled := not device.is_empty()
	game.draw_rect(rect, Color(accent.r * 0.08, accent.g * 0.08, accent.b * 0.08, 0.92))
	game.draw_rect(rect, Color(accent, 0.75 if filled else 0.32), false, 2.0)
	game.draw_rect(Rect2(rect.position, Vector2(rect.size.x, 4.0)), Color(accent, 0.85))
	_text(game, _title_font(game), rect.get_center().x, rect.position.y + 62.0, title, 46, Color(accent, 0.95 if filled else 0.55), rect.size.x)
	var icon_center := rect.get_center() + Vector2(0.0, 26.0)
	if filled:
		var elapsed := (Time.get_ticks_msec() - int(device.get("changed_ms", 0))) / 1000.0
		draw_device(game, device, icon_center, 1.0, column, elapsed, t)
		_text(game, _body_font(game), rect.get_center().x, rect.end.y - 30.0, device_label(device), 16, INK, rect.size.x)
	else:
		var pulse := 0.35 + 0.25 * sin(t * 3.0)
		var hint := "◀  ENTRE AQUI" if column == RTLocalCoopLobby.COLUMN_GEOVANA else "ENTRE AQUI  ▶"
		_draw_placeholder(game, icon_center, Color(accent, pulse))
		_text(game, _body_font(game), rect.get_center().x, rect.end.y - 30.0, hint, 15, Color(accent, pulse + 0.2), rect.size.x)


static func _draw_center(game: Node2D, rect: Rect2, devices: Array[Dictionary], t: float) -> void:
	game.draw_rect(rect, Color(0.06, 0.065, 0.075, 0.9))
	game.draw_rect(rect, Color(DIM, 0.22), false, 1.0)
	if devices.is_empty():
		return
	var slot := minf(150.0, (rect.size.y - 40.0) / devices.size())
	var start_y := rect.get_center().y - slot * (devices.size() - 1) * 0.5
	for i in range(devices.size()):
		var center := Vector2(rect.get_center().x, start_y + slot * i - 8.0)
		draw_device(game, devices[i], center, clampf(slot / 260.0, 0.32, 0.55), RTLocalCoopLobby.COLUMN_CENTER, 0.0, t)
		_text(game, game.font, center.x, center.y + slot * 0.42, device_label(devices[i]), 12, Color(DIM, 0.75), rect.size.x)


static func device_label(device: Dictionary) -> String:
	if String(device.get("kind", "")) == RTLocalCoopLobby.KIND_KEYBOARD:
		return "TECLADO"
	return "CONTROLE %d" % (int(device.get("joy", 0)) + 1)


static func _draw_placeholder(game: Node2D, center: Vector2, color: Color) -> void:
	var size := Vector2(190.0, 120.0)
	var rect := Rect2(center - size * 0.5, size)
	var dash := 12.0
	for edge in [[rect.position, Vector2(rect.end.x, rect.position.y)], [Vector2(rect.position.x, rect.end.y), rect.end], [rect.position, Vector2(rect.position.x, rect.end.y)], [Vector2(rect.end.x, rect.position.y), rect.end]]:
		var a: Vector2 = edge[0]
		var b: Vector2 = edge[1]
		var length := a.distance_to(b)
		var step := 0.0
		while step < length:
			game.draw_line(a.lerp(b, step / length), a.lerp(b, minf(step + dash, length) / length), color, 2.0)
			step += dash * 2.0


# --- devices ---------------------------------------------------------------------

## Base device + its column variation. Center devices are neutral and dimmed.
## Base device + its column variation. Center devices are neutral and dimmed.
## A variation drawn into the device itself (`<side>_<variation>_<kind>_N`)
## replaces the device; older overlay-only variations draw over the base.
static func draw_device(game: Node2D, device: Dictionary, center: Vector2, scale: float, column: int, elapsed: float, t: float) -> void:
	var kind := String(device.get("kind", RTLocalCoopLobby.KIND_GAMEPAD))
	var variation := String(device.get("variation", "")) if column != RTLocalCoopLobby.COLUMN_CENTER else ""
	var neutral := column == RTLocalCoopLobby.COLUMN_CENTER
	var modulate := Color(0.62, 0.64, 0.68, 0.46) if neutral else Color.WHITE
	var shake := Vector2(sin(t * 47.0), cos(t * 39.0)) * 2.0 * scale if variation == "nuvem" else Vector2.ZERO
	if not neutral and variation != "" and _draw_integrated(game, column, variation, kind, center + shake, scale, elapsed):
		return
	var base := texture("device_%s.png" % kind)
	if base != null:
		var size := Vector2(base.get_size()) * scale
		game.draw_texture_rect(base, Rect2(center + shake - size * 0.5, size), false, modulate)
	else:
		_draw_fallback_device(game, kind, center + shake, scale, modulate)
	if neutral or variation == "":
		return
	var drew_overlay := false
	for prefix in animation_prefixes(column, variation, kind, elapsed):
		var overlay := frames(prefix)
		if overlay.is_empty():
			continue
		drew_overlay = true
		var cuts := prefix == "geo_lacerante_cortes"
		_draw_frame(game, overlay, center, scale, elapsed - (LACERANTE_CUTS_DELAY if cuts else 0.0), not cuts, Color.WHITE)
	if not drew_overlay:
		_draw_fallback_variation(game, variation, center, scale, elapsed, t)


static func _side(column: int) -> String:
	return "geo" if column == RTLocalCoopLobby.COLUMN_GEOVANA else "henry"


## Device-integrated frames. Lacerante loops its own frames, then after
## LACERANTE_CUTS_DELAY plays the cuts once and holds the slashed last frame.
static func _draw_integrated(game: Node2D, column: int, variation: String, kind: String, center: Vector2, scale: float, elapsed: float) -> bool:
	var frame_scale: float = scale * float(SHAPE_FRAME_SCALE.get(variation, 1.0))
	if variation == "lacerante" and elapsed >= LACERANTE_CUTS_DELAY:
		var cuts := frames("geo_lacerante_cortes_%s" % kind)
		if not cuts.is_empty():
			_draw_frame(game, cuts, center, frame_scale, elapsed - LACERANTE_CUTS_DELAY, false, Color.WHITE)
			return true
	var sequence := frames("%s_%s_%s" % [_side(column), variation, kind])
	if sequence.is_empty():
		return false
	_draw_frame(game, sequence, center, frame_scale, elapsed, true, Color.WHITE)
	return true


static func _draw_frame(game: Node2D, sequence: Array[Texture2D], center: Vector2, scale: float, elapsed: float, loop: bool, modulate: Color) -> void:
	var index := int(maxf(0.0, elapsed) * FRAME_FPS)
	index = index % sequence.size() if loop else mini(index, sequence.size() - 1)
	var tex: Texture2D = sequence[index]
	var size := Vector2(tex.get_size()) * scale
	game.draw_texture_rect(tex, Rect2(center - size * 0.5, size), false, modulate)


## Plain stand-in while the Codex frames are missing: a pad or a keyboard.
static func _draw_fallback_device(game: Node2D, kind: String, center: Vector2, scale: float, modulate: Color) -> void:
	var body := Color(0.2, 0.22, 0.26) * modulate
	var edge := Color(0.62, 0.66, 0.72) * modulate
	var key := Color(0.78, 0.8, 0.84) * modulate
	if kind == RTLocalCoopLobby.KIND_KEYBOARD:
		var size := Vector2(210.0, 86.0) * scale
		var rect := Rect2(center - size * 0.5, size)
		game.draw_rect(rect, body)
		game.draw_rect(rect, edge, false, maxf(1.0, 2.0 * scale))
		var cell := Vector2(size.x / 12.0, size.y / 4.6)
		for row in range(3):
			for col in range(11):
				var p := rect.position + Vector2(cell.x * (0.55 + col), cell.y * (0.55 + row * 1.25))
				game.draw_rect(Rect2(p, cell * 0.78), key * Color(1, 1, 1, 0.8))
		game.draw_rect(Rect2(rect.position + Vector2(size.x * 0.28, cell.y * 4.0 - 2.0), Vector2(size.x * 0.44, cell.y * 0.6)), key * Color(1, 1, 1, 0.8))
		return
	var r := 38.0 * scale
	for side in [-1.0, 1.0]:
		game.draw_circle(center + Vector2(side * 62.0 * scale, 10.0 * scale), r, body)
	game.draw_rect(Rect2(center - Vector2(64.0, 34.0) * scale, Vector2(128.0, 62.0) * scale), body)
	game.draw_rect(Rect2(center - Vector2(18.0, 52.0) * scale + Vector2(-62.0, 34.0) * scale, Vector2(36.0, 12.0) * scale), key)
	game.draw_rect(Rect2(center - Vector2(6.0, 64.0) * scale + Vector2(-62.0, 34.0) * scale, Vector2(12.0, 36.0) * scale), key)
	for offset in [Vector2(0, -14), Vector2(14, 0), Vector2(0, 14), Vector2(-14, 0)]:
		game.draw_circle(center + (Vector2(62.0, -6.0) + offset) * scale, 6.0 * scale, key)
	game.draw_arc(center + Vector2(0.0, -2.0) * scale, 70.0 * scale, PI * 1.12, PI * 1.88, 18, edge, maxf(1.0, 2.0 * scale))


static func _draw_fallback_variation(game: Node2D, variation: String, center: Vector2, scale: float, elapsed: float, t: float) -> void:
	var tint: Color = VARIATION_TINT.get(variation, INK)
	var pulse := 0.5 + 0.5 * sin(t * 5.0)
	game.draw_arc(center, (118.0 + 8.0 * pulse) * scale, 0.0, TAU, 48, Color(tint, 0.35 + 0.3 * pulse), 3.0 * scale)
	game.draw_arc(center, (132.0 + 10.0 * pulse) * scale, 0.0, TAU, 48, Color(tint, 0.14), 6.0 * scale)
	if variation == "lacerante" and elapsed >= LACERANTE_CUTS_DELAY:
		for i in range(3):
			var y := (i - 1) * 28.0 * scale
			game.draw_line(center + Vector2(-90.0, y - 30.0) * Vector2(scale, 1.0), center + Vector2(90.0, y + 30.0) * Vector2(scale, 1.0), Color(tint, 0.85), 3.0 * scale)
	if variation == "orbes":
		for i in range(4):
			var angle := t * 2.2 + TAU * i / 4.0
			game.draw_circle(center + Vector2(cos(angle), sin(angle) * 0.6) * 126.0 * scale, 9.0 * scale, Color(tint, 0.9))


# --- session -----------------------------------------------------------------------

static func draw_session(game: Node2D, controller: RTLocalCoopController, viewport: Vector2) -> void:
	var session: RTLocalCoopSession = controller.session
	game.draw_rect(Rect2(Vector2.ZERO, viewport), BG)
	match session.state:
		RTLocalCoopSession.STATE_LOADING, RTLocalCoopSession.STATE_CONNECTING:
			_draw_loading(game, viewport)
		RTLocalCoopSession.STATE_SELECTION:
			_draw_split(game, session, viewport)
		RTLocalCoopSession.STATE_GAME:
			_draw_shared(game, session, viewport)


static func _draw_loading(game: Node2D, viewport: Vector2) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	_text(game, _body_font(game), viewport.x * 0.5, viewport.y * 0.5 - 12.0, "PREPARANDO PROTOCOLO CO-OP", 24, INK)
	_text(game, game.font, viewport.x * 0.5, viewport.y * 0.5 + 22.0, "GEO  ·  HENRY", 15, Color(DIM, 0.9))
	var center := Vector2(viewport.x * 0.5, viewport.y * 0.5 + 64.0)
	game.draw_arc(center, 16.0, t * 4.0, t * 4.0 + PI * 1.3, 24, GEO, 3.0)
	game.draw_arc(center, 24.0, -t * 3.0, -t * 3.0 + PI * 1.1, 24, HENRY, 3.0)


static func _draw_split(game: Node2D, session: RTLocalCoopSession, viewport: Vector2) -> void:
	for guest in [session.p1, session.p2]:
		var rect := session.viewport_rect_for(guest)
		var view := guest.get_parent() as SubViewport
		game.draw_texture_rect(view.get_texture(), rect, false)
	var mid := viewport.x * 0.5
	game.draw_rect(Rect2(mid - 2.0, 0.0, 4.0, viewport.y), Color(0.0, 0.0, 0.0, 0.85))
	game.draw_line(Vector2(mid, 0.0), Vector2(mid, viewport.y), Color(INK, 0.35), 1.0)
	var p1_done := session.confirmed(session.p1)
	var p2_done := session.confirmed(session.p2)
	if p1_done:
		draw_stamp(game, session.viewport_rect_for(session.p1), GEO, "AGUARDANDO HENRY" if not p2_done else "")
	if p2_done:
		draw_stamp(game, session.viewport_rect_for(session.p2), HENRY, "AGUARDANDO GEO" if not p1_done else "")


## "PROTOCOLO CONFIRMADO" ink stamp over the half of whoever confirmed.
static func draw_stamp(game: Node2D, half: Rect2, accent: Color, waiting: String) -> void:
	game.draw_rect(half, Color(0.0, 0.0, 0.0, 0.38))
	var center := half.get_center() + Vector2(0.0, -half.size.y * 0.06)
	var width := minf(half.size.x * 0.86, 520.0)
	game.draw_set_transform(center, deg_to_rad(-9.0), Vector2.ONE)
	var box := Rect2(Vector2(-width * 0.5, -54.0), Vector2(width, 108.0))
	game.draw_rect(box, Color(STAMP, 0.12))
	game.draw_rect(box, Color(STAMP, 0.92), false, 5.0)
	game.draw_rect(box.grow(-9.0), Color(STAMP, 0.7), false, 2.0)
	_text(game, _title_font(game), 0.0, -6.0, "PROTOCOLO", 34, Color(STAMP, 0.95), width)
	_text(game, _title_font(game), 0.0, 34.0, "CONFIRMADO", 34, Color(STAMP, 0.95), width)
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if waiting != "":
		var pulse := 0.55 + 0.45 * sin(Time.get_ticks_msec() / 260.0)
		_text(game, _body_font(game), half.get_center().x, center.y + 112.0, waiting + "...", 17, Color(accent, pulse), half.size.x)
		_text(game, game.font, half.get_center().x, center.y + 138.0, "B / ESC  VOLTAR E MUDAR", 13, Color(INK, 0.75), half.size.x)


static func _draw_shared(game: Node2D, session: RTLocalCoopSession, viewport: Vector2) -> void:
	game.draw_texture_rect(session.p1_viewport.get_texture(), Rect2(Vector2.ZERO, viewport), false)
	if session.p2_settings_open:
		game.draw_texture_rect(session.p2_viewport.get_texture(), Rect2(Vector2.ZERO, viewport), false)
		_text(game, _body_font(game), viewport.x * 0.5, 26.0, "CONTROLE DO JOGADOR 2  ·  HENRY", 15, HENRY, viewport.x)
		return
	if session.paused():
		var card := Rect2(viewport.x - 330.0, viewport.y - 104.0, 306.0, 80.0)
		game.draw_rect(card, Color(0.04, 0.03, 0.02, 0.88))
		game.draw_rect(card, Color(HENRY, 0.8), false, 2.0)
		_text(game, _body_font(game), card.get_center().x, card.position.y + 26.0, "HENRY", 16, HENRY, card.size.x)
		_text(game, game.font, card.get_center().x, card.position.y + 50.0, "A  AJUSTAR CONTROLE", 13, INK, card.size.x)
		_text(game, game.font, card.get_center().x, card.position.y + 68.0, "START  CONTINUAR", 13, Color(INK, 0.75), card.size.x)
		return
	if _p2_has_incoming_request(session.p2):
		_text(game, _body_font(game), viewport.x * 0.5, viewport.y - 120.0, "HENRY: A PARA ACEITAR", 16, HENRY, viewport.x)


static func _p2_has_incoming_request(p2: Node) -> bool:
	return (p2._shop_mp_request_visible() and bool(p2.shop_mp_request_incoming)) or (p2._boss_mp_request_visible() and bool(p2.boss_mp_request_incoming))
