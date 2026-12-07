class_name RTMerchantDimension
extends RefCounted

## A Fenda do Mercador virou um lugar: uma dimensao pequena e instavel onde o
## Mercador conserta o teleportador dele. A Geovana entra pela fenda, corre ate
## a bancada e troca essencia por cartas enquanto o portal aguenta.
##
## Nao e um modo de UI: o mundo continua rodando (ela anda, a camera segue), so
## que sem horda e com o mapa trocado. A loja antiga abre ao falar com ele.
##
## MULTIPLAYER: todos entram juntos (a propria fenda ja avisa os outros antes
## de abrir). O tempo vale para a sala inteira e usa o orcamento do jogador que
## tem mais cartas para comprar. Ninguem sai sozinho: cada um toca a saida, e o
## portal so cospe o grupo quando todos tocarem. Se o tempo acabar com alguem
## fora da saida, a fenda confisca a essencia de todo mundo.

const WORLD_SIZE := Vector2(1500.0, 1050.0)
const MERCHANT_POS := Vector2(556.0, 586.0)
## A geringonca fica no centro; ele trabalha ao lado dela, sem ficar escondido.
const TELEPORTER_POS := Vector2(812.0, 496.0)
const PLAYER_ENTRY := Vector2(750.0, 798.0)
const EXIT_PORTAL_POS := Vector2(750.0, 975.0)
## Ela precisa chegar ao balcao para falar/abrir a loja (antes 132: abria de longe).
const TALK_RADIUS := 84.0
const EXIT_RADIUS := 86.0
const ENTRY_FADE := 0.55

## Fenda instavel: o jogador tem 8 s por carta que consegue pagar.
const SECONDS_PER_CARD := 8.0
## Quantas compras o orcamento de um jogador pode pagar, dentro destes limites.
const MIN_BUDGET_CARDS := 3
const MAX_BUDGET_CARDS := 12
## Piso: as 3 cartas da vitrine, mesmo sem essencia para todas.
const MIN_SECONDS := 24.0
const WARN_SECONDS := 10.0
## A partir daqui a contagem regressiva grande aparece na tela.
const COUNTDOWN_SECONDS := 15.0
## Cada DNA de chefe ainda nao fundido na entrada da +15 s no relogio da
## oficina: tempo de ir ate a maquina de fusao sem perder a loja.
const DNA_BONUS_SECONDS := 15.0
## 02/12: cada reroll gasto (gratis ou pago) na bancada da +4 s no relogio da
## oficina, ate +20 s por visita (5 rerolls). Trocar a vitrine custa tempo de
## leitura; o teto impede esticar a fenda so rolando cartas.
const REROLL_BONUS_SECONDS := 4.0
const REROLL_BONUS_MAX_SECONDS := 20.0
const COLLAPSE_TIME := 1.4

var core: Node = null
## Estado da fase guardado enquanto ela esta na dimensao.
var saved: Dictionary = {}
var active := false
var timer := 0.0
var limit := 0.0
var collapsing := 0.0
## Segundos de run passados aqui dentro. Na oficina o tempo nao corre: o
## relogio da partida (core._run_clock) e as agendas da fase descontam isso.
var frozen_run_seconds := 0.0
## Bonus de DNA aplicado nesta visita (o HUD mostra; o limite ja inclui).
var dna_bonus := 0.0
## Bonus de reroll ja somado nesta visita (o limite ja inclui).
var reroll_bonus := 0.0
var entry_age := 0.0
var talked_this_visit := false
## A bancada so reabre depois que ela se afasta: senao a loja colaria nela.
var counter_armed := true
## Quanto o mercador ficou devendo (pontos confiscados na ultima expulsao).
var confiscated := 0
## Quantas vezes a fenda ja colapsou: o id do evento de pontos precisa ser
## unico, senao a segunda expulsao da run seria descartada como repetida.
var collapses := 0
## ------------------------------------------------------------ multiplayer
## Este jogador ja encostou no portal de saida e espera os companheiros.
var mp_ready := false
## Companheiros que ja avisaram que estao na saida, por peer: contar peers
## distintos e o que faz a regra valer para 3 jogadores, nao so para 2.
var mp_ready_peers: Dictionary = {}
## Maior orcamento anunciado na sala, em cartas.
var mp_budget_cards := 0
## Algum companheiro ja entregou as pecas: a fenda vale estavel para a sala
## inteira, senao o relogio correria so para metade dos jogadores.
var mp_room_stable := false
var mp_last_second_announced := -1
## Fisica local da oficina: objetos pesados (solidos) e o proprio Mercador.
var physics := RTMerchantWorkshopPhysics.new()
## Rede do Petro: DNA dos chefes, a maquina do canto e a tela de fusao.
var dna := RTBossDnaController.new()
var machine := RTBossDnaMachine.new()
var fusion_screen := RTBossDnaFusionScreen.new()
## Servicos da oficina (03/12): cofre de emprestimo, barril de orbes de vida
## e a balanca com a tabela de atributos.
var loan := RTMerchantLoan.new()
var vitality := RTMerchantVitalityBarrel.new()
var stats_board := RTMerchantStatsBoard.new()
## Bau raro a cada 4 fases completadas (04/12).
var chest := RTMerchantRareChest.new()


