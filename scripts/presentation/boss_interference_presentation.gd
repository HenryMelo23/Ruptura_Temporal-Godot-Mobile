extends RefCounted
## Desenho da Interferencia do chefe (so apresentacao; a regra mora em
## scripts/systems/bosses/boss_interference_*.gd). Tudo em formas simples e
## baratas: anel grosso para a agua, quadrilateros para sombra/faixas, linhas
## para o vento. O aviso e o dano usam as mesmas coordenadas do owner.
## - draw_world: agua, sombra do ponteiro, golpes no chao (antes dos inimigos).
## - draw_screen: vinheta dos avisos, vento na tela, olhos no escuro (fase 9).

const Fields := preload("res://scripts/systems/bosses/boss_interference_fields.gd")
const Strikes := preload("res://scripts/systems/bosses/boss_interference_strikes.gd")
## Quadros do Codex (fallback = desenho em codigo abaixo).
const Art := preload("res://scripts/presentation/boss_interference_art.gd")
const FENIX_FLY := "res://assets/sprites/boss7_fenix/fenix_fly_0%d.png"
const WATER := Color(0.16, 0.5, 0.86)
const FOAM := Color(0.86, 0.97, 1.0)
const SHADOW := Color(0.08, 0.05, 0.02)

static var _tex: Dictionary = {}


