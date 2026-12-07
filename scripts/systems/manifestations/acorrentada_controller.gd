class_name RTAcorrentadaController
extends RefCounted

## Acorrentada (05/12): Geovana bate com as correntes presas aos dois bracos.
## - ATK corpo a corpo: combo chicote E / chicote D / arco que abre e volta com tudo.
##   Correndo com Impulso alto, gira 360 graus para a corrente pegar embalo.
## - TP vira Pulo (RTAcorrentadaJump): 75% da distancia, recarga menor, passa por cima de
##   paredes, objetos e inimigos pequenos e escapa de tudo no chao enquanto esta no ar.
## - Passiva Impulso: correr antes de bater acumula dano. O teto e a velocidade maxima
##   dela (1 s correndo no maximo), entao mais velocidade = teto maior, sem limite fixo.
## - Q Agarrao (RTAcorrentadaGrapple): puxa inimigo pequeno, vai ate o grande, ao chefe
##   e a parede. Cada uso da dano extra temporario e impulso de velocidade por 1,5 s.
## - E Brasa: correntes incandescentes (queimacao), armadura extra e o Q vira Absorcao.
##   Fora da ult ela tem bonus de velocidade de ataque (some enquanto a ult esta ativa).
## - Reforco = Parry (RTAcorrentadaParry).
## O desenho das correntes, do pulo e dos estados fica em RTAcorrentadaChainRig e
## scripts/presentation/acorrentada_chain_presentation.gd.

const KEY := "acorrentada"
## Entrada do roster (main_runtime_state.MANIFESTATIONS aponta para ca).
const ROSTER_ENTRY: Dictionary = {
	"key": KEY,
	"name": "Acorrentada",
	"desc": "Corpo a corpo com correntes: correr antes de bater acumula Impulso, Q Agarrao puxa o alvo ou leva Geovana ate ele, E deixa as correntes em brasa (queimacao, armadura e Q vira Absorcao), o TP vira um Pulo por cima de paredes e inimigos pequenos e o Reforco e o Parry.",
	"icon": "manifestacao_acorrentada.png",
	"color": Color(0.74, 0.76, 0.82),
	"accent": Color(1.0, 0.46, 0.12),
}
const Grapple := preload("res://scripts/systems/manifestations/acorrentada_grapple.gd")
const Parry := preload("res://scripts/systems/manifestations/acorrentada_parry.gd")
const Jump := preload("res://scripts/systems/manifestations/acorrentada_jump.gd")
const ChainRig := preload("res://scripts/presentation/acorrentada_chain_rig.gd")

# --- ataque basico -----------------------------------------------------------------
const REACH := 250.0
const CHAIN_HIT_WIDTH := 40.0
const BOSS_DAMAGE_MULT := 1.08
const ATTACK_INTERVAL := 0.62
const BASE_DAMAGE_RATIO := 1.18
const COMBO: Array[String] = ["whip_l", "whip_r", "arc_snap"]
## windup: chain recua; strike: instante do acerto; total: fim da animacao;
## cancel: a partir daqui o proximo golpe pode encadear (mesclado).
const MOVES: Dictionary = {
	"whip_l": {"strike": 0.12, "total": 0.30, "cancel": 0.2, "damage": 1.0, "hand": -1},
	"whip_r": {"strike": 0.12, "total": 0.30, "cancel": 0.2, "damage": 1.0, "hand": 1},
	"arc_snap": {"strike": 0.24, "total": 0.44, "cancel": 0.34, "damage": 1.38, "hand": 0},
	"spin": {"strike": 0.3, "total": 0.44, "cancel": 0.38, "damage": 1.24, "hand": 0},
	"parry_l": {"strike": 0.05, "total": 0.5, "cancel": 0.5, "damage": 0.0, "hand": -1},
	"parry_both": {"strike": 0.05, "total": 0.5, "cancel": 0.5, "damage": 0.0, "hand": 0},
	"parry_r": {"strike": 0.05, "total": 0.5, "cancel": 0.5, "damage": 0.0, "hand": 1},
}
const ARC_HALF_ANGLE := 1.22
const ARC_KNOCKBACK := 340.0
const SPIN_RADIUS := 230.0
const SPIN_KNOCKBACK := 260.0
const SPIN_IMPULSO_RATIO := 0.55
const SPIN_MIN_GAP := 1.1
const MOVING_THRESHOLD := 0.2

