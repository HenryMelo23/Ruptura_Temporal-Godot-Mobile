class_name RTManifestEntryVfx
extends RefCounted

## Camadas animadas por código da cena de entrada (RTManifestEntry) e os
## provisórios da mão, do rosto e da corrente.
##
## Passes: "under" (atrás do quadro), "iris" (dentro do olho, antes das pálpebras
## no provisório), "over" (por cima do quadro) e "screen" (tela inteira, sem câmera).
## Camadas com "ph": true só existem no provisório: com a arte, aquilo já vem
## pintado nos quadros (cor da íris, verme, gota, prisma, corrente...).

const IRIS_FX := ["iris_arcs", "rainbow_iris", "sclera_veins", "iris_worm", "universe"]
const SCREEN_FX := ["screen_light"]
const UNDER_FX := ["orbit_back"]
const ACORRENTADA_IDLE := "res://assets/sprites/player/acorrentada/idle_01.png"
const FACE_REGION := Rect2(70, 76, 116, 120)
const FACE_SCALE := 2.86
## Algemas no idle_01 da Acorrentada (hands.json: esquerda e direita dela).
const CUFF_L := Vector2(166, 182)
const CUFF_R := Vector2(95, 184)


static func draw_fx(game: Node2D, entry: RTManifestEntry, pass_name: String, has_art: bool, viewport: Vector2 = Vector2.ZERO) -> void:
	var p: float = entry.shot_progress()
	for fx in entry.fx_list():
		if has_art and bool(fx.get("ph", false)):
			continue
		var name: String = String(fx.get("fx", ""))
		var k: float = float(RTManifestEntry.track(fx.get("k"), p, 1.0))
		if k <= 0.001:
			continue
		var color: Color = fx.get("color", Color.WHITE)
		if pass_name == "screen":
			if name == "screen_light":
				game.draw_rect(Rect2(Vector2.ZERO, viewport), Color(color, clampf(k, 0.0, 1.0)))
			continue
		if name == "orbit":
			_orbit(game, entry, k, color, pass_name == "under")
			continue
		if pass_name == "under" or name in SCREEN_FX:
			continue
		if (name in IRIS_FX) != (pass_name == "iris"):
			continue
		_one(game, entry, fx, name, k, color)


static func _one(game: Node2D, entry: RTManifestEntry, fx: Dictionary, name: String, k: float, color: Color) -> void:
	var a: Vector3 = entry.anchor()
	var c := Vector2(a.x, a.y)
	var clock: float = entry.clock
	match name:
		"glow":
			RTManifestEntryPresentation.draw_glow(game, c, a.z * (1.4 + 1.3 * k), Color(color, clampf(0.5 * k, 0.0, 0.9)))
			RTManifestEntryPresentation.draw_glow(game, c, a.z * 0.9, Color(color.lightened(0.5), clampf(0.35 * k, 0.0, 0.8)))
		"iris_arcs":
			_iris_arcs(game, c, a.z, k, color, clock)
		"rainbow_iris":
			_rainbow(game, c, a.z, k, clock)
		"sclera_veins":
			_veins(game, k, color)
		"iris_worm":
			_worm(game, c, a.z, k, color, clock)
		"universe":
			var pr: float = a.z * 0.36 * float(entry.shot_value("eye", "pupil", 1.0))
			_universe(game, c, pr * 0.96, k, clock, entry.layers.get("universe"))
		"universe_full":
			_universe(game, Vector2(320, 180), lerpf(150.0, 520.0, k), 1.0, clock, entry.layers.get("universe"))
		"lens_flare":
			_lens_flare(game, c, k)
		"skin_bulge":
			_skin_bulge(game, k, color)
		"green_drip":
			_drip(game, k, color, clock)
		"hand_sparks":
			_sparks(game, c, a.z, k, color, clock)
		"prism":
			_prism(game, c, clock)
		"prism_rays":
			_prism_rays(game, c, k, clock)
		"ooze_orb":
			_ooze(game, c, a.z * k, color, clock)
		"chain":
			_face_chains(game, color, clock)
		"chain_link":
			var heat: float = float(RTManifestEntry.track(fx.get("heat"), entry.shot_progress(), 0.0))
			_chain_break(game, color, heat, float(RTManifestEntry.track(fx.get("break"), entry.shot_progress(), 0.0)), clock)
		"embers":
			_embers(game, c, k, color, clock)