static func _texture(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = load(path) if ResourceLoader.exists(path) else null
	return _tex[path]


static func _ctl(game: Node2D):
	var manager = game.get("enemy_manager")
	return manager.interference if manager != null else null


static func draw_world(game: Node2D, camera: Vector2) -> void:
	var c = _ctl(game)
	if c == null or not c.running():
		return
	Art.warm(int(c.phase()))
	var t: float = float(game.time_alive)
	match int(c.phase()):
		1:
			_draw_tide(game, c, camera, t)
		8:
			_draw_gnomon(game, c, camera, t)
		_:
			for h in c.hazards:
				_draw_hazard(game, c, h, camera, t)


static func draw_screen(game: Node2D, viewport: Vector2, camera: Vector2) -> void:
	var c = _ctl(game)
	if c == null or c.paused or c.ended or not c.PHASES.has(int(c.phase())):
		return
	var t: float = float(game.time_alive)
	var col: Color = c.color()
	var pulse: float = maxf(float(c.alert_timer) / float(c.ALERT_TIME), float(c.step_flash) / 1.6 * 0.6)
	if pulse > 0.0:
		var a: float = clampf(pulse, 0.0, 1.0) * (0.55 + 0.45 * sin(t * 9.0))
		for i in range(4):
			var w: float = 10.0 + float(i) * 12.0
			var ca := Color(col, 0.16 * a * float(4 - i) / 4.0)
			game.draw_rect(Rect2(0, 0, viewport.x, w), ca)
			game.draw_rect(Rect2(0, viewport.y - w, viewport.x, w), ca)
			game.draw_rect(Rect2(0, 0, w, viewport.y), ca)
			game.draw_rect(Rect2(viewport.x - w, 0, w, viewport.y), ca)
	if not c.running():
		return
	match int(c.phase()):
		2:
			_draw_wind(game, c, viewport, camera, t)
		9:
			_draw_eyes(game, c, viewport, t)


# ------------------------------------------------------------ mare (1)
static func _draw_tide(game: Node2D, c, camera: Vector2, t: float) -> void:
	var center: Vector2 = Vector2(c.tide_center) - camera
	var r: float = float(c.tide_radius)
	var vp: Vector2 = game.get_viewport_rect().size
	var far := 0.0
	for corner in [Vector2.ZERO, Vector2(vp.x, 0.0), Vector2(0.0, vp.y), vp]:
		far = maxf(far, center.distance_to(corner))
	var near: float = maxf(0.0, center.distance_to(center.clamp(Vector2.ZERO, vp)))
	if far > r:
		var w: float = far - r + 60.0
		game.draw_arc(center, r + w * 0.5, 0.0, TAU, 128, Color(WATER, 0.42), w)
		game.draw_arc(center, r + 22.0, 0.0, TAU, 128, Color(0.5, 0.82, 1.0, 0.28), 44.0)
		for k in range(4):
			var rr: float = r + 70.0 + fposmod(float(k) * 90.0 - t * 26.0, 360.0)
			if rr < far:
				game.draw_arc(center, rr, 0.0, TAU, 96, Color(FOAM, 0.16), 3.0)
		Art.draw_tide_claws(game, c, camera, func(pos: Vector2) -> bool: return Fields.in_tide(c, pos), t)
		var foam: float = 0.72 + 0.22 * sin(t * 3.2)
		game.draw_arc(center, r, 0.0, TAU, 128, Color(FOAM, foam), 5.0)
		Art.draw_tide_crest(game, center, r, vp, t)
	# Proxima linha da mare (ultimos 15 s do minuto): aviso tracejado.
	var elapsed: float = float(game._phase_elapsed_time())
	var sec: float = fposmod(elapsed - float(c.START_TIME), float(c.STEP_TIME))
	var next_r: float = lerpf(float(c.tide_full), Fields.TIDE_MIN_RADIUS, clampf(float(int(c.level) + 2) / float(Fields.TIDE_STEPS), 0.0, 1.0))
	if sec >= 45.0 and next_r < r - 4.0 and far > next_r and near < next_r + 4.0:
		var blink: float = 0.62 + 0.3 * sin(t * 6.0)
		var segs := 48
		for i in range(segs):
			if i % 2 == 0:
				var a0: float = TAU * float(i) / float(segs) + t * 0.05
				game.draw_arc(center, next_r, a0, a0 + TAU / float(segs), 6, Color(WATER, blink * 0.7), 7.0)
				game.draw_arc(center, next_r, a0, a0 + TAU / float(segs), 6, Color(FOAM, blink), 4.0)
	if bool(c.in_water):
		var feet: Vector2 = Vector2(game.player_pos) - camera + Vector2(0, 22)
		if Art.draw_tide_wade(game, feet, t):
			return
		game.draw_set_transform(feet, 0.0, Vector2(1.0, 0.4))
		for k in range(2):
			var rk: float = 22.0 + fposmod(t * 30.0 + float(k) * 16.0, 32.0)
			game.draw_arc(Vector2.ZERO, rk, 0.0, TAU, 28, Color(FOAM, 0.7 * (1.0 - (rk - 22.0) / 32.0)), 2.5)
		game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ------------------------------------------------------------ ponteiro (8)
static func _draw_gnomon(game: Node2D, c, camera: Vector2, t: float) -> void:
	var center: Vector2 = Vector2(c.tide_center) - camera
	var half: float = Fields.gnomon_width(int(c.level)) * 0.5
	for a in Fields.gnomon_angles(c):
		var dir := Vector2.from_angle(a)
		var lead: Vector2 = -dir.orthogonal()
		var p1: Vector2 = center + dir * Fields.GNOMON_LENGTH
		var body := PackedVector2Array([center - lead * half, center + lead * half, p1 + lead * half, p1 - lead * half])
		game.draw_colored_polygon(body, Color(SHADOW, 0.42))
		var ahead := PackedVector2Array([center + lead * half, center + lead * (half + 70.0), p1 + lead * (half + 70.0), p1 + lead * half])
		game.draw_colored_polygon(ahead, Color(1.0, 0.84, 0.36, 0.08 + 0.04 * sin(t * 6.0)))
		game.draw_line(center + lead * half, p1 + lead * half, Color(1.0, 0.84, 0.36, 0.85), 3.0)
		game.draw_line(center - lead * half, p1 - lead * half, Color(1.0, 0.84, 0.36, 0.3), 2.0)
	game.draw_arc(center, 46.0, 0.0, TAU, 40, Color(1.0, 0.84, 0.36, 0.6), 3.0)
	if float(c.slow_timer) > 0.0:
		var feet: Vector2 = Vector2(game.player_pos) - camera + Vector2(0, 20)
		var k: float = clampf(float(c.slow_timer) / Fields.GNOMON_SLOW_TIME, 0.0, 1.0)
		game.draw_arc(feet, 30.0, -PI * 0.5, -PI * 0.5 + TAU * k, 28, Color(1.0, 0.84, 0.36, 0.9), 3.0)
		game.draw_line(feet, feet + Vector2.from_angle(t * 1.2) * 22.0, Color(1.0, 0.84, 0.36, 0.9), 2.0)


# ------------------------------------------------------------ golpes
static func _draw_hazard(game: Node2D, c, h: Dictionary, camera: Vector2, t: float) -> void:
	var col: Color = c.color()
	var age: float = float(h.get("age", 0.0))
	match String(h["kind"]):
		"ritual":
			_draw_ritual(game, h, Vector2(h["pos"]) - camera, age, col, t)
		"tongue":
			_draw_tongue(game, h, camera, age, col)
		"acid":
			_draw_acid(game, h, Vector2(h["pos"]) - camera, age, col)
		"acid_pool":
			var p: Vector2 = Vector2(h["pos"]) - camera
			var fade: float = clampf(float(h["life"]) / 0.6, 0.0, 1.0)
			var r: float = float(h["radius"])
			game.draw_set_transform(p, 0.0, Vector2(1.0, 0.6))
			game.draw_circle(Vector2.ZERO, r, Color(0.55, 0.85, 0.08, 0.3 * fade))
			game.draw_arc(Vector2.ZERO, r, 0.0, TAU, 28, Color(0.85, 1.0, 0.25, 0.7 * fade), 2.5)
			game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			for i in range(2):
				var b: float = fposmod(t * 1.4 + float(i) * 0.5, 1.0)
				game.draw_circle(p + Vector2((float(i) - 0.5) * r * 0.8, -b * 10.0), 3.0 + 2.0 * b, Color(0.9, 1.0, 0.4, 0.55 * (1.0 - b) * fade))
		"fire":
			_draw_fire(game, h, camera, age, t)
		"spot":
			_draw_spot(game, h, camera, age, t)


static func _draw_ritual(game: Node2D, h: Dictionary, p: Vector2, age: float, col: Color, t: float) -> void:
	var r: float = float(h["radius"])
	if not bool(h["fired"]):
		var k: float = clampf(age / Strikes.RITUAL_WARN, 0.0, 1.0)
		if Art.draw_ritual_circle(game, p, r, k):
			# Contagem continua em codigo: o arco e a leitura do tempo restante.
			game.draw_set_transform(p, 0.0, Vector2(1.0, 0.62))
			game.draw_arc(Vector2.ZERO, r + 8.0, -PI * 0.5, -PI * 0.5 + TAU * k, 40, Color(1.0, 1.0, 0.8, 0.9), 4.0)
			game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			return
		game.draw_set_transform(p, 0.0, Vector2(1.0, 0.62))
		game.draw_circle(Vector2.ZERO, r, Color(col, 0.1 + 0.22 * k))
		game.draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(col, 0.55 + 0.4 * k), 3.0)
		game.draw_arc(Vector2.ZERO, r + 8.0, -PI * 0.5, -PI * 0.5 + TAU * k, 40, Color(1.0, 1.0, 0.8, 0.9), 4.0)
		var star := PackedVector2Array()
		var spin: float = float(h["spin"]) + t * 0.8
		for i in range(6):
			star.append(Vector2.from_angle(spin + float((i * 2) % 5) * TAU / 5.0) * r * 0.78)
		game.draw_polyline(star, Color(col, 0.5 + 0.4 * k), 2.0)
		game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var b: float = clampf((age - Strikes.RITUAL_WARN) / Strikes.RITUAL_FADE, 0.0, 1.0)
	if Art.draw_ritual_burst(game, p, r, b):
		return
	game.draw_set_transform(p, 0.0, Vector2(1.0, 0.62))
	game.draw_circle(Vector2.ZERO, r * (0.7 + 0.5 * b), Color(0.35, 0.7, 0.2, 0.42 * (1.0 - b)))
	game.draw_arc(Vector2.ZERO, r * (0.9 + 0.6 * b), 0.0, TAU, 40, Color(col, 0.9 * (1.0 - b)), 5.0)
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _draw_tongue(game: Node2D, h: Dictionary, camera: Vector2, age: float, col: Color) -> void:
	var origin: Vector2 = Vector2(h["origin"]) - camera
	var dir: Vector2 = Vector2(h["dir"])
	var length: float = float(h["len"])
	var half: float = float(h["width"]) * 0.5
	var o: Vector2 = dir.orthogonal()
	var end: Vector2 = origin + dir * length
	var warn: float = float(h["warn"])
	if age < warn:
		var k: float = clampf(age / warn, 0.0, 1.0)
		var blink: float = 0.5 + 0.5 * sin(age * (10.0 + 16.0 * k))
		game.draw_colored_polygon(PackedVector2Array([origin - o * half, origin + o * half, end + o * half, end - o * half]), Color(col, 0.08 + 0.14 * k))
		var edge := Color(1.0, 0.82, 0.96, 0.5 + 0.45 * blink)
		game.draw_line(origin + o * half, end + o * half, edge, 3.0)
		game.draw_line(origin - o * half, end - o * half, edge, 3.0)
		game.draw_line(origin, end, Color(1.0, 1.0, 1.0, 0.12 + 0.3 * k * blink), 2.0)
		return
	var s: float = clampf((age - warn) / Strikes.TONGUE_STRIKE, 0.0, 1.0)
	var reach: float = length * sin(s * PI)
	var tip: Vector2 = origin + dir * reach
	var segment: Texture2D = _runtime_texture(game, "boss4_tongue_segment")
	var tip_tex: Texture2D = _runtime_texture(game, "boss4_tongue_tip")
	if segment == null or tip_tex == null:
		game.draw_line(origin, tip, Color(0.62, 0.12, 0.3, 0.95), half * 2.0)
		game.draw_line(origin, tip, Color(0.98, 0.45, 0.6, 0.95), half * 1.3)
		game.draw_circle(tip, half * 1.2, Color(0.98, 0.45, 0.6, 0.95))
		return
	# Arte da lingua do Nexo (boss4_rework), na espessura da area de acerto.
	var thick: float = half * 2.0
	var tex_size: Vector2 = segment.get_size()
	var scale: float = thick / maxf(1.0, tex_size.y)
	var piece: float = tex_size.x * scale
	game.draw_set_transform(origin, dir.angle(), Vector2.ONE)
	var x := 0.0
	while x < reach:
		var w: float = minf(piece, reach - x)
		game.draw_texture_rect_region(segment, Rect2(x, -thick * 0.5, w, thick), Rect2(0.0, 0.0, w / scale, tex_size.y))
		x += piece
	var tip_size: float = thick * 1.9
	game.draw_texture_rect(tip_tex, Rect2(Vector2(reach - tip_size * 0.2, -tip_size * 0.5), Vector2(tip_size, tip_size)), false)
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _runtime_texture(game: Node2D, key: String) -> Texture2D:
	if not game.textures.has(key):
		game._ensure_runtime_texture(key)
	return game.textures.get(key) as Texture2D


