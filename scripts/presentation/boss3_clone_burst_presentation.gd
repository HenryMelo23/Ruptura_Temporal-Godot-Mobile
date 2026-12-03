class_name RTBoss3CloneBurstPresentation
extends RefCounted

## Aviso e estouro da explosao dos clones do Pai-Rato (RTBoss3CloneBurst).
## Desenhado DEPOIS do escuro do Miasma: o aviso aparece mesmo fora da luz.
## Leitura no toque: disco vermelho no chao + anel branco que fecha como um
## relogio + seta do clone ate o fim da linha. Somente leitura do estado.

const Burst = preload("res://scripts/systems/bosses/boss3_clone_burst.gd")
const DANGER := Color(1.0, 0.26, 0.16)
const HOT := Color(1.0, 0.9, 0.62)
const MOLD := Color(0.72, 1.0, 0.2)
const INK := Color(0.06, 0.05, 0.09)


static func draw(game: Node2D, camera: Vector2) -> void:
	var bursts: Array = game.boss3_clone_burst.bursts
	if bursts.is_empty():
		return
	var low: bool = bool(game.gfx_low_resource)
	for burst in bursts:
		var t: float = float(burst["t"])
		var count: int = int(burst["count"])
		_draw_dissolve(game, camera, burst, t)
		if t < Burst.WARN:
			_draw_arrow(game, camera, burst, t)
		for i in range(count):
			var center: Vector2 = Burst.blast_center(burst, i) - camera
			var fire_t: float = Burst.blast_time(i)
			if t < fire_t:
				_draw_warning(game, center, clampf(t / fire_t, 0.0, 1.0), low)
			elif t < fire_t + Burst.FLASH:
				_draw_blast(game, center, (t - fire_t) / Burst.FLASH, low)


static func _draw_warning(game: Node2D, center: Vector2, progress: float, low: bool) -> void:
	var r: float = Burst.BLAST_RADIUS
	var blink: float = 0.5 + 0.5 * sin(float(game.time_alive) * (10.0 + progress * 16.0))
	game.draw_circle(center, r, Color(DANGER, 0.14 + progress * 0.22 + blink * 0.06))
	game.draw_arc(center, r, 0.0, TAU, 40, Color(INK, 0.7), 6.0, true)
	game.draw_arc(center, r, 0.0, TAU, 40, Color(DANGER, 0.92), 3.0, true)
	# Anel que fecha: quando encosta no centro, estoura.
	var closing: float = lerpf(r, 6.0, progress)
	game.draw_arc(center, closing, 0.0, TAU, 32, Color(HOT, 0.85), 2.6 if low else 3.4, true)
	if not low:
		game.draw_circle(center, 6.0 + progress * 6.0, Color(HOT, 0.4 + blink * 0.4))


static func _draw_blast(game: Node2D, center: Vector2, k: float, low: bool) -> void:
	var r: float = Burst.BLAST_RADIUS * (0.7 + k * 0.5)
	var a: float = 1.0 - k
	game.draw_circle(center, r, Color(MOLD, 0.34 * a))
	game.draw_circle(center, r * (0.55 + k * 0.2), Color(HOT, 0.75 * a))
	game.draw_arc(center, r, 0.0, TAU, 36, Color(DANGER, 0.9 * a), 5.0, true)
	if not low:
		for j in range(6):
			var d: Vector2 = Vector2.from_angle(float(j) * TAU / 6.0 + k)
			game.draw_line(center + d * r * 0.5, center + d * r * (1.05 + k * 0.3), Color(MOLD, 0.8 * a), 3.0)


static func _draw_arrow(game: Node2D, camera: Vector2, burst: Dictionary, t: float) -> void:
	var dir: Vector2 = Vector2(burst["dir"])
	var start: Vector2 = Vector2(burst["origin"]) - camera
	var end: Vector2 = Burst.blast_center(burst, int(burst["count"]) - 1) - camera + dir * Burst.BLAST_RADIUS
	var alpha: float = 0.45 + 0.35 * sin(float(game.time_alive) * 14.0)
	game.draw_line(start, end, Color(INK, 0.55), 9.0)
	game.draw_line(start, end, Color(DANGER, alpha), 4.0)
	var side: Vector2 = dir.orthogonal() * 18.0
	game.draw_colored_polygon(PackedVector2Array([end + dir * 22.0, end + side, end - side]), Color(DANGER, 0.9))


## O clone se desfaz: a silhueta estica, perde cor e some em fatias.
static func _draw_dissolve(game: Node2D, camera: Vector2, burst: Dictionary, t: float) -> void:
	if t >= Burst.DISSOLVE:
		return
	var texture: Texture2D = game._boss_texture()
	if texture == null:
		return
	var k: float = t / Burst.DISSOLVE
	var size: Vector2 = game._boss_draw_size()
	var tex_size: Vector2 = texture.get_size()
	var fit: Vector2 = tex_size * minf(size.x / tex_size.x, size.y / tex_size.y)
	var p: Vector2 = Vector2(burst["origin"]) - camera
	var slices: int = 6
	for row in range(slices):
		var drift: float = (float(row % 2) * 2.0 - 1.0) * k * 26.0
		var dst := Rect2(p + Vector2(-fit.x * 0.5 + drift, size.y * 0.5 - fit.y * (1.0 + k * 0.25) + fit.y * (1.0 + k * 0.25) * float(row) / slices), Vector2(fit.x, fit.y * (1.0 + k * 0.25) / slices))
		var src := Rect2(0, tex_size.y * float(row) / slices, tex_size.x, tex_size.y / slices)
		game.draw_texture_rect_region(texture, dst, src, Color(MOLD.r, MOLD.g, MOLD.b, (1.0 - k) * 0.85))
