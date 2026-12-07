class_name RTAcorrentadaParry
extends RefCounted

## Parry da Acorrentada (botao de Reforco). Linha do tempo a partir do aperto:
##   0 .. STARTUP           ainda armando: o golpe entra normal ("nao deu tempo");
##   STARTUP .. WINDOW_END  ACERTO: bloqueia, close, camera lenta, tremor e contra-golpe;
##   WINDOW_END .. LATE_END "um pouco cedo": ela toma o golpe e fica atordoada;
##   depois de LATE_END sem nada vindo: "cedo demais", ganha um pouco de armadura.
## Ultimates de chefe nao aceitam parry (o aperto continua valendo para outro golpe).
## Setas no chao: ameacas que aceitam parry. Amarela enquanto da tempo (mais forte na
## hora certa); vermelha quando ja nao da tempo de apertar.

const STARTUP := 0.06
const ACTIVE := 0.24
const WINDOW_END := STARTUP + ACTIVE
const LATE_END := 0.66
const STUN_TIME := 0.7
const WHIFF_ARMOR := 6.0
const WHIFF_ARMOR_TIME := 2.5
const COOLDOWN_SUCCESS := 0.35
const COOLDOWN_FAIL := 1.4
const IFRAMES := 0.5
const CINE_TIME := 0.8
const SLOW_SCALE := 0.2
const ZOOM := 1.34
const THREAT_HORIZON := 0.9
const MAX_THREATS := 3
const ENEMY_BULLET_SPEED := 210.0
const CONTACT_SCAN := 170.0
const VARIANTS: Array[String] = ["parry_l", "parry_both", "parry_r"]
const VARIANT_DAMAGE: Array[float] = [2.2, 1.4, 1.8]
const NON_PARRYABLE_MARKERS: Array[String] = [
	"aura", "miasma", "queimacao", "burn", "pool", "zone", "veneno", "poison", "pheromone",
	"pact_", "bleed", "slime", "fire_wall", "ember", "rain", "blizzard", "heat", "corrup", "dot",
]

var core: Node
var ctl: RefCounted

var press_t: float = -1.0
var cooldown: float = 0.0
var cooldown_max: float = COOLDOWN_FAIL
var iframes: float = 0.0
var armor_timer: float = 0.0
var stance_flash: float = 0.0
var cine_t: float = -1.0
var variant: int = 0
var strike_dir: Vector2 = Vector2.RIGHT
var threats: Array[Dictionary] = []
var last_outcome: String = ""
var refuse_text_cd: float = 0.0
var successes: int = 0


func configure(owner: Node, controller: RefCounted) -> void:
	core = owner
	ctl = controller


func reset() -> void:
	press_t = -1.0
	cooldown = 0.0
	iframes = 0.0
	armor_timer = 0.0
	stance_flash = 0.0
	cine_t = -1.0
	variant = 0
	threats.clear()
	last_outcome = ""
	refuse_text_cd = 0.0
	successes = 0


func armor_bonus() -> float:
	return WHIFF_ARMOR if armor_timer > 0.0 else 0.0


func invulnerable() -> bool:
	return iframes > 0.0


func cine_active() -> bool:
	return cine_t >= 0.0


func cine_progress() -> float:
	return clampf(cine_t / CINE_TIME, 0.0, 1.0) if cine_t >= 0.0 else 0.0


## 0 = recarga, 1 = pronto, 2 = ativo (janela aberta ou contra-golpe).
func state() -> int:
	if press_t >= 0.0 or cine_active():
		return 2
	return 1 if cooldown <= 0.0 else 0


func cooldown_ratio() -> float:
	return clampf(1.0 - cooldown / maxf(0.01, cooldown_max), 0.0, 1.0)


func press() -> bool:
	if cooldown > 0.0:
		core._add_text("%.1fs" % cooldown, Vector2(core.player_pos) + Vector2(0, -88), Color(1.0, 0.84, 0.42), 0.4, 16)
		return false
	if press_t >= 0.0:
		return false
	press_t = 0.0
	stance_flash = 0.18
	core._play_sfx("acorrentada_clank", 0.02, 0.7, 1.25)
	return true


static func parryable(source: String) -> bool:
	for marker in NON_PARRYABLE_MARKERS:
		if source.contains(marker):
			return false
	return true


