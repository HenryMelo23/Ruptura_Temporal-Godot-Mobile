class_name RTBoss8SundialSkills
extends RefCounted

## Habilidades do CASCO-DE-SOL (rework 02/12/2026). O dono do estado e da logica e
## este owner; o RTBoss8Controller so despacha pelo modo. Tudo roda na autoridade;
## a replica recebe snapshot() e so desenha (RTBoss8SundialPresentation).
##
## HORA MARCADA (assinatura, estagio 1+): o chao vira o mostrador do relogio de sol.
##   Ele bate no casco e ANUNCIA a sequencia de horas (algarismo romano no chao +
##   badalada com anel). Depois cada setor enche (aviso) e EXPLODE em calor.
##   Est. 2: horas opostas em par. Est. 3: 4 horas, e cada setor que explode
##   ADIANTA +1 hora (o fogo anda no sentido horario).
## PIAO DO SOL (estagio 2+): recolhe no casco, mostra o caminho com 2-3 ricochetes
##   nas bordas da arena e rola por ele; deixa brasas de areia que estouram para os
##   lados 1 s depois. Ao parar fica TONTO (leva mais dano).
## ECLIPSE REBOBINADO (30%, 1x): aneis retos; o tempo PARA (linhas-fantasma ate o
##   casco); O TEMPO VOLTA: cada bala refaz o caminho ate o casco. Depois CASCO
##   RACHADO (3 s levando 1,5x).

const DIAL_RADIUS := 820.0
const DIAL_INNER := 96.0
const SECTOR_HALF := PI / 12.0
const HORA_REVEAL := 0.5
const HORA_PAUSE := 0.35
const HORA_CHARGE := 0.9
const HORA_CHARGE_S3 := 0.7
const HORA_FLARE := 0.4
const HORA_DAMAGE := 1.25
const HORA_ECHO := 0.6

const PIAO_RETRACT := 0.55
const PIAO_TELEGRAPH := 0.8
const PIAO_SPEED := 780.0
const PIAO_MARGIN := 130.0
const PIAO_EMBER_STEP := 96.0
const PIAO_EMBER_DELAY := 1.0
const PIAO_DIZZY := 1.1
const PIAO_DIZZY_TAKEN := 1.35

const ECL_EMIT_END := 4.0
const ECL_FREEZE := 1.6
const ECL_RETURN_MULT := 1.35
const ECL_RETURN_MAX := 3.4
const ECL_CRACKED := 3.0
const ECL_CRACKED_TAKEN := 1.5

var hours: Array = []        # passos: cada um e um Array de horas (1..12)
var hora_t := 0.0
var dial_center := Vector2.ZERO
var revealed := 0            # horas ja anunciadas
var blasted := 0             # passos que ja explodiram
var flares: Array = []       # {h, t} setor queimando (so visual)
var echoes: Array = []       # {h, t} est. 3: hora adiantada carregando
var path: Array = []         # pontos do piao
var seg := 0
var ember_acc := 0.0
var ecl_phase := 0           # 0 emitindo, 1 parado, 2 voltando


func reset() -> void:
	hours = []
	hora_t = 0.0
	blasted = 0
	flares = []
	echoes = []
	path = []
	seg = 0
	ember_acc = 0.0
	ecl_phase = 0


static func hour_angle(h: int) -> float:
	return -PI * 0.5 + TAU * float(h % 12) / 12.0


static func hour_at(center: Vector2, pos: Vector2) -> int:
	var k: int = int(round(wrapf((pos - center).angle() + PI * 0.5, 0.0, TAU) / (TAU / 12.0))) % 12
	return 12 if k == 0 else k


static func sector_has(center: Vector2, h: int, pos: Vector2) -> bool:
	var d: Vector2 = pos - center
	var dist: float = d.length()
	if dist < DIAL_INNER or dist > DIAL_RADIUS:
		return false
	return absf(wrapf(d.angle() - hour_angle(h), -PI, PI)) <= SECTOR_HALF


