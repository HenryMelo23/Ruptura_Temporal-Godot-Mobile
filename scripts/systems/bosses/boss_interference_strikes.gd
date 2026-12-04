extends RefCounted
## Interferencias por golpes telegrafados (regra; desenho em
## scripts/presentation/boss_interference_presentation.gd). Todo golpe segue
## aviso -> execucao -> sumico, e o aviso usa as mesmas coordenadas do dano.
## - 3 RITUAL DO PAI-RATO: circulos no chao (um sob o jogador) explodem em
##   miasma depois de RITUAL_WARN: dano + lentidao curta.
## - 4 LINGUA DO NEXO: linha avisada atravessa a tela; a lingua acerta e puxa
##   o jogador para a borda de onde veio.
## - 6 CHUVA DA MATRIARCA: gotas com sombra crescendo; o impacto deixa poca acida.
## - 7 SOBREVOO DA FENIX: um voo e uma serie de FIRE_MIN_PASSES ou mais passagens
##   seguidas (a Fenix cruza a tela varias vezes, girando o angulo); cada passagem
##   e avisada pela sombra e deixa uma faixa de fogo. Passagens pares miram na
##   Geovana, as impares raspam ao lado, para sempre haver por onde sair.
## - 10 HOLOFOTE DA DONA BOLETA: holofote segue o jogador por SPOT_TRACK_BEATS,
##   trava por SPOT_LOCK_BEATS e o rojao cai na batida.

const RITUAL_RADIUS := 88.0
const RITUAL_WARN := 1.3
const RITUAL_FADE := 0.7
const RITUAL_DAMAGE := 0.06
const RITUAL_SLOW := 0.6
const RITUAL_SLOW_TIME := 1.2

const TONGUE_WIDTH := 52.0
const TONGUE_REACH := 950.0
const TONGUE_STRIKE := 0.4
const TONGUE_DAMAGE := 0.06
const TONGUE_PULL := 240.0

const ACID_FALL := 0.95
const ACID_RADIUS := 50.0
const ACID_SPLASH := 0.35
const ACID_DAMAGE := 0.05
const ACID_POOL_RADIUS := 58.0
const ACID_POOL_LIFE := 3.0
const ACID_POOL_DOT := 0.012
const ACID_MAX_POOLS := 14

const FIRE_WARN := 1.5
const FIRE_BURN := 2.8
const FIRE_MIN_PASSES := 7
const FIRE_MAX_PASSES := 10
const FIRE_LENGTH := 2400.0
const FIRE_DOT := 0.025

const SPOT_RADIUS := 90.0
const SPOT_TRACK_BEATS := 2
const SPOT_LOCK_BEATS := 2
const SPOT_BOOM := 0.5
const SPOT_DAMAGE := 0.08
const SPOT_FALLBACK_BEAT := 0.46

const DOT_PERIOD := 0.5
const PLAYER_RADIUS := 20.0


static func ritual_interval(level: int) -> float:
	return maxf(2.2, 5.0 - 0.45 * float(level))


static func ritual_count(level: int) -> int:
	return mini(6, 1 + level)


static func tongue_interval(level: int) -> float:
	return maxf(2.4, 6.0 - 0.6 * float(level))


static func tongue_count(level: int) -> int:
	return mini(4, 1 + level / 2)


static func tongue_warn(level: int) -> float:
	return maxf(0.65, 1.15 - 0.08 * float(level))


static func acid_rate(level: int) -> float:
	return minf(5.0, 1.0 + 0.6 * float(level))


static func fire_interval(level: int) -> float:
	return maxf(3.6, 9.0 - 0.9 * float(level))


## Passagens por voo: no minimo 7 (pedido do usuario, 02/12), +1 a cada 2 minutos.
static func fire_passes(level: int) -> int:
	return mini(FIRE_MAX_PASSES, FIRE_MIN_PASSES + level / 2)


static func fire_pass_gap(level: int) -> float:
	return maxf(0.55, 0.8 - 0.04 * float(level))


static func fire_width(level: int) -> float:
	return minf(170.0, 80.0 + 14.0 * float(level))


static func spot_every_beats(level: int) -> int:
	return 4 if level >= 3 else 8


