class_name RTMerchantLoan
extends RefCounted

## Cofre do Bussola: emprestimo de essencia dentro da oficina (03/12).
##
## REGRAS (confirmadas com o usuario em 03/12):
## - Ofertas em faixas de "itens de valor" (o preco atual de um item na loja):
##   1 item a 20%, 2 a 30%, 3 a 45% e 4 a 55%. A run comeca com as faixas de
##   1 e 2 itens; cada quitacao EM DIA libera mais uma faixa e tira 5 pp de
##   todos os juros (piso 10%). Cada calote soma 10 pp e tira uma faixa.
## - Um emprestimo por vez. O dinheiro cai na hora e pode ser gasto na loja
##   NESTA visita. Da proxima visita em diante a loja fica travada ate quitar.
## - O HUD mostra o saldo liquido (pontos - divida): negativo e vermelho
##   enquanto falta, diminuindo conforme ela junta.
## - Vencimento: a proxima volta a oficina. Com o valor no bolso, o Bussola
##   cobra na chegada (quitacao em dia). Sem o valor: CALOTE. Ele bate nela e
##   toma ate 2 itens comuns/incomuns pelo valor de revenda (metade do preco),
##   nunca passando de 75% da divida. O resto continua devido, sem juro novo,
##   para a volta seguinte. No segundo calote seguido ele perdoa o que sobrou
##   e fecha o cofre pelo resto da run.
## - Ganancia Corrosiva (dobro de pontos por abate): ela recebe o valor
##   normal, mas deve o dobro EM PONTOS. Quitar custa os mesmos abates de uma
##   run sem o chip; o excedente dela continua rendendo em dobro.
## - Divida, confianca e cofre fechado valem so para a run.
## - MULTIPLAYER: bloqueado (o bolso de pontos de cada jogador e reconciliado
##   pela autoridade e o calote mexeria no deck replicado). Anotado em
##   .agents/MULTIPLAYER_DEFERRED_VALIDATION.md.

## [itens de valor, juro base]
const TIERS: Array = [[1, 0.20], [2, 0.30], [3, 0.45], [4, 0.55]]
const BASE_TIERS := 2
const TRUST_RATE_STEP := 0.05
const DEFAULT_RATE_STEP := 0.10
const RATE_FLOOR := 0.10
const SEIZE_MAX_ITEMS := 2
const SEIZE_MAX_SHARE := 0.75
## O Bussola so aceita item usado pela metade do preco da loja.
const RESALE_SHARE := 0.5
const MAX_CONSECUTIVE_DEFAULTS := 2
## O soco tira 10% da vida maxima, sem nunca matar.
const BEAT_DAMAGE_SHARE := 0.10
## Pontos internos por ponto exibido (a divida fecha em ponto inteiro).
const ROUND_TO := 10
## Pe do cofre no cenario (PROPS "safe") e o raio de uso.
const SAFE_POS := Vector2(1352.0, 444.0)
const USE_RADIUS := 104.0
const SEEN_KEY := "loan_intro"
## Itens que ele nao leva: a Moeda Estavel e presente dele, as Cinzas nao tem
## revenda e a Porcao ja virou vida maxima (nao da para devolver).
const UNSEIZABLE: Array[String] = ["moeda_estavel", "cinzas_escolha", "Porcao"]

## Cena do calote (segundos): chega, bate duas vezes, pega os itens, volta.
## Ida e volta levam 1 s cada: sem quadros de andar ele vai em HOPS pulinhos
## (o pe so sai do lugar no ar, nunca desliza no chao); com merchant_walk_N
## ele anda em velocidade constante.
const BEAT_APPROACH := 1.0
## Golpes no quadro de impacto (merchant_punch_3): 6 quadros a 10 fps desde
## BEAT_APPROACH, dois ciclos ate a penhora.
const BEAT_HITS: Array[float] = [1.3, 1.9]
const BEAT_GRAB := 2.2
const BEAT_RETURN := 3.2
const BEAT_TOTAL := 4.2
const HOPS := 3
const HOP_HEIGHT := 24.0

const CHOICE_BORROW := "loan_borrow_"
const CHOICE_PAY := "loan_pay"
const CHOICE_HOW := "loan_how"
const CHOICE_LEAVE := "loan_leave"