# --- Impulso -------------------------------------------------------------------------
## Teto = velocidade maxima atual x este tempo (px). Dano extra = 0,6 x carga / 280 px.
const IMPULSO_CAP_SECONDS := 1.0
const IMPULSO_DAMAGE_PER_BASE_SPEED := 0.6
const IMPULSO_DECAY_PER_SECOND := 1.6
const IMPULSO_TELEPORT_STEP := 90.0

# --- ultimate ------------------------------------------------------------------------
const ULT_DURATION := 9.0
const ULT_ARMOR := 10.0
const ATTACK_SPEED_BONUS := 0.25
const BURN_DURATION := 2.6
const BURN_TICK := 0.4
const BURN_DAMAGE_RATIO := 0.14

# --- passiva do Agarrao ----------------------------------------------------------------
const GRAPPLE_SPEED_BUFF := 0.35
const GRAPPLE_SPEED_TIME := 1.5
const GRAPPLE_DAMAGE_BUFF := 0.22
const GRAPPLE_DAMAGE_TIME := 3.0
const SKILL_COOLDOWN := 6.0
const ABSORB_COOLDOWN := 3.6

const COLOR_IRON := Color(0.56, 0.58, 0.64)
const COLOR_HOT := Color(1.0, 0.46, 0.1)

var core: Node
var grapple: RTAcorrentadaGrapple = Grapple.new()
var parry: RTAcorrentadaParry = Parry.new()
var jump: RTAcorrentadaJump = Jump.new()
var rig: RTAcorrentadaChainRig = ChainRig.new()

var move: Dictionary = {}
var combo_index: int = 0
var last_spin_time: float = -99.0
var impulso: float = 0.0
var impulso_peak_flash: float = 0.0
var last_pos: Vector2 = Vector2.ZERO
var has_last_pos: bool = false
var measured_speed: float = 0.0
var ult_timer: float = 0.0
var speed_buff_timer: float = 0.0
var damage_buff_timer: float = 0.0
var burns: Dictionary = {}
var boss_burn: float = 0.0
var boss_burn_tick: float = 0.0
var pushes: Dictionary = {}
var _sfx_ready: bool = false


func configure(owner: Node) -> void:
	core = owner
	grapple.configure(owner, self)
	parry.configure(owner, self)
	jump.configure(owner, self)
	if not _sfx_ready and owner.has_method("_register_tone_sfx"):
		_sfx_ready = true
		owner._register_tone_sfx("atk_acorrentada_whip", [180.0, 360.0, 1080.0], 0.15, "metal", 0.62, 0.12)
		owner._register_tone_sfx("atk_acorrentada_heavy", [90.0, 180.0, 540.0], 0.24, "metal", 0.8, 0.2)
		owner._register_tone_sfx("acorrentada_clank", [420.0, 840.0, 1680.0], 0.09, "metal", 0.46, 0.06)
		owner._register_tone_sfx("acorrentada_parry", [880.0, 1320.0, 2640.0], 0.3, "glass", 0.9, 0.08)
		owner._register_tone_sfx("acorrentada_ignite", [70.0, 140.0, 280.0], 0.5, "hollow", 0.8, 0.25)


func reset() -> void:
	move = {}
	combo_index = 0
	last_spin_time = -99.0
	impulso = 0.0
	impulso_peak_flash = 0.0
	has_last_pos = false
	measured_speed = 0.0
	ult_timer = 0.0
	speed_buff_timer = 0.0
	damage_buff_timer = 0.0
	burns.clear()
	boss_burn = 0.0
	boss_burn_tick = 0.0
	pushes.clear()
	grapple.reset()
	parry.reset()
	jump.reset()
	rig.reset()


func enabled() -> bool:
	return core != null and String(core.manifestation_key) == KEY and String(core.active_character_key) != String(core.CHARACTER_HENRY)


# --- consultas usadas pelo core ------------------------------------------------------

func attack_interval() -> float:
	return ATTACK_INTERVAL


func base_damage() -> float:
	return float(core.PLAYER_BASE_DAMAGE) * BASE_DAMAGE_RATIO


