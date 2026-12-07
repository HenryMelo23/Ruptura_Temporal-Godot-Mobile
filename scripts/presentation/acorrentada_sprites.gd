class_name RTAcorrentadaSprites
extends RefCounted

## Quadros da Acorrentada (pedido: .agents/codex_requests/acorrentada_frames.md).
## Mesmo padrao da Geovana v2: canvas 256x256, pes em y=246, 170 px de pe.
## Pasta: assets/sprites/player/acorrentada/<anim>_NN.png + hands.json com a posicao
## exata das duas maos em cada quadro (a ponta da corrente nasce ali).
## Enquanto a pasta nao existe, texture() devolve null e o core desenha a Geovana base
## com um tom gasto (placeholder); as maos usam posicoes aproximadas.

const ROOT := "res://assets/sprites/player/acorrentada/"
const HANDS_PATH := ROOT + "hands.json"
const CANVAS := 256.0
const STAND_H := 170.0
const FEET_Y := 246.0
const PLAYER_H := 80.0
const SCALE := PLAYER_H / STAND_H
const DRAW_HEIGHT := CANVAS * SCALE
const FEET_OFFSET := Vector2(0.0, (CANVAS - FEET_Y) * SCALE)
## Animacao -> [quadros, ms por quadro (0 = segue o progresso do golpe), loop].
const ANIMS: Dictionary = {
	"idle": [4, 190, true],
	"run_right": [6, 90, true],
	"run_down": [6, 90, true],
	"run_up": [6, 90, true],
	"whip_l": [5, 0, false],
	"whip_r": [5, 0, false],
	"arc_snap": [6, 0, false],
	"hop": [6, 0, false], # pulo do TP (RTAcorrentadaJump), pelo progresso do pulo
	"spin": [8, 0, false],
	"grapple_throw": [4, 70, false],
	"grapple_zip": [3, 80, true],
	"absorb": [8, 60, true],
	"ignite": [6, 85, false],
	"parry_stance": [2, 80, true],
	"parry_l": [5, 0, false],
	"parry_both": [5, 0, false],
	"parry_r": [5, 0, false],
	"stunned": [4, 120, true],
	"damage": [3, 70, false],
	"fall": [4, 0, false],
	"land": [4, 0, false],
}
## Animacoes desenhadas olhando para a direita (a esquerda e o espelho).
const SIDE_ANIMS: Array[String] = ["run_right", "whip_l", "whip_r", "arc_snap", "hop", "spin", "grapple_throw", "grapple_zip", "parry_l", "parry_both", "parry_r", "ignite", "parry_stance"]
const PLACEHOLDER_TINT := Color(0.84, 0.78, 0.7)

static var _frames: Dictionary = {}
static var _hands: Dictionary = {}
static var _own_ids: Dictionary = {}
static var _loaded: bool = false


static func available() -> bool:
	return ResourceLoader.exists(ROOT + "idle_01.png")


static func warm() -> void:
	if _loaded:
		return
	_loaded = true
	if not available():
		return
	for anim in ANIMS.keys():
		var list: Array = []
		for i in range(1, int(ANIMS[anim][0]) + 1):
			var path := "%s%s_%02d.png" % [ROOT, anim, i]
			if not ResourceLoader.exists(path):
				break
			var tex: Texture2D = load(path)
			if tex == null:
				break
			_own_ids[tex.get_instance_id()] = true
			list.append(tex)
		if not list.is_empty():
			_frames[anim] = list
	if FileAccess.file_exists(HANDS_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(HANDS_PATH))
		if parsed is Dictionary:
			_hands = parsed


static func is_own(tex: Texture2D) -> bool:
	return tex != null and _own_ids.has(tex.get_instance_id())


static func placeholder_active() -> bool:
	warm()
	return _frames.is_empty()


