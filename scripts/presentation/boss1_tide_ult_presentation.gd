class_name RTBoss1TideUltPresentation
extends RefCounted

## Desenho da ultimate do Caranguejo (RTBoss1TideUlt): marca de relampago que
## enche ate cair e um clarao curto; mira d'agua no chao antes de cada jato e
## as gotas do jato com rastro. So le estado; procedural ate ter arte propria.

const BOLT := Color(0.62, 0.9, 1.0)
const BOLT_CORE := Color(0.95, 1.0, 1.0)
const WATER := Color(0.36, 0.74, 1.0)
const FOAM := Color(0.86, 0.96, 1.0)


static func draw(game: Node2D, camera: Vector2) -> void:
	var ult: RTBoss1TideUlt = game.early_boss_controller.tide_ult
	if not ult.active():
		return
	for s in ult.strikes:
		_draw_strike(game, s, camera)
	for aim in ult.aims:
		_draw_aim(game, aim, camera)
	for d in ult.drops:
		if float(d["delay"]) <= 0.0:
			_draw_drop(game, d, camera)


static func _draw_strike(game: Node2D, s: Dictionary, camera: Vector2) -> void:
	var c: Vector2 = Vector2(s["pos"]) - camera
	var t: float = float(s["t"])
	var warn: float = float(s["warn"])
	var r: float = RTBoss1TideUlt.CHASE_RADIUS
	if t < warn:
		var k: float = t / maxf(0.01, warn)
		game.draw_circle(c, r, Color(BOLT, 0.08 + 0.1 * k))
		game.draw_circle(c, r * k, Color(BOLT, 0.18 + 0.14 * k))
		game.draw_arc(c, r, 0.0, TAU, 36, Color(BOLT, 0.55 + 0.4 * k), 2.5, true)
		return
	var f: float = 1.0 - clampf((t - warn) / RTBoss1TideUlt.CHASE_FLASH, 0.0, 1.0)
	# Raio do ceu ate o chao, em zigue-zague, e o clarao no impacto.
	var top: Vector2 = c + Vector2(0.0, -520.0)
	var pts := PackedVector2Array()
	var seg := 7
	for i in range(seg + 1):
		var u: float = float(i) / float(seg)
		var jitter: float = 0.0 if i == 0 or i == seg else sin(u * 37.0 + t * 60.0) * 16.0
		pts.append(top.lerp(c, u) + Vector2(jitter, 0.0))
	game.draw_polyline(pts, Color(BOLT, 0.55 * f), 9.0, true)
	game.draw_polyline(pts, Color(BOLT_CORE, f), 3.0, true)
	game.draw_circle(c, r * (0.6 + 0.5 * (1.0 - f)), Color(BOLT_CORE, 0.45 * f))
	game.draw_arc(c, r * (1.0 + 0.4 * (1.0 - f)), 0.0, TAU, 36, Color(BOLT, 0.8 * f), 3.0, true)


static func _draw_aim(game: Node2D, aim: Dictionary, camera: Vector2) -> void:
	var a: Vector2 = Vector2(aim["origin"]) - camera
	var dir: Vector2 = Vector2(aim["dir"])
	var k: float = clampf(float(aim["t"]) / RTBoss1TideUlt.JET_AIM_TIME, 0.0, 1.0)
	var b: Vector2 = a + dir * RTBoss1Reach.world_reach(game.WORLD_SIZE) * (0.35 + 0.65 * k)
	game.draw_line(a, b, Color(WATER, 0.16 + 0.16 * k), RTBoss1TideUlt.JET_RADIUS * 2.0, true)
	game.draw_line(a, b, Color(FOAM, 0.45 + 0.4 * k), 2.0, true)


static func _draw_drop(game: Node2D, d: Dictionary, camera: Vector2) -> void:
	var p: Vector2 = Vector2(d["pos"]) - camera
	var dir: Vector2 = Vector2(d["dir"])
	var r: float = RTBoss1TideUlt.JET_RADIUS
	var wob: float = sin(float(d.get("seed", 0.0)) * 30.0 + float(d["travel"]) * 0.05) * 2.5
	game.draw_line(p - dir * r * 2.6, p, Color(WATER, 0.35), r * 1.3, true)
	game.draw_circle(p, r + wob * 0.3, Color(WATER, 0.85))
	game.draw_circle(p + dir * r * 0.25 + dir.orthogonal() * wob, r * 0.5, Color(FOAM, 0.85))
