class_name RTBoss1Reach
extends RefCounted

## Velocidade e alcance das habilidades do Caranguejo (Boss 1) — 04/12.
##
## Pedido: as bolhas da devolucao (depois de parar o tempo) e tudo o que ele
## lanca andam mais rapido e cruzam o mapa inteiro, sem sumir por tempo ou por
## distancia do caranguejo antes de atravessar a arena.
##  - SPEED_MULT 1.5: bolhas de pressao, devolucao, mare, ondas do cerco e
##    onda temporal (esta ainda respeita o teto WAVE_MAX_SPEED que ja havia).
##    Bolhas: 256-319 -> 384-479 px/s (pressao) e 281-378 -> 422-567 px/s
##    (devolucao). A jogadora anda ~250 px/s: o dobro dela ainda deixa ver a
##    bolha sair do caranguejo e desviar no celular, como pede o lote.
##  - JET_SPEED_MULT 1.4: o jato d'agua ja era o mais rapido (640 px/s); a
##    1.5 passaria de 950 px/s, rapido demais para a mira telegrafada de
##    0,32 s. Fica em 896 px/s.
##  - Alcance: vida = diagonal do WORLD_SIZE (+ margem) pela velocidade, com
##    folga para auras que desaceleram o mundo. Quem encerra a bolha e a borda
##    do mapa (cull_bubble), nao mais um relogio de 2,7 s nem raio de 1250 px.
##  - Desempenho: no maximo BUBBLE_CAP bolhas do caranguejo vivas; passou
##    disso, as mais antigas saem antes de a nova entrar. A devolucao inteira
##    sao 54 bolhas (18 rajadas x 3), entao o teto so corta pressao + devolucao
##    juntas.
## Telegrafo, dano e fisica do corpo (investida, pinca) nao mudam. As balas
## inimigas nunca colidiram com parede/obstaculo; continua igual.

const SPEED_MULT := 1.5
const JET_SPEED_MULT := 1.4
## Velocidade base das balas inimigas em _update_enemy_bullets (x speed_mult).
const BULLET_BASE_SPEED := 210.0
const WORLD_MARGIN := 140.0
const BUBBLE_TYPE := "boss_pressure_bubble"
const BUBBLE_CAP := 72
const LIFE_SLACK := 2.0
## Mare do caranguejo: antes 4,2 s para cruzar o mapa.
const TIDE_BASE_DURATION := 4.2
## Folga do fim das ondas do cerco alem do canto mais distante.
const STAGE_WAVE_EDGE_SLACK := 60.0


static func world_reach(world_size: Vector2) -> float:
	return world_size.length() + WORLD_MARGIN


static func tide_duration() -> float:
	return TIDE_BASE_DURATION / SPEED_MULT


## Vida que cobre a diagonal inteira na velocidade final da bolha.
static func bubble_life(world_size: Vector2, final_speed_mult: float) -> float:
	return world_reach(world_size) / (BULLET_BASE_SPEED * maxf(0.05, final_speed_mult)) * LIFE_SLACK


static func far_corner_distance(origin: Vector2, world_size: Vector2) -> float:
	var best := 0.0
	for corner in [Vector2.ZERO, Vector2(world_size.x, 0.0), Vector2(0.0, world_size.y), world_size]:
		best = maxf(best, origin.distance_to(corner))
	return best


static func outside_world(pos: Vector2, world_size: Vector2, margin: float = WORLD_MARGIN) -> bool:
	return pos.x < -margin or pos.y < -margin or pos.x > world_size.x + margin or pos.y > world_size.y + margin


## Bolha nova do caranguejo. `speed_mult` e o do ataque (antes da aceleracao).
static func make_bubble(origin: Vector2, dir: Vector2, damage: float, speed_mult: float, radius: float, phase: float, world_size: Vector2) -> Dictionary:
	var final_mult: float = speed_mult * SPEED_MULT
	return {
		"pos": origin,
		"dir": dir.normalized(),
		"life": bubble_life(world_size, final_mult),
		"damage": damage,
		"phase": phase,
		"type": BUBBLE_TYPE,
		"speed_mult": final_mult,
		"radius": radius
	}


## Abre espaco para `incoming` bolhas novas tirando as mais antigas.
static func enforce_bubble_cap(bullets: Array, incoming: int = 1, cap: int = BUBBLE_CAP) -> int:
	var count := 0
	for bullet in bullets:
		if String(Dictionary(bullet).get("type", "")) == BUBBLE_TYPE:
			count += 1
	var excess: int = count + incoming - cap
	var removed := 0
	var i := 0
	while excess > 0 and i < bullets.size():
		if String(Dictionary(bullets[i]).get("type", "")) == BUBBLE_TYPE:
			bullets.remove_at(i)
			excess -= 1
			removed += 1
			continue
		i += 1
	return removed


## Bolha que ja saiu do mapa cruzou a arena: acaba.
static func cull_bubble(bullet: Dictionary, world_size: Vector2) -> void:
	if String(bullet.get("type", "")) == BUBBLE_TYPE and outside_world(Vector2(bullet.get("pos", Vector2.ZERO)), world_size):
		bullet["life"] = 0.0


## Mare varrida: a linha passou pela jogadora entre um quadro e outro (a mare
## mais rapida pulava a faixa de 42 px em quadro lento no celular).
static func tide_crossed(previous_line: float, line: float, coord: float, half_width: float) -> bool:
	return coord >= minf(previous_line, line) - half_width and coord <= maxf(previous_line, line) + half_width


## Onda do cerco viva ate passar do canto mais distante do mapa.
static func stage_wave_alive(wave: Dictionary, world_size: Vector2) -> bool:
	var reach: float = far_corner_distance(Vector2(wave.get("pos", Vector2.ZERO)), world_size) + float(wave.get("width", 20.0)) + STAGE_WAVE_EDGE_SLACK
	if float(wave.get("radius", 0.0)) >= reach:
		return false
	var speed: float = maxf(1.0, float(wave.get("speed", 1.0)))
	return float(wave.get("age", 0.0)) < float(wave.get("warning", 0.0)) + reach / speed + 1.0
