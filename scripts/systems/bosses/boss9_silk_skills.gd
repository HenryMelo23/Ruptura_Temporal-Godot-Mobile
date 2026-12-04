class_name RTBoss9SilkSkills
extends RefCounted

## Habilidades do rework da MATRIARCA DOS OITO OLHOS (02/12/2026). O estado e a
## logica moram aqui; o RTBoss9Controller so despacha pelo modo. Roda na
## autoridade contra todos os jogadores; a replica recebe snapshot() e desenha
## (RTBoss9SilkPresentation).
##
## FAROL DOS OITO OLHOS (substitui o Olhar): feixes em cruz que giram em PASSOS
##   (tique-taque de 45 graus); a pre-linha mostra o proximo passo. Est. 2+: uma
##   segunda cruz gira ao contrario (8 olhos). Pilastra protege; visto = Bote.
## TEAR DA CRIPTA (assinatura): fios de pilastra a pilastra (os fios da Cripta:
##   prendem, deixam lento, 3 tiros rompem). Encostar num fio do Tear faz a teia
##   VIBRAR: pulso vermelho de 0,5 s e ela corre pelo fio ate o ponto tocado. A luz
##   da lamparina queima o fio.
## ESCUTA NO APAGAO (60%, 1x): no breu ela sobe ao teto e caca pelo som. "ELA
##   ESCUTA" com 2 batidas; quem estiver se MOVENDO na segunda batida leva a Queda
##   do Teto no ultimo som. Parado = nao e alvo. 3 escutas e ela desce tonta.
## MIL OLHOS EM ORBITA (25%): os 6 Olhos-Vigia ficam num anel em volta de onde o
##   alvo estava e olham para dentro com cones curtos; o anel gira 30 graus a cada
##   2 s (aviso antes). 2 olhos juntos = Bote na hora; 1 olho por 1,2 s = Bote.

const FAROL_STEPS := 6
const FAROL_STEP := 0.8
const FAROL_STEP_S2 := 0.68
const FAROL_WARN := 0.38

const TEAR_LIFE := 14.0
const TEAR_MAX := 6
const TEAR_GROW := 0.6
const TEAR_TOUCH := 18.0
const TEAR_CLEAR := 80.0
const TEAR_BURN := 0.9
const RIDE_WARN := 0.5
const RIDE_SPEED := 980.0
const RIDE_CD := 5.0
const RIDE_REACH := 1100.0
const RIDE_RADIUS := 85.0
const RIDE_DAMAGE := 0.07

const ESCUTA_BLACKOUT := 13.0
const ESCUTA_CLIMB := 0.8
const ESCUTA_HUNT := 1.1
const ESCUTA_BEAT := 0.5           # 2 batidas: 0 e 0,5 s; escuta na segunda
const ESCUTA_DROP := 0.55
const ESCUTA_RISE := 0.7
const ESCUTA_CYCLES := 3
const ESCUTA_MOVE := 45.0          # px/s: acima disso ela ouve

const ORBIT_RADIUS := 420.0
const ORBIT_STEP := 2.0
const ORBIT_WARN := 0.6
const ORBIT_TURN := PI / 6.0
const ORBIT_CONE := deg_to_rad(14.0)
const ORBIT_RANGE := 560.0   # passa um pouco do centro: o meio e fogo cruzado, fora do anel e seguro
const ORBIT_TIME := 16.0

var farol_base := 0.0
var farol_base2 := 0.0
var farol_step := 0

var woven := false
var ride_cd := 2.0
var ride_path: Array = []          # [de, ponta do fio, ponto tocado]
var ride_seg := 0
var ride_a := Vector2.ZERO          # fio vibrando (visual)
var ride_b := Vector2.ZERO

var esc_cycle := 0
var esc_sub := "climb"             # climb, hunt, listen, drop, rise, hiss
var esc_t := 0.0
var esc_target := Vector2.ZERO
var esc_heard: Array = []          # posicoes ouvidas (visual)

var orbit_on := false
var orbit_center := Vector2.ZERO
var orbit_angle := 0.0
var orbit_t := 0.0


func reset() -> void:
	farol_step = 0
	ride_cd = 2.0
	ride_path = []
	ride_seg = 0
	esc_cycle = 0
	esc_sub = "climb"
	esc_t = 0.0
	esc_heard = []
	orbit_on = false
	orbit_t = 0.0


