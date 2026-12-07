class_name RTBossDnaFx
extends RefCounted

## Quadros das habilidades de DNA (Codex, assets/sprites/boss_dna/fx/) e o
## desenho por codigo que os substitui quando falta arte. So apresentacao: le
## o estado do RTBossDnaController e nunca o altera.
##
## A tabela FX copia as chaves fx/* de assets/sprites/boss_dna/manifest.json
## (o json nao entra no export do Android). dna_cast/dna_extract foram
## reprovados e nao sao carregados.
##
## Papel de cada animacao pelo tipo do manifest:
## - zona / onda / orbita / faixa: acompanham zones, waves, orbits e a Mare;
## - aura em loop: escudo, guarda ou invulnerabilidade da habilidade;
## - explosao / implosao / special / tela / aura sem loop: tocam no disparo
##   (a explosao de saida espera a aura de invulnerabilidade acabar);
## - quebra: quando o escudo acaba; overlay/impact: congelados e escudo atingido.
##
## Celular: so os quadros das habilidades fundidas ficam carregados (warm troca
## o cache quando as habilidades mudam); efeito fora da tela nao desenha.

const ROOT := "res://assets/sprites/boss_dna/fx/"
## nome: [habilidade, tipo, quadros, fps, loop, ancora x, ancora y, tint]
const FX := {
	"asas_de_brasa_ground": ["asas_de_brasa", "zona", 8, 10, true, 192, 192, false],
	"asas_de_brasa_wings": ["asas_de_brasa", "special", 8, 12, false, 192, 200, false],
	"carapaca_de_ambar": ["carapaca_de_ambar", "aura", 8, 10, true, 96, 100, false],
	"carapaca_de_ambar_break": ["carapaca_de_ambar", "quebra", 6, 15, false, 96, 100, false],
	"casco_de_sol": ["casco_de_sol", "aura", 8, 10, true, 96, 100, false],
	"casulo_de_seda": ["casulo_de_seda", "aura", 8, 10, true, 96, 100, false],
	"casulo_de_seda_burst": ["casulo_de_seda", "explosao", 8, 12, false, 192, 192, false],
	"congela_o_baile": ["congela_o_baile", "tela", 10, 12, false, 320, 180, false],
	"congelamento_subito": ["congelamento_subito", "explosao", 8, 12, false, 192, 192, false],
	"couraca_de_gelo": ["couraca_de_gelo", "aura", 8, 10, true, 96, 100, false],
	"couraca_de_gelo_break": ["couraca_de_gelo", "quebra", 6, 15, false, 96, 100, false],
	"distorcao_relogio": ["distorcao_relogio", "special", 10, 12, false, 192, 192, false],
	"drop_do_paredao": ["drop_do_paredao", "onda", 6, 10, true, 256, 256, false],
	"foices_de_ambar": ["foices_de_ambar", "orbita", 6, 12, true, 48, 48, false],
	"frozen_enemy": ["", "overlay", 4, 6, true, 64, 64, true],
	"fuga_pelo_bueiro_out": ["fuga_pelo_bueiro", "explosao", 8, 12, false, 192, 192, false],
	"fuga_pelo_bueiro_smoke": ["fuga_pelo_bueiro", "aura", 8, 10, true, 96, 100, false],
	"lingua_arpao": ["lingua_arpao", "implosao", 8, 12, false, 192, 192, false],
	"mare_cosmica_cast": ["mare_cosmica", "explosao", 8, 12, false, 192, 192, false],
	"mare_cosmica_tide": ["mare_cosmica", "faixa", 8, 10, true, 256, 64, false],
	"mergulho_na_chaga_out": ["mergulho_na_chaga", "explosao", 8, 12, false, 192, 192, false],
	"mergulho_na_chaga_pool": ["mergulho_na_chaga", "aura", 8, 10, true, 96, 100, false],
	"miasma_do_esgoto": ["miasma_do_esgoto", "zona", 8, 10, true, 192, 192, false],
	"nevasca_particular": ["nevasca_particular", "zona", 8, 10, true, 192, 192, false],
	"ninhada_roedora": ["ninhada_roedora", "orbita", 6, 12, true, 48, 48, false],
	"picada_dos_oito_olhos": ["picada_dos_oito_olhos", "explosao", 8, 12, false, 192, 192, false],
	"rajada_do_sertao": ["rajada_do_sertao", "onda", 6, 10, true, 256, 256, false],
	"rastro_de_cinzas": ["rastro_de_cinzas", "zona", 8, 10, true, 192, 192, false],
	"renascer_das_cinzas": ["renascer_das_cinzas", "special", 12, 12, false, 192, 220, false],
	"ressaca_temporal": ["ressaca_temporal", "onda", 6, 10, true, 256, 256, false],
	"salto_esmagador": ["salto_esmagador", "explosao", 8, 12, false, 192, 192, false],
	"shield_hit": ["", "impact", 5, 15, false, 96, 96, true],
	"sol_a_pino": ["sol_a_pino", "tela", 10, 12, false, 320, 180, false],
	"tamborzao": ["tamborzao", "explosao", 8, 12, false, 192, 192, false],
	"teia_de_seda": ["teia_de_seda", "zona", 4, 10, true, 192, 192, false],
	"vampirismo_dimensional": ["vampirismo_dimensional", "implosao", 8, 12, false, 192, 192, false],
	"vampirismo_dimensional_heal": ["vampirismo_dimensional", "aura", 6, 12, false, 96, 100, false]
}
const SHARED := ["frozen_enemy", "shield_hit"]
const CAST_TYPES := ["explosao", "implosao", "special", "tela"]
## Zonas e ondas nunca cobrem o centro por inteiro (regra do pedido).
const ZONE_ALPHA := 0.82
const AURA_SCALE := 0.8
const ORBIT_SCALE := 0.62
const SPECIAL_SCALE := 0.9
const CULL_MARGIN := 420.0

