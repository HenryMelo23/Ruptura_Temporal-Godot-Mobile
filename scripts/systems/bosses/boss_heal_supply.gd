class_name RTBossHealSupply
extends RefCounted

## Orbes de cura na luta contra o boss (lote 03/12).
##
## De tempos em tempos cai um orbe FORA da tela; o jogador decide se larga a
## pressao do boss para ir buscar. Limites para nao trivializar a luta:
## - no maximo MAX_ACTIVE orbe de luta por vez e MAX_PER_FIGHT por luta;
## - so cai se alguem estiver abaixo de HP_GATE_RATIO (solo) e cura uma fracao da
##   vida QUE FALTA (cura pouco quem esta quase cheio);
## - some em LIFE segundos (seta de borda mostra o tempo que resta).
## Roda so na autoridade do mundo; o orbe usa o caminho normal de gameplay orb
## (RPC de spawn/coleta), entao clientes ja recebem.

const KIND := "heal"
const FLAG := "boss_supply"
const FIRST_DELAY := 16.0
const INTERVAL_MIN := 24.0
const INTERVAL_MAX := 34.0
const RETRY_DELAY := 4.0
const MAX_ACTIVE := 1
const MAX_PER_FIGHT := 5
const LIFE := 15.0
const HEAL_FRACTION := 0.30
const HP_GATE_RATIO := 0.9
## Intervalo maior que isso entre dois updates = luta nova.
const NEW_FIGHT_GAP := 1.0
## Evita jogar o orbe em cima do boss: gira o sorteio para longe dele.
const BOSS_AVOID_DOT := 0.55
const PREFERRED_DISTANCE := 900.0

var timer := FIRST_DELAY
var dropped := 0
var _last_update_time := -INF


func reset() -> void:
	timer = FIRST_DELAY
	dropped = 0


func active_count(game: Node) -> int:
	var count := 0
	for orb in game.heal_orbs:
		if bool(Dictionary(orb).get(FLAG, false)) and float(Dictionary(orb).get("life", 0.0)) > 0.0:
			count += 1
	return count


## Chamado pela autoridade a cada frame da luta (core: bloco do `_update_boss`).
func update(game: Node, delta: float) -> void:
	var now: float = float(game.time_alive)
	if now - _last_update_time > NEW_FIGHT_GAP:
		reset()
	_last_update_time = now
	if game.is_dead or float(game.boss_hp) <= 0.0 or dropped >= MAX_PER_FIGHT:
		return
	timer -= delta
	if timer > 0.0:
		return
	if active_count(game) >= MAX_ACTIVE or not _someone_hurt(game):
		timer = RETRY_DELAY
		return
	if drop(game).is_empty():
		timer = RETRY_DELAY
		return
	timer = game.rng.randf_range(INTERVAL_MIN, INTERVAL_MAX)


func drop(game: Node) -> Dictionary:
	var pos := pick_position(game)
	var orb: Dictionary = game._spawn_gameplay_orb(KIND, pos, {"fraction": HEAL_FRACTION, FLAG: true}, 0, LIFE)
	if orb.is_empty():
		return orb
	dropped += 1
	game.get_node("/root/AudioManager").play_sfx_at("ui_manifest_switch", Vector2(orb.get("pos", pos)), 0.02, 0.55, 1.45)
	game._add_text("ORBE DE CURA CAIU", Vector2(game.player_pos) + Vector2(0.0, -96.0), Color(0.42, 1.0, 0.56), 1.2, 17)
	return orb


func pick_position(game: Node) -> Vector2:
	var angle: float = game.rng.randf_range(0.0, TAU)
	var dir := Vector2.from_angle(angle)
	var to_boss: Vector2 = Vector2(game.boss_pos) - Vector2(game.player_pos)
	if to_boss.length_squared() > 1.0 and dir.dot(to_boss.normalized()) > BOSS_AVOID_DOT:
		dir = -dir
	return RTOffscreenSpawnPolicy.resolve(game, Vector2(game.player_pos) + dir * PREFERRED_DISTANCE, 16.0)


func _someone_hurt(game: Node) -> bool:
	for target in game._combat_targets():
		var data: Dictionary = target
		if float(data.get("hp", 0.0)) < float(data.get("hp_max", 1.0)) * HP_GATE_RATIO:
			return true
	return false
