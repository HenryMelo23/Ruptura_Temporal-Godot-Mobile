class_name RTUmbraCandleVigil
extends RefCounted

## VIGILIA DAS VELAS — habilidade da dimensao NECROSE da UMBRA (acao "MIASMA").
## Substitui a Missa do Ninho (03/12, decisao do usuario): turibulos, medidor de
## desajuste, velas, coroinhas e sino eram coisa demais para o climax da luta.
##
## Regra (um objetivo por vez, sempre escrito na tela):
##  - Quando a UMBRA puxa a dimensao da Necrose, VELAS APAGADAS nascem
##    espalhadas pelo mapa (FIELD_COUNT). Ninguem joga vela: elas ja estao la.
##  - A habilidade sao 3 TOQUES do sino. A cada toque so algumas velas
##    (LIT_PER_TOLL) ACENDEM. "PEGUE A VELA": quem encosta numa vela acesa pega
##    a luz; as outras acesas se apagam. Se ninguem chega perto, a chama PULA
##    para outras velas a cada HOP_EVERY s (no maximo MAX_HOPS vezes); se
##    ninguem pegar em WAIT_LIMIT s, elas apagam.
##  - Quem pega passa a EMITIR LUZ em volta de si (sem sprite segurando vela)
##    e tem CARRY_TIME (6 s) para encostar na UMBRA: "LEVE A LUZ A UMBRA".
##    A UMBRA foge devagar (alcancavel). Encostou: explosao de luz, dano fixo e
##    atordoamento curto. A vela usada vira toco gasto no chao.
##  - A luz apagou: a jogadora fica EXPOSTA (os ataques da UMBRA doem mais por
##    EXPOSE_TIME s, acumulando a cada falha) e a UMBRA se cura um pouco.
##  - Durante a vigilia o resto do dano na UMBRA rende so OTHER_DAMAGE_MULT.
##  - Balanceamento: as 3 velas somam no maximo 12% da vida maxima e nunca
##    descem a UMBRA abaixo de HP_FLOOR (a habilidade e DELA: o saldo esperado
##    favorece a UMBRA se a jogadora errar).
##
## O campo de velas fica em meta do core (META_FIELD) enquanto a dimensao for
## a Necrose; a rodada fica num hazard de phase5_hazards (kind "vigilia"); so
## a autoridade roda. A exposicao tambem fica em meta (sobrevive ao hazard).
## MULTIPLAYER (validacao adiada): qualquer alvo de _combat_targets pega a
## luz e entrega; a exposicao/multiplicador so vale para o jogador local da
## autoridade; o campo (meta) nao vai no snapshot.

const BossBody = preload("res://scripts/systems/bosses/boss_body_physics.gd")
const KIND := "vigilia"
const ROUNDS := 3
const FIELD_COUNT := 9
const FIELD_MIN_GAP := 230.0
const FIELD_RISE_STAGGER := 0.12
const LIT_PER_TOLL := 2
const TOLL_LEAD := 0.9
const HOP_EVERY := 2.2
const IGNITE_TIME := 0.35
const WAIT_LIMIT := 7.0
## A chama so pula se ninguem estiver perto de uma vela acesa.
const HOP_SAFE_RADIUS := 230.0
const MAX_HOPS := 2
const CARRY_TIME := 6.0
const ROUND_GAP := 1.0
const PICK_RADIUS := 52.0
const DELIVER_EXTRA := 30.0
const LIGHT_MIN_FROM_UMBRA := 260.0
const LIGHT_MIN_FROM_PLAYER := 220.0
const CANDLE_DAMAGE := 0.04
const HP_FLOOR := 0.10
const CANDLE_STUN := 1.0
const OTHER_DAMAGE_MULT := 0.5
const EXPOSE_TIME := 8.0
const EXPOSE_BASE := 1.35
const EXPOSE_STEP := 0.15
const EXPOSE_MAX := 1.65
const FAIL_HEAL := 0.02
const FLEE_SPEED := 125.0
const FX_LIFE := 0.8
const META_FIELD := &"umbra_vigil_field"
const META_EXPOSED_UNTIL := &"umbra_vigil_exposed_until"
const META_EXPOSED_MULT := &"umbra_vigil_exposed_mult"


# ------------------------------------------------------------ campo de velas

## Gancho da transmutacao para a Necrose: nasce um campo novo de velas.
static func on_necrose_transmute(core: Node) -> void:
	core.set_meta(META_FIELD, _make_field(core))


