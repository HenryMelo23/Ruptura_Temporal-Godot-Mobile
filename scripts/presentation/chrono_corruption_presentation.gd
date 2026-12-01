extends RefCounted
## Desenho da Corrupcao Cronologica (so apresentacao; a regra mora em
## scripts/systems/enemies/chrono_corruption_*.gd). Verde-neon = DNA da D37
## reescrito; ciano = falha temporal piscando por cima.
## - tint/aura: inimigo corrompido (EntitiesPresentation).
## - draw_world: perigos no chao e avisos (antes dos inimigos).
## - draw_screen: aviso de ativacao, cegueira do incenso e estados da jogadora.

const COLOR := Color(0.62, 1.0, 0.34)
const GLITCH := Color(0.3, 0.95, 1.0)
const DARK := Color(0.05, 0.09, 0.04)
## Quadros feitos a parte (Codex, 30/11): assets/sprites/chrono_corruption/
## <efeito>_<n>.png + manifest.json. Efeito sem quadros cai no desenho em codigo.
const ART_ROOT := "res://assets/sprites/chrono_corruption/"

static var _art: Dictionary = {}
static var _art_loaded := false


## Quadros e fps do efeito ({} quando nao ha arte).
static func art(name: String) -> Dictionary:
	if not _art_loaded:
		_art_loaded = true
		var path := ART_ROOT + "manifest.json"
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if parsed is Dictionary:
			for key in Dictionary(parsed).keys():
				var entry: Dictionary = parsed[key]
				var frames: Array[Texture2D] = []
				for i in range(int(entry.get("frames", 0))):
					var file := ART_ROOT + "%s_%d.png" % [key, i]
					var tex: Texture2D = load(file) if ResourceLoader.exists(file) else null
					if tex != null:
						frames.append(tex)
				if not frames.is_empty():
					_art[String(key)] = {"frames": frames, "fps": float(entry.get("fps", 10.0)), "loop": bool(entry.get("loop", true))}
	return _art.get(name, {})


## Quadro em loop (t em segundos) ou pelo progresso k (0..1) de um efeito unico.
static func frame(name: String, t: float, k: float = -1.0) -> Texture2D:
	var a: Dictionary = art(name)
	if a.is_empty():
		return null
	var frames: Array = a["frames"]
	var i: int = int(t * float(a["fps"])) % frames.size() if k < 0.0 else mini(frames.size() - 1, int(clampf(k, 0.0, 1.0) * float(frames.size())))
	return frames[i]


## Desenha o quadro com a largura pedida; anchor = ponto do quadro (0..1) que
## cai em pos.
static func _blit(game: Node2D, tex: Texture2D, pos: Vector2, width: float, anchor: Vector2, alpha: float = 1.0) -> void:
	var size := Vector2(width, width * tex.get_height() / maxf(1.0, float(tex.get_width())))
	game.draw_texture_rect(tex, Rect2(pos - size * anchor, size), false, Color(1, 1, 1, alpha))


static func _ctl(game: Node2D):
	return game.enemy_manager.chrono


## Cor do sprite corrompido: puxa para o verde da D37 e pisca ciano.
static func tint(modulate: Color, t: float, uid: int) -> Color:
	var pulse: float = 0.5 + 0.5 * sin(t * 5.0 + float(uid % 13))
	var glitch: bool = fposmod(t * 2.3 + float(uid % 17) * 0.37, 1.0) < 0.05
	var target: Color = GLITCH if glitch else COLOR
	return modulate.lerp(Color(target.r, target.g, target.b, modulate.a), 0.34 + 0.2 * pulse)