# ================================================================ Farol dos Oito Olhos
func farol_step_time(b: RTBoss9Controller) -> float:
	return FAROL_STEP_S2 if b.stage >= 2 else FAROL_STEP


func start_farol(b: RTBoss9Controller, dir: Vector2) -> void:
	farol_base = dir.angle() + PI * 0.25
	farol_base2 = farol_base + PI / 8.0
	farol_step = 0
	b.spot = 0.0
	b._set_mode("olhar", "gaze")
	b.game._add_text("OITO OLHOS", b.game.player_pos + Vector2(0, -120), Color(1.0, 0.3, 0.35), 1.0, 22)


func farol_angles(stage: int, base: float, base2: float) -> Array:
	var out: Array = []
	for k in range(4):
		out.append(base + PI * 0.5 * float(k))
	if stage >= 2:
		for k in range(4):
			out.append(base2 + PI * 0.5 * float(k))
	return out


func beam_dirs(b: RTBoss9Controller) -> Array:
	var out: Array = []
	for a in farol_angles(b.stage, farol_base, farol_base2):
		out.append(Vector2.from_angle(float(a)))
	return out


## Direcoes do PROXIMO passo (pre-linha) e o quanto falta (0..1); vazio fora do aviso.
func next_dirs(b: RTBoss9Controller) -> Array:
	var st: float = farol_step_time(b)
	var into: float = fmod(b.t, st)
	if b.mode != "olhar" or into < st - FAROL_WARN or farol_step >= FAROL_STEPS - 1:
		return []
	var out: Array = []
	for a in farol_angles(b.stage, farol_base + PI * 0.25, farol_base2 - PI * 0.25):
		out.append(Vector2.from_angle(float(a)))
	return out


## Avanca os passos; devolve true quando o farol acabou.
func update_farol(b: RTBoss9Controller) -> bool:
	var want: int = int(b.t / farol_step_time(b))
	while farol_step < want and farol_step < FAROL_STEPS:
		farol_step += 1
		farol_base += PI * 0.25
		farol_base2 -= PI * 0.25
		if farol_step < FAROL_STEPS:
			b.game._play_sfx("boss_impact", 0.02, 0.22, 2.2)
	return farol_step >= FAROL_STEPS


# ================================================================ Tear da Cripta
func start_tear(b: RTBoss9Controller) -> void:
	b._set_mode("tear", "weave")
	b.moving = false
	woven = false


func update_tear(b: RTBoss9Controller) -> void:
	if b.t >= 0.5 and not woven:
		woven = true
		_weave(b)
	if b.t >= 0.9:
		b._end(1.0)


func _weave(b: RTBoss9Controller) -> void:
	var game: Node = b.game
	var cr: RTCriptaController = b.cr()
	var focus: Vector2 = game._boss_target_pos(false, 0.0)
	var n: int = 3 + mini(2, b.stage - 1)
	var pairs: Array = []
	var near: Array = []
	for pl in cr.pillars:
		if Vector2(pl["pos"]).distance_to(focus) < 760.0:
			near.append(pl)
	for i in range(near.size()):
		for j in range(i + 1, near.size()):
			var a: Vector2 = near[i]["pos"]
			var z: Vector2 = near[j]["pos"]
			var len: float = a.distance_to(z)
			if len < 240.0 or len > 760.0:
				continue
			var miss: float = RTUmbraHitbox.segment_distance(focus, a, z)
			# Perto do alvo, mas nunca em cima dele (o fio cresce como aviso).
			if miss < 320.0 and miss > TEAR_CLEAR:
				pairs.append([miss + game.rng.randf_range(0.0, 120.0), a, z, float(near[i]["r"]), float(near[j]["r"])])
	pairs.sort_custom(func(p, q): return float(p[0]) < float(q[0]))
	var made := 0
	for p in pairs:
		if made >= n:
			break
		var a2: Vector2 = p[1]
		var z2: Vector2 = p[2]
		var d: Vector2 = (z2 - a2).normalized()
		_add_thread(cr, a2 + d * float(p[3]), z2 - d * float(p[4]))
		made += 1
	# Sem pilastras perto: fios soltos cruzando a regiao do alvo.
	while made < n:
		var ang: float = game.rng.randf_range(0.0, PI)
		var off: Vector2 = Vector2.from_angle(ang + PI * 0.5) * game.rng.randf_range(TEAR_CLEAR + 10.0, 240.0) * (1.0 if game.rng.randf() < 0.5 else -1.0)
		_add_thread(cr, focus + off - Vector2.from_angle(ang) * 340.0, focus + off + Vector2.from_angle(ang) * 340.0)
		made += 1
	game._add_text("TEAR DA CRIPTA", game.player_pos + Vector2(0, -120), Color(0.95, 0.92, 1.0), 1.2, 22)
	game._spawn_radial_particles(Vector2(game.boss_pos), Color(0.92, 0.92, 1.0), 10)