var core: Node = null
var trust := 0
var defaults := 0
var consecutive_defaults := 0
var closed := false
## Visitas a oficina nesta run (a do emprestimo libera a loja).
var visit := 0
var principal := 0
var due := 0
var rate := 0.0
var greed_mult := 1.0
var loan_visit := -1
var due_visit := -1
## Ja houve calote neste emprestimo (quitar o resto nao rende confianca).
var defaulted_this_loan := false
var armed := true
## "" | "collect" | "seize": o que a chegada deixou pendente.
var pending := ""
## Itens tomados no ultimo calote: [{id, name, value}].
var seized: Array = []
## Cena do calote em andamento (tempo < 0 = parada).
var beat_time := -1.0
var beat_from := Vector2.ZERO
var _hits_done := 0
var _seize_applied := false


func configure(runtime_core: Node) -> void:
	core = runtime_core


func reset_run() -> void:
	trust = 0
	defaults = 0
	consecutive_defaults = 0
	closed = false
	visit = 0
	_clear_loan()
	pending = ""
	seized.clear()
	beat_time = -1.0


func _clear_loan() -> void:
	principal = 0
	due = 0
	rate = 0.0
	greed_mult = 1.0
	loan_visit = -1
	due_visit = -1
	defaulted_this_loan = false


# ================================================================ regras
func has_debt() -> bool:
	return due > 0


## Loja travada: deve e nao esta na visita em que pegou o dinheiro.
func blocks_shop() -> bool:
	return has_debt() and visit != loan_visit


## Motivo para o cofre nao emprestar ("" = pode).
func borrow_block_reason() -> String:
	if core == null:
		return "sem core"
	if bool(core.is_multiplayer):
		return "multiplayer"
	if core._is_drop_game_mode():
		return "drop"
	if closed:
		return "fechado"
	if has_debt():
		return "divida"
	return ""


func unlocked_tiers() -> int:
	return clampi(BASE_TIERS + trust - defaults, 1, TIERS.size())


func tier_rate(index: int) -> float:
	var base: float = float(TIERS[clampi(index, 0, TIERS.size() - 1)][1])
	return maxf(RATE_FLOOR, base - TRUST_RATE_STEP * float(trust) + DEFAULT_RATE_STEP * float(defaults))


func tier_amount(index: int) -> int:
	var items: int = int(TIERS[clampi(index, 0, TIERS.size() - 1)][0])
	return round_points(float(items) * float(maxi(1, int(core.card_cost))))


func greed_multiplier() -> float:
	return float(core._quantum_chips().points_multiplier()) if core != null else 1.0


func tier_due(index: int) -> int:
	return round_points(float(tier_amount(index)) * (1.0 + tier_rate(index)) * greed_multiplier())


static func round_points(value: float) -> int:
	return maxi(ROUND_TO, int(ceil(value / float(ROUND_TO))) * ROUND_TO)


func borrow(index: int) -> bool:
	if borrow_block_reason() != "" or index < 0 or index >= unlocked_tiers():
		return false
	principal = tier_amount(index)
	rate = tier_rate(index)
	greed_mult = greed_multiplier()
	due = tier_due(index)
	loan_visit = visit
	due_visit = visit + 1
	defaulted_this_loan = false
	# O emprestimo nao e ganho: nao conta como ponto da run nem do recorde.
	core.score = int(core.score) + principal
	core._record_telemetry_score_delta(principal, "merchant_loan")
	core._play_sfx("Moeda.mp3", 0.04, 0.8, 1.0)
	return true


func can_pay() -> bool:
	return has_debt() and int(core.score) >= due


## Quita tudo. Em dia (sem calote neste emprestimo) rende confianca.
func pay() -> bool:
	if not can_pay():
		return false
	var amount: int = due
	core.score = int(core.score) - amount
	core._record_telemetry_score_delta(-amount, "merchant_loan_payment")
	if not defaulted_this_loan:
		trust += 1
	consecutive_defaults = 0
	_clear_loan()
	core._play_sfx("shop_spend", 0.01, 0.8, 1.1)
	return true


## Saldo do HUD: o que sobra depois de pagar (negativo = ainda falta).
func hud_balance() -> int:
	return int(core.score) - due