static var _frames: Dictionary = {}
static var _warm_key := "-"


## Carrega so o que as habilidades fundidas usam (e solta o resto).
static func warm(dna: RTBossDnaController) -> void:
	var ids: Array = dna.owned.keys()
	ids.sort()
	var key := ",".join(PackedStringArray(ids))
	if key == _warm_key:
		return
	_warm_key = key
	_frames.clear()
	for name in SHARED:
		frames(String(name))
	for name in FX.keys():
		if ids.has(String(FX[name][0])):
			frames(String(name))


## Solta todos os quadros (fim da run/testes: cache estatico nao vaza na saida).
static func release() -> void:
	_frames.clear()
	_warm_key = "-"


static func frames(name: String) -> Array:
	if _frames.has(name):
		return _frames[name]
	var out: Array = []
	if FX.has(name):
		for i in range(int(FX[name][2])):
			var file := ROOT + "%s_%d.png" % [name, i]
			var tex: Texture2D = load(file) if ResourceLoader.exists(file) else null
			if tex == null:
				out.clear()
				break
			out.append(tex)
	_frames[name] = out
	return out


static func has(name: String) -> bool:
	return not frames(name).is_empty()


static func duration(name: String) -> float:
	return float(FX[name][2]) / maxf(1.0, float(FX[name][3])) if FX.has(name) else 0.0


static func names_for(id: String, type: String) -> Array:
	var out: Array = []
	for name in FX.keys():
		if String(FX[name][0]) == id and String(FX[name][1]) == type:
			out.append(name)
	return out


static func first_for(id: String, type: String, loop_only: bool = false) -> String:
	for name in names_for(id, type):
		if not loop_only or bool(FX[name][4]):
			return String(name)
	return ""


## Desenha o quadro do tempo `age` com a ancora em `at`. Falso sem arte; um
## efeito unico que ja terminou conta como desenhado (nao cai no fallback).
static func draw_anim(g: Node2D, name: String, at: Vector2, age: float, scale: float, tint: Color = Color.WHITE, rot: float = 0.0) -> bool:
	var list := frames(name)
	if list.is_empty():
		return false
	var spec: Array = FX[name]
	var index: int = int(maxf(0.0, age) * float(spec[3]))
	if bool(spec[4]):
		index %= list.size()
	elif index >= list.size():
		return true
	var tex: Texture2D = list[index]
	var anchor := Vector2(float(spec[5]), float(spec[6]))
	g.draw_set_transform(at, rot, Vector2(scale, scale))
	g.draw_texture(tex, -anchor, tint)
	g.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true