func _add_thread(cr: RTCriptaController, a: Vector2, z: Vector2) -> void:
	var tear: Array = cr.threads.filter(func(th): return bool(th.get("tear", false)))
	if tear.size() >= TEAR_MAX:
		cr.threads.erase(tear[0])
	cr.threads.append({"a": a, "b": z, "t": 0.0, "life": TEAR_LIFE, "hp": 3, "tear": true, "burn": 0.0})


## Passivo: fios queimam na luz e, se alguem encostar, a teia vibra e ela corre.
func watch_threads(b: RTBoss9Controller, delta: float) -> void:
	var cr: RTCriptaController = b.cr()
	ride_cd = maxf(0.0, ride_cd - delta)
	for th in cr.threads:
		if not bool(th.get("tear", false)) or float(th["t"]) < TEAR_GROW:
			continue
		var lit := false
		for l in cr.lamps:
			if RTCriptaController.lamp_flicker(l) > 0.0 and RTUmbraHitbox.segment_distance(Vector2(l["pos"]), th["a"], th["b"]) < RTCriptaController.LAMP_RADIUS * 0.75:
				lit = true
				th["burn_at"] = Geometry2D.get_closest_point_to_segment(Vector2(l["pos"]), th["a"], th["b"])
		th["burn"] = float(th.get("burn", 0.0)) + delta if lit else maxf(0.0, float(th.get("burn", 0.0)) - delta)
		if float(th["burn"]) >= TEAR_BURN:
			th["hp"] = 0
			b.game._spawn_radial_particles(Vector2(th.get("burn_at", th["a"])), Color(1.0, 0.7, 0.3), 8)
	if b.mode != "walk" or ride_cd > 0.0 or b.blackout > 0.0:
		return
	for th in cr.threads:
		if not bool(th.get("tear", false)) or float(th["t"]) < TEAR_GROW or int(th["hp"]) <= 0:
			continue
		for v in cr.viewers():
			var feet: Vector2 = Vector2(v["pos"]) + Vector2(0, 30)
			if RTUmbraHitbox.segment_distance(feet, th["a"], th["b"]) >= TEAR_TOUCH:
				continue
			var touch: Vector2 = Geometry2D.get_closest_point_to_segment(feet, th["a"], th["b"])
			var me: Vector2 = b.game.boss_pos
			var end: Vector2 = th["a"] if me.distance_to(th["a"]) < me.distance_to(th["b"]) else th["b"]
			if me.distance_to(end) + end.distance_to(touch) > RIDE_REACH:
				continue
			_start_ride(b, me, end, touch, th)
			return


func _start_ride(b: RTBoss9Controller, me: Vector2, end: Vector2, touch: Vector2, th: Dictionary) -> void:
	ride_path = [me, end, touch]
	ride_seg = 0
	ride_a = th["a"]
	ride_b = th["b"]
	ride_cd = RIDE_CD
	b._set_mode("ride_warn", "crouch")
	b.game._add_text("A TEIA VIBRA", touch + Vector2(0, -80), Color(1.0, 0.3, 0.35), 0.9, 20)
	b._warn_local()


func update_ride(b: RTBoss9Controller, delta: float) -> void:
	b.moving = b.mode == "ride"
	if b.mode == "ride_warn":
		if b.t >= RIDE_WARN:
			b._set_mode("ride", "ride")
		return
	var step: float = RIDE_SPEED * delta
	while step > 0.0 and ride_seg < ride_path.size() - 1:
		var to: Vector2 = ride_path[ride_seg + 1]
		var pos: Vector2 = b.game.boss_pos
		var d: float = pos.distance_to(to)
		if d <= step:
			b.game.boss_pos = to
			step -= d
			ride_seg += 1
		else:
			b.game.boss_pos = pos + (to - pos) / d * step
			step = 0.0
	if ride_seg >= ride_path.size() - 1:
		b._land(ride_path[ride_path.size() - 1], RIDE_RADIUS, RIDE_DAMAGE)
		b.daze = 0.7
		b._end(1.2)