func configure(runtime_core: Node) -> void:
	core = runtime_core
	dna.configure(runtime_core)
	machine.configure(runtime_core)
	fusion_screen.configure(runtime_core)
	loan.configure(runtime_core)
	vitality.configure(runtime_core)
	stats_board.configure(runtime_core)
	chest.configure(runtime_core)


## ------------------------------------------- guarda do mundo da fase
## A oficina e uma sala segura: com ela ativa NADA da fase atualiza, nasce,
## atira, desenha no chao dela ou causa dano (horda, Arauto, Larapio,
## Supremos, chefes, eventos, hazards, fragmento). O core consulta so isto.
func seals_phase_world() -> bool:
	return active


## Vazamentos removidos no fim do quadro (deve ficar 0; os testes cobram).
var world_leaks := 0
var leak_sources: Dictionary = {}


## Fim de cada quadro na oficina: qualquer inimigo ou projetil inimigo que
## tenha escapado da suspensao e removido e contado por origem.
func enforce_seal() -> void:
	if not active or core == null:
		return
	for entry in core.enemies:
		_note_leak("enemy:" + String(Dictionary(entry).get("type", "?")))
	for entry in core.enemy_bullets:
		_note_leak("bullet:" + String(Dictionary(entry).get("source", "?")))
	core.enemies.clear()
	core.enemy_bullets.clear()


func _note_leak(source: String) -> void:
	world_leaks += 1
	leak_sources[source] = int(leak_sources.get(source, 0)) + 1


## Sinal de "minha fenda esta estavel" dentro do pacote de orcamento.
const BUDGET_STABLE := -1


func stable() -> bool:
	if core == null:
		return false
	return core._merchant_npc().mission_complete() or mp_room_stable


## O relogio da fenda esta correndo agora (mesma regra de update()). Fora
## dele (conversa, fenda estavel, cena de entrada/saida) nada que dependa de
## tempo na oficina deve render, ex.: a Analise parada da Racional.
func clock_running() -> bool:
	if not active or core == null or stable() or collapsing > 0.0:
		return false
	if core._dialogue().busy() or core._rift_transition().busy_in_dimension() or loan.busy():
		return false
	return true


func remaining() -> float:
	return maxf(0.0, limit - timer)


func urgent() -> bool:
	return active and not stable() and remaining() <= WARN_SECONDS


## Janela da contagem regressiva grande, com aviso para ir para a saida.
func counting_down() -> bool:
	return active and not stable() and remaining() <= COUNTDOWN_SECONDS


func multiplayer_room() -> bool:
	return core != null and core.is_multiplayer


## Quantos ja estao na saida, contando este jogador.
func mp_ready_total() -> int:
	return mp_ready_peers.size() + (1 if mp_ready else 0)


## Quantos companheiros ainda faltam tocar na saida (0 = pode sair).
func mp_waiting_count() -> int:
	if not multiplayer_room():
		return 0
	var expected: int = maxi(1, int(core.shop_mp_expected_count))
	return maxi(0, expected - maxi(mp_ready_total(), int(core.shop_mp_ready_count)))


