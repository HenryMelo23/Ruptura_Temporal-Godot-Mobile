class_name RTMapEdgeFramePresentation
extends RefCounted

## Moldura na borda do mapa (lote 03/12, abordagem A aprovada pelo usuario).
##
## Nada e desenhado no meio do mapa. A partir de NEAR_DISTANCE do limite do
## mundo, so do lado que o jogador esta encostando:
## - camada do mundo: "costura temporal" exatamente na linha do limite (brilho +
##   linha + fagulhas), com intensidade 0..1 pela proximidade;
## - camada de tela: vinheta suave na borda correspondente, na cor da fase;
## - encostar no limite dispara um pulso curto (anel + clarao na costura).
## Usa WORLD_SIZE + camera: vale no mapa grande definitivo, EX7 e classicos.
## Custo: so roda perto da borda; ~6 poligonos/linhas + ate 14 fagulhas por lado.

const NEAR_DISTANCE := 300.0
const TOUCH_DISTANCE := 16.0
const PULSE_TIME := 0.65
const PULSE_COOLDOWN := 0.9
const SPARK_STEP := 86.0
const VIGNETTE_MIN := 46.0
const VIGNETTE_MAX := 150.0

## Cor de cada fase (terreno): castelo, mundo branco, catedral, nexo, capsula,
## chaga, cinzas, sertao, cripta, bailao.
const PHASE_COLORS := {
	1: Color(0.72, 0.34, 1.0),
	2: Color(0.62, 0.9, 1.0),
	3: Color(0.56, 0.92, 0.32),
	4: Color(0.2, 0.86, 1.0),
	5: Color(1.0, 0.26, 0.32),
	6: Color(1.0, 0.66, 0.18),
	7: Color(1.0, 0.44, 0.16),
	8: Color(1.0, 0.82, 0.32),
	9: Color(0.58, 1.0, 0.86),
	10: Color(1.0, 0.36, 0.78),
}
const DEFAULT_COLOR := Color(0.36, 0.88, 0.87)

static var _pulse_start := -INF
static var _pulse_pos := Vector2.ZERO
static var _pulse_side := -1
static var _touching := false


static func phase_color(game: Node) -> Color:
	var phase: int = int(game.experimental_phase_controller.terrain_phase()) if game.experimental_phase_controller.uses_definitive_world() else int(game.current_phase)
	return PHASE_COLORS.get(phase, DEFAULT_COLOR)


static func active(game: Node) -> bool:
	return String(game.mode) in ["game", "boss_call", "pause_countdown", "paused"] and not bool(game.preview_capture_mode) and not game._merchant_dimension().active


## Distancia do jogador a cada lado do mundo: [esquerda, topo, direita, base].
static func edge_distances(game: Node) -> PackedFloat32Array:
	var pos: Vector2 = game.player_pos
	var world: Vector2 = game.WORLD_SIZE
	return PackedFloat32Array([pos.x, pos.y, world.x - pos.x, world.y - pos.y])