static func wrap_hour(h: int) -> int:
	return ((h - 1) % 12 + 12) % 12 + 1


func charge_time(b: RTBoss8Controller) -> float:
	return HORA_CHARGE_S3 if b.stage >= 3 else HORA_CHARGE


func reveal_total() -> float:
	return float(hours.size()) * HORA_REVEAL + HORA_PAUSE


## Passo que esta enchendo agora (-1 se ainda anunciando ou acabou) e o quanto (0..1).
func charging(b: RTBoss8Controller) -> Vector2:
	var exec: float = hora_t - reveal_total()
	if exec < 0.0 or blasted >= hours.size():
		return Vector2(-1.0, 0.0)
	var ct: float = charge_time(b)
	return Vector2(float(blasted), clampf((exec - float(blasted) * ct) / ct, 0.0, 1.0))


# ================================================================ Hora Marcada
func start_hora(b: RTBoss8Controller) -> void:
	var game: Node = b.game
	b._set_mode("hora", "chime")
	b.moving = false
	hora_t = 0.0
	revealed = 0
	blasted = 0
	flares = []
	echoes = []
	dial_center = Vector2(game.boss_pos)
	var n: int = 4 if b.stage >= 3 else 3
	var h: int = hour_at(dial_center, game._boss_target_pos(false))
	hours = []
	for i in range(n):
		var step: Array = [h]
		if b.stage >= 2:
			step.append(wrap_hour(h + 6))
		hours.append(step)
		# Proxima hora: longe da anterior (2 a 4 casas), para dar tempo de cruzar.
		h = wrap_hour(h + game.rng.randi_range(2, 4) * (1 if game.rng.randf() < 0.5 else -1))
	game._add_text("HORA MARCADA", Vector2(game.boss_pos) + Vector2(0, -236), Color(1.0, 0.84, 0.36), 1.4, 24)


func update_hora(b: RTBoss8Controller, dt: float) -> void:
	var game: Node = b.game
	hora_t += dt
	_tick_visuals(dt)
	if b.anim == "chime" and hora_t >= reveal_total():
		b.anim = "cast"
		b.anim_t = 0.64
	# Anuncio: cada hora badala no casco (anel lento de areia) na ordem.
	while revealed < hours.size() and hora_t >= float(revealed) * HORA_REVEAL:
		var i: int = revealed
		revealed += 1
		for hv in hours[i]:
			var rim: Vector2 = b.rim_point(hour_angle(int(hv)))
			b.s8().ring(rim, 8 if b.stage < 3 else 10, 130.0, float(i) * 0.4, RTSertaoController.COL_SUN, {"acc": 20.0, "smax": 200.0, "r": 8.0, "life": 5.0, "src": "boss8_sol", "dmg": b.s8().boss_bullet_damage()})
		game._spawn_radial_particles(b.shell_center(), Color(1.0, 0.86, 0.4), 4)
		game._play_sfx("boss_impact", 0.04, 0.35, 1.5 + 0.1 * float(i))
	var ch: Vector2 = charging(b)
	if ch.x >= 0.0 and ch.y >= 1.0:
		for hv in hours[int(ch.x)]:
			_blast(b, int(hv), false)
		blasted += 1
	var kept: Array = []
	for e in echoes:
		e["t"] = float(e["t"]) + dt
		if float(e["t"]) >= HORA_ECHO:
			_blast(b, int(e["h"]), true)
		else:
			kept.append(e)
	echoes = kept
	if blasted >= hours.size() and echoes.is_empty() and flares.is_empty():
		b._end_attack()