## true = o golpe foi aparado (o core nao aplica o dano).
func intercept(source: String, boss_ultimate: bool) -> bool:
	if press_t < 0.0 or not parryable(source):
		return false
	if boss_ultimate:
		if refuse_text_cd <= 0.0:
			refuse_text_cd = 0.8
			core._add_text("NAO DA PARA APARAR", Vector2(core.player_pos) + Vector2(0, -96), Color(1.0, 0.3, 0.26), 0.7, 17)
		last_outcome = "refused_boss_ult"
		return false
	if press_t < STARTUP:
		_finish("late", COOLDOWN_FAIL)
		return false
	if press_t <= WINDOW_END:
		_succeed()
		return true
	if press_t <= LATE_END:
		core.player_stun_timer = maxf(float(core.player_stun_timer), STUN_TIME)
		core._add_text("ATORDOADA", Vector2(core.player_pos) + Vector2(0, -92), Color(1.0, 0.62, 0.3), 0.8, 19)
		_finish("early_stun", COOLDOWN_FAIL)
		return false
	return false


func _finish(outcome: String, next_cooldown: float) -> void:
	last_outcome = outcome
	press_t = -1.0
	cooldown = next_cooldown
	cooldown_max = maxf(0.01, next_cooldown)


func _succeed() -> void:
	successes += 1
	_finish("success", COOLDOWN_SUCCESS)
	iframes = IFRAMES
	cine_t = 0.0
	# Alterna os tres golpes na ordem: esquerda, as duas, direita.
	variant = (successes - 1) % VARIANTS.size()
	strike_dir = _strike_direction()
	core._play_sfx("acorrentada_parry", 0.03, 1.0, 1.0)
	core._trigger_screen_shake(9.0, 0.32)
	core._vibrate(90, 0.6)
	core._add_text("PARRY!", Vector2(core.player_pos) + Vector2(0, -108), Color(1.0, 0.92, 0.36), 0.9, 26)
	core._spawn_radial_particles(Vector2(core.player_pos) + strike_dir * 40.0, Color(1.0, 0.9, 0.4), 22)
	_counter_strike()


func _strike_direction() -> Vector2:
	if not threats.is_empty():
		return Vector2(threats[0]["from"])
	var aim: Vector2 = core._aim_direction()
	if aim.length() > 0.05:
		return aim.normalized()
	return Vector2(core.last_facing).normalized() if Vector2(core.last_facing).length() > 0.05 else Vector2.RIGHT


## Os tres golpes: esquerda com forca (pancada em area), as duas (empurrao em cone) e
## direita (chicotada em linha).
func _counter_strike() -> void:
	var kind: String = VARIANTS[variant]
	ctl.move = {"kind": kind, "t": 0.0, "dir": strike_dir, "hop_dir": Vector2.ZERO, "impulso_mult": 1.0, "impulso_ratio": 0.0, "hit": true, "hand": int(ctl.MOVES[kind]["hand"])}
	ctl.rig.on_move_started(ctl.move)
	var origin: Vector2 = core.player_pos
	var damage: float = ctl.strike_damage(VARIANT_DAMAGE[variant], 1.0)
	var slam_center: Vector2 = origin + strike_dir * 170.0
	for enemy in core.enemies:
		if float(enemy.get("hp", 0.0)) <= 0.0:
			continue
		var pos: Vector2 = enemy["pos"]
		if not _counter_covers(pos, origin, slam_center, float(core._enemy_radius(enemy)) * 0.5):
			continue
		core._damage_enemy(enemy, damage, "acorrentada_parry")
		enemy["stun"] = maxf(float(enemy.get("stun", 0.0)), 0.6)
		if variant == 1:
			ctl.push_enemy(enemy, (pos - origin).normalized() * 560.0)
		if ctl.ult_active():
			ctl.apply_burn(enemy)
	if core.boss_active and float(core.boss_hp) > 0.0 and _counter_covers(core.boss_pos, origin, slam_center, float(core._boss_hit_radius())):
		core._damage_boss(damage, "acorrentada_parry")
	ctl.rig.on_strike(ctl.move, slam_center, true)


func _counter_covers(pos: Vector2, origin: Vector2, slam_center: Vector2, radius: float) -> bool:
	match variant:
		0:
			return pos.distance_to(slam_center) <= 120.0 + radius
		1:
			var rel: Vector2 = pos - origin
			return rel.length() <= 230.0 + radius and absf(strike_dir.angle_to(rel)) <= 0.9
	return RTAcorrentadaController._distance_to_segment(pos, origin, origin + strike_dir * 270.0) <= 48.0 + radius


