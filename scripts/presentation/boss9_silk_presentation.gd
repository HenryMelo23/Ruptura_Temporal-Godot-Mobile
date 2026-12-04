class_name RTBoss9SilkPresentation
extends RefCounted

## Desenho das habilidades do rework da MATRIARCA (RTBoss9SilkSkills), por cima do
## breu: pre-linhas do Farol, fios do Tear (brilho que atravessa o escuro, pulso
## da vibracao e o caminho da corrida), aviso "ELA ESCUTA" e os cones do anel dos
## Mil Olhos. So linhas, arcos e poligonos.

const RED := Color(1.0, 0.18, 0.24)
const SILK := Color(0.94, 0.94, 1.0)


static func draw_overlay(game: Node, viewport: Vector2, camera: Vector2) -> void:
	var b: RTBoss9Controller = game.boss9_controller
	_draw_tear_threads(game, camera, b)
	_draw_farol_next(game, camera, b)
	_draw_ride(game, camera, b)
	_draw_escuta(game, viewport, camera, b)
	_draw_orbit(game, camera, b)


static func _draw_tear_threads(game: Node, camera: Vector2, b: RTBoss9Controller) -> void:
	var now: float = float(game.time_alive)
	for th in game.cripta_controller.threads:
		if not bool(th.get("tear", false)):
			continue
		var a: Vector2 = Vector2(th["a"]) - camera
		var z: Vector2 = Vector2(th["b"]) - camera
		var grow: float = clampf(float(th["t"]) / RTBoss9SilkSkills.TEAR_GROW, 0.0, 1.0)
		var end: Vector2 = a.lerp(z, grow)
		# Fio de seda que brilha no escuro (fraco), com gotas de orvalho correndo.
		game.draw_line(a, end, Color(SILK, 0.16), 6.0)
		game.draw_line(a, end, Color(SILK, 0.55 if grow >= 1.0 else 0.85), 1.6)
		if grow >= 1.0:
			for k in range(3):
				var u: float = fmod(now * 0.18 + float(k) / 3.0, 1.0)
				game.draw_circle(a.lerp(z, u), 2.2, Color(SILK, 0.7))
		var burn: float = float(th.get("burn", 0.0))
		if burn > 0.0 and th.has("burn_at"):
			var bp: Vector2 = Vector2(th["burn_at"]) - camera
			var k2: float = burn / RTBoss9SilkSkills.TEAR_BURN
			game.draw_circle(bp, 6.0 + 10.0 * k2, Color(1.0, 0.6, 0.2, 0.35 + 0.4 * k2))
			game.draw_circle(bp, 3.0 + 4.0 * k2, Color(1.0, 0.92, 0.6, 0.9))


static func _draw_farol_next(game: Node, camera: Vector2, b: RTBoss9Controller) -> void:
	var nd: Array = b.sk.next_dirs(b)
	if nd.is_empty():
		return
	var e: Vector2 = b.eye_pos() - camera
	var blink: float = 0.5 + 0.5 * sin(float(game.time_alive) * 30.0)
	for d in nd:
		var dir: Vector2 = d
		game.draw_line(e, e + dir * RTBoss9Controller.BEAM_RANGE, Color(1.0, 0.35, 0.4, 0.35 + 0.35 * blink), 2.0)
		game.draw_circle(e + dir * RTBoss9Controller.BEAM_RANGE * 0.25, 4.0, Color(1.0, 0.4, 0.45, 0.8))