## Aura no chao, por baixo do sprite: anel de DNA com falhas ciano.
static func draw_aura(game: Node2D, enemy: Dictionary, pos: Vector2, visual_size: Vector2, t: float, uid: int) -> void:
	var r: float = clampf(visual_size.x * 0.42, 22.0, 120.0)
	var foot: Vector2 = pos + Vector2(0.0, visual_size.y * 0.32)
	var pulse: float = 0.5 + 0.5 * sin(t * 4.0 + float(uid % 11))
	var tex: Texture2D = frame("aura", t + float(uid % 13) * 0.11)
	if tex != null:
		# O anel do quadro fica a ~66% da altura; as fitas de DNA sobem atras do corpo.
		_blit(game, tex, foot, r * 3.0, Vector2(0.5, 0.62), 0.82 + 0.18 * pulse)
		return
	game.draw_set_transform(foot, 0.0, Vector2(1.0, 0.4))
	game.draw_circle(Vector2.ZERO, r * (0.9 + 0.1 * pulse), Color(COLOR.r, COLOR.g, COLOR.b, 0.2 + 0.08 * pulse))
	game.draw_arc(Vector2.ZERO, r, t * 1.6, t * 1.6 + PI * 1.4, 24, Color(COLOR, 0.9), 3.5, true)
	game.draw_arc(Vector2.ZERO, r * 1.12, -t * 2.4, -t * 2.4 + PI * 0.5, 10, Color(GLITCH, 0.6 + 0.3 * pulse), 2.0, true)
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Fitas de DNA subindo.
	for i in range(2):
		var k: float = fposmod(t * 0.7 + float(i) * 0.5 + float(uid % 7) * 0.13, 1.0)
		var x: float = sin(k * TAU * 1.5 + float(i) * PI) * r * 0.5
		var p: Vector2 = foot + Vector2(x, -k * visual_size.y * 0.8)
		game.draw_circle(p, 2.6, Color(COLOR if i == 0 else GLITCH, 0.8 * (1.0 - k)))


# ================================================================ mundo
static func draw_world(game: Node2D, camera: Vector2) -> void:
	var c = _ctl(game)
	if c == null or not c.active:
		return
	var t: float = float(game.time_alive)
	for h in c.hazards:
		_draw_hazard(game, h, camera, t)
	for entry in c.tracked:
		_draw_tracked(game, entry, camera, t)
	for e in game.enemies:
		if e.has("chrono"):
			_draw_enemy_tell(game, e, camera, t)
	if int(game.current_phase) == 4:
		for hz in game.phase4_enemy_hazards:
			if bool(hz.get("chrono_big", false)) and String(hz.get("kind", "")) == "hostile_prism":
				_draw_big_prism(game, Vector2(hz["pos"]) - camera, t, float(hz.get("phase", 0.0)))