func update(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)
	iframes = maxf(0.0, iframes - delta)
	armor_timer = maxf(0.0, armor_timer - delta)
	stance_flash = maxf(0.0, stance_flash - delta)
	refuse_text_cd = maxf(0.0, refuse_text_cd - delta)
	if press_t >= 0.0:
		press_t += delta
		if press_t > LATE_END:
			armor_timer = WHIFF_ARMOR_TIME
			core._add_text("+%d ARMADURA" % int(WHIFF_ARMOR), Vector2(core.player_pos) + Vector2(0, -88), Color(0.76, 0.82, 0.92), 0.6, 15)
			_finish("too_early_armor", COOLDOWN_FAIL)
	_scan_threats()


## Camera lenta: cai rapido para SLOW_SCALE, segura e volta suave. Usa o delta real.
func world_time_scale(real_delta: float) -> float:
	if cine_t < 0.0:
		return 1.0
	cine_t += real_delta
	if cine_t >= CINE_TIME:
		cine_t = -1.0
		return 1.0
	return slow_scale_at(cine_t)


static func slow_scale_at(t: float) -> float:
	if t < 0.05:
		return lerpf(1.0, SLOW_SCALE, t / 0.05)
	if t < 0.48:
		return SLOW_SCALE
	var p: float = clampf((t - 0.48) / (CINE_TIME - 0.48), 0.0, 1.0)
	return lerpf(SLOW_SCALE, 1.0, p * p * (3.0 - 2.0 * p))


static func zoom_at(t: float) -> float:
	if t < 0.1:
		var p: float = t / 0.1
		return lerpf(1.0, ZOOM, p * p * (3.0 - 2.0 * p))
	if t < 0.5:
		return ZOOM + sin((t - 0.1) * 30.0) * 0.006
	var q: float = clampf((t - 0.5) / (CINE_TIME - 0.5), 0.0, 1.0)
	return lerpf(ZOOM, 1.0, q * q * (3.0 - 2.0 * q))


# --- setas de aviso ------------------------------------------------------------------

func _scan_threats() -> void:
	threats.clear()
	# Mesmo em recarga a seta aparece: avisa o golpe; a cor diz se da tempo.
	var player: Vector2 = core.player_pos
	var world_mult: float = float(core.AuraSystem.world_multiplier(core.aura_state))
	for bullet in core.enemy_bullets:
		var source: String = String(bullet.get("type", "projetador"))
		if not parryable(source) or core._damage_source_is_boss_ultimate(source):
			continue
		var bdir: Vector2 = Vector2(bullet.get("dir", Vector2.ZERO))
		if bdir.length() < 0.1:
			continue
		bdir = bdir.normalized()
		var rel: Vector2 = player - Vector2(bullet["pos"])
		var along: float = rel.dot(bdir)
		if along <= 0.0:
			continue
		var hit_r: float = float(bullet.get("hit_radius", bullet.get("radius", 34.0)))
		var perp: float = (rel - bdir * along).length()
		if perp > hit_r + 10.0:
			continue
		var speed: float = maxf(1.0, ENEMY_BULLET_SPEED * float(bullet.get("speed_mult", 1.0)) * world_mult)
		var eta: float = maxf(0.0, along - sqrt(maxf(0.0, hit_r * hit_r - perp * perp))) / speed
		if eta <= THREAT_HORIZON:
			_add_threat(-bdir, eta)
	for enemy in core.enemies:
		if float(enemy.get("hp", 0.0)) <= 0.0 or float(enemy.get("stun", 0.0)) > 0.0:
			continue
		var rel_e: Vector2 = Vector2(enemy["pos"]) - player
		var dist: float = rel_e.length()
		if dist > CONTACT_SCAN or dist < 1.0:
			continue
		var reach: float = float(core._enemy_radius(enemy)) * 0.5 + 26.0
		var espeed: float = maxf(60.0, float(enemy.get("speed", 120.0)))
		var eta_e: float = maxf(0.0, dist - reach) / espeed
		if eta_e <= THREAT_HORIZON:
			_add_threat(rel_e / dist, eta_e)
	threats.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["eta"]) < float(b["eta"]))
	if threats.size() > MAX_THREATS:
		threats.resize(MAX_THREATS)


func _add_threat(from_dir: Vector2, eta: float) -> void:
	threats.append({"from": from_dir, "eta": eta})


## Cor da seta: 0 = amarela fraca (vem ai), 1 = amarela forte (aperte agora),
## 2 = vermelha (ja nao da tempo).
static func threat_tier(eta: float) -> int:
	if eta < STARTUP:
		return 2
	if eta <= WINDOW_END:
		return 1
	return 0