static func _draw_acid(game: Node2D, h: Dictionary, p: Vector2, age: float, col: Color) -> void:
	var r: float = float(h["radius"])
	if not bool(h["fired"]):
		var k: float = clampf(age / Strikes.ACID_FALL, 0.0, 1.0)
		game.draw_set_transform(p, 0.0, Vector2(1.0, 0.5))
		game.draw_circle(Vector2.ZERO, lerpf(10.0, r, k), Color(0.05, 0.12, 0.02, 0.28 + 0.3 * k))
		game.draw_arc(Vector2.ZERO, r, 0.0, TAU, 28, Color(col, 0.35 + 0.4 * k), 2.0)
		game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var drop: Vector2 = p - Vector2(0, 420.0 * (1.0 - k))
		game.draw_line(drop - Vector2(0, 34), drop, Color(0.85, 1.0, 0.3, 0.45), 4.0)
		game.draw_circle(drop, 8.0, Color(0.75, 1.0, 0.2, 0.95))
		return
	var b: float = clampf((age - Strikes.ACID_FALL) / Strikes.ACID_SPLASH, 0.0, 1.0)
	game.draw_set_transform(p, 0.0, Vector2(1.0, 0.5))
	game.draw_arc(Vector2.ZERO, r * (0.6 + 0.7 * b), 0.0, TAU, 28, Color(0.85, 1.0, 0.3, 0.9 * (1.0 - b)), 4.0)
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for i in range(5):
		var a: float = -PI * 0.1 - float(i) * PI * 0.2
		game.draw_circle(p + Vector2.from_angle(a) * (14.0 + 30.0 * b), 4.0 * (1.0 - b), Color(0.85, 1.0, 0.3, 0.9))