static func _draw_hazard(game: Node2D, h: Dictionary, camera: Vector2, t: float) -> void:
	var life: float = maxf(0.0, float(h.get("life", 0.0)))
	var maxl: float = maxf(0.01, float(h.get("max", 1.0)))
	var fade: float = clampf(life / minf(0.5, maxl), 0.0, 1.0)
	var age: float = float(h.get("age", 0.0))
	match String(h["kind"]):
		"dust":
			var p: Vector2 = Vector2(h["pos"]) - camera
			var k: float = clampf(age / maxl, 0.0, 1.0)
			var dust_tex: Texture2D = frame("dust", t, k)
			if dust_tex != null:
				_blit(game, dust_tex, p, 150.0, Vector2(0.5, 0.75))
				return
			for i in range(6):
				var a: float = float(i) * TAU / 6.0 + float(h.get("seed", 0.0))
				game.draw_circle(p + Vector2.from_angle(a) * (16.0 + 46.0 * k), 13.0 + 10.0 * k, Color(0.62, 0.55, 0.42, 0.42 * (1.0 - k)))
			game.draw_circle(p, 22.0 + 30.0 * k, Color(COLOR, 0.12 * (1.0 - k)))
		"slide_zone":
			var p: Vector2 = Vector2(h["pos"]) - camera
			var r: float = float(h["r"])
			var slide_tex: Texture2D = frame("slide_zone", t + float(h.get("seed", 0.0)))
			if slide_tex != null:
				_blit(game, slide_tex, p, r * 2.3, Vector2(0.5, 0.5), 0.92 * fade)
				return
			game.draw_set_transform(p, 0.0, Vector2(1.0, 0.62))
			game.draw_circle(Vector2.ZERO, r, Color(0.46, 0.9, 1.0, 0.2 * fade))
			game.draw_circle(Vector2.ZERO, r * 0.62, Color(0.8, 1.0, 1.0, 0.14 * fade))
			game.draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(0.7, 1.0, 1.0, 0.8 * fade), 2.5, true)
			game.draw_arc(Vector2.ZERO, r * 0.88, t * 0.8, t * 0.8 + PI * 0.7, 16, Color(COLOR, 0.7 * fade), 2.0, true)
			game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			for i in range(4):
				var a: float = float(h.get("seed", 0.0)) + float(i) * 1.6
				var q: Vector2 = p + Vector2(cos(a) * r * 0.5, sin(a) * r * 0.3)
				game.draw_line(q, q + Vector2(cos(a + 0.4), sin(a + 0.4) * 0.6) * 18.0, Color(1.0, 1.0, 1.0, 0.55 * fade), 2.0)
		"fire_patch":
			var p: Vector2 = Vector2(h["pos"]) - camera
			var r: float = float(h["r"])
			var fire_tex: Texture2D = frame("fire_patch", t + float(h.get("seed", 0.0)))
			if fire_tex != null:
				_blit(game, fire_tex, p, r * 2.4, Vector2(0.5, 0.72), fade)
				return
			var flick: float = 0.5 + 0.5 * sin(t * 13.0 + float(h.get("seed", 0.0)))
			game.draw_set_transform(p, 0.0, Vector2(1.0, 0.7))
			game.draw_circle(Vector2.ZERO, r, Color(1.0, 0.36, 0.06, 0.26 * fade))
			game.draw_circle(Vector2.ZERO, r * (0.62 + 0.08 * flick), Color(1.0, 0.66, 0.12, 0.3 * fade))
			game.draw_arc(Vector2.ZERO, r, 0.0, TAU, 36, Color(COLOR, 0.55 * fade), 2.0, true)
			game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			for i in range(3):
				var a: float = float(h.get("seed", 0.0)) + float(i) * 2.1
				var base: Vector2 = p + Vector2(cos(a) * r * 0.45, sin(a) * r * 0.3)
				var tip: Vector2 = base + Vector2(sin(t * 7.0 + a) * 4.0, -16.0 - 12.0 * flick)
				game.draw_colored_polygon(PackedVector2Array([base + Vector2(-7, 0), tip, base + Vector2(7, 0)]), Color(1.0, 0.78, 0.22, 0.7 * fade))
		"laser":
			var a: Vector2 = Vector2(h["from"]) - camera
			var b: Vector2 = a + Vector2(h["dir"]) * float(h["len"])
			var width: float = float(h["width"])
			if not bool(h["fired"]):
				var k: float = clampf(age / float(h["warn"]), 0.0, 1.0)
				var blink: float = 0.4 + 0.6 * float(int(t * 18.0) % 2)
				game.draw_line(a, b, Color(0.7, 1.0, 1.0, 0.25 + 0.4 * k * blink), 2.0 + 4.0 * k)
				var charge_tex: Texture2D = frame("laser_charge", t, k)
				if charge_tex != null:
					_blit(game, charge_tex, a, 70.0 + 50.0 * k, Vector2(0.5, 0.5))
				else:
					game.draw_circle(a, 10.0 + 14.0 * k, Color(GLITCH, 0.35 + 0.4 * k))
			else:
				var k2: float = clampf(life / 0.4, 0.0, 1.0)
				var beam_tex: Texture2D = frame("laser_beam", t)
				if beam_tex != null:
					_draw_beam(game, beam_tex, a, Vector2(h["dir"]), float(h["len"]), width * 1.8 * k2)
					return
				game.draw_line(a, b, Color(0.4, 0.95, 1.0, 0.45 * k2), width * 1.6 * k2)
				game.draw_line(a, b, Color(0.92, 1.0, 1.0, 0.95 * k2), width * 0.55 * k2)
				game.draw_line(a, b, Color(COLOR, 0.6 * k2), 3.0)
		"heal_bolt", "eel_bolt":
			var p: Vector2 = Vector2(h["pos"]) - camera
			var col: Color = Color(0.42, 1.0, 0.5) if String(h["kind"]) == "heal_bolt" else Color(0.5, 1.0, 0.86)
			var tr: Vector2 = Vector2(h.get("trail", h["pos"])) - camera
			game.draw_line(tr, p, Color(col, 0.5), 5.0)
			game.draw_circle(p, 9.0, Color(col, 0.35))
			game.draw_circle(p, 5.0, Color(1.0, 1.0, 1.0, 0.9))
			game.draw_arc(p, 12.0, t * 6.0, t * 6.0 + PI, 10, Color(col, 0.85), 2.0, true)
		"whip":
			var a: Vector2 = Vector2(h["a"]) - camera
			var b: Vector2 = Vector2(h["b"]) - camera
			if not bool(h["done"]):
				var k: float = clampf(age / float(h["warn"]), 0.0, 1.0)
				game.draw_circle(b, 52.0, Color(0.95, 0.3, 0.2, 0.08 + 0.12 * k))
				game.draw_arc(b, 52.0 * (1.0 - k) + 10.0, 0.0, TAU, 28, Color(1.0, 0.42, 0.24, 0.85), 2.5, true)
				game.draw_arc(b, 52.0, 0.0, TAU, 28, Color(1.0, 0.5, 0.3, 0.45), 1.5, true)
				var steps: int = 10
				for i in range(steps):
					if i % 2 == 0:
						game.draw_line(a.lerp(b, float(i) / steps), a.lerp(b, float(i + 1) / steps), Color(0.82, 1.0, 0.34, 0.3 + 0.4 * k), 2.0)
			else:
				var k2: float = clampf(life / 0.32, 0.0, 1.0)
				var pts := PackedVector2Array()
				var n: Vector2 = (b - a).orthogonal().normalized()
				for i in range(13):
					var f: float = float(i) / 12.0
					pts.append(a.lerp(b, f) + n * sin(f * PI * 3.0 + t * 20.0) * 16.0 * (1.0 - f) * k2)
				game.draw_polyline(pts, Color(0.86, 1.0, 0.38, 0.95 * k2), 5.0 * k2 + 1.0, true)
				game.draw_circle(b, 30.0 * k2, Color(1.0, 0.86, 0.4, 0.4 * k2))
		"relic_wave":
			var p: Vector2 = Vector2(h["pos"]) - camera
			var r: float = float(h["r"])
			game.draw_arc(p, r, 0.0, TAU, 56, Color(0.9, 1.0, 0.46, 0.85 * fade), 6.0, true)
			game.draw_arc(p, maxf(1.0, r - 16.0), 0.0, TAU, 56, Color(COLOR, 0.35 * fade), 10.0, true)
		"echo3":
			var p: Vector2 = Vector2(h["pos"]) - camera
			var r: float = float(h["r"])
			var level: int = int(h["level"])
			var col: Color = Color(1.0, 0.42, 0.86).lerp(Color(1.0, 0.2, 0.3), float(level - 1) * 0.5)
			if not bool(h["done"]):
				var k: float = clampf(age / float(h["warn"]), 0.0, 1.0)
				game.draw_circle(p, r * k, Color(col, 0.1 + 0.1 * k))
				game.draw_arc(p, r, 0.0, TAU, 40, Color(col, 0.75), 2.0 + float(level), true)
				for i in range(level):
					game.draw_arc(p, r + 8.0 + float(i) * 6.0, t * 2.0, t * 2.0 + PI * 0.6, 12, Color(GLITCH, 0.7), 2.0, true)
			else:
				var k2: float = clampf(life / 0.4, 0.0, 1.0)
				game.draw_circle(p, r * (1.2 - 0.2 * k2), Color(col, 0.45 * k2))
				game.draw_circle(p, r * 0.5, Color(1.0, 0.92, 0.96, 0.5 * k2))
		"kami_blast", "land_blast":
			var p: Vector2 = Vector2(h["pos"]) - camera
			var r: float = float(h["r"])
			var k: float = clampf(age / maxl, 0.0, 1.0)
			var col: Color = Color(0.7, 0.96, 1.0) if String(h["kind"]) == "kami_blast" else Color(0.82, 0.64, 0.38)
			game.draw_circle(p, r * (0.4 + 0.6 * k), Color(col, 0.5 * (1.0 - k)))
			game.draw_arc(p, r * (0.6 + 0.5 * k), 0.0, TAU, 40, Color(COLOR, 0.9 * (1.0 - k)), 4.0, true)
		"land_warn":
			var p: Vector2 = Vector2(h["pos"]) - camera
			var r: float = float(h["r"])
			var k: float = clampf(1.0 - life / maxl, 0.0, 1.0)
			game.draw_set_transform(p, 0.0, Vector2(1.0, 0.55))
			game.draw_circle(Vector2.ZERO, r, Color(1.0, 0.32, 0.16, 0.12 + 0.12 * k))
			game.draw_circle(Vector2.ZERO, r * k, Color(1.0, 0.46, 0.2, 0.28))
			game.draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(1.0, 0.5, 0.24, 0.95), 3.0, true)
			game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"incense":
			var p: Vector2 = Vector2(h["pos"]) - camera
			var k: float = clampf(age / maxl, 0.0, 1.0)
			for i in range(7):
				var a: float = float(i) * TAU / 7.0 + t * 0.6
				game.draw_circle(p + Vector2.from_angle(a) * (20.0 + 40.0 * k), 18.0 + 12.0 * k, Color(0.78, 0.86, 0.6, 0.32 * (1.0 - k)))
		"mutate":
			var mut_tex: Texture2D = frame("mutate", t, clampf(age / maxl, 0.0, 1.0))
			if mut_tex != null:
				_blit(game, mut_tex, Vector2(h["pos"]) - camera, 130.0, Vector2(0.5, 0.6))
			else:
				game.draw_arc(Vector2(h["pos"]) - camera, 20.0 + 40.0 * age / maxl, 0.0, TAU, 24, Color(COLOR, 0.8 * fade), 3.0, true)
		"revive":
			var p: Vector2 = Vector2(h["pos"]) - camera
			var k: float = clampf(age / maxl, 0.0, 1.0)
			game.draw_arc(p, 20.0 + 90.0 * k, 0.0, TAU, 40, Color(1.0, 0.6, 0.16, 0.9 * (1.0 - k)), 5.0, true)
			game.draw_arc(p, 14.0 + 60.0 * k, -t * 4.0, -t * 4.0 + PI * 1.3, 24, Color(COLOR, 0.9 * (1.0 - k)), 3.0, true)


