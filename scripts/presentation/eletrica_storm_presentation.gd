extends RefCounted

## Desenho da tempestade do Anel de Tesla (eletrica_storm_field.gd): marca no
## chao que enche ate o raio cair, raio em zigue-zague do ceu e clarao. Raio que
## cai na Eletrica brilha em branco-ciano (sinal de que o anel cresceu).
## Contador de acumulos sobre o anel quando ha pelo menos 1.

const Storm := preload("res://scripts/systems/abilities/eletrica_storm_field.gd")
const BOLT := Color(0.5, 0.95, 1.0)
const CORE := Color(0.95, 1.0, 1.0)
const SELF := Color(0.75, 1.0, 1.0)


static func draw(game: Node2D, secondary: Dictionary, camera: Vector2) -> void:
	var low: bool = game._memory_saver_active()
	for b in secondary.get("storm_bolts", []):
		var p: Vector2 = Vector2(b["pos"]) - camera
		var t: float = float(b["t"])
		var r: float = Storm.BOLT_RADIUS
		if t < Storm.BOLT_WARNING:
			var k: float = t / Storm.BOLT_WARNING
			game.draw_circle(p, r, Color(BOLT, 0.06 + 0.08 * k))
			game.draw_circle(p, r * k, Color(BOLT, 0.14 + 0.16 * k))
			game.draw_arc(p, r, 0.0, TAU, 32, Color(BOLT, 0.5 + 0.45 * k), 2.5, true)
			# Faiscas subindo do ponto marcado.
			for i in range(3 if low else 6):
				var a: float = float(i) * TAU / (3.0 if low else 6.0) + t * 4.0
				game.draw_line(p + Vector2.from_angle(a) * r * 0.55, p + Vector2.from_angle(a) * r * 0.55 + Vector2(0.0, -10.0 - 14.0 * k), Color(CORE, 0.5 * k), 2.0, true)
			continue
		var f: float = 1.0 - clampf((t - Storm.BOLT_WARNING) / Storm.BOLT_FLASH, 0.0, 1.0)
		var hit_self: bool = bool(b.get("hit_self", false))
		var col: Color = SELF if hit_self else BOLT
		var top: Vector2 = p + Vector2(0.0, -560.0)
		var pts := PackedVector2Array([top])
		var seed_x: float = float(int(Vector2(b["pos"]).x) % 97)
		for s in range(1, 7):
			var u: float = float(s) / 7.0
			pts.append(top.lerp(p, u) + Vector2(sin(seed_x + float(s) * 2.3) * 26.0, 0.0))
		pts.append(p)
		game.draw_polyline(pts, Color(col, 0.35 * f), 14.0 if hit_self else 10.0, true)
		game.draw_polyline(pts, Color(CORE, 0.95 * f), 4.0 if hit_self else 3.0, true)
		game.draw_circle(p, r * (0.6 + 0.6 * (1.0 - f)), Color(col, 0.45 * f))
		game.draw_arc(p, r * (1.0 + 0.5 * (1.0 - f)), 0.0, TAU, 32, Color(CORE, 0.8 * f), 3.0, true)
	var n: int = Storm.stacks(secondary)
	if n > 0:
		var center: Vector2 = Vector2(secondary.get("center", game.player_pos)) - camera
		var ring: float = Storm.ring_radius(game, float(secondary.get("active_time", 0.0)), secondary)
		game.draw_string(ThemeDB.fallback_font, center + Vector2(-30.0, -ring - 10.0), "ANEL x%d" % n, HORIZONTAL_ALIGNMENT_CENTER, 60.0, 18, Color(SELF, 0.95))
