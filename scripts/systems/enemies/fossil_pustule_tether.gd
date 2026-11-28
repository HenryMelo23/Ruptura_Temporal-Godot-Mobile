class_name RTFossilPustuleTether
extends RefCounted

## Cordao umbilical da Pustula Fossil. O cuspe virou um cordao de carne com
## ponta de osso afiada: quando acerta, a pustula ARRASTA o jogador ate ela
## (antes ela teleportava). Durante o puxao o jogador nao anda e nao toma golpe
## de outros inimigos; ao chegar, a pustula estoura e o liquido deixa a
## Geovana atordoada (STUN_TIME) ali mesmo. Se a pustula morrer, o cordao dela
## some na hora: o puxao para onde esta e o cordao ainda em voo e descartado.

const PULL_SPEED := 760.0
const MIN_TIME := 0.24
const MAX_TIME := 0.8
const ARRIVED_DISTANCE := 90.0
## Danos da propria pustula continuam valendo durante/depois do puxao.
const OWN_SOURCES: Array[String] = ["pustula_fossil_spit", "pustula_fossil_burn"]
const SPIT_TYPE := "pustula_fossil_spit"
## Atordoamento no ponto onde o liquido estoura (a pustula pegou a Geovana).
const STUN_TIME := 1.2

var core: Node = null
var active := false
var source_uid := -1
var from := Vector2.ZERO
var anchor := Vector2.ZERO
var t := 0.0
var duration := 0.0


func configure(owner: Node) -> void:
	core = owner


func reset() -> void:
	active = false
	source_uid = -1
	t = 0.0
	duration = 0.0


func is_pulling() -> bool:
	return active


func progress() -> float:
	return clampf(t / maxf(0.01, duration), 0.0, 1.0)


## Imunidade a golpes de outros inimigos enquanto o cordao arrasta.
func blocks_damage(source: String) -> bool:
	return active and not OWN_SOURCES.has(source)


func begin(pustule: Dictionary) -> bool:
	if core == null or bool(core.is_dead):
		return false
	if core.henry_incendiary_ability_controller.is_spin_invulnerable() or core.henry_colossus_ability_controller.is_leap_invulnerable():
		return false
	active = true
	source_uid = int(pustule.get("uid", -1))
	from = Vector2(core.player_pos)
	anchor = _destination(Vector2(pustule.get("pos", from)))
	t = 0.0
	duration = clampf(from.distance_to(anchor) / PULL_SPEED, MIN_TIME, MAX_TIME)
	core._add_text("PUXADA PELO CORDÃO", from + Vector2(-80, -76), Color(0.95, 0.62, 0.62), 0.8, 17)
	core._vibrate(60, 0.3)
	return true


func update(delta: float) -> void:
	if core == null:
		return
	if core._is_world_authority():
		discard_orphan_cords(core.enemy_bullets)
	if not active:
		return
	var pustule: Dictionary = core._fossil_pustule_by_uid(source_uid)
	if pustule.is_empty() or bool(core.is_dead):
		active = false
		# Ja chegou perto e a pustula estourou sozinha: e a pegada, atordoa.
		if not bool(core.is_dead) and _source_exploded() and Vector2(core.player_pos).distance_to(anchor) <= ARRIVED_DISTANCE:
			stun_player()
		# Morta de outro jeito: o cordao some na hora, sem estalo.
		return
	# A pustula pode se mexer: o destino acompanha a ponta do cordao.
	anchor = _destination(Vector2(pustule.get("pos", anchor)))
	t += delta
	var k: float = progress()
	# Comeca devagar (o cordao estica) e chega rapido (a pustula recolhe).
	core.player_pos = core._clamp_player_world(from.lerp(anchor, k * k))
	if k >= 1.0:
		active = false
		core._spawn_radial_particles(core.player_pos, Color(1.0, 0.58, 0.16), 12)
		core._vibrate(85, 0.42)
		core._explode_fossil_pustule(pustule)
		stun_player()


## A pustula pegou a Geovana: o liquido estoura e ela fica atordoada ali.
func stun_player() -> void:
	if core == null or bool(core.is_dead):
		return
	var stun: float = core._hostile_control_duration(STUN_TIME)
	core.player_stun_timer = maxf(float(core.player_stun_timer), stun)
	core._add_text("ATORDOADA %.1fs" % stun, Vector2(core.player_pos) + Vector2(-70, -60), Color(0.64, 1.0, 0.22), 0.9, 18)


## Cordao em voo cuja pustula ja morreu: some no mesmo quadro (nao segue
## voando nem acerta ninguem). Retorna quantos foram descartados.
func discard_orphan_cords(bullets: Array) -> int:
	var removed := 0
	for bullet in bullets:
		if String(bullet.get("type", "")) != SPIT_TYPE or float(bullet.get("life", 0.0)) <= 0.0:
			continue
		if core._fossil_pustule_by_uid(int(bullet.get("source_enemy_uid", -1))).is_empty():
			bullet["life"] = 0.0
			removed += 1
	return removed


func _source_exploded() -> bool:
	for enemy in core.enemies:
		if int(enemy.get("uid", -2)) == source_uid:
			return bool(enemy.get("pustule_exploded", false))
	return false


func _destination(pustule_pos: Vector2) -> Vector2:
	return pustule_pos.clamp(Vector2(40.0, 40.0), core.WORLD_SIZE - Vector2(40.0, 40.0))