## Escala para o raio real do efeito: a arte ocupa ~a metade da largura.
static func radius_scale(name: String, radius: float) -> float:
	var list := frames(name)
	if list.is_empty():
		return 1.0
	return clampf(radius / maxf(1.0, (list[0] as Texture2D).get_size().x * 0.5), 0.2, 6.0)


static func _tint(name: String, color: Color) -> Color:
	return color.lightened(0.15) if bool(FX[name][7]) else Color.WHITE


# ================================================================ mundo
## Camada de chao, antes de inimigos e da Geovana: zonas, ondas e as auras de
## escudo/guarda (ficam atras dela; a Couraca tem o miolo opaco).
static func draw_ground(game: Node2D, camera: Vector2) -> void:
	var dim = game._merchant_dimension()
	if dim.active:
		return
	var dna: RTBossDnaController = dim.dna
	warm(dna)
	var t: float = float(game.time_alive)
	var view := Rect2(camera, game.get_viewport_rect().size).grow(CULL_MARGIN)
	for zone in dna.zones:
		_draw_zone(game, camera, view, zone, t)
	for wave in dna.waves:
		_draw_wave(game, camera, wave, t)
	_draw_shield_auras(game, camera, dna, t)


## Camada de cima (depois das entidades): mare, projeteis, disparos, quebra,
## congelados e as auras que escondem a Geovana (fumaca, poca, casulo).
static func draw_world(game: Node2D, camera: Vector2) -> void:
	var dna: RTBossDnaController = game._merchant_dimension().dna
	warm(dna)
	var t: float = float(game.time_alive)
	var view_size: Vector2 = game.get_viewport_rect().size
	var view := Rect2(camera, view_size).grow(CULL_MARGIN)
	_draw_tide(game, dna, camera, view_size, t)
	for orbit in dna.orbits:
		_draw_orbit(game, camera, dna, orbit, t)
	_draw_frozen(game, camera, view, dna, t)
	var art_casts := _draw_events(game, camera, view_size, dna)
	_draw_bursts(game, camera, dna, art_casts)
	_draw_auras(game, camera, dna, t)
	_draw_rewind(game, camera, dna, t, art_casts.has("distorcao_relogio"))


## Mare Cosmica (04/12): mais opaca e PARADA NO MUNDO. As faixas ficam numa
## grade de coordenadas do mundo (so os quadros da arte se mexem), limitada ao
## mapa; a camera anda por cima delas. Antes eram desenhadas na tela e
## deslizavam junto com a camera, com alpha 0,42.
const TIDE_ALPHA := 0.72
const TIDE_FALLBACK_ALPHA := 0.26
const TIDE_SCALE := 0.9
const TIDE_TILE := Vector2(512.0, 128.0) * TIDE_SCALE
const TIDE_ROW_PITCH := TIDE_TILE.y * 1.6


