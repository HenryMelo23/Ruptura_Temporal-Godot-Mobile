class_name RTBoss1TideUlt
extends RefCounted

## Ultimate do Caranguejo (Boss 1, onda temporal) — 2026-11-27:
##  - Velocidade da onda cresce com a distancia ao caranguejo, na ida e na
##    volta: perto dele ela e lenta e legivel, longe ela dispara.
##  - Durante a ultimate, uma sequencia de relampagos cai onde a jogadora esta
##    e vai perseguindo, forcando-a a se mexer.
##  - Se a onda voltar sem pegar ninguem (a volta no tempo falhou), o
##    caranguejo dispara 6 sequencias de jato d'agua da posicao dele, com 0,8 a
##    1,0 s entre elas, mirando a jogadora na hora de cada uma.
##
## So a autoridade do mundo roda o estado (chamado do update do Boss 1 em
## EarlyBossController). A apresentacao le `strikes`, `drops` e `aims`.
## MULTIPLAYER (validacao adiada): mira o alvo da onda (local ou remoto);
## o dano remoto usa _damage_remote_player_in_radius, mas os efeitos nao vao
## por snapshot para as replicas ainda.

const WAVE_BASE_SPEED := 200.0
const WAVE_SPEED_PER_PX := 0.45
const WAVE_MAX_SPEED := 1500.0

const CHASE_INTERVAL := 0.55
const CHASE_WARNING := 0.7
const CHASE_RADIUS := 70.0
const CHASE_DAMAGE_RATE := 0.06
const CHASE_DAMAGE_FLAT := 18.0
const CHASE_LEAD := 0.18
const CHASE_FLASH := 0.28
const CHASE_LIMIT := 6

const JET_VOLLEYS := 6
const JET_INTERVAL_MIN := 0.8
const JET_INTERVAL_MAX := 1.0
const JET_FIRST_DELAY := 0.55
## Telegrafo da mira antes de cada jato (linha d'agua no chao).
const JET_AIM_TIME := 0.32
const JET_DROPS := 5
const JET_DROP_GAP := 0.05
const JET_SPEED := 640.0
const JET_RADIUS := 22.0
const JET_DAMAGE_RATE := 0.045
const JET_DAMAGE_FLAT := 14.0
const DROP_LIMIT := 40

## Volta no tempo (03/12). Antes: o caranguejo curava 40% da vida que faltava
## e a Geovana CURAVA 25% da vida que faltava (pegar a onda nao punia).
## Agora o caranguejo cura menos (BOSS1_REWIND_BOSS_HEAL = 25%) e cada vez que
## a onda pega alguem na mesma luta a volta cobra mais da Geovana: 6% da vida
## maxima na 1a, +4% a cada nova captura, ate 18%. Nunca mata (fica com 1).
const REWIND_TOLL_BASE := 0.06
const REWIND_TOLL_STEP := 0.04
const REWIND_TOLL_MAX := 0.18

var game: Node = null
## Relampagos telegrafados: {pos, t, warn, hit}. Depois do impacto ficam
## CHASE_FLASH s so para o clarao.
var strikes: Array[Dictionary] = []
var chase_cd := 0.0
## Jatos pendentes da sequencia pos-falha.
var volleys_left := 0
var volley_cd := 0.0
## Miras telegrafadas: {origin, dir, t}.
var aims: Array[Dictionary] = []
## Gotas do jato: {pos, dir, travel, delay, hit}.
var drops: Array[Dictionary] = []
var volleys_fired := 0
## Capturas pela onda nesta luta (zera no inicio de cada luta do Boss 1).
var rewind_catches := 0


func configure(root: Node) -> void:
	game = root


func reset() -> void:
	strikes.clear()
	aims.clear()
	drops.clear()
	chase_cd = 0.0
	volleys_left = 0
	volley_cd = 0.0
	volleys_fired = 0


## Mais longe do caranguejo = mais rapida (ida e volta).
static func wave_speed(radius: float) -> float:
	# 04/12: 1.5x mais rapida (RTBoss1Reach), sem passar do teto de antes.
	return minf(WAVE_MAX_SPEED, (WAVE_BASE_SPEED + WAVE_SPEED_PER_PX * maxf(0.0, radius)) * RTBoss1Reach.SPEED_MULT)


