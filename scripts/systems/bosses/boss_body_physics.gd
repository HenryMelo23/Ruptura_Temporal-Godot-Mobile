class_name RTBossBodyPhysics
extends RefCounted

## Corpo pesado dos bosses (03/12) — fases 1 a 4, 6 a 10 e a UMBRA.
##
## - O boss e uma ELIPSE solida (meia-largura, meia-altura e centro por fase,
##   medidos no sprite: tests/_probe_boss_body/ e o quadro de conferencia
##   .agent_logs/gifs/boss_body_dec03_overlay.png). A Geovana nao atravessa nem
##   empurra: ele e muito mais pesado, entao ela desliza pela borda (mesma
##   ideia dos objetos pesados da oficina do Mercador). A elipse acompanha a
##   silhueta para ela nao sumir atras do sprite, que e desenhado por cima.
## - Se o boss chega em cima dela (pouso de salto, investida, teleporte, saida
##   do chao), ela e CUSPIDA: sai rapido para a direcao livre mais proxima,
##   respeitando a borda do mundo e os props solidos (_clamp_player_world).
## - Corpo "desligado" quando ele esta no ar, escondido, entrando, morrendo ou
##   segurando a jogadora num golpe proprio (agarrao do Caranguejo etc.).
## - O dano de contato dos bosses usa `touching` (a mesma borda + folga).
##
## Cada peer resolve so o proprio jogador contra o boss_pos replicado: no
## multiplayer (e no co-op local) os dois jogadores ficam cobertos sem RPC.
## O sprite do boss e desenhado depois dos jogadores (combat_effects_presentation).

const PLAYER_RADIUS := 20.0
## Corpo por fase: Vector2(meia-largura, meia-altura) e centro relativo a boss_pos.
const BODY_EXTENTS := {
	1: Vector2(135, 85), 2: Vector2(52, 62), 3: Vector2(62, 80), 4: Vector2(70, 75),
	5: Vector2(46, 60), 6: Vector2(120, 110), 7: Vector2(80, 90), 8: Vector2(170, 115),
	9: Vector2(120, 95), 10: Vector2(150, 75),
}
const BODY_OFFSET := {
	1: Vector2(0, 40), 3: Vector2(0, 20), 4: Vector2(0, 10), 5: Vector2(0, -30),
	6: Vector2(0, 30), 7: Vector2(0, -10), 8: Vector2(0, 27), 9: Vector2(0, 55), 10: Vector2(0, -95),
}
## Folga do contato alem da borda (px).
const CONTACT_SLACK := 8.0
## Penetracao (fracao da borda) acima da qual ele "caiu em cima".
const SPIT_DEPTH := 0.45
## Deslocamento do boss num quadro que conta como chegada brusca.
const ARRIVAL_JUMP := 12.0
## Sai bem longe do corpo para nao ficar escondida atras do sprite.
const SPIT_CLEARANCE := 60.0
## Custo extra (rad) para cuspir "para tras" (para cima, atras do sprite que
## e desenhado por cima dela).
const SPIT_UP_PENALTY := 0.9
const SPIT_TIME := 0.22
const SPIT_DIRECTIONS := 16
## Acima disso (px) o sprite esta no ar: passa por cima.
const AIRBORNE_HOP := 40.0

var last_boss_pos: Vector2 = Vector2.INF
var was_solid: bool = false
var spit_t: float = -1.0
var spit_from: Vector2 = Vector2.ZERO
var spit_to: Vector2 = Vector2.ZERO
## Contadores para smokes/telemetria.
var spits: int = 0
var slides: int = 0


func reset() -> void:
	last_boss_pos = Vector2.INF
	was_solid = false
	spit_t = -1.0


static func extents(phase: int) -> Vector2:
	return Vector2(BODY_EXTENTS.get(phase, Vector2.ZERO))


static func has_body(phase: int) -> bool:
	return extents(phase).x > 0.0


static func body_center(core: Node) -> Vector2:
	return Vector2(core.boss_pos) + Vector2(BODY_OFFSET.get(int(core.current_phase), Vector2.ZERO))


## Elipse que o CENTRO da jogadora nao cruza (corpo + raio dela + extra).
static func _reach(core: Node, extra: float = 0.0) -> Vector2:
	return extents(int(core.current_phase)) + Vector2.ONE * (PLAYER_RADIUS + extra)


## < 1 dentro da elipse de bloqueio, 1 na borda.
static func norm_distance(core: Node, pos: Vector2, extra: float = 0.0) -> float:
	var r: Vector2 = _reach(core, extra)
	if r.x <= 0.0 or r.y <= 0.0:
		return INF
	var d: Vector2 = pos - body_center(core)
	return Vector2(d.x / r.x, d.y / r.y).length()


## Ponto da borda na direcao `dir` (unitaria) a partir do centro.
static func edge_point(core: Node, dir: Vector2, extra: float = 0.0) -> Vector2:
	var r: Vector2 = _reach(core, extra)
	var k: float = 1.0 / maxf(0.0001, Vector2(dir.x / r.x, dir.y / r.y).length())
	return body_center(core) + dir * k


## Raio medio da borda (para quem precisa de um numero so: rede, Apolo).
static func min_distance(core: Node) -> float:
	var r: Vector2 = _reach(core)
	return (r.x + r.y) * 0.5


static func contact_reach(core: Node) -> float:
	var r: Vector2 = _reach(core, CONTACT_SLACK)
	return maxf(r.x, r.y)


## Encostou no corpo (borda + folga). Usado pelo dano de contato dos bosses.
static func touching(core: Node, pos: Vector2, extra: float = CONTACT_SLACK) -> bool:
	return has_body(int(core.current_phase)) and norm_distance(core, pos, extra) <= 1.0