## Animacao e quadro atuais: {"anim": String, "frame": int, "flip": bool}.
static func current(game: Node, ctl: RefCounted) -> Dictionary:
	var move_input: Vector2 = game._read_move()
	var facing: Vector2 = Vector2(game.player_attack_visual_dir) if not ctl.move.is_empty() else Vector2(game.last_facing)
	var flip: bool = facing.x < -0.05
	var now_ms: int = int(float(game.time_alive) * 1000.0)
	var anim: String = "idle"
	var progress: float = -1.0
	var grapple: RefCounted = ctl.grapple
	if bool(ctl.jump.active):
		anim = "hop"
		progress = clampf(float(ctl.jump.progress()), 0.0, 0.999)
		flip = Vector2(ctl.jump.dir).x < -0.05
	elif float(game.player_stun_timer) > 0.0:
		anim = "stunned"
	elif not ctl.move.is_empty():
		anim = String(ctl.move["kind"])
		var spec: Dictionary = ctl.MOVES[anim]
		progress = clampf(float(ctl.move["t"]) / maxf(0.001, float(spec["total"])), 0.0, 0.999)
		flip = Vector2(ctl.move["dir"]).x < -0.05
	elif grapple.absorbing():
		anim = "absorb"
	elif String(grapple.phase) == "zip":
		anim = "grapple_zip"
		flip = (grapple.anchor - Vector2(game.player_pos)).x < 0.0
	elif String(grapple.phase) in ["out", "retract", "pull"]:
		anim = "grapple_throw"
		flip = Vector2(grapple.dir).x < -0.05
	elif ctl.ult_active() and float(ctl.ult_timer) > float(ctl.ULT_DURATION) - 0.5:
		anim = "ignite"
		progress = clampf((float(ctl.ULT_DURATION) - float(ctl.ult_timer)) / 0.5, 0.0, 0.999)
	elif float(ctl.parry.press_t) >= 0.0:
		anim = "parry_stance"
	elif move_input.length() > 0.1:
		if absf(move_input.x) >= absf(move_input.y) * 0.8:
			anim = "run_right"
			flip = move_input.x < 0.0
		else:
			anim = "run_down" if move_input.y > 0.0 else "run_up"
			flip = false
	var spec_a: Array = ANIMS.get(anim, ANIMS["idle"])
	var count: int = int(spec_a[0])
	var frame: int
	if progress >= 0.0:
		frame = int(progress * float(count))
	else:
		frame = (now_ms / maxi(1, int(spec_a[1]))) % count if bool(spec_a[2]) else mini(count - 1, now_ms / maxi(1, int(spec_a[1])))
	if not SIDE_ANIMS.has(anim):
		flip = false
	return {"anim": anim, "frame": clampi(frame, 0, count - 1), "flip": flip}


static func texture(game: Node, ctl: RefCounted) -> Texture2D:
	warm()
	if _frames.is_empty():
		return null
	var cur: Dictionary = current(game, ctl)
	var list: Array = _frames.get(String(cur["anim"]), _frames.get("idle", []))
	if list.is_empty():
		return null
	return list[clampi(int(cur["frame"]), 0, list.size() - 1)]


## Quadro dedicado da entrada da partida. A arte ja contem a pose e o impacto;
## o presentation move o canvas inteiro no eixo Y sem alterar a escala.
static func start_down_texture(falling: bool, progress: float) -> Texture2D:
	warm()
	var anim := "fall" if falling else "land"
	var list: Array = _frames.get(anim, [])
	if list.is_empty():
		return null
	var p := clampf(progress, 0.0, 0.999)
	var frame := 0
	if falling:
		frame = 3 if p >= 0.90 else (2 if p >= 0.72 else int(floor(p / 0.12)) % 2)
	else:
		frame = int(floor(p * float(list.size())))
	return list[clampi(frame, 0, list.size() - 1)]


## -1 = segue a regra comum; 0/1 = forca sem/com espelho.
static func flip_override(game: Node) -> int:
	if String(game.active_character_key) == String(game.CHARACTER_HENRY):
		return -1
	var ctl: RefCounted = game._acorrentada()
	warm()
	if _frames.is_empty():
		# Placeholder: no giro 360 o sprite base vira a cada quarto de volta.
		if not ctl.move.is_empty() and String(ctl.move["kind"]) == "spin":
			return int(float(ctl.move["t"]) / 0.075) % 2
		return -1
	return 1 if bool(current(game, ctl)["flip"]) else 0


## Posicao da mao no mundo. side: 0 = corrente esquerda (Agarrao), 1 = direita (Parry).
static func hand_world(game: Node, ctl: RefCounted, side: int) -> Vector2:
	var base: Vector2 = Vector2(game.player_pos) + Vector2(0.0, -float(ctl.hop_height()))
	warm()
	if not _frames.is_empty():
		var cur: Dictionary = current(game, ctl)
		var per_anim: Variant = _hands.get(String(cur["anim"]), null)
		if per_anim is Array and int(cur["frame"]) < (per_anim as Array).size():
			var row: Variant = per_anim[int(cur["frame"])]
			if row is Array and (row as Array).size() >= 4:
				var cx: float = float(row[side * 2])
				var cy: float = float(row[side * 2 + 1])
				var local := Vector2((cx - CANVAS * 0.5) * SCALE, (cy - FEET_Y) * SCALE + 40.0)
				if bool(cur["flip"]):
					local.x = -local.x
				return base + local
	return base + _placeholder_hand(game, ctl, side)


## Maos aproximadas sobre a Geovana base: punhos na frente do peito, balancando ao
## correr e indo para frente na mao que bate.
static func _placeholder_hand(game: Node, ctl: RefCounted, side: int) -> Vector2:
	var sgn: float = -1.0 if side == 0 else 1.0
	var move_input: Vector2 = game._read_move()
	var local := Vector2(15.0 * sgn, 2.0)
	if move_input.length() > 0.1:
		var swing: float = sin(float(game.time_alive) * 13.0) * 5.0 * sgn
		local += Vector2(swing * 0.6, swing)
		if move_input.y < -0.3:
			local.x = 18.0 * sgn
	if not ctl.move.is_empty():
		var hand_used: int = int(ctl.move["hand"])
		if hand_used == 0 or hand_used == int(sgn):
			local += Vector2(ctl.move["dir"]) * 14.0
	return local
