class_name RTMerchantRareChest
extends RefCounted

## Bau raro do Bussola (04/12): a cada 4 fases completadas (4a, 8a, ...) o
## Mercador oferece na oficina um bau com 1 item RARO aleatorio.
##
## - Contador: `dimension_route_completed_count`, o mesmo da rota de
##   dimensoes (phase_flow_controller._register_dimension_phase_completed).
##   Cada marco (4, 8, 12...) rende uma oferta; comprar gasta o marco. Recusar
##   deixa o bau na oficina ate a proxima fase completada mudar o contador.
## - Sorteio: entre os raros que a vitrine aceitaria (_shop_rarity_pool:
##   desbloqueado, fora de SHOP_EXCLUDED e NAO no maximo de copias). Sem raro
##   elegivel, nao ha oferta.
## - Preco: PRICE_MULT x o preco de um raro na vitrine NAQUELE momento
##   (card_cost com o desconto de resistencia que os raros recebem),
##   arredondado como a divida do cofre. 2,75x: 3 compras seguidas na vitrine
##   custam 3C + 3 aumentos e deixam escolher; o bau custa 2,75C e 1 aumento,
##   garante a raridade que a vitrine quase nunca mostra, mas nao deixa
##   escolher qual. Caro de proposito: e o gasto grande da visita.
## - Fluxo: ao encostar no balcao ele faz a proposta (uma vez por visita;
##   depois fica a opcao BAU RARO no menu). Comprou: roleta de cartas raras
##   que desacelera e para na sorteada, mostrada grande com a descricao. O
##   item SO entra no inventario quando ela aperta PEGAR (toque no botao,
##   E/Enter/Espaco/F ou A no controle), pelo mesmo commit da vitrine
##   (RTShopController.commit_purchase): pontos, telemetria, aura, _apply_card,
##   progresso de desbloqueio e aumento do card_cost. Entrega uma vez so.
## - MULTIPLAYER: fora por enquanto (a sorte precisaria vir da autoridade e o
##   deck e replicado). available() recusa em sala online; pendencia em
##   .agents/MULTIPLAYER_DEFERRED_VALIDATION.md.

const MODE := "merchant_chest"
const EVERY_PHASES := 4
const PRICE_MULT := 2.75
## Roleta: tempo ate parar, cartas na fita e onde a sorteada fica.
const SPIN_TIME := 3.6
const REEL_LENGTH := 36
const STOP_INDEX := 31
## Depois de parar, o toque so pega apos esta folga (o toque que pulou a
## roleta nao pode pegar o item no mesmo gesto).
const TAKE_LOCK := 0.45
const TICK_MIN_GAP := 0.045
## Pe do bau na oficina, ao lado do Mercador.
const POS := Vector2(632.0, 622.0)

const CHOICE_OPEN := "chest_open"
const CHOICE_LATER := "chest_later"
const CHOICE_MENU := "chest_menu"

var core: Node = null
## Marco (contador de fases) ja comprado nesta run.
var claimed_milestone := 0
var proposed_visit := false
## Roleta em andamento / item esperando o PEGAR.
var prize: Dictionary = {}
var price_paid := 0
var reel: Array = []
var spin_t := 0.0
var _last_tick_slot := -1
var _last_tick_at := -1.0
var _return_mode := "game"
## Botao PEGAR na tela (a apresentacao preenche a cada quadro).
var take_rect := Rect2()
## Entregas desta run (auditoria e smoke).
var delivered := 0


func configure(runtime_core: Node) -> void:
	core = runtime_core


func reset_run() -> void:
	claimed_milestone = 0
	proposed_visit = false
	delivered = 0
	_clear_roll()


func _clear_roll() -> void:
	prize = {}
	price_paid = 0
	reel = []
	spin_t = 0.0
	_last_tick_slot = -1
	_last_tick_at = -1.0


static func milestone_for(completed: int) -> int:
	return completed if completed > 0 and completed % EVERY_PHASES == 0 else 0


static func price_for(card_cost: int, rare_discount: float) -> int:
	var rare_price: float = maxf(1.0, round(float(card_cost) * (1.0 - clampf(rare_discount, 0.0, 0.95))))
	return RTMerchantLoan.round_points(rare_price * PRICE_MULT)


