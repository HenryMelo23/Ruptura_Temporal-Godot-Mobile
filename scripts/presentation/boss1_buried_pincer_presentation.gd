extends RefCounted

## Desenho da Pinca Enterrada do Caranguejo (boss1_buried_pincer.gd).
## Montinho de areia que segue com anel cor de areia -> anel trava e enche de
## vermelho -> pinca sai do chao e fecha. Usa os quadros de
## assets/sprites/boss1/buried_pincer/ quando existirem (pedido ao Codex em
## .agents/codex_requests/boss1_buried_pincer.md); sem eles, desenha em codigo.

const Pincer := preload("res://scripts/systems/bosses/boss1_buried_pincer.gd")
const DIR := "res://assets/sprites/boss1/buried_pincer/"
const MOUND_FRAMES := 4
const CLAW_FRAMES := 6
const SAND := Color(0.86, 0.68, 0.4)
const SAND_DARK := Color(0.42, 0.28, 0.14)
const WARN := Color(1.0, 0.86, 0.46)
const DANGER := Color(1.0, 0.22, 0.12)
const SHELL := Color(0.52, 0.2, 0.78)
const SHELL_LIGHT := Color(0.86, 0.56, 1.0)

static var _frames: Dictionary = {}


static func frames(prefix: String, count: int) -> Array:
	if _frames.has(prefix):
		return _frames[prefix]
	var out: Array = []
	for i in range(count):
		var path := "%s%s_%d.png" % [DIR, prefix, i]
		if not ResourceLoader.exists(path):
			out.clear()
			break
		out.append(load(path))
	_frames[prefix] = out
	return out


static func draw(game: Node2D, camera: Vector2) -> void:
	var owner = game.early_boss_controller.buried_pincer
	if owner.claws.is_empty():
		return
	var low: bool = game._memory_saver_active()
	for c in owner.claws:
		var p: Vector2 = Vector2(c["pos"]) - camera
		var t: float = float(c["t"])
		match String(c["state"]):
			"emerge":
				_draw_ring(game, p, Pincer.RADIUS * (0.4 + 0.6 * t / Pincer.EMERGE), Color(WARN, 0.5), 2.0)
				_draw_mound(game, p, t / Pincer.EMERGE, game.time_alive, low)
			"follow":
				var pulse := 0.5 + 0.5 * sin(game.time_alive * 9.0)
				game.draw_circle(p, Pincer.RADIUS, Color(WARN, 0.07 + 0.05 * pulse))
				_draw_ring(game, p, Pincer.RADIUS, Color(WARN, 0.55 + 0.3 * pulse), 3.0)
				_draw_mound(game, p, 1.0, game.time_alive, low)
			"lock":
				var k: float = clampf(t / Pincer.LOCK, 0.0, 1.0)
				game.draw_circle(p, Pincer.RADIUS, Color(DANGER, 0.12 + 0.18 * k))
				game.draw_circle(p, Pincer.RADIUS * k, Color(DANGER, 0.22 + 0.2 * k))
				_draw_ring(game, p, Pincer.RADIUS, Color(DANGER, 0.75 + 0.25 * k), 4.0)
				# Pontas da pinca despontando nas bordas, fechando para o centro.
				_draw_tips(game, p, lerpf(Pincer.RADIUS * 1.05, Pincer.RADIUS * 0.75, k), 0.55 + 0.45 * k)
				_draw_mound(game, p, 1.0, game.time_alive, low)
			"snap":
				_draw_snap(game, p, clampf(t / Pincer.SNAP, 0.0, 1.0), bool(c.get("hit", false)), low)


static func _draw_ring(game: Node2D, p: Vector2, r: float, color: Color, width: float) -> void:
	game.draw_arc(p, r, 0.0, TAU, 40, color, width, true)


