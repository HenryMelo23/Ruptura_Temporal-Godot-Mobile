extends RefCounted
## Corrupcao Cronologica, fase 1 (Ruinas / Castelo). Funcoes estaticas
## chamadas pelo RTChronoCorruption (c) com o core (g):
## - Errante: o toque solta poeira que deixa o jogador lento.
## - Espreitador: mais invisivel e ganha um salto curto ate o jogador.
## - Projetador: projeteis aplicam Necrose Temporal (dano continuo).
## - Cristalizador: bem maior e com armadura muito reforcada.
## - Curater: manda cura de longe para aliados distantes.
## - Rebobinador: segunda vida; ao reviver convoca 4 Errantes comuns.
## - Briguer: escudo maior, acumula o dano que apanha e, perto de quebrar,
##   solta uma rajada de laser na direcao do jogador com esse dano.

const KINDS := ["espreitador", "projetador", "cristalizador", "curater", "cout_attack_speed", "escudeiro_refletor"]
const CRYSTAL_SCALE := 1.55
const CRYSTAL_ARMOR := 0.42
const CRYSTAL_HP_MULT := 1.2
const STALKER_ALPHA_MULT := 0.4
const STALKER_LEAP_COOLDOWN := 5.5
const STALKER_LEAP_WINDUP := 0.32
const STALKER_LEAP_TIME := 0.42
const STALKER_LEAP_MIN := 110.0
const STALKER_LEAP_MAX := 330.0
const CURATER_INTERVAL := 2.4
const CURATER_MIN_RANGE := 200.0
const CURATER_MAX_RANGE := 640.0
const CURATER_HEAL := 0.12
const BRIGUER_DURABILITY := 0.6
const BRIGUER_LASER_WARN := 0.55
const BRIGUER_LASER_LEN := 820.0
const BRIGUER_LASER_WIDTH := 30.0
const REBOBINADOR_SUMMONS := 4


static func on_corrupt(c, g, e: Dictionary) -> void:
	match String(e.get("type", "")):
		"cristalizador":
			e["chrono_scale"] = CRYSTAL_SCALE
			e["max_hp"] = float(e["max_hp"]) * CRYSTAL_HP_MULT
			e["hp"] = float(e["hp"]) * CRYSTAL_HP_MULT
		"espreitador":
			e["chrono_leap_cd"] = 1.4
		"curater":
			e["chrono_heal_cd"] = 0.8
		"escudeiro_refletor":
			e["chrono_absorb"] = 0.0
		"comum":
			e["chrono_scale"] = 1.08


static func update(c, g, e: Dictionary, kind: String, delta: float, snap: int, new_bullets: int) -> void:
	match kind:
		"espreitador":
			_update_stalker(c, g, e, delta)
		"projetador":
			if new_bullets > 0:
				c.track_new_bullets(e, snap, new_bullets, "necrose")
		"curater":
			_update_curater(c, g, e, delta)
		"escudeiro_refletor":
			_update_briguer(c, g, e)


static func on_contact(c, g, e: Dictionary) -> void:
	if String(e.get("type", "")) != "comum":
		return
	c.slow_player()
	c.add_hazard({"kind": "dust", "pos": Vector2(g.player_pos), "life": 1.2, "max": 1.2, "seed": g.rng.randf() * 10.0})


static func damage_taken_multiplier(g, e: Dictionary, amount: float) -> float:
	match String(e.get("type", "")):
		"cristalizador":
			e["chrono_armor_flash"] = float(g.time_alive) + 0.12
			return CRYSTAL_ARMOR
		"escudeiro_refletor":
			if g._shield_reflector_active(e):
				e["chrono_absorb"] = float(e.get("chrono_absorb", 0.0)) + amount
	return 1.0