# ================================================================ calote
## Candidatos que ele aceita levar, do mais caro ao mais barato na revenda
## (o valor e o mesmo por item, entao os incomuns vem antes dos comuns).
func seizable_items() -> Array:
	var out: Array = []
	for card in core.CARDS:
		var card_id: String = String(core._card_id(card))
		if UNSEIZABLE.has(card_id) or int(core._card_count(card)) <= 0:
			continue
		var uncommon: bool = core._is_uncommon_card(card)
		if not (uncommon or core._is_common_card(card)):
			continue
		out.append({"id": card_id, "name": String(card.get("nick", card.get("name", card_id))), "value": item_resale_value(), "rank": 1 if uncommon else 0, "card": card})
	out.sort_custom(func(a, b): return int(a["rank"]) > int(b["rank"]))
	return out


func item_resale_value() -> int:
	return round_points(float(maxi(1, int(core.card_cost))) * RESALE_SHARE)


## Aplica o calote: tira os itens, abate da divida e piora a confianca.
## Retorna os itens tomados. No segundo calote seguido perdoa e fecha o cofre.
func apply_default() -> Array:
	seized.clear()
	defaults += 1
	consecutive_defaults += 1
	defaulted_this_loan = true
	var cap: int = int(floor(float(due) * SEIZE_MAX_SHARE))
	var taken_value := 0
	for item in seizable_items():
		if seized.size() >= SEIZE_MAX_ITEMS:
			break
		var value: int = int(item["value"])
		if taken_value + value > cap:
			continue
		if not core._consume_card_count(String(item["id"]), 1):
			continue
		taken_value += value
		seized.append({"id": item["id"], "name": item["name"], "value": value, "card": item["card"]})
	due = maxi(0, due - taken_value)
	due_visit = visit + 1
	if consecutive_defaults >= MAX_CONSECUTIVE_DEFAULTS:
		closed = true
		_clear_loan()
	elif due <= 0:
		_clear_loan()
	return seized


# ================================================================ oficina
## Chegada na oficina: conta a visita e ve se a divida venceu.
func on_dimension_entered() -> void:
	visit += 1
	armed = true
	pending = ""
	beat_time = -1.0
	if not has_debt() or visit < due_visit or bool(core.is_multiplayer):
		return
	pending = "collect" if can_pay() else "seize"


func busy() -> bool:
	return beat_time >= 0.0


## Chamado pela oficina com a cena de entrada terminada.
func update(delta: float) -> void:
	if beat_time >= 0.0:
		_tick_beat(delta)
		return
	if core._dialogue().busy() or String(core.mode) != "game":
		return
	if pending != "":
		var action: String = pending
		pending = ""
		if action == "collect":
			_collect_on_arrival()
		else:
			_start_beat()
		return
	var dist: float = Vector2(core.player_pos).distance_to(SAFE_POS)
	if dist > USE_RADIUS * 1.35:
		armed = true
	if dist <= USE_RADIUS and armed:
		armed = false
		open_safe()


func _say(lines: Array, callback: Callable = Callable()) -> void:
	core._dialogue().start(lines, callback)


func _m(text: String, mood: String = "animado") -> Dictionary:
	return {"who": "mercador", "text": text, "mood": mood}


func _pts(amount: int) -> String:
	return String(core._format_points(amount))


## Ela encostou no cofre.
func open_safe() -> void:
	var reason := borrow_block_reason()
	match reason:
		"multiplayer":
			core._merchant_npc().say("Cofre trancado com plateia. Fiado aqui é olho no olho.", 3.0)
			return
		"drop":
			core._merchant_npc().say("Sem loja, sem fiado. O cofre só abre quando o balcão vende.", 3.0)
			return
		"fechado":
			core._merchant_npc().say("Esse cofre fechou pra você nesta viagem. Sem ressentimento. Muito.", 3.0)
			return
	var npc: RTMerchantNpc = core._merchant_npc()
	var lines: Array = []
	if npc.narrative_enabled() and not npc.seen.has(SEEN_KEY):
		npc.seen[SEEN_KEY] = true
		npc._save()
		lines = explain_lines()
	lines.append(_menu_line())
	_say(lines, _on_choice)


func _menu_line() -> Dictionary:
	var choices: Array = []
	var text := ""
	if has_debt():
		text = "Você me deve %s. No bolso tem %s." % [_pts(due), _pts(int(core.score))]
		if can_pay():
			choices.append({"label": "PAGAR %s" % _pts(due), "id": CHOICE_PAY})
		else:
			text += " Falta %s. Volta quando tiver." % _pts(due - int(core.score))
	else:
		text = "Cofre aberto. Quanto você precisa?"
		if greed_multiplier() > 1.0:
			text += " Com a Ganância, a conta vem em pontos dobrados."
		for i in range(unlocked_tiers()):
			choices.append({"label": "PEGAR %s · DEVE %s" % [_pts(tier_amount(i)), _pts(tier_due(i))], "id": CHOICE_BORROW + str(i)})
	choices.append({"label": "COMO FUNCIONA?", "id": CHOICE_HOW})
	choices.append({"label": "FECHAR", "id": CHOICE_LEAVE})
	var line := _m(text)
	line["choices"] = choices
	return line