static func spot_count(level: int) -> int:
	return mini(5, 1 + level)


static func update(ctl, game: Node, phase: int, delta: float) -> void:
	var level: int = int(ctl.level)
	match phase:
		3:
			_cadence(ctl, game, delta, ritual_interval(level), func() -> void: _spawn_rituals(ctl, game, ritual_count(level)))
		4:
			_cadence(ctl, game, delta, tongue_interval(level), func() -> void: _spawn_tongues(ctl, game, tongue_count(level), tongue_warn(level)))
		6:
			ctl.spawn_acc = float(ctl.spawn_acc) + acid_rate(level) * delta
			while float(ctl.spawn_acc) >= 1.0:
				ctl.spawn_acc = float(ctl.spawn_acc) - 1.0
				_spawn_acid(ctl, game)
		7:
			_update_flight(ctl, game, delta, level)
		10:
			_update_spot_beats(ctl, game, level)
	var in_dot := false
	var dot_ratio := 0.0
	var dot_source := ""
	var keep: Array[Dictionary] = []
	var player: Vector2 = Vector2(game.player_pos)
	for h in ctl.hazards:
		h["age"] = float(h["age"]) + delta
		h["life"] = float(h["life"]) - delta
		match String(h["kind"]):
			"ritual":
				_update_ritual(ctl, game, h)
			"tongue":
				_update_tongue(ctl, game, h)
			"acid":
				_update_acid(ctl, game, h)
			"acid_pool":
				if player.distance_to(Vector2(h["pos"])) <= float(h["radius"]) + PLAYER_RADIUS * 0.5:
					in_dot = true
					dot_ratio = maxf(dot_ratio, ACID_POOL_DOT)
					dot_source = "chuva_acida"
			"fire":
				if float(h["age"]) >= FIRE_WARN and in_strip(h, player, PLAYER_RADIUS * 0.5):
					in_dot = true
					dot_ratio = maxf(dot_ratio, FIRE_DOT)
					dot_source = "sobrevoo_fenix"
			"spot":
				_update_spot(ctl, game, h, delta)
		if float(h["life"]) > 0.0:
			keep.append(h)
	ctl.hazards = keep
	for target_value in ctl.remote_targets():
		var target: Dictionary = target_value
		var remote_pos := Vector2(target.get("pos", Vector2.ZERO))
		var remote_ratio := 0.0
		var remote_source := ""
		for hazard in keep:
			var kind := String(hazard.get("kind", ""))
			if kind == "acid_pool" and remote_pos.distance_to(Vector2(hazard["pos"])) <= float(hazard["radius"]) + PLAYER_RADIUS * 0.5:
				remote_ratio = maxf(remote_ratio, ACID_POOL_DOT)
				remote_source = "chuva_acida"
			elif kind == "fire" and float(hazard["age"]) >= FIRE_WARN and in_strip(hazard, remote_pos, PLAYER_RADIUS * 0.5):
				remote_ratio = maxf(remote_ratio, FIRE_DOT)
				remote_source = "sobrevoo_fenix"
		if remote_ratio > 0.0:
			ctl.remote_dot(target, remote_ratio, remote_source)
	if in_dot:
		ctl.dot_tick = float(ctl.dot_tick) - delta
		if float(ctl.dot_tick) <= 0.0:
			ctl.dot_tick = DOT_PERIOD
			ctl.dot_player(dot_ratio, dot_source)
	else:
		ctl.dot_tick = 0.2


static func _cadence(ctl, _game: Node, delta: float, interval: float, spawn: Callable) -> void:
	ctl.strike_timer = float(ctl.strike_timer) - delta
	if float(ctl.strike_timer) > 0.0:
		return
	ctl.strike_timer = interval
	spawn.call()


static func _clamp_world(game: Node, pos: Vector2) -> Vector2:
	return pos.clamp(Vector2(40, 40), Vector2(game.WORLD_SIZE) - Vector2(40, 40))


static func _near_player(game: Node, min_d: float, max_d: float) -> Vector2:
	var off: Vector2 = Vector2.from_angle(game.rng.randf_range(-PI, PI)) * game.rng.randf_range(min_d, max_d)
	return _clamp_world(game, Vector2(game.player_pos) + off)


