class_name RTBossInterferenceRewards
extends RefCounted

## Recompensa do dobro de inimigos (02/12). Depois que o chefe morre com a
## interferencia ativa, a fase gera o dobro de inimigos ate a saida. O risco
## dobra; a recompensa acompanha:
##  - cada abate tem chance de soltar um CRISTAL bonus (o losango ciano grande,
##    valendo o mesmo que os pontos do abate), mais chance nos especiais;
##  - com o chip Corruptor Mercantil (modo Drop), a chance de item por abate
##    sobe 50%.
## Como o dobro ja dobra os abates, a renda por minuto fica ~2,6x (pontos) e
## ~3x (itens) para 2x de inimigos na tela: um pouco acima do risco, que e o
## que paga ficar na fase depois do chefe.
##
## Autoridade: o cristal so nasce no mundo autoritativo (solo/host), pelo
## mesmo caminho dos pontos de abate (`_spawn_enemy_point_drop`).

const CRYSTAL_CHANCE_COMMON := 0.25
const CRYSTAL_CHANCE_SPECIAL := 0.5
## Valor do cristal bonus em relacao aos pontos do abate.
const CRYSTAL_VALUE_RATIO := 1.0
## Afasta o cristal do losango do abate (raio de fusao e 72 px).
const CRYSTAL_OFFSET := 84.0
const DROP_ITEM_MULT := 1.5

var game: Node = null
var interference = null
## Cristais bonus soltos nesta run (telemetria/teste).
var crystals_dropped := 0


func bind(p_game: Node, p_interference) -> void:
	game = p_game
	interference = p_interference


func reset() -> void:
	crystals_dropped = 0


func doubled() -> bool:
	return interference != null and int(interference.enemy_multiplier()) > 1


func crystal_chance(enemy: Dictionary) -> float:
	if not doubled():
		return 0.0
	return CRYSTAL_CHANCE_SPECIAL if game._is_uncommon_enemy(enemy) else CRYSTAL_CHANCE_COMMON


## Multiplicador da chance de item do modo Drop (1 = normal).
func drop_item_multiplier() -> float:
	return DROP_ITEM_MULT if doubled() else 1.0


## Gancho do abate, logo depois do losango de pontos. `forced_roll` (0..1)
## e so para testes.
func on_enemy_killed(enemy: Dictionary, pos: Vector2, gain: int, forced_roll: float = -1.0) -> bool:
	if game == null or gain <= 0 or bool(enemy.get("skip_rewards", false)):
		return false
	if bool(game.is_multiplayer) and not game._is_world_authority():
		return false
	var chance: float = crystal_chance(enemy)
	if chance <= 0.0:
		return false
	var roll: float = forced_roll if forced_roll >= 0.0 else game.rng.randf()
	if roll >= chance:
		return false
	var value: int = maxi(1, int(round(float(gain) * CRYSTAL_VALUE_RATIO)))
	var drop_pos: Vector2 = (pos + Vector2.from_angle(game.rng.randf_range(0.0, TAU)) * CRYSTAL_OFFSET).clamp(Vector2(40, 40), Vector2(game.WORLD_SIZE) - Vector2(40, 40))
	var orb: Dictionary = game._spawn_enemy_point_drop(drop_pos, value, {"large_prism_shard": true, "interference_bonus": true})
	if orb.is_empty():
		return false
	crystals_dropped += 1
	return true