func _on_choice(id: String) -> void:
	if id.begins_with(CHOICE_BORROW):
		var index := int(id.trim_prefix(CHOICE_BORROW))
		if borrow(index):
			_say([
				_m("Feito. %s na sua mão, %s na minha caderneta." % [_pts(principal), _pts(due)]),
				_m("Gasta agora, no balcão. Da próxima vez que a fenda te trouxer, ou você paga, ou a loja fica fechada pra você.", "preocupado"),
			])
		return
	match id:
		CHOICE_PAY:
			if pay():
				_say([_m(_paid_text(), "animado")])
		CHOICE_HOW:
			_say(explain_lines() + [_menu_line()], _on_choice)
		_:
			core._merchant_npc().say("O cofre não foge. Eu também não.", 2.4)


func _paid_text() -> String:
	if trust >= 1 and unlocked_tiers() < TIERS.size():
		return "Pagou certinho! Freguesa boa tem crédito: juro menor e cofre mais fundo pra você."
	return "Pagou certinho! Assim a gente continua amigo. E eu continuo rico."


## Como funciona, na boca dele (os numeros vem das constantes).
func explain_lines() -> Array:
	var first := int(round(float(TIERS[0][1]) * 100.0))
	var last := int(round(float(TIERS[TIERS.size() - 1][1]) * 100.0))
	return [
		_m("Esse cofre empresta essência. Você pega agora, gasta no balcão e me paga na próxima vez que a fenda te trouxer."),
		_m("Quanto mais você pega, maior o juro: de %d%% num item até %d%% em quatro. Pagou em dia? Juro menor e cofre mais fundo." % [first, last]),
		_m("Enquanto dever, o balcão fecha pra você. Seus pontos aparecem no vermelho até juntar o valor.", "preocupado"),
		_m("Chegou sem o dinheiro? Eu vou buscar. Com as mãos. E levo uns itens do seu Bolso pela metade do preço.", "preocupado"),
		_m("Com a Ganância ligada você ganha o dobro por abate, então a conta vem em pontos dobrados: dá os mesmos abates, sem esperteza."),
	]


func _collect_on_arrival() -> void:
	var amount: int = due
	if not pay():
		_start_beat()
		return
	_say([
		_m("Olha ela! E com o dinheiro! %s, conferido." % _pts(amount), "animado"),
		_m(_paid_text()),
	])


# ================================================================ cena
func _start_beat() -> void:
	beat_time = 0.0
	beat_from = Vector2(core.player_pos)
	_hits_done = 0
	_seize_applied = false
	core.player_stun_timer = maxf(float(core.player_stun_timer), BEAT_TOTAL)
	core._merchant_npc().say("CADÊ O MEU DINHEIRO?!", 1.6)
	core._play_sfx("boss1_dash", 0.02, 0.5, 1.2)


func _tick_beat(delta: float) -> void:
	beat_time += delta
	while _hits_done < BEAT_HITS.size() and beat_time >= BEAT_HITS[_hits_done]:
		_hits_done += 1
		_hit_player()
	if not _seize_applied and beat_time >= BEAT_GRAB:
		_seize_applied = true
		apply_default()
		core._play_sfx("Moeda.mp3", 0.04, 0.7, 0.8)
	if beat_time >= BEAT_TOTAL:
		beat_time = -1.0
		_say(_after_beat_lines())


func _hit_player() -> void:
	var hp_max: float = float(core.player_hp_max)
	var damage: float = minf(hp_max * BEAT_DAMAGE_SHARE, maxf(0.0, float(core.player_hp) - 1.0))
	core.player_hp = float(core.player_hp) - damage
	core.damage_flash_timer = maxf(float(core.damage_flash_timer), 0.25)
	core.screen_shake_timer = maxf(float(core.screen_shake_timer), 0.25)
	core.screen_shake_strength = maxf(float(core.screen_shake_strength), 12.0)
	core._play_sfx("boss_impact", 0.05, 0.75, 1.1)
	core._vibrate(120, 0.6)
	core._add_text("-%d" % int(round(damage)), Vector2(core.player_pos) + Vector2(-16, -96), Color(1.0, 0.32, 0.3), 0.9, 22)