static func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


static func _zigzag(game: Node2D, from: Vector2, to: Vector2, rng: RandomNumberGenerator, color: Color, width: float) -> void:
	var pts := PackedVector2Array([from])
	var normal: Vector2 = (to - from).orthogonal().normalized()
	for i in range(1, 5):
		pts.append(from.lerp(to, float(i) / 5.0) + normal * rng.randf_range(-7.0, 7.0))
	pts.append(to)
	game.draw_polyline(pts, Color(color, color.a * 0.3), width * 3.0)
	game.draw_polyline(pts, color, width)


# ================================================================ olho
static func _iris_arcs(game: Node2D, c: Vector2, r: float, k: float, color: Color, clock: float) -> void:
	var rng := _rng(int(clock * 16.0) * 7919)
	for i in range(int(2 + 8 * k)):
		var ang: float = rng.randf() * TAU
		var from: Vector2 = c + Vector2(cos(ang), sin(ang)) * (r - 3.0)
		var to: Vector2 = c + Vector2(cos(ang + rng.randf_range(-0.6, 0.6)), sin(ang + rng.randf_range(-0.6, 0.6))) * r * rng.randf_range(0.38, 0.6)
		_zigzag(game, from, to, rng, Color(color, 0.85 * k), 2.0)
	game.draw_arc(c, r - 4.0, clock * 3.0, clock * 3.0 + PI * 0.7 * k, 24, Color(color, 0.7 * k), 3.0)


static func _rainbow(game: Node2D, c: Vector2, r: float, k: float, clock: float) -> void:
	var n := 24
	var inner: float = r * 0.42
	for i in range(n):
		var a0: float = TAU * float(i) / float(n) + clock * 1.6
		var a1: float = a0 + TAU / float(n)
		var quad := PackedVector2Array([
			c + Vector2(cos(a0), sin(a0)) * inner, c + Vector2(cos(a0), sin(a0)) * (r - 3.0),
			c + Vector2(cos(a1), sin(a1)) * (r - 3.0), c + Vector2(cos(a1), sin(a1)) * inner,
		])
		game.draw_colored_polygon(quad, Color.from_hsv(fposmod(float(i) / float(n) + clock * 0.2, 1.0), 0.7, 1.0, 0.82 * k))
		if i % 3 == 0:
			game.draw_line(quad[0], quad[1], Color(1, 1, 1, 0.35 * k), 1.5)


static func _veins(game: Node2D, k: float, color: Color) -> void:
	var rng := _rng(4211)
	for corner in [RTManifestEntryPresentation.OUTER + Vector2(14, 0), RTManifestEntryPresentation.INNER - Vector2(14, 0)]:
		for i in range(3):
			var to: Vector2 = Vector2(corner) + Vector2(rng.randf_range(30, 70) * (1.0 if corner.x < 320 else -1.0), rng.randf_range(-18, 22))
			_zigzag(game, corner, to, rng, Color(color, 0.55 * k), 1.4)


static func _worm(game: Node2D, c: Vector2, r: float, k: float, color: Color, clock: float) -> void:
	var start: Vector2 = c + Vector2(-1.15, 0.5) * r
	var end: Vector2 = c + Vector2(1.15, -0.45) * r
	var pts := PackedVector2Array()
	for i in range(12):
		var t: float = k * 1.3 - float(i) * 0.03
		var base: Vector2 = start.lerp(end, t)
		var p: Vector2 = base + (end - start).orthogonal().normalized() * sin(t * 18.0 - clock * 6.0) * 7.0
		if p.distance_to(c) < r - 4.0:
			pts.append(p)
	if pts.size() >= 2:
		game.draw_polyline(pts, Color(color, 0.85), 7.0)
		game.draw_polyline(pts, Color(0.55, 0.85, 0.45, 0.35), 2.0)


