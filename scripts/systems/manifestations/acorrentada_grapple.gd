class_name RTAcorrentadaGrapple
extends RefCounted

## Q da Acorrentada.
## Agarrao: a corrente sai da mao esquerda e prende no primeiro alvo da linha.
## - inimigo pequeno: e puxado ate a frente dela (atordoado no caminho);
## - inimigo grande, Arauto ou chefe: ela vai ate ele e bate na chegada;
## - objeto do cenario com colisao ou a borda do mapa (parede): ela se puxa ate la.
## Absorcao (durante a ult): gira as correntes em volta de si; quem e atingido tem a
## vida drenada e cura a Geovana.

const RANGE := 430.0
const THROW_SPEED := 2100.0
const RETRACT_SPEED := 2600.0
const PULL_TIME := 0.2
const PULL_STOP := 62.0
const PULL_DAMAGE := 0.8
const PULL_STUN := 0.45
const ZIP_SPEED := 1500.0
const ZIP_MAX_TIME := 0.6
const ZIP_STOP_GAP := 30.0
const ZIP_DAMAGE := 1.25
const LARGE_RADIUS := 44.0
const WALL_PROBE := 10.0
const TIP_HIT_RADIUS := 18.0

const ABSORB_DURATION := 1.2
const ABSORB_RADIUS := 205.0
const ABSORB_TICK := 0.15
const ABSORB_DAMAGE := 0.42
const ABSORB_HEAL_RATIO := 0.3
const ABSORB_HEAL_CAP_RATIO := 0.18

var core: Node
var ctl: RefCounted

## "", "out", "pull", "zip", "retract"
var phase: String = ""
var dir: Vector2 = Vector2.RIGHT
var length: float = 0.0
var t: float = 0.0
var target_kind: String = ""
var target_enemy: Dictionary = {}
var anchor: Vector2 = Vector2.ZERO
var pull_from: Vector2 = Vector2.ZERO
var last_result: String = ""

var absorb_timer: float = 0.0
var absorb_tick: float = 0.0
var absorb_healed: float = 0.0
var drain_streaks: Array = []


func configure(owner: Node, controller: RefCounted) -> void:
	core = owner
	ctl = controller


func reset() -> void:
	phase = ""
	length = 0.0
	t = 0.0
	target_kind = ""
	target_enemy = {}
	last_result = ""
	absorb_timer = 0.0
	absorb_tick = 0.0
	absorb_healed = 0.0
	drain_streaks.clear()


func cancel() -> void:
	if phase != "":
		phase = "retract"
	target_enemy = {}


func busy() -> bool:
	return phase != "" or absorb_timer > 0.0


func locks_movement() -> bool:
	return phase == "zip"


func absorbing() -> bool:
	return absorb_timer > 0.0


## Ponta da corrente (mundo).
func tip() -> Vector2:
	match phase:
		"pull", "zip":
			return anchor
	return Vector2(core.player_pos) + dir * length


func begin_grapple(direction: Vector2) -> void:
	dir = direction.normalized()
	phase = "out"
	length = 0.0
	t = 0.0
	target_kind = ""
	target_enemy = {}
	last_result = ""
	core._play_sfx("atk_acorrentada_whip", 0.03, 1.0, 0.72)


func update(delta: float) -> void:
	_update_absorb(delta)
	match phase:
		"out":
			_update_out(delta)
		"pull":
			_update_pull(delta)
		"zip":
			_update_zip(delta)
		"retract":
			length = maxf(0.0, length - RETRACT_SPEED * delta)
			if length <= 0.0:
				phase = ""


