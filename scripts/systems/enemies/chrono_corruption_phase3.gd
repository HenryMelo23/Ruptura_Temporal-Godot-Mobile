extends RefCounted
## Corrupcao Cronologica, fase 3 (Catedral):
## - Devoto: cada golpe cria nevoa de incenso que fecha a visao; golpes
##   seguidos reiniciam o tempo e aumentam a cegueira (ate 4 niveis).
## - Incensario: nuvens duram mais e quem toca nelas fica lento.
## - Flagelante: chicote de longe, com aviso na posicao onde a jogadora esta.
## - Salmodiante: o salmo envolve a herege e a obriga a parar (atordoamento).
## - Portador do Relicario: onda que empurra a Geovana (recarga de 30 s) e o
##   Fervor dado aos aliados fica 5x mais forte.
## - Guardiao: investida feroz; se alcanca, atordoa e causa bastante dano.

const KINDS := ["devoto_febril", "incensario", "flagelante", "salmodiante", "portador_relicario", "guardiao_sucata"]
const INCENSE_LIFE_MULT := 1.9
const WHIP_INTERVAL := 3.4
const WHIP_WINDUP := 0.65
const WHIP_MIN := 110.0
const WHIP_MAX := 320.0
const WHIP_RATIO := 0.07
const WHIP_WIDTH := 26.0
const RELIC_WAVE_COOLDOWN := 30.0
const RELIC_WAVE_TRIGGER := 320.0
const RELIC_WAVE_MAX := 360.0
const RELIC_WAVE_SPEED := 430.0
const RELIC_WAVE_FORCE := 360.0
const RELIC_FERVOR_POWER := 5.0
const GUARD_INTERVAL := 9.0
const GUARD_WINDUP := 0.7
const GUARD_CHARGE_TIME := 1.6
const GUARD_SPEED := 540.0
const GUARD_TURN := 2.2
const GUARD_MIN := 140.0
const GUARD_MAX := 560.0
const GUARD_RATIO := 0.2


static func on_corrupt(c, g, e: Dictionary) -> void:
	match String(e.get("type", "")):
		"flagelante":
			e["chrono_whip_cd"] = 1.6
		"portador_relicario":
			e["chrono_wave_cd"] = 5.0
		"guardiao_sucata":
			e["chrono_charge_cd"] = 3.0
			e["chrono_scale"] = 1.1


static func update(c, g, e: Dictionary, kind: String, delta: float, snap: int, new_bullets: int, snap_p3: int) -> void:
	match kind:
		"devoto_febril":
			if new_bullets > 0:
				c.track_new_bullets(e, snap, new_bullets, "incense")
		"salmodiante":
			if new_bullets > 0:
				c.track_new_bullets(e, snap, new_bullets, "psalm")
		"incensario":
			var zones: Array = g.phase3_miasma_zones
			for i in range(snap_p3, zones.size()):
				var zone: Dictionary = zones[i]
				zone["life"] = float(zone["life"]) * INCENSE_LIFE_MULT
				zone["max"] = float(zone["max"]) * INCENSE_LIFE_MULT
				zone["chrono_slow"] = true
		"flagelante":
			_update_whip_caster(c, g, e, delta)
		"portador_relicario":
			_update_relicario(c, g, e, delta)
		"guardiao_sucata":
			_update_guardian(c, g, e, delta)


static func on_contact(c, g, e: Dictionary) -> void:
	if String(e.get("type", "")) != "devoto_febril":
		return
	c.blind_player()
	c.add_hazard({"kind": "incense", "pos": Vector2(g.player_pos), "life": 1.6, "max": 1.6})


## Nuvens do Incensario corrompido deixam lento quem encosta.
static func update_world(c, g, _delta: float) -> void:
	if not c.can_affect_player():
		return
	for zone in g.phase3_miasma_zones:
		if bool(zone.get("chrono_slow", false)) and Vector2(g.player_pos).distance_to(Vector2(zone["pos"])) <= float(zone["radius"]):
			c.slow_player()
			return