static func _universe(game: Node2D, c: Vector2, radius: float, k: float, clock: float, layer: Variant) -> void:
	if radius <= 1.0:
		return
	game.draw_circle(c, radius, Color(0.02, 0.02, 0.07, k))
	if layer is Texture2D:
		RTManifestEntryPresentation.set_stage(game, c, clock * 0.25)
		game.draw_texture_rect(layer, Rect2(-Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, Color(1, 1, 1, k))
		RTManifestEntryPresentation.set_stage(game)
	else:
		RTManifestEntryPresentation.draw_glow(game, c + Vector2(radius * 0.2, -radius * 0.1), radius * 0.7, Color(0.48, 0.32, 0.95, 0.35 * k))
		RTManifestEntryPresentation.draw_glow(game, c + Vector2(-radius * 0.25, radius * 0.2), radius * 0.6, Color(0.3, 0.7, 1.0, 0.3 * k))
		for arm in range(2):
			for i in range(36):
				var t: float = float(i) / 36.0
				var ang: float = clock * 0.9 + float(arm) * PI + t * 5.2
				var p: Vector2 = c + Vector2(cos(ang), sin(ang) * 0.55) * radius * 0.62 * t
				game.draw_circle(p, maxf(0.6, radius * 0.018 * (1.0 - t)), Color(0.85, 0.9, 1.0, k * (1.0 - t * 0.6)))
		RTManifestEntryPresentation.draw_glow(game, c, radius * 0.18, Color(1.0, 0.95, 0.85, 0.9 * k))
	var rng := _rng(907)
	for i in range(70):
		var p: Vector2 = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		if p.length() > 0.97:
			continue
		var twinkle: float = 0.55 + 0.45 * sin(clock * 3.0 + float(i))
		game.draw_circle(c + p.rotated(clock * 0.12) * radius, maxf(0.5, radius * 0.007 + rng.randf() * 1.2), Color(1, 1, 1, k * twinkle))
	game.draw_arc(c, radius, 0.0, TAU, 64, Color(0.5, 0.78, 1.0, 0.35 * k), maxf(1.0, radius * 0.03))


static func _lens_flare(game: Node2D, c: Vector2, k: float) -> void:
	game.draw_texture_rect(RTManifestEntryPresentation.glow_texture(), Rect2(c - Vector2(320, 10), Vector2(640, 20)), false, Color(1, 1, 1, 0.55 * k))
	for i in range(5):
		var p: Vector2 = c.lerp(Vector2(560, 40), 0.25 + 0.17 * float(i))
		RTManifestEntryPresentation.draw_glow(game, p, 10.0 + 6.0 * float(i % 3), Color(Color.from_hsv(float(i) / 5.0, 0.6, 1.0), 0.35 * k))


static func _skin_bulge(game: Node2D, k: float, color: Color) -> void:
	var a := Vector2(90, 350)
	var b := Vector2(180, 300)
	var d := Vector2(262, 236)
	var t: float = clampf(k * 1.05, 0.0, 1.0)
	var pos: Vector2 = a.lerp(b, t).lerp(b.lerp(d, t), t)
	var fade: float = 1.0 - smoothstep(0.82, 1.0, k)
	var trail := PackedVector2Array()
	for i in range(9):
		var s: float = maxf(0.0, t - float(i) * 0.04)
		trail.append(a.lerp(b, s).lerp(b.lerp(d, s), s))
	game.draw_polyline(trail, Color(color, 0.28 * fade), 3.0)
	game.draw_colored_polygon(_ellipse(pos + Vector2(4, 7), 24, 12, -0.6), Color(0.45, 0.25, 0.2, 0.32 * fade))
	game.draw_colored_polygon(_ellipse(pos, 20, 10, -0.6), Color(1.0, 0.86, 0.76, 0.55 * fade))


static func _drip(game: Node2D, k: float, color: Color, clock: float) -> void:
	var start: Vector2 = RTManifestEntryPresentation.INNER + Vector2(-16, 8)
	var form: float = clampf(k / 0.3, 0.0, 1.0)
	var run: float = clampf((k - 0.3) / 0.7, 0.0, 1.0)
	var drop: Vector2 = start + Vector2(5.0 * sin(run * 4.0), run * 190.0)
	if run > 0.0:
		game.draw_line(start, drop, Color(color.darkened(0.2), 0.55), 6.0)
	var size: float = 3.0 + 5.0 * form
	game.draw_circle(drop, size, color.darkened(0.15))
	game.draw_circle(drop + Vector2(-size * 0.35, -size * 0.35), size * 0.3, Color(1, 1, 1, 0.75 + 0.2 * sin(clock * 9.0)))


# ================================================================ mão
## Dedos da mão provisória: lista de [base, junta, ponta] no palco.
static func finger_points(close: float, wobble: Vector2) -> Array:
	var out: Array = []
	var bases := [Vector2(-46, -40), Vector2(-16, -50), Vector2(15, -50), Vector2(44, -40)]
	var lengths := [66.0, 80.0, 76.0, 60.0]
	var spread := [-0.2, -0.07, 0.06, 0.19]
	for i in range(4):
		var base: Vector2 = Vector2(320, 214) + bases[i] + wobble
		var dir := Vector2(0, -1).rotated(spread[i] * (1.0 - close))
		var joint: Vector2 = base + dir * lengths[i] * 0.55 * (1.0 - 0.55 * close)
		var tip: Vector2 = joint + dir.rotated(PI * 0.94 * close) * lengths[i] * 0.45 * (1.0 - 0.25 * close)
		out.append([base, joint, tip])
	return out


static func draw_hand(game: Node2D, entry: RTManifestEntry) -> void:
	var sc: Dictionary = entry.scene
	var close: float = float(entry.shot_value("hand", "close", 0.0))
	var tremble: float = float(entry.shot_value("hand", "tremble", 0.0))
	var wobble := Vector2(sin(entry.clock * 53.0), cos(entry.clock * 47.0)) * tremble * 1.6
	var outline := Color(0.36, 0.2, 0.16)
	game.draw_colored_polygon(PackedVector2Array([Vector2(246, 300) + wobble, Vector2(394, 300) + wobble, Vector2(420, 470), Vector2(220, 470)]), sc.get("sleeve", Color.WHITE))
	game.draw_rect(Rect2(Vector2(240, 290) + wobble, Vector2(160, 18)), sc.get("trim", Color.GRAY))
	if String(entry.key) == "acorrentada":
		game.draw_rect(Rect2(Vector2(252, 262) + wobble, Vector2(136, 30)), Color(0.27, 0.29, 0.33))
		game.draw_rect(Rect2(Vector2(252, 262) + wobble, Vector2(136, 6)), Color(0.72, 0.76, 0.82))
	var palm: PackedVector2Array = _ellipse(Vector2(320, 214) + wobble, 64, 66, 0.0)
	game.draw_colored_polygon(_ellipse(Vector2(320, 214) + wobble, 69, 71, 0.0), outline)
	game.draw_colored_polygon(palm, RTManifestEntryPresentation.SKIN)
	var thumb_tip: Vector2 = Vector2(226, 168).lerp(Vector2(300, 206), close) + wobble
	_capsule(game, Vector2(266, 236) + wobble, thumb_tip, 28.0, outline)
	for f in finger_points(close, wobble):
		_capsule(game, f[0], f[1], 26.0, outline)
		_capsule(game, f[1], f[2], 24.0, outline)
	if close > 0.6:
		game.draw_polyline(PackedVector2Array([Vector2(268, 176) + wobble, Vector2(320, 168) + wobble, Vector2(370, 178) + wobble]), Color(RTManifestEntryPresentation.SKIN_DARK, close - 0.4), 3.0)
	RTManifestEntryPresentation.draw_vignette(game, Rect2(-40, -150, 720, 680))


static func _capsule(game: Node2D, a: Vector2, b: Vector2, width: float, outline: Color) -> void:
	game.draw_line(a, b, outline, width + 6.0)
	game.draw_circle(b, (width + 6.0) * 0.5, outline)
	game.draw_line(a, b, RTManifestEntryPresentation.SKIN, width)
	game.draw_circle(a, width * 0.5, RTManifestEntryPresentation.SKIN)
	game.draw_circle(b, width * 0.5, RTManifestEntryPresentation.SKIN)


static func _sparks(game: Node2D, c: Vector2, r: float, k: float, color: Color, clock: float) -> void:
	var rng := _rng(int(clock * 18.0) * 131)
	for i in range(int(1 + 5 * k)):
		var a0: float = rng.randf_range(-PI * 0.95, -PI * 0.05)
		var a1: float = a0 + rng.randf_range(0.25, 0.7)
		var from: Vector2 = c + Vector2(cos(a0), sin(a0)) * r * rng.randf_range(0.7, 1.1)
		var to: Vector2 = c + Vector2(cos(a1), sin(a1)) * r * rng.randf_range(0.7, 1.1)
		_zigzag(game, from, to, rng, Color(color, 0.9 * k), 1.8)
		game.draw_circle(to, 2.5, Color(1, 1, 1, k))


static func _prism(game: Node2D, c: Vector2, clock: float) -> void:
	var cord := Color(0.18, 0.14, 0.12)
	game.draw_line(c + Vector2(-4, -30), Vector2(c.x - 70, -20), cord, 3.0)
	game.draw_line(c + Vector2(4, -30), Vector2(c.x + 60, -20), cord, 3.0)
	var top := c + Vector2(0, -34)
	var left := c + Vector2(-20, -4)
	var right := c + Vector2(20, -4)
	var bottom := c + Vector2(0, 34)
	game.draw_colored_polygon(PackedVector2Array([top, left, c]), Color(0.55, 0.95, 1.0, 0.95))
	game.draw_colored_polygon(PackedVector2Array([top, c, right]), Color(0.35, 0.7, 1.0, 0.95))
	game.draw_colored_polygon(PackedVector2Array([left, bottom, c]), Color(0.75, 0.5, 1.0, 0.95))
	game.draw_colored_polygon(PackedVector2Array([c, bottom, right]), Color(1.0, 0.45, 0.75, 0.95))
	game.draw_polyline(PackedVector2Array([top, left, bottom, right, top]), Color(0.95, 1.0, 1.0), 2.0)
	RTManifestEntryPresentation.draw_glow(game, c + Vector2(-6, -10), 10.0 + 3.0 * sin(clock * 7.0), Color(1, 1, 1, 0.8))


static func _prism_rays(game: Node2D, c: Vector2, k: float, clock: float) -> void:
	for i in range(6):
		var ang: float = -PI * 0.5 + (float(i) - 2.5) * 0.24 + sin(clock * 0.8) * 0.05
		var dir := Vector2(cos(ang), sin(ang))
		var side: Vector2 = dir.orthogonal() * (14.0 + 6.0 * float(i % 2))
		var far: Vector2 = c + dir * 420.0
		var col: Color = Color.from_hsv(float(i) / 6.0, 0.65, 1.0, 0.2 * k)
		game.draw_colored_polygon(PackedVector2Array([c - side * 0.1, far - side, far + side, c + side * 0.1]), col)
	for i in range(4):
		var g: Vector2 = c + Vector2(cos(clock * 2.0 + float(i) * 1.7), sin(clock * 2.3 + float(i))) * 26.0
		var s: float = 4.0 + 3.0 * absf(sin(clock * 5.0 + float(i)))
		game.draw_line(g - Vector2(s, 0), g + Vector2(s, 0), Color(1, 1, 1, k), 2.0)
		game.draw_line(g - Vector2(0, s), g + Vector2(0, s), Color(1, 1, 1, k), 2.0)


static func _ooze(game: Node2D, c: Vector2, r: float, color: Color, clock: float) -> void:
	var pulse: float = 1.0 + 0.04 * sin(clock * 5.0)
	game.draw_circle(c, r * pulse + 4.0, color.darkened(0.7))
	game.draw_circle(c, r * pulse, color.darkened(0.45))
	var pts := PackedVector2Array()
	for i in range(40):
		var t: float = float(i) / 39.0
		var ang: float = t * TAU * 2.6 + clock * 0.8
		pts.append(c + Vector2(cos(ang), sin(ang)) * r * (0.85 - 0.7 * t) * pulse)
	game.draw_polyline(pts, color.darkened(0.7), 12.0)
	game.draw_polyline(pts, color, 8.0)
	game.draw_colored_polygon(_ellipse(c + Vector2(-r * 0.35, -r * 0.4), r * 0.22, r * 0.12, -0.6), Color(1, 1, 1, 0.65))
	for i in range(2):
		var x: float = c.x + (-14.0 + 30.0 * float(i))
		var stretch: float = 10.0 + 14.0 * fposmod(clock * 0.7 + float(i) * 0.5, 1.0)
		game.draw_line(Vector2(x, c.y + r * 0.85), Vector2(x, c.y + r * 0.85 + stretch), color.darkened(0.2), 5.0)
		game.draw_circle(Vector2(x, c.y + r * 0.85 + stretch), 4.0, color)


static func _orbit(game: Node2D, entry: RTManifestEntry, k: float, color: Color, back: bool) -> void:
	var a: Vector3 = entry.anchor()
	var c := Vector2(a.x, a.y)
	var clock: float = entry.clock
	var tilt := -0.2
	var rx := 160.0
	var ry := 44.0
	for i in range(28):
		var ang: float = clock * 2.6 - float(i) * 0.09
		if (sin(ang) < 0.0) != back:
			continue
		var p: Vector2 = c + Vector2(cos(ang) * rx, sin(ang) * ry).rotated(tilt)
		game.draw_circle(p, 3.0 * (1.0 - float(i) / 28.0), Color(color, 0.5 * k * (1.0 - float(i) / 28.0)))
	var body_ang: float = clock * 2.6
	if (sin(body_ang) < 0.0) == back:
		var p: Vector2 = c + Vector2(cos(body_ang) * rx, sin(body_ang) * ry).rotated(tilt)
		var size: float = 20.0 * (0.85 + 0.15 * sin(body_ang)) * k
		var tex: Variant = entry.layers.get("orbit_body")
		if tex is Texture2D:
			game.draw_texture_rect(tex, Rect2(p - Vector2(size, size), Vector2(size, size) * 2.0), false)
		else:
			RTManifestEntryPresentation.draw_glow(game, p, size * 2.2, Color(color, 0.35 * k))
			game.draw_circle(p, size, Color(0.42, 0.47, 0.58))
			game.draw_circle(p + Vector2(size * 0.25, size * 0.2), size * 0.7, Color(0.28, 0.3, 0.4))
			game.draw_circle(p + Vector2(-size * 0.35, -size * 0.35), size * 0.28, Color(0.85, 0.93, 1.0))
	if back:
		return
	for i in range(5):
		var q: Vector2 = c + Vector2(-150 + 75 * i, -70 + 18 * sin(clock * 1.7 + float(i)))
		game.draw_circle(q, 3.0 + float(i % 2), Color(0.55, 0.6, 0.7, 0.8 * k))


# ================================================================ rosto e corrente (Acorrentada)
static func draw_face(game: Node2D, entry: RTManifestEntry) -> void:
	var tex: Texture2D = entry.prop(ACORRENTADA_IDLE)
	if tex == null:
		return
	var size: Vector2 = FACE_REGION.size * FACE_SCALE
	game.draw_texture_rect_region(tex, Rect2(Vector2(320, 186) - size * 0.5, size), FACE_REGION)
	RTManifestEntryPresentation.draw_vignette(game, Rect2(-60, -120, 760, 600))


static func face_point(canvas: Vector2) -> Vector2:
	var size: Vector2 = FACE_REGION.size * FACE_SCALE
	return Vector2(320, 186) - size * 0.5 + (canvas - FACE_REGION.position) * FACE_SCALE


static func _face_chains(game: Node2D, color: Color, clock: float) -> void:
	for cuff in [CUFF_L, CUFF_R]:
		var start: Vector2 = face_point(cuff)
		var side: float = 1.0 if cuff.x > 128.0 else -1.0
		var pts: Array = []
		for i in range(9):
			pts.append(start + Vector2(side * (8.0 + 10.0 * float(i)), 16.0 * float(i) + 2.0 * sin(clock * 2.0 + float(i))))
		_links(game, pts, color, 0.0, 0.8)


static func _links(game: Node2D, pts: Array, cold: Color, heat: float, scale: float) -> void:
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var mid: Vector2 = (a + b) * 0.5
		var ang: float = (b - a).angle()
		var col: Color = _heat_color(cold, heat)
		var poly: PackedVector2Array = _ellipse(mid, a.distance_to(b) * 0.62, 9.0 * scale * (0.45 if i % 2 else 1.0), ang)
		poly.append(poly[0])
		game.draw_polyline(poly, col.darkened(0.45), 7.0 * scale)
		game.draw_polyline(poly, col, 4.0 * scale)


static func _heat_color(cold: Color, heat: float) -> Color:
	if heat <= 0.0:
		return cold
	if heat < 0.4:
		return cold.lerp(Color(0.62, 0.12, 0.06), heat / 0.4)
	if heat < 0.75:
		return Color(0.62, 0.12, 0.06).lerp(Color(1.0, 0.48, 0.12), (heat - 0.4) / 0.35)
	return Color(1.0, 0.48, 0.12).lerp(Color(1.0, 0.92, 0.66), (heat - 0.75) / 0.25)


## Corrente em close: algema à esquerda, elos atravessando, quebra no meio.
static func _chain_break(game: Node2D, cold: Color, heat: float, k: float, clock: float) -> void:
	var cuff := Vector2(96, 188)
	game.draw_arc(cuff, 54.0, 0.0, TAU, 48, _heat_color(cold, heat * 1.1).darkened(0.35), 26.0)
	game.draw_arc(cuff, 54.0, -1.2, 0.4, 24, Color(1, 1, 1, 0.25), 4.0)
	var left: Array = []
	var right: Array = []
	for i in range(9):
		var x: float = 150.0 + 58.0 * float(i)
		var p := Vector2(x, 188.0 + 10.0 * sin(float(i) * 0.7) + 2.0 * sin(clock * 1.5 + float(i)))
		if i <= 4:
			left.append(p)
		else:
			right.append(p + Vector2(70.0, 34.0) * k)
	var link_heat: float = clampf(heat * 1.25, 0.0, 1.0)
	_links(game, left, cold, link_heat, 2.2)
	if right.size() >= 2:
		_links(game, right, cold, link_heat * (1.0 - 0.3 * k), 2.2)
	var gap: Vector2 = Vector2(left[left.size() - 1]).lerp(right[0], 0.5)
	if k > 0.02:
		var rng := _rng(77)
		for i in range(10):
			var dir := Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 0.6)).normalized()
			var p: Vector2 = gap + dir * k * rng.randf_range(40, 130)
			game.draw_circle(p, 3.0 + 2.0 * rng.randf(), Color(1.0, 0.75, 0.3, 1.0 - k * 0.6))
	RTManifestEntryPresentation.draw_glow(game, gap, 40.0 + 90.0 * heat, Color(1.0, 0.55, 0.18, 0.55 * heat * (1.0 - 0.5 * k)))
	RTManifestEntryPresentation.draw_vignette(game, Rect2(-60, -140, 760, 640))


static func _embers(game: Node2D, c: Vector2, k: float, color: Color, clock: float) -> void:
	var rng := _rng(555)
	for i in range(28):
		var dir := Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, -0.15)).normalized()
		var speed: float = rng.randf_range(0.18, 0.4)
		var life: float = fposmod(clock * speed + rng.randf(), 1.0)
		var p: Vector2 = c + dir * life * rng.randf_range(120, 260) + Vector2(sin(clock * 2.0 + float(i)) * 6.0, 0)
		game.draw_circle(p, 1.5 + 2.0 * rng.randf(), Color(color, k * (1.0 - life)))


static func _ellipse(center: Vector2, rx: float, ry: float, angle: float, n: int = 20) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(n):
		var t: float = TAU * float(i) / float(n)
		out.append(center + Vector2(cos(t) * rx, sin(t) * ry).rotated(angle))
	return out
