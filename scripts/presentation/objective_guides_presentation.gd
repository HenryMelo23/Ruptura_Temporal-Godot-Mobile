class_name RTObjectiveGuidesPresentation
extends RefCounted

## Setas de borda para objetivos que o jogador perde de vista (2026-11-27):
##  - Missão do Bússola (estabilizar a fenda): onde as cápsulas da Barganha
##    caíram, com a vida de cada uma no anel.
##  - Oficina do Mercador: a máquina de fusão quando há DNA de chefe guardado.
## Só lê estado; reaproveita o marcador de borda da névoa (MistGuidePresentation).

const MAX_CAPSULE_MARKERS := 3
const PALETTE_CAPSULE := {
	"haze": Color(1.0, 0.74, 0.2),
	"core": Color(1.0, 0.9, 0.5),
	"mote": Color(1.0, 0.95, 0.7),
	"label": "CÁPSULA",
}
const PALETTE_DNA := {
	"haze": Color(0.3, 1.0, 0.78),
	"core": Color(0.7, 1.0, 0.92),
	"mote": Color(0.86, 1.0, 0.96),
	"label": "MÁQUINA DE DNA",
}


## Cápsulas visíveis para a seta: anunciadas, caindo (aponta o ponto de queda)
## ou já no chão, enquanto a missão de estabilizar está aberta. Mais perto
## primeiro.
static func capsule_targets(game: Node2D) -> Array:
	var out: Array = []
	if not game._merchant_npc().mission_active():
		return out
	for value in game._bargain_capsules():
		var capsule: Dictionary = value
		var state: String = String(capsule.get("state", ""))
		if not state in [String(game.BARGAIN_CAPSULE_STATE_ACTIVE), String(game.BARGAIN_CAPSULE_STATE_FALLING), String(game.BARGAIN_CAPSULE_STATE_PREPARING)]:
			continue
		if state == String(game.BARGAIN_CAPSULE_STATE_ACTIVE) and float(capsule.get("hp", 0.0)) <= 0.0:
			continue
		out.append(capsule)
	var p: Vector2 = Vector2(game.player_pos)
	out.sort_custom(func(x, y): return p.distance_squared_to(capsule_world_pos(x, p)) < p.distance_squared_to(capsule_world_pos(y, p)))
	if out.size() > MAX_CAPSULE_MARKERS:
		out.resize(MAX_CAPSULE_MARKERS)
	return out


static func capsule_world_pos(capsule: Dictionary, fallback: Vector2) -> Vector2:
	if String(capsule.get("state", "")) == "active":
		return Vector2(capsule.get("pos", fallback))
	return Vector2(capsule.get("target_pos", capsule.get("pos", fallback)))


static func draw_capsule_markers(game: Node2D, camera: Vector2, viewport: Vector2) -> void:
	for capsule in capsule_targets(game):
		var hp_max: float = float(capsule.get("max_hp", capsule.get("hp_max", 0.0)))
		var ring: float = clampf(float(capsule.get("hp", 0.0)) / hp_max, 0.0, 1.0) if hp_max > 0.0 else -1.0
		RTMistGuidePresentation.draw_edge_marker(game, camera, viewport, capsule_world_pos(capsule, Vector2(game.player_pos)), PALETTE_CAPSULE, ring, ring >= 0.0 and ring < 0.35)


## Há DNA de chefe guardado e a tela de fusão não está aberta.
static func dna_machine_guide_visible(game: Node2D) -> bool:
	var dim: RTMerchantDimension = game._merchant_dimension()
	return dim.active and dim.dna.total_dna() > 0 and String(game.mode) != RTBossDnaFusionScreen.MODE


## Seta para a máquina: na borda quando fora da tela; quando ela aparece,
## uma seta pulsando em cima dela com "FUNDIR DNA".
static func draw_dna_machine_marker(game: Node2D, viewport: Vector2) -> void:
	if not dna_machine_guide_visible(game):
		return
	var camera: Vector2 = game._camera(viewport)
	var machine: Vector2 = RTBossDnaMachine.POS
	var screen: Vector2 = machine - camera
	var margin: float = RTMistGuidePresentation.EDGE_MARGIN
	if not Rect2(Vector2(margin, margin), viewport - Vector2(margin, margin) * 2.0).has_point(screen):
		RTMistGuidePresentation.draw_edge_marker(game, camera, viewport, machine, PALETTE_DNA)
		return
	if Vector2(game.player_pos).distance_to(machine) <= RTBossDnaMachine.USE_RADIUS:
		return
	var t: float = float(Time.get_ticks_msec()) * 0.001
	var bob: float = sin(t * 4.2) * 7.0
	var tip: Vector2 = screen + Vector2(0.0, -96.0 + bob)
	var core_color: Color = PALETTE_DNA["core"]
	game.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-15.0, -20.0), tip + Vector2(0.0, -12.0), tip + Vector2(15.0, -20.0)]), Color(core_color, 0.95))
	var count: int = game._merchant_dimension().dna.total_dna()
	game._draw_centered_outlined("FUNDIR DNA x%d" % count, tip + Vector2(0.0, -34.0), 15, Color(core_color, 0.98), Color(0.0, 0.04, 0.03, 0.9), 3)
