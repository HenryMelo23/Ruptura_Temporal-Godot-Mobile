class_name RTAcorrentadaChainRig
extends RefCounted

## Estado visual das duas correntes da Acorrentada (so desenho, sem regra de jogo).
## Cada corrente e uma corda Verlet presa na mao (ancora de RTAcorrentadaSprites, que le
## hands.json). Parada ou correndo, a corda cai ate a linha dos pes e arrasta no chao.
## Nos golpes, uma pose procedural (chicote, arco, giro, puxao) puxa cada elo como mola,
## sem teleportar: firme perto da mao, frouxa na ponta, e a ponta segue a pose de alguns
## quadros atras. A onda sai da mao, chega atrasada na ponta, passa do ponto e volta, e a
## corrente solta elos para alcancar o golpe e recolhe devagar depois.
## Custo: 2 cordas x 16 pontos x 6 iteracoes por quadro, sem alocar nada novo por elo.

const Sprites := preload("res://scripts/presentation/acorrentada_sprites.gd")

const POINTS := 16
const SEGMENT := 8.0
## Teto do segmento quando a corrente solta elos (Agarrao a 430 px cabe em 15 x 32).
const MAX_SEGMENT := 32.0
const GRAVITY := 900.0
const FLOOR_BELOW_FEET := 4.0
const FLOOR_FRICTION := 0.55
const AIR_DAMP := 0.985
const ITERATIONS := 6
const POSE_IN := 26.0
const POSE_OUT := 7.5
## Mola da pose: forca por quadro perto da mao e na ponta, e o freio enquanto puxa.
const DRIVE_ROOT := 0.5
const DRIVE_TIP := 0.24
const DRIVE_DAMP := 0.16
## Agarrao: a corrente segue o gancho quase rigida (a ponta nao pode ficar para tras).
const DRIVE_RIGID := 0.9
## A ponta segue a pose de ate LAG_FRAMES quadros atras (a onda percorre a corrente).
const LAG_FRAMES := 3
## A pose corre um pouco na frente do golpe para a ponta chegar junto com o dano.
const POSE_LEAD := 0.06
## Soltar e recolher elos (px/s por segmento).
const PAYOUT_RATE := 260.0
const REEL_RATE := 30.0
## Correndo, a corrente que arrasta passa atras do corpo; segura um pouco ao parar.
const BEHIND_HOLD := 0.22
## Parada, a sobra da corda deita no chao ao lado dela (enrolando para tras) em vez de
## se amontoar nos pes; correndo, o repouso some e a corda so arrasta.
const REST_PULL := 7.0
const REST_SPEED_OFF := 140.0
const REST_CURL := 0.024
const MAX_SPARKS := 28
const MAX_RINGS := 6

## Pontos por corrente: 0 = esquerda, 1 = direita.
var points: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
var prev: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
var pose_weight: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
var seg_len: PackedFloat32Array = PackedFloat32Array([SEGMENT, SEGMENT])
var behind_t: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
var rigid: Array[bool] = [false, false]
## Ultimas poses por corrente (a mais nova primeiro), para o atraso da ponta.
var pose_hist: Array = [[], []]
var _last_rigid: bool = false
## Forca da pose neste quadro: depois do acerto ela solta a corrente aos poucos, que
## segue embalada, passa do ponto e cai frouxa sozinha.
var _pose_strength: float = 1.0
## Onda que corre pela corrente no golpe (px de amplitude).
const WAVE_WINDUP := 10.0
const WAVE_STRIKE := 4.0
const WAVE_SLACK := 12.0
const WAVE_SPEED := 30.0
const RELEASE_HOLD := 0.35
var hands: PackedVector2Array = PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
var initialized: bool = false
var sparks: Array = []
var rings: Array = []
var embers: Array = []
var ignite_flash: float = 0.0
var clock: float = 0.0
var spark_cd: float = 0.0
var ember_cd: float = 0.0


func reset() -> void:
	initialized = false
	sparks.clear()
	rings.clear()
	embers.clear()
	ignite_flash = 0.0
	pose_weight = PackedFloat32Array([0.0, 0.0])
	seg_len = PackedFloat32Array([SEGMENT, SEGMENT])
	behind_t = PackedFloat32Array([0.0, 0.0])
	pose_hist = [[], []]


func is_behind(side: int) -> bool:
	return behind_t[side] > 0.0


func on_move_started(_move: Dictionary) -> void:
	pass