static func _draw_mound(game: Node2D, p: Vector2, grow: float, time: float, low: bool) -> void:
	var tex: Array = frames("mound", MOUND_FRAMES)
	if not tex.is_empty():
		var frame: Texture2D = tex[int(time * 10.0) % tex.size()]
		var size := Vector2(frame.get_size()) * 0.75 * clampf(grow, 0.2, 1.0)
		game.draw_texture_rect(frame, Rect2(p - Vector2(size.x * 0.5, size.y * 0.7), size), false)
		return
	var g: float = clampf(grow, 0.15, 1.0)
	var wobble := sin(time * 14.0) * 2.0
	game.draw_set_transform(p, 0.0, Vector2(1.0, 0.55))
	game.draw_circle(Vector2.ZERO, 50.0 * g, Color(SAND_DARK, 0.6))
	game.draw_circle(Vector2(0.0, -8.0 + wobble), 38.0 * g, Color(SAND, 0.92))
	game.draw_circle(Vector2(-9.0, -18.0 + wobble), 17.0 * g, Color(1.0, 0.86, 0.6, 0.85))
	# Rachadura com o brilho roxo da carapaca por baixo.
	game.draw_line(Vector2(-18.0, -4.0 + wobble) * g, Vector2(16.0, -12.0 + wobble) * g, Color(SHELL_LIGHT, 0.9), 4.0, true)
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for i in range(4 if low else 9):
		var life := fposmod(time * 1.8 + float(i) * 0.37, 1.0)
		var ang := float(i) * 2.4 + time * 2.0
		var gp := p + Vector2.from_angle(ang) * (20.0 + 34.0 * life) * g + Vector2(0.0, -30.0 * sin(life * PI))
		game.draw_rect(Rect2(gp - Vector2(2.5, 2.5), Vector2(5, 5)), Color(1.0, 0.88, 0.6, (1.0 - life) * 0.9))


static func _draw_tips(game: Node2D, p: Vector2, r: float, alpha: float) -> void:
	for side in [-1.0, 1.0]:
		var base := p + Vector2(side * r, 8.0)
		var tip := p + Vector2(side * r * 0.5, -40.0)
		var pts := PackedVector2Array([base + Vector2(0, 14), base + Vector2(side * 18.0, -12.0), tip, base + Vector2(-side * 14.0, -2.0)])
		game.draw_colored_polygon(pts, Color(SHELL, alpha))
		game.draw_polyline(PackedVector2Array([base + Vector2(side * 12.0, -8.0), tip]), Color(SHELL_LIGHT, alpha), 2.0, true)


static func _draw_snap(game: Node2D, p: Vector2, k: float, hit: bool, low: bool) -> void:
	var fade := 1.0 - smoothstep(0.55, 1.0, k)
	var tex: Array = frames("claw", CLAW_FRAMES)
	if not tex.is_empty():
		var frame: Texture2D = tex[mini(tex.size() - 1, int(k * float(tex.size())))]
		var size := Vector2(frame.get_size()) * 0.8
		game.draw_texture_rect(frame, Rect2(p - Vector2(size.x * 0.5, size.y * 0.875), size), false, Color(1, 1, 1, fade))
	else:
		# Duas laminas da pinca subindo e fechando sobre o centro.
		var rise := smoothstep(0.0, 0.35, k)
		var close := smoothstep(0.15, 0.5, k)
		for side in [-1.0, 1.0]:
			var root := p + Vector2(side * 40.0, 10.0)
			var tip := p + Vector2(side * lerpf(64.0, 6.0, close), -lerpf(16.0, 150.0, rise))
			var mid := root.lerp(tip, 0.5) + Vector2(side * 40.0, 0.0)
			var pts := PackedVector2Array([root + Vector2(-side * 18.0, 0.0), root + Vector2(side * 20.0, 0.0), mid + Vector2(side * 16.0, 0.0), tip, mid - Vector2(side * 10.0, 0.0)])
			game.draw_colored_polygon(pts, Color(SHELL, 0.95 * fade))
			game.draw_polyline(PackedVector2Array([root + Vector2(side * 20.0, 0.0), mid + Vector2(side * 16.0, 0.0), tip]), Color(SHELL_LIGHT, 0.9 * fade), 4.0, true)
			game.draw_circle(root.lerp(mid, 0.5), 5.0, Color(1.0, 0.6, 0.24, 0.9 * fade))
	# Poeira de areia no fechamento.
	var burst := smoothstep(0.2, 1.0, k)
	_draw_ring(game, p, Pincer.RADIUS * (0.7 + 0.5 * burst), Color(DANGER if hit else SAND, 0.7 * fade), 4.0)
	for i in range(5 if low else 12):
		var ang := float(i) * TAU / (5.0 if low else 12.0) + 0.3
		var gp := p + Vector2.from_angle(ang) * (30.0 + 60.0 * burst)
		game.draw_circle(gp, 4.0 * (1.0 - burst) + 1.0, Color(SAND, 0.8 * fade))