static func _draw_fire(game: Node2D, h: Dictionary, camera: Vector2, age: float, t: float) -> void:
	var center: Vector2 = Vector2(h["center"]) - camera
	var dir: Vector2 = Vector2(h["dir"])
	var o: Vector2 = dir.orthogonal()
	var half_len: float = float(h["len"]) * 0.5
	var half: float = float(h["width"]) * 0.5
	var a: Vector2 = center - dir * half_len
	var b: Vector2 = center + dir * half_len
	var quad := PackedVector2Array([a - o * half, a + o * half, b + o * half, b - o * half])
	if age < Strikes.FIRE_WARN:
		var k: float = clampf(age / Strikes.FIRE_WARN, 0.0, 1.0)
		game.draw_colored_polygon(quad, Color(1.0, 0.5, 0.12, 0.1 + 0.12 * k))
		game.draw_line(a + o * half, b + o * half, Color(1.0, 0.62, 0.2, 0.75), 2.0)
		game.draw_line(a - o * half, b - o * half, Color(1.0, 0.62, 0.2, 0.75), 2.0)
		var bird: Vector2 = center + dir * lerpf(-half_len, half_len, k)
		var tex: Texture2D = _texture(FENIX_FLY % (1 + int(t * 10.0) % 4))
		if Art.draw_phoenix_shadow(game, bird, dir, t):
			pass
		elif tex != null:
			var size := Vector2(340.0, 340.0 * float(tex.get_height()) / maxf(1.0, float(tex.get_width())))
			game.draw_set_transform(bird, dir.angle() + PI * 0.5, Vector2.ONE)
			game.draw_texture_rect(tex, Rect2(-size * 0.5, size), false, Color(0.06, 0.02, 0.0, 0.6))
			game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			game.draw_set_transform(bird, dir.angle(), Vector2(1.0, 0.45))
			game.draw_circle(Vector2.ZERO, 90.0, Color(0.0, 0.0, 0.0, 0.3))
			game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var fade: float = clampf(float(h["life"]) / 0.6, 0.0, 1.0)
	var flick: float = 0.85 + 0.15 * sin(t * 17.0 + center.x * 0.01)
	game.draw_colored_polygon(quad, Color(0.85, 0.2, 0.04, 0.34 * fade * flick))
	if Art.draw_fire_strip(game, a, dir, float(h["len"]), float(h["width"]), age - Strikes.FIRE_WARN, float(h["life"]), game.get_viewport_rect().size, t):
		return
	var inner := PackedVector2Array([a - o * half * 0.45, a + o * half * 0.45, b + o * half * 0.45, b - o * half * 0.45])
	game.draw_colored_polygon(inner, Color(1.0, 0.62, 0.12, 0.3 * fade * flick))
	game.draw_line(a + o * half, b + o * half, Color(1.0, 0.4, 0.1, 0.8 * fade), 2.5)
	game.draw_line(a - o * half, b - o * half, Color(1.0, 0.4, 0.1, 0.8 * fade), 2.5)
	var step := 70.0
	var n: int = int(float(h["len"]) / step)
	for i in range(n):
		var p: Vector2 = a + dir * (float(i) * step + 35.0) + o * sin(float(i) * 1.7) * half * 0.5
		var hgt: float = 14.0 + 10.0 * sin(t * 9.0 + float(i) * 2.1)
		game.draw_colored_polygon(PackedVector2Array([p + Vector2(-7, 0), p + Vector2(7, 0), p + Vector2(0, -hgt)]), Color(1.0, 0.78, 0.25, 0.7 * fade))