## Pulso que corre no fio durante o aviso: posicao (mundo) e progresso 0..1.
func ride_pulse(b: RTBoss9Controller) -> Vector2:
	if b.mode != "ride_warn" or ride_path.size() < 3:
		return Vector2.INF
	return Vector2(ride_path[1]).lerp(ride_path[2], clampf(b.t / RIDE_WARN, 0.0, 1.0))


# ================================================================ Escuta no Apagao
func start_escuta(b: RTBoss9Controller) -> void:
	b.blackout = ESCUTA_BLACKOUT
	esc_cycle = 0
	esc_sub = "climb"
	esc_t = 0.0
	esc_heard = []
	b._set_mode("escuta", "climb")
	b.game._add_text("APAGÃO", b.game.player_pos + Vector2(0, -120), Color(1.0, 0.3, 0.35), 2.0, 32)


func _esc(sub: String) -> void:
	esc_sub = sub
	esc_t = 0.0


func update_escuta(b: RTBoss9Controller, delta: float) -> void:
	var game: Node = b.game
	b.moving = false
	esc_t += delta
	match esc_sub:
		"climb", "rise":
			var dur: float = ESCUTA_CLIMB if esc_sub == "climb" else ESCUTA_RISE
			b.height = lerpf(0.0, 600.0, clampf(esc_t / dur, 0.0, 1.0))
			if esc_t >= dur:
				if esc_cycle >= ESCUTA_CYCLES:
					_finish_escuta(b)
				else:
					_esc("hunt")
		"hunt":
			b.height = 600.0
			b.anim = "climb"
			if esc_t >= ESCUTA_HUNT:
				_esc("listen")
				_beat(b)
		"listen":
			if esc_t >= ESCUTA_BEAT:
				_beat(b)
				_hear(b)
		"drop":
			b.anim = "drop"
			if esc_t >= ESCUTA_DROP:
				game.boss_pos = esc_target
				b.height = 0.0
				b._land(esc_target, RTBoss9Controller.DROP_RADIUS, RTBoss9Controller.DROP_DAMAGE)
				esc_cycle += 1
				_esc("rise")
				b.anim = "climb"
		"hiss":
			if esc_t >= 0.6:
				esc_cycle += 1
				if esc_cycle >= ESCUTA_CYCLES:
					_finish_escuta(b)
				else:
					_esc("hunt")


## Batida do coracao (aviso): vibracao e som para quem joga aqui.
func _beat(b: RTBoss9Controller) -> void:
	b.game._vibrate(70, 0.45)
	b.game._play_sfx("boss_impact", 0.02, 0.4, 0.55)


func _hear(b: RTBoss9Controller) -> void:
	var game: Node = b.game
	var cr: RTCriptaController = b.cr()
	esc_heard = []
	var best: Dictionary = {}
	for v in cr.viewers():
		if cr._target_velocity(v).length() > ESCUTA_MOVE:
			esc_heard.append(Vector2(v["pos"]))
			if best.is_empty() or int(v["peer_id"]) == int(game.boss_target_peer_id):
				best = v
	if best.is_empty():
		game._add_text("SILÊNCIO...", game.player_pos + Vector2(0, -110), Color(0.75, 0.82, 0.95), 0.9, 22)
		_esc("hiss")
		return
	esc_target = Vector2(best["pos"])
	cr.add_ripple(esc_target, 2.0)
	if bool(best["local"]):
		game._add_text("ELA TE OUVIU", esc_target + Vector2(0, -90), Color(1.0, 0.25, 0.3), 0.9, 22)
	_esc("drop")


func _finish_escuta(b: RTBoss9Controller) -> void:
	var p: Vector2 = b.cr()._dark_spot(240.0, 480.0)
	if p != Vector2.INF:
		b.game.boss_pos = p
	b.height = 0.0
	b.blackout = minf(b.blackout, 1.0)
	b.game._spawn_radial_particles(b.game.boss_pos, Color(0.55, 0.5, 0.48), 20)
	b.game.screen_shake_timer = maxf(float(b.game.screen_shake_timer), 0.25)
	b.game._add_text("ELA DESCEU", b.game.boss_pos + Vector2(0, -140), Color(1.0, 0.9, 0.4), 1.2, 22)
	b.daze = RTBoss9Controller.DAZE_TIME
	b._end(1.6)


