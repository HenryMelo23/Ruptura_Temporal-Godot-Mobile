extends RefCounted
## Corrupcao Cronologica, fase 6 (Chaga):
## - Enguia do Miasma: para de mirar na jogadora; o disparo vai ate um aliado
##   e o abencoa (cura e menos dano recebido por alguns segundos).
## - Lodario: salto de longa distancia com recarga alta; 700 ms antes de cair
##   aparece o aviso no local. So salta de longe (distancia minima), o que da
##   folego quando ele ja esta perto.
## - Pustula Ossea: dobro do tamanho; o gancho persegue a jogadora fazendo
##   curvas de cobra e, no limite, volta rapido para a origem. Constroi em cima
##   do cordao do lote 27/11 (RTFossilPustuleTether): so mexe em aim_dist,
##   direcao e velocidade do cordao.
## - Sanguessuga: mais invisivel, ataca de mais longe e e descoberta mais
##   perto; ao pegar, deixa lenta e aplica sangramento que corta a cura.

const P2 := preload("res://scripts/systems/enemies/chrono_corruption_phase2.gd")
const KINDS := ["enguia_miasma", "lodario", "pustula_fossil", "sanguessuga_cronal"]
const EEL_RANGE := 700.0
const EEL_BUFF_TIME := 6.0
const EEL_BUFF_HEAL := 0.1
const EEL_BUFF_DAMAGE_TAKEN := 0.65
const EEL_LOOK_INTERVAL := 0.25
const LODARIO_COOLDOWN := 14.0
const LODARIO_MIN_DIST := 340.0
const LODARIO_MAX_DIST := 900.0
const LODARIO_JUMP_TIME := 1.5
const LODARIO_WARN := 0.7
const LODARIO_RADIUS := 95.0
const LODARIO_RATIO := 0.12
const PUSTULE_SCALE := 2.0
const SNAKE_CHASE_TIME := 1.8
const SNAKE_WIGGLE := 0.75
const SNAKE_RETURN_BOOST := 1.6
const LEECH_ALPHA_MULT := 0.4
const LEECH_ATTACK_RANGE := 320.0
const LEECH_REVEAL_RANGE := 110.0
const LEECH_BLEED_TIME := 4.0


static func on_corrupt(c, g, e: Dictionary) -> void:
	match String(e.get("type", "")):
		"pustula_fossil":
			e["chrono_scale"] = PUSTULE_SCALE
		"lodario":
			e["chrono_jump_cd"] = 4.0


static func update(c, g, e: Dictionary, kind: String, delta: float, snap: int, new_bullets: int) -> void:
	match kind:
		"enguia_miasma":
			if new_bullets > 0:
				_redirect_eel(c, g, e, snap)
			_face_eel_ally(c, g, e, delta)
		"pustula_fossil":
			if new_bullets > 0:
				c.track_new_bullets(e, snap, new_bullets, "snake")
		"lodario":
			_update_lodario(c, g, e, delta)
		"sanguessuga_cronal":
			_update_leech(c, g, e)


static func apply_eel_buff(g, target: Dictionary) -> void:
	target["chrono_eel_buff"] = float(g.time_alive) + EEL_BUFF_TIME
	var max_hp: float = float(target.get("max_hp", 1.0))
	target["hp"] = minf(max_hp, float(target["hp"]) + max_hp * EEL_BUFF_HEAL)
	g._add_text("BENCAO DO MIASMA", Vector2(target["pos"]) + Vector2(-62, -60), Color(0.58, 1.0, 0.78), 0.8, 14)
	g._spawn_radial_particles(Vector2(target["pos"]), Color(0.5, 1.0, 0.7), 6)


## Enguia: o cuspe some e vira uma bencao que nada ate o aliado mais proximo.
static func _redirect_eel(c, g, e: Dictionary, snap: int) -> void:
	g.enemy_bullets.resize(snap)
	var origin := Vector2(e["pos"])
	var ally: Dictionary = c.nearest_ally(origin, int(e.get("uid", -1)), 24.0, EEL_RANGE, "enguia_miasma")
	if ally.is_empty():
		return
	c.add_hazard({"kind": "eel_bolt", "pos": origin, "target": int(ally.get("uid", 0)), "speed": 420.0, "life": 3.0, "max": 3.0, "seed": g.rng.randf() * TAU})


## Enguia corrompida olha para o aliado que vai abencoar, nao para a jogadora
## (o core vira a enguia para o alvo a cada quadro; isto corrige depois).
## O aliado mais proximo e procurado a cada EEL_LOOK_INTERVAL.
static func _face_eel_ally(c, g, e: Dictionary, delta: float) -> void:
	if float(e.get("eel_relocating", 0.0)) > 0.0:
		return
	var origin := Vector2(e["pos"])
	var look_t: float = float(e.get("chrono_eel_look_t", 0.0)) - delta
	if look_t <= 0.0:
		look_t = EEL_LOOK_INTERVAL
		var ally: Dictionary = c.nearest_ally(origin, int(e.get("uid", -1)), 24.0, EEL_RANGE, "enguia_miasma")
		e["chrono_eel_look_uid"] = int(ally.get("uid", -1)) if not ally.is_empty() else -1
		e["chrono_eel_look_pos"] = Vector2(ally["pos"]) if not ally.is_empty() else origin
	e["chrono_eel_look_t"] = look_t
	if int(e.get("chrono_eel_look_uid", -1)) < 0:
		return
	var dir: Vector2 = (Vector2(e.get("chrono_eel_look_pos", origin)) - origin).normalized()
	if dir.length() > 0.05:
		e["facing_dir"] = dir