## Companheiro avisou que chegou na saida.
func on_remote_exit_ready(peer_id: int) -> void:
	if not active or peer_id == 0:
		return
	mp_ready_peers[peer_id] = true


func mp_everyone_ready() -> bool:
	if not multiplayer_room():
		return true
	if not mp_ready:
		return false
	var expected: int = maxi(1, int(core.shop_mp_expected_count))
	# O servidor dedicado manda a contagem pronta; entre pares, somamos os
	# peers que avisaram. shop_mp_partner_ready sozinho nao serve: com tres
	# jogadores ele ficaria verdadeiro com um unico companheiro na saida.
	return mp_ready_total() >= expected or int(core.shop_mp_ready_count) >= expected


# ================================================================ entrada
## Quantas cartas a essencia deste jogador paga. E o que define o tempo dele.
func budget_cards() -> int:
	if core == null:
		return MIN_BUDGET_CARDS
	var price: int = maxi(1, int(core.card_cost))
	return clampi(int(core.score) / price, MIN_BUDGET_CARDS, MAX_BUDGET_CARDS)


func _limit_for(cards: int) -> float:
	return maxf(float(cards) * SECONDS_PER_CARD, MIN_SECONDS) + dna_bonus + reroll_bonus


## Gancho do reroll da loja: soma tempo na fenda enquanto o relogio corre.
## Devolve os segundos ganhos (0 fora da oficina, fenda estavel ou no teto).
func on_shop_reroll() -> float:
	if not active or core == null or stable():
		return 0.0
	var granted: float = minf(REROLL_BONUS_SECONDS, REROLL_BONUS_MAX_SECONDS - reroll_bonus)
	if granted <= 0.0:
		return 0.0
	reroll_bonus += granted
	limit += granted
	core._add_text("+%ds NA FENDA" % int(round(granted)), core.player_pos + Vector2(0, -132), Color(0.55, 0.95, 1.0), 1.0, 18)
	return granted


func reset_run() -> void:
	frozen_run_seconds = 0.0
	dna_bonus = 0.0
	dna.reset_run()
	loan.reset_run()
	vitality.reset_run()
	chest.reset_run()


## Relogio da partida (tempo de run sem a oficina): HUD, relatorio e escalada.
func run_clock() -> float:
	return maxf(0.0, float(core.time_alive) - frozen_run_seconds) if core != null else 0.0


## Gancho do _update_game: enquanto ela esta na oficina o relogio da run nao
## anda. time_alive continua (animacoes), mas o tempo da partida, a escalada
## por tempo de fase e as agendas da fase sao empurrados junto.
func hold_run_clock(delta: float) -> void:
	if not active or core == null or delta <= 0.0:
		return
	frozen_run_seconds += delta
	core.phase_started_at = float(core.phase_started_at) + delta
	core.next_larapio_spawn_time = float(core.next_larapio_spawn_time) + delta
	core.bargain_capsule_next_check_time = float(core.bargain_capsule_next_check_time) + delta
	if core.bargain_capsule_pending_discount.has("claim_deadline"):
		core.bargain_capsule_pending_discount["claim_deadline"] = float(core.bargain_capsule_pending_discount["claim_deadline"]) + delta


## Orcamento anunciado por um companheiro: a sala passa a usar o maior.
func on_remote_budget(cards: int) -> void:
	if cards == BUDGET_STABLE:
		mp_room_stable = true
		return
	var clamped: int = clampi(cards, MIN_BUDGET_CARDS, MAX_BUDGET_CARDS)
	if clamped <= mp_budget_cards:
		return
	mp_budget_cards = clamped
	# O tempo so cresce: encurtar a fenda no meio da compra seria injusto.
	limit = maxf(limit, _limit_for(clamped))