func on_strike(move: Dictionary, at: Vector2, hit: bool) -> void:
	if rings.size() >= MAX_RINGS:
		rings.pop_front()
	rings.append({"pos": at, "life": 0.26, "max": 0.26, "hit": hit, "kind": String(move.get("kind", ""))})


func on_ignite() -> void:
	ignite_flash = 0.6


func _init_rope(ctl: RefCounted) -> void:
	for side in range(2):
		var anchor: Vector2 = hands[side]
		var pts := PackedVector2Array()
		for i in range(POINTS):
			pts.append(anchor + Vector2(float(side * 2 - 1) * 2.0 * i, SEGMENT * i * 0.6))
		points[side] = pts
		prev[side] = pts.duplicate()
	initialized = true


func update(ctl: RefCounted, delta: float) -> void:
	var core: Node = ctl.core
	clock += delta
	ignite_flash = maxf(0.0, ignite_flash - delta)
	hands[0] = Sprites.hand_world(core, ctl, 0)
	hands[1] = Sprites.hand_world(core, ctl, 1)
	if not initialized:
		_init_rope(ctl)
	var floor_y: float = float(core.player_pos.y) + 40.0 + FLOOR_BELOW_FEET
	for side in range(2):
		var pose: PackedVector2Array = _pose_for(ctl, side)
		rigid[side] = _last_rigid
		var target_w: float = _pose_strength if not pose.is_empty() else 0.0
		var rate: float = POSE_IN if target_w > pose_weight[side] else POSE_OUT
		pose_weight[side] = move_toward(pose_weight[side], target_w, rate * delta)
		var hist: Array = pose_hist[side]
		var want: float = SEGMENT
		if pose.is_empty():
			if pose_weight[side] <= 0.0:
				hist.clear()
		else:
			hist.push_front(pose)
			if hist.size() > LAG_FRAMES + 1:
				hist.pop_back()
			want = clampf(_length(pose) / float(POINTS - 1), SEGMENT, MAX_SEGMENT)
		var seg_rate: float = PAYOUT_RATE if want > seg_len[side] else REEL_RATE
		seg_len[side] = move_toward(seg_len[side], want, seg_rate * delta)
		_step_rope(side, delta, floor_y)
		_update_layer(ctl, side, delta)
		var rest_k: float = REST_PULL * (1.0 - clampf(float(ctl.measured_speed) / REST_SPEED_OFF, 0.0, 1.0)) * (1.0 - pose_weight[side])
		if rest_k > 0.01:
			_settle_rest(side, floor_y, 1.0 - exp(-rest_k * delta))
	_update_particles(ctl, delta, floor_y)


func _step_rope(side: int, delta: float, floor_y: float) -> void:
	var pts: PackedVector2Array = points[side]
	var old: PackedVector2Array = prev[side]
	var dt: float = clampf(delta, 0.0, 1.0 / 30.0)
	var anchor: Vector2 = hands[side]
	var seg: float = seg_len[side]
	var w: float = pose_weight[side]
	var hist: Array = pose_hist[side]
	# Teleporte, corte de cena ou quadro longo: recoloca a corda inteira.
	if pts[0].distance_to(anchor) > 260.0:
		for i in range(POINTS):
			pts[i] = anchor + Vector2(0.0, minf(SEGMENT * i, maxf(0.0, floor_y - anchor.y)))
			old[i] = pts[i]
	# No golpe a corrente voa: menos gravidade, sem chao e com freio para a mola assentar.
	var floor_on: bool = w < 0.3
	var gravity_step: float = GRAVITY * (1.0 - 0.85 * w) * dt * dt
	var damp: float = AIR_DAMP * (1.0 - DRIVE_DAMP * w)
	for i in range(1, POINTS):
		var p: Vector2 = pts[i]
		var v: Vector2 = (p - old[i]) * damp
		if floor_on and p.y >= floor_y - 0.5:
			v.x *= FLOOR_FRICTION
			v.y = minf(v.y, 0.0)
		old[i] = p
		pts[i] = p + v + Vector2(0.0, gravity_step)
	# Mola da pose: mexe so a posicao (nao a anterior), entao o puxao vira velocidade e a
	# corrente segue embalada depois que a pose passa.
	if w > 0.001 and not hist.is_empty():
		var eased: float = w * w * (3.0 - 2.0 * w)
		for i in range(1, POINTS):
			var u: float = float(i) / float(POINTS - 1)
			var k: float
			var target: PackedVector2Array
			if rigid[side]:
				k = DRIVE_RIGID
				target = hist[0]
			else:
				k = lerpf(DRIVE_ROOT, DRIVE_TIP, u)
				target = hist[mini(hist.size() - 1, roundi(u * float(LAG_FRAMES)))]
			pts[i] = pts[i] + (target[i] - pts[i]) * (k * eased)
	pts[0] = anchor
	old[0] = anchor
	for _iter in range(ITERATIONS):
		pts[0] = anchor
		for i in range(1, POINTS):
			var a: Vector2 = pts[i - 1]
			var b: Vector2 = pts[i]
			var d: Vector2 = b - a
			var dist: float = d.length()
			if dist > 0.0001:
				var diff: float = (dist - seg) / dist
				if i == 1:
					pts[i] = b - d * diff
				else:
					pts[i - 1] = a + d * diff * 0.5
					pts[i] = b - d * diff * 0.5
		if floor_on:
			for i in range(1, POINTS):
				if pts[i].y > floor_y:
					pts[i] = Vector2(pts[i].x, floor_y)
	pts[0] = anchor
	points[side] = pts
	prev[side] = old