## 0 longe do limite, 1 encostado (curva suave).
static func intensity(distance: float) -> float:
	var x: float = clampf(1.0 - distance / NEAR_DISTANCE, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


static func max_intensity(game: Node) -> float:
	var best := 0.0
	for d in edge_distances(game):
		best = maxf(best, intensity(d))
	return best


static func pulse_ratio(game: Node) -> float:
	var age: float = float(game.time_alive) - _pulse_start
	return clampf(1.0 - age / PULSE_TIME, 0.0, 1.0) if age >= 0.0 else 0.0


static func _update_pulse(game: Node, distances: PackedFloat32Array) -> void:
	var side := -1
	for i in range(4):
		if distances[i] <= TOUCH_DISTANCE:
			side = i
	var now: float = float(game.time_alive)
	if side >= 0 and not _touching and now - _pulse_start >= PULSE_COOLDOWN:
		_pulse_start = now
		_pulse_side = side
		_pulse_pos = game.player_pos
	_touching = side >= 0


## Camada do mundo (abaixo das entidades): a costura no limite.
static func draw_world(game: Node2D, camera: Vector2, viewport: Vector2) -> void:
	if not active(game):
		return
	var distances := edge_distances(game)
	_update_pulse(game, distances)
	var color := phase_color(game)
	var world: Vector2 = game.WORLD_SIZE
	var t: float = float(game.time_alive)
	var pulse := pulse_ratio(game)
	for side in range(4):
		var k := intensity(distances[side])
		var p := pulse if side == _pulse_side else 0.0
		if k <= 0.01 and p <= 0.0:
			continue
		var a := maxf(k, p)
		# Segmento visivel da linha do limite, em coordenadas de tela.
		var vertical := side == 0 or side == 2
		var line_pos: float = (0.0 if side < 2 else (world.x if vertical else world.y)) - (camera.x if vertical else camera.y)
		var span_max: float = viewport.y if vertical else viewport.x
		if line_pos < -40.0 or line_pos > (viewport.x if vertical else viewport.y) + 40.0:
			continue
		var from := Vector2(line_pos, 0.0) if vertical else Vector2(0.0, line_pos)
		var to := Vector2(line_pos, span_max) if vertical else Vector2(span_max, line_pos)
		var inward := Vector2(1.0 if side == 0 else -1.0, 0.0) if vertical else Vector2(0.0, 1.0 if side == 1 else -1.0)
		var breathe := 0.82 + 0.18 * sin(t * 3.0)
		# Brilho em degrade para dentro do mapa.
		var glow_w := 26.0 + 30.0 * a
		var inner := inward * glow_w
		game.draw_polygon(PackedVector2Array([from, to, to + inner, from + inner]), PackedColorArray([Color(color, 0.34 * a * breathe), Color(color, 0.34 * a * breathe), Color(color, 0.0), Color(color, 0.0)]))
		game.draw_line(from, to, Color(color, 0.42 * a), 9.0)
		game.draw_line(from, to, Color(color.lightened(0.55), 0.92 * a), 2.5 + 2.5 * p)
		_draw_sparks(game, camera, side, line_pos, span_max, inward, color, a, t)
		if p > 0.0:
			var hit: Vector2 = _pulse_pos - camera
			hit = Vector2(line_pos, hit.y) if vertical else Vector2(hit.x, line_pos)
			var ring := (1.0 - p) * 120.0 + 16.0
			game.draw_arc(hit, ring, 0.0, TAU, 40, Color(color.lightened(0.4), 0.85 * p), 3.0, true)
			game.draw_line(hit - (to - from).normalized() * ring * 1.4, hit + (to - from).normalized() * ring * 1.4, Color(1.0, 1.0, 1.0, 0.75 * p), 4.0)


static func _draw_sparks(game: Node2D, camera: Vector2, side: int, line_pos: float, span_max: float, inward: Vector2, color: Color, a: float, t: float) -> void:
	var vertical := side == 0 or side == 2
	var offset: float = camera.y if vertical else camera.x
	var first: int = int(floor(offset / SPARK_STEP))
	var last: int = int(ceil((offset + span_max) / SPARK_STEP))
	for cell in range(first, last + 1):
		var h := absf(sin(float(cell) * 12.9898 + float(side) * 78.233) * 43758.5453)
		h = h - floor(h)
		var flicker := 0.5 + 0.5 * sin(t * (4.0 + h * 5.0) + h * TAU)
		if flicker < 0.35:
			continue
		var along: float = float(cell) * SPARK_STEP + h * SPARK_STEP - offset
		var rise := fmod(t * (18.0 + h * 22.0) + h * 40.0, 34.0)
		var base := Vector2(line_pos, along) if vertical else Vector2(along, line_pos)
		var spark := base + inward * (rise + 2.0)
		game.draw_circle(spark, 1.6 + 1.4 * flicker, Color(color.lightened(0.6), a * flicker * (1.0 - rise / 34.0)))


## Camada de tela (acima do mundo, abaixo do HUD): vinheta do lado que encosta.
static func draw_overlay(game: Node2D, camera: Vector2, viewport: Vector2) -> void:
	if not active(game):
		return
	var distances := edge_distances(game)
	var color := phase_color(game)
	var pulse := pulse_ratio(game)
	var world: Vector2 = game.WORLD_SIZE
	for side in range(4):
		var k := intensity(distances[side])
		var p := pulse if side == _pulse_side else 0.0
		if k <= 0.01 and p <= 0.0:
			continue
		var a := maxf(k, p)
		var depth := lerpf(VIGNETTE_MIN, VIGNETTE_MAX, a)
		var alpha := 0.38 * k + 0.32 * p
		# Ancora a vinheta no limite real quando ele esta na tela (overscan).
		var anchor: float
		match side:
			0: anchor = clampf(-camera.x, 0.0, viewport.x)
			1: anchor = clampf(-camera.y, 0.0, viewport.y)
			2: anchor = clampf(world.x - camera.x, 0.0, viewport.x)
			_: anchor = clampf(world.y - camera.y, 0.0, viewport.y)
		var quad: PackedVector2Array
		match side:
			0: quad = PackedVector2Array([Vector2(0, 0), Vector2(anchor + depth, 0), Vector2(anchor + depth, viewport.y), Vector2(0, viewport.y)])
			1: quad = PackedVector2Array([Vector2(0, 0), Vector2(viewport.x, 0), Vector2(viewport.x, anchor + depth), Vector2(0, anchor + depth)])
			2: quad = PackedVector2Array([Vector2(viewport.x, 0), Vector2(anchor - depth, 0), Vector2(anchor - depth, viewport.y), Vector2(viewport.x, viewport.y)])
			_: quad = PackedVector2Array([Vector2(0, viewport.y), Vector2(viewport.x, viewport.y), Vector2(viewport.x, anchor - depth), Vector2(0, anchor - depth)])
		var edge := Color(color.darkened(0.35), alpha)
		var clear := Color(color, 0.0)
		var colors := PackedColorArray([edge, clear, clear, edge]) if side in [0, 2] else PackedColorArray([edge, edge, clear, clear])
		game.draw_polygon(quad, colors)
