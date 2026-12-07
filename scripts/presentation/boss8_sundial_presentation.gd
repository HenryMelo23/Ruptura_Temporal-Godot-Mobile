class_name RTBoss8SundialPresentation
extends RefCounted

## Desenho das habilidades do rework do CASCO-DE-SOL (RTBoss8SundialSkills):
## mostrador da Hora Marcada, caminho do Piao do Sol, linhas-fantasma do Eclipse
## Rebobinado, brilho na borda da Sombra do Gnomon e casco rachado. So _draw:
## poligonos, arcos e linhas, sem texturas novas.

const SUN := Color(1.0, 0.84, 0.36)
const HOT := Color(1.0, 0.52, 0.16)
const PALE := Color(1.0, 0.95, 0.78)
const ECLIPSE := Color(0.7, 0.95, 1.0)
const LABEL_RADIUS := 300.0


static func _sector(center: Vector2, h: int, inner: float, outer: float) -> PackedVector2Array:
	var a0: float = RTBoss8SundialSkills.hour_angle(h) - RTBoss8SundialSkills.SECTOR_HALF
	var span: float = RTBoss8SundialSkills.SECTOR_HALF * 2.0
	var pts := PackedVector2Array()
	for i in range(7):
		pts.append(center + Vector2.from_angle(a0 + span * float(i) / 6.0) * outer)
	for i in range(3):
		pts.append(center + Vector2.from_angle(a0 + span * (1.0 - float(i) / 2.0)) * inner)
	return pts


static func _outline(game: Node, pts: PackedVector2Array, color: Color, width: float) -> void:
	var loop := pts.duplicate()
	loop.append(pts[0])
	game.draw_polyline(loop, color, width)


# ================================================================ chao
static func draw_ground(game: Node, camera: Vector2) -> void:
	var b8: RTBoss8Controller = game.boss8_controller
	match b8.mode:
		"hora":
			_draw_dial(game, camera, b8)
		"roll_prep", "roll":
			_draw_piao_path(game, camera, b8)
		"gnomon":
			_draw_gnomon_edges(game, camera, b8)
		"eclipse":
			_draw_rewind_ghosts(game, camera, b8)


static func _draw_dial(game: Node, camera: Vector2, b8: RTBoss8Controller) -> void:
	var sk: RTBoss8SundialSkills = b8.sk
	var c: Vector2 = sk.dial_center - camera
	var now: float = float(game.time_alive)
	var inner: float = RTBoss8SundialSkills.DIAL_INNER
	var outer: float = RTBoss8SundialSkills.DIAL_RADIUS
	# Mostrador: aro e as 12 divisoes (bem fracos, so para dar o relogio).
	game.draw_arc(c, outer, 0.0, TAU, 72, Color(SUN, 0.22), 3.0)
	game.draw_arc(c, inner, 0.0, TAU, 24, Color(SUN, 0.3), 2.0)
	for h in range(12):
		var a: float = RTBoss8SundialSkills.hour_angle(h) + RTBoss8SundialSkills.SECTOR_HALF
		game.draw_line(c + Vector2.from_angle(a) * inner, c + Vector2.from_angle(a) * outer, Color(SUN, 0.1), 2.0)
	var ch: Vector2 = sk.charging(b8)
	for i in range(sk.hours.size()):
		if sk.hora_t < float(i) * RTBoss8SundialSkills.HORA_REVEAL or i < sk.blasted:
			continue
		var current: bool = int(ch.x) == i
		for hv in sk.hours[i]:
			var pts := _sector(c, int(hv), inner, outer)
			if current:
				var u: float = ch.y
				game.draw_colored_polygon(pts, Color(HOT, 0.1 + 0.32 * u))
				# Frente de calor subindo do centro para a borda.
				var a0: float = RTBoss8SundialSkills.hour_angle(int(hv)) - RTBoss8SundialSkills.SECTOR_HALF
				game.draw_arc(c, lerpf(inner, outer, u), a0, a0 + RTBoss8SundialSkills.SECTOR_HALF * 2.0, 10, Color(PALE, 0.9), 5.0)
				_outline(game, pts, Color(HOT, 0.75 + 0.25 * sin(now * 24.0)), 3.0)
			else:
				_outline(game, pts, Color(SUN, 0.45), 2.0)
			# Algarismo perto do casco (fica na tela do celular), grande e com contorno.
			var label: Vector2 = c + Vector2.from_angle(RTBoss8SundialSkills.hour_angle(int(hv))) * LABEL_RADIUS
			var size: int = 46 if current else 32
			game._draw_centered_outlined(RTBoss8SundialSkills.roman(int(hv)), label, size, PALE if current else Color(SUN, 0.9), Color(0.18, 0.06, 0.02, 0.9), 4)
			if not current:
				# Ordem da sequencia: pontinhos embaixo do algarismo.
				for k in range(i - sk.blasted + 1):
					game.draw_circle(label + Vector2(-9.0 * float(i - sk.blasted) + 18.0 * float(k), 30), 4.5, Color(SUN, 0.9))
	for e in sk.echoes:
		var u2: float = clampf(float(e["t"]) / RTBoss8SundialSkills.HORA_ECHO, 0.0, 1.0)
		var ep := _sector(c, int(e["h"]), inner, outer)
		game.draw_colored_polygon(ep, Color(HOT, 0.08 + 0.3 * u2))
		_outline(game, ep, Color(1.0, 0.4, 0.1, 0.9), 3.0)
	for f in sk.flares:
		var k: float = 1.0 - float(f["t"]) / RTBoss8SundialSkills.HORA_FLARE
		var fp := _sector(c, int(f["h"]), inner * 0.8, outer)
		game.draw_colored_polygon(fp, Color(1.0, 0.9, 0.6, 0.55 * k))
		_outline(game, fp, Color(1.0, 1.0, 0.9, k), 4.0)