static func _draw_spot(game: Node2D, h: Dictionary, camera: Vector2, age: float, t: float) -> void:
	var p: Vector2 = Vector2(h["pos"]) - camera
	var origin: Vector2 = Vector2(h["origin"]) - camera
	var r: float = float(h["radius"])
	var state: String = String(h["state"])
	if state == "boom":
		var b: float = clampf(age / Strikes.SPOT_BOOM, 0.0, 1.0)
		game.draw_circle(p, r * (0.6 + 0.5 * b), Color(1.0, 0.85, 0.5, 0.5 * (1.0 - b)))
		game.draw_arc(p, r * (0.8 + 0.7 * b), 0.0, TAU, 36, Color(1.0, 0.55, 0.2, 0.95 * (1.0 - b)), 6.0)
		return
	var o: Vector2 = (p - origin).normalized().orthogonal()
	game.draw_colored_polygon(PackedVector2Array([origin, p + o * r, p - o * r]), Color(1.0, 0.86, 0.5, 0.12))
	game.draw_set_transform(p, 0.0, Vector2(1.0, 0.62))
	if state == "lock":
		var blink: float = 0.5 + 0.5 * sin(t * 18.0)
		game.draw_circle(Vector2.ZERO, r, Color(1.0, 0.25, 0.3, 0.18 + 0.18 * blink))
		game.draw_arc(Vector2.ZERO, r, 0.0, TAU, 36, Color(1.0, 0.3, 0.35, 0.95), 4.0)
		game.draw_line(Vector2(-r * 0.5, 0), Vector2(r * 0.5, 0), Color(1.0, 0.3, 0.35, 0.8), 2.0)
		game.draw_line(Vector2(0, -r * 0.5), Vector2(0, r * 0.5), Color(1.0, 0.3, 0.35, 0.8), 2.0)
	else:
		game.draw_circle(Vector2.ZERO, r, Color(1.0, 0.9, 0.6, 0.22))
		game.draw_arc(Vector2.ZERO, r, 0.0, TAU, 36, Color(1.0, 0.86, 0.5, 0.8), 2.5)
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ------------------------------------------------------------ tela
static func _draw_wind(game: Node2D, c, viewport: Vector2, camera: Vector2, t: float) -> void:
	var dir: Vector2 = Vector2(c.wind_dir)
	var force: float = float(c.wind_force)
	var count: int = 14 + 4 * int(c.level)
	var travel: float = maxf(120.0, force * 3.2) * t
	var span: Vector2 = viewport + Vector2(200, 200)
	for i in range(count):
		var seed_pos := Vector2(fposmod(float(i) * 397.0, span.x), fposmod(float(i) * 233.0 + float(i * i) * 17.0, span.y))
		var p: Vector2 = Vector2(fposmod(seed_pos.x + dir.x * travel * (0.8 + 0.05 * float(i % 5)), span.x), fposmod(seed_pos.y + dir.y * travel * (0.8 + 0.05 * float(i % 5)), span.y)) - Vector2(100, 100)
		var length: float = 60.0 + 0.3 * force + float(i % 3) * 18.0
		if Art.draw_wind_gust(game, p, dir, length * 2.2, t + float(i) * 0.23, 0.55 + 0.15 * float(i % 3)):
			continue
		game.draw_line(p - dir * length + Vector2(0, 2), p + Vector2(0, 2), Color(0.1, 0.2, 0.32, 0.22), 3.0)
		game.draw_line(p - dir * length, p, Color(0.94, 0.98, 1.0, 0.4 + 0.15 * float(i % 3)), 3.0)
	var center: Vector2 = Vector2(game.player_pos) - camera
	if not Art.draw_wind_arrow(game, center + dir * 100.0, dir, t, Color(1, 1, 1, 0.9)):
		_draw_wind_arrow(game, center, dir, 0.85)
	if float(c.wind_turn) > 0.0:
		var next: Vector2 = Vector2(c.wind_next)
		var blink: float = 0.5 + 0.5 * sin(t * 16.0)
		var k: float = 1.0 - float(c.wind_turn) / Fields.WIND_TURN_WARN
		var edge_dist: float = minf(absf(viewport.x * 0.5 / maxf(0.01, absf(next.x))), absf(viewport.y * 0.5 / maxf(0.01, absf(next.y))))
		Art.draw_wind_breath(game, viewport * 0.5 - next * edge_dist, next, k)
		if not Art.draw_wind_arrow(game, center + next * 100.0, next, t, Color(1.0, 0.95, 0.4, 0.4 + 0.6 * blink)):
			_draw_wind_arrow(game, center, next, 0.4 + 0.6 * blink, Color(1.0, 0.95, 0.4))


