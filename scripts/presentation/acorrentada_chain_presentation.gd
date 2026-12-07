class_name RTAcorrentadaChainPresentation
extends RefCounted

## Desenho da Acorrentada. Nada de HUD para as passivas: o estado de cada coisa aparece
## na propria corrente, sempre em tres leituras (recarga/desativado, pronto, ativo):
## - corrente esquerda = Agarrao: recarga = ferro fosco e frouxo, com o arco de recarga
##   no grilhao; pronto = brilho azulado correndo da mao ate a ponta; ativo = esticada
##   e clara.
## - corrente direita = Parry: mesmo codigo, com o grilhao dourado.
## - Impulso: faiscas de arrasto no chao (desativado = sem faisca, pronto = faisca
##   dourada, ativo/teto = ponta dourada acesa com rastro).
## - Ultimate: recarga = ferro; pronta = brasas soltando dos elos; ativa = incandescente.

const Parry := preload("res://scripts/systems/manifestations/acorrentada_parry.gd")

const IRON_DIM := Color(0.3, 0.31, 0.35)
const IRON := Color(0.56, 0.58, 0.64)
const IRON_BRIGHT := Color(0.86, 0.88, 0.94)
const GRAPPLE_GLINT := Color(0.62, 0.9, 1.0)
const PARRY_GLINT := Color(1.0, 0.86, 0.32)
const HOT_A := Color(0.92, 0.26, 0.06)
const HOT_B := Color(1.0, 0.9, 0.5)
const GOLD := Color(1.0, 0.8, 0.26)
const LINK_OUTLINE := Color(0.05, 0.04, 0.05, 0.8)
## Elos de tamanho fixo ao longo da corda: a corrente cresce em elos ao soltar, sem
## esticar o desenho. No modo economia os elos ficam maiores (menos desenho por quadro).
const LINK_LEN := 7.5
const LINK_LEN_SAVER := 11.0
const ARROW_FAR := Color(1.0, 0.84, 0.2, 0.42)
const ARROW_NOW := Color(1.0, 0.92, 0.1, 0.95)
const ARROW_LATE := Color(1.0, 0.16, 0.12, 0.95)


static func _ctl(game: Node2D) -> RefCounted:
	if String(game.manifestation_key) != "acorrentada" or String(game.active_character_key) == String(game.CHARACTER_HENRY):
		return null
	return game._acorrentada()


## Tom gasto do placeholder (sem os quadros do Codex a base e a Geovana comum).
static func body_tint(game: Node2D) -> Color:
	return RTAcorrentadaSprites.PLACEHOLDER_TINT if _ctl(game) != null and RTAcorrentadaSprites.placeholder_active() else Color.WHITE


## Chao: setas do parry, aro da Absorcao e faiscas de arrasto (antes do sprite).
## Devolve a altura do pulo (TP) para o sprite subir (0 fora da Acorrentada).
static func draw_ground(game: Node2D, camera: Vector2) -> float:
	var ctl: RefCounted = _ctl(game)
	if ctl == null:
		return 0.0
	var feet: Vector2 = Vector2(game.player_pos) + Vector2(0.0, 38.0) - camera
	var t: float = float(game.time_alive)
	if ctl.grapple.absorbing():
		var r: float = float(ctl.grapple.ABSORB_RADIUS)
		game.draw_set_transform(feet, 0.0, Vector2(1.0, 0.62))
		game.draw_circle(Vector2.ZERO, r, Color(1.0, 0.36, 0.1, 0.08))
		game.draw_arc(Vector2.ZERO, r, t * 6.0, t * 6.0 + TAU * 0.8, 48, Color(1.0, 0.56, 0.2, 0.55), 3.0, true)
		game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for threat in ctl.parry.threats:
		_draw_arrow(game, feet, Vector2(threat["from"]), float(threat["eta"]), t)
	var rig: RefCounted = ctl.rig
	for s in rig.sparks:
		var a: float = float(s["life"]) / float(s["max"])
		var p: Vector2 = Vector2(s["pos"]) - camera
		var col: Color = GOLD if bool(s["gold"]) else Color(1.0, 0.94, 0.82)
		col.a = a
		game.draw_line(p, p - Vector2(s["vel"]) * 0.035, col, 2.0)
	# Corrente que arrasta atras do corpo (correndo): desenhada antes do sprite.
	if ctl.rig.initialized:
		_draw_layer(game, camera, ctl, true)
	return float(ctl.hop_height())


