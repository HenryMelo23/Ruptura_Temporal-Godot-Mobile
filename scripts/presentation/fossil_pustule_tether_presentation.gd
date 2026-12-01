class_name RTFossilPustuleTetherPresentation
extends RefCounted

## Desenho do cordao umbilical da Pustula Fossil: carne torcida que sai da
## pustula, com ponta de osso afiada. So le estado; placeholder procedural ate a
## arte dedicada (pedido em .agents/codex_requests/fossil_pustule_cord.md).

const FLESH := Color(0.62, 0.22, 0.26)
const FLESH_LIGHT := Color(0.92, 0.5, 0.52)
const VEIN := Color(0.42, 0.9, 0.2)
const BONE := Color(0.95, 0.9, 0.78)


## Cordao em voo (o antigo cuspe): da pustula ate a ponta do projetil.
static func draw_projectile(game: Node2D, bullet: Dictionary, camera: Vector2) -> void:
	var tip := Vector2(bullet["pos"]) - camera
	var dir := Vector2(bullet.get("dir", Vector2.LEFT)).normalized()
	var root := Vector2(bullet.get("source_enemy_pos", Vector2(bullet["pos"]) - dir * 120.0)) - camera
	var pustule: Dictionary = game._fossil_pustule_by_uid(int(bullet.get("source_enemy_uid", -1)))
	if pustule.is_empty() and int(bullet.get("source_enemy_uid", -1)) >= 0 and bool(game._is_world_authority()):
		return
	if not pustule.is_empty():
		root = Vector2(pustule.get("pos", root + camera)) - camera
	var retract: bool = bool(bullet.get("retract", false))
	# Recolhendo: o cordao afrouxa (mais barriga) e a ponta continua apontando
	# para fora, como quem e puxado de volta.
	_draw_cord(game, root, tip, float(bullet.get("phase", 0.0)) + float(game.time_alive) * 9.0, 0.6 if retract else 1.0)
	if retract and tip.distance_to(root) > 2.0:
		dir = (tip - root).normalized()
	_draw_tip(game, tip, dir)


## Cordao preso ao jogador durante o puxao.
static func draw_pull(game: Node2D, camera: Vector2) -> void:
	var tether: RTFossilPustuleTether = game.fossil_pustule_tether
	draw_dissolving(game, camera, tether)
	# Pustula morta: o cordao some no mesmo quadro, antes do proximo update.
	if not tether.is_pulling() or game._fossil_pustule_by_uid(tether.source_uid).is_empty():
		return
	var anchor := tether.anchor - camera
	var hooked := Vector2(game.player_pos) - camera + Vector2(0.0, 6.0)
	_draw_cord(game, anchor, hooked, float(game.time_alive) * 14.0, 1.0 + 0.4 * (1.0 - tether.progress()))
	var dir := (anchor - hooked).normalized()
	_draw_tip(game, hooked - dir * 6.0, -dir if dir.length() > 0.05 else Vector2.DOWN)


static func _draw_cord(game: Node2D, a: Vector2, b: Vector2, phase: float, tension: float) -> void:
	var length: float = a.distance_to(b)
	if length < 2.0:
		return
	var dir := (b - a) / length
	var side := dir.orthogonal()
	var segments: int = clampi(int(length / 14.0), 6, 28)
	var spine := PackedVector2Array()
	var twist := PackedVector2Array()
	for i in range(segments + 1):
		var u: float = float(i) / float(segments)
		var sag: float = sin(u * PI) * 10.0 / tension
		var wobble: float = sin(u * 9.0 + phase) * 3.0 / tension
		var p := a + dir * length * u + side * (sag + wobble)
		spine.append(p)
		twist.append(p + side * sin(u * 18.0 + phase) * 3.2)
	game.draw_polyline(spine, Color(0.18, 0.04, 0.06, 0.6), 9.0, true)
	game.draw_polyline(spine, FLESH, 6.0, true)
	game.draw_polyline(twist, FLESH_LIGHT, 1.8, true)
	game.draw_polyline(spine, Color(VEIN, 0.55), 1.0, true)