## O corpo do boss bloqueia agora? (no chao, visivel, sem golpe que segure a jogadora)
static func solid(core: Node) -> bool:
	var phase: int = int(core.current_phase)
	if not has_body(phase) or not bool(core.boss_active) or float(core.boss_hp) <= 0.0 or bool(core.boss_dead):
		return false
	if float(core.boss_entry_timer) > 0.0:
		return false
	if Vector2(core.boss_pos).y - Vector2(core._boss_draw_position()).y > AIRBORNE_HOP:
		return false
	match phase:
		1:
			if not core.boss1_rewind_sequence.is_empty():
				return false
			for a in core.boss_attacks:
				if String(a.get("kind", "")) == "rush" and ["dash", "grab", "throw"].has(String(a.get("state", ""))):
					return false
		2:
			if float(core.boss2_ultimate_timer) > 0.0 and float(core._boss2_motion().fog_reveal_at(core.boss_pos)) < 0.5:
				return false
		3:
			if core._boss3_miasma_qte_active():
				return false
		5:
			if core._umbra_miasma_hides_boss_bar():
				return false
		6:
			if bool(core.boss6_relocating):
				return false
		7:
			if bool(core.boss7_core_active) or float(core._boss7_motion().altitude) > 0.35:
				return false
		8:
			if String(core.boss8_controller.mode) == "entry":
				return false
		9:
			if String(core.boss9_controller.mode) == "ceiling" or float(core.boss9_controller.height) > 20.0:
				return false
		10:
			if float(core.boss10_controller.height) > 20.0:
				return false
	return true


static func _player_free(core: Node) -> bool:
	if String(core.mode) != "game" or bool(core.is_dead) or float(core.player_hp) <= 0.0:
		return false
	if core.lacerante_execution.is_active() or not core._active_lacerante_secondary().is_empty():
		return false
	if core.rift_transition != null and core.rift_transition.locks_player():
		return false
	if core.merchant_dimension != null and core.merchant_dimension.active:
		return false
	return true


func update(core: Node, delta: float) -> void:
	var is_solid: bool = solid(core) and _player_free(core)
	var boss: Vector2 = Vector2(core.boss_pos)
	var jumped: bool = last_boss_pos != Vector2.INF and boss.distance_to(last_boss_pos) > ARRIVAL_JUMP
	var landed: bool = is_solid and not was_solid
	last_boss_pos = boss
	was_solid = is_solid
	if spit_t >= 0.0:
		_advance_spit(core, delta)
		return
	if not is_solid:
		return
	var center: Vector2 = body_center(core)
	var pos: Vector2 = core.player_pos
	var n: float = norm_distance(core, pos)
	if n >= 1.0:
		return
	if landed or jumped or n < 1.0 - SPIT_DEPTH:
		_start_spit(core, center)
		return
	var resolved: Vector2 = core._clamp_player_world(edge_point(core, (pos - center).normalized()))
	if norm_distance(core, resolved) < 0.97:
		# Prensada entre o boss e uma parede/prop: cospe para o lado livre.
		_start_spit(core, center)
		return
	core.player_pos = resolved
	slides += 1


## Direcao livre mais proxima da posicao atual (fora do corpo, sem parede).
static func free_exit(core: Node, center: Vector2) -> Vector2:
	var pos: Vector2 = core.player_pos
	var preferred: Vector2 = pos - center
	if preferred.length() < 4.0:
		preferred = -Vector2(core.last_facing) if Vector2(core.last_facing).length() > 0.1 else Vector2.DOWN
	var base: float = preferred.angle()
	var best: Vector2 = Vector2.INF
	var best_cost: float = INF
	for i in range(SPIT_DIRECTIONS):
		var angle: float = base + TAU * float(i) / float(SPIT_DIRECTIONS)
		var candidate: Vector2 = edge_point(core, Vector2.from_angle(angle), SPIT_CLEARANCE)
		var resolved: Vector2 = core._clamp_player_world(candidate)
		if resolved.distance_to(candidate) > 6.0 or norm_distance(core, resolved) < 1.0:
			continue
		var cost: float = absf(wrapf(angle - base, -PI, PI)) + maxf(0.0, -sin(angle)) * SPIT_UP_PENALTY + pos.distance_to(resolved) * 0.0015
		if cost < best_cost:
			best_cost = cost
			best = resolved
	if best == Vector2.INF:
		# Tudo bloqueado (canto apertado): sai pelo lado preferido mesmo assim.
		best = core._clamp_player_world(edge_point(core, preferred.normalized(), SPIT_CLEARANCE))
	return best


func _start_spit(core: Node, center: Vector2) -> void:
	spit_from = core.player_pos
	spit_to = free_exit(core, center)
	spit_t = 0.0
	spits += 1
	core._spawn_radial_particles(spit_from, Color(0.86, 0.78, 0.62), 5 if bool(core.gfx_low_resource) else 10)
	core.screen_shake_timer = maxf(float(core.screen_shake_timer), 0.12)
	core.screen_shake_strength = maxf(float(core.screen_shake_strength), 5.0)
	core._vibrate(60, 0.3)


func _advance_spit(core: Node, delta: float) -> void:
	spit_t += delta
	var k: float = clampf(spit_t / SPIT_TIME, 0.0, 1.0)
	var eased: float = 1.0 - pow(1.0 - k, 3.0)
	core.player_pos = core._clamp_player_world(spit_from.lerp(spit_to, eased))
	if k >= 1.0:
		spit_t = -1.0


func spitting() -> bool:
	return spit_t >= 0.0
