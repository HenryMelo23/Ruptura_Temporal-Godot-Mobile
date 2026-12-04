class_name RTHealOrbPresentation
extends RefCounted

## Orbe de cura (lote 03/12): surge caindo com pilar de luz e anel de impacto,
## flutua com brilho suave e uma cruz branca para ler "cura" de longe, e pisca
## quando esta para sumir. Orbes da luta contra o boss sao um pouco maiores e
## ganham seta de borda (com o tempo restante) quando estao fora da tela.
## Custo: ~10 chamadas de desenho por orbe, sem alocacao (brilho = textura blob).

const APPEAR_TIME := 0.55
const BEAM_TIME := 0.9
const BLINK_TIME := 3.0
const CORE := Color(0.36, 1.0, 0.5)
const GLOW := Color(0.2, 0.95, 0.45)
const RIM := Color(0.82, 1.0, 0.86)
const SUPPLY_SCALE := 1.22
const PALETTE_SUPPLY := {
	"haze": Color(0.18, 0.92, 0.42),
	"core": Color(0.78, 1.0, 0.82),
	"mote": Color(0.5, 1.0, 0.6),
	"label": "CURA",
}


## 0..1 do surgimento (tambem usado pelos smokes).
static func appear_ratio(orb: Dictionary) -> float:
	var max_life: float = float(orb.get("max_life", orb.get("life", 12.0)))
	var age: float = max_life - float(orb.get("life", max_life))
	return clampf(age / APPEAR_TIME, 0.0, 1.0)


static func _back_out(x: float) -> float:
	var c := 1.9
	var p := x - 1.0
	return 1.0 + (c + 1.0) * p * p * p + c * p * p


static func draw(game: Node2D, orb: Dictionary, camera: Vector2) -> void:
	match String(orb.get("kind", "heal")):
		"heal":
			_draw_heal(game, orb, camera)
		"voraz_hunger":
			var orb_pos: Vector2 = Vector2(orb.get("pos", Vector2.ZERO)) - camera
			var hunger: float = 0.5 + sin(game.time_alive * 8.0 + orb_pos.x) * 0.5
			game.draw_circle(orb_pos, 8.0 + hunger * 3.0, Color(0.68, 0.02, 0.03, 0.84))
			game.draw_arc(orb_pos, 13.0 + hunger * 3.0, -game.time_alive * 2.8, TAU - game.time_alive * 2.8, 20, Color(1.0, 0.34, 0.08, 0.56), 2.0)
		_:
			var orb_pos: Vector2 = Vector2(orb.get("pos", Vector2.ZERO)) - camera
			game.draw_circle(orb_pos, 15, Color(0.25, 1.0, 0.42, 0.78))
			game.draw_arc(orb_pos, 22, 0, TAU, 32, Color(0.65, 1.0, 0.75, 0.65), 2)


static func _draw_heal(game: Node2D, orb: Dictionary, camera: Vector2) -> void:
	var t: float = float(game.time_alive)
	var phase_seed: float = float(orb.get("phase", 0.0))
	var life: float = float(orb.get("life", 0.0))
	var max_life: float = maxf(0.1, float(orb.get("max_life", life)))
	var age: float = max_life - life
	var appear := appear_ratio(orb)
	var pop := maxf(0.0, _back_out(appear))
	var size := SUPPLY_SCALE if bool(orb.get("boss_supply", false)) else 1.0
	var fade := 1.0
	if life < BLINK_TIME:
		var urgency := 1.0 - life / BLINK_TIME
		fade = 0.4 + 0.6 * (0.5 + 0.5 * sin(t * lerpf(9.0, 24.0, urgency)))
	var ground: Vector2 = Vector2(orb.get("pos", Vector2.ZERO)) - camera
	var bob := sin(t * 3.1 + phase_seed) * 3.5 * appear
	var drop := (1.0 - appear) * 30.0
	var center := ground + Vector2(0.0, -12.0 + bob - drop)
	var pulse := 0.5 + 0.5 * sin(t * 4.2 + phase_seed)
	# Pilar de luz ao surgir: le de longe que algo caiu ali.
	if age < BEAM_TIME:
		var beam := 1.0 - age / BEAM_TIME
		var beam_w := 16.0 * size * (0.4 + beam * 0.6)
		game.draw_rect(Rect2(ground + Vector2(-beam_w * 0.5, -190.0 * beam), Vector2(beam_w, 190.0 * beam)), Color(RIM, 0.34 * beam), true)
		game.draw_arc(ground, (16.0 + age * 70.0) * size, 0.0, TAU, 28, Color(RIM, 0.7 * beam), 2.5, true)
	# Sombra no chao (encolhe quando o orbe sobe).
	game.draw_set_transform(ground + Vector2(0.0, 5.0), 0.0, Vector2(1.0, 0.38))
	game.draw_circle(Vector2.ZERO, 13.0 * size * pop * (1.0 - bob * 0.02), Color(0.0, 0.05, 0.02, 0.3 * fade))
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Brilho macio (textura radial pre-calculada).
	RTMistGuidePresentation.draw_blob(game, center, Vector2.ONE * (78.0 + pulse * 14.0) * size * pop, Color(GLOW, (0.46 + pulse * 0.16) * fade))
	var radius := 11.5 * size * pop
	game.draw_circle(center, radius + 3.0, Color(0.04, 0.32, 0.12, 0.85 * fade))
	game.draw_circle(center, radius, Color(CORE, 0.95 * fade))
	game.draw_circle(center + Vector2(-radius * 0.32, -radius * 0.34), radius * 0.38, Color(1.0, 1.0, 1.0, 0.55 * fade))
	# Cruz de cura.
	var arm := radius * 0.62
	var thick := maxf(2.0, radius * 0.3)
	game.draw_rect(Rect2(center - Vector2(arm, thick * 0.5), Vector2(arm * 2.0, thick)), Color(1.0, 1.0, 1.0, 0.92 * fade), true)
	game.draw_rect(Rect2(center - Vector2(thick * 0.5, arm), Vector2(thick, arm * 2.0)), Color(1.0, 1.0, 1.0, 0.92 * fade), true)
	# Anel girando (tracejado em 3 arcos).
	var spin := t * 1.8 + phase_seed
	for i in range(3):
		var a := spin + float(i) * TAU / 3.0
		game.draw_arc(center, radius + 8.0 + pulse * 1.5, a, a + 1.25, 10, Color(RIM, 0.7 * fade), 2.0, true)


## Seta de borda para os orbes da luta contra o boss (camada de HUD).
static func draw_overlay(game: Node2D, camera: Vector2, viewport: Vector2) -> void:
	if game.mode != "game" or not bool(game.boss_active):
		return
	for orb_value in game.heal_orbs:
		var orb: Dictionary = orb_value
		if not bool(orb.get("boss_supply", false)) or float(orb.get("life", 0.0)) <= 0.0:
			continue
		var ratio: float = float(orb.get("life", 0.0)) / maxf(0.1, float(orb.get("max_life", 1.0)))
		RTMistGuidePresentation.draw_edge_marker(game, camera, viewport, Vector2(orb.get("pos", Vector2.ZERO)), PALETTE_SUPPLY, ratio, ratio < 0.25)