static func count_kind(ctl, kind: String) -> int:
	var n := 0
	for h in ctl.hazards:
		if String(h["kind"]) == kind:
			n += 1
	return n


# ------------------------------------------------------------ ritual (3)
static func _spawn_rituals(ctl, game: Node, count: int) -> void:
	for i in range(count):
		var pos: Vector2 = Vector2(game.player_pos) if i == 0 else _near_player(game, 140.0, 340.0)
		ctl.add_hazard({"kind": "ritual", "pos": pos, "radius": RITUAL_RADIUS, "life": RITUAL_WARN + RITUAL_FADE, "fired": false, "spin": game.rng.randf_range(0.0, TAU)})
	game._play_sfx("shop_countdown_tick", 0.05, 0.3, 0.7)


static func _update_ritual(ctl, game: Node, h: Dictionary) -> void:
	if bool(h["fired"]) or float(h["age"]) < RITUAL_WARN:
		return
	h["fired"] = true
	var pos: Vector2 = Vector2(h["pos"])
	game._spawn_radial_particles(pos, ctl.color(), 8)
	if Vector2(game.player_pos).distance_to(pos) <= float(h["radius"]) + PLAYER_RADIUS * 0.5:
		ctl.hit_player(RITUAL_DAMAGE, "ritual_pai_rato")
		ctl.slow_player(RITUAL_SLOW, RITUAL_SLOW_TIME, "MIASMA")
	for target_value in ctl.remote_targets():
		var target: Dictionary = target_value
		if Vector2(target.get("pos", Vector2.ZERO)).distance_to(pos) <= float(h["radius"]) + PLAYER_RADIUS * 0.5:
			ctl.remote_hit_ratio(target, RITUAL_DAMAGE, "ritual_pai_rato")
			ctl.remote_status(target, "slow", RITUAL_SLOW_TIME)


# ------------------------------------------------------------ lingua (4)
static func _spawn_tongues(ctl, game: Node, count: int, warn: float) -> void:
	var base_angle: float = game.rng.randf_range(-PI, PI)
	for i in range(count):
		var dir: Vector2 = Vector2.from_angle(base_angle + float(i) * PI / float(maxi(1, count)) + game.rng.randf_range(-0.2, 0.2))
		var target: Vector2 = Vector2(game.player_pos)
		if i > 0:
			target += dir.orthogonal() * game.rng.randf_range(-260.0, 260.0)
		var origin: Vector2 = target - dir * TONGUE_REACH
		ctl.add_hazard({"kind": "tongue", "origin": origin, "dir": dir, "len": TONGUE_REACH * 2.0, "width": TONGUE_WIDTH, "warn": warn, "life": warn + TONGUE_STRIKE, "fired": false})


## Distancia do ponto ao segmento da lingua/faixa.
static func segment_distance(origin: Vector2, dir: Vector2, length: float, pos: Vector2) -> float:
	var along: float = clampf((pos - origin).dot(dir), 0.0, length)
	return pos.distance_to(origin + dir * along)


static func _update_tongue(ctl, game: Node, h: Dictionary) -> void:
	if bool(h["fired"]) or float(h["age"]) < float(h["warn"]):
		return
	h["fired"] = true
	var player: Vector2 = Vector2(game.player_pos)
	var origin: Vector2 = Vector2(h["origin"])
	if segment_distance(origin, Vector2(h["dir"]), float(h["len"]), player) <= float(h["width"]) * 0.5 + PLAYER_RADIUS:
		ctl.hit_player(TONGUE_DAMAGE, "lingua_do_nexo")
		ctl.push_player((origin - player).normalized() * TONGUE_PULL)
		game._add_text("PUXADA!", player + Vector2(0, -76), ctl.color(), 0.8, 17)
	for target_value in ctl.remote_targets():
		var target: Dictionary = target_value
		var remote_pos := Vector2(target.get("pos", Vector2.ZERO))
		if segment_distance(origin, Vector2(h["dir"]), float(h["len"]), remote_pos) <= float(h["width"]) * 0.5 + PLAYER_RADIUS:
			ctl.remote_hit_ratio(target, TONGUE_DAMAGE, "lingua_do_nexo")
			ctl.remote_reposition(target, (origin - remote_pos).normalized() * TONGUE_PULL, "lingua_do_nexo")


