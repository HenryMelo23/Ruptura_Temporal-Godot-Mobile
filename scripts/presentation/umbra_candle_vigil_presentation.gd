class_name RTUmbraCandleVigilPresentation
extends RefCounted

## Desenho da Vigilia das Velas (RTUmbraCandleVigil). Somente leitura.
## Usa os quadros de assets/sprites/umbra_vigil/ (pedido ao Codex em
## .agents/codex_requests/umbra_candle_vigil_frames.md); enquanto eles nao
## existem, desenha um fallback simples com a mesma leitura:
##  - velas apagadas espalhadas pelo mapa (nascem do chao na Necrose);
##  - as acesas tem chama amarela e disco de luz quente no chao;
##  - quem pega a luz EMITE LUZ em volta de si (aura), sem sprite de vela na mao;
##  - necrose verde-escura nas bordas da tela;
##  - objetivo abaixo do HUD ("PEGUE A VELA" / "LEVE A LUZ A UMBRA 4.2s") e seta;
##  - anel de contagem em volta de quem carrega; marca verde de EXPOSTA.

const Vigil = preload("res://scripts/systems/bosses/umbra_candle_vigil.gd")
const DIR := "res://assets/sprites/umbra_vigil/"
const WAX := Color(0.96, 0.92, 0.8)
const WAX_DARK := Color(0.55, 0.5, 0.42)
const FLAME := Color(1.0, 0.84, 0.36)
const LIGHT := Color(1.0, 0.86, 0.5)
const NECROSE := Color(0.05, 0.16, 0.06)
const NECROSE_GLOW := Color(0.36, 1.0, 0.3)
const ANIM := {
	"candle_rise": 6, "candle_unlit": 1, "candle_ignite": 6, "candle_lit": 6,
	"candle_spent": 1, "light_aura": 6, "light_burst": 8, "snuff": 6,
	"exposed_mark": 6, "bell_toll": 6,
}
const FPS := 10.0
const RISE_TIME := 0.6
const CANDLE_HEIGHT := 104.0

static var _cache: Dictionary = {}


## Quadros de uma animacao (vazio = fallback).
static func frames(name: String) -> Array:
	if _cache.has(name):
		return _cache[name]
	var out: Array = []
	for i in range(int(ANIM.get(name, 0))):
		var path: String = "%s%s_%d.png" % [DIR, name, i]
		if not ResourceLoader.exists(path):
			out.clear()
			break
		out.append(load(path))
	_cache[name] = out
	return out


static func _frame(name: String, t: float, loop: bool = true) -> Texture2D:
	var list: Array = frames(name)
	if list.is_empty():
		return null
	var i: int = int(maxf(t, 0.0) * FPS)
	i = posmod(i, list.size()) if loop else mini(i, list.size() - 1)
	return list[i]


## Textura com ancora na base (pedido: base em (64, 176) num canvas 128x192).
static func _blit_base(game: Node2D, tex: Texture2D, ground: Vector2, height: float, alpha: float = 1.0) -> void:
	var s: Vector2 = tex.get_size()
	var k: float = height / s.y
	game.draw_texture_rect(tex, Rect2(ground - Vector2(s.x * k * 0.5, s.y * k * (176.0 / 192.0)), s * k), false, Color(1, 1, 1, alpha))


static func _blit_center(game: Node2D, tex: Texture2D, center: Vector2, size: float, alpha: float = 1.0) -> void:
	game.draw_texture_rect(tex, Rect2(center - Vector2(size, size) * 0.5, Vector2(size, size)), false, Color(1, 1, 1, alpha))


## Chao: disco de luz quente sob as velas acesas (so durante a vigilia).
static func draw_floor(game: Node2D, _h: Dictionary, camera: Vector2) -> void:
	var pulse: float = 0.5 + 0.5 * sin(float(game.time_alive) * 5.0)
	for c in Vigil.field(game):
		if String(c["state"]) != "lit":
			continue
		var p: Vector2 = Vector2(c["pos"]) - camera
		var k: float = clampf(Vigil.age(game, c) / Vigil.IGNITE_TIME, 0.0, 1.0)
		game.draw_circle(p + Vector2(0, 6), (74.0 + pulse * 6.0) * k, Color(LIGHT, 0.16))
		game.draw_circle(p + Vector2(0, 6), 42.0 * k, Color(LIGHT, 0.22))