static func _draw_arrow(game: Node2D, feet: Vector2, from_dir: Vector2, eta: float, t: float) -> void:
	var tier: int = Parry.threat_tier(eta)
	var col: Color = ARROW_FAR
	var size: float = 1.0
	match tier:
		1:
			col = ARROW_NOW
			size = 1.18 + sin(t * 40.0) * 0.06
		2:
			col = ARROW_LATE
			size = 1.1
	if tier == 0:
		col.a *= clampf(1.25 - eta / Parry.THREAT_HORIZON, 0.3, 1.0)
	var flat := Vector2(1.0, 0.62)
	var center: Vector2 = feet + from_dir * 74.0 * flat
	var point_dir: Vector2 = (-from_dir * flat).normalized()
	var side: Vector2 = point_dir.orthogonal()
	var head: Vector2 = center + point_dir * 16.0 * size
	var poly := PackedVector2Array([
		head,
		center + side * 13.0 * size,
		center + side * 5.0 * size,
		center - point_dir * 14.0 * size + side * 5.0 * size,
		center - point_dir * 14.0 * size - side * 5.0 * size,
		center - side * 5.0 * size,
		center - side * 13.0 * size,
	])
	var shadow := Color(0.0, 0.0, 0.0, col.a * 0.45)
	var shadow_poly := PackedVector2Array()
	for v in poly:
		shadow_poly.append(v + Vector2(0.0, 3.0))
	game.draw_colored_polygon(shadow_poly, shadow)
	game.draw_colored_polygon(poly, col)
	poly.append(poly[0])
	game.draw_polyline(poly, Color(0.1, 0.06, 0.0, col.a), 1.5, true)


## Correntes, grilhoes, brasas, impactos e dreno (depois do sprite: as maos ficam na frente).
static func draw_chains(game: Node2D, camera: Vector2) -> void:
	var ctl: RefCounted = _ctl(game)
	if ctl == null or not ctl.rig.initialized:
		return
	var rig: RefCounted = ctl.rig
	var t: float = float(game.time_alive)
	var hot: bool = int(ctl.ult_state()) == 2
	_draw_layer(game, camera, ctl, false)
	for e in rig.embers:
		var ea: float = float(e["life"]) / float(e["max"])
		game.draw_circle(Vector2(e["pos"]) - camera, 1.6 + ea * 1.4, Color(1.0, 0.5 + ea * 0.3, 0.12, ea))
	for ring in rig.rings:
		var k: float = 1.0 - float(ring["life"]) / float(ring["max"])
		var rc: Color = HOT_B if hot else IRON_BRIGHT
		rc.a = (1.0 - k) * (0.95 if bool(ring["hit"]) else 0.45)
		game.draw_arc(Vector2(ring["pos"]) - camera, 10.0 + 38.0 * k, 0.0, TAU, 24, rc, 3.0 * (1.0 - k) + 1.0, true)
	for streak in ctl.grapple.drain_streaks:
		_draw_drain(game, Vector2(streak["from"]) - camera, Vector2(game.player_pos) - camera, 1.0 - float(streak["life"]) / float(streak["max"]))
	if float(rig.ignite_flash) > 0.0:
		var f: float = float(rig.ignite_flash) / 0.6
		game.draw_circle(Vector2(game.player_pos) - camera, 40.0 + (1.0 - f) * 60.0, Color(1.0, 0.5, 0.12, 0.28 * f))


## Desenha as correntes de uma camada (atras ou na frente do sprite).
static func _draw_layer(game: Node2D, camera: Vector2, ctl: RefCounted, behind: bool) -> void:
	var t: float = float(game.time_alive)
	var hot: bool = int(ctl.ult_state()) == 2
	for side in range(2):
		if bool(ctl.rig.is_behind(side)) != behind:
			continue
		var state: int = int(ctl.grapple_state()) if side == 0 else int(ctl.parry_state())
		_draw_chain(game, ctl, ctl.rig.points[side], camera, state, side, hot, t)


