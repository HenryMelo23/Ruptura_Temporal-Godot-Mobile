class_name RTBoss3CloneBurst
extends RefCounted

## Clones do Miasma da Vida (Pai-Rato, variante 1) — 03/12.
## Antes o clone so absorvia o tiro ("ISCA DE MIASMA"). Agora, quando um tiro
## acerta um clone, ele se DESFAZ e solta uma EXPLOSAO EM LINHA na direcao do
## jogador mais proximo: 3 a 5 circulos no chao, avisados por WARN s (disco
## vermelho, anel que fecha como relogio e seta), que estouram em sequencia.
## Esquiva: sair de lado da linha. Quebrar todos os clones prende o Pai-Rato no
## lugar (ele so troca de posicao com clones vivos).
##
## So a autoridade roda dano. `bursts` vai no snapshot visual do boss
## (runtime_boss_visual_sync_controller) para as replicas desenharem.
## MULTIPLAYER (validacao adiada): mira o jogador mais proximo do clone (local
## ou remoto); dano remoto por _damage_remote_player_in_radius.

const WARN := 0.95
const BLAST_GAP := 0.08
const BLAST_STEP := 88.0
const BLAST_MIN := 3
const BLAST_MAX := 5
const BLAST_RADIUS := 62.0
const FLASH := 0.34
const DISSOLVE := 0.45
const DAMAGE_RATE := 0.06
const DAMAGE_FLAT := 30.0
const LIMIT := 6

## {origin, dir, count, t, hit_local_<i>, ...}
var bursts: Array = []


func reset() -> void:
	bursts.clear()


static func blast_center(burst: Dictionary, index: int) -> Vector2:
	return Vector2(burst["origin"]) + Vector2(burst["dir"]) * (BLAST_STEP * (float(index) + 0.65))


static func blast_time(index: int) -> float:
	return WARN + float(index) * BLAST_GAP


static func total_time(burst: Dictionary) -> float:
	return blast_time(int(burst.get("count", BLAST_MIN)) - 1) + FLASH


## Clone acertado: some do mapa e arma a explosao.
func on_clone_hit(core: Node, clone_pos: Vector2) -> void:
	var positions: Array = core.boss3_miasma_clone_positions
	for i in range(positions.size()):
		if Vector2(positions[i]).is_equal_approx(clone_pos):
			positions.remove_at(i)
			break
	var target: Vector2 = _nearest_target(core, clone_pos)
	var to_target: Vector2 = target - clone_pos
	var dir: Vector2 = to_target.normalized() if to_target.length() > 1.0 else Vector2.DOWN
	var count: int = clampi(int(ceil(to_target.length() / BLAST_STEP)), BLAST_MIN, BLAST_MAX)
	if bursts.size() >= LIMIT:
		bursts.pop_front()
	bursts.append({"origin": clone_pos, "dir": dir, "count": count, "t": 0.0, "fired": 0})
	core._add_text("CLONE ROMPIDO!", clone_pos + Vector2(0, -96), Color(1.0, 0.42, 0.22), 0.9, 20)
	core._play_sfx("boss_impact", 0.02, 0.46, 1.35)


static func _nearest_target(core: Node, from: Vector2) -> Vector2:
	var best: Vector2 = core.player_pos
	var best_d: float = INF
	for target_value in core._combat_targets():
		var pos: Vector2 = Vector2(Dictionary(target_value).get("pos", core.player_pos))
		var d: float = pos.distance_squared_to(from)
		if d < best_d:
			best_d = d
			best = pos
	return best


func update(core: Node, delta: float) -> void:
	if bursts.is_empty():
		return
	var authority: bool = core._is_world_authority()
	for burst in bursts:
		burst["t"] = float(burst["t"]) + delta
		var fired: int = int(burst.get("fired", 0))
		while fired < int(burst["count"]) and float(burst["t"]) >= blast_time(fired):
			if authority:
				_blast(core, burst, fired)
			fired += 1
		burst["fired"] = fired
	bursts = bursts.filter(func(b): return float(b["t"]) < total_time(b))


func _blast(core: Node, burst: Dictionary, index: int) -> void:
	var center: Vector2 = blast_center(burst, index)
	if core.player_pos.distance_to(center) <= BLAST_RADIUS + 14.0 and core._local_player_damageable_by_contact():
		core._damage_player(int(float(core.player_hp_max) * DAMAGE_RATE + DAMAGE_FLAT), "boss3_clone_burst")
	core._damage_remote_player_in_radius(center, BLAST_RADIUS + 14.0, int(float(core.net_player_hp_max) * DAMAGE_RATE + DAMAGE_FLAT), "boss3_clone_burst", burst, "remote_%d" % index)
	core._spawn_radial_particles(center, Color(0.72, 1.0, 0.2), 4 if bool(core.gfx_low_resource) else 9)
	core.screen_shake_timer = maxf(float(core.screen_shake_timer), 0.1)
	core.screen_shake_strength = maxf(float(core.screen_shake_strength), 4.0)
	if index == 0:
		core._play_sfx("boss_impact", 0.03, 0.62, 0.9)