func attack_speed_multiplier() -> float:
	if not enabled():
		return 1.0
	return 1.0 if ult_active() else 1.0 + ATTACK_SPEED_BONUS


func move_speed_multiplier() -> float:
	if not enabled():
		return 1.0
	return 1.0 + (GRAPPLE_SPEED_BUFF if speed_buff_timer > 0.0 else 0.0)


func armor() -> float:
	if not enabled():
		return 0.0
	return (ULT_ARMOR if ult_active() else 0.0) + parry.armor_bonus()


func skill_cooldown() -> float:
	return ABSORB_COOLDOWN if ult_active() else SKILL_COOLDOWN


func locks_movement() -> bool:
	if not enabled():
		return false
	return grapple.locks_movement() or jump.active


func invulnerable() -> bool:
	return enabled() and (parry.invulnerable() or jump.airborne())


## No ar (pulo): escapa de dano, efeitos e reposicionamentos de habilidades no chao.
func airborne() -> bool:
	return enabled() and jump.airborne()


## Pulo em andamento: passa por paredes e objetos (o clamp nao empurra).
func jumping() -> bool:
	return enabled() and jump.active


func ult_active() -> bool:
	return ult_timer > 0.0


func ult_ready() -> bool:
	return not ult_active() and float(core.time_alive) - float(core.last_secondary_time) >= float(core._secondary_skill_cooldown())


func skill_ready() -> bool:
	return float(core.time_alive) - float(core.last_skill_time) >= float(core._skill_cooldown())


## Teto do Impulso em px: depende da velocidade maxima atual (cartas, buffs, auras).
func impulso_cap() -> float:
	return maxf(1.0, float(core.player_speed) * move_speed_multiplier() * IMPULSO_CAP_SECONDS)


func impulso_ratio() -> float:
	return clampf(impulso / impulso_cap(), 0.0, 1.0)


func impulso_damage_multiplier() -> float:
	return 1.0 + IMPULSO_DAMAGE_PER_BASE_SPEED * impulso / float(core.PLAYER_BASE_SPEED)


func damage_multiplier() -> float:
	return 1.0 + (GRAPPLE_DAMAGE_BUFF if damage_buff_timer > 0.0 else 0.0)


## Altura do pulo para o sprite e as maos subirem.
func hop_height() -> float:
	return jump.height()


## Fator de tempo do mundo (camera lenta do parry). Chamado com o delta real.
func world_time_scale(real_delta: float) -> float:
	if not enabled():
		return 1.0
	var scale: float = parry.world_time_scale(real_delta)
	# Online a camera lenta desaceleraria a autoridade para todos: so o close fica.
	return 1.0 if bool(core.is_multiplayer) else scale


# --- entradas --------------------------------------------------------------------------

func try_attack() -> bool:
	if not enabled():
		return false
	if not move.is_empty() and float(move["t"]) < float(MOVES[String(move["kind"])]["cancel"]):
		return false
	if grapple.locks_movement() or parry.cine_active() or jump.active:
		return false
	if float(core.time_alive) - float(core.last_attack_time) < float(core._current_attack_interval()):
		return false
	var dir: Vector2 = core._aim_direction()
	if dir.length() <= 0.05:
		dir = Vector2(core.last_facing)
	dir = dir.normalized() if dir.length() > 0.05 else Vector2.RIGHT
	var input_move: Vector2 = core._read_move()
	var moving: bool = input_move.length() > MOVING_THRESHOLD
	var kind: String
	if moving and impulso_ratio() >= SPIN_IMPULSO_RATIO and float(core.time_alive) - last_spin_time >= SPIN_MIN_GAP:
		kind = "spin"
		last_spin_time = float(core.time_alive)
	else:
		kind = COMBO[combo_index % COMBO.size()]
		combo_index = (combo_index + 1) % COMBO.size()
	_start_move(kind, dir)
	core.last_attack_time = core.time_alive
	core._set_player_attack_visual_dir(dir)
	core._record_ressonancia_action("ATTACK")
	core._apply_aura_events(core.AuraSystem.on_attack(core.aura_state, {"pos": core.player_pos, "dir": dir, "kind": KEY}))
	return true


