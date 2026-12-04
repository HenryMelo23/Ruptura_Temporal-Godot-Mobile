extends RefCounted
## Quadros feitos a parte (Codex) da Interferencia do chefe. So apresentacao.
## Pasta: assets/sprites/boss_interference/<efeito>_<n>.png + manifest.json:
##   {"<efeito>": {"frames": n, "fps": f, "loop": bool, "size": [w, h], "anchor": [x, y]}}
## Cada draw_* devolve false quando o efeito ainda nao tem quadros, e a
## apresentacao continua com o desenho em codigo (fallback).
## Carregamento por efeito e so da fase ativa (warm), para nao pesar no celular.
## Pedidos: .agents/codex_requests/interference_*.md

const ROOT := "res://assets/sprites/boss_interference/"
const PHASE_EFFECTS := {
	1: ["tide_crest", "tide_wade", "tide_claw"],
	2: ["wind_gust", "wind_arrow", "wind_breath"],
	3: ["ritual_circle", "ritual_burst"],
	7: ["fire_patch", "fire_ignite", "fire_fade", "phoenix_shadow"],
}
const CLAW_PERIOD := 2.4
const FIRE_SPACING := 110.0

static var _manifest: Dictionary = {}
static var _manifest_loaded := false
static var _art: Dictionary = {}
static var _warm_phase := -1


static func _load_manifest() -> void:
	if _manifest_loaded:
		return
	_manifest_loaded = true
	var path := ROOT + "manifest.json"
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		_manifest = parsed


## Carrega os efeitos da fase (uma vez por troca de fase) e solta os outros.
static func warm(phase: int) -> void:
	if phase == _warm_phase:
		return
	_warm_phase = phase
	_art.clear()
	for name in PHASE_EFFECTS.get(phase, []):
		art(String(name))


static func art(name: String) -> Dictionary:
	if _art.has(name):
		return _art[name]
	_load_manifest()
	var entry: Dictionary = _manifest.get(name, {})
	var frames: Array[Texture2D] = []
	for i in range(int(entry.get("frames", 0))):
		var file := ROOT + "%s_%d.png" % [name, i]
		var tex: Texture2D = load(file) if ResourceLoader.exists(file) else null
		if tex != null:
			frames.append(tex)
	var out: Dictionary = {}
	if not frames.is_empty():
		var size: Vector2 = frames[0].get_size()
		var anchor_raw: Array = entry.get("anchor", [size.x * 0.5, size.y * 0.5])
		out = {"frames": frames, "fps": float(entry.get("fps", 10.0)), "loop": bool(entry.get("loop", true)), "anchor": Vector2(float(anchor_raw[0]), float(anchor_raw[1]))}
	_art[name] = out
	return out


static func has(name: String) -> bool:
	return not art(name).is_empty()


## Quadro em loop (t em segundos) ou pelo progresso k (0..1) de um efeito unico.
static func frame(name: String, t: float, k: float = -1.0) -> Texture2D:
	var a: Dictionary = art(name)
	if a.is_empty():
		return null
	var frames: Array = a["frames"]
	var i: int = int(t * float(a["fps"])) % frames.size() if k < 0.0 else mini(frames.size() - 1, int(clampf(k, 0.0, 1.0) * float(frames.size())))
	return frames[i]


## Desenha com a largura pedida, girando em volta da ancora do manifest.
static func blit(game: Node2D, name: String, tex: Texture2D, pos: Vector2, width: float, rot: float = 0.0, color: Color = Color.WHITE) -> void:
	var a: Dictionary = art(name)
	var s: float = width / maxf(1.0, float(tex.get_width()))
	game.draw_set_transform(pos, rot, Vector2(s, s))
	game.draw_texture(tex, -Vector2(a.get("anchor", tex.get_size() * 0.5)), color)
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _on_screen(p: Vector2, vp: Vector2, margin: float) -> bool:
	return p.x > -margin and p.y > -margin and p.x < vp.x + margin and p.y < vp.y + margin


# ------------------------------------------------------------ mare (1)
## Cristas de espuma ao longo da margem; a parte de baixo do quadro e a agua.
static func draw_tide_crest(game: Node2D, center: Vector2, r: float, vp: Vector2, t: float) -> bool:
	if not has("tide_crest"):
		return false
	var n: int = maxi(12, int(ceil(TAU * r / 200.0)))
	for k in range(n):
		var a: float = TAU * float(k) / float(n)
		var p: Vector2 = center + Vector2.from_angle(a) * r
		if not _on_screen(p, vp, 160.0):
			continue
		blit(game, "tide_crest", frame("tide_crest", t + float(k) * 0.37), p, 240.0, a - PI * 0.5)
	return true


static func draw_tide_wade(game: Node2D, feet: Vector2, t: float) -> bool:
	if not has("tide_wade"):
		return false
	blit(game, "tide_wade", frame("tide_wade", t), feet, 150.0)
	return true