## Mundo: o campo de velas, a aura de quem leva a luz e os efeitos.
static func draw_front(game: Node2D, camera: Vector2) -> void:
	var t: float = float(game.time_alive)
	var view := Rect2(camera - Vector2(160, 200), game.get_viewport_rect().size + Vector2(320, 400))
	for c in Vigil.field(game):
		var pos: Vector2 = Vector2(c["pos"])
		if view.has_point(pos):
			_draw_candle(game, pos - camera, String(c["state"]), Vigil.age(game, c), t)
	var h: Dictionary = Vigil.active(game)
	if h.is_empty():
		return
	if String(h.get("state", "")) == "carry":
		_draw_aura(game, Vector2(h["candle"]) - camera, Vigil.carry_left(h) / Vigil.CARRY_TIME, t)
	for f in Array(h.get("fx", [])):
		_draw_fx(game, f, camera)


static func _draw_candle(game: Node2D, ground: Vector2, state: String, age: float, t: float) -> void:
	if age < 0.0:
		return
	var anim: String = "candle_unlit"
	var loop := true
	var ft: float = t
	if age < RISE_TIME and state == "unlit":
		anim = "candle_rise"
		loop = false
		ft = age
	elif state == "lit":
		if age < Vigil.IGNITE_TIME:
			anim = "candle_ignite"
			loop = false
			ft = age
		else:
			anim = "candle_lit"
	elif state == "spent":
		anim = "candle_spent"
	var tex: Texture2D = _frame(anim, ft, loop)
	if tex != null:
		_blit_base(game, tex, ground, CANDLE_HEIGHT)
		return
	# Fallback: castical + vela (sobe do chao ao nascer; chama so se acesa).
	var rise: float = clampf(age / RISE_TIME, 0.0, 1.0) if state == "unlit" else 1.0
	var hgt: float = (14.0 if state == "spent" else 50.0) * rise
	var w := 16.0
	game.draw_rect(Rect2(ground + Vector2(-16, -6), Vector2(32, 6)), Color(0.24, 0.3, 0.22))
	game.draw_rect(Rect2(ground + Vector2(-w * 0.5, -6.0 - hgt), Vector2(w, hgt)), WAX if state != "spent" else WAX_DARK)
	game.draw_rect(Rect2(ground + Vector2(-w * 0.5, -6.0 - hgt), Vector2(w, hgt)), Color(0.2, 0.18, 0.14), false, 2.0)
	if state != "lit":
		return
	var k: float = clampf(age / Vigil.IGNITE_TIME, 0.0, 1.0)
	var flick: float = sin(t * 17.0) * 2.0
	var tip: Vector2 = ground + Vector2(flick * 0.5, -6.0 - hgt - 2.0)
	game.draw_circle(tip + Vector2(0, -9), 18.0 * k, Color(LIGHT, 0.32))
	game.draw_colored_polygon(PackedVector2Array([tip + Vector2(-6, 0) * k, tip + Vector2(flick, -24) * k, tip + Vector2(6, 0) * k]), FLAME)
	game.draw_circle(tip + Vector2(0, -5) * k, 3.0 * k, Color(1, 1, 0.92))


## Aura de quem leva a luz + anel da contagem (substitui sprite segurando vela).
static func _draw_aura(game: Node2D, center: Vector2, left: float, t: float) -> void:
	var tex: Texture2D = _frame("light_aura", t)
	var pulse: float = 0.5 + 0.5 * sin(t * 7.0)
	if tex != null:
		_blit_center(game, tex, center + Vector2(0, 6), 190.0)
	else:
		game.draw_circle(center + Vector2(0, 8), 92.0 + pulse * 6.0, Color(LIGHT, 0.12))
		game.draw_circle(center + Vector2(0, 8), 60.0, Color(LIGHT, 0.16))
		game.draw_arc(center + Vector2(0, 8), 64.0 + pulse * 4.0, 0.0, TAU, 40, Color(LIGHT, 0.45), 2.0, true)
	var ring_color: Color = LIGHT if left > 0.34 else Color(1.0, 0.45, 0.3)
	game.draw_arc(center, 70.0, -PI * 0.5, -PI * 0.5 + TAU * left, 44, Color(ring_color, 0.95), 5.0, true)