func _start_move(kind: String, dir: Vector2) -> void:
	var mult: float = impulso_damage_multiplier()
	var charged: float = impulso_ratio()
	impulso = 0.0
	move = {"kind": kind, "t": 0.0, "dir": dir, "impulso_mult": mult, "impulso_ratio": charged, "hit": false, "hand": int(MOVES[kind]["hand"])}
	rig.on_move_started(move)
	var pitch: float = 0.9 + 0.08 * float(combo_index)
	core._play_sfx("atk_acorrentada_heavy" if kind in ["arc_snap", "spin"] else "atk_acorrentada_whip", 0.05, 0.9, pitch)


func cast_skill(target_world: Variant) -> Vector2:
	var dir: Vector2 = core._ability_aim_direction()
	if target_world is Vector2:
		var to_target: Vector2 = Vector2(target_world) - Vector2(core.player_pos)
		if to_target.length() > 8.0:
			dir = to_target.normalized()
	if dir.length() <= 0.05:
		dir = Vector2(core.last_facing)
	dir = dir.normalized() if dir.length() > 0.05 else Vector2.RIGHT
	jump.land_now()
	if ult_active():
		grapple.begin_absorb()
		return Vector2(core.player_pos)
	grapple.begin_grapple(dir)
	on_grapple_used()
	return Vector2(core.player_pos) + dir * Grapple.RANGE


## Passiva do Agarrao: dano extra temporario e impulso de velocidade por 1,5 s.
func on_grapple_used() -> void:
	speed_buff_timer = GRAPPLE_SPEED_TIME
	damage_buff_timer = GRAPPLE_DAMAGE_TIME
	core._add_text("IMPULSO +%d%%" % int(round(GRAPPLE_SPEED_BUFF * 100.0)), Vector2(core.player_pos) + Vector2(0, -96), Color(1.0, 0.82, 0.42), 0.7, 17)


## TP da Acorrentada: pulo no lugar do teleporte, com os mesmos efeitos de cartas,
## auras e recarga do teleporte comum.
func begin_jump(target_world: Vector2) -> void:
	var from: Vector2 = core.player_pos
	move = {}
	grapple.cancel()
	var landing: Vector2 = jump.begin(target_world)
	core._interrupt_folego()
	core._apply_aura_events(core.AuraSystem.on_dash(core.aura_state, {"origin_pos": from, "target_pos": landing, "player_pos": from}))
	core._voraz_devour_dash(from, landing)
	core._grant_manto_impulso_shield()
	core._activate_passagem_intangivel()
	core.tp_cooldown_pending = true
	core.tp_cooldown_override = -1.0
	core._start_direct_teleport_cooldown()
	var cooldown: float = float(core._current_dash_cooldown())
	core._consume_ressonancia_action_bonus("TELEPORT", cooldown)
	core._record_ressonancia_action("TELEPORT", cooldown)
	core._grant_impulso_from_ready_action("TELEPORT")
	core._add_card_unlock_progress("teleports_used", 1.0)
	core._track_behavior_dash(from, landing)
	core._manifest_evolution_on_teleport(from, landing)
	core._send_network_ability_visual(core.NET_ABILITY_TELEPORT, from, landing, Jump.DURATION, Jump.HEIGHT)
	core._tutorial_note_action("dash")


func begin_ultimate() -> void:
	ult_timer = ULT_DURATION
	move = {}
	grapple.cancel()
	core._play_sfx("acorrentada_ignite", 0.02, 1.1, 0.9)
	core._spawn_radial_particles(core.player_pos, COLOR_HOT, 30)
	core._trigger_screen_shake(6.0, 0.22)
	core._add_text("CORRENTES EM BRASA", Vector2(core.player_pos) + Vector2(0, -112), COLOR_HOT, 1.3, 24)
	core._vibrate(60, 0.35)
	rig.on_ignite()


func press_parry() -> bool:
	if not enabled() or jump.active:
		return false
	return parry.press()


func intercept_hit(source: String, boss_ultimate: bool) -> bool:
	if not enabled():
		return false
	return parry.intercept(source, boss_ultimate)


# --- update ----------------------------------------------------------------------------