## Campo atual (vazio fora da Necrose). `make` cria se faltar.
static func field(core: Node, make: bool = false) -> Array:
	if int(core.current_phase) != 5 or String(core.boss5_dimension) != "necrose":
		if core.has_meta(META_FIELD):
			core.remove_meta(META_FIELD)
		return []
	if not core.has_meta(META_FIELD):
		if not make:
			return []
		core.set_meta(META_FIELD, _make_field(core))
	return core.get_meta(META_FIELD)


static func _make_field(core: Node) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = int(core.rng.randi())
	var center: Vector2 = core.experimental_phase_controller.boss_encounter_center()
	var out: Array = []
	var tries := 0
	while out.size() < FIELD_COUNT and tries < 400:
		tries += 1
		var p: Vector2 = center + Vector2.from_angle(r.randf_range(0.0, TAU)) * sqrt(r.randf()) * 720.0
		p = core.experimental_phase_controller.clamp_to_boss_encounter(p, Vector2(140, 140))
		var ok := true
		for c in out:
			if Vector2(c["pos"]).distance_to(p) < FIELD_MIN_GAP:
				ok = false
				break
		if ok:
			out.append({"pos": p, "state": "unlit", "at": float(core.time_alive) + FIELD_RISE_STAGGER * float(out.size())})
	return out


## Segundos desde a ultima troca de estado da vela (nascer, acender, apagar, gastar).
static func age(core: Node, c: Dictionary) -> float:
	return float(core.time_alive) - float(c.get("at", 0.0))


static func _lit(core: Node) -> Array:
	return field(core).filter(func(c): return String(c["state"]) == "lit")


## Acende `count` velas apagadas longe da UMBRA e de quem esta perto.
## `near` (opcional) puxa a 1a para perto do ponto escolhido pela UMBRA.
static func _light(core: Node, count: int, near: Vector2 = Vector2.INF, exclude: Array = []) -> void:
	var options: Array = field(core).filter(func(c): return String(c["state"]) == "unlit" and not exclude.has(c["pos"]) and Vector2(c["pos"]).distance_to(core.boss_pos) >= LIGHT_MIN_FROM_UMBRA and not _anyone_near(core, Vector2(c["pos"]), LIGHT_MIN_FROM_PLAYER))
	if options.size() < count:
		options = field(core).filter(func(c): return String(c["state"]) == "unlit" and not exclude.has(c["pos"]))
	options.shuffle()
	if near != Vector2.INF:
		options.sort_custom(func(a, b): return Vector2(a["pos"]).distance_to(near) < Vector2(b["pos"]).distance_to(near))
	for i in range(mini(count, options.size())):
		options[i]["state"] = "lit"
		options[i]["at"] = float(core.time_alive)


static func _snuff_lit(core: Node, h: Dictionary, fx: bool) -> void:
	for c in _lit(core):
		c["state"] = "unlit"
		c["at"] = float(core.time_alive) - 99.0
		if fx:
			_fx(h, "snuff", Vector2(c["pos"]))


# ------------------------------------------------------------ rodada