func _after_beat_lines() -> Array:
	var names: Array[String] = []
	for item in seized:
		names.append(String(item["name"]))
	var lines: Array = []
	if names.is_empty():
		lines.append(_m("Nem um item pra penhorar? Querida... isso é pior que a surra.", "triste"))
	else:
		var taken := 0
		for item in seized:
			taken += int(item["value"])
		lines.append(_m("Isso aqui fica comigo: %s. Abati %s, preço de usado." % [", ".join(names), _pts(taken)], "preocupado"))
	if closed:
		lines.append(_m("O resto eu perdoo. Mas o cofre fechou pra você nesta viagem.", "triste"))
	elif has_debt():
		lines.append(_m("Faltam %s. Não vou tirar tudo: te dou mais uma chance. Na próxima vez, traz." % _pts(due), "preocupado"))
	return lines


## Posicao do Mercador no chao durante a cena (deslocamento a partir do
## balcao). `hopping` = sem quadros de andar: avanca so durante cada pulo.
func merchant_offset(merchant_pos: Vector2, hopping: bool = true) -> Vector2:
	if beat_time < 0.0:
		return Vector2.ZERO
	var target: Vector2 = beat_from + Vector2(-58.0, 6.0) - merchant_pos
	var k: float = travel_k()
	if k < 0.0:
		return target
	var progress: float = _hop_progress(k) if hopping else k
	if beat_stage() == "return":
		progress = 1.0 - progress
	return target * progress


## 0..1 dentro da ida ou da volta (-1 fora delas).
func travel_k() -> float:
	match beat_stage():
		"approach":
			return clampf(beat_time / BEAT_APPROACH, 0.0, 1.0)
		"return":
			return clampf((beat_time - BEAT_RETURN) / (BEAT_TOTAL - BEAT_RETURN), 0.0, 1.0)
	return -1.0


## Cada pulo cobre 1/HOPS do caminho, acelerando e freando no ar.
static func _hop_progress(k: float) -> float:
	var scaled: float = clampf(k, 0.0, 1.0) * float(HOPS)
	var index: float = minf(floor(scaled), float(HOPS - 1))
	return (index + smoothstep(0.0, 1.0, scaled - index)) / float(HOPS)


## Fase 0..1 do pulo atual (0 e 1 = pe no chao; -1 = parado).
func hop_phase() -> float:
	var k: float = travel_k()
	if k < 0.0:
		return -1.0
	var scaled: float = k * float(HOPS)
	return 1.0 if k >= 1.0 else scaled - floor(scaled)


## Indo para a esquerda (a arte olha para a direita: a apresentacao espelha).
func facing_left() -> bool:
	var target_x: float = beat_from.x - 58.0 - RTMerchantDimension.MERCHANT_POS.x
	match beat_stage():
		"approach":
			return target_x < 0.0
		"return":
			return target_x > 0.0
	return false


## Fase da cena para a arte: "approach", "punch", "grab", "return" ou "".
func beat_stage() -> String:
	if beat_time < 0.0:
		return ""
	if beat_time < BEAT_APPROACH:
		return "approach"
	if beat_time < BEAT_GRAB:
		return "punch"
	if beat_time < BEAT_RETURN:
		return "grab"
	return "return"


# ================================================================ save
func save_state() -> Dictionary:
	return {"trust": trust, "defaults": defaults, "streak": consecutive_defaults, "closed": closed, "visit": visit, "principal": principal, "due": due, "rate": rate, "greed": greed_mult, "loan_visit": loan_visit, "due_visit": due_visit, "defaulted": defaulted_this_loan}


func load_state(data: Dictionary) -> void:
	trust = int(data.get("trust", 0))
	defaults = int(data.get("defaults", 0))
	consecutive_defaults = int(data.get("streak", 0))
	closed = bool(data.get("closed", false))
	visit = int(data.get("visit", 0))
	principal = int(data.get("principal", 0))
	due = int(data.get("due", 0))
	rate = float(data.get("rate", 0.0))
	greed_mult = float(data.get("greed", 1.0))
	loan_visit = int(data.get("loan_visit", -1))
	due_visit = int(data.get("due_visit", -1))
	defaulted_this_loan = bool(data.get("defaulted", false))