## Correndo (menos para cima, quando a corrente vem para a camera), a corrente que
## arrasta passa atras do corpo. No golpe ela sempre volta para a frente.
func _update_layer(ctl: RefCounted, side: int, delta: float) -> void:
	var move_input: Vector2 = ctl.core._read_move()
	var trailing: bool = move_input.length() > 0.1 and move_input.y > -0.35 and float(ctl.measured_speed) > 40.0
	if pose_weight[side] >= 0.35:
		behind_t[side] = 0.0
	elif trailing:
		behind_t[side] = BEHIND_HOLD
	else:
		behind_t[side] = maxf(0.0, behind_t[side] - delta)


static func _length(line: PackedVector2Array) -> float:
	var total: float = 0.0
	for i in range(1, line.size()):
		total += line[i].distance_to(line[i - 1])
	return total


## Puxa a corda de leve para o repouso: cai da mao ate o chao e o resto deita para fora,
## curvando para tras (para cima na tela, achatado como o chao visto de cima).
func _settle_rest(side: int, floor_y: float, amount: float) -> void:
	var pts: PackedVector2Array = points[side]
	var hand: Vector2 = hands[side]
	var sgn: float = -1.0 if side == 0 else 1.0
	# Lado da tela: a mao que esta mais para fora puxa a corda para o seu lado.
	var other: Vector2 = hands[1 - side]
	if absf(hand.x - other.x) > 4.0:
		sgn = signf(hand.x - other.x)
	var cursor: Vector2 = hand
	var curl: float = 0.0
	for i in range(1, POINTS):
		if cursor.y < floor_y - 0.5:
			cursor = Vector2(cursor.x + sgn * 1.5, minf(floor_y, cursor.y + SEGMENT))
		else:
			curl += REST_CURL * SEGMENT
			cursor += Vector2(sgn * cos(curl), -0.45 * sin(curl)).normalized() * SEGMENT
		pts[i] = pts[i].lerp(cursor, amount)
	points[side] = pts


# --- poses procedurais ---------------------------------------------------------------