# ------------------------------------------------------------ Flagelante
static func _update_whip_caster(c, g, e: Dictionary, delta: float) -> void:
	if e.has("chrono_whip_anchor"):
		e["pos"] = Vector2(e["chrono_whip_anchor"])
		e["chrono_whip_t"] = float(e["chrono_whip_t"]) - delta
		if float(e["chrono_whip_t"]) <= 0.0:
			e.erase("chrono_whip_anchor")
		return
	e["chrono_whip_cd"] = float(e.get("chrono_whip_cd", WHIP_INTERVAL)) - delta
	if float(e["chrono_whip_cd"]) > 0.0 or float(e.get("stun", 0.0)) > 0.0:
		return
	var origin := Vector2(e["pos"])
	var target: Vector2 = g._get_enemy_target_pos(e)
	var dist: float = origin.distance_to(target)
	if dist < WHIP_MIN or dist > WHIP_MAX + 60.0:
		return
	e["chrono_whip_cd"] = WHIP_INTERVAL
	e["chrono_whip_anchor"] = origin
	e["chrono_whip_t"] = WHIP_WINDUP + 0.15
	var dir: Vector2 = (target - origin).normalized()
	e["facing_dir"] = dir
	var mark: Vector2 = origin + dir * minf(dist, WHIP_MAX)
	c.add_hazard({"kind": "whip", "a": origin, "b": mark, "warn": WHIP_WINDUP, "done": false, "life": WHIP_WINDUP + 0.32, "max": WHIP_WINDUP + 0.32})


static func update_whip(c, g, h: Dictionary) -> void:
	if bool(h["done"]) or float(h["age"]) < float(h["warn"]):
		return
	h["done"] = true
	var a := Vector2(h["a"])
	var b := Vector2(h["b"])
	var close: bool = g._distance_to_segment(g.player_pos, a, b) <= WHIP_WIDTH or Vector2(g.player_pos).distance_to(b) <= 52.0
	if close and c.can_affect_player():
		c.hit_player(WHIP_RATIO, "flagelante_chicote")
		g._vibrate(70, 0.35)
	g._spawn_radial_particles(b, Color(0.82, 1.0, 0.34), 6)


# ------------------------------------------------------------ Relicario
static func _update_relicario(c, g, e: Dictionary, delta: float) -> void:
	var pulse: float = float(e.get("phase3_relic_pulse", 0.0))
	if pulse > float(e.get("chrono_prev_pulse", 0.0)) + 0.01:
		_empower_fervor(c, g, e)
	e["chrono_prev_pulse"] = pulse
	e["chrono_wave_cd"] = float(e.get("chrono_wave_cd", RELIC_WAVE_COOLDOWN)) - delta
	if float(e["chrono_wave_cd"]) > 0.0:
		return
	var origin := Vector2(e["pos"])
	if origin.distance_to(g.player_pos) > RELIC_WAVE_TRIGGER:
		return
	e["chrono_wave_cd"] = RELIC_WAVE_COOLDOWN
	c.add_hazard({"kind": "relic_wave", "pos": origin, "r": 20.0, "hit": false, "life": RELIC_WAVE_MAX / RELIC_WAVE_SPEED + 0.25, "max": RELIC_WAVE_MAX / RELIC_WAVE_SPEED + 0.25})
	g._add_text("ONDA DO RELICARIO", origin + Vector2(-74, -86), Color(0.86, 1.0, 0.42), 1.0, 17)


## O Fervor recem-aplicado por um Relicario corrompido vale 5x.
static func _empower_fervor(c, g, e: Dictionary) -> void:
	var origin := Vector2(e["pos"])
	var until: float = float(g.time_alive) + float(g.PHASE3_RELIC_FERVOR_TIME)
	for ally in g.enemies:
		if is_same(ally, e) or float(ally.get("phase3_fervor_timer", 0.0)) <= 0.0:
			continue
		if origin.distance_to(Vector2(ally["pos"])) <= float(g.PHASE3_RELIC_RADIUS) + 4.0:
			ally["chrono_fervor_until"] = until
	g._add_text("FERVOR x5", origin + Vector2(-40, -100), Color(0.62, 1.0, 0.34), 0.9, 16)