static func _link_ring(center: Vector2, d: Vector2, n: Vector2, half_len: float, half_w: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in range(11):
		var ang: float = float(k) * TAU / 10.0
		out.append(center + d * cos(ang) * half_len + n * sin(ang) * half_w)
	return out


static func _chain_color(state: int, hot: bool, u: float, t: float, side: int) -> Color:
	if hot:
		var flick: float = 0.5 + 0.5 * sin(t * 23.0 + u * 9.0 + float(side) * 2.0)
		return HOT_A.lerp(HOT_B, clampf(u * 0.8 + flick * 0.25, 0.0, 1.0))
	match state:
		0:
			return IRON_DIM
		2:
			return IRON_BRIGHT
	return IRON


static func _draw_chain(game: Node2D, ctl: RefCounted, pts_world: PackedVector2Array, camera: Vector2, state: int, side: int, hot: bool, t: float) -> void:
	var count: int = pts_world.size()
	if count < 2:
		return
	var pts := PackedVector2Array()
	var cum := PackedFloat32Array()
	pts.resize(count)
	cum.resize(count)
	for i in range(count):
		pts[i] = pts_world[i] - camera
		cum[i] = 0.0 if i == 0 else cum[i - 1] + pts[i].distance_to(pts[i - 1])
	var total: float = cum[count - 1]
	if total < 1.0:
		return
	if hot or state == 2:
		var halo: Color = Color(1.0, 0.42, 0.1, 0.26) if hot else Color(0.8, 0.9, 1.0, 0.2)
		game.draw_polyline(pts, halo, 12.0, true)
	var glint_u: float = fmod(t * 0.85 + float(side) * 0.5, 1.5)
	var glint_col: Color = GRAPPLE_GLINT if side == 0 else PARRY_GLINT
	var step: float = LINK_LEN_SAVER if game._memory_saver_active() else LINK_LEN
	var links: int = maxi(1, int(total / step))
	var seg_i: int = 0
	var last_end: Vector2 = pts[0]
	for k in range(links):
		var s: float = (float(k) + 0.5) * step
		while seg_i < count - 2 and cum[seg_i + 1] < s:
			seg_i += 1
		var a: Vector2 = pts[seg_i]
		var b: Vector2 = pts[seg_i + 1]
		var span: float = cum[seg_i + 1] - cum[seg_i]
		if span < 0.001:
			continue
		var d: Vector2 = (b - a) / span
		var n: Vector2 = d.orthogonal()
		var c: Vector2 = a + d * (s - cum[seg_i])
		var u: float = s / total
		var col: Color = _chain_color(state, hot, u, t, side)
		if state == 1 and not hot and absf(u - glint_u) < 0.12:
			col = col.lerp(glint_col, 1.0 - absf(u - glint_u) / 0.12)
		if k % 2 == 0:
			# Elo de frente: anel alongado; a largura varia um pouco de elo para elo,
			# como elos girados em angulos diferentes.
			var half_w: float = 3.7 * (0.62 + 0.38 * absf(cos(float(k) * 1.37)))
			var ring: PackedVector2Array = _link_ring(c, d, n, step * 0.66 + 1.6, half_w)
			game.draw_polyline(ring, LINK_OUTLINE, 3.6, true)
			game.draw_polyline(ring, col, 1.8, true)
		else:
			# Elo de lado: barra que atravessa os aneis vizinhos.
			var a2: Vector2 = c - d * (step * 0.5 + 2.2)
			var b2: Vector2 = c + d * (step * 0.5 + 2.2)
			game.draw_line(a2, b2, LINK_OUTLINE, 4.6, true)
			game.draw_line(a2, b2, col, 2.5, true)
			game.draw_line(a2 - n * 0.7, b2 - n * 0.7, col.lightened(0.45), 0.9, true)
		last_end = c + d * step * 0.5
	# Sobra menor que um elo ate a ponta: um elo curto liga o ultimo inteiro a ponta.
	var tip: Vector2 = pts[count - 1]
	if last_end.distance_to(tip) > 1.5:
		game.draw_line(last_end, tip, LINK_OUTLINE, 4.6, true)
		game.draw_line(last_end, tip, _chain_color(state, hot, 1.0, t, side), 2.5, true)
	_draw_cuff(game, ctl, pts[0], state, side, hot, t)
	_draw_tip(game, ctl, tip, pts[count - 2], hot, t)


## Grilhao no pulso: mostra recarga (arco enchendo), pronto (pulso) e ativo (clarao).
static func _draw_cuff(game: Node2D, ctl: RefCounted, at: Vector2, state: int, side: int, hot: bool, t: float) -> void:
	var accent: Color = GRAPPLE_GLINT if side == 0 else PARRY_GLINT
	if RTAcorrentadaSprites.placeholder_active():
		game.draw_circle(at, 4.2, Color(0.12, 0.11, 0.12, 0.95))
		game.draw_arc(at, 4.2, 0.0, TAU, 12, HOT_B if hot else IRON, 1.4, true)
	elif hot:
		# A algema da arte fica em brasa; so o brilho por cima, sem tampar o desenho.
		game.draw_circle(at, 5.0, Color(1.0, 0.5, 0.12, 0.32 + 0.12 * sin(t * 17.0)))
	match state:
		0:
			var ratio: float = float(ctl.parry.cooldown_ratio()) if side == 1 else clampf((float(ctl.core.time_alive) - float(ctl.core.last_skill_time)) / maxf(0.01, float(ctl.core._skill_cooldown())), 0.0, 1.0)
			game.draw_arc(at, 7.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 16, Color(accent.r, accent.g, accent.b, 0.6), 1.8, true)
		1:
			var pulse: float = 0.5 + 0.5 * sin(t * 5.0 + float(side))
			game.draw_arc(at, 6.2 + pulse * 1.2, 0.0, TAU, 16, Color(accent.r, accent.g, accent.b, 0.45 + pulse * 0.4), 1.6, true)
		2:
			var flash: float = 0.5 + 0.5 * sin(t * 30.0)
			game.draw_circle(at, 6.0, Color(1.0, 1.0, 1.0, 0.3 + flash * 0.3))
			game.draw_arc(at, 8.5 + flash * 3.0, 0.0, TAU, 16, Color(accent.r, accent.g, accent.b, 0.9), 2.0, true)


## Ponta da corrente: Impulso acumulado acende a ponta (ouro); no teto, rastro e pulso.
static func _draw_tip(game: Node2D, ctl: RefCounted, tip: Vector2, before: Vector2, hot: bool, t: float) -> void:
	var ratio: float = float(ctl.impulso_ratio())
	var istate: int = int(ctl.impulso_state())
	game.draw_circle(tip, 3.4, HOT_B if hot else IRON)
	if istate == 0:
		return
	var glow: float = 3.0 + ratio * 6.0
	var col := Color(GOLD.r, GOLD.g, GOLD.b, 0.25 + ratio * 0.45)
	game.draw_circle(tip, glow, col)
	if istate == 2:
		var pulse: float = 0.5 + 0.5 * sin(t * 14.0)
		game.draw_circle(tip, 3.0, Color(1.0, 0.98, 0.8, 0.9))
		game.draw_arc(tip, glow + 3.0 + pulse * 3.0, 0.0, TAU, 16, Color(1.0, 0.86, 0.36, 0.7), 1.6, true)
		var trail: Vector2 = (tip - before)
		if trail.length() > 0.5:
			game.draw_line(tip, tip - trail.normalized() * 22.0, Color(1.0, 0.84, 0.3, 0.55), 3.0, true)
	if float(ctl.impulso_peak_flash) > 0.0:
		var k: float = float(ctl.impulso_peak_flash) / 0.35
		game.draw_arc(tip, 8.0 + (1.0 - k) * 26.0, 0.0, TAU, 20, Color(1.0, 0.9, 0.4, k), 2.0, true)


## Dreno da Absorcao: contas de vida saindo do alvo e entrando na Geovana.
static func _draw_drain(game: Node2D, from: Vector2, to: Vector2, k: float) -> void:
	var mid: Vector2 = from.lerp(to, 0.5) + Vector2(0.0, -40.0)
	for j in range(4):
		var u: float = clampf(k + float(j) * 0.09, 0.0, 1.0)
		var p: Vector2 = from.lerp(mid, u).lerp(mid.lerp(to, u), u)
		game.draw_circle(p, 3.2 - float(j) * 0.5, Color(1.0, 0.18 + u * 0.5, 0.22, 0.9 - float(j) * 0.18))