func _update_out(delta: float) -> void:
	var origin: Vector2 = core.player_pos
	var prev_len: float = length
	length = minf(RANGE, length + THROW_SPEED * delta)
	var a: Vector2 = origin + dir * prev_len
	var b: Vector2 = origin + dir * length
	# Primeiro alvo ao longo do trecho que a ponta percorreu neste quadro.
	var best_along: float = INF
	var best_kind: String = ""
	var best_enemy: Dictionary = {}
	for enemy in core.enemies:
		if float(enemy.get("hp", 0.0)) <= 0.0:
			continue
		var along: float = _segment_hit(origin, a, b, Vector2(enemy["pos"]), float(core._enemy_radius(enemy)) * 0.7 + TIP_HIT_RADIUS)
		if along < best_along:
			best_along = along
			best_kind = "enemy"
			best_enemy = enemy
	if core.boss_active and float(core.boss_hp) > 0.0:
		var boss_along: float = _segment_hit(origin, a, b, core.boss_pos, float(core._boss_hit_radius()))
		if boss_along < best_along:
			best_along = boss_along
			best_kind = "boss"
	if core._arauto_active():
		var arauto_along: float = _segment_hit(origin, a, b, Vector2(core.arauto["pos"]), 56.0)
		if arauto_along < best_along:
			best_along = arauto_along
			best_kind = "arauto"
	var wall_along: float = _wall_along(origin, prev_len, length)
	if wall_along < best_along:
		best_along = wall_along
		best_kind = "wall"
	if best_kind == "":
		if length >= RANGE:
			phase = "retract"
			last_result = "miss"
		return
	length = best_along
	match best_kind:
		"enemy":
			if _is_large(best_enemy):
				_start_zip("enemy_large", best_enemy, Vector2(best_enemy["pos"]))
			else:
				_start_pull(best_enemy)
		"boss":
			_start_zip("boss", {}, core.boss_pos)
		"arauto":
			_start_zip("arauto", {}, Vector2(core.arauto["pos"]))
		"wall":
			_start_zip("wall", {}, origin + dir * best_along)
	core._play_sfx("acorrentada_clank", 0.04, 1.0, 0.8)
	core._spawn_radial_particles(anchor, Color(0.86, 0.86, 0.92), 10)


## Distancia ao longo da corrente em que o circulo encosta no trecho a-b (INF se nao).
static func _segment_hit(origin: Vector2, a: Vector2, b: Vector2, center: Vector2, radius: float) -> float:
	var ab: Vector2 = b - a
	var len_sq: float = ab.length_squared()
	var s: float = 0.0 if len_sq <= 0.0001 else clampf((center - a).dot(ab) / len_sq, 0.0, 1.0)
	var closest: Vector2 = a + ab * s
	if closest.distance_to(center) > radius:
		return INF
	return origin.distance_to(closest)


## Paredes: borda do mundo e objetos solidos pintados no chao (SDF dos colisores).
func _wall_along(origin: Vector2, from_len: float, to_len: float) -> float:
	var step_len: float = from_len
	while step_len <= to_len:
		var p: Vector2 = origin + dir * step_len
		var world: Vector2 = core.WORLD_SIZE
		if p.x <= 4.0 or p.y <= 4.0 or p.x >= world.x - 4.0 or p.y >= world.y - 4.0:
			return step_len
		if step_len > 40.0 and RTMapPropColliders.active(core) and RTMapPropColliders.distance_at(core, p) < WALL_PROBE:
			return step_len
		step_len += 12.0
	return INF


func _is_large(enemy: Dictionary) -> bool:
	return bool(enemy.get("elite", false)) or float(core._enemy_radius(enemy)) >= LARGE_RADIUS


func _start_pull(enemy: Dictionary) -> void:
	phase = "pull"
	t = 0.0
	target_kind = "enemy_small"
	target_enemy = enemy
	anchor = Vector2(enemy["pos"])
	pull_from = anchor
	enemy["stun"] = maxf(float(enemy.get("stun", 0.0)), PULL_TIME + PULL_STUN)
	last_result = "pull"


func _start_zip(kind: String, enemy: Dictionary, target_pos: Vector2) -> void:
	phase = "zip"
	t = 0.0
	target_kind = kind
	target_enemy = enemy
	anchor = target_pos
	last_result = "zip_" + kind


func _update_pull(delta: float) -> void:
	t += delta
	if target_enemy.is_empty() or float(target_enemy.get("hp", 0.0)) <= 0.0:
		phase = "retract"
		return
	var stop: Vector2 = Vector2(core.player_pos) + dir * PULL_STOP
	var p: float = clampf(t / PULL_TIME, 0.0, 1.0)
	var eased: float = 1.0 - pow(1.0 - p, 3.0)
	target_enemy["pos"] = pull_from.lerp(stop, eased)
	anchor = target_enemy["pos"]
	length = Vector2(core.player_pos).distance_to(anchor)
	if p >= 1.0:
		core._damage_enemy(target_enemy, ctl.strike_damage(PULL_DAMAGE, 1.0), "acorrentada")
		if ctl.ult_active():
			ctl.apply_burn(target_enemy)
		core._add_text("PUXOU", anchor + Vector2(0, -60), Color(0.92, 0.92, 1.0), 0.6, 17)
		target_enemy = {}
		phase = "retract"