# ------------------------------------------------------------ chuva (6)
static func _spawn_acid(ctl, game: Node) -> void:
	var pos: Vector2 = Vector2(game.player_pos) if game.rng.randf() < 0.35 else _near_player(game, 60.0, 340.0)
	ctl.add_hazard({"kind": "acid", "pos": pos, "radius": ACID_RADIUS, "life": ACID_FALL + ACID_SPLASH, "fired": false})


static func _update_acid(ctl, game: Node, h: Dictionary) -> void:
	if bool(h["fired"]) or float(h["age"]) < ACID_FALL:
		return
	h["fired"] = true
	var pos: Vector2 = Vector2(h["pos"])
	if Vector2(game.player_pos).distance_to(pos) <= float(h["radius"]) + PLAYER_RADIUS * 0.5:
		ctl.hit_player(ACID_DAMAGE, "chuva_acida")
	for target_value in ctl.remote_targets():
		var target: Dictionary = target_value
		if Vector2(target.get("pos", Vector2.ZERO)).distance_to(pos) <= float(h["radius"]) + PLAYER_RADIUS * 0.5:
			ctl.remote_hit_ratio(target, ACID_DAMAGE, "chuva_acida")
	if count_kind(ctl, "acid_pool") < ACID_MAX_POOLS:
		ctl.add_hazard({"kind": "acid_pool", "pos": pos, "radius": ACID_POOL_RADIUS, "life": ACID_POOL_LIFE, "max": ACID_POOL_LIFE})


# ------------------------------------------------------------ fenix (7)
## Voo: descansa fire_interval, depois faz fire_passes passagens separadas por
## fire_pass_gap. O angulo gira a cada passagem (ela circula por cima da Geovana).
static func _update_flight(ctl, game: Node, delta: float, level: int) -> void:
	if int(ctl.fire_passes_left) > 0:
		ctl.fire_pass_timer = float(ctl.fire_pass_timer) - delta
		if float(ctl.fire_pass_timer) <= 0.0:
			_spawn_flyover(ctl, game, fire_width(level), int(ctl.fire_pass_index))
			ctl.fire_pass_index = int(ctl.fire_pass_index) + 1
			ctl.fire_passes_left = int(ctl.fire_passes_left) - 1
			ctl.fire_pass_timer = fire_pass_gap(level)
			if int(ctl.fire_passes_left) <= 0:
				ctl.strike_timer = fire_interval(level)
		return
	_cadence(ctl, game, delta, fire_interval(level), func() -> void: _begin_flight(ctl, game, level))


static func _begin_flight(ctl, game: Node, level: int) -> void:
	ctl.fire_passes_left = fire_passes(level)
	ctl.fire_pass_index = 0
	ctl.fire_pass_timer = 0.0
	ctl.fire_angle = game.rng.randf_range(-PI, PI)
	ctl.fire_spin = 1.0 if game.rng.randf() < 0.5 else -1.0
	game._play_sfx("Boss-Onda.mp3", 0.05, 0.35, 1.2)


static func _spawn_flyover(ctl, game: Node, width: float, index: int) -> void:
	var angle: float = float(ctl.fire_angle) + float(ctl.fire_spin) * float(index) * (PI / float(FIRE_MIN_PASSES)) * 2.3
	var dir: Vector2 = Vector2.from_angle(angle)
	var side: float = 0.0
	if index % 2 == 1:
		side = (1.0 if (index / 2) % 2 == 0 else -1.0) * (width + game.rng.randf_range(40.0, 160.0))
	else:
		side = game.rng.randf_range(-0.4, 0.4) * width
	var center: Vector2 = Vector2(game.player_pos) + dir.orthogonal() * side
	ctl.add_hazard({"kind": "fire", "center": center, "dir": dir, "len": FIRE_LENGTH, "width": width, "life": FIRE_WARN + FIRE_BURN, "max": FIRE_WARN + FIRE_BURN, "pass": index})
	game._play_sfx("Boss-Onda.mp3", 0.1, 0.16, 1.45)


