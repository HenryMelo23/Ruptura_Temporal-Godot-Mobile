class_name RTAcorrentadaJump
extends RefCounted

## Pulo da Acorrentada (05/12): troca o teleporte.
## - Mesmo papel do teleporte (fuga rapida para onde ela anda ou arrasta), 75% da
##   distancia e recarga menor.
## - No ar ela passa por cima de paredes, objetos e inimigos pequenos, e nao toma dano
##   nem efeito de nada no chao (ex.: ult do caranguejo, tiros, zonas).
## - Inimigo grande (elite ou raio grande), chefe ou Arauto no caminho barra o pulo: ela
##   bate e cai ali.
## - Decolagem e aterrissagem ficam no chao (janela no ar = AIR_START..AIR_END).
## Desenho: RTAcorrentadaSprites usa os quadros "hop" pelo progresso do pulo.

const DISTANCE_RATIO := 0.75
const COOLDOWN_RATIO := 0.72
const DURATION := 0.42
const HEIGHT := 46.0
const AIR_START := 0.12
const AIR_END := 0.88
## Folga do esbarrao em inimigo grande (px alem do raio do corpo dele).
const BUMP_PAD := 18.0
const LARGE_RADIUS := 44.0
const ARAUTO_RADIUS := 60.0

var core: Node
## RTAcorrentadaController (sem tipo para nao criar referencia ciclica de classe).
var ctl: RefCounted
var active: bool = false
var elapsed: float = 0.0
var origin: Vector2 = Vector2.ZERO
var target: Vector2 = Vector2.ZERO
var dir: Vector2 = Vector2.RIGHT
## "" (nada ainda), "landed" ou "bumped".
var last_result: String = ""


func configure(owner: Node, controller: RefCounted) -> void:
	core = owner
	ctl = controller


func reset() -> void:
	active = false
	elapsed = 0.0
	last_result = ""


func progress() -> float:
	return clampf(elapsed / DURATION, 0.0, 1.0)


## No ar: imune a dano e efeitos, passa por cima de inimigos pequenos.
func airborne() -> bool:
	if not active:
		return false
	var p: float = progress()
	return p >= AIR_START and p < AIR_END


func height() -> float:
	return sin(progress() * PI) * HEIGHT if active else 0.0


## Recarga do pulo a partir da recarga do teleporte (cartas e auras ja aplicadas fora).
static func cooldown_from(dash_cooldown: float) -> float:
	return maxf(0.5, dash_cooldown * COOLDOWN_RATIO)


## Comeca o pulo para onde o teleporte iria, encurtado para 75%. Devolve o destino.
func begin(target_world: Vector2) -> Vector2:
	var from: Vector2 = core.player_pos
	var to: Vector2 = target_world - from
	var distance: float = to.length()
	if distance <= 1.0:
		to = Vector2(core.last_facing)
		distance = float(core.PLAYER_DASH_DISTANCE)
	dir = to.normalized() if to.length() > 0.001 else Vector2.RIGHT
	origin = from
	var margin: Vector2 = core.PLAYER_WORLD_MARGIN
	target = (from + dir * distance * DISTANCE_RATIO).clamp(margin, Vector2(core.WORLD_SIZE) - margin)
	active = true
	elapsed = 0.0
	last_result = ""
	core._set_player_attack_visual_dir(dir)
	core._play_sfx("acorrentada_clank", 0.04, 0.7, 0.72)
	return target


## Encerra o pulo onde ela esta (o Agarrao no ar corta o pulo).
func land_now() -> void:
	if active:
		_land(false)


func update(delta: float) -> void:
	if not active:
		return
	elapsed += delta
	var p: float = progress()
	if airborne():
		core.player_control_immunity_timer = maxf(float(core.player_control_immunity_timer), 0.05)
	var desired: Vector2 = origin.lerp(target, _ease(p))
	if _blocked_at(desired):
		core.player_pos = Vector2(core.player_pos) - dir * 6.0
		_land(true)
		return
	core.player_pos = desired
	if p >= 1.0:
		_land(false)


## Inimigo grande, chefe ou Arauto a frente barra o pulo (nao da para passar por cima).
func _blocked_at(pos: Vector2) -> bool:
	for enemy in core.enemies:
		if float(enemy.get("hp", 0.0)) <= 0.0:
			continue
		var radius: float = float(core._enemy_radius(enemy))
		if not bool(enemy.get("elite", false)) and radius < LARGE_RADIUS:
			continue
		if _hits(pos, Vector2(enemy["pos"]), radius * 0.5):
			return true
	if bool(core.boss_active) and float(core.boss_hp) > 0.0 and _hits(pos, Vector2(core.boss_pos), float(core._boss_hit_radius())):
		return true
	if core._arauto_active() and _hits(pos, Vector2(core.arauto["pos"]), ARAUTO_RADIUS):
		return true
	return false


func _hits(pos: Vector2, body: Vector2, radius: float) -> bool:
	var rel: Vector2 = body - pos
	return rel.length() <= radius + BUMP_PAD and rel.dot(dir) > 0.0


func _land(bumped: bool) -> void:
	active = false
	elapsed = 0.0
	last_result = "bumped" if bumped else "landed"
	# Fora do ar o clamp volta a empurrar para fora de objetos solidos.
	core.player_pos = core._clamp_player_world(core.player_pos)
	var feet: Vector2 = Vector2(core.player_pos) + Vector2(0.0, 38.0)
	ctl.rig.on_strike({"kind": "land"}, feet, bumped)
	core._spawn_radial_particles(feet, Color(0.78, 0.72, 0.64), 12 if bumped else 8)
	core._trigger_screen_shake(4.0 if bumped else 2.0, 0.1)
	core._play_sfx("atk_acorrentada_heavy" if bumped else "acorrentada_clank", 0.04, 0.8, 0.8 if bumped else 1.1)
	if bumped:
		core._add_text("BARRADA", Vector2(core.player_pos) + Vector2(0, -88), Color(0.9, 0.9, 0.96), 0.6, 16)


static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)