func active() -> bool:
	return not strikes.is_empty() or not aims.is_empty() or not drops.is_empty() or volleys_left > 0


func on_wave_started() -> void:
	reset()
	chase_cd = CHASE_INTERVAL


## A onda pegou alguem: a volta no tempo comeca, os relampagos param.
func on_rewind_started() -> void:
	strikes.clear()
	rewind_catches += 1


func reset_fight() -> void:
	reset()
	rewind_catches = 0


## Fracao da vida maxima cobrada na captura numero `catch_index` (1, 2, 3...).
static func rewind_toll(catch_index: int) -> float:
	return minf(REWIND_TOLL_MAX, REWIND_TOLL_BASE + REWIND_TOLL_STEP * float(maxi(1, catch_index) - 1))


## Vida final da Geovana depois da volta (a partir da vida na hora da captura).
func rewind_player_final_hp(hp: float, hp_max: float) -> int:
	return maxi(1, int(round(hp - hp_max * rewind_toll(rewind_catches))))


## A onda voltou ao caranguejo sem pegar ninguem: 6 jatos d'agua.
func on_wave_evaded() -> void:
	strikes = strikes.filter(func(s): return float(s["t"]) >= float(s["warn"]))
	volleys_left = JET_VOLLEYS
	volleys_fired = 0
	volley_cd = JET_FIRST_DELAY
	if game != null:
		game._add_text("JATOS D'ÁGUA", Vector2(game.boss_pos) + Vector2(-90, -150), Color(0.4, 0.82, 1.0), 1.4, 24)


func update(delta: float) -> void:
	if game == null:
		return
	if int(game.current_phase) != 1 or not bool(game.boss_active) or bool(game.boss_dead) or not game.boss1_rewind_sequence.is_empty():
		if active():
			reset()
		return
	if not game.boss1_time_wave.is_empty():
		_update_chase(delta)
	_update_strikes(delta)
	_update_volleys(delta)
	_update_drops(delta)


# ------------------------------------------------------------ relampagos

func _target_pos() -> Vector2:
	var peer: int = int(game.boss1_time_wave.get("target_peer", game._mp_unique_id())) if not game.boss1_time_wave.is_empty() else int(game._mp_unique_id())
	if peer == int(game._mp_unique_id()):
		return Vector2(game.player_pos)
	var state: Dictionary = game.net_players_by_peer.get(peer, {})
	return Vector2(state.get("pos", game.player_pos))


func _update_chase(delta: float) -> void:
	chase_cd -= delta
	if chase_cd > 0.0:
		return
	chase_cd = CHASE_INTERVAL
	var target: Vector2 = _target_pos()
	# Um pouco a frente de quem anda: parar ou seguir reto e pego.
	var lead: Vector2 = Vector2(game.last_facing) * float(game.player_speed) * CHASE_LEAD if target == Vector2(game.player_pos) else Vector2.ZERO
	if strikes.size() >= CHASE_LIMIT:
		strikes.pop_front()
	strikes.append({"pos": Vector2(game._clamp_player_world(target + lead)), "t": 0.0, "warn": CHASE_WARNING, "hit": false})
	game._play_sfx("boss_impact", 0.012, 0.28, 1.5)


func _update_strikes(delta: float) -> void:
	var i := 0
	while i < strikes.size():
		var s: Dictionary = strikes[i]
		var before: float = float(s["t"])
		s["t"] = before + delta
		if before < float(s["warn"]) and float(s["t"]) >= float(s["warn"]):
			_resolve_strike(s)
		if float(s["t"]) >= float(s["warn"]) + CHASE_FLASH:
			strikes.remove_at(i)
			continue
		i += 1