func update(delta: float) -> void:
	if not enabled():
		return
	_update_impulso(delta)
	speed_buff_timer = maxf(0.0, speed_buff_timer - delta)
	damage_buff_timer = maxf(0.0, damage_buff_timer - delta)
	impulso_peak_flash = maxf(0.0, impulso_peak_flash - delta)
	if ult_timer > 0.0:
		ult_timer = maxf(0.0, ult_timer - delta)
		if ult_timer <= 0.0:
			core._add_text("BRASA APAGOU", Vector2(core.player_pos) + Vector2(0, -96), COLOR_IRON, 0.8, 17)
	_update_move(delta)
	jump.update(delta)
	grapple.update(delta)
	parry.update(delta)
	_update_burns(delta)
	_update_pushes(delta)
	rig.update(self, delta)


func _update_impulso(delta: float) -> void:
	var pos: Vector2 = core.player_pos
	if not has_last_pos or delta <= 0.0:
		last_pos = pos
		has_last_pos = true
		return
	var step: float = pos.distance_to(last_pos)
	last_pos = pos
	if step > IMPULSO_TELEPORT_STEP:
		return
	measured_speed = step / delta
	# O pulo nao carrega Impulso (como o teleporte); so a corrida.
	if jump.active:
		return
	var cap: float = impulso_cap()
	var was_full: bool = impulso >= cap * 0.999
	if measured_speed > 12.0:
		impulso = minf(cap, impulso + step)
	else:
		impulso = maxf(0.0, impulso - cap * IMPULSO_DECAY_PER_SECOND * delta)
	if not was_full and impulso >= cap * 0.999:
		impulso_peak_flash = 0.35


## Usado pelo smoke e pelo GIF para simular corrida sem depender do input.
func feed_run(distance: float) -> void:
	impulso = minf(impulso_cap(), impulso + maxf(0.0, distance))


func _update_move(delta: float) -> void:
	if move.is_empty():
		return
	var kind: String = String(move["kind"])
	var spec: Dictionary = MOVES[kind]
	var before: float = float(move["t"])
	move["t"] = before + delta
	var now: float = float(move["t"])
	if not bool(move["hit"]) and now >= float(spec["strike"]):
		move["hit"] = true
		if float(spec["damage"]) > 0.0:
			_resolve_strike(move)
	if now >= float(spec["total"]):
		move = {}


# --- acerto ----------------------------------------------------------------------------

func strike_damage(spec_mult: float, impulso_mult: float) -> float:
	return float(core.player_damage) * spec_mult * impulso_mult * damage_multiplier()


func _resolve_strike(m: Dictionary) -> void:
	var kind: String = String(m["kind"])
	var dir: Vector2 = Vector2(m["dir"])
	var origin: Vector2 = core.player_pos
	var damage: float = strike_damage(float(MOVES[kind]["damage"]), float(m["impulso_mult"]))
	var hits: int = 0
	for enemy in core.enemies:
		if float(enemy.get("hp", 0.0)) <= 0.0:
			continue
		var pos: Vector2 = enemy["pos"]
		var radius: float = float(core._enemy_radius(enemy)) * 0.5
		if not _strike_covers(kind, origin, dir, pos, radius):
			continue
		hits += 1
		core._damage_enemy(enemy, damage, KEY)
		_apply_hit_effects(enemy, kind, origin, dir)
	if core.boss_active and float(core.boss_hp) > 0.0 and _strike_covers(kind, origin, dir, core.boss_pos, float(core._boss_hit_radius())):
		hits += 1
		core._damage_boss(damage * BOSS_DAMAGE_MULT, KEY)
		if ult_active():
			boss_burn = BURN_DURATION
	if core._arauto_active() and _strike_covers(kind, origin, dir, Vector2(core.arauto["pos"]), 60.0):
		hits += 1
		core._damage_arauto(damage, KEY)
	var tip: Vector2 = origin + dir * (REACH * 0.82 if kind != "spin" else 0.0)
	rig.on_strike(m, tip, hits > 0)
	if hits > 0:
		core._play_sfx("acorrentada_clank", 0.06, 0.8, 0.9 + randf() * 0.2)
		core._spawn_radial_particles(tip, COLOR_HOT if ult_active() else Color(0.9, 0.9, 0.96), 8 if kind in ["whip_l", "whip_r"] else 16)
	if kind in ["arc_snap", "spin"]:
		core._trigger_screen_shake(3.5 if hits > 0 else 1.5, 0.1)
	if float(m["impulso_ratio"]) >= 0.5 and hits > 0:
		core._add_text("IMPULSO x%.1f" % float(m["impulso_mult"]), tip + Vector2(0, -58), Color(1.0, 0.86, 0.36), 0.6, 18)


