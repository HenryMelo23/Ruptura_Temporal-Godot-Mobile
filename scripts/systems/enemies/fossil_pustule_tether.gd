class_name RTFossilPustuleTether
extends RefCounted

## Cordao umbilical da Pustula Fossil. O cuspe virou um cordao de carne com
## ponta de osso afiada: quando acerta, a pustula ARRASTA o jogador ate ela
## (antes ela teleportava). Durante o puxao o jogador nao anda e nao toma golpe
## de outros inimigos; ao chegar, a pustula estoura e o liquido deixa a
## Geovana atordoada (STUN_TIME) ali mesmo. Se a pustula morrer, o cordao dela
## se desintegra (pedacos de carne caindo e a ponta de osso soltando, so
## visual): o puxao para onde esta e o cordao em voo deixa de acertar.
##
## 2026-11-27: errou o alvo? Quando a ponta passa do ponto mirado sem pegar
## ninguem, a pustula recolhe o cordao (volta sem dano) e lanca de novo assim
## que ele chega. Uma pustula tem no maximo um cordao no ar.

const PULL_SPEED := 760.0
const MIN_TIME := 0.24
const MAX_TIME := 0.8
const ARRIVED_DISTANCE := 90.0
## Danos da propria pustula continuam valendo durante/depois do puxao.
const OWN_SOURCES: Array[String] = ["pustula_fossil_spit", "pustula_fossil_burn"]
const SPIT_TYPE := "pustula_fossil_spit"
## Atordoamento no ponto onde o liquido estoura (a pustula pegou a Geovana).
const STUN_TIME := 1.2
## Recolher: passou do ponto mirado + folga -> volta mais rapido, sem dano.
const RETRACT_OVERSHOOT := 36.0
const RETRACT_SPEED_MULT := 2.3
const RETRACT_DONE_DISTANCE := 34.0
## Atraso entre o cordao voltar e o proximo lancamento.
const RELAUNCH_DELAY := 0.35
## Desintegracao visual quando a pustula morre.
const DISSOLVE_TIME := 0.75
const DISSOLVE_LIMIT := 8

var core: Node = null
var active := false
var source_uid := -1
var from := Vector2.ZERO
var anchor := Vector2.ZERO
var t := 0.0
var duration := 0.0
## Cordoes se desfazendo: {a, b, t, life, seed}. So desenho.
var dissolving: Array[Dictionary] = []


func configure(owner: Node) -> void:
	core = owner


func reset() -> void:
	dissolving.clear()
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
	if core.henry_incendiary_ability_controller.is_spin_invulnerable() or core.henry_colossus_ability_controller.is_leap_invulnerable() or core.acorrentada.airborne():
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
	_update_dissolving(delta)
	if core._is_world_authority():
		discard_orphan_cords(core.enemy_bullets)
		steer_cords(core.enemy_bullets)
	if not active:
		return
	var pustule: Dictionary = core._fossil_pustule_by_uid(source_uid)
	if pustule.is_empty() or bool(core.is_dead):
		active = false
		# Ja chegou perto e a pustula estourou sozinha: e a pegada, atordoa.
		if not bool(core.is_dead) and _source_exploded() and Vector2(core.player_pos).distance_to(anchor) <= ARRIVED_DISTANCE:
			stun_player()
		else:
			# Morta de outro jeito: o cordao preso nela se desintegra.
			dissolve(anchor, Vector2(core.player_pos))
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


## Cordao em voo cuja pustula ja morreu: sai do jogo no mesmo quadro (nao
## segue voando nem acerta ninguem) e vira desintegracao visual. Retorna
## quantos foram descartados.
func discard_orphan_cords(bullets: Array) -> int:
	var removed := 0
	for bullet in bullets:
		if String(bullet.get("type", "")) != SPIT_TYPE or float(bullet.get("life", 0.0)) <= 0.0:
			continue
		if core._fossil_pustule_by_uid(int(bullet.get("source_enemy_uid", -1))).is_empty():
			bullet["life"] = 0.0
			dissolve(Vector2(bullet.get("root_pos", bullet.get("source_enemy_pos", bullet["pos"]))), Vector2(bullet["pos"]))
			removed += 1
	return removed


## Autoridade, todo quadro: ancora a raiz na pustula viva, segura o proximo
## lancamento enquanto o cordao esta no ar e, se a ponta passou do ponto
## mirado, recolhe (sem dano) e rearma o lancamento quando ele chega.
## Retorna quantos cordoes estao voltando.
func steer_cords(bullets: Array) -> int:
	var retracting := 0
	for bullet in bullets:
		if String(bullet.get("type", "")) != SPIT_TYPE or float(bullet.get("life", 0.0)) <= 0.0:
			continue
		var pustule: Dictionary = core._fossil_pustule_by_uid(int(bullet.get("source_enemy_uid", -1)))
		if pustule.is_empty():
			continue
		var root: Vector2 = Vector2(pustule.get("pos", bullet.get("source_enemy_pos", bullet["pos"])))
		bullet["root_pos"] = root
		pustule["pustule_spit_cd"] = maxf(float(pustule.get("pustule_spit_cd", 0.0)), 0.25)
		var pos: Vector2 = Vector2(bullet["pos"])
		if not bool(bullet.get("retract", false)):
			var origin: Vector2 = Vector2(bullet.get("source_enemy_pos", root))
			if pos.distance_to(origin) < float(bullet.get("aim_dist", INF)) + RETRACT_OVERSHOOT:
				continue
			start_retract(bullet)
		retracting += 1
		var back: Vector2 = root - pos
		if back.length() <= RETRACT_DONE_DISTANCE:
			bullet["life"] = 0.0
			pustule["pustule_spit_cd"] = RELAUNCH_DELAY
			pustule["pustule_spit_flash"] = 0.3
			continue
		bullet["dir"] = back.normalized()
		bullet["life"] = maxf(float(bullet["life"]), 0.6)
	return retracting


func start_retract(bullet: Dictionary) -> void:
	bullet["retract"] = true
	# Voltando nao acerta: o raio de acerto zera (o core so compara distancia).
	bullet["hit_radius"] = 0.0
	bullet["speed_mult"] = float(bullet.get("speed_mult", 1.0)) * RETRACT_SPEED_MULT


## Cordao se desfazendo entre a (raiz) e b (ponta). Limite fixo de entradas.
func dissolve(a: Vector2, b: Vector2) -> void:
	if a.distance_to(b) < 4.0:
		return
	if dissolving.size() >= DISSOLVE_LIMIT:
		dissolving.pop_front()
	dissolving.append({"a": a, "b": b, "t": 0.0, "life": DISSOLVE_TIME, "seed": float(core.rng.randf() * 100.0) if core != null else 0.0})
	if core != null:
		core._spawn_radial_particles(a.lerp(b, 0.5), Color(0.62, 0.22, 0.26), 4 if core._memory_saver_active() else 9)


func _update_dissolving(delta: float) -> void:
	for i in range(dissolving.size() - 1, -1, -1):
		dissolving[i]["t"] = float(dissolving[i]["t"]) + delta
		if float(dissolving[i]["t"]) >= float(dissolving[i]["life"]):
			dissolving.remove_at(i)


func _source_exploded() -> bool:
	for enemy in core.enemies:
		if int(enemy.get("uid", -2)) == source_uid:
			return bool(enemy.get("pustule_exploded", false))
	return false


func _destination(pustule_pos: Vector2) -> Vector2:
	return pustule_pos.clamp(Vector2(40.0, 40.0), core.WORLD_SIZE - Vector2(40.0, 40.0))

