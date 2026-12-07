class_name RTOffscreenSpawnPolicy
extends RefCounted

## Spawns fora da visao (lote 03/12).
##
## Ondas, especiais, Larapio, Sineiro, Suturador e mini chefes nascem fora do
## retangulo visivel de qualquer jogador, com margem, e fora da colisao do mapa.
## Invocacoes de chefe, ovos, clones, ecos e punicoes (capsula) chamam
## `_spawn_enemy` com a posicao propria e nao passam por aqui.
##
## Custo: no maximo ATTEMPTS candidatos por spawn, cada um com 1 amostra de SDF.

const VIEW_MARGIN := 96.0
const WORLD_MARGIN := 46.0
const BODY_RADIUS := 22.0
const ATTEMPTS := 18
const EXTRA_DISTANCE_MIN := 24.0
const EXTRA_DISTANCE_MAX := 190.0
## Tamanho nominal da tela de um jogador remoto (o servidor nao conhece a dele).
const REMOTE_VIEW_SIZE := Vector2(1366.0, 768.0)


## Ponto de borda usado pelas ondas: o mesmo sorteio de antes, ja empurrado
## para fora da tela.
static func edge_point(game: Node) -> Vector2:
	return resolve(game, _legacy_edge_point(game))


static func _legacy_edge_point(game: Node) -> Vector2:
	if game.experimental_phase_controller.uses_definitive_world():
		return game.experimental_phase_controller.enemy_spawn_point()
	var world: Vector2 = game.WORLD_SIZE
	match game.rng.randi_range(0, 3):
		0:
			return Vector2(40, game.rng.randf_range(40, world.y - 40))
		1:
			return Vector2(world.x - 40, game.rng.randf_range(40, world.y - 40))
		2:
			return Vector2(game.rng.randf_range(40, world.x - 40), 40)
		_:
			return Vector2(game.rng.randf_range(40, world.x - 40), world.y - 40)


## Retangulos (em coordenadas do mundo) que algum jogador esta vendo.
static func view_rects(game: Node) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var viewport: Vector2 = game.get_viewport_rect().size
	if viewport.x < 8.0 or viewport.y < 8.0:
		viewport = REMOTE_VIEW_SIZE
	rects.append(Rect2(game._camera(viewport), viewport))
	if bool(game.is_multiplayer) or bool(game.local_coop.camera_active):
		var remote_size := Vector2(maxf(viewport.x, REMOTE_VIEW_SIZE.x), maxf(viewport.y, REMOTE_VIEW_SIZE.y))
		for target in game._combat_targets():
			var pos: Vector2 = Vector2(Dictionary(target).get("pos", game.player_pos))
			rects.append(Rect2(pos - remote_size * 0.5, remote_size))
	return rects


static func is_offscreen(game: Node, pos: Vector2, margin: float = VIEW_MARGIN) -> bool:
	return _inside_view_distance(view_rects(game), pos, margin) < 0.0


## Devolve `preferred` se ela ja esta fora da tela e livre; senao procura o
## ponto mais proximo da mesma direcao logo alem da borda da camera.
static func resolve(game: Node, preferred: Vector2, radius: float = BODY_RADIUS) -> Vector2:
	var rects := view_rects(game)
	var world: Vector2 = game.WORLD_SIZE
	var lo := Vector2(WORLD_MARGIN, WORLD_MARGIN)
	var hi := world - lo
	var colliders: bool = RTMapPropColliders.active(game)
	var start: Vector2 = _free(game, preferred.clamp(lo, hi), radius, colliders)
	if _inside_view_distance(rects, start, VIEW_MARGIN) < 0.0 and not _blocked(game, start, radius, colliders):
		return start
	var view: Rect2 = rects[0]
	var anchor := view.get_center()
	var base_angle: float = (preferred - anchor).angle() if preferred.distance_squared_to(anchor) > 1.0 else game.rng.randf_range(0.0, TAU)
	var best: Vector2 = start
	var best_score: float = -_inside_view_distance(rects, start, VIEW_MARGIN) - (1000.0 if _blocked(game, start, radius, colliders) else 0.0)
	for attempt in range(ATTEMPTS):
		# Alterna para os lados da direcao preferida: 0, +s, -s, +2s, -2s...
		var step := float((attempt + 1) / 2) * 0.42 * (1.0 if attempt % 2 == 1 else -1.0)
		var dir: Vector2 = Vector2.from_angle(base_angle + step + game.rng.randf_range(-0.08, 0.08))
		var reach: float = _ray_to_rect_edge(view, dir) + VIEW_MARGIN + game.rng.randf_range(EXTRA_DISTANCE_MIN, EXTRA_DISTANCE_MAX)
		var candidate: Vector2 = _free(game, (anchor + dir * reach).clamp(lo, hi), radius, colliders).clamp(lo, hi)
		var outside: float = -_inside_view_distance(rects, candidate, VIEW_MARGIN)
		var blocked: bool = _blocked(game, candidate, radius, colliders)
		if outside > 0.0 and not blocked:
			return candidate
		var score: float = outside - (1000.0 if blocked else 0.0)
		if score > best_score:
			best_score = score
			best = candidate
	return best


## > 0: dentro de algum retangulo ampliado pela margem (quanto); < 0: fora.
static func _inside_view_distance(rects: Array[Rect2], pos: Vector2, margin: float) -> float:
	var deepest := -INF
	for rect in rects:
		var grown := rect.grow(margin)
		var depth := minf(minf(pos.x - grown.position.x, grown.end.x - pos.x), minf(pos.y - grown.position.y, grown.end.y - pos.y))
		deepest = maxf(deepest, depth)
	return deepest


static func _ray_to_rect_edge(rect: Rect2, dir: Vector2) -> float:
	var half := rect.size * 0.5
	var tx := half.x / absf(dir.x) if absf(dir.x) > 0.0001 else INF
	var ty := half.y / absf(dir.y) if absf(dir.y) > 0.0001 else INF
	return minf(tx, ty)


static func _free(game: Node, pos: Vector2, radius: float, colliders: bool) -> Vector2:
	if not colliders:
		return pos
	return RTMapPropColliders.push_out(game, pos, radius)


static func _blocked(game: Node, pos: Vector2, radius: float, colliders: bool) -> bool:
	return colliders and RTMapPropColliders.blocked(game, pos, radius * 0.9)