func _blast(b: RTBoss8Controller, h: int, is_echo: bool) -> void:
	var game: Node = b.game
	flares.append({"h": h, "t": 0.0})
	for target_value in game._combat_targets():
		var target: Dictionary = target_value
		if sector_has(dial_center, h, Vector2(target.get("pos", Vector2.INF))):
			if b.s8()._damage_target(target, b.s8().boss_bullet_damage(HORA_DAMAGE), "boss8_hora") and bool(target.get("local", false)):
				game._add_text("%s HORAS" % roman(h), Vector2(target["pos"]) + Vector2(0, -90), Color(1.0, 0.7, 0.3), 0.7, 18)
	var mid: Vector2 = dial_center + Vector2.from_angle(hour_angle(h)) * DIAL_RADIUS * 0.55
	game._spawn_radial_particles(mid, Color(1.0, 0.78, 0.32), 10)
	game.screen_shake_timer = maxf(float(game.screen_shake_timer), 0.12)
	game.screen_shake_strength = maxf(float(game.screen_shake_strength), 5.0)
	if b.stage >= 3 and not is_echo:
		echoes.append({"h": wrap_hour(h + 1), "t": 0.0})


func _tick_visuals(dt: float) -> void:
	var kept: Array = []
	for f in flares:
		f["t"] = float(f["t"]) + dt
		if float(f["t"]) < HORA_FLARE:
			kept.append(f)
	flares = kept