func milestone() -> int:
	return milestone_for(int(core.dimension_route_completed_count)) if core != null else 0


func rare_pool() -> Array:
	return core._shop_rarity_pool(core.CARD_RARITY_RARE, {})


func price() -> int:
	return price_for(int(core.card_cost), float(core.shop_endurance_discount))


func has_pending() -> bool:
	return not prize.is_empty()


func available() -> bool:
	if core == null or has_pending():
		return false
	var mark: int = milestone()
	if mark <= 0 or mark == claimed_milestone:
		return false
	if bool(core.is_multiplayer) or core._merchant_dimension().multiplayer_room():
		return false
	return not rare_pool().is_empty()


func on_dimension_entered() -> void:
	proposed_visit = false


# ================================================================ conversa
func _pts(amount: int) -> String:
	return String(core._format_points(amount))


func _m(text: String, mood: String = "animado") -> Dictionary:
	return {"who": "mercador", "text": text, "mood": mood}


func _offer_line(text: String, mood: String = "animado") -> Dictionary:
	var line := _m(text, mood)
	line["choices"] = [
		{"label": "ABRIR O BAÚ · %s" % _pts(price()), "id": CHOICE_OPEN},
		{"label": "AGORA NÃO", "id": CHOICE_LATER},
	]
	return line


## Opcao do menu do balcao enquanto o bau estiver na oficina.
func menu_choice() -> Dictionary:
	return {"label": "BAÚ RARO · %s" % _pts(price()), "id": CHOICE_MENU}


## Ela encostou no balcao: a proposta vem antes do menu, uma vez por visita.
## Verdadeiro quando assumiu a conversa.
func propose() -> bool:
	if proposed_visit or not available():
		return false
	proposed_visit = true
	core._dialogue().start([
		_m("Ah, olha só quem fechou mais %d dimensões! Isso merece o baú." % EVERY_PHASES),
		_m("Esse aqui eu só abro pra cliente que volta inteira: lá dentro tem UMA peça rara. Qual? Nem eu sei. A geringonça escolhe.", "animado"),
		_offer_line("%s e ele é seu. Caro? É. Raro também." % _pts(price())),
	], _on_choice)
	return true


## Escolheu BAU RARO no menu depois de ter recusado.
func reopen_offer() -> void:
	if not available():
		_back_to_counter("O baú? Já foi, querida. Volta depois de mais %d dimensões." % EVERY_PHASES)
		return
	core._dialogue().start([_offer_line("Mudou de ideia? O baú continua trancado e cheio de mistério. %s." % _pts(price()))], _on_choice)


func _on_choice(id: String) -> void:
	match id:
		CHOICE_OPEN:
			buy()
		_:
			_back_to_counter("Fica aqui do lado, esperando. Baú não foge. Eu, às vezes.")


func _back_to_counter(text: String, mood: String = "animado") -> void:
	var npc: RTMerchantNpc = core._merchant_npc()
	core._dialogue().start([npc._menu_line(text, mood)], npc._on_menu_choice)


# ================================================================ compra
## Sorteia o raro (autoridade: so solo) e abre a roleta. Nada e pago nem
## entregue aqui: isso acontece no PEGAR.
func buy() -> bool:
	if not available():
		return false
	var loan: RTMerchantLoan = core._merchant_dimension().loan
	if loan.blocks_shop():
		core._merchant_npc().refuse_for_debt(loan)
		return false
	var cost: int = price()
	if int(core.score) < cost:
		_back_to_counter("Falta %s pro baú, querida. Eu espero. O baú também." % _pts(cost - int(core.score)), "preocupado")
		return false
	var pool: Array = rare_pool()
	var pick: Dictionary = Dictionary(pool[core.rng.randi_range(0, pool.size() - 1)]).duplicate(true)
	start_roll(pick, cost, pool)
	return true


func start_roll(pick: Dictionary, cost: int, pool: Array) -> void:
	_clear_roll()
	prize = pick
	price_paid = cost
	claimed_milestone = milestone()
	reel = build_reel(pool, pick, core.rng)
	_return_mode = String(core.mode) if String(core.mode) != MODE else "game"
	core._dialogue().clear()
	core.mode = MODE
	core._play_sfx("Portal.mp3", 0.03, 0.5, 1.25)
	core._vibrate(60, 0.25)