## Sombra da queda e estado do aviso para o desenho ({} fora da escuta).
func escuta_view(b: RTBoss9Controller) -> Dictionary:
	if b.mode != "escuta":
		return {}
	return {"sub": esc_sub, "t": esc_t, "target": esc_target, "heard": esc_heard}


# ================================================================ Mil Olhos em Orbita
func start_orbit(b: RTBoss9Controller) -> void:
	orbit_on = true
	orbit_t = 0.0
	orbit_center = b.game._boss_target_pos(false, 0.0)
	orbit_angle = b.game.rng.randf_range(0.0, TAU)
	var k := 0
	for e in b.watchers():
		e["b9_orbit"] = k
		k += 1


func slot(k: int, angle: float) -> Vector2:
	return orbit_center + Vector2.from_angle(angle + TAU * float(k) / 6.0) * ORBIT_RADIUS


## Passo do anel: 0..1 dentro do periodo (o aviso e o fim do periodo).
func orbit_phase() -> float:
	return fmod(orbit_t, ORBIT_STEP) / ORBIT_STEP


func update_orbit(b: RTBoss9Controller, delta: float) -> void:
	if not orbit_on:
		return
	var before: int = int(orbit_t / ORBIT_STEP)
	orbit_t += delta
	if int(orbit_t / ORBIT_STEP) > before:
		orbit_angle += ORBIT_TURN
	for e in b.watchers():
		if not e.has("b9_orbit"):
			continue
		var want: Vector2 = slot(int(e["b9_orbit"]), orbit_angle)
		e["pos"] = Vector2(e["pos"]).lerp(want, clampf(delta * 6.0, 0.0, 1.0))
		e["facing_dir"] = (orbit_center - Vector2(e["pos"])).normalized()


func eye_sees(b: RTBoss9Controller, e: Dictionary, pos: Vector2) -> bool:
	var p: Vector2 = e["pos"]
	var to: Vector2 = pos - p
	if to.length() > ORBIT_RANGE:
		return false
	var look: Vector2 = Vector2(e.get("facing_dir", (orbit_center - p).normalized()))
	if absf(wrapf(to.angle() - look.angle(), -PI, PI)) > ORBIT_CONE + atan2(16.0, maxf(1.0, to.length())):
		return false
	return not b.cr().occluded(p, pos)


## Jogador mais visto pelos olhos: {"v": viewer, "n": quantos olhos}.
func seen_by_eyes(b: RTBoss9Controller, eyes: Array) -> Dictionary:
	var best: Dictionary = {}
	for v in b.cr().viewers():
		var n := 0
		for e in eyes:
			if eye_sees(b, e, Vector2(v["pos"])):
				n += 1
		if n > int(best.get("n", 0)):
			best = {"v": v, "n": n}
	return best


func stop_orbit() -> void:
	orbit_on = false


# ================================================================ replica
func snapshot() -> Dictionary:
	return {
		"fb": farol_base, "fb2": farol_base2, "fs": farol_step,
		"rp": PackedVector2Array(ride_path), "rs": ride_seg, "ra": ride_a, "rb": ride_b,
		"es": esc_sub, "et": esc_t, "eg": esc_target, "eh": PackedVector2Array(esc_heard), "ec": esc_cycle,
		"oo": orbit_on, "oc": orbit_center, "oa": orbit_angle, "ot": orbit_t,
	}


func apply_snapshot(data: Dictionary) -> void:
	if data.is_empty():
		return
	farol_base = float(data.get("fb", farol_base))
	farol_base2 = float(data.get("fb2", farol_base2))
	farol_step = int(data.get("fs", farol_step))
	ride_path = Array(PackedVector2Array(data.get("rp", PackedVector2Array())))
	ride_seg = int(data.get("rs", ride_seg))
	ride_a = Vector2(data.get("ra", ride_a))
	ride_b = Vector2(data.get("rb", ride_b))
	esc_sub = String(data.get("es", esc_sub))
	esc_t = float(data.get("et", esc_t))
	esc_target = Vector2(data.get("eg", esc_target))
	esc_heard = Array(PackedVector2Array(data.get("eh", PackedVector2Array())))
	esc_cycle = int(data.get("ec", esc_cycle))
	orbit_on = bool(data.get("oo", orbit_on))
	orbit_center = Vector2(data.get("oc", orbit_center))
	orbit_angle = float(data.get("oa", orbit_angle))
	orbit_t = float(data.get("ot", orbit_t))