## Feixe: o quadro emendado ao longo da linha (sem repetir na vertical).
static func _draw_beam(game: Node2D, tex: Texture2D, a: Vector2, dir: Vector2, length: float, thickness: float) -> void:
	if thickness <= 0.5:
		return
	var seg: float = thickness * tex.get_width() / maxf(1.0, float(tex.get_height()))
	game.draw_set_transform(a, dir.angle(), Vector2.ONE)
	var x := 0.0
	while x < length:
		var w: float = minf(seg, length - x)
		game.draw_texture_rect_region(tex, Rect2(x, -thickness * 0.5, w, thickness), Rect2(0, 0, tex.get_width() * w / seg, tex.get_height()))
		x += seg
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _draw_tracked(game: Node2D, entry: Dictionary, camera: Vector2, t: float) -> void:
	var bullet: Dictionary = entry["b"]
	if float(bullet.get("life", 0.0)) <= 0.0:
		return
	var p: Vector2 = Vector2(bullet["pos"]) - camera
	match String(entry["tag"]):
		"necrose":
			game.draw_circle(p, 13.0, Color(0.6, 0.3, 1.0, 0.3))
			game.draw_arc(p, 15.0, t * 9.0, t * 9.0 + PI, 10, Color(COLOR, 0.9), 2.0, true)
		"slide":
			game.draw_arc(p, 14.0, 0.0, TAU, 14, Color(0.7, 1.0, 1.0, 0.8), 2.0, true)
		"snake":
			var trail: Array = entry.get("trail", [])
			if trail.size() >= 2:
				var pts := PackedVector2Array()
				for q in trail:
					pts.append(Vector2(q) - camera)
				game.draw_polyline(pts, Color(COLOR, 0.55), 4.0, true)
		_:
			game.draw_circle(p, 10.0, Color(COLOR, 0.28))