static func _draw_fx(game: Node2D, f: Dictionary, camera: Vector2) -> void:
	var p: Vector2 = Vector2(f["pos"]) - camera
	var ft: float = float(f["t"])
	var k: float = clampf(ft / Vigil.FX_LIFE, 0.0, 1.0)
	match String(f["kind"]):
		"burst":
			var tex: Texture2D = _frame("light_burst", ft, false)
			if tex != null:
				_blit_center(game, tex, p, 300.0, 1.0 - k * 0.3)
			else:
				game.draw_circle(p, 40.0 + k * 170.0, Color(LIGHT, 0.5 * (1.0 - k)))
				game.draw_circle(p, 20.0 + k * 60.0, Color(1, 1, 0.9, 0.8 * (1.0 - k)))
				for j in range(10):
					var d: Vector2 = Vector2.from_angle(float(j) * TAU / 10.0)
					game.draw_line(p + d * (30.0 + k * 90.0), p + d * (60.0 + k * 190.0), Color(LIGHT, 0.9 * (1.0 - k)), 4.0)
		"take":
			game.draw_arc(p + Vector2(0, -30), 20.0 + k * 70.0, 0.0, TAU, 32, Color(LIGHT, 0.9 * (1.0 - k)), 4.0, true)
		"snuff":
			var tex2: Texture2D = _frame("snuff", ft, false)
			if tex2 != null:
				_blit_base(game, tex2, p, CANDLE_HEIGHT, 1.0 - k * 0.5)
			else:
				for j in range(4):
					var q: Vector2 = p + Vector2(sin(ft * 6.0 + j) * 10.0, -60.0 - k * 70.0 - j * 14.0)
					game.draw_circle(q, 8.0 + j * 3.0 + k * 8.0, Color(0.32, 0.38, 0.3, 0.5 * (1.0 - k)))
		"toll":
			var tex3: Texture2D = _frame("bell_toll", ft, false)
			if tex3 != null:
				_blit_center(game, tex3, p + Vector2(0, -170), 180.0, 1.0 - k)
			game.draw_arc(p, 60.0 + k * 520.0, 0.0, TAU, 64, Color(NECROSE_GLOW, 0.6 * (1.0 - k)), 6.0, true)


## Tela: necrose nas bordas, objetivo, seta e EXPOSTA.
static func draw_screen(game: Node2D, viewport: Vector2) -> void:
	var camera: Vector2 = game._camera(viewport)
	var left: float = Vigil.exposure_left(game)
	if left > 0.0:
		_draw_exposed(game, Vector2(game.player_pos) - camera, left)
	var h: Dictionary = Vigil.active(game)
	if h.is_empty():
		return
	var st: String = String(h.get("state", ""))
	if st != "gap":
		_draw_vignette(game, viewport)
	var text: String = Vigil.objective(game)
	if text != "":
		var y: float = viewport.y * 0.26
		var color: Color = LIGHT if st != "carry" else (Color(1.0, 0.95, 0.7) if Vigil.carry_left(h) > 2.0 else Color(1.0, 0.45, 0.3))
		game._draw_centered(text, Vector2(viewport.x * 0.5 + 2.0, y + 2.0), 30, Color(0, 0, 0, 0.75))
		game._draw_centered(text, Vector2(viewport.x * 0.5, y), 30, color)
		game._draw_centered("LUZ %d/%d" % [maxi(1, int(h.get("round", 1))), Vigil.ROUNDS], Vector2(viewport.x * 0.5, y + 30.0), 16, Color(0.85, 1.0, 0.8, 0.9))
	if st == "carry":
		_draw_edge_arrow(game, viewport, Vector2(game.boss_pos) - camera, NECROSE_GLOW)
	elif st == "wait":
		var best: Vector2 = Vector2.INF
		for c in Vigil.field(game):
			if String(c["state"]) == "lit" and (best == Vector2.INF or Vector2(c["pos"]).distance_to(game.player_pos) < best.distance_to(game.player_pos)):
				best = Vector2(c["pos"])
		if best != Vector2.INF:
			_draw_edge_arrow(game, viewport, best - camera, LIGHT)