## Centros (no MUNDO) das faixas que aparecem na tela com a camera em
## `camera`. A grade nao depende da camera: so o recorte visivel muda.
static func tide_tile_centers(camera: Vector2, view: Vector2, world_size: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var area := Rect2(camera, view).grow(TIDE_TILE.x * 0.5).intersection(Rect2(Vector2.ZERO, world_size).grow(TIDE_TILE.y * 0.5))
	if area.size.x <= 0.0 or area.size.y <= 0.0:
		return out
	var row_from: int = int(floor(area.position.y / TIDE_ROW_PITCH))
	var row_to: int = int(ceil(area.end.y / TIDE_ROW_PITCH))
	for row in range(row_from, row_to + 1):
		var y: float = (float(row) + 0.5) * TIDE_ROW_PITCH
		# Linhas impares meio passo deslocadas: a mare nao vira xadrez.
		var shift: float = TIDE_TILE.x * 0.5 if posmod(row, 2) == 1 else 0.0
		var col_from: int = int(floor((area.position.x - shift) / TIDE_TILE.x))
		var col_to: int = int(ceil((area.end.x - shift) / TIDE_TILE.x))
		for col in range(col_from, col_to + 1):
			out.append(Vector2((float(col) + 0.5) * TIDE_TILE.x + shift, y))
	return out


static func _draw_tide(game: Node2D, dna: RTBossDnaController, camera: Vector2, view: Vector2, t: float) -> void:
	if dna.slow_all_timer <= 0.0:
		return
	var color := _color("mare_cosmica")
	var fade: float = clampf(dna.slow_all_timer, 0.0, 1.0)
	var world_size: Vector2 = Vector2(game.WORLD_SIZE)
	var name := first_for("mare_cosmica", "faixa")
	if name != "" and has(name):
		for center in tide_tile_centers(camera, view, world_size):
			draw_anim(game, name, center - camera, t + fposmod(center.y, 7.0) * 0.3, TIDE_SCALE, Color(1.0, 1.0, 1.0, TIDE_ALPHA * fade))
		return
	# Sem arte: listras fixas no chao do mundo, recortadas pelo mapa.
	var left: float = maxf(0.0, camera.x)
	var right: float = minf(world_size.x, camera.x + view.x)
	if right <= left:
		return
	var pitch: float = TIDE_ROW_PITCH * 0.5
	var band: int = int(floor(maxf(0.0, camera.y) / pitch))
	while float(band) * pitch <= minf(world_size.y, camera.y + view.y):
		game.draw_rect(Rect2(Vector2(left, float(band) * pitch) - camera, Vector2(right - left, 12.0)), Color(color.r, color.g, color.b, TIDE_FALLBACK_ALPHA * fade), true)
		band += 1


static func _draw_zone(game: Node2D, camera: Vector2, view: Rect2, zone: Dictionary, t: float) -> void:
	var pos := Vector2(zone["pos"])
	var radius := float(zone["radius"])
	if not view.grow(radius).has_point(pos):
		return
	var c: Color = zone["color"]
	var at: Vector2 = pos - camera
	var life: float = clampf(float(zone["life"]) / 0.5, 0.0, 1.0) * clampf((float(zone["max"]) - float(zone["life"])) / 0.25, 0.0, 1.0)
	var name := first_for(String(zone.get("ability", "")), "zona")
	if name != "" and draw_anim(game, name, at, t, radius_scale(name, radius), Color(1.0, 1.0, 1.0, ZONE_ALPHA * life)):
		return
	game.draw_circle(at, radius, Color(c.r, c.g, c.b, 0.12 * life))
	game.draw_arc(at, radius, t, t + TAU, 40, Color(c.r, c.g, c.b, 0.5 * life), 2.0)


static func _draw_wave(game: Node2D, camera: Vector2, wave: Dictionary, t: float) -> void:
	var c: Color = wave["color"]
	var r: float = float(wave["r"])
	var fade: float = 1.0 - r / maxf(1.0, float(wave["max"]))
	var at: Vector2 = Vector2(wave["pos"]) - camera
	var name := first_for(String(wave.get("ability", "")), "onda")
	if name != "" and draw_anim(game, name, at, t, radius_scale(name, r), Color(1.0, 1.0, 1.0, clampf(fade * 1.6, 0.0, 0.95))):
		return
	game.draw_arc(at, r, 0.0, TAU, 72, Color(c.r, c.g, c.b, 0.75 * fade), 10.0)
	game.draw_arc(at, maxf(1.0, r - 18.0), 0.0, TAU, 72, Color(1.0, 1.0, 1.0, 0.3 * fade), 3.0)


static func _draw_orbit(game: Node2D, camera: Vector2, dna: RTBossDnaController, orbit: Dictionary, t: float) -> void:
	var c: Color = orbit["color"]
	var name := first_for(String(orbit.get("ability", "")), "orbita")
	var angle: float = float(orbit.get("angle", 0.0))
	var count: int = maxi(1, int(orbit.get("count", 3)))
	var k := 0
	for point in dna.orbit_points(orbit):
		var a: float = angle + TAU * float(k) / float(count)
		k += 1
		# Cada projetil aponta no sentido do giro.
		if name != "" and draw_anim(game, name, point - camera, t + float(k) * 0.17, ORBIT_SCALE, Color.WHITE, a + PI * 0.5):
			continue
		game.draw_circle(point - camera, 13.0, Color(c.r, c.g, c.b, 0.85))
		game.draw_circle(point - camera, 6.0, Color(1.0, 1.0, 1.0, 0.8))


static func _draw_frozen(game: Node2D, camera: Vector2, view: Rect2, dna: RTBossDnaController, t: float) -> void:
	if dna.fx.freeze_timer <= 0.0 or not has("frozen_enemy"):
		return
	var tint := _tint("frozen_enemy", dna.fx.freeze_color)
	tint.a = clampf(dna.fx.freeze_timer * 2.0, 0.0, 1.0)
	for enemy in game.enemies:
		var pos := Vector2(enemy.get("pos", Vector2.ZERO))
		if float(enemy.get("stun", 0.0)) <= 0.0 or not view.has_point(pos):
			continue
		var scale: float = clampf(float(game._enemy_radius(enemy)) * 2.4 / 128.0, 0.4, 1.6)
		draw_anim(game, "frozen_enemy", pos - camera + Vector2(0.0, -18.0), t, scale, tint)


## Disparos: devolve as habilidades que tocaram arte (o fallback pula elas).
static func _draw_events(game: Node2D, camera: Vector2, view_size: Vector2, dna: RTBossDnaController) -> Dictionary:
	var drawn := {}
	for event in dna.fx.events:
		var id := String(event["id"])
		var color := _color(id)
		var age := float(event["age"])
		if String(event["kind"]) == "break":
			var brk := first_for(id, "quebra")
			if brk != "" and draw_anim(game, brk, Vector2(game.player_pos) - camera + Vector2(0.0, -40.0), age, AURA_SCALE, _tint(brk, color)):
				drawn[id] = true
			continue
		var has_aura := first_for(id, "aura", true) != ""
		for type in CAST_TYPES + ["aura"]:
			for name in names_for(id, type):
				if type == "aura" and bool(FX[name][4]):
					continue
				# Saida de fuga/mergulho/casulo: so quando a aura acaba.
				var local_age: float = age - (float(event["delay"]) if has_aura and type == "explosao" else 0.0)
				if local_age < 0.0 or local_age > duration(name) or not has(name):
					if has(name):
						drawn[id] = true
					continue
				drawn[id] = true
				_draw_cast(game, camera, view_size, name, type, event, local_age, color)
	return drawn


static func _draw_cast(game: Node2D, camera: Vector2, view_size: Vector2, name: String, type: String, event: Dictionary, age: float, color: Color) -> void:
	match type:
		"tela":
			var list := frames(name)
			var size: Vector2 = (list[0] as Texture2D).get_size()
			var scale: float = maxf(view_size.x / size.x, view_size.y / size.y)
			draw_anim(game, name, view_size * 0.5, age, scale, Color(1.0, 1.0, 1.0, 0.9))
		"special":
			draw_anim(game, name, Vector2(game.player_pos) - camera + Vector2(0.0, -40.0), age, SPECIAL_SCALE, _tint(name, color))
		"aura":
			draw_anim(game, name, Vector2(game.player_pos) - camera + Vector2(0.0, -40.0), age, AURA_SCALE, _tint(name, color))
		_:
			var radius: float = maxf(140.0, float(event.get("radius", 0.0)))
			draw_anim(game, name, Vector2(event["pos"]) - camera, age, radius_scale(name, radius), _tint(name, color))


static func _draw_bursts(game: Node2D, camera: Vector2, dna: RTBossDnaController, art_casts: Dictionary) -> void:
	var cast_has_art := not art_casts.is_empty() and dna.last_fired_timer > 0.0 and art_casts.has(dna.last_fired)
	for burst in dna.bursts:
		var c: Color = burst["color"]
		var kind := String(burst["kind"])
		var k: float = 1.0 - float(burst["life"]) / maxf(0.01, float(burst["max"]))
		var at: Vector2 = Vector2(burst["pos"]) - camera
		if kind == "shield_hit" and draw_anim(game, "shield_hit", at + Vector2(0.0, -40.0), float(burst["max"]) - float(burst["life"]), 0.6, _tint("shield_hit", c)):
			continue
		if kind == "dna":
			var flask: Texture2D = RTBossDnaPresentation.vial(int(burst.get("phase", 0)))
			if flask != null:
				var side: float = 84.0 * (0.6 + 0.4 * ease(minf(1.0, k * 3.0), 0.4))
				var rise: Vector2 = at + Vector2(0.0, -70.0 - 90.0 * k)
				RTBossDnaPresentation.draw_fit(game, flask, Rect2(rise - Vector2(side, side) * 0.5, Vector2(side, side)), Color(1.0, 1.0, 1.0, 1.0 - k * k))
			continue
		if cast_has_art and kind in ["cast", "nova", "freeze", "pull", "drain", "tide"]:
			continue
		var r: float = float(burst["radius"]) * (0.35 + 0.65 * k)
		game.draw_arc(at, r, 0.0, TAU, 56, Color(c.r, c.g, c.b, 0.8 * (1.0 - k)), 5.0)
		if kind in ["freeze", "nova", "drain", "pull"]:
			game.draw_circle(at, r, Color(c.r, c.g, c.b, 0.14 * (1.0 - k)))


static func _draw_auras(game: Node2D, camera: Vector2, dna: RTBossDnaController, t: float) -> void:
	var me: Vector2 = Vector2(game.player_pos) - camera + Vector2(0.0, -40.0)
	if dna.fx.aura_timer > 0.0:
		var aura := first_for(dna.fx.aura_ability, "aura", true)
		if aura != "":
			draw_anim(game, aura, me, t, AURA_SCALE, Color(1.0, 1.0, 1.0, clampf(dna.fx.aura_timer * 3.0, 0.0, 1.0)))


static func _draw_shield_auras(game: Node2D, camera: Vector2, dna: RTBossDnaController, t: float) -> void:
	var me: Vector2 = Vector2(game.player_pos) - camera + Vector2(0.0, -40.0)
	if dna.shield > 0.0:
		var shield := first_for(dna.fx.shield_ability, "aura", true)
		if shield == "" or not draw_anim(game, shield, me, t, AURA_SCALE):
			game.draw_arc(me, 52.0, 0.0, TAU, 40, Color(0.7, 0.95, 1.0, 0.7), 3.0)
	if dna.guard_timer > 0.0:
		var guard := first_for(dna.fx.guard_ability, "aura", true)
		if guard == "" or not draw_anim(game, guard, me, t, AURA_SCALE, Color(1.0, 1.0, 1.0, clampf(dna.guard_timer * 3.0, 0.0, 1.0))):
			game.draw_arc(me, 46.0, -PI * 0.9, -PI * 0.1, 18, Color(1.0, 0.88, 0.36, 0.85), 6.0)


static func _draw_rewind(game: Node2D, camera: Vector2, dna: RTBossDnaController, t: float, art_drawn: bool) -> void:
	if dna.rewind_fx.is_empty():
		return
	var c2: Color = dna.rewind_fx["color"]
	var k2: float = float(dna.rewind_fx["life"]) / maxf(0.01, float(dna.rewind_fx["max"]))
	var from: Vector2 = Vector2(dna.rewind_fx["from"]) - camera
	var to: Vector2 = Vector2(dna.rewind_fx["to"]) - camera
	# O rastro de onde ela estava fica mesmo com a arte do relogio.
	game.draw_line(from, to, Color(c2.r, c2.g, c2.b, 0.6 * k2), 4.0)
	if art_drawn:
		return
	for ring in range(3):
		game.draw_arc(to, 40.0 + float(ring) * 26.0 + (1.0 - k2) * 60.0, -t * 3.0, -t * 3.0 + PI * 1.4, 24, Color(c2.r, c2.g, c2.b, 0.8 * k2), 3.0)
	game.draw_line(to, to + Vector2.from_angle(-t * 9.0) * 36.0, Color(1.0, 1.0, 1.0, k2), 3.0)
	game.draw_line(to, to + Vector2.from_angle(-t * 2.0) * 24.0, Color(1.0, 1.0, 1.0, k2), 4.0)


static func _color(id: String) -> Color:
	return RTBossDnaCatalog.boss_color(int(RTBossDnaCatalog.ability(id).get("phase", 1)))