## Avisos presos ao inimigo (pulo, investida, escudo, armadura).
static func _draw_enemy_tell(game: Node2D, e: Dictionary, camera: Vector2, t: float) -> void:
	var pos: Vector2 = Vector2(e["pos"]) - camera
	match String(e.get("type", "")):
		"kamikaze", "espreitador":
			var state: String = String(e.get("chrono_leap", ""))
			if state == "wind" or state == "air":
				var to: Vector2 = Vector2(e.get("chrono_leap_to", e["pos"])) - camera
				var r: float = 115.0 if String(e["type"]) == "kamikaze" else 46.0
				game.draw_arc(to, r, 0.0, TAU, 36, Color(1.0, 0.36, 0.2, 0.75), 2.5, true)
				game.draw_circle(to, r, Color(1.0, 0.3, 0.2, 0.1))
				if state == "wind":
					game.draw_line(pos, to, Color(1.0, 0.5, 0.3, 0.45), 2.0)
		"guardiao_sucata":
			var state: String = String(e.get("chrono_charge", ""))
			var dir: Vector2 = Vector2(e.get("chrono_charge_dir", e.get("facing_dir", Vector2.LEFT)))
			if state == "wind":
				for i in range(3):
					var tip: Vector2 = pos + dir * (70.0 + float(i) * 34.0)
					game.draw_line(tip - dir.rotated(0.6) * 18.0, tip, Color(1.0, 0.6, 0.26, 0.9), 4.0)
					game.draw_line(tip - dir.rotated(-0.6) * 18.0, tip, Color(1.0, 0.6, 0.26, 0.9), 4.0)
			elif state == "run":
				for i in range(4):
					var off: Vector2 = dir.orthogonal() * (float(i) - 1.5) * 12.0
					game.draw_line(pos - dir * 30.0 + off, pos - dir * (70.0 + float(i % 2) * 20.0) + off, Color(COLOR, 0.6), 3.0)
		"escudeiro_refletor":
			if game._shield_reflector_active(e):
				var sdir: Vector2 = Vector2(e.get("facing_dir", Vector2.LEFT)).normalized()
				var charge: float = clampf(float(e.get("chrono_absorb", 0.0)) / maxf(1.0, float(e.get("max_hp", 1.0)) * 0.45), 0.0, 1.0)
				game.draw_arc(pos + sdir * 30.0, 72.0, sdir.angle() - PI * 0.55, sdir.angle() + PI * 0.55, 32, Color(0.6, 1.0, 1.0, 0.55 + 0.4 * charge), 6.0, true)
				game.draw_arc(pos + sdir * 30.0, 80.0, sdir.angle() - PI * 0.5 * charge, sdir.angle() + PI * 0.5 * charge, 24, Color(COLOR, 0.9), 3.0, true)
		"cristalizador":
			var flash: bool = float(e.get("chrono_armor_flash", 0.0)) > float(game.time_alive)
			for i in range(6):
				var a: float = float(i) * TAU / 6.0 + 0.3
				var c0: Vector2 = pos + Vector2(cos(a) * 46.0, sin(a) * 34.0 - 6.0)
				var shard := PackedVector2Array([c0 + Vector2(0, -16), c0 + Vector2(8, 0), c0 + Vector2(0, 10), c0 + Vector2(-8, 0)])
				game.draw_colored_polygon(shard, Color(0.7, 1.0, 0.96, 0.75 if flash else 0.42))
				game.draw_polyline(PackedVector2Array([shard[0], shard[1], shard[2], shard[3], shard[0]]), Color(COLOR, 0.8), 1.5, true)
		"curater":
			if float(e.get("chrono_cast_flash", 0.0)) > float(game.time_alive):
				game.draw_arc(pos, 40.0, 0.0, TAU, 28, Color(0.42, 1.0, 0.5, 0.8), 3.0, true)
		"flagelante":
			if e.has("chrono_whip_anchor"):
				game.draw_arc(pos, 30.0, t * 8.0, t * 8.0 + PI * 1.2, 16, Color(0.86, 1.0, 0.36, 0.85), 3.0, true)


