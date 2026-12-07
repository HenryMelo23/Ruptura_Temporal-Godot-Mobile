class_name RTManifestEntryPresentation
extends RefCounted

## Desenho da cena de entrada (RTManifestEntry): o palco 640x360 sobre o vazio
## preto, com câmera (zoom, foco, tremor), os quadros do Codex ou o provisório
## por código, as camadas de efeito (RTManifestEntryVfx) e o preto dos fades.
##
## Arte (opcional): res://assets/sprites/manifest_entry/<key>/<plano>_NN.png,
## 640x360 RGBA, fundo preto, olho sempre no mesmo lugar. Sem ela, o olho, a mão,
## o rosto e a corrente são desenhados aqui e em RTManifestEntryVfx.

const STAGE := RTManifestEntryManifests.STAGE
const SKIN := Color(0.91, 0.72, 0.59)
const SKIN_DARK := Color(0.72, 0.5, 0.4)
const SCLERA := Color(0.96, 0.93, 0.9)
const LASH := Color(0.12, 0.07, 0.06)
const HAIR := Color(0.32, 0.18, 0.11)
const OUTER := Vector2(168, 190)
const INNER := Vector2(470, 194)
const LID_SAMPLES := 24

static var _vignette: GradientTexture2D = null
static var _glow: GradientTexture2D = null
## Transformação atual do palco (origem e escala na tela), para os efeitos.
static var stage_origin := Vector2.ZERO
static var stage_scale: float = 1.0


static func draw(game: Node2D, viewport: Vector2) -> void:
	var entry: RTManifestEntry = game._manifest_entry()
	if not entry.active:
		return
	if entry.scene_on:
		game.draw_rect(Rect2(Vector2.ZERO, viewport), Color.BLACK)
		_draw_stage(game, entry, viewport)
	var black: float = entry.black_alpha()
	if black > 0.001:
		game.draw_rect(Rect2(Vector2.ZERO, viewport), Color(0, 0, 0, black))
	if entry.phase in ["black", "shots"] and entry.clock > 0.9:
		var hint_alpha: float = clampf((entry.clock - 0.9) * 2.0, 0.0, 0.42)
		game.draw_string(ThemeDB.fallback_font, Vector2(viewport.x - 24.0, viewport.y - 22.0), "toque para pular", HORIZONTAL_ALIGNMENT_RIGHT, -1, 15, Color(0.8, 0.84, 0.9, hint_alpha))


static func _draw_stage(game: Node2D, entry: RTManifestEntry, viewport: Vector2) -> void:
	var fit: float = minf(viewport.x / STAGE.x, viewport.y / STAGE.y)
	stage_scale = fit * entry.camera_zoom()
	stage_origin = viewport * 0.5 + entry.camera_shake() * fit - entry.camera_focus() * stage_scale
	set_stage(game)
	var shot: Dictionary = entry.current_shot()
	var tex: Texture2D = entry.frame_texture()
	var has_art: bool = tex != null
	RTManifestEntryVfx.draw_fx(game, entry, "under", has_art)
	if has_art:
		game.draw_texture_rect(tex, Rect2(Vector2.ZERO, STAGE), false)
		RTManifestEntryVfx.draw_fx(game, entry, "iris", true)
	else:
		match String(shot.get("kind", "eye")):
			"eye":
				_draw_eye(game, entry)
			"hand":
				RTManifestEntryVfx.draw_hand(game, entry)
			"face":
				RTManifestEntryVfx.draw_face(game, entry)
	RTManifestEntryVfx.draw_fx(game, entry, "over", has_art)
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	RTManifestEntryVfx.draw_fx(game, entry, "screen", has_art, viewport)


static func set_stage(game: Node2D, at: Vector2 = Vector2.ZERO, angle: float = 0.0) -> void:
	game.draw_set_transform(stage_origin + at * stage_scale, angle, Vector2(stage_scale, stage_scale))