## Rebobinador corrompido: a primeira morte vira segunda vida.
static func intercept_death(c, g, e: Dictionary) -> bool:
	if String(e.get("type", "")) != "cout_attack_speed" or bool(e.get("chrono_revived", false)):
		return false
	e["chrono_revived"] = true
	e["hp"] = float(e["max_hp"])
	for key in ["killed_by_source", "killed_by_category", "killed_by_peer_id", "overkill_damage"]:
		e.erase(key)
	e["stun"] = maxf(float(e.get("stun", 0.0)), 0.6)
	var pos := Vector2(e["pos"])
	c.queue_summon(pos, "comum", REBOBINADOR_SUMMONS)
	c.add_hazard({"kind": "revive", "pos": pos, "life": 1.1, "max": 1.1})
	g._add_text("SEGUNDA VIDA", pos + Vector2(-60, -76), Color(0.62, 1.0, 0.34), 1.1, 18)
	g._spawn_radial_particles(pos, Color(1.0, 0.58, 0.16), 16)
	return true


static func apply_heal(g, target: Dictionary, ratio: float) -> void:
	var max_hp: float = float(target.get("max_hp", 1.0))
	var before: float = float(target["hp"])
	target["hp"] = minf(max_hp, before + max_hp * ratio)
	var healed: int = int(float(target["hp"]) - before)
	if healed > 0:
		g._add_text("+%d" % healed, Vector2(target["pos"]) + Vector2(0, -46), Color(0.42, 1.0, 0.5), 0.8, 17)
	g._spawn_radial_particles(Vector2(target["pos"]), Color(0.4, 1.0, 0.5), 5)


# ------------------------------------------------------------ Espreitador
static func _update_stalker(c, g, e: Dictionary, delta: float) -> void:
	e["alpha"] = float(e.get("alpha", 1.0)) * STALKER_ALPHA_MULT
	var state: String = String(e.get("chrono_leap", ""))
	if state == "":
		e["chrono_leap_cd"] = float(e.get("chrono_leap_cd", STALKER_LEAP_COOLDOWN)) - delta
		if float(e["chrono_leap_cd"]) > 0.0 or bool(e.get("invisible", false)) or float(e.get("stun", 0.0)) > 0.0:
			return
		var target: Vector2 = g._get_enemy_target_pos(e)
		var dist: float = Vector2(e["pos"]).distance_to(target)
		if dist < STALKER_LEAP_MIN or dist > STALKER_LEAP_MAX:
			return
		e["chrono_leap"] = "wind"
		e["chrono_leap_t"] = STALKER_LEAP_WINDUP
		e["chrono_leap_anchor"] = Vector2(e["pos"])
		e["parado"] = true
		return
	e["parado"] = true
	e["chrono_leap_t"] = float(e["chrono_leap_t"]) - delta
	if state == "wind":
		e["pos"] = Vector2(e["chrono_leap_anchor"])
		if float(e["chrono_leap_t"]) <= 0.0:
			var from := Vector2(e["pos"])
			var target: Vector2 = g._get_enemy_target_pos(e)
			var lead: Vector2 = Vector2(g.last_facing) * 40.0 if g._target_pos_is_local_player(target) else Vector2.ZERO
			e["chrono_leap"] = "air"
			e["chrono_leap_t"] = STALKER_LEAP_TIME
			e["chrono_leap_from"] = from
			e["chrono_leap_to"] = (target + lead).clamp(Vector2(40, 40), g.WORLD_SIZE - Vector2(40, 40))
			e["facing_dir"] = (Vector2(e["chrono_leap_to"]) - from).normalized()
		return
	var p: float = clampf(1.0 - float(e["chrono_leap_t"]) / STALKER_LEAP_TIME, 0.0, 1.0)
	var eased: float = p * p * (3.0 - 2.0 * p)
	e["pos"] = Vector2(e["chrono_leap_from"]).lerp(Vector2(e["chrono_leap_to"]), eased)
	e["chrono_lift"] = sin(p * PI) * 46.0
	if p >= 1.0:
		e["chrono_leap"] = ""
		e["chrono_lift"] = 0.0
		e["chrono_leap_cd"] = STALKER_LEAP_COOLDOWN
		e["parado"] = false
		g._spawn_radial_particles(Vector2(e["pos"]), Color(0.55, 0.95, 1.0), 8)
		if Vector2(e["pos"]).distance_to(g.player_pos) <= 60.0 and g._local_player_damageable_by_contact():
			e["hit_cd"] = 0.55
			g._damage_player(int(g._enemy_damage(e) * 1.25), "espreitador_salto")