func _update_zip(delta: float) -> void:
	t += delta
	match target_kind:
		"enemy_large":
			if target_enemy.is_empty() or float(target_enemy.get("hp", 0.0)) <= 0.0:
				phase = "retract"
				return
			anchor = target_enemy["pos"]
		"boss":
			anchor = core.boss_pos
		"arauto":
			if core._arauto_active():
				anchor = core.arauto["pos"]
	var player: Vector2 = core.player_pos
	var gap: float = ZIP_STOP_GAP
	match target_kind:
		"enemy_large":
			gap += float(core._enemy_radius(target_enemy)) * 0.6
		"boss":
			gap += float(core._boss_hit_radius()) * 0.6
		"arauto":
			gap += 40.0
	var to_anchor: Vector2 = anchor - player
	var remaining: float = to_anchor.length() - gap
	var arrived: bool = remaining <= 6.0 or t >= ZIP_MAX_TIME
	if not arrived:
		var step: float = minf(remaining, ZIP_SPEED * delta)
		var next: Vector2 = core._clamp_player_world(player + to_anchor.normalized() * step)
		if next.distance_to(player) < step * 0.25:
			arrived = true # preso no contorno: chegou o mais perto possivel
		core.player_pos = next
		if to_anchor.length() > 1.0:
			core.last_facing = to_anchor.normalized()
	length = Vector2(core.player_pos).distance_to(anchor)
	if arrived:
		_arrive()


func _arrive() -> void:
	var damage: float = ctl.strike_damage(ZIP_DAMAGE, 1.0)
	match target_kind:
		"enemy_large":
			if not target_enemy.is_empty() and float(target_enemy.get("hp", 0.0)) > 0.0:
				core._damage_enemy(target_enemy, damage, "acorrentada")
				if ctl.ult_active():
					ctl.apply_burn(target_enemy)
		"boss":
			if core.boss_active and float(core.boss_hp) > 0.0:
				core._damage_boss(damage, "acorrentada")
		"arauto":
			if core._arauto_active():
				core._damage_arauto(damage, "acorrentada")
		"wall":
			core._spawn_radial_particles(anchor, Color(0.7, 0.66, 0.58), 12)
	if target_kind != "wall":
		core._trigger_screen_shake(3.0, 0.08)
	target_enemy = {}
	phase = "retract"


# --- Absorcao ------------------------------------------------------------------------

func begin_absorb() -> void:
	absorb_timer = ABSORB_DURATION
	absorb_tick = 0.0
	absorb_healed = 0.0
	core._play_sfx("atk_acorrentada_heavy", 0.02, 1.0, 0.7)
	core._add_text("ABSORCAO", Vector2(core.player_pos) + Vector2(0, -104), Color(1.0, 0.5, 0.22), 0.9, 21)


func _update_absorb(delta: float) -> void:
	for streak in drain_streaks:
		streak["life"] = float(streak["life"]) - delta
	drain_streaks = drain_streaks.filter(func(s: Dictionary) -> bool: return float(s["life"]) > 0.0)
	if absorb_timer <= 0.0:
		return
	absorb_timer = maxf(0.0, absorb_timer - delta)
	absorb_tick -= delta
	if absorb_tick > 0.0:
		return
	absorb_tick = ABSORB_TICK
	var center: Vector2 = core.player_pos
	var damage: float = ctl.strike_damage(ABSORB_DAMAGE, 1.0)
	var dealt: float = 0.0
	for enemy in core.enemies:
		if float(enemy.get("hp", 0.0)) <= 0.0:
			continue
		var pos: Vector2 = enemy["pos"]
		if pos.distance_to(center) > ABSORB_RADIUS + float(core._enemy_radius(enemy)) * 0.5:
			continue
		var hp_before: float = float(enemy.get("hp", 0.0))
		core._damage_enemy(enemy, damage, "acorrentada_absorb", false)
		dealt += minf(damage, hp_before)
		ctl.apply_burn(enemy)
		if drain_streaks.size() < 18:
			drain_streaks.append({"from": pos, "life": 0.42, "max": 0.42})
	if core.boss_active and float(core.boss_hp) > 0.0 and Vector2(core.boss_pos).distance_to(center) <= ABSORB_RADIUS + float(core._boss_hit_radius()) * 0.6:
		core._damage_boss(damage, "acorrentada_absorb")
		dealt += damage
		if drain_streaks.size() < 18:
			drain_streaks.append({"from": Vector2(core.boss_pos), "life": 0.42, "max": 0.42})
	if dealt <= 0.0:
		return
	var cap: float = float(core.player_hp_max) * ABSORB_HEAL_CAP_RATIO
	var heal: float = minf(dealt * ABSORB_HEAL_RATIO, maxf(0.0, cap - absorb_healed))
	if heal >= 1.0:
		absorb_healed += heal
		core._heal_player(heal, "acorrentada_absorb", true)