func _pose_for(ctl: RefCounted, side: int) -> PackedVector2Array:
	var core: Node = ctl.core
	var hand: Vector2 = hands[side]
	var sgn: float = -1.0 if side == 0 else 1.0
	var grapple: RefCounted = ctl.grapple
	_last_rigid = false
	_pose_strength = 1.0
	if grapple.absorbing():
		var ang: float = clock * 10.5 + (0.0 if side == 0 else PI)
		return _arc_pose(hand, Vector2(core.player_pos), ang, 175.0, sgn * 0.5)
	if side == 0 and String(grapple.phase) != "":
		_last_rigid = true
		return _line_pose(hand, grapple.tip(), 0.06)
	var move: Dictionary = ctl.move
	if move.is_empty():
		return PackedVector2Array()
	var kind: String = String(move["kind"])
	var hand_side: int = int(move["hand"])
	if hand_side != 0 and hand_side != int(sgn):
		return PackedVector2Array()
	var spec: Dictionary = ctl.MOVES[kind]
	var t: float = float(move["t"]) + POSE_LEAD
	var strike: float = maxf(0.001, float(spec["strike"]))
	var total: float = float(spec["total"])
	var dir: Vector2 = Vector2(move["dir"])
	var perp: Vector2 = dir.orthogonal()
	var reach: float = float(ctl.REACH)
	var p_in: float = clampf(t / strike, 0.0, 1.0)
	var p_out: float = clampf((t - strike) / maxf(0.001, total - strike), 0.0, 1.0)
	match kind:
		"whip_l", "whip_r", "parry_r":
			# Recua por cima do ombro, estica reto no acerto e recolhe ondulando.
			var back: Vector2 = hand - dir * 46.0 + perp * sgn * 34.0 + Vector2(0, -36.0)
			var hit_tip: Vector2 = hand + dir * reach * (0.86 if kind != "parry_r" else 1.0)
			var tip: Vector2
			var bend: float
			var wave: float
			if t < strike:
				var e: float = p_in * p_in
				tip = back.lerp(hit_tip, e)
				bend = lerpf(0.55, 0.06, e) * sgn
				wave = lerpf(WAVE_WINDUP, WAVE_STRIKE, e)
			else:
				tip = hit_tip.lerp(hand + dir * 70.0, p_out * p_out)
				bend = sin(p_out * PI * 2.0) * 0.18 * sgn
				wave = lerpf(WAVE_STRIKE, WAVE_SLACK, p_out)
				_pose_strength = _release(p_out)
			return _whip_pose(hand, tip, bend, wave, t * WAVE_SPEED * sgn)
		"arc_snap":
			# Abre em leque e volta fechando com tudo no alvo.
			var open_ang: float = 1.75 * sgn
			var ang: float
			var radius: float
			if t < strike:
				var e2: float = sin(p_in * PI * 0.5)
				ang = dir.angle() + lerpf(open_ang * 0.35, open_ang, e2)
				radius = lerpf(90.0, reach * 0.7, e2)
				if p_in > 0.72:
					var snap: float = (p_in - 0.72) / 0.28
					ang = lerp_angle(ang, dir.angle() + sgn * 0.08, snap * snap)
					radius = lerpf(radius, reach * 0.95, snap)
			else:
				ang = dir.angle() + sgn * 0.08
				radius = lerpf(reach * 0.95, 80.0, p_out)
				_pose_strength = _release(p_out)
			var arc_wave: float = lerpf(WAVE_WINDUP, WAVE_STRIKE, p_in) if t < strike else lerpf(WAVE_STRIKE, WAVE_SLACK, p_out)
			return _whip_pose(hand, hand + Vector2.from_angle(ang) * radius, -sgn * 0.25 * (1.0 - p_in), arc_wave, t * WAVE_SPEED * sgn)
		"spin":
			var spin_ang: float = dir.angle() + (0.0 if side == 1 else PI) + TAU * _ease_in_out(p_in) + p_out * 1.2
			var spin_r: float = lerpf(120.0, float(ctl.SPIN_RADIUS) * 0.9, minf(1.0, p_in * 2.0)) * (1.0 - p_out * 0.6)
			return _arc_pose(hand, Vector2(core.player_pos), spin_ang, spin_r, sgn * 0.35)
		"parry_l":
			# Esquerda com forca: sobe alto e desce pesado no alvo.
			var slam: Vector2 = Vector2(core.player_pos) + dir * 170.0
			var up: Vector2 = hand + Vector2(0.0, -120.0) - dir * 20.0
			var tip2: Vector2 = up.lerp(slam, clampf(t / 0.12, 0.0, 1.0))
			var slam_wave: float = WAVE_WINDUP * clampf(1.0 - t / 0.12, 0.2, 1.0)
			if t > 0.24:
				var back_k: float = clampf((t - 0.24) / 0.26, 0.0, 1.0)
				tip2 = slam.lerp(hand + dir * 60.0, back_k)
				slam_wave = lerpf(WAVE_STRIKE, WAVE_SLACK, back_k)
				_pose_strength = _release(back_k)
			return _whip_pose(hand, tip2, -0.3 * clampf(1.0 - t / 0.12, 0.0, 1.0), slam_wave, t * WAVE_SPEED)
		"parry_both":
			var push: float = sin(clampf(t / 0.22, 0.0, 1.0) * PI * 0.5)
			var tip3: Vector2 = hand + dir * lerpf(30.0, 230.0, push) + perp * sgn * 22.0
			if t > 0.3:
				tip3 = tip3.lerp(hand + dir * 60.0, clampf((t - 0.3) / 0.2, 0.0, 1.0))
			return _line_pose(hand, tip3, 0.02)
	return PackedVector2Array()