static func _draw_big_prism(game: Node2D, pos: Vector2, t: float, phase: float) -> void:
	var size: float = (38.0 + sin(t * 7.0 + phase) * 5.0) * 1.7
	var pts := PackedVector2Array([pos + Vector2(0, -size), pos + Vector2(size * 0.72, 0), pos + Vector2(0, size), pos + Vector2(-size * 0.72, 0), pos + Vector2(0, -size)])
	game.draw_colored_polygon(PackedVector2Array([pts[0], pts[1], pts[2], pts[3]]), Color(0.12, 0.82, 1.0, 0.1))
	game.draw_polyline(pts, Color(COLOR, 0.85), 3.0, true)
	game.draw_arc(pos, size + 14.0, -t * 2.0, -t * 2.0 + PI * 1.5, 36, Color(GLITCH, 0.6), 2.0, true)


# ================================================================ tela
static func draw_screen(game: Node2D, viewport: Vector2, camera: Vector2) -> void:
	var c = _ctl(game)
	if c == null or not c.active:
		return
	var t: float = float(game.time_alive)
	var center: Vector2 = Vector2(game.player_pos) - camera
	var vision: float = c.vision_radius()
	if vision > 0.0:
		var fade: float = clampf(float(c.blind_timer) / 0.6, 0.0, 1.0)
		var w: float = maxf(viewport.x, viewport.y) * 2.2
		game.draw_arc(center, vision + w * 0.5, 0.0, TAU, 64, Color(DARK, 0.9 * fade), w)
		for i in range(4):
			game.draw_arc(center, vision - 30.0 + float(i) * 12.0, 0.0, TAU, 48, Color(DARK, (0.18 + 0.14 * float(i)) * fade), 14.0)
		for i in range(8):
			var a: float = t * 0.4 + float(i) * TAU / 8.0
			game.draw_circle(center + Vector2.from_angle(a) * vision * 0.92, 26.0, Color(0.7, 0.78, 0.5, 0.12 * fade))
	if float(c.root_timer) > 0.0:
		for i in range(5):
			var a: float = float(i) * TAU / 5.0 + 0.3
			var foot: Vector2 = center + Vector2(0, 24)
			var tip: Vector2 = foot + Vector2(cos(a) * 30.0, sin(a) * 12.0 - 26.0)
			game.draw_line(foot + Vector2(cos(a) * 34.0, sin(a) * 12.0), tip, Color(0.36, 1.0, 0.82, 0.85), 3.0)
		game.draw_set_transform(center + Vector2(0, 24), 0.0, Vector2(1.0, 0.36))
		game.draw_arc(Vector2.ZERO, 36.0, 0.0, TAU, 32, Color(0.36, 1.0, 0.82, 0.9), 3.0, true)
		game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if float(c.slow_timer) > 0.0:
		for i in range(4):
			var a: float = t * 2.0 + float(i) * TAU / 4.0
			game.draw_circle(center + Vector2(cos(a) * 26.0, 22.0 + sin(a) * 8.0), 7.0, Color(0.66, 0.6, 0.46, 0.45))
	if float(c.necrose_timer) > 0.0:
		for i in range(5):
			var a: float = float(i) * TAU / 5.0 + t * 0.8
			var p0: Vector2 = center + Vector2.from_angle(a) * 10.0
			game.draw_line(p0, p0 + Vector2.from_angle(a + sin(t * 6.0 + float(i)) * 0.5) * 26.0, Color(0.7, 0.4, 1.0, 0.7), 2.0)
	if float(c.psalm_timer) > 0.0:
		for i in range(6):
			var a: float = t * 2.6 + float(i) * TAU / 6.0
			var p1: Vector2 = center + Vector2(cos(a) * 46.0, sin(a) * 20.0 - 30.0)
			game.draw_circle(p1, 4.0, Color(0.86, 0.62, 1.0, 0.9))
			game.draw_line(p1 + Vector2(3, 0), p1 + Vector2(3, -12), Color(0.86, 0.62, 1.0, 0.9), 2.0)
	if float(c.bleed_timer) > 0.0:
		for i in range(3):
			var k: float = fposmod(t * 1.4 + float(i) * 0.33, 1.0)
			game.draw_circle(center + Vector2(-12.0 + float(i) * 12.0, -10.0 + k * 30.0), 3.0, Color(0.92, 0.12, 0.2, 0.8 * (1.0 - k)))
	var alert: float = float(c.alert_timer)
	if alert > 0.0:
		var k: float = clampf(alert / 0.8, 0.0, 1.0) * (0.55 + 0.45 * sin(t * 9.0))
		var edge: float = 38.0
		for i in range(3):
			var inset: float = float(i) * edge * 0.5
			var col: Color = Color(COLOR, 0.16 * k * (1.0 - float(i) * 0.3))
			game.draw_rect(Rect2(Vector2(0, inset), Vector2(viewport.x, edge * 0.5)), col)
			game.draw_rect(Rect2(Vector2(0, viewport.y - inset - edge * 0.5), Vector2(viewport.x, edge * 0.5)), col)
			game.draw_rect(Rect2(Vector2(inset, 0), Vector2(edge * 0.5, viewport.y)), col)
			game.draw_rect(Rect2(Vector2(viewport.x - inset - edge * 0.5, 0), Vector2(edge * 0.5, viewport.y)), col)
		for i in range(5):
			var y: float = fposmod(t * 340.0 + float(i) * 173.0, viewport.y)
			game.draw_rect(Rect2(Vector2(0, y), Vector2(viewport.x, 2.0)), Color(GLITCH, 0.22 * k))