static func _draw_piao_path(game: Node, camera: Vector2, b8: RTBoss8Controller) -> void:
	var sk: RTBoss8SundialSkills = b8.sk
	if sk.path.size() < 2:
		return
	var now: float = float(game.time_alive)
	var prep: bool = b8.mode == "roll_prep"
	var pulse: float = 0.5 + 0.5 * sin(now * 20.0)
	var start: int = 0 if prep else sk.seg
	for i in range(start, sk.path.size() - 1):
		var a: Vector2 = Vector2(sk.path[i]) - camera
		var z: Vector2 = Vector2(sk.path[i + 1]) - camera
		if not prep and i == sk.seg:
			a = Vector2(game.boss_pos) - camera
		var fade: float = 1.0 if i == start else 0.6
		if prep:
			game.draw_line(a, z, Color(1.0, 0.4, 0.12, (0.12 + 0.12 * pulse) * fade), 92.0)
		game.draw_line(a, z, Color(1.0, 0.72, 0.3, 0.7 * fade), 3.0)
		var d: Vector2 = (z - a).normalized()
		var mid: Vector2 = a.lerp(z, 0.5)
		game.draw_colored_polygon(PackedVector2Array([mid + d * 22.0, mid - d * 10.0 + d.orthogonal() * 16.0, mid - d * 10.0 - d.orthogonal() * 16.0]), Color(1.0, 0.8, 0.4, 0.8 * fade))
		if i + 1 < sk.path.size() - 1:
			game.draw_arc(z, 30.0 + 6.0 * pulse, 0.0, TAU, 20, Color(1.0, 0.62, 0.2, 0.85 * fade), 3.0)
	var last: Vector2 = Vector2(sk.path[sk.path.size() - 1]) - camera
	game.draw_arc(last, 44.0, 0.0, TAU, 24, Color(PALE, 0.7), 2.0)


static func _draw_gnomon_edges(game: Node, camera: Vector2, b8: RTBoss8Controller) -> void:
	if b8.t < RTBoss8Controller.GNOMON_CHARGE * 0.5:
		return
	# Faiscas correndo pela borda da sombra: mostra onde o sol comeca.
	var origin: Vector2 = Vector2(game.boss_pos) - camera
	var now: float = float(game.time_alive)
	for side in [-1.0, 1.0]:
		var dir: Vector2 = Vector2.from_angle(b8.shadow_angle + RTBoss8Controller.GNOMON_HALF_WIDTH * float(side))
		for k in range(7):
			var u: float = fmod(now * 0.35 + float(k) / 7.0, 1.0)
			var p: Vector2 = origin + dir * (90.0 + u * (RTBoss8Controller.GNOMON_LENGTH - 90.0))
			game.draw_circle(p, 5.0 + 3.0 * b8.sun_power, Color(PALE, 0.65 * (1.0 - u) * b8.sun_power))


static func _draw_rewind_ghosts(game: Node, camera: Vector2, b8: RTBoss8Controller) -> void:
	if b8.sk.ecl_phase != 1:
		return
	var home: Vector2 = b8.shell_center() - camera
	var low: bool = game._runtime_visual_budget_active() or game.gfx_low_resource
	var drawn := 0
	for b in game.sertao_controller.bullets:
		if float(b.get("delay", 0.0)) <= 0.0 or int(b.get("fc", -1)) != RTSertaoController.COL_FROZEN:
			continue
		drawn += 1
		if low and drawn % 2 == 0:
			continue
		if drawn > 140:
			break
		game.draw_line(Vector2(b["p"]) - camera, home, Color(ECLIPSE, 0.13), 1.5)


