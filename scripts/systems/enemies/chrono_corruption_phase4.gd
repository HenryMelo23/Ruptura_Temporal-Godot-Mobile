extends RefCounted
## Corrupcao Cronologica, fase 4 (Nexo). As magias do Nexo sao hazards em
## core.phase4_enemy_hazards; o inimigo corrompido altera a que acabou de criar:
## - Cartografo do Vazio: golpes (fenda e contato) prendem a jogadora no chao.
## - Cronofago: o raio da Cronofagia aumenta bastante.
## - Refrator Hostil: prisma (escudo) maior e cada disparo faz pequenas curvas.
## - Tecelao Vetorial: o rasgo (campo vetorial) tem alcance maior.
## - Eco Entropico: 3 explosoes em tempos diferentes, cada uma de um nivel; a
##   terceira e a de maior dano e raio.

const KINDS := ["cartografo_vazio", "cronofago", "refrator_hostil", "tecelao_vetorial", "eco_entropico"]
const CHRONO_RADIUS_MULT := 1.65
const WEAVER_RADIUS_MULT := 1.7
const PRISM_SCALE := 1.7
const CURVE_RATE := 1.35
const ECHO_RADII := [72.0, 108.0, 160.0]
const ECHO_RATIOS := [0.06, 0.09, 0.15]
const ECHO_FIRST := 0.75
const ECHO_STEP := 0.55


static func update(c, g, e: Dictionary, kind: String, _delta: float, snap_p4: int) -> void:
	var hazards: Array = g.phase4_enemy_hazards
	if hazards.size() <= snap_p4:
		return
	match kind:
		"cartografo_vazio":
			for i in range(snap_p4, hazards.size()):
				hazards[i]["chrono_root"] = true
		"cronofago":
			for i in range(snap_p4, hazards.size()):
				if String(hazards[i].get("kind", "")) == "chrono":
					hazards[i]["radius"] = float(hazards[i]["radius"]) * CHRONO_RADIUS_MULT
					hazards[i]["chrono_big"] = true
		"refrator_hostil":
			for i in range(snap_p4, hazards.size()):
				if String(hazards[i].get("kind", "")) == "hostile_prism":
					hazards[i]["chrono_big"] = true
		"tecelao_vetorial":
			for i in range(snap_p4, hazards.size()):
				if String(hazards[i].get("kind", "")) == "vector":
					hazards[i]["radius"] = float(hazards[i].get("radius", g.PHASE4_VECTOR_FIELD_RADIUS)) * WEAVER_RADIUS_MULT
					hazards[i]["chrono_big"] = true
		"eco_entropico":
			_replace_echoes(c, g, hazards, snap_p4)


static func on_contact(c, g, e: Dictionary) -> void:
	if String(e.get("type", "")) == "cartografo_vazio":
		c.root_player()


## Troca as 3 marcas do Eco por 3 explosoes de niveis crescentes.
static func _replace_echoes(c, g, hazards: Array, snap_p4: int) -> void:
	var samples: Array[Vector2] = []
	for i in range(snap_p4, hazards.size()):
		if String(hazards[i].get("kind", "")) == "echo":
			samples.append(Vector2(hazards[i]["pos"]))
	if samples.is_empty():
		return
	hazards.resize(snap_p4)
	# A amostra 0 e a posicao mais recente: ela recebe a explosao final.
	samples.reverse()
	for level in range(samples.size()):
		var lv: int = mini(level, 2)
		var warn: float = ECHO_FIRST + float(level) * ECHO_STEP
		c.add_hazard({"kind": "echo3", "pos": samples[level], "r": ECHO_RADII[lv], "ratio": ECHO_RATIOS[lv], "level": lv + 1, "warn": warn, "done": false, "life": warn + 0.4, "max": warn + 0.4})


static func update_echo(c, g, h: Dictionary) -> void:
	if bool(h["done"]) or float(h["age"]) < float(h["warn"]):
		return
	h["done"] = true
	var pos := Vector2(h["pos"])
	var level: int = int(h["level"])
	g._spawn_radial_particles(pos, Color(1.0, 0.42, 0.86), 6 + level * 5)
	if level >= 3:
		g.screen_shake_timer = maxf(float(g.screen_shake_timer), 0.18)
		g.screen_shake_strength = maxf(float(g.screen_shake_strength), 4.6)
	if Vector2(g.player_pos).distance_to(pos) <= float(h["r"]) and c.can_affect_player():
		c.hit_player(float(h["ratio"]), "eco_entropico")
		g._vibrate(50 + level * 30, 0.2 + 0.12 * float(level))


## Todo quadro na fase 4: raiz das fendas corrompidas e curva dos disparos do
## prisma corrompido.
static func update_world(c, g, delta: float) -> void:
	var prisms: Array[Vector2] = []
	for hazard in g.phase4_enemy_hazards:
		match String(hazard.get("kind", "")):
			"rift":
				if bool(hazard.get("chrono_root", false)) and bool(hazard.get("triggered", false)) and not bool(hazard.get("chrono_rooted", false)):
					hazard["chrono_rooted"] = true
					c.root_player()
			"hostile_prism":
				if bool(hazard.get("chrono_big", false)):
					prisms.append(Vector2(hazard["pos"]))
	for bullet in g.enemy_bullets:
		if String(bullet.get("type", "")) != "nexus_refracted":
			continue
		if not bullet.has("chrono_scan"):
			bullet["chrono_scan"] = true
			for origin in prisms:
				if origin.distance_to(Vector2(bullet["pos"])) <= 28.0:
					bullet["chrono_curve"] = 1.0 if g.rng.randf() < 0.5 else -1.0
					bullet["chrono_seed"] = g.rng.randf() * TAU
					break
		if not bullet.has("chrono_curve"):
			continue
		var age: float = float(bullet.get("chrono_age", 0.0)) + delta
		bullet["chrono_age"] = age
		var turn: float = sin(age * 4.5 + float(bullet["chrono_seed"])) * CURVE_RATE * float(bullet["chrono_curve"]) * delta
		bullet["dir"] = Vector2(bullet["dir"]).rotated(turn)