## Pinca do Cronoguejo saindo da agua perto da Geovana (decorativa).
static func draw_tide_claws(game: Node2D, c, camera: Vector2, in_tide: Callable, t: float) -> void:
	if not has("tide_claw"):
		return
	var slot: int = int(floor(t / CLAW_PERIOD))
	var k: float = fposmod(t, CLAW_PERIOD) / CLAW_PERIOD
	for j in range(2):
		var seed: int = slot * 2 + j
		var dir := Vector2.from_angle(fposmod(float(seed) * 2.399, TAU))
		var world: Vector2 = Vector2(game.player_pos) + dir * (260.0 + fposmod(float(seed) * 97.0, 220.0))
		if bool(in_tide.call(world)):
			blit(game, "tide_claw", frame("tide_claw", 0.0, k), world - camera, 150.0)


# ------------------------------------------------------------ sopro (2)
## Rajada (quadro aponta para a DIREITA = sentido do vento).
static func draw_wind_gust(game: Node2D, p: Vector2, dir: Vector2, width: float, t: float, alpha: float) -> bool:
	if not has("wind_gust"):
		return false
	blit(game, "wind_gust", frame("wind_gust", t), p, width, dir.angle(), Color(1, 1, 1, alpha))
	return true


static func draw_wind_arrow(game: Node2D, p: Vector2, dir: Vector2, t: float, color: Color) -> bool:
	if not has("wind_arrow"):
		return false
	blit(game, "wind_arrow", frame("wind_arrow", t), p, 110.0, dir.angle(), color)
	return true


## Bafo do Pinguim Rei entrando pela borda de onde o vento vai soprar (aviso da virada).
static func draw_wind_breath(game: Node2D, edge: Vector2, dir: Vector2, k: float) -> bool:
	if not has("wind_breath"):
		return false
	blit(game, "wind_breath", frame("wind_breath", 0.0, k), edge, 520.0, dir.angle())
	return true


# ------------------------------------------------------------ ritual (3)
static func draw_ritual_circle(game: Node2D, p: Vector2, r: float, k: float) -> bool:
	if not has("ritual_circle"):
		return false
	blit(game, "ritual_circle", frame("ritual_circle", 0.0, k), p, r * 2.3)
	return true


static func draw_ritual_burst(game: Node2D, p: Vector2, r: float, b: float) -> bool:
	if not has("ritual_burst"):
		return false
	blit(game, "ritual_burst", frame("ritual_burst", 0.0, b), p, r * 2.6)
	return true


# ------------------------------------------------------------ fenix (7)
## Sombra da Fenix (quadro voando para a DIREITA).
static func draw_phoenix_shadow(game: Node2D, p: Vector2, dir: Vector2, t: float) -> bool:
	if not has("phoenix_shadow"):
		return false
	# Brilho de brasa por baixo: a sombra escura some no chao escuro das Cinzas.
	game.draw_set_transform(p, dir.angle(), Vector2(1.0, 0.62))
	game.draw_circle(Vector2.ZERO, 170.0, Color(1.0, 0.45, 0.1, 0.12))
	game.draw_circle(Vector2.ZERO, 118.0, Color(1.0, 0.6, 0.2, 0.16))
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	blit(game, "phoenix_shadow", frame("phoenix_shadow", t), p, 360.0, dir.angle())
	return true


## Faixa em chamas: tufos de fogo em pe, em uma ou duas fileiras ao longo da
## faixa. burn = segundos queimando; left = segundos ate apagar.
static func draw_fire_strip(game: Node2D, a: Vector2, dir: Vector2, length: float, width: float, burn: float, left: float, vp: Vector2, t: float) -> bool:
	if not has("fire_patch"):
		return false
	var o: Vector2 = dir.orthogonal()
	var rows: Array[float] = [0.0]
	if width >= 120.0:
		rows = [-0.25, 0.25]
	# A chama ocupa ~metade do canvas: 2x a largura da faixa deixa o tufo do tamanho dela.
	var size: float = minf(240.0, width * 2.0)
	var n: int = int(length / FIRE_SPACING)
	for i in range(n):
		for row in rows:
			var p: Vector2 = a + dir * (float(i) + 0.5) * FIRE_SPACING + o * width * float(row) + Vector2(0, size * 0.3)
			if not _on_screen(p, vp, size):
				continue
			var name := "fire_patch"
			var tex: Texture2D
			if burn < 0.45 and has("fire_ignite"):
				name = "fire_ignite"
				tex = frame(name, 0.0, burn / 0.45)
			elif left < 0.6 and has("fire_fade"):
				name = "fire_fade"
				tex = frame(name, 0.0, 1.0 - left / 0.6)
			else:
				tex = frame(name, t + float(i) * 0.29 + float(row))
			blit(game, name, tex, p, size)
	return true
