class_name RTBargainCapsuleBalance
extends RefCounted

## Resistencia das capsulas da Barganha. Antes a vida era fixa (170) e o dano dos
## inimigos crescia a run inteira: a partir de certo ponto um golpe so quebrava a
## capsula. Agora:
## - a vida acompanha o golpe tipico dos inimigos NO MOMENTO em que ela cai
##   (qualquer curva de dano, linear ou exponencial, mantem o mesmo numero de
##   golpes para quebrar);
## - um escudo rigido absorve a maior parte de cada golpe, mas perde uma fatia
##   fixa a cada hit, entao enxame de golpes fracos tambem o derruba.

## Golpes tipicos que a vida (sem escudo) aguenta. 02/12: 6 -> 12 (com o
## escudo, ~9 -> ~17 golpes por capsula): a horda inteira larga o jogador e
## mira as capsulas, e com 6 elas morriam antes de ele chegar perto.
const HITS_TO_BREAK_HP := 12.0
## Escudo inicial em relacao a vida maxima.
const SHIELD_RATIO := 1.0
## Fracao do golpe que o escudo segura enquanto existe.
const SHIELD_ABSORB := 0.8
## Fatia do escudo maximo que cada golpe arranca, alem do que absorveu.
const SHIELD_DECAY_PER_HIT := 0.09
## Intervalo entre golpes de contato de um mesmo inimigo na capsula (no
## jogador continua 0,55 s).
const CONTACT_HIT_CD := 1.0
## 02/12 (missao "estabilizar a fenda"): as capsulas caiam em volta do CENTRO
## do mapa de 3200x2250 (media de 958 px do jogador, so 13% a ate 500 px) e a
## missao pedia 10. Agora caem num anel em volta do jogador, no mesmo campo de
## visao, e enquanto a missao esta aberta o evento volta mais cedo.
const NEAR_RING_MIN := 170.0
const NEAR_RING_MAX := 300.0
## Intervalo entre sorteios com a missao aberta (fora dela vale o do runtime).
const MISSION_CHECK_INTERVAL_MIN := 60.0
const MISSION_CHECK_INTERVAL_MAX := 90.0

## Quantos inimigos amostrar para estimar o golpe tipico.
const REFERENCE_SAMPLE := 24
## Percentil do golpe amostrado (ignora o elite isolado de dano absurdo).
const REFERENCE_PERCENTILE := 0.75


## Golpe tipico atual dos inimigos vivos (0 quando nao ha ninguem para amostrar).
static func reference_hit(game: Node) -> float:
	var hits: Array[float] = []
	for enemy_value in game.enemies:
		if hits.size() >= REFERENCE_SAMPLE:
			break
		var enemy: Dictionary = enemy_value
		if String(enemy.get("type", "")) == "boss" or float(enemy.get("hp", 0.0)) <= 0.0:
			continue
		hits.append(float(game._enemy_damage(enemy)))
	if hits.is_empty():
		return 0.0
	hits.sort()
	return hits[int(floor(REFERENCE_PERCENTILE * float(hits.size() - 1)))]


static func max_hp(base_hp: float, party_mult: float, ref_hit: float) -> float:
	return maxf(60.0, maxf(base_hp, ref_hit * HITS_TO_BREAK_HP) * party_mult)


static func shield_for(hp_max: float) -> float:
	return hp_max * SHIELD_RATIO


## Aplica um golpe na capsula: o escudo absorve e decai, o resto vai para a
## vida. Devolve a vida efetivamente perdida.
static func apply_hit(capsule: Dictionary, amount: float) -> float:
	var hit: float = maxf(1.0, amount)
	var shield: float = float(capsule.get("shield", 0.0))
	var to_hp: float = hit
	if shield > 0.0:
		var absorbed: float = minf(shield, hit * SHIELD_ABSORB)
		to_hp = hit - absorbed
		var decay: float = float(capsule.get("shield_max", shield)) * SHIELD_DECAY_PER_HIT
		capsule["shield"] = maxf(0.0, shield - absorbed - decay)
		capsule["shield_flash"] = 0.22
	var hp_before: float = float(capsule.get("hp", 0.0))
	capsule["hp"] = maxf(0.0, hp_before - to_hp)
	return hp_before - float(capsule["hp"])


## Onde cai uma capsula. Solo: anel perto do jogador (centro do campo de
## visao). Multiplayer: sem um jogador "dono", segue o anel perto do centro.
static func spawn_position(game: Node) -> Vector2:
	var margin: Vector2 = game.BARGAIN_CAPSULE_SAFE_MARGIN
	var world: Vector2 = game.WORLD_SIZE
	var anchor: Vector2 = world * 0.5 if bool(game.is_multiplayer) else Vector2(game.player_pos)
	var angle: float = game.rng.randf_range(0.0, TAU)
	var radius: float = game.rng.randf_range(NEAR_RING_MIN, NEAR_RING_MAX)
	if bool(game.is_multiplayer):
		radius = game.rng.randf_range(180.0, 520.0)
	return (anchor + Vector2.from_angle(angle) * radius).clamp(margin, world - margin)


## Segundos ate o proximo sorteio do evento.
static func next_check_delay(game: Node) -> float:
	if not bool(game.is_multiplayer) and game._merchant_npc().mission_active():
		return game.rng.randf_range(MISSION_CHECK_INTERVAL_MIN, MISSION_CHECK_INTERVAL_MAX)
	return game.rng.randf_range(game.BARGAIN_CAPSULE_CHECK_INTERVAL_MIN, game.BARGAIN_CAPSULE_CHECK_INTERVAL_MAX)
