extends RefCounted
## Desafios de desbloqueio que precisam de contador proprio (04/12):
## - Parasitica: derrotar o Pai-Rato (chefe da dimensao 3);
## - Gravitante e Voraz: vencer o Capitao (chefe da dimensao 4, o Nexo Anfibio);
## - Prismatica: desviar de DODGE_TARGET disparos inimigos na Sapopeia (4)
##   numa mesma partida;
## - Impulsiva: STREAK_TARGET abates seguidos sem perder vida (dano zera so
##   a contagem; a partida continua valendo);
## - Avarenta: ter HOARD_TARGET pontos guardados de uma vez numa partida.
##
## Desvio = o projetil entra na faixa entre o raio de acerto e o raio de
## acerto + DODGE_MARGIN e depois sai dela (ou some) sem acertar a Geovana.
## Tiro que acerta fica marcado e nunca conta. A metrica "sapopeia_dodges"
## guarda o melhor da partida (max_mode), entao morrer nao apaga o recorde.

const PAI_RATO_PHASE := 3
const CAPITAO_PHASE := 4
const SAPOPEIA_PHASE := 4
const METRIC_PAI_RATO := "pai_rato_kills"
const METRIC_CAPITAO := "capitao_kills"
const METRIC_DODGES := "sapopeia_dodges"
## 20 desvios numa partida: os atiradores da Sapopeia disparam mirando a
## Geovana a cada 1,5-3,4 s (180 px/s, 6 s de vida), entao com 4-8 deles na
## tela chegam 1-5 tiros por segundo. Andando de lado, 20 passagens de raspao
## saem em 1-2 minutos de fase; e o meio da faixa pedida (15-25).
const DODGE_TARGET := 20
## Faixa de raspao alem do raio de acerto (34 px no tiro comum da Sapopeia):
## o tiro passa a ate ~82 px do centro dela sem tocar.
const DODGE_MARGIN := 48.0
const DODGE_TEXT_COLOR := Color(0.86, 0.62, 1.0)
const KEY_NEAR := "sapopeia_dodge_near"
const KEY_DONE := "sapopeia_dodge_done"
const METRIC_STREAK := "kill_streak_no_damage"
## 12 abates seguidos: a Impulsiva e o primeiro espectro (o jogo comeca sem
## nenhum), entao a meta e baixa. O Frenesi dela pede 5; 12 sao pouco mais de
## dois Frenesis. No comeco nasce um inimigo a cada 1,34 s e os comuns sao
## lentos: uns 20-30 s de jogo limpo na primeira partida.
const STREAK_TARGET := 12
const METRIC_HOARD := "points_held"
## 8.000 pontos guardados de uma vez. Um comum vale 20 x (1,35 + 0,19/min),
## e com ~55 abates/min a partida soma perto de 30 mil pontos ate o minuto 10.
## O item custa 500 e sobe 100 a cada compra (~1.300 depois de 8 compras),
## entao 8.000 sao 6 itens do meio da partida que ela deixa de comprar.
const HOARD_TARGET := 8000
## O saldo so vira progresso a cada HOARD_STEP pontos (menos eventos de sync).
const HOARD_STEP := 250

var run_dodges: int = 0
var kill_streak: int = 0
var best_streak: int = 0
var best_hoard: int = 0


func reset_run() -> void:
	run_dodges = 0
	kill_streak = 0
	best_streak = 0
	best_hoard = 0


## Abate confirmado da Geovana local. Abate de outro jogador nao conta.
func on_enemy_killed(core: Node, enemy: Dictionary) -> void:
	if int(enemy.get("killed_by_peer_id", core._mp_unique_id())) != core._mp_unique_id():
		return
	kill_streak += 1
	if kill_streak <= best_streak or bool(core.unlocked_spectrum_ids.get("impulsiva", false)):
		return
	best_streak = kill_streak
	core._set_card_unlock_progress_max(METRIC_STREAK, float(kill_streak))


## Ela perdeu vida (golpe depois de escudos, dano continuo ou atrasado):
## a sequencia recomeca. Vem de _track_player_damage.
func on_player_damaged() -> void:
	kill_streak = 0


## Saldo de pontos mudou. So o saldo atual conta: gastar na loja baixa.
func on_score_changed(core: Node) -> void:
	var held := int(core.score)
	if held < best_hoard + HOARD_STEP and held < HOARD_TARGET:
		return
	if held <= best_hoard or bool(core.unlocked_spectrum_ids.get("avarento", false)):
		return
	best_hoard = held
	core._set_card_unlock_progress_max(METRIC_HOARD, float(held))


## Chamado uma vez por chefe dissolvido, com o codigo da fase atual.
func on_boss_defeated(core: Node, phase: int) -> void:
	var metric := ""
	if phase == PAI_RATO_PHASE:
		metric = METRIC_PAI_RATO
	elif phase == CAPITAO_PHASE:
		metric = METRIC_CAPITAO
	if metric == "":
		return
	if core.is_multiplayer and core._is_world_authority():
		core._confirm_card_unlock_progress_for_active_players(metric, 1.0, false)
	else:
		core._add_card_unlock_progress(metric, 1.0)


## Um passo de um projetil inimigo, depois de mover e antes de resolver o
## acerto. `hit` diz se o projetil acerta a Geovana neste quadro.
func observe_bullet(core: Node, bullet: Dictionary, previous_pos: Vector2, hit_radius: float, hit: bool) -> void:
	if bool(bullet.get(KEY_DONE, false)) or int(core.current_phase) != SAPOPEIA_PHASE:
		return
	if hit:
		bullet[KEY_DONE] = true
		return
	if bool(core.is_dead):
		return
	var player_pos: Vector2 = core.player_pos
	var near_radius := hit_radius + DODGE_MARGIN
	var current_pos := Vector2(bullet.get("pos", previous_pos))
	var current_dist := current_pos.distance_to(player_pos)
	if not bool(bullet.get(KEY_NEAR, false)):
		# Tiro rapido pode cruzar a faixa num quadro so: mede o segmento.
		var closest := Geometry2D.get_closest_point_to_segment(player_pos, previous_pos, current_pos)
		var segment_dist := closest.distance_to(player_pos)
		if segment_dist <= near_radius and segment_dist > hit_radius:
			bullet[KEY_NEAR] = true
	if not bool(bullet.get(KEY_NEAR, false)):
		return
	if current_dist > near_radius or float(bullet.get("life", 1.0)) <= 0.0:
		bullet[KEY_DONE] = true
		_register_dodge(core)


func _register_dodge(core: Node) -> void:
	run_dodges += 1
	if bool(core.unlocked_manifestation_ids.get("prismatica", false)):
		return
	core._set_card_unlock_progress_max(METRIC_DODGES, float(run_dodges))
	if run_dodges <= DODGE_TARGET:
		core._add_text("DESVIO %d/%d" % [run_dodges, DODGE_TARGET], core.player_pos + Vector2(0, -92), DODGE_TEXT_COLOR, 0.6, 15)