# ================================================================ por cima do chefe
static func draw_boss_overlay(game: Node, camera: Vector2) -> void:
	var b8: RTBoss8Controller = game.boss8_controller
	var shell: Vector2 = b8.shell_center() - camera
	var now: float = float(game.time_alive)
	match b8.mode:
		"hora":
			# Anuncio: a hora da vez brilha no aro do casco (a badalada).
			var sk: RTBoss8SundialSkills = b8.sk
			var idx: int = mini(sk.hours.size() - 1, int(sk.hora_t / RTBoss8SundialSkills.HORA_REVEAL))
			if idx >= 0 and sk.hora_t < sk.reveal_total():
				for hv in sk.hours[idx]:
					var a: float = RTBoss8SundialSkills.hour_angle(int(hv))
					var rp: Vector2 = shell + Vector2(cos(a), sin(a) * RTBoss8Controller.RIM_FLATTEN) * RTBoss8Controller.RIM_RADIUS
					game.draw_circle(rp, 9.0, Color(PALE, 0.95))
					game.draw_arc(rp, 14.0 + 10.0 * fmod(sk.hora_t, RTBoss8SundialSkills.HORA_REVEAL) / RTBoss8SundialSkills.HORA_REVEAL, 0.0, TAU, 16, Color(SUN, 0.8), 2.0)
		"dizzy":
			for k in range(3):
				var a2: float = now * 5.0 + TAU * float(k) / 3.0
				game.draw_circle(shell + Vector2(cos(a2) * 46.0, -40.0 + sin(a2) * 12.0), 6.0, Color(PALE, 0.9))
		"cracked":
			var flash: float = 0.6 + 0.4 * sin(now * 14.0)
			var crack := PackedVector2Array([shell + Vector2(-40, -18), shell + Vector2(-14, -4), shell + Vector2(-20, 12), shell + Vector2(8, 4), shell + Vector2(4, 22), shell + Vector2(36, 10)])
			game.draw_polyline(crack, Color(0.15, 0.05, 0.25, 0.9), 6.0)
			game.draw_polyline(crack, Color(0.86, 0.7, 1.0, flash), 2.5)
			game.draw_circle(shell, 70.0 + 6.0 * flash, Color(0.86, 0.7, 1.0, 0.08 * flash))


# ================================================================ corpo (quadros do rework)
## Quadros do Codex (boss8_chime/dizzy/cracked): pe a 412 px do canvas de 420,
## 4 px acima do walk (416). Compensa so quando o quadro novo esta carregado.
const REWORK_PREFIXES := ["boss8_chime_", "boss8_dizzy_", "boss8_cracked_"]
const REWORK_FEET_PX := 4.0


static func is_rework_frame(tex: Texture2D, prefixes: Array) -> bool:
	var file: String = tex.resource_path.get_file()
	for p in prefixes:
		if file.begins_with(String(p)):
			return true
	return false


## Desenha o corpo ancorado nos pes com giro, esticada e inclinacao (sem sprite
## novo). `box_center` e o mesmo centro usado pelo _draw_entity_fit_flipped.
static func draw_anchored(game: Node, tex: Texture2D, box_center: Vector2, box: Vector2, flip: bool, tint: Color, feet_px: float = 0.0, rot: float = 0.0, stretch: Vector2 = Vector2.ONE, lean: float = 0.0) -> void:
	var ts: Vector2 = tex.get_size()
	var k: float = minf(box.x / ts.x, box.y / ts.y)
	var ds: Vector2 = ts * k
	var foot: Vector2 = box_center + Vector2(0, box.y * 0.5 + feet_px * k)
	var sx: float = -stretch.x if flip else stretch.x
	var x_axis := Vector2(sx, 0.0).rotated(rot)
	var y_axis := Vector2(lean, stretch.y).rotated(rot)
	game.draw_set_transform_matrix(Transform2D(x_axis, y_axis, foot))
	game.draw_texture_rect(tex, Rect2(Vector2(-ds.x * 0.5, -ds.y), ds), false, tint)
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Casco-de-Sol: devolve true se desenhou (quadro do rework ou tontura balancando).
static func draw_body(game: Node, b8: RTBoss8Controller, tex: Texture2D, screen: Vector2, size: Vector2, tint: Color) -> bool:
	var rework: bool = is_rework_frame(tex, REWORK_PREFIXES)
	if not rework and b8.mode != "dizzy":
		return false
	# Tonto: o corpo balanca em volta dos pes (o quadro so mexe a cabeca).
	var rot: float = sin(float(game.time_alive) * 5.5) * 0.05 if b8.mode == "dizzy" else 0.0
	draw_anchored(game, tex, screen, size, b8.facing < 0.0, tint, REWORK_FEET_PX if rework else 0.0, rot)
	return true