static func roman(h: int) -> String:
	return ["XII", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII"][clampi(h, 0, 12)]


# ================================================================ Piao do Sol
func start_piao(b: RTBoss8Controller) -> void:
	b._set_mode("retract", "retract")
	path = []
	seg = 0
	ember_acc = 0.0


func update_piao(b: RTBoss8Controller, dt: float) -> void:
	var game: Node = b.game
	match b.mode:
		"retract":
			if b.t >= PIAO_RETRACT:
				var dir: Vector2 = (b.s8().predicted_target(0.45) - Vector2(game.boss_pos)).normalized()
				path = build_path(game.experimental_phase_controller.boss_encounter_rect().grow(-PIAO_MARGIN), Vector2(game.boss_pos), dir if dir.length() > 0.1 else Vector2.RIGHT, 2 if b.stage < 3 else 3, 1750.0 if b.stage < 3 else 2300.0)
				seg = 0
				b.mode = "roll_prep"
				b.t = 0.0
				b.anim = "shell"
		"roll_prep":
			if b.t >= PIAO_TELEGRAPH:
				b.mode = "roll"
				b.t = 0.0
				b.anim = "roll"
				b.anim_t = 0.0
		"roll":
			_roll(b, dt)
		"dizzy":
			if b.t >= PIAO_DIZZY:
				b._end_attack()


func _roll(b: RTBoss8Controller, dt: float) -> void:
	var game: Node = b.game
	if seg >= path.size() - 1:
		b._set_mode("dizzy", "dizzy")
		game._add_text("TONTO", Vector2(game.boss_pos) + Vector2(0, -200), Color(1.0, 0.9, 0.6), 1.0, 20)
		return
	var to: Vector2 = path[seg + 1]
	var pos: Vector2 = game.boss_pos
	var dir: Vector2 = (to - pos).normalized()
	var step: float = minf(PIAO_SPEED * dt, pos.distance_to(to))
	game.boss_pos = pos + dir * step
	if absf(dir.x) > 0.1:
		b.facing = signf(dir.x)
	ember_acc += step
	while ember_acc >= PIAO_EMBER_STEP:
		ember_acc -= PIAO_EMBER_STEP
		var at: Vector2 = Vector2(game.boss_pos) + Vector2(0, 40)
		for side in [-1.0, 1.0]:
			b.s8().shoot(at, dir.orthogonal() * side, 150.0, RTSertaoController.COL_SAND, {"delay": PIAO_EMBER_DELAY, "freeze_col": RTSertaoController.COL_SUN, "acc": 60.0, "smax": 230.0, "r": 7.0, "life": 4.4, "src": "boss8_brasa", "dmg": b.s8().boss_bullet_damage(0.9)})
	if Vector2(game.boss_pos).distance_to(to) < 1.0:
		seg += 1
		_wall_hit(b)


func _wall_hit(b: RTBoss8Controller) -> void:
	var game: Node = b.game
	var pos: Vector2 = Vector2(game.boss_pos) + Vector2(0, 60)
	var last: bool = seg >= path.size() - 1
	b.s8().ring(pos, 14 if last else 10, 175.0, game.rng.randf() * TAU, RTSertaoController.COL_SUN, {"acc": 30.0, "smax": 240.0, "r": 9.0, "src": "boss8_sol", "dmg": b.s8().boss_bullet_damage()})
	game._spawn_radial_particles(pos, Color(0.94, 0.78, 0.5), 18)
	game.shockwaves.append({"pos": pos, "radius": 20.0, "max": 150.0, "life": 0.3, "max_life": 0.3, "hit": {}, "visual_only": true, "color": Color(1.0, 0.8, 0.4)})
	game.screen_shake_timer = maxf(float(game.screen_shake_timer), 0.22)
	game.screen_shake_strength = maxf(float(game.screen_shake_strength), 11.0)


## Caminho com ricochetes dentro de `rect` (pontos, comecando em `from`).
static func build_path(rect: Rect2, from: Vector2, dir: Vector2, bounces: int, budget: float) -> Array:
	var p: Vector2 = from.clamp(rect.position + Vector2.ONE, rect.end - Vector2.ONE)
	var d: Vector2 = dir.normalized()
	var out: Array = [p]
	var left: float = budget
	for _i in range(bounces + 1):
		var tx: float = INF
		var ty: float = INF
		if d.x > 0.001:
			tx = (rect.end.x - p.x) / d.x
		elif d.x < -0.001:
			tx = (rect.position.x - p.x) / d.x
		if d.y > 0.001:
			ty = (rect.end.y - p.y) / d.y
		elif d.y < -0.001:
			ty = (rect.position.y - p.y) / d.y
		var hit: float = minf(tx, ty)
		var travel: float = minf(hit, left)
		p = p + d * travel
		out.append(p)
		left -= travel
		if left <= 1.0:
			break
		if tx <= ty:
			d.x = -d.x
		else:
			d.y = -d.y
	return out


# ================================================================ Eclipse Rebobinado
func start_eclipse(b: RTBoss8Controller) -> void:
	var game: Node = b.game
	b._set_mode("eclipse", "eclipse")
	b.emit = 0.3
	b.count = 0
	b.eclipse_frozen = false
	ecl_phase = 0
	game._add_text("ECLIPSE", Vector2(game.boss_pos) + Vector2(0, -250), Color(0.86, 0.7, 1.0), 2.4, 40)
	game._add_text("O TEMPO VAI VOLTAR", Vector2(game.boss_pos) + Vector2(0, -212), Color(0.6, 0.96, 1.0), 2.2, 20)
	game.screen_shake_timer = maxf(float(game.screen_shake_timer), 0.4)


func update_eclipse(b: RTBoss8Controller, dt: float) -> void:
	var game: Node = b.game
	if b.mode == "cracked":
		if b.t >= ECL_CRACKED:
			b._end_attack()
		return
	match ecl_phase:
		0:
			b.emit -= dt
			while b.emit <= 0.0 and b.t < ECL_EMIT_END - 0.3:
				b.emit += 0.5
				var gap_angle: float = (game._boss_target_pos(false) - b.shell_center()).angle() + float(b.count) * 0.55
				b.s8().ring(b.shell_center(), 26, 165.0, float(b.count) * 0.12, RTSertaoController.COL_ECLIPSE, {"r": 8.0, "life": 9.0, "src": "boss8_eclipse", "dmg": b.s8().boss_bullet_damage()}, gap_angle, 3)
				b.count += 1
			if b.t >= ECL_EMIT_END:
				_rewind_freeze(b)
		1:
			if b.t >= ECL_EMIT_END + ECL_FREEZE:
				ecl_phase = 2
				game._add_text("O TEMPO VOLTA", game.player_pos + Vector2(0, -160), Color(0.86, 0.7, 1.0), 1.2, 30)
				game._play_sfx("boss_impact", 0.05, 0.6, 0.6)
		2:
			if returning_count(b) == 0 or b.t >= ECL_EMIT_END + ECL_FREEZE + ECL_RETURN_MAX:
				b.s8().clear_bullets(0, true)
				b._set_mode("cracked", "cracked")
				game._add_text("CASCO RACHADO", Vector2(game.boss_pos) + Vector2(0, -230), Color(1.0, 0.8, 0.4), 1.6, 26)
				game._spawn_radial_particles(b.shell_center(), Color(0.86, 0.7, 1.0), 30)
				game.screen_shake_timer = maxf(float(game.screen_shake_timer), 0.35)
				game.screen_shake_strength = maxf(float(game.screen_shake_strength), 12.0)


## Para tudo e inverte: cada bala volta pelo mesmo caminho ate o casco.
func _rewind_freeze(b: RTBoss8Controller) -> void:
	var game: Node = b.game
	ecl_phase = 1
	b.eclipse_frozen = true
	for bullet in b.s8().bullets:
		var traveled: float = float(bullet.get("t", 0.0))
		bullet["delay"] = ECL_FREEZE
		bullet["aim"] = false
		bullet["v"] = -Vector2(bullet["v"])
		bullet["w"] = -float(bullet.get("w", 0.0))
		bullet["acc"] = 0.0
		bullet["s"] = maxf(60.0, float(bullet["s"])) * ECL_RETURN_MULT
		bullet["smax"] = maxf(float(bullet.get("smax", 900.0)), float(bullet["s"]))
		bullet["fc"] = RTSertaoController.COL_FROZEN
		bullet["life"] = ECL_FREEZE + traveled / ECL_RETURN_MULT + 0.1
		bullet["rewind"] = true
	game._add_text("O TEMPO PAROU", game.player_pos + Vector2(0, -160), Color(0.5, 0.96, 1.0), 1.2, 30)
	game.screen_shake_timer = maxf(float(game.screen_shake_timer), 0.2)


func returning_count(b: RTBoss8Controller) -> int:
	var n := 0
	for bullet in b.s8().bullets:
		if bool(bullet.get("rewind", false)):
			n += 1
	return n


func damage_taken_multiplier(mode: String) -> float:
	match mode:
		"dizzy":
			return PIAO_DIZZY_TAKEN
		"cracked":
			return ECL_CRACKED_TAKEN
	return -1.0


# ================================================================ replica
func snapshot() -> Dictionary:
	var hp := PackedInt32Array()
	for step in hours:
		hp.append(Array(step).size())
		for hv in step:
			hp.append(int(hv))
	var fl := PackedFloat32Array()
	for f in flares:
		fl.append_array([float(f["h"]), float(f["t"])])
	for e in echoes:
		fl.append_array([-float(e["h"]), float(e["t"])])
	return {"h": hp, "ht": hora_t, "dc": dial_center, "bl": blasted, "rv": revealed, "fl": fl, "path": PackedVector2Array(path), "seg": seg, "ep": ecl_phase}


func apply_snapshot(data: Dictionary) -> void:
	if data.is_empty():
		return
	var hp = data.get("h", PackedInt32Array())
	hours = []
	var i := 0
	while i < hp.size():
		var n: int = int(hp[i])
		var step: Array = []
		for k in range(n):
			if i + 1 + k < hp.size():
				step.append(int(hp[i + 1 + k]))
		hours.append(step)
		i += n + 1
	hora_t = float(data.get("ht", hora_t))
	dial_center = Vector2(data.get("dc", dial_center))
	blasted = int(data.get("bl", blasted))
	revealed = int(data.get("rv", revealed))
	flares = []
	echoes = []
	var fl = data.get("fl", PackedFloat32Array())
	for o in range(0, fl.size() - 1, 2):
		if float(fl[o]) >= 0.0:
			flares.append({"h": int(fl[o]), "t": float(fl[o + 1])})
		else:
			echoes.append({"h": int(-fl[o]), "t": float(fl[o + 1])})
	path = Array(PackedVector2Array(data.get("path", PackedVector2Array())))
	seg = int(data.get("seg", seg))
	ecl_phase = int(data.get("ep", ecl_phase))
