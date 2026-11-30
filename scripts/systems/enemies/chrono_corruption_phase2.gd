extends RefCounted
## Corrupcao Cronologica, fase 2 (Mundo branco):
## - Guindin (comum da fase 2): o disparo deixa no chao uma area onde o
##   jogador desliza na direcao em que andava; some depois de um tempo.
## - Pinguim Kamikaze: pula na direcao do jogador e explode ao cair, mesmo
##   sem tocar (area media).
## - Fireguin (Pinguim Incendiario): o rastro de fogo cresce por um tempo,
##   cobrindo mais espaco, e depois some.

const KINDS := ["kamikaze", "pinguim_incendiario"]
const SLIDE_RADIUS := 84.0
const SLIDE_LIFE := 4.5
const KAMI_TRIGGER := 280.0
const KAMI_MIN := 70.0
const KAMI_WINDUP := 0.38
const KAMI_LEAP_TIME := 0.55
const KAMI_BLAST_RADIUS := 115.0
const KAMI_BLAST_RATIO := 0.15
const KAMI_LAND_SHORT := 72.0
const FIRE_SPACING := 90.0
const FIRE_MAX_PER_SHOT := 9
const FIRE_GROW := 2.6
const FIRE_LIFE := 6.0
const FIRE_R0 := 14.0
const FIRE_R1 := 66.0
const FIRE_TICK := 0.5
const FIRE_RATIO := 0.022


static func on_corrupt(c, g, e: Dictionary) -> void:
	if String(e.get("type", "")) == "kamikaze":
		e["chrono_scale"] = 1.12


static func update(c, g, e: Dictionary, kind: String, delta: float, snap: int, new_bullets: int) -> void:
	match kind:
		"comum":
			if new_bullets > 0:
				c.track_new_bullets(e, snap, new_bullets, "slide")
		"pinguim_incendiario":
			if new_bullets > 0:
				c.track_new_bullets(e, snap, new_bullets, "fire")
		"kamikaze":
			_update_kamikaze(c, g, e, delta)


## Fireguin: o projetil vai largando focos de fogo que crescem.
static func while_flying(c, g, entry: Dictionary, pos: Vector2, _delta: float) -> void:
	if String(entry["tag"]) != "fire":
		return
	var dropped: int = int(entry.get("drops", 0))
	if dropped >= FIRE_MAX_PER_SHOT:
		return
	var last := Vector2(entry.get("drop_pos", entry["last"]))
	if not entry.has("drop_pos"):
		entry["drop_pos"] = pos
		return
	if pos.distance_to(last) < FIRE_SPACING:
		return
	entry["drop_pos"] = pos
	entry["drops"] = dropped + 1
	c.add_hazard({"kind": "fire_patch", "pos": pos, "r": FIRE_R0, "tick": 0.0, "life": FIRE_LIFE, "max": FIRE_LIFE, "seed": g.rng.randf() * TAU})


static func spawn_slide_zone(c, g, pos: Vector2) -> void:
	c.add_hazard({"kind": "slide_zone", "pos": pos, "r": SLIDE_RADIUS, "life": SLIDE_LIFE, "max": SLIDE_LIFE, "seed": g.rng.randf() * TAU})


static func update_slide_zone(c, g, h: Dictionary) -> void:
	if Vector2(g.player_pos).distance_to(Vector2(h["pos"])) > float(h["r"]) or not c.can_affect_player():
		return
	if float(g.player_ice_slip_timer) <= 0.0:
		g._add_text("DESLIZANDO", g.player_pos + Vector2(0, -88), Color(0.64, 0.96, 1.0), 0.8, 16)
	g.player_ice_slip_timer = maxf(float(g.player_ice_slip_timer), 0.35)
	# Desliza na direcao em que ela estava andando.
	if Vector2(g.player_ice_slip_dir).length() < 0.25:
		g.player_ice_slip_dir = Vector2(g.last_facing).normalized()


