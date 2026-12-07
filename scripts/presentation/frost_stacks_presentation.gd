extends RefCounted

## Geada na Geovana (Sineiro e golpes do Boss 2): crosta de gelo no chao que
## cresce, um cristal orbitando e uma pedrinha acesa por carga, e um halo frio
## que fecha conforme as cargas sobem. Pulsa no teto.
static func draw(game: Node2D, camera: Vector2) -> void:
	var stacks: int = int(game.player_frost_stacks)
	if stacks <= 0:
		return
	var center: Vector2 = game.player_pos - camera
	var t: float = float(game.time_alive)
	var ratio: float = clampf(float(stacks) / float(game.FROST_MAX_STACKS), 0.0, 1.0)
	var chill := Color(0.58, 0.9, 1.0, 0.30 + 0.35 * ratio)
	# Geada crescente no chao: a crosta aumenta a cada carga (leitura no celular
	# sem precisar ler numero).
	var feet: Vector2 = center + Vector2(0.0, 26.0)
	var crust_rx: float = 20.0 + 18.0 * ratio
	var crust := PackedVector2Array()
	for i in range(18):
		var a: float = float(i) * TAU / 18.0
		var jag: float = 1.0 + (0.16 if i % 2 == 0 else -0.04) * ratio
		crust.append(feet + Vector2(cos(a) * crust_rx * jag, sin(a) * crust_rx * 0.42 * jag))
	game.draw_colored_polygon(crust, Color(0.8, 0.97, 1.0, 0.32 + 0.33 * ratio))
	crust.append(crust[0])
	game.draw_polyline(crust, Color(0.95, 1.0, 1.0, 0.6 + 0.35 * ratio), 2.0, true)
	# Contador: uma pedrinha por carga, cheias vs vazias, logo abaixo dos pes.
	var pip_count: int = int(game.FROST_MAX_STACKS)
	var plate_w: float = float(pip_count) * 16.0 + 6.0
	game.draw_rect(Rect2(feet + Vector2(-plate_w * 0.5, 13.0), Vector2(plate_w, 18.0)), Color(0.02, 0.05, 0.1, 0.62))
	for i in range(pip_count):
		var pip: Vector2 = feet + Vector2((float(i) - float(pip_count - 1) * 0.5) * 16.0, 22.0)
		var diamond := PackedVector2Array([pip + Vector2(0, -7.0), pip + Vector2(6.0, 0), pip + Vector2(0, 7.0), pip + Vector2(-6.0, 0)])
		var filled: bool = i < stacks
		game.draw_colored_polygon(diamond, Color(0.62, 0.95, 1.0, 0.95) if filled else Color(0.04, 0.1, 0.18, 0.55))
		diamond.append(diamond[0])
		game.draw_polyline(diamond, Color(1.0, 1.0, 1.0, 0.9) if filled else Color(0.55, 0.8, 0.95, 0.6), 1.0, true)
	if stacks >= int(game.FROST_MAX_STACKS):
		var pulse: float = 0.5 + 0.5 * sin(t * 8.0)
		game.draw_arc(center, 34.0 + pulse * 3.0, 0.0, TAU, 28, Color(0.85, 1.0, 1.0, 0.35 + 0.35 * pulse), 2.2, true)
	game.draw_arc(center, 30.0 - 4.0 * ratio, 0.0, TAU, 26, Color(chill.r, chill.g, chill.b, chill.a * 0.5), 1.6, true)
	for i in range(stacks):
		var ang: float = t * 1.5 + float(i) * TAU / float(maxi(1, stacks))
		var at: Vector2 = center + Vector2.from_angle(ang) * (26.0 + sin(t * 3.0 + float(i)) * 2.0) + Vector2(0.0, -18.0)
		var up: Vector2 = Vector2.from_angle(ang - PI * 0.5) * 7.0
		var side: Vector2 = Vector2.from_angle(ang) * 3.4
		var shard := PackedVector2Array([at + up, at + side, at - up * 0.55, at - side])
		game.draw_colored_polygon(shard, Color(0.72, 0.95, 1.0, 0.86))
		game.draw_polyline(PackedVector2Array([shard[0], shard[1], shard[2], shard[3], shard[0]]), Color(1.0, 1.0, 1.0, 0.9), 1.0, true)