static func _draw_wind_arrow(game: Node2D, center: Vector2, dir: Vector2, alpha: float, col: Color = Color(0.9, 0.97, 1.0)) -> void:
	var o: Vector2 = dir.orthogonal()
	for k in range(3):
		var base: Vector2 = center + dir * (74.0 + float(k) * 22.0)
		var pts := PackedVector2Array([base - dir * 14.0 + o * 17.0, base, base - dir * 14.0 - o * 17.0])
		var a: float = alpha * (0.55 + 0.22 * float(k))
		game.draw_polyline(pts, Color(0.05, 0.12, 0.22, a * 0.7), 9.0)
		game.draw_polyline(pts, Color(col, a), 5.0)


static func _draw_eyes(game: Node2D, c, viewport: Vector2, t: float) -> void:
	var pairs: int = mini(8, 2 + int(c.level))
	for i in range(pairs):
		var side: int = i % 4
		var u: float = fposmod(float(i) * 0.37 + 0.13, 1.0)
		var p: Vector2
		match side:
			0:
				p = Vector2(viewport.x * u, 26.0)
			1:
				p = Vector2(viewport.x - 26.0, viewport.y * u)
			2:
				p = Vector2(viewport.x * u, viewport.y - 26.0)
			_:
				p = Vector2(26.0, viewport.y * u)
		var open: float = clampf(sin(t * 0.9 + float(i) * 1.9) * 3.0, 0.0, 1.0)
		if open <= 0.05:
			continue
		for s in [-1.0, 1.0]:
			game.draw_set_transform(p + Vector2(s * 9.0, 0), 0.0, Vector2(1.0, open * 0.55))
			game.draw_circle(Vector2.ZERO, 4.5, Color(1.0, 0.16, 0.2, 0.75))
			game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