## `target` = ponto escolhido pela UMBRA (acao espacial): a 1a vela acesa e a
## mais perto dele.
static func create(core: Node, target: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	field(core, true)
	return {
		"kind": KIND, "pos": target, "life": 999.0, "max": 999.0,
		"round": 0, "state": "toll", "state_t": 0.0, "seed": rng.randi(),
		"candle": Vector2.ZERO, "hops": 0,
		"carrier": -1, "delivered": 0, "failed": 0, "fx": [],
	}


static func active(core: Node) -> Dictionary:
	for h in core.phase5_hazards:
		if String(h.get("kind", "")) == KIND and float(h.get("life", 0.0)) > 0.0:
			return h
	return {}


## Posicao de quem carrega a luz (-1 = ninguem).
static func carrier_pos(core: Node, h: Dictionary) -> Vector2:
	var peer: int = int(h.get("carrier", -1))
	if peer < 0:
		return Vector2.INF
	for target_value in core._combat_targets():
		var target: Dictionary = target_value
		if int(target.get("peer_id", core._mp_unique_id())) == peer:
			return Vector2(target.get("pos", core.player_pos))
	return Vector2.INF


static func carry_left(h: Dictionary) -> float:
	return maxf(0.0, CARRY_TIME - float(h.get("state_t", 0.0))) if String(h.get("state", "")) == "carry" else 0.0


static func _fx(h: Dictionary, kind: String, pos: Vector2) -> void:
	var fx: Array = h["fx"]
	fx.append({"kind": kind, "pos": pos, "t": 0.0})


static func update(core: Node, h: Dictionary, delta: float) -> void:
	h["life"] = 999.0
	for f in Array(h["fx"]):
		f["t"] = float(f["t"]) + delta
	h["fx"] = Array(h["fx"]).filter(func(f): return float(f["t"]) < FX_LIFE)
	if not bool(core.boss_active) or float(core.boss_hp) <= 0.0 or field(core, true).is_empty():
		h["life"] = 0.0
		return
	h["state_t"] = float(h["state_t"]) + delta
	var st: String = String(h["state"])
	var t: float = float(h["state_t"])
	match st:
		"toll":
			if t >= TOLL_LEAD:
				h["round"] = int(h["round"]) + 1
				h["hops"] = 0
				_light(core, LIT_PER_TOLL, Vector2(h["pos"]) if int(h["round"]) == 1 else Vector2.INF)
				_set_state(h, "wait")
				_fx(h, "toll", Vector2(core.boss_pos))
				core._play_sfx("shop_countdown_tick", 0.01, 0.9, 0.55)
				core._add_text("%dº TOQUE" % int(h["round"]), Vector2(core.boss_pos) + Vector2(0, -150), Color(1.0, 0.86, 0.45), 1.2, 22)
		"wait":
			for c in _lit(core):
				if age(core, c) < IGNITE_TIME:
					continue
				var picker: int = _picker(core, Vector2(c["pos"]))
				if picker >= 0:
					c["state"] = "spent"
					c["at"] = float(core.time_alive)
					_snuff_lit(core, h, false)
					h["carrier"] = picker
					h["candle"] = c["pos"]
					_set_state(h, "carry")
					_fx(h, "take", Vector2(c["pos"]))
					core._play_sfx("Portal.mp3", 0.03, 0.4, 1.4)
					return
			if t >= WAIT_LIMIT:
				_snuff_lit(core, h, true)
				_fail(core, h, core.player_pos)
			elif int(h["hops"]) < MAX_HOPS and t >= HOP_EVERY * float(int(h["hops"]) + 1) and not _lit(core).any(func(c): return _anyone_near(core, Vector2(c["pos"]), HOP_SAFE_RADIUS)):
				# A chama pula para outras velas.
				h["hops"] = int(h["hops"]) + 1
				var was_lit: Array = _lit(core).map(func(c): return c["pos"])
				_snuff_lit(core, h, true)
				_light(core, maxi(1, was_lit.size()), Vector2.INF, was_lit)
		"carry":
			var carrier: Vector2 = carrier_pos(core, h)
			if carrier == Vector2.INF:
				_fail(core, h, Vector2(h["candle"]))
				return
			h["candle"] = carrier
			if BossBody.touching(core, carrier, DELIVER_EXTRA):
				_deliver(core, h)
			elif t >= CARRY_TIME:
				_fail(core, h, carrier)
		"gap":
			if t >= ROUND_GAP:
				if int(h["round"]) >= ROUNDS:
					h["life"] = 0.0
				else:
					_set_state(h, "toll")


static func _set_state(h: Dictionary, st: String) -> void:
	h["state"] = st
	h["state_t"] = 0.0


static func _anyone_near(core: Node, pos: Vector2, radius: float) -> bool:
	for target_value in core._combat_targets():
		if Vector2(Dictionary(target_value).get("pos", Vector2.INF)).distance_to(pos) <= radius:
			return true
	return false


## Peer que encostou na vela (-1 = ninguem).
static func _picker(core: Node, candle: Vector2) -> int:
	for target_value in core._combat_targets():
		var target: Dictionary = target_value
		if Vector2(target.get("pos", Vector2.INF)).distance_to(candle) <= PICK_RADIUS:
			return maxi(0, int(target.get("peer_id", core._mp_unique_id())))
	return -1


static func _deliver(core: Node, h: Dictionary) -> void:
	var floor_hp: float = float(core.boss_hp_max) * HP_FLOOR
	var dmg: float = clampf(float(core.boss_hp) - floor_hp, 0.0, float(core.boss_hp_max) * CANDLE_DAMAGE)
	core.boss_hp = float(core.boss_hp) - dmg
	core.boss_tp_stun_timer = maxf(float(core.boss_tp_stun_timer), CANDLE_STUN)
	h["delivered"] = int(h["delivered"]) + 1
	h["carrier"] = -1
	_fx(h, "burst", Vector2(core.boss_pos))
	core._add_text("LUZ! -%d" % int(round(dmg)), Vector2(core.boss_pos) + Vector2(0, -150), Color(1.0, 0.95, 0.6), 1.2, 26)
	core.screen_shake_timer = maxf(float(core.screen_shake_timer), 0.22)
	core.screen_shake_strength = maxf(float(core.screen_shake_strength), 9.0)
	core._spawn_radial_particles(core.boss_pos, Color(1.0, 0.9, 0.55), 24)
	core._play_sfx("boss_impact", 0.02, 0.8, 1.2)
	_set_state(h, "gap")


static func _fail(core: Node, h: Dictionary, where: Vector2) -> void:
	h["failed"] = int(h["failed"]) + 1
	h["carrier"] = -1
	_fx(h, "snuff", where)
	var now: float = float(core.time_alive)
	var exposed: bool = float(core.get_meta(META_EXPOSED_UNTIL, -1.0)) > now
	var mult: float = minf(EXPOSE_MAX, float(core.get_meta(META_EXPOSED_MULT, EXPOSE_BASE - EXPOSE_STEP)) + EXPOSE_STEP) if exposed else EXPOSE_BASE
	core.set_meta(META_EXPOSED_MULT, mult)
	core.set_meta(META_EXPOSED_UNTIL, now + EXPOSE_TIME)
	core.boss_hp = minf(float(core.boss_hp_max), float(core.boss_hp) + float(core.boss_hp_max) * FAIL_HEAL)
	core._add_text("A LUZ APAGOU — EXPOSTA", Vector2(core.player_pos) + Vector2(0, -96), Color(0.62, 1.0, 0.3), 1.4, 20)
	core._play_sfx("Portal.mp3", 0.03, 0.45, 0.6)
	_set_state(h, "gap")


static func exposure_left(core: Node) -> float:
	return maxf(0.0, float(core.get_meta(META_EXPOSED_UNTIL, -1.0)) - float(core.time_alive))


static func exposure_mult(core: Node) -> float:
	return float(core.get_meta(META_EXPOSED_MULT, 1.0)) if exposure_left(core) > 0.0 else 1.0


## Gancho de _damage_player: ataques da UMBRA doem mais enquanto exposta.
static func player_damage_amount(core: Node, amount: int, source: String) -> int:
	if amount <= 0 or int(core.current_phase) != 5 or not source.begins_with("umbra"):
		return amount
	var mult: float = exposure_mult(core)
	return amount if mult <= 1.0 else int(round(float(amount) * mult))


## Gancho de _damage_boss: durante a vigilia o resto do dano rende menos.
static func boss_damage_mult(core: Node, _source: String) -> float:
	if int(core.current_phase) != 5:
		return 1.0
	return OTHER_DAMAGE_MULT if not active(core).is_empty() else 1.0


## Gancho de _move_umbra: com a vela na mao de alguem, a UMBRA foge devagar.
static func override_umbra_move(core: Node, delta: float) -> bool:
	var h: Dictionary = active(core)
	if h.is_empty() or String(h.get("state", "")) != "carry":
		return false
	var carrier: Vector2 = carrier_pos(core, h)
	if carrier == Vector2.INF:
		return false
	var away: Vector2 = (Vector2(core.boss_pos) - carrier).normalized()
	if away.length() < 0.1:
		away = Vector2.UP
	var target: Vector2 = core.experimental_phase_controller.clamp_to_boss_encounter(Vector2(core.boss_pos) + away * 200.0, Vector2(120, 120))
	var vel: Vector2 = (target - Vector2(core.boss_pos)).limit_length(FLEE_SPEED)
	core.boss5_velocity = Vector2(core.boss5_velocity).lerp(vel, clampf(delta * 6.0, 0.0, 1.0))
	core.boss_pos = (Vector2(core.boss_pos) + Vector2(core.boss5_velocity) * delta).clamp(Vector2(80, 80), core.WORLD_SIZE - Vector2(80, 80))
	return true


## Perigo para o bot Apolo: a vigilia nao fere pelo chao.
static func danger_at(_h: Dictionary, _pos: Vector2, _forecast: float) -> float:
	return 0.0


## Objetivo escrito na tela (vazio = nada).
static func objective(core: Node) -> String:
	var h: Dictionary = active(core)
	if h.is_empty():
		return ""
	match String(h.get("state", "")):
		"toll", "wait":
			return "PEGUE UMA VELA ACESA"
		"carry":
			return "LEVE A LUZ À UMBRA  %.1fs" % carry_left(h)
	return ""