func enter() -> bool:
	if active or core == null:
		return false
	# Ao cair na fenda ela empurra a horda para longe; o mundo e salvo assim,
	# entao na volta os inimigos continuam la longe e ela sai com folga.
	if core._is_world_authority():
		core._rift_transition().push_enemies_now(Vector2(core.player_pos))
	saved = {
		"world": Vector2(core.WORLD_SIZE),
		"player_pos": Vector2(core.player_pos),
		"enemies": core.enemies.duplicate(),
		"enemy_bullets": core.enemy_bullets.duplicate(),
		"bullets": core.bullets.duplicate(),
		"spawn_timer": float(core.spawn_timer),
		"heal_orbs": core.heal_orbs.duplicate(),
	}
	core.enemies.clear()
	core.enemy_bullets.clear()
	core.bullets.clear()
	core.heal_orbs.clear()
	core.WORLD_SIZE = WORLD_SIZE
	core.player_pos = PLAYER_ENTRY
	core.camera_follow_initialized = false
	core.spawn_timer = 99999.0
	physics.setup(RTMerchantDimensionPresentation.PROPS, [
		["counter", RTMerchantDimensionPresentation.COUNTER_POS + Vector2(0.0, -24.0), 62.0],
		["teleporter", TELEPORTER_POS + Vector2(0.0, 40.0), 72.0],
		["dna_machine", RTBossDnaMachine.POS + Vector2(0.0, -20.0), RTBossDnaMachine.SOLID_RADIUS],
	], WORLD_SIZE, MERCHANT_POS)
	machine.on_dimension_entered()
	loan.on_dimension_entered()
	chest.on_dimension_entered()
	active = true
	entry_age = 0.0
	# Multiplayer skips narrative: the first approach must open the counter
	# immediately instead of waiting for a dialogue every client may see at a
	# different time. Solo keeps the complete merchant story unchanged.
	talked_this_visit = multiplayer_room()
	counter_armed = true
	collapsing = 0.0
	timer = 0.0
	mp_ready = false
	mp_ready_peers.clear()
	mp_room_stable = false
	mp_last_second_announced = -1
	mp_budget_cards = budget_cards()
	dna_bonus = DNA_BONUS_SECONDS * float(dna.total_dna())
	reroll_bonus = 0.0
	limit = _limit_for(mp_budget_cards)
	if multiplayer_room():
		# Cada um anuncia o proprio orcamento; a sala fica com o maior.
		core.shop_mp_ready_count = 0
		core.shop_mp_partner_ready = false
		core.shop_mp_ready_to_leave = false
		core.shop_mp_expected_count = maxi(1, core._living_run_player_peer_ids().size())
		core._announce_merchant_rift_budget(BUDGET_STABLE if stable() else mp_budget_cards)
	var merchant_npc: RTMerchantNpc = core._merchant_npc()
	if multiplayer_room():
		merchant_npc.silence()
	merchant_npc.on_dimension_entered(confiscated)
	core._play_sfx("Portal.mp3", 0.04, 0.72, 0.9)
	core.screen_shake_timer = maxf(float(core.screen_shake_timer), 0.4)
	core.screen_shake_strength = maxf(float(core.screen_shake_strength), 14.0)
	return true


## Saida normal (pelo portal) ou expulsao. `expelled` confisca a essencia.
func leave(expelled: bool) -> void:
	if not active:
		return
	if core.mode == RTCorruptorShop.MODE:
		core._corruptor_shop().close()
	# Expulso com o menu do balcao aberto: a conversa fica na oficina.
	if core._dialogue().busy():
		core._dialogue().clear()
	active = false
	collapsing = 0.0
	mp_ready = false
	mp_ready_peers.clear()
	if expelled:
		collapses += 1
		confiscated = maxi(0, int(core.score))
		if confiscated > 0:
			# Castigo local de cada bolso, sem passar pela autoridade: com
			# broadcast a replica descartaria o desconto e so o anfitriao
			# perderia a essencia.
			core._apply_score_delta(-confiscated, false, "merchant_rift_collapse_%d" % collapses)
			var warning: String = "A FENDA LEVOU %s PONTOS" % core._format_points(confiscated)
			if multiplayer_room():
				warning = "A FENDA LEVOU A ESSÊNCIA DE TODOS"
			core._add_text(warning, core.player_pos + Vector2(-150, -120), Color(1.0, 0.38, 0.42), 2.6, 22)
		core._merchant_npc().on_player_expelled()
	core.WORLD_SIZE = Vector2(saved.get("world", core.DEFAULT_WORLD_SIZE))
	core.player_pos = Vector2(saved.get("player_pos", core.player_pos))
	# Boss ja chamado/ativo: a horda guardada nao volta (a chamada do boss
	# sempre limpa a fase).
	var boss_started: bool = bool(core.boss_active) or String(core.mode) == "boss_call" or float(core.boss_call_timer) >= 0.0
	core.enemies.assign([] if boss_started else Array(saved.get("enemies", [])))
	core.enemy_bullets.assign([] if boss_started else Array(saved.get("enemy_bullets", [])))
	core.bullets.assign(Array(saved.get("bullets", [])))
	core.heal_orbs.assign(Array(saved.get("heal_orbs", [])))
	core.spawn_timer = float(saved.get("spawn_timer", 2.0))
	core.camera_follow_initialized = false
	saved.clear()
	if core.mode == "shop" or core.mode == "shop_mp_waiting":
		core.shop_controller.finish()
		if core.mode == "shop_return":
			# A fenda fechou com a tela de cartas aberta: nao ha visor para
			# recolher com animacao, ela ja esta de volta ao mundo.
			core.mode = "game"
			core.shop_return_timer = 0.0
	core._play_sfx("Portal.mp3", 0.04, 0.68, 1.15)
	if core._rift_transition().enabled():
		core._rift_transition().begin_emerge(expelled)