## Fita da roleta: raros misturados, a sorteada em STOP_INDEX, e vizinhas
## diferentes dela para a parada ser legivel.
static func build_reel(pool: Array, pick: Dictionary, random: RandomNumberGenerator) -> Array:
	var out: Array = []
	var pick_name := String(pick.get("name", ""))
	for i in range(REEL_LENGTH):
		if i == STOP_INDEX:
			out.append(pick)
			continue
		var index: int = random.randi_range(0, pool.size() - 1)
		if pool.size() > 1 and absi(i - STOP_INDEX) <= 1 and String(Dictionary(pool[index]).get("name", "")) == pick_name:
			index = (index + 1) % pool.size()
		out.append(pool[index])
	return out


func is_open() -> bool:
	return core != null and String(core.mode) == MODE


func revealed() -> bool:
	return spin_t >= SPIN_TIME


func can_take() -> bool:
	return has_pending() and spin_t >= SPIN_TIME + TAKE_LOCK


## Posicao da fita em cartas (0 = primeira no centro). Desacelera ate parar
## exatamente na sorteada.
static func reel_position(t: float) -> float:
	var p: float = clampf(t / SPIN_TIME, 0.0, 1.0)
	return float(STOP_INDEX) * (1.0 - pow(1.0 - p, 3.0))


func update(delta: float) -> void:
	if not has_pending():
		close()
		return
	var before: float = spin_t
	spin_t += delta
	if before < SPIN_TIME:
		var slot: int = int(round(reel_position(spin_t)))
		if slot != _last_tick_slot and spin_t - _last_tick_at >= TICK_MIN_GAP:
			_last_tick_slot = slot
			_last_tick_at = spin_t
			core._play_sfx("ui_manifest_switch", 0.0, 0.32, 1.1 + 0.4 * clampf(spin_t / SPIN_TIME, 0.0, 1.0))
		if spin_t >= SPIN_TIME:
			_on_landed()


func _on_landed() -> void:
	core._play_sfx("unlock_notification", 0.01, 0.8, 1.0)
	core._vibrate(120, 0.5)


## Toque/tecla durante o giro: pula para a parada (nao entrega nada).
func skip_spin() -> void:
	if has_pending() and not revealed():
		spin_t = SPIN_TIME
		_on_landed()


## PEGAR: entrega o item pelo caminho normal da compra. Uma vez so.
func claim() -> bool:
	if not can_take():
		return false
	var card: Dictionary = prize
	var paid: int = price_paid
	_clear_roll()
	delivered += 1
	core.shop_controller.commit_purchase(card, paid)
	close()
	core._merchant_npc().say("Olha isso! Eu disse que era raro. Não disse que era barato.", 3.4)
	return true


func close() -> void:
	if is_open():
		core.mode = _return_mode if _return_mode != MODE else "game"


## Chamado pela oficina com o mundo livre: item pago e nao pego (ex.: run
## retomada no meio da roleta) volta para a tela do PEGAR.
func update_world() -> void:
	if has_pending() and not is_open() and String(core.mode) == "game" and not core._dialogue().busy():
		spin_t = maxf(spin_t, SPIN_TIME)
		_return_mode = "game"
		core.mode = MODE


func handle_input(event: InputEvent) -> bool:
	if not is_open():
		return false
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_F]:
			_press()
		return true
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_A:
			_press()
		return true
	var pressed: bool = (event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	if pressed:
		if not revealed():
			skip_spin()
		elif take_rect.has_point(Vector2(event.position)):
			claim()
	return true


func _press() -> void:
	if not revealed():
		skip_spin()
	else:
		claim()


# ================================================================ save
func save_state() -> Dictionary:
	return {"claimed": claimed_milestone, "proposed": proposed_visit, "prize": prize.duplicate(true), "paid": price_paid, "delivered": delivered}


func load_state(data: Dictionary) -> void:
	claimed_milestone = int(data.get("claimed", 0))
	proposed_visit = bool(data.get("proposed", false))
	delivered = int(data.get("delivered", 0))
	_clear_roll()
	prize = Dictionary(data.get("prize", {})).duplicate(true)
	price_paid = int(data.get("paid", 0))
	if has_pending():
		reel = [prize]
		spin_t = SPIN_TIME
