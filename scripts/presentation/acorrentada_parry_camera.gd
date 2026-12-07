class_name RTAcorrentadaParryCamera
extends RefCounted

## Close do parry da Acorrentada: aproxima na Geovana enquanto o mundo fica em camera
## lenta (o fator de tempo vem de RTAcorrentadaParry) e escurece as bordas em vermelho,
## a raiva dela. Usa o canvas_transform do viewport como as outras cameras; chamado
## depois do RTRewindCamera.apply, que limpa o transform quando nao esta ativo.

const Parry := preload("res://scripts/systems/manifestations/acorrentada_parry.gd")


static func active(game: Node2D) -> bool:
	if String(game.mode) != "game" or String(game.manifestation_key) != "acorrentada":
		return false
	return game._acorrentada().parry.cine_active()


static func apply(game: Node2D, viewport: Vector2, camera: Vector2) -> void:
	if not active(game) or RTExecutionCamera.active(game) or RTRewindCamera.active(game):
		return
	var vp: Viewport = game.get_viewport()
	if vp == null:
		return
	var t: float = float(game._acorrentada().parry.cine_t)
	var s: float = Parry.zoom_at(t)
	var focus: Vector2 = Vector2(game.player_pos) - camera + Vector2(0.0, -20.0)
	var pull: float = clampf((s - 1.0) / (Parry.ZOOM - 1.0), 0.0, 1.0)
	var anchor: Vector2 = focus.lerp(viewport * 0.5, pull * 0.6)
	vp.canvas_transform = Transform2D(0.0, Vector2(s, s), 0.0, anchor - focus * s)


static func draw_overlay(game: Node2D, viewport: Vector2) -> void:
	if not active(game):
		return
	var vp: Viewport = game.get_viewport()
	if vp == null:
		return
	var t: float = float(game._acorrentada().parry.cine_t)
	var k: float = sin(clampf(t / Parry.CINE_TIME, 0.0, 1.0) * PI)
	game.draw_set_transform_matrix(vp.canvas_transform.affine_inverse())
	var edge: float = 70.0 * k
	var col := Color(0.42, 0.0, 0.04, 0.5 * k)
	game.draw_rect(Rect2(0.0, 0.0, viewport.x, edge), col, true)
	game.draw_rect(Rect2(0.0, viewport.y - edge, viewport.x, edge), col, true)
	game.draw_rect(Rect2(0.0, 0.0, edge * 0.8, viewport.y), col, true)
	game.draw_rect(Rect2(viewport.x - edge * 0.8, 0.0, edge * 0.8, viewport.y), col, true)
	var center: Vector2 = viewport * 0.5
	for i in range(14):
		var ang: float = float(i) * TAU / 14.0 + t * 0.6
		var dir: Vector2 = Vector2.from_angle(ang)
		var r0: float = minf(viewport.x, viewport.y) * 0.42
		game.draw_line(center + dir * r0, center + dir * (r0 + 120.0 * k), Color(1.0, 0.86, 0.5, 0.16 * k), 2.0)
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