func _strike_covers(kind: String, origin: Vector2, dir: Vector2, pos: Vector2, radius: float) -> bool:
	var rel: Vector2 = pos - origin
	match kind:
		"spin":
			return rel.length() <= SPIN_RADIUS + radius
		"arc_snap":
			if rel.length() > REACH * 1.04 + radius:
				return false
			return rel.length() < 40.0 or absf(dir.angle_to(rel)) <= ARC_HALF_ANGLE
	var a: Vector2 = origin + dir * 26.0
	var b: Vector2 = origin + dir * REACH
	return _distance_to_segment(pos, a, b) <= CHAIN_HIT_WIDTH + radius


static func _distance_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var len_sq: float = ab.length_squared()
	if len_sq <= 0.0001:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _apply_hit_effects(enemy: Dictionary, kind: String, origin: Vector2, dir: Vector2) -> void:
	if ult_active():
		apply_burn(enemy)
	var away: Vector2 = Vector2(enemy["pos"]) - origin
	away = away.normalized() if away.length() > 0.5 else dir
	match kind:
		"arc_snap":
			push_enemy(enemy, away * ARC_KNOCKBACK)
		"spin":
			push_enemy(enemy, away * SPIN_KNOCKBACK)


func apply_burn(enemy: Dictionary) -> void:
	var uid: int = int(enemy.get("uid", -1))
	if uid < 0:
		return
	burns[uid] = {"t": BURN_DURATION, "tick": BURN_TICK}


func push_enemy(enemy: Dictionary, velocity: Vector2) -> void:
	var uid: int = int(enemy.get("uid", -1))
	if uid >= 0:
		pushes[uid] = velocity


func _update_burns(delta: float) -> void:
	if not burns.is_empty():
		var due: Dictionary = {}
		for uid in burns.keys():
			var burn: Dictionary = burns[uid]
			burn["t"] = float(burn["t"]) - delta
			burn["tick"] = float(burn["tick"]) - delta
			if float(burn["tick"]) <= 0.0:
				burn["tick"] = BURN_TICK
				due[uid] = true
			if float(burn["t"]) <= 0.0:
				burns.erase(uid)
		if not due.is_empty():
			var tick_damage: float = float(core.player_damage) * BURN_DAMAGE_RATIO
			for enemy in core.enemies:
				if due.has(int(enemy.get("uid", -1))) and float(enemy.get("hp", 0.0)) > 0.0:
					core._damage_enemy(enemy, tick_damage, "acorrentada_burn", false)
	if boss_burn > 0.0:
		boss_burn = maxf(0.0, boss_burn - delta)
		boss_burn_tick -= delta
		if boss_burn_tick <= 0.0:
			boss_burn_tick = BURN_TICK
			if core.boss_active and float(core.boss_hp) > 0.0:
				core._damage_boss(float(core.player_damage) * BURN_DAMAGE_RATIO, "acorrentada_burn")


func _update_pushes(delta: float) -> void:
	if pushes.is_empty():
		return
	for enemy in core.enemies:
		var uid: int = int(enemy.get("uid", -1))
		if not pushes.has(uid):
			continue
		var vel: Vector2 = pushes[uid]
		enemy["pos"] = Vector2(enemy["pos"]) + vel * delta
		vel = vel.move_toward(Vector2.ZERO, 1600.0 * delta)
		if vel.length() < 10.0:
			pushes.erase(uid)
		else:
			pushes[uid] = vel
	if pushes.size() > 64:
		pushes.clear()


# --- estados visuais (sem HUD: a propria corrente mostra) -------------------------------

## 0 = recarga/desativado, 1 = pronto, 2 = ativo.
func grapple_state() -> int:
	if grapple.busy():
		return 2
	return 1 if skill_ready() else 0


func parry_state() -> int:
	return parry.state()


func ult_state() -> int:
	if ult_active():
		return 2
	return 1 if ult_ready() else 0


func impulso_state() -> int:
	var r: float = impulso_ratio()
	if r >= 0.999:
		return 2
	return 1 if r >= 0.34 else 0