static func update_fire_patch(c, g, h: Dictionary, delta: float) -> void:
	var grow: float = clampf(float(h["age"]) / FIRE_GROW, 0.0, 1.0)
	var fade: float = clampf(float(h["life"]) / 0.8, 0.0, 1.0)
	h["r"] = lerpf(FIRE_R0, FIRE_R1, grow * (2.0 - grow)) * (0.6 + 0.4 * fade)
	h["tick"] = float(h["tick"]) - delta
	if float(h["tick"]) > 0.0:
		return
	if Vector2(g.player_pos).distance_to(Vector2(h["pos"])) <= float(h["r"]) and c.can_affect_player():
		h["tick"] = FIRE_TICK
		c.hit_player(FIRE_RATIO, "fireguin_rastro")


static func update_blast(c, g, h: Dictionary) -> void:
	if bool(h.get("done", false)):
		return
	h["done"] = true
	var pos := Vector2(h["pos"])
	g._spawn_radial_particles(pos, Color(0.7, 0.95, 1.0) if String(h["kind"]) == "kami_blast" else Color(0.8, 0.62, 0.4), 18)
	g.screen_shake_timer = maxf(float(g.screen_shake_timer), 0.16)
	g.screen_shake_strength = maxf(float(g.screen_shake_strength), 4.0)
	if Vector2(g.player_pos).distance_to(pos) > float(h["r"]) or not c.can_affect_player():
		return
	c.hit_player(float(h["ratio"]), String(h.get("source", "kamikaze_corrompido")))
	if String(h["kind"]) == "kami_blast":
		c.stun_player(1.0, "CONGELADO!")
	else:
		c.slow_player()
	g._vibrate(120, 0.55)


# ------------------------------------------------------------ Kamikaze
static func _update_kamikaze(c, g, e: Dictionary, delta: float) -> void:
	var state: String = String(e.get("chrono_leap", ""))
	if state == "":
		if float(e.get("stun", 0.0)) > 0.0:
			return
		var target: Vector2 = g._get_enemy_target_pos(e)
		var dist: float = Vector2(e["pos"]).distance_to(target)
		if dist > KAMI_TRIGGER or dist < KAMI_MIN:
			return
		e["chrono_leap"] = "wind"
		e["chrono_leap_t"] = KAMI_WINDUP
		e["chrono_leap_anchor"] = Vector2(e["pos"])
		e["chrono_leap_to"] = target
		e["parado"] = true
		return
	e["parado"] = true
	e["chrono_leap_t"] = float(e["chrono_leap_t"]) - delta
	if state == "wind":
		e["pos"] = Vector2(e["chrono_leap_anchor"])
		var aim: Vector2 = g._get_enemy_target_pos(e)
		e["chrono_leap_to"] = aim
		if float(e["chrono_leap_t"]) <= 0.0:
			e["chrono_leap"] = "air"
			e["chrono_leap_t"] = KAMI_LEAP_TIME
			var from := Vector2(e["pos"])
			var dir: Vector2 = (aim - from).normalized()
			# Cai um pouco antes dela: explode sem precisar tocar.
			var land: Vector2 = aim - dir * KAMI_LAND_SHORT if from.distance_to(aim) > KAMI_LAND_SHORT else from
			e["chrono_leap_from"] = from
			e["chrono_leap_to"] = land.clamp(Vector2(40, 40), g.WORLD_SIZE - Vector2(40, 40))
			e["facing_dir"] = dir
		return
	var p: float = clampf(1.0 - float(e["chrono_leap_t"]) / KAMI_LEAP_TIME, 0.0, 1.0)
	e["pos"] = Vector2(e["chrono_leap_from"]).lerp(Vector2(e["chrono_leap_to"]), p)
	e["chrono_lift"] = sin(p * PI) * 70.0
	if p < 1.0:
		return
	e["chrono_lift"] = 0.0
	e["chrono_leap"] = "done"
	var blast: Dictionary = c.add_hazard({"kind": "kami_blast", "pos": Vector2(e["pos"]), "r": KAMI_BLAST_RADIUS, "ratio": KAMI_BLAST_RATIO, "life": 0.5, "max": 0.5})
	update_blast(c, g, blast)
	e["hp"] = -1.0
