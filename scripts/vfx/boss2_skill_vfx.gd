extends RefCounted
## Desenho das habilidades so de dano do Boss 2 (Estalactites do Palacio e
## Toboga Imperial). So apresentacao: posicoes, raios e tempos vem do ataque em
## `boss_attacks` (autoridade do mundo / snapshot). Usa primitivas; se os quadros
## do Codex existirem (ver `.agents/codex_requests/boss2_toboggan.md` e
## `boss2_icicles.md`), troca o desenho por eles sem mudar nenhum tempo.

const Skills = preload("res://scripts/systems/bosses/boss2_frost_skills.gd")

const INK := Color(0.015, 0.045, 0.12, 0.94)
const ICE := Color(0.22, 0.84, 1.0, 0.95)
const LIGHT := Color(0.9, 1.0, 1.0, 0.98)
const WARNING := Color(1.0, 0.65, 0.22, 0.96)
const WAITING := Color(0.55, 0.82, 1.0, 0.55)
const FALL_TIME := 0.38

const ART_DIR := "res://assets/sprites/boss2_skills/"
const TOBOGGAN_FRAMES := 4
const SHATTER_FRAMES := 4
## Escala dos quadros (canvas 128 px do pinguim, 96x160 da estalactite).
const PENGUIN_DRAW := Vector2(84.0, 84.0)
const ICICLE_DRAW := Vector2(54.0, 90.0)

static var _art: Dictionary = {}


static func _frames(key: String, paths: Array) -> Array:
	if _art.has(key):
		return _art[key]
	var frames: Array = []
	for path in paths:
		if not ResourceLoader.exists(path):
			frames = []
			break
		var tex := load(path) as Texture2D
		if tex == null:
			frames = []
			break
		frames.append(tex)
	_art[key] = frames
	return frames


static func _numbered(prefix: String, count: int) -> Array:
	var out: Array = []
	for i in range(count):
		out.append("%s%d.png" % [prefix, i])
	return out