static func _draw_vignette(game: Node2D, viewport: Vector2) -> void:
	# Faixas nas bordas (barato no celular): a necrose escurece a tela e a luz
	# das velas fica sendo a coisa mais clara.
	var band: float = minf(viewport.x, viewport.y) * 0.16
	var a: float = 0.42
	game.draw_rect(Rect2(Vector2.ZERO, Vector2(viewport.x, band)), Color(NECROSE, a))
	game.draw_rect(Rect2(Vector2(0, viewport.y - band), Vector2(viewport.x, band)), Color(NECROSE, a))
	game.draw_rect(Rect2(Vector2(0, band), Vector2(band, viewport.y - band * 2.0)), Color(NECROSE, a))
	game.draw_rect(Rect2(Vector2(viewport.x - band, band), Vector2(band, viewport.y - band * 2.0)), Color(NECROSE, a))


static func _draw_edge_arrow(game: Node2D, viewport: Vector2, target: Vector2, color: Color) -> void:
	var margin: float = 46.0
	var area := Rect2(Vector2(margin, margin), viewport - Vector2(margin, margin) * 2.0)
	if area.has_point(target):
		# Na tela: seta pequena flutuando em cima do alvo.
		var bob: float = sin(float(game.time_alive) * 6.0) * 6.0
		var tip: Vector2 = target + Vector2(0, -122 + bob)
		game.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-14, -20), tip + Vector2(14, -20)]), color)
		return
	var center: Vector2 = viewport * 0.5
	var dir: Vector2 = (target - center).normalized()
	var scale_x: float = (area.size.x * 0.5) / maxf(0.001, absf(dir.x))
	var scale_y: float = (area.size.y * 0.5) / maxf(0.001, absf(dir.y))
	var pos: Vector2 = center + dir * minf(scale_x, scale_y)
	var side: Vector2 = dir.orthogonal() * 16.0
	game.draw_colored_polygon(PackedVector2Array([pos + dir * 24.0, pos - dir * 8.0 + side, pos - dir * 8.0 - side]), color)
	game.draw_circle(pos - dir * 18.0, 10.0, Color(color, 0.6))


static func _draw_exposed(game: Node2D, p: Vector2, left: float) -> void:
	var t: float = float(game.time_alive)
	var tex: Texture2D = _frame("exposed_mark", t)
	var head: Vector2 = p + Vector2(0, -78)
	if tex != null:
		_blit_center(game, tex, head, 64.0)
	else:
		var pulse: float = 0.5 + 0.5 * sin(t * 9.0)
		game.draw_circle(head, 15.0 + pulse * 3.0, Color(NECROSE, 0.85))
		game.draw_arc(head, 15.0 + pulse * 3.0, 0.0, TAU, 24, Color(NECROSE_GLOW, 0.95), 3.0, true)
		game.draw_line(head + Vector2(0, -7), head + Vector2(0, 3), NECROSE_GLOW, 3.0)
		game.draw_circle(head + Vector2(0, 8), 2.0, NECROSE_GLOW)
	game.draw_arc(p, 40.0, 0.0, TAU * clampf(left / Vigil.EXPOSE_TIME, 0.0, 1.0), 32, Color(NECROSE_GLOW, 0.7), 3.0, true)
	game._draw_centered("EXPOSTA x%.2f" % Vigil.exposure_mult(game), head + Vector2(0, -26), 14, NECROSE_GLOW)
