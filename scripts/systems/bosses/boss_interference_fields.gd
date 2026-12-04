extends RefCounted
## Interferencias de campo continuo (regra; o desenho mora em
## scripts/presentation/boss_interference_presentation.gd):
## - fase 1, MARE DO CRONOGUEJO: agua fora de um circulo em volta do altar. O
##   circulo encolhe a cada minuto ate sobrar so o altar (TIDE_MIN_RADIUS).
##   Na agua o jogador anda a TIDE_SLOW da velocidade: quem investiu em
##   velocidade de movimento ainda consegue farmar.
## - fase 2, SOPRO DO PINGUIM REI: vento empurra contra o movimento do jogador.
##   A cada WIND_PERIOD o vento vira (aviso de WIND_TURN_WARN, sopro fraco
##   durante a virada). A forca cresce por minuto.
## - fase 8, SOMBRA DO PONTEIRO: 1 (depois 2) sombras de ponteiro giram em volta
##   do altar; quem esta na sombra fica com o tempo lento.

const TIDE_STEPS := 6
const TIDE_MIN_RADIUS := 300.0
const TIDE_ADVANCE := 70.0
const TIDE_SLOW := 0.3

const WIND_BASE := 105.0
const WIND_PER_LEVEL := 25.0
const WIND_PERIOD := 12.0
const WIND_PERIOD_PER_LEVEL := 0.8
const WIND_PERIOD_MIN := 7.0
const WIND_TURN_WARN := 1.6
const WIND_TURN_FORCE := 0.3
const WIND_SPREAD := 0.5

const GNOMON_SPEED := 0.22
const GNOMON_SPEED_PER_LEVEL := 0.05
const GNOMON_WIDTH := 110.0
const GNOMON_WIDTH_PER_LEVEL := 16.0
const GNOMON_LENGTH := 4200.0
const GNOMON_SLOW := 0.4
const GNOMON_SLOW_TIME := 1.5
const GNOMON_SECOND_LEVEL := 3
const GNOMON_ARRIVE := 6.0


static func altar(game: Node) -> Vector2:
	return Vector2(game.experimental_phase_controller.boss_encounter_center())


# ------------------------------------------------------------ mare (1)
static func begin_tide(ctl, game: Node) -> void:
	ctl.tide_center = altar(game)
	var ws: Vector2 = Vector2(game.WORLD_SIZE)
	var far := 0.0
	for corner in [Vector2.ZERO, Vector2(ws.x, 0.0), Vector2(0.0, ws.y), ws]:
		far = maxf(far, Vector2(ctl.tide_center).distance_to(corner))
	ctl.tide_full = far + 40.0
	ctl.tide_radius = ctl.tide_full


## Raio seco que a mare quer alcancar neste nivel.
static func tide_target(ctl) -> float:
	var k: float = clampf(float(int(ctl.level) + 1) / float(TIDE_STEPS), 0.0, 1.0)
	return lerpf(float(ctl.tide_full), TIDE_MIN_RADIUS, k)


static func in_tide(ctl, pos: Vector2) -> bool:
	return pos.distance_to(ctl.tide_center) > float(ctl.tide_radius)


static func update_tide(ctl, game: Node, delta: float) -> void:
	ctl.tide_radius = move_toward(float(ctl.tide_radius), tide_target(ctl), TIDE_ADVANCE * delta)
	ctl.in_water = in_tide(ctl, Vector2(game.player_pos))
	if ctl.in_water and ctl.can_affect_player():
		ctl.water_mult = TIDE_SLOW
	for target_value in ctl.remote_targets():
		var target: Dictionary = target_value
		if in_tide(ctl, Vector2(target.get("pos", Vector2.ZERO))):
			ctl.remote_status(target, "slow", 0.7, "interference_tide", 0.45)


# ------------------------------------------------------------ sopro (2)
static func wind_strength(level: int) -> float:
	return WIND_BASE + WIND_PER_LEVEL * float(level)


static func wind_period(level: int) -> float:
	return maxf(WIND_PERIOD_MIN, WIND_PERIOD - WIND_PERIOD_PER_LEVEL * float(level))