static func _ellipse(center: Vector2, rx: float, ry: float, segments: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(segments):
		var a := float(i) * TAU / float(segments)
		points.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	return points


# --- Estalactites do Palacio --------------------------------------------------

static func icicle_curtain(g: Node2D, data: Dictionary, camera: Vector2, t: float, low: bool) -> void:
	var age := float(data.get("age", 0.0))
	var radius := float(data.get("radius", Skills.ICICLE_RADIUS))
	var icicles: Array = data.get("icicles", [])
	var first_hit := float(data.get("warn", Skills.ICICLE_WARN))
	var segments := 18 if low else 30
	var icicle_frames := _frames("icicle", [ART_DIR + "icicles/icicle_0.png"])
	var shatter := _frames("shatter", _numbered(ART_DIR + "icicles/shatter_", SHATTER_FRAMES))
	for icicle_value in icicles:
		var icicle: Dictionary = icicle_value
		var p: Vector2 = Vector2(icicle.get("pos", Vector2.ZERO)) - camera
		var hit_time := Skills.icicle_hit_time(data, icicle)
		if age >= hit_time:
			var since := age - hit_time
			if since < 0.48:
				g.Boss2VFX.impact(g, p, radius, since, low)
			if not shatter.is_empty() and since < 0.4:
				var frame := clampi(int(since / 0.1), 0, shatter.size() - 1)
				g.draw_texture_rect(shatter[frame], Rect2(p - Vector2(48, 60), Vector2(96, 96)), false)
			else:
				# Toco de gelo partido: marca onde ja e seguro pisar.
				var fade := clampf(1.0 - (since - 0.3) / 0.6, 0.0, 1.0)
				if fade > 0.0:
					g.draw_circle(p, radius * 0.5, Color(0.72, 0.94, 1.0, 0.16 * fade))
					for k in range(3):
						var d := Vector2.from_angle(float(icicle.get("phase", 0.0)) + float(k) * 2.1)
						g.Boss2VFX.crystal(g, p + d * radius * 0.28, Vector2.UP.rotated(d.x * 0.5), 7.0, 0.7 * fade)
			continue
		# Proxima leva a cair = ambar; leva seguinte = azul claro (ainda segura).
		var next_wave := age >= first_hit or int(icicle.get("wave", 0)) == 0
		var progress := clampf(age / maxf(0.01, hit_time), 0.0, 1.0)
		var shadow_alpha := 0.12 + 0.34 * progress
		g.draw_circle(p, radius, Color(0.03, 0.05, 0.12, shadow_alpha if next_wave else 0.1))
		if next_wave:
			g.draw_circle(p, radius * (0.25 + 0.6 * progress), Color(0.02, 0.04, 0.1, 0.22 + 0.2 * progress))
			g.draw_arc(p, radius, 0.0, TAU, segments, INK, 6.0)
			g.draw_arc(p, radius, 0.0, TAU, segments, WARNING, 2.5)
			g.draw_arc(p, maxf(3.0, radius - 6.0), -PI * 0.5, -PI * 0.5 + TAU * progress, segments, LIGHT, 2.0)
		else:
			# Tracejado: "essa cai depois".
			for k in range(8):
				var a0 := float(k) * TAU / 8.0 + t * 0.6
				g.draw_arc(p, radius, a0, a0 + TAU / 16.0, 4, WAITING, 2.0)
		var left := hit_time - age
		if left < FALL_TIME:
			var k := clampf(left / FALL_TIME, 0.0, 1.0)
			var head := p - Vector2(0, 300.0 * pow(k, 0.8))
			if not icicle_frames.is_empty():
				g.draw_texture_rect(icicle_frames[0], Rect2(head - Vector2(ICICLE_DRAW.x * 0.5, ICICLE_DRAW.y), ICICLE_DRAW), false)
			else:
				g.draw_line(head - Vector2(0, 46), head - Vector2(0, 10), Color(ICE, 0.35), 9.0)
				g.Boss2VFX.crystal(g, head - Vector2(0, 18), Vector2.DOWN, 22.0)


# --- Toboga Imperial ------------------------------------------------------------

static func toboggan(g: Node2D, data: Dictionary, camera: Vector2, t: float, low: bool) -> void:
	var age := float(data.get("age", 0.0))
	var half := float(data.get("half_width", Skills.TOBOGGAN_HALF_WIDTH))
	var viewport: Vector2 = g.get_viewport_rect().size
	var sliders: Array = data.get("sliders", [])
	for slider_value in sliders:
		var slider: Dictionary = slider_value
		var dir := Vector2(slider.get("dir", Vector2.RIGHT))
		var a: Vector2 = Vector2(slider.get("a", Vector2.ZERO)) - camera
		var length := float(slider.get("length", 0.0))
		var b := a + dir * length
		var launch := Skills.slider_launch_age(data, slider)
		var head_world := Skills.slider_head(data, slider, age)
		if age > launch and not head_world.is_finite():
			continue
		var imminent := launch - age <= 1.05
		var side := dir.orthogonal() * half
		var from := a if not head_world.is_finite() else head_world - camera
		# Faixa: do pinguim (ou da entrada) ate a saida.
		g.draw_line(from, b, Color(0.02, 0.07, 0.14, 0.26 if imminent else 0.12), half * 2.0)
		if imminent:
			g.draw_line(from, b, Color(1.0, 0.62, 0.22, 0.08 + 0.06 * sin(t * 10.0)), half * 2.0)
		var border := WARNING if imminent else WAITING
		for s in [-1.0, 1.0]:
			g.draw_line(from + side * s, b + side * s, Color(INK, border.a * 0.8), 5.0)
			g.draw_line(from + side * s, b + side * s, border, 2.0)
		# Divisas andando no sentido da descida.
		var chevrons := 4 if low else 7
		var visible_len := from.distance_to(b)
		for i in range(chevrons):
			var d := fposmod(float(i) * visible_len / float(chevrons) + t * 260.0, maxf(1.0, visible_len))
			var c := from + dir * d
			var w := half * 0.55
			var tip := c + dir * 10.0
			g.draw_polyline(PackedVector2Array([c - dir * 6.0 + dir.orthogonal() * w, tip, c - dir * 6.0 - dir.orthogonal() * w]), Color(border, 0.75), 3.0)
		if not head_world.is_finite():
			# Pinguim esperando na borda da tela, de onde vai sair.
			var entry := a
			entry.x = clampf(entry.x, 34.0, viewport.x - 34.0) if absf(dir.x) > 0.5 else entry.x
			entry.y = clampf(entry.y, 34.0, viewport.y - 34.0) if absf(dir.y) > 0.5 else entry.y
			var wobble := sin(t * 9.0 + float(slider.get("phase", 0.0))) * 3.0
			penguin(g, entry + dir.orthogonal() * wobble, dir, t, 0.55 + (0.4 if imminent else 0.0), low)
			continue
		var head := head_world - camera
		# Rastro de neve atras da barriga.
		for k in range(3 if low else 6):
			var back := head - dir * (Skills.TOBOGGAN_BODY + 10.0 + float(k) * 16.0)
			var jitter := dir.orthogonal() * sin(t * 23.0 + float(k) * 1.7) * 9.0
			g.draw_circle(back + jitter, 6.0 - float(k) * 0.7, Color(0.92, 0.98, 1.0, 0.55 - float(k) * 0.08))
		penguin(g, head, dir, t, 1.0, low)


## Soldado pinguim de barriga no gelo. `p` = ponta do bico (frente do corpo).
static func penguin(g: Node2D, p: Vector2, dir: Vector2, t: float, alpha: float, low: bool) -> void:
	# Desenhado 1,35x (o corpo cobre a capsula de dano) e com contorno claro para
	# nao sumir no gelo escuro.
	const K := 1.35
	var frames := _toboggan_frames(dir)
	if not frames.is_empty():
		var frame: Texture2D = frames[int(t * 12.0) % frames.size()]
		var flip := dir.x < -0.5
		var center := p - dir * Skills.TOBOGGAN_BODY * 0.5
		g.draw_set_transform(center, 0.0, Vector2(-1.0 if flip else 1.0, 1.0))
		g.draw_texture_rect(frame, Rect2(-PENGUIN_DRAW * 0.5, PENGUIN_DRAW), false, Color(1, 1, 1, alpha))
		g.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var fwd := dir * K
	var side := dir.orthogonal() * K
	var body_c := p - fwd * 17.0
	var body := PackedVector2Array()
	var segments := 10 if low else 16
	for i in range(segments):
		var a := float(i) * TAU / float(segments)
		body.append(body_c + fwd * cos(a) * 22.0 + side * sin(a) * 14.0)
	g.draw_colored_polygon(body, Color(0.06, 0.08, 0.17, alpha))
	# Barriga branca aparecendo de lado.
	var belly := PackedVector2Array()
	for i in range(segments):
		var a := float(i) * TAU / float(segments)
		belly.append(body_c + side * 4.0 + fwd * cos(a) * 15.0 + side * sin(a) * 7.0)
	g.draw_colored_polygon(belly, Color(0.9, 0.96, 1.0, alpha))
	# Asas para tras.
	for s in [-1.0, 1.0]:
		var base: Vector2 = body_c + side * s * 12.0
		g.draw_colored_polygon(PackedVector2Array([base + fwd * 6.0, base - fwd * 6.0, base + side * s * 8.0 - fwd * 16.0]), Color(0.04, 0.06, 0.13, alpha))
	# Faixa imperial dourada.
	g.draw_line(body_c - fwd * 3.0 + side * 13.0, body_c - fwd * 3.0 - side * 13.0, Color(1.0, 0.8, 0.28, alpha), 3.0)
	body.append(body[0])
	g.draw_polyline(body, Color(LIGHT, alpha * 0.85), 5.0, not low)
	g.draw_polyline(body, Color(INK, alpha), 2.2, not low)
	# Cabeca, olho e bico laranja.
	g.draw_circle(p - fwd * 3.0, 8.5 * K, Color(0.05, 0.07, 0.15, alpha))
	g.draw_circle(p - fwd * 3.0 + side * 3.5, 2.6 * K, Color(1.0, 1.0, 1.0, alpha))
	g.draw_colored_polygon(PackedVector2Array([p + fwd * 9.0, p + side * 3.5, p - side * 3.5]), Color(1.0, 0.58, 0.14, alpha))
	# Patinhas atras.
	for s in [-1.0, 1.0]:
		g.draw_circle(body_c - fwd * 21.0 + side * s * 5.0, 3.0 * K, Color(1.0, 0.58, 0.14, alpha))


static func _toboggan_frames(dir: Vector2) -> Array:
	var facing := "right"
	if absf(dir.y) > 0.5:
		facing = "down" if dir.y > 0.0 else "up"
	return _frames("toboggan_" + facing, _numbered(ART_DIR + "toboggan/slide_%s_" % facing, TOBOGGAN_FRAMES))