## Segura a corrente esticada logo depois do acerto (a ponta chega ao alcance do golpe)
## e depois solta aos poucos para ela cair frouxa com o proprio embalo.
static func _release(p_out: float) -> float:
	return lerpf(1.0, 0.2, sqrt(clampf((p_out - RELEASE_HOLD) / (1.0 - RELEASE_HOLD), 0.0, 1.0)))


static func _ease_in_out(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


static func _line_pose(hand: Vector2, tip: Vector2, sag: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var length: float = hand.distance_to(tip)
	for i in range(POINTS):
		var u: float = float(i) / float(POINTS - 1)
		out.append(hand.lerp(tip, u) + Vector2(0.0, sin(u * PI) * length * sag))
	return out


## Curva de chicote: Bezier quadratica com o controle deslocado para o lado, mais uma
## onda que corre da mao para a ponta (maior na ponta, presa na mao).
static func _whip_pose(hand: Vector2, tip: Vector2, bend: float, wave: float = 0.0, phase: float = 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var mid: Vector2 = hand.lerp(tip, 0.5)
	var span: Vector2 = tip - hand
	var ctrl: Vector2 = mid + span.orthogonal() * bend
	var side_dir: Vector2 = span.orthogonal().normalized()
	for i in range(POINTS):
		var u: float = float(i) / float(POINTS - 1)
		var a: Vector2 = hand.lerp(ctrl, u)
		var b: Vector2 = ctrl.lerp(tip, u)
		out.append(a.lerp(b, u) + side_dir * (wave * u * (1.25 - 0.45 * u) * sin(u * 7.5 - phase)))
	return out


## Corrente esticada girando em volta do corpo (giro 360 / Absorcao).
static func _arc_pose(hand: Vector2, center: Vector2, ang: float, radius: float, lag: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(POINTS):
		var u: float = float(i) / float(POINTS - 1)
		var a: float = ang - lag * u * u
		var orbit: Vector2 = center + Vector2.from_angle(a) * radius * u * Vector2(1.0, 0.72)
		out.append(hand.lerp(orbit, minf(1.0, u * 2.2)))
	return out


# --- particulas da propria corrente --------------------------------------------------

func _update_particles(ctl: RefCounted, delta: float, floor_y: float) -> void:
	for list in [sparks, rings, embers]:
		for item in list:
			item["life"] = float(item["life"]) - delta
	sparks = sparks.filter(func(s: Dictionary) -> bool: return float(s["life"]) > 0.0)
	rings = rings.filter(func(s: Dictionary) -> bool: return float(s["life"]) > 0.0)
	embers = embers.filter(func(s: Dictionary) -> bool: return float(s["life"]) > 0.0)
	for s in sparks:
		s["pos"] = Vector2(s["pos"]) + Vector2(s["vel"]) * delta
		s["vel"] = Vector2(s["vel"]) * 0.9 + Vector2(0.0, 380.0 * delta)
	for e in embers:
		e["pos"] = Vector2(e["pos"]) + Vector2(e["vel"]) * delta
	var core: Node = ctl.core
	if core._memory_saver_active():
		return
	# Arrasto: elos no chao soltam faisca quando ela corre; mais Impulso, mais faisca.
	var speed: float = float(ctl.measured_speed)
	spark_cd -= delta
	if speed > 60.0 and spark_cd <= 0.0 and sparks.size() < MAX_SPARKS:
		var ratio: float = float(ctl.impulso_ratio())
		spark_cd = lerpf(0.16, 0.035, ratio)
		for side in range(2):
			var tail: Vector2 = points[side][POINTS - 1]
			if tail.y >= floor_y - 1.5:
				var back: Vector2 = -Vector2(core.last_facing).normalized() * randf_range(40.0, 120.0)
				sparks.append({"pos": tail, "vel": back + Vector2(randf_range(-30.0, 30.0), randf_range(-140.0, -60.0)), "life": 0.28, "max": 0.28, "gold": ratio >= 0.34})
	# Brasa: ult pronta solta uma brasa de vez em quando; ativa, o tempo todo.
	ember_cd -= delta
	var ult_state: int = int(ctl.ult_state())
	if ult_state >= 1 and ember_cd <= 0.0 and embers.size() < 24:
		ember_cd = 0.05 if ult_state == 2 else 0.42
		var side_i: int = randi() % 2
		var link: Vector2 = points[side_i][randi() % POINTS]
		embers.append({"pos": link, "vel": Vector2(randf_range(-14.0, 14.0), randf_range(-70.0, -36.0)), "life": 0.7, "max": 0.7})