## Contra o movimento do jogador (com um desvio para nao ficar previsivel).
static func against_player(game: Node) -> Vector2:
	var facing: Vector2 = Vector2(game.last_facing)
	if facing.length() < 0.1:
		facing = Vector2.RIGHT.rotated(game.rng.randf_range(-PI, PI))
	return (-facing.normalized()).rotated(game.rng.randf_range(-WIND_SPREAD, WIND_SPREAD))


static func begin_wind(ctl, game: Node) -> void:
	ctl.wind_dir = against_player(game)
	ctl.wind_next = ctl.wind_dir
	ctl.wind_timer = wind_period(int(ctl.level))
	ctl.wind_turn = 0.0


static func update_wind(ctl, game: Node, delta: float) -> void:
	if float(ctl.wind_turn) > 0.0:
		ctl.wind_turn = float(ctl.wind_turn) - delta
		if float(ctl.wind_turn) <= 0.0:
			ctl.wind_turn = 0.0
			ctl.wind_dir = ctl.wind_next
			ctl.wind_timer = wind_period(int(ctl.level))
	else:
		ctl.wind_timer = float(ctl.wind_timer) - delta
		if float(ctl.wind_timer) <= 0.0:
			ctl.wind_next = against_player(game)
			ctl.wind_turn = WIND_TURN_WARN
	var gust: float = 1.0 + 0.15 * sin(float(game.time_alive) * 2.3)
	var force: float = wind_strength(int(ctl.level)) * gust * (WIND_TURN_FORCE if float(ctl.wind_turn) > 0.0 else 1.0)
	ctl.wind_force = force
	ctl.push_player(Vector2(ctl.wind_dir) * force * delta)
	for target_value in ctl.remote_targets():
		ctl.remote_reposition(Dictionary(target_value), Vector2(ctl.wind_dir) * force * 0.12, "interference_wind", "interference_wind", 0.12)


# ------------------------------------------------------------ ponteiro (8)
static func gnomon_speed(level: int) -> float:
	return GNOMON_SPEED + GNOMON_SPEED_PER_LEVEL * float(level)


static func gnomon_width(level: int) -> float:
	return GNOMON_WIDTH + GNOMON_WIDTH_PER_LEVEL * float(level)


static func gnomon_angles(ctl) -> Array[float]:
	var out: Array[float] = [float(ctl.gnomon_angle)]
	if int(ctl.level) >= GNOMON_SECOND_LEVEL:
		out.append(float(ctl.gnomon_angle) + PI)
	return out


static func in_gnomon(ctl, pos: Vector2) -> bool:
	var rel: Vector2 = pos - Vector2(ctl.tide_center)
	var half: float = gnomon_width(int(ctl.level)) * 0.5
	for a in gnomon_angles(ctl):
		var dir := Vector2.from_angle(a)
		var along: float = rel.dot(dir)
		if along >= 0.0 and along <= GNOMON_LENGTH and absf(rel.dot(dir.orthogonal())) <= half:
			return true
	return false


static func begin_gnomon(ctl, game: Node) -> void:
	ctl.tide_center = altar(game)
	var to_player: Vector2 = Vector2(game.player_pos) - Vector2(ctl.tide_center)
	ctl.gnomon_angle = to_player.angle() - gnomon_speed(int(ctl.level)) * GNOMON_ARRIVE


static func update_gnomon(ctl, game: Node, delta: float) -> void:
	ctl.gnomon_angle = wrapf(float(ctl.gnomon_angle) + gnomon_speed(int(ctl.level)) * delta, -PI, PI)
	if in_gnomon(ctl, Vector2(game.player_pos)):
		ctl.slow_player(GNOMON_SLOW, GNOMON_SLOW_TIME, "TEMPO LENTO")
	for target_value in ctl.remote_targets():
		var target: Dictionary = target_value
		if in_gnomon(ctl, Vector2(target.get("pos", Vector2.ZERO))):
			ctl.remote_status(target, "slow", GNOMON_SLOW_TIME, "interference_gnomon", 0.45)