# ================================================================ ciclo
func update(delta: float) -> void:
	if not active:
		return
	entry_age += delta
	_refresh_mp_expectation()
	var npc: RTMerchantNpc = core._merchant_npc()
	npc.update(delta)
	physics.update(delta)
	if physics.consume_complaint() and not core._dialogue().busy():
		npc.complain_bump()
	if core._rift_transition().busy_in_dimension():
		# Chegando ou saindo pela fenda: o relogio e a bancada esperam a cena.
		return
	if collapsing > 0.0:
		collapsing = maxf(0.0, collapsing - delta)
		core.screen_shake_timer = maxf(float(core.screen_shake_timer), 0.3)
		core.screen_shake_strength = maxf(float(core.screen_shake_strength), 16.0)
		if collapsing <= 0.0:
			leave(true)
		return
	# O cronometro corre com a fenda instavel, inclusive com a loja aberta:
	# escolher carta tambem gasta o tempo dela. Qualquer conversa com o
	# Mercador (historia, perguntas e o proprio menu do balcao) pausa.
	if not stable() and not core._dialogue().busy() and not loan.busy():
		# Dilatacao da Racional (e qualquer aura que desacelere o mundo)
		# tambem segura o relogio da fenda.
		timer += delta * AuraSystem.world_multiplier(core.aura_state)
		_tick_countdown_feedback()
		if timer >= limit:
			_begin_collapse()
			return
		if urgent() and core.rng.randf() < delta * 0.9:
			core.screen_shake_timer = maxf(float(core.screen_shake_timer), 0.12)
			core.screen_shake_strength = maxf(float(core.screen_shake_strength), 3.5)
	# Na sala cheia a saida e coletiva: quem ja tocou espera os outros.
	if mp_ready:
		if mp_everyone_ready():
			if core._rift_transition().enabled():
				core._rift_transition().begin_exit_dive(EXIT_PORTAL_POS)
			else:
				leave(false)
		return
	machine.update(entry_age)
	_update_services(delta)
	if core.mode != "game" or core._dialogue().busy() or loan.busy():
		return
	var dist: float = core.player_pos.distance_to(MERCHANT_POS)
	if dist > TALK_RADIUS * 1.35:
		counter_armed = true
	if dist <= TALK_RADIUS:
		if not talked_this_visit:
			talked_this_visit = true
			npc.greet(self)
		elif counter_armed and not core.shop_controller.busy():
			counter_armed = false
			# Balcao: comprar ou perguntar (em sala multiplayer abre direto).
			npc.open_menu(self)
	elif core.player_pos.distance_to(EXIT_PORTAL_POS) <= EXIT_RADIUS and entry_age > 1.2:
		_reach_exit()


## A sala muda de tamanho: quem morreu, virou espectador ou caiu fora nao pode
## prender o grupo esperando um toque no portal que nunca vem.
func _refresh_mp_expectation() -> void:
	if not multiplayer_room():
		return
	var living: Array = core._living_run_player_peer_ids()
	core.shop_mp_expected_count = maxi(1, living.size())
	for peer_id in mp_ready_peers.keys():
		if not living.has(int(peer_id)):
			mp_ready_peers.erase(peer_id)
	if not mp_ready and (bool(core.is_dead) or bool(core.online_local_spectator)):
		# Espectador nao anda ate o portal: entra pronto e espera os vivos.
		mp_ready = true