static func fervor_speed_multiplier(base_mult: float) -> float:
	return 1.0 + (base_mult - 1.0) * RELIC_FERVOR_POWER


static func update_relic_wave(c, g, h: Dictionary) -> void:
	h["r"] = 20.0 + float(h["age"]) * RELIC_WAVE_SPEED
	if bool(h["hit"]) or float(h["r"]) > RELIC_WAVE_MAX:
		return
	var d: float = Vector2(g.player_pos).distance_to(Vector2(h["pos"]))
	if d <= float(h["r"]) and d >= float(h["r"]) - 48.0:
		h["hit"] = true
		c.shove_player(Vector2(h["pos"]), RELIC_WAVE_FORCE)
		if c.can_affect_player():
			c.hit_player(0.035, "relicario_onda")


# ------------------------------------------------------------ Guardiao
static func _update_guardian(c, g, e: Dictionary, delta: float) -> void:
	var state: String = String(e.get("chrono_charge", ""))
	if state == "":
		e["chrono_charge_cd"] = float(e.get("chrono_charge_cd", GUARD_INTERVAL)) - delta
		if float(e["chrono_charge_cd"]) > 0.0 or float(e.get("stun", 0.0)) > 0.0:
			return
		var dist: float = Vector2(e["pos"]).distance_to(g._get_enemy_target_pos(e))
		if dist < GUARD_MIN or dist > GUARD_MAX:
			return
		e["chrono_charge"] = "wind"
		e["chrono_charge_t"] = GUARD_WINDUP
		e["chrono_charge_anchor"] = Vector2(e["pos"])
		e["parado"] = true
		g._add_text("INVESTIDA", Vector2(e["pos"]) + Vector2(-44, -92), Color(1.0, 0.66, 0.3), 0.8, 18)
		return
	e["parado"] = true
	e["chrono_charge_t"] = float(e["chrono_charge_t"]) - delta
	var target: Vector2 = g._get_enemy_target_pos(e)
	var pos := Vector2(e["pos"])
	if state == "wind":
		e["pos"] = Vector2(e["chrono_charge_anchor"])
		e["chrono_charge_dir"] = (target - pos).normalized()
		e["facing_dir"] = e["chrono_charge_dir"]
		if float(e["chrono_charge_t"]) <= 0.0:
			e["chrono_charge"] = "run"
			e["chrono_charge_t"] = GUARD_CHARGE_TIME
		return
	var dir := Vector2(e.get("chrono_charge_dir", Vector2.LEFT))
	var want: Vector2 = (target - pos).normalized()
	if want.length() > 0.05:
		dir = dir.rotated(clampf(dir.angle_to(want), -GUARD_TURN * delta, GUARD_TURN * delta))
	e["chrono_charge_dir"] = dir
	e["facing_dir"] = dir
	e["last_move_dir"] = dir
	e["pos"] = (pos + dir * GUARD_SPEED * delta).clamp(Vector2(40, 40), g.WORLD_SIZE - Vector2(40, 40))
	if Vector2(e["pos"]).distance_to(g.player_pos) <= 58.0 and g._local_player_damageable_by_contact():
		e["hit_cd"] = 0.9
		if c.can_affect_player():
			c.hit_player(GUARD_RATIO, "guardiao_investida")
			c.stun_player(1.0, "ATROPELADA")
			c.shove_player(Vector2(e["pos"]), 120.0)
		_end_charge(e)
		return
	if float(e["chrono_charge_t"]) <= 0.0:
		_end_charge(e)


static func _end_charge(e: Dictionary) -> void:
	e["chrono_charge"] = ""
	e["chrono_charge_cd"] = GUARD_INTERVAL
	e["parado"] = false