static func _draw_tip(game: Node2D, tip: Vector2, dir: Vector2) -> void:
	var side := dir.orthogonal()
	var spike := PackedVector2Array([tip + dir * 16.0, tip + side * 6.0, tip - dir * 6.0, tip - side * 6.0])
	game.draw_colored_polygon(spike, BONE)
	game.draw_polyline(PackedVector2Array([spike[0], spike[1], spike[2], spike[3], spike[0]]), Color(0.36, 0.3, 0.22, 0.9), 1.4, true)
	game.draw_circle(tip - dir * 6.0, 5.0, FLESH)


## Pustula morreu: o cordao rompe em pedacos de carne que caem, encolhem e
## escurecem; a ponta de osso solta e cai girando; gotas verdes respingam.
static func draw_dissolving(game: Node2D, camera: Vector2, tether: RTFossilPustuleTether) -> void:
	for entry in tether.dissolving:
		var k: float = clampf(float(entry["t"]) / maxf(0.01, float(entry["life"])), 0.0, 1.0)
		var a: Vector2 = Vector2(entry["a"]) - camera
		var b: Vector2 = Vector2(entry["b"]) - camera
		var length: float = a.distance_to(b)
		if length < 2.0:
			continue
		var dir: Vector2 = (b - a) / length
		var side: Vector2 = dir.orthogonal()
		var seed_v: float = float(entry.get("seed", 0.0))
		var pieces: int = clampi(int(length / 26.0), 4, 12)
		var fade: float = 1.0 - k
		var ease_k: float = k * k
		# Flash curto na ruptura.
		if k < 0.18:
			var flash: float = 1.0 - k / 0.18
			game.draw_circle(a.lerp(b, 0.5), 10.0 + 26.0 * k, Color(1.0, 0.82, 0.7, 0.35 * flash))
		for i in range(pieces):
			var u0: float = float(i) / float(pieces)
			var u1: float = float(i + 1) / float(pieces)
			var mid_u: float = (u0 + u1) * 0.5
			var h: float = sin(seed_v * 3.1 + float(i) * 12.9898) * 0.5 + 0.5
			# Cada pedaco solta para um lado e cai (y+) com "gravidade".
			var drift: Vector2 = side * (h - 0.5) * 46.0 * k + Vector2(0.0, 70.0 * ease_k * (0.6 + h))
			var shrink: float = lerpf(1.0, 0.25, k) * (0.8 + 0.2 * h)
			var sag: float = sin(mid_u * PI) * 10.0
			var center: Vector2 = a + dir * length * mid_u + side * sag + drift
			var half: Vector2 = dir * length * (u1 - u0) * 0.5 * shrink
			var spin: float = (h - 0.5) * 2.4 * k
			half = half.rotated(spin)
			var flesh: Color = FLESH.lerp(Color(0.2, 0.06, 0.08), k)
			game.draw_line(center - half, center + half, Color(0.12, 0.02, 0.04, 0.55 * fade), 8.0 * shrink, true)
			game.draw_line(center - half, center + half, Color(flesh, fade), 5.5 * shrink, true)
			game.draw_line(center - half * 0.6, center + half * 0.6, Color(VEIN, 0.5 * fade), 1.2, true)
			# Gotas verdes que respingam e somem.
			if i % 2 == 0:
				var drop: Vector2 = center + side * (h - 0.5) * 30.0 * k + Vector2(0.0, 40.0 * ease_k)
				game.draw_circle(drop, 2.6 * fade + 0.4, Color(VEIN, 0.75 * fade))
		# Ponta de osso cai girando e apaga.
		var tip_drop: Vector2 = b + Vector2(0.0, 90.0 * ease_k) + dir * 14.0 * k
		var tip_dir: Vector2 = dir.rotated(5.5 * k)
		var side_t: Vector2 = tip_dir.orthogonal()
		var spike := PackedVector2Array([tip_drop + tip_dir * 16.0, tip_drop + side_t * 6.0, tip_drop - tip_dir * 6.0, tip_drop - side_t * 6.0])
		game.draw_colored_polygon(spike, Color(BONE, fade))