## Encostou no portal. Em solo sai na hora; na sala cheia vira "pronto".
func _reach_exit() -> void:
	if not multiplayer_room():
		if core._rift_transition().enabled():
			core._rift_transition().begin_exit_dive(EXIT_PORTAL_POS)
		else:
			leave(false)
		return
	mp_ready = true
	core.shop_mp_ready_to_leave = true
	core.shop_mp_ready_count = maxi(int(core.shop_mp_ready_count), 1)
	if core._shop_rpc_available():
		core.rpc("_rpc_shop_ready")
	core._add_text("ESPERANDO A EQUIPE", core.player_pos + Vector2(-110, -110), Color(0.6, 0.9, 1.0), 2.0, 18)
	if mp_everyone_ready():
		if core._rift_transition().enabled():
			core._rift_transition().begin_exit_dive(EXIT_PORTAL_POS)
		else:
			leave(false)


## Tique sonoro e vibracao nos ultimos segundos, uma vez por segundo.
func _tick_countdown_feedback() -> void:
	if not counting_down():
		return
	var second: int = int(ceil(remaining()))
	if second == mp_last_second_announced:
		return
	mp_last_second_announced = second
	core._play_sfx("shop_countdown_tick", 0.0, 0.5, 1.0 + float(COUNTDOWN_SECONDS - second) * 0.03)
	if second <= 5:
		core._vibrate(90, 0.4)


func _begin_collapse() -> void:
	collapsing = COLLAPSE_TIME
	core._add_text("A FENDA COLAPSA!", core.player_pos + Vector2(-110, -150), Color(1.0, 0.3, 0.3), 1.6, 26)
	core._play_sfx("shop_countdown_tick", 0.0, 0.9, 0.7)
	core._vibrate(420, 0.9)


## Cofre, barril e balanca: a cobranca da divida vem antes de tudo.
func _update_services(delta: float) -> void:
	vitality.update(delta)
	loan.update(delta)
	if not loan.busy():
		stats_board.update()
		chest.update_world()


## Abre a loja antiga na bancada do Mercador.
func _open_counter() -> void:
	if core.mode == "shop" or core.mode == "shop_opening":
		return
	# Divida de visita anterior: o balcao so vende depois de quitar.
	if loan.blocks_shop():
		core._merchant_npc().refuse_for_debt(loan)
		return
	if multiplayer_room() and core._corruptor_shop().can_open():
		core._corruptor_shop().open()
		return
	core.shop_controller.open_shop(true)


func save_state() -> Dictionary:
	return {"active": active, "timer": timer, "limit": limit, "confiscated": confiscated, "talked": talked_this_visit, "collapses": collapses, "rift_entries": core._rift_transition().entries if core != null else 0, "npc_run": core._merchant_npc().run_state() if core != null else {}, "dna": dna.save_state(), "frozen_run": frozen_run_seconds, "dna_bonus": dna_bonus, "loan": loan.save_state(), "orbs": vitality.save_state(), "chest": chest.save_state()}


func load_state(data: Dictionary) -> void:
	timer = float(data.get("timer", 0.0))
	limit = float(data.get("limit", MIN_SECONDS))
	confiscated = int(data.get("confiscated", 0))
	talked_this_visit = bool(data.get("talked", false))
	collapses = int(data.get("collapses", 0))
	frozen_run_seconds = float(data.get("frozen_run", 0.0))
	dna_bonus = float(data.get("dna_bonus", 0.0))
	dna.load_state(Dictionary(data.get("dna", {})))
	loan.load_state(Dictionary(data.get("loan", {})))
	vitality.load_state(Dictionary(data.get("orbs", {})))
	chest.load_state(Dictionary(data.get("chest", {})))
	if core != null:
		core._rift_transition().load_state({"entries": int(data.get("rift_entries", 0))})
		core._merchant_npc().load_run_state(Dictionary(data.get("npc_run", {})))