## Pustula: cordao perseguidor em curvas de cobra; depois recolhe rapido.
static func while_flying(c, g, entry: Dictionary, pos: Vector2, delta: float) -> void:
	if String(entry["tag"]) != "snake":
		return
	var bullet: Dictionary = entry["b"]
	var trail: Array = entry.get("trail", [])
	trail.append(pos)
	if trail.size() > 16:
		trail.pop_front()
	entry["trail"] = trail
	if bool(bullet.get("retract", false)):
		if not bool(entry.get("boosted", false)):
			entry["boosted"] = true
			bullet["speed_mult"] = float(bullet.get("speed_mult", 1.0)) * SNAKE_RETURN_BOOST
		return
	var age: float = float(entry["age"])
	if age >= SNAKE_CHASE_TIME:
		# Limite: o RTFossilPustuleTether recolhe no proximo quadro.
		bullet["aim_dist"] = 0.0
		return
	bullet["aim_dist"] = INF
	bullet["life"] = maxf(float(bullet.get("life", 0.0)), 0.5)
	var want: Vector2 = (Vector2(g.player_pos) - pos).normalized()
	if want.length() <= 0.01:
		return
	want = want.rotated(sin(age * 7.0 + float(entry.get("uid", 0) % 7)) * SNAKE_WIGGLE)
	var dir := Vector2(bullet.get("dir", want))
	bullet["dir"] = dir.lerp(want, clampf(delta * 5.0, 0.0, 1.0)).normalized()


# ------------------------------------------------------------ Lodario
static func _update_lodario(c, g, e: Dictionary, delta: float) -> void:
	var progress: float = float(e.get("lodario_jump_progress", 0.0))
	if progress > 0.0:
		if bool(e.get("chrono_long", false)) and not bool(e.get("chrono_warned", false)):
			var left: float = (1.0 - progress) * float(e.get("lodario_jump_duration", LODARIO_JUMP_TIME))
			if left <= LODARIO_WARN:
				e["chrono_warned"] = true
				c.add_hazard({"kind": "land_warn", "pos": Vector2(e["lodario_jump_to"]), "r": LODARIO_RADIUS, "life": left, "max": LODARIO_WARN})
		return
	if bool(e.get("chrono_long", false)):
		e["chrono_long"] = false
		e["chrono_jump_cd"] = LODARIO_COOLDOWN
		var blast: Dictionary = c.add_hazard({"kind": "land_blast", "pos": Vector2(e["pos"]), "r": LODARIO_RADIUS, "ratio": LODARIO_RATIO, "source": "lodario_salto", "life": 0.55, "max": 0.55})
		P2.update_blast(c, g, blast)
		return
	e["chrono_jump_cd"] = float(e.get("chrono_jump_cd", LODARIO_COOLDOWN)) - delta
	if float(e["chrono_jump_cd"]) > 0.0 or float(e.get("stun", 0.0)) > 0.0:
		return
	var from := Vector2(e["pos"])
	var target: Vector2 = g._get_enemy_target_pos(e)
	var dist: float = from.distance_to(target)
	if dist < LODARIO_MIN_DIST or dist > LODARIO_MAX_DIST:
		return
	var land: Vector2 = target.clamp(Vector2(40, 40), g.WORLD_SIZE - Vector2(40, 40))
	e["lodario_jump_from"] = from
	e["lodario_jump_to"] = land
	e["lodario_jump_duration"] = LODARIO_JUMP_TIME
	e["lodario_lunge_active"] = true
	e["lodario_jump_progress"] = 0.001
	e["facing_dir"] = (land - from).normalized()
	e["chrono_long"] = true
	e["chrono_warned"] = false
	g._add_text("SALTO LONGO", from + Vector2(-50, -80), Color(0.86, 0.7, 0.46), 0.8, 16)


# ------------------------------------------------------------ Sanguessuga
static func _update_leech(c, g, e: Dictionary) -> void:
	var state: String = String(e.get("leech_state", ""))
	var dist: float = Vector2(e["pos"]).distance_to(g.player_pos)
	match state:
		"dormant":
			e["alpha"] = float(e.get("alpha", 0.22)) * LEECH_ALPHA_MULT
			if float(e.get("leech_arm_timer", 1.0)) <= 0.0 and float(e.get("leech_timer", 0.0)) > 0.0 and dist <= LEECH_ATTACK_RANGE and g._local_player_targetable():
				e["leech_state"] = g.SANGUESSUGA_STATE_TRIGGERED
				e["state"] = g.SANGUESSUGA_STATE_TRIGGERED
				e["leech_timer"] = g.SANGUESSUGA_TRIGGER_TIME
				e["leech_target_peer"] = int(g._mp_unique_id())
				e["leech_target_pos"] = Vector2(g.player_pos)
				e["leech_hit_done"] = false
				e["alpha"] = 0.3
		"triggered", "leaping":
			if dist > LEECH_REVEAL_RANGE:
				e["alpha"] = 0.3
		"attached":
			if not bool(e.get("chrono_bit", false)):
				e["chrono_bit"] = true
				c.slow_player()
				c.bleed_player(LEECH_BLEED_TIME)
				g._add_text("SANGRAMENTO", g.player_pos + Vector2(0, -100), Color(0.92, 0.3, 0.42), 1.0, 17)