static func _draw_ride(game: Node, camera: Vector2, b: RTBoss9Controller) -> void:
	var sk: RTBoss9SilkSkills = b.sk
	if b.mode != "ride_warn" and b.mode != "ride":
		return
	if sk.ride_path.size() < 3:
		return
	# Fio vibrando: tremido vermelho e o pulso correndo ate o ponto tocado.
	var a: Vector2 = sk.ride_a - camera
	var z: Vector2 = sk.ride_b - camera
	var side: Vector2 = (z - a).normalized().orthogonal() * sin(float(game.time_alive) * 60.0) * 3.0
	game.draw_line(a + side, z - side, Color(RED, 0.85), 3.0)
	var touch: Vector2 = Vector2(sk.ride_path[2]) - camera
	game.draw_arc(touch, RTBoss9SilkSkills.RIDE_RADIUS, 0.0, TAU, 36, Color(RED, 0.9), 3.0)
	if b.mode == "ride_warn":
		var u: float = clampf(b.t / RTBoss9SilkSkills.RIDE_WARN, 0.0, 1.0)
		game.draw_circle(touch, RTBoss9SilkSkills.RIDE_RADIUS * u, Color(RED, 0.22))
		var pulse: Vector2 = sk.ride_pulse(b)
		if pulse != Vector2.INF:
			game.draw_circle(pulse - camera, 9.0, Color(1.0, 0.3, 0.35, 0.95))
			game.draw_circle(pulse - camera, 18.0, Color(RED, 0.25))
		# Caminho dela ate a ponta do fio.
		game.draw_line(Vector2(sk.ride_path[0]) - camera, Vector2(sk.ride_path[1]) - camera, Color(RED, 0.4), 2.0)


static func _draw_escuta(game: Node, viewport: Vector2, camera: Vector2, b: RTBoss9Controller) -> void:
	var view: Dictionary = b.sk.escuta_view(b)
	if view.is_empty():
		return
	var sub: String = String(view["sub"])
	var t: float = float(view["t"])
	if sub == "listen" or sub == "hunt" and t > RTBoss9SilkSkills.ESCUTA_HUNT - 0.25:
		# Batidas: vinheta vermelha pulsando e o aviso grande no topo.
		var beat: float = 0.0 if sub == "hunt" else maxf(0.0, 1.0 - fmod(t, RTBoss9SilkSkills.ESCUTA_BEAT) / 0.3)
		var w: float = 26.0 + 30.0 * beat
		var col := Color(0.6, 0.0, 0.05, 0.18 + 0.3 * beat)
		game.draw_rect(Rect2(Vector2.ZERO, Vector2(viewport.x, w)), col)
		game.draw_rect(Rect2(Vector2(0, viewport.y - w), Vector2(viewport.x, w)), col)
		game.draw_rect(Rect2(Vector2.ZERO, Vector2(w, viewport.y)), col)
		game.draw_rect(Rect2(Vector2(viewport.x - w, 0), Vector2(w, viewport.y)), col)
		game._draw_centered_outlined("ELA ESCUTA · PARE", Vector2(viewport.x * 0.5, 210), 34 if beat > 0.5 else 30, Color(1.0, 0.3, 0.35, 0.95), Color(0.1, 0.0, 0.02, 0.9), 4)
		# Coracao (dois circulos e um triangulo) batendo.
		var hc := Vector2(viewport.x * 0.5, 262)
		var s: float = 10.0 + 4.0 * beat
		game.draw_circle(hc + Vector2(-s * 0.5, 0), s * 0.6, Color(1.0, 0.2, 0.28, 0.9))
		game.draw_circle(hc + Vector2(s * 0.5, 0), s * 0.6, Color(1.0, 0.2, 0.28, 0.9))
		game.draw_colored_polygon(PackedVector2Array([hc + Vector2(-s * 1.05, s * 0.15), hc + Vector2(s * 1.05, s * 0.15), hc + Vector2(0, s * 1.3)]), Color(1.0, 0.2, 0.28, 0.9))
	if sub == "drop":
		var tp: Vector2 = Vector2(view["target"]) - camera
		var u: float = clampf(t / RTBoss9SilkSkills.ESCUTA_DROP, 0.0, 1.0)
		var r: float = RTBoss9Controller.DROP_RADIUS
		game.draw_circle(tp, r * (0.4 + 0.6 * u), Color(0, 0, 0, 0.55))
		game.draw_arc(tp, r, 0.0, TAU, 40, Color(RED, 0.95), 3.0)
		for k in range(8):
			game.draw_circle(tp + Vector2(-28 + 8 * k, -10 - absf(3.5 - k) * 3.0), 2.5, Color(RED, 0.8))
	if sub == "drop" or sub == "hiss":
		for hp in view["heard"]:
			var p: Vector2 = Vector2(hp) - camera
			game.draw_arc(p, 30.0 + 50.0 * clampf(t / 0.5, 0.0, 1.0), 0.0, TAU, 28, Color(1.0, 0.4, 0.45, 0.7 * (1.0 - clampf(t / 0.55, 0.0, 1.0))), 3.0)


