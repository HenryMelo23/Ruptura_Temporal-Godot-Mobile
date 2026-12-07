class_name RTMerchantVitalityBarrel
extends RefCounted

## Barril de seiva da oficina (o "barrel" ciano encostado na parede direita):
## a Geovana compra orbes de vida com essencia (03/12).
##
## PRECO: comeca justo e sobe com juros compostos a cada compra NA FASE.
##   preco(n) = arredonda(BASE_SHARE x preco do item x GROWTH^n)
## BASE_SHARE = 20% do item (no comeco da run, 500 -> 100 internos = 10 pts)
## por uma cura de 30% da vida maxima. GROWTH = 1,25: a 5a compra da fase ja
## custa ~2,4x a primeira e a 8a passa de 4,7x. O contador zera ao mudar de
## fase (o preco do item ja sobe sozinho com a run, entao zerar por fase nao
## barateia o fim do jogo).
##
## O orbe sai do barril, voa ate ela e cura ao chegar. Tudo local: na sala
## multiplayer cada um compra com o proprio bolso e cura so a si mesmo.

const POS := Vector2(1346.0, 602.0)
const USE_RADIUS := 96.0
const BASE_SHARE := 0.20
const GROWTH := 1.25
const HEAL_SHARE := 0.30
const ORB_FLIGHT := 0.55
const CHOICE_BUY := "orb_buy"
const CHOICE_LEAVE := "orb_leave"
const SEEN_KEY := "orb_barrel"

var core: Node = null
var bought_this_phase := 0
var phase_key := -1
var armed := true
## Orbes voando: [{t, from}]
var flying: Array = []


func configure(runtime_core: Node) -> void:
	core = runtime_core


func reset_run() -> void:
	bought_this_phase = 0
	phase_key = -1
	flying.clear()


func _sync_phase() -> void:
	var current: int = int(core.current_phase)
	if current != phase_key:
		phase_key = current
		bought_this_phase = 0


## Preco da proxima compra (pontos internos, fecha em ponto exibido).
func price() -> int:
	_sync_phase()
	return price_for(int(core.card_cost), bought_this_phase)


static func price_for(card_cost: int, purchases: int) -> int:
	var raw: float = float(maxi(1, card_cost)) * BASE_SHARE * pow(GROWTH, float(maxi(0, purchases)))
	return RTMerchantLoan.round_points(raw)


func heal_amount() -> float:
	return float(core.player_hp_max) * HEAL_SHARE


func block_reason() -> String:
	if core._merchant_dimension().loan.blocks_shop():
		return "divida"
	if int(core.score) < price():
		return "pontos"
	if float(core.player_hp) + heal_amount() * float(flying.size()) >= float(core.player_hp_max):
		return "cheia"
	return ""


func buy() -> bool:
	if block_reason() != "":
		return false
	var cost := price()
	core.score = int(core.score) - cost
	core.run_points_spent = int(core.run_points_spent) + cost
	core._record_telemetry_score_delta(-cost, "merchant_orb")
	bought_this_phase += 1
	flying.append({"t": 0.0, "from": POS + Vector2(0.0, -70.0)})
	core._play_sfx("Frasco.mp3", 0.05, 0.8, 1.0)
	return true


func update(delta: float) -> void:
	for orb in flying:
		orb["t"] = float(orb["t"]) + delta
		if float(orb["t"]) >= ORB_FLIGHT:
			core._heal_player(heal_amount(), "merchant_orb", false)
			core._add_text("+%d" % int(round(heal_amount())), Vector2(core.player_pos) + Vector2(-18, -100), Color(0.45, 1.0, 0.6), 1.0, 20)
	flying = flying.filter(func(o): return float(o["t"]) < ORB_FLIGHT)
	if core._dialogue().busy() or String(core.mode) != "game":
		return
	var dist: float = Vector2(core.player_pos).distance_to(POS)
	if dist > USE_RADIUS * 1.35:
		armed = true
	if dist <= USE_RADIUS and armed:
		armed = false
		open_menu()


func open_menu() -> void:
	var npc: RTMerchantNpc = core._merchant_npc()
	var lines: Array = []
	if npc.narrative_enabled() and not npc.seen.has(SEEN_KEY):
		npc.seen[SEEN_KEY] = true
		npc._save()
		lines.append({"who": "mercador", "text": "Esse barril é seiva de estrela anã. Cura que é uma beleza. Mas cada orbe que sai deixa o barril mais seco, e eu cobro o que falta.", "mood": "animado"})
	lines.append(_menu_line())
	core._dialogue().start(lines, _on_choice)


func _menu_line() -> Dictionary:
	var text := "Orbe de vida: cura %d. Próximo sai por %s." % [int(round(heal_amount())), String(core._format_points(price()))]
	match block_reason():
		"divida":
			text = "Com conta aberta no cofre eu não vendo nem seiva. Paga primeiro."
		"cheia":
			text += " Mas você está inteira, querida."
		"pontos":
			text += " Falta essência."
	var choices: Array = []
	if block_reason() == "":
		choices.append({"label": "COMPRAR ORBE · %s" % String(core._format_points(price())), "id": CHOICE_BUY})
	choices.append({"label": "FECHAR", "id": CHOICE_LEAVE})
	return {"who": "mercador", "text": text, "mood": "animado", "choices": choices}


func _on_choice(id: String) -> void:
	if id == CHOICE_BUY and buy():
		# Continua no barril: comprar o proximo e um toque so.
		core._dialogue().start([_menu_line()], _on_choice)


## Posicao do orbe voando (para a apresentacao).
func orb_position(orb: Dictionary) -> Vector2:
	var k: float = clampf(float(orb["t"]) / ORB_FLIGHT, 0.0, 1.0)
	var from: Vector2 = orb["from"]
	var to: Vector2 = Vector2(core.player_pos) + Vector2(0.0, -40.0)
	return from.lerp(to, ease(k, 0.6)) + Vector2(0.0, -sin(k * PI) * 80.0)


func save_state() -> Dictionary:
	return {"bought": bought_this_phase, "phase": phase_key}


func load_state(data: Dictionary) -> void:
	bought_this_phase = int(data.get("bought", 0))
	phase_key = int(data.get("phase", -1))