func _resolve_strike(s: Dictionary) -> void:
	var pos: Vector2 = Vector2(s["pos"])
	if Vector2(game.player_pos).distance_to(pos) <= CHASE_RADIUS and game._local_player_damageable_by_contact():
		s["hit"] = true
		game._damage_player(int(float(game.player_hp_max) * CHASE_DAMAGE_RATE + CHASE_DAMAGE_FLAT), "boss1_chase_lightning")
	if bool(game.is_multiplayer):
		game._damage_remote_player_in_radius(pos, CHASE_RADIUS, int(float(game.net_player_hp_max) * CHASE_DAMAGE_RATE + CHASE_DAMAGE_FLAT), "boss1_chase_lightning", s, "chase_remote")
	game.screen_shake_timer = maxf(float(game.screen_shake_timer), 0.12)
	game.screen_shake_strength = maxf(float(game.screen_shake_strength), 6.0)
	game._spawn_radial_particles(pos, Color(0.55, 0.9, 1.0), 6 if game._memory_saver_active() else 12)


# ------------------------------------------------------------- jatos

func _update_volleys(delta: float) -> void:
	for i in range(aims.size() - 1, -1, -1):
		aims[i]["t"] = float(aims[i]["t"]) + delta
		if float(aims[i]["t"]) >= JET_AIM_TIME:
			_fire_jet(aims[i])
			aims.remove_at(i)
	if volleys_left <= 0:
		return
	volley_cd -= delta
	if volley_cd > 0.0:
		return
	volleys_left -= 1
	volley_cd = game.rng.randf_range(JET_INTERVAL_MIN, JET_INTERVAL_MAX)
	var origin: Vector2 = Vector2(game.boss_pos)
	var dir: Vector2 = (_target_pos() - origin).normalized()
	if dir.length() < 0.05:
		dir = Vector2.LEFT
	aims.append({"origin": origin, "dir": dir, "t": 0.0})


func _fire_jet(aim: Dictionary) -> void:
	volleys_fired += 1
	var origin: Vector2 = Vector2(aim["origin"])
	var dir: Vector2 = Vector2(aim["dir"])
	for k in range(JET_DROPS):
		if drops.size() >= DROP_LIMIT:
			drops.pop_front()
		drops.append({"pos": origin + dir * 40.0, "dir": dir, "travel": 0.0, "delay": float(k) * JET_DROP_GAP, "hit": false, "seed": game.rng.randf()})
	game._play_sfx("boss_bubbles", 0.02, 0.55, 1.25)


func _update_drops(delta: float) -> void:
	var i := 0
	var damage_local: int = int(float(game.player_hp_max) * JET_DAMAGE_RATE + JET_DAMAGE_FLAT)
	while i < drops.size():
		var d: Dictionary = drops[i]
		if float(d["delay"]) > 0.0:
			d["delay"] = float(d["delay"]) - delta
			i += 1
			continue
		var prev: Vector2 = Vector2(d["pos"])
		var step: Vector2 = Vector2(d["dir"]) * JET_SPEED * RTBoss1Reach.JET_SPEED_MULT * delta
		d["pos"] = prev + step
		d["travel"] = float(d["travel"]) + step.length()
		if not bool(d["hit"]) and _segment_hits(prev, Vector2(d["pos"]), Vector2(game.player_pos), JET_RADIUS) and game._local_player_damageable_by_contact():
			d["hit"] = true
			game._damage_player(damage_local, "boss1_water_jet")
			game._spawn_radial_particles(Vector2(game.player_pos), Color(0.45, 0.8, 1.0), 5)
		if bool(game.is_multiplayer) and not bool(d["hit"]):
			if game._damage_remote_player_in_radius(Vector2(d["pos"]), JET_RADIUS, int(float(game.net_player_hp_max) * JET_DAMAGE_RATE + JET_DAMAGE_FLAT), "boss1_water_jet", d, "jet_remote"):
				d["hit"] = true
		# 04/12: o jato cruza o mapa todo (antes parava em 1500 px).
		if bool(d["hit"]) or float(d["travel"]) >= RTBoss1Reach.world_reach(game.WORLD_SIZE) or RTBoss1Reach.outside_world(Vector2(d["pos"]), game.WORLD_SIZE):
			drops.remove_at(i)
			continue
		i += 1


static func _segment_hits(a: Vector2, b: Vector2, p: Vector2, radius: float) -> bool:
	return Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) <= radius