static func _draw_orbit(game: Node, camera: Vector2, b: RTBoss9Controller) -> void:
	var sk: RTBoss9SilkSkills = b.sk
	if not sk.orbit_on:
		return
	var c: Vector2 = sk.orbit_center - camera
	game.draw_arc(c, RTBoss9SilkSkills.ORBIT_RADIUS, 0.0, TAU, 64, Color(RED, 0.18), 2.0)
	var warn: bool = sk.orbit_phase() > 1.0 - RTBoss9SilkSkills.ORBIT_WARN / RTBoss9SilkSkills.ORBIT_STEP
	var half: float = RTBoss9SilkSkills.ORBIT_CONE
	var reach: float = RTBoss9SilkSkills.ORBIT_RANGE
	for e in b.watchers():
		if not e.has("b9_orbit"):
			continue
		var p: Vector2 = Vector2(e["pos"]) - camera
		var look: float = Vector2(e.get("facing_dir", sk.orbit_center - Vector2(e["pos"]))).angle()
		var sees: bool = b.watcher_sees(e)
		game.draw_colored_polygon(PackedVector2Array([p, p + Vector2.from_angle(look - half) * reach, p + Vector2.from_angle(look + half) * reach]), Color(RED, 0.16 if sees else 0.05))
		game.draw_line(p, p + Vector2.from_angle(look) * reach, Color(RED, 0.35), 1.5)
		if warn:
			# Onde este olho vai estar no proximo passo.
			var nxt: Vector2 = sk.slot(int(e["b9_orbit"]), sk.orbit_angle + RTBoss9SilkSkills.ORBIT_TURN) - camera
			var nl: float = (c - nxt).angle()
			game.draw_line(nxt, nxt + Vector2.from_angle(nl - half) * reach, Color(1.0, 0.5, 0.5, 0.45), 1.5)
			game.draw_line(nxt, nxt + Vector2.from_angle(nl + half) * reach, Color(1.0, 0.5, 0.5, 0.45), 1.5)
			game.draw_arc(nxt, 14.0, 0.0, TAU, 16, Color(1.0, 0.5, 0.5, 0.8), 2.0)


# ================================================================ corpo (quadros do rework)
## boss9_weave/ride: pe a 512 px do canvas de 520, 4 px acima do walk (516).
const REWORK_PREFIXES := ["boss9_weave_", "boss9_ride_"]


## Matriarca: devolve true se desenhou. Na corrida pelo fio o corpo inclina para
## a frente, estica e deixa rastro (o quadro de corrida sozinho parece o walk).
static func draw_body(game: Node, b: RTBoss9Controller, tex: Texture2D, p: Vector2, size: Vector2, flip: bool, tint: Color) -> bool:
	var rework: bool = RTBoss8SundialPresentation.is_rework_frame(tex, REWORK_PREFIXES)
	var riding: bool = b.mode == "ride"
	if not rework and not riding:
		return false
	var feet: float = RTBoss8SundialPresentation.REWORK_FEET_PX if rework else 0.0
	if not riding:
		RTBoss8SundialPresentation.draw_anchored(game, tex, p, size, flip, tint, feet)
		return true
	var sk: RTBoss9SilkSkills = b.sk
	var dir := Vector2.RIGHT
	if sk.ride_seg < sk.ride_path.size() - 1:
		dir = (Vector2(sk.ride_path[sk.ride_seg + 1]) - Vector2(game.boss_pos)).normalized()
	var face_left: bool = dir.x < 0.0
	var foot: Vector2 = p + Vector2(0, size.y * 0.5)
	for k in range(4):
		var off: Vector2 = Vector2(0, -size.y * (0.15 + 0.16 * float(k)))
		var tail: float = 90.0 + 40.0 * float(k % 2)
		game.draw_line(foot + off - dir * 40.0, foot + off - dir * (40.0 + tail), Color(RED, 0.5 - 0.08 * float(k)), 3.0)
	RTBoss8SundialPresentation.draw_anchored(game, tex, p, size, face_left, tint, feet, 0.0, Vector2(1.1, 0.9), -0.22 if face_left else 0.22)
	return true