static func in_strip(h: Dictionary, pos: Vector2, margin: float = 0.0) -> bool:
	var rel: Vector2 = pos - Vector2(h["center"])
	var dir: Vector2 = Vector2(h["dir"])
	return absf(rel.dot(dir)) <= float(h["len"]) * 0.5 and absf(rel.dot(dir.orthogonal())) <= float(h["width"]) * 0.5 + margin


# ------------------------------------------------------------ holofote (10)
## Avanca a contagem de batidas (relogio do Bailao; sem ele, batida fixa).
static func _update_spot_beats(ctl, game: Node, level: int) -> void:
	var index: int = _beat_index(game)
	if index == int(ctl.beat_count):
		return
	ctl.beat_count = index
	for h in ctl.hazards:
		if String(h["kind"]) == "spot":
			h["beat"] = true
	if index % spot_every_beats(level) == 0:
		_spawn_spots(ctl, game, spot_count(level))


static func _beat_index(game: Node) -> int:
	var baile = game.get("baile_controller")
	if baile != null and baile.get("beat") != null:
		return int(baile.beat.beat_index)
	return int(floor(float(game.time_alive) / SPOT_FALLBACK_BEAT))


static func beat_len(game: Node) -> float:
	var baile = game.get("baile_controller")
	if baile != null and baile.get("beat") != null:
		return float(baile.beat.beat_len())
	return SPOT_FALLBACK_BEAT


static func _spawn_spots(ctl, game: Node, count: int) -> void:
	var player: Vector2 = Vector2(game.player_pos)
	for i in range(count):
		var offset: Vector2 = Vector2.ZERO if i == 0 else Vector2.from_angle(game.rng.randf_range(-PI, PI)) * game.rng.randf_range(90.0, 220.0)
		var origin: Vector2 = player + Vector2.from_angle(game.rng.randf_range(-PI, PI)) * 760.0
		ctl.add_hazard({"kind": "spot", "origin": origin, "pos": player.lerp(origin, 0.55), "offset": offset, "state": "track", "beats": SPOT_TRACK_BEATS, "radius": SPOT_RADIUS, "life": 99.0, "beat": false})


static func _update_spot(ctl, game: Node, h: Dictionary, delta: float) -> void:
	var stepped: bool = bool(h["beat"])
	h["beat"] = false
	match String(h["state"]):
		"track":
			var goal: Vector2 = _clamp_world(game, Vector2(game.player_pos) + Vector2(h["offset"]))
			h["pos"] = Vector2(h["pos"]).lerp(goal, 1.0 - exp(-7.0 * delta))
			if stepped:
				h["beats"] = int(h["beats"]) - 1
				if int(h["beats"]) <= 0:
					h["state"] = "lock"
					h["beats"] = SPOT_LOCK_BEATS
		"lock":
			if stepped:
				h["beats"] = int(h["beats"]) - 1
				if int(h["beats"]) <= 0:
					_spot_boom(ctl, game, h)
		"boom":
			pass


static func _spot_boom(ctl, game: Node, h: Dictionary) -> void:
	h["state"] = "boom"
	h["life"] = SPOT_BOOM
	h["age"] = 0.0
	var pos: Vector2 = Vector2(h["pos"])
	game._spawn_radial_particles(pos, Color(1.0, 0.78, 0.3), 10)
	game.screen_shake_timer = maxf(float(game.screen_shake_timer), 0.1)
	game._play_sfx("boss_impact", 0.1, 0.35, 1.2)
	if Vector2(game.player_pos).distance_to(pos) <= float(h["radius"]) + PLAYER_RADIUS * 0.5:
		ctl.hit_player(SPOT_DAMAGE, "rojao_dona_boleta")
	for target_value in ctl.remote_targets():
		var target: Dictionary = target_value
		if Vector2(target.get("pos", Vector2.ZERO)).distance_to(pos) <= float(h["radius"]) + PLAYER_RADIUS * 0.5:
			ctl.remote_hit_ratio(target, SPOT_DAMAGE, "rojao_dona_boleta")