# ------------------------------------------------------------ Curater
static func _update_curater(c, g, e: Dictionary, delta: float) -> void:
	e["chrono_heal_cd"] = float(e.get("chrono_heal_cd", CURATER_INTERVAL)) - delta
	if float(e["chrono_heal_cd"]) > 0.0:
		return
	e["chrono_heal_cd"] = CURATER_INTERVAL
	var origin := Vector2(e["pos"])
	var sent := 0
	for ally in g.enemies:
		if is_same(ally, e) or String(ally.get("type", "")) == "curater" or float(ally.get("hp", 0.0)) <= 0.0:
			continue
		if float(ally["hp"]) >= float(ally["max_hp"]) * 0.98:
			continue
		var d: float = origin.distance_to(Vector2(ally["pos"]))
		if d < CURATER_MIN_RANGE or d > CURATER_MAX_RANGE:
			continue
		c.add_hazard({"kind": "heal_bolt", "pos": origin + Vector2(0, -20), "target": int(ally.get("uid", 0)), "speed": 480.0, "amount": CURATER_HEAL, "life": 3.0, "max": 3.0, "seed": g.rng.randf() * TAU})
		sent += 1
		if sent >= 2:
			break
	if sent > 0:
		e["chrono_cast_flash"] = float(g.time_alive) + 0.35


# ------------------------------------------------------------ Briguer
static func _update_briguer(c, g, e: Dictionary) -> void:
	if not g._shield_reflector_active(e):
		e["chrono_absorb"] = 0.0
		e["chrono_laser_fired"] = false
		return
	if bool(e.get("chrono_laser_fired", false)):
		return
	var absorbed: float = float(e.get("chrono_absorb", 0.0))
	var max_hp: float = maxf(1.0, float(e.get("max_hp", 1.0)))
	var near_break: bool = absorbed >= max_hp * BRIGUER_DURABILITY * 0.75 or (float(e.get("shield_cycle", 99.0)) <= 1.6 and absorbed > max_hp * 0.12)
	if not near_break:
		return
	e["chrono_laser_fired"] = true
	var origin := Vector2(e["pos"])
	var dir: Vector2 = (Vector2(g.player_pos) - origin).normalized()
	if dir.length() <= 0.01:
		dir = Vector2(e.get("facing_dir", Vector2.LEFT))
	e["facing_dir"] = dir
	var ratio: float = clampf(0.05 + absorbed / max_hp * 0.2, 0.05, 0.28)
	c.add_hazard({"kind": "laser", "owner": int(e.get("uid", 0)), "from": origin, "dir": dir, "len": BRIGUER_LASER_LEN, "width": BRIGUER_LASER_WIDTH, "warn": BRIGUER_LASER_WARN, "ratio": ratio, "fired": false, "life": BRIGUER_LASER_WARN + 0.4, "max": BRIGUER_LASER_WARN + 0.4})
	g._add_text("RAJADA ACUMULADA", origin + Vector2(-70, -82), Color(0.68, 0.98, 1.0), 1.0, 17)


static func update_laser(c, g, h: Dictionary) -> void:
	var owner: Dictionary = c.enemy_by_uid(int(h.get("owner", -1)))
	if not bool(h["fired"]) and not owner.is_empty():
		h["from"] = Vector2(owner["pos"])
	if bool(h["fired"]) or float(h["age"]) < float(h["warn"]):
		return
	h["fired"] = true
	var a := Vector2(h["from"])
	var b: Vector2 = a + Vector2(h["dir"]) * float(h["len"])
	if g._distance_to_segment(g.player_pos, a, b) <= float(h["width"]) * 0.5 + 14.0 and c.can_affect_player():
		c.hit_player(float(h["ratio"]), "briguer_rajada")
		g._vibrate(110, 0.55)
	g.screen_shake_timer = maxf(float(g.screen_shake_timer), 0.14)
	g.screen_shake_strength = maxf(float(g.screen_shake_strength), 3.4)
	if not owner.is_empty():
		# O escudo cede depois da rajada (quebrou).
		owner["shield_active"] = false
		owner["shield_cycle"] = g.SHIELD_REFLECTOR_DOWN_TIME
		owner["chrono_absorb"] = 0.0
		g._spawn_radial_particles(Vector2(owner["pos"]), Color(0.76, 0.96, 1.0), 14)