static func glow_texture() -> GradientTexture2D:
	if _glow == null:
		_glow = _radial([0.0, 0.3, 1.0], [Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	return _glow


static func _vignette_texture() -> GradientTexture2D:
	if _vignette == null:
		_vignette = _radial([0.0, 0.5, 0.82, 1.0], [Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.82), Color(0, 0, 0, 1)])
	return _vignette


static func _radial(offsets: Array, colors: Array) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	return tex


static func draw_glow(game: Node2D, center: Vector2, radius: float, color: Color) -> void:
	if radius <= 0.5 or color.a <= 0.003:
		return
	game.draw_texture_rect(glow_texture(), Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, color)


## Vazio: a pele some no preto em volta do olho, da mão ou do rosto.
static func draw_vignette(game: Node2D, rect: Rect2) -> void:
	game.draw_texture_rect(_vignette_texture(), rect, false)
	var big := 4000.0
	game.draw_rect(Rect2(rect.position.x - big, rect.position.y - big, big, rect.size.y + big * 2.0), Color.BLACK)
	game.draw_rect(Rect2(rect.end.x, rect.position.y - big, big, rect.size.y + big * 2.0), Color.BLACK)
	game.draw_rect(Rect2(rect.position.x, rect.position.y - big, rect.size.x, big), Color.BLACK)
	game.draw_rect(Rect2(rect.position.x, rect.end.y, rect.size.x, big), Color.BLACK)


# ================================================================ olho provisório
static func _lid_point(t: float, lift: float) -> Vector2:
	var base: Vector2 = OUTER.lerp(INNER, t)
	return Vector2(base.x, base.y + lift)


## Curvas das pálpebras: abertas (open=1), fechadas (linha caída sobre a de baixo).
static func eye_curves(open: float, squint: float, tremor: float, clock: float) -> Array:
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	var eff: float = clampf(open, 0.0, 1.1) * (1.0 - 0.5 * squint)
	var jitter: float = tremor * 2.2 * sin(clock * 61.0)
	for i in range(LID_SAMPLES + 1):
		var t: float = float(i) / float(LID_SAMPLES)
		var s: float = sin(PI * pow(t, 0.92))
		var down: float = 52.0 * pow(s, 1.1) * (1.0 - 0.28 * squint)
		var closed: float = down - 6.0 * s
		var up: float = -74.0 * pow(s, 0.8)
		# Raiva: o lado do nariz (t=1) desce mais, sem mexer nos cantos.
		var anger: float = squint * 30.0 * t * s
		lower.append(_lid_point(t, down - squint * 10.0 * s))
		upper.append(_lid_point(t, minf(lerpf(closed, up, eff) + jitter * s + anger, lower[i].y - OUTER.lerp(INNER, t).y - 1.0)))
	return [upper, lower]


static func _draw_eye(game: Node2D, entry: RTManifestEntry) -> void:
	var sc: Dictionary = entry.scene
	var clock: float = entry.clock
	var open: float = float(entry.shot_value("eye", "open", 1.0 if entry.current_shot().get("id", "") != "eye_closed" else 0.0))
	var squint: float = float(entry.shot_value("eye", "squint", 0.0))
	var tremor: float = float(entry.shot_value("eye", "tremor", 0.0))
	var pupil: float = float(entry.shot_value("eye", "pupil", 1.0))
	var a: Vector3 = entry.anchor()
	var c := Vector2(a.x, a.y)
	var r: float = a.z
	game.draw_rect(Rect2(-40, -110, 720, 580), SKIN)
	var curves: Array = eye_curves(open, squint, tremor, clock)
	var upper: PackedVector2Array = curves[0]
	var lower: PackedVector2Array = curves[1]
	if open > 0.06:
		var sclera := PackedVector2Array(upper)
		for i in range(lower.size() - 2, 0, -1):
			sclera.append(lower[i])
		game.draw_colored_polygon(sclera, SCLERA)
		_draw_iris(game, entry, c, r, pupil)
		RTManifestEntryVfx.draw_fx(game, entry, "iris", false)
		var shade := PackedVector2Array(upper)
		for i in range(upper.size() - 1, -1, -1):
			shade.append(upper[i] + Vector2(0, 16))
		game.draw_colored_polygon(shade, Color(0.25, 0.12, 0.1, 0.28))
	_draw_lid_covers(game, upper, lower)
	_draw_lashes(game, upper, lower, open, squint)
	if bool(sc.get("glasses", false)):
		_draw_glasses(game)
	draw_vignette(game, Rect2(0, -60, 640, 480))


static func _draw_iris(game: Node2D, entry: RTManifestEntry, c: Vector2, r: float, pupil: float) -> void:
	var base: Color = entry.shot_value("eye", "iris", entry.scene.get("iris", Color(0.42, 0.23, 0.12)))
	var to: Color = entry.shot_value("eye", "iris_to", base)
	var shift: float = float(entry.shot_value("eye", "shift", 0.0))
	var pr: float = r * 0.36 * pupil
	game.draw_circle(c, r, base)
	if shift > 0.001:
		if String(entry.current_shot().get("eye", {}).get("shift_from", "pupil")) == "rim":
			game.draw_circle(c, r, to)
			game.draw_circle(c, r * (1.0 - shift), base)
		else:
			game.draw_circle(c, lerpf(pr, r, shift), to)
	var mid: Color = base.lerp(to, shift)
	for i in range(28):
		var ang: float = TAU * float(i) / 28.0
		var d := Vector2(cos(ang), sin(ang))
		game.draw_line(c + d * (pr + 3.0), c + d * (r - 6.0), Color(mid.lightened(0.35), 0.35), 2.0)
	game.draw_arc(c, r - 2.5, 0.0, TAU, 48, mid.darkened(0.55), 5.0)
	game.draw_circle(c, pr, Color(0.03, 0.02, 0.03))
	game.draw_circle(c + Vector2(-r * 0.36, -r * 0.4), r * 0.2, Color(1, 1, 1, 0.95))
	game.draw_circle(c + Vector2(r * 0.32, r * 0.26), r * 0.08, Color(1, 1, 1, 0.8))


static func _draw_lid_covers(game: Node2D, upper: PackedVector2Array, lower: PackedVector2Array) -> void:
	var top := PackedVector2Array([Vector2(-60, OUTER.y)])
	top.append_array(upper)
	top.append_array(PackedVector2Array([Vector2(700, INNER.y), Vector2(700, -140), Vector2(-60, -140)]))
	game.draw_colored_polygon(top, SKIN)
	var bottom := PackedVector2Array([Vector2(-60, OUTER.y)])
	bottom.append_array(lower)
	bottom.append_array(PackedVector2Array([Vector2(700, INNER.y), Vector2(700, 500), Vector2(-60, 500)]))
	game.draw_colored_polygon(bottom, SKIN)


static func _draw_lashes(game: Node2D, upper: PackedVector2Array, lower: PackedVector2Array, open: float, squint: float) -> void:
	var eff: float = clampf(open, 0.0, 1.0)
	if eff > 0.05:
		game.draw_polyline(_offset(upper, Vector2(0, -16.0 - 10.0 * eff)), Color(SKIN_DARK, 0.55 * eff), 3.0)
	game.draw_polyline(_slice(lower, 0.04, 0.8), Color(0.45, 0.25, 0.2, 0.55), 3.0)
	game.draw_polyline(upper, LASH, 9.0)
	var dir_up := Vector2(-0.55, -0.84)
	var dir_down := Vector2(-0.55, 0.84)
	for i in range(5):
		var t: float = 0.03 + 0.07 * float(i)
		var p: Vector2 = upper[int(t * LID_SAMPLES)]
		var d: Vector2 = dir_down.lerp(dir_up, eff).normalized()
		game.draw_line(p, p + d * (20.0 - 2.5 * float(i)), LASH, 5.0)
	if squint > 0.05:
		var brow := PackedVector2Array([Vector2(140, 46 - 8 * squint), Vector2(300, 34 + 12 * squint), Vector2(490, 52 + 46 * squint)])
		game.draw_polyline(brow, Color(HAIR, clampf(squint * 1.4, 0.0, 1.0)), 22.0)


static func _draw_glasses(game: Node2D) -> void:
	var c := Vector2(318, 184)
	game.draw_circle(c, 196.0, Color(0.5, 0.9, 1.0, 0.06))
	game.draw_arc(c, 196.0, 0.0, TAU, 96, Color(0.1, 0.1, 0.14), 12.0)
	game.draw_arc(c, 189.0, 0.0, TAU, 96, Color(0.5, 0.9, 1.0, 0.75), 3.0)
	game.draw_colored_polygon(PackedVector2Array([Vector2(430, 40), Vector2(470, 40), Vector2(330, 330), Vector2(300, 330)]), Color(1, 1, 1, 0.06))


static func _offset(points: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(p + by)
	return out


static func _slice(points: PackedVector2Array, from_t: float, to_t: float) -> PackedVector2Array:
	var a: int = int(from_t * float(points.size() - 1))
	var b: int = int(to_t * float(points.size() - 1))
	return points.slice(a, b + 1)
