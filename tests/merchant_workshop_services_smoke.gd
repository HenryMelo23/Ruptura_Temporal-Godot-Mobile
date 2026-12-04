extends SceneTree
## Servicos da oficina do Mercador (03/12): orbes de vida pagos no barril,
## tabela de atributos na balanca e o emprestimo do cofre (pegar, loja
## travada, saldo negativo, pagar, calote com perda de itens, Ganancia).
## godot4 --headless --path . --script tests/merchant_workshop_services_smoke.gd

const UserFileGuard = preload("res://tests/support/user_file_guard.gd")

var game: Node
var failures: Array[String] = []
var guards: Array = []


func _initialize() -> void:
	for path in ["user://hud_config.save", "user://interrupted_run.save", "user://merchant_npc.cfg", "user://story_progress.cfg", "user://quantum_chips.cfg"]:
		guards.append(UserFileGuard.new(path))
	root.size = Vector2i(1280, 720)
	game = load("res://scenes/Main.tscn").instantiate()
	game.orientation_poll_timer = 9999.0
	root.add_child(game)
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _tick(seconds: float) -> void:
	var dt := 1.0 / 30.0
	for i in range(int(round(seconds / dt))):
		game.time_alive += dt
		game._dialogue().update(dt)
		game._merchant_dimension().update(dt)


func _reveal() -> void:
	var talk: RTDialogueController = game._dialogue()
	talk.grace = 0.0
	talk.revealed = 99999.0


## Le as falas ate a proxima escolha (ou o fim). Retorna os textos lidos.
func _read_until_choice() -> String:
	var talk: RTDialogueController = game._dialogue()
	var read := ""
	var guard := 0
	while talk.busy() and guard < 40:
		guard += 1
		_reveal()
		read += " " + talk.full_text()
		if talk.awaiting_choice():
			return read
		talk.advance_input()
	return read


func _revisit() -> void:
	var dim: RTMerchantDimension = game._merchant_dimension()
	game._dialogue().clear()
	dim.leave(false)
	game.mode = "game"
	dim.enter()
	game.player_pos = RTMerchantDimension.PLAYER_ENTRY


func _run() -> void:
	await process_frame
	game.startup_thanks_done = true
	game._start_game()
	if game._tutorial_active():
		game._finish_tutorial(false)
	game.set_process(false)
	game.mode = "game"
	game.is_multiplayer = false
	game.player_start_down_fall_timer = 0.0
	game.player_start_down_landing_timer = 0.0
	game.enemies.clear()
	game._merchant_npc().seen["intro"] = true
	_test_orb_prices()
	_test_stats_table()
	_test_loan()
	for guard in guards:
		guard.restore()
	if failures.is_empty():
		print("MERCHANT_WORKSHOP_SERVICES_OK")
		quit(0)
	else:
		for failure in failures:
			push_error("MERCHANT_WORKSHOP_SERVICES_FAIL " + failure)
		quit(1)


# ================================================================ orbes
func _test_orb_prices() -> void:
	var dim: RTMerchantDimension = game._merchant_dimension()
	var barrel: RTMerchantVitalityBarrel = dim.vitality
	game.card_cost = 500
	var prices: Array[int] = []
	for n in range(6):
		prices.append(RTMerchantVitalityBarrel.price_for(500, n))
	_check(prices[0] == 100, "primeiro orbe deveria custar 100 internos (10 pts): %d" % prices[0])
	for n in range(1, prices.size()):
		_check(prices[n] > prices[n - 1], "preço não subiu na compra %d: %s" % [n, str(prices)])
		var ratio: float = float(prices[n]) / float(prices[n - 1])
		_check(ratio > 1.12 and ratio < 1.4, "juro fora de ~25%% na compra %d (%.2f)" % [n, ratio])
	_check(RTMerchantVitalityBarrel.price_for(1000, 0) == 200, "preço não acompanha o preço do item")

	dim.enter()
	game.player_pos = RTMerchantDimension.PLAYER_ENTRY
	game.score = 5000
	game.player_hp = 50.0
	var first: int = barrel.price()
	_check(barrel.buy(), "compra do orbe falhou")
	_check(game.score == 5000 - first, "orbe não cobrou o preço: %d" % game.score)
	_check(barrel.price() > first, "preço do segundo orbe não subiu")
	var hp_before: float = float(game.player_hp)
	_tick(0.8)
	_check(float(game.player_hp) > hp_before + float(game.player_hp_max) * 0.25, "orbe não curou ~30%% (%.0f -> %.0f)" % [hp_before, float(game.player_hp)])
	# Pelo toque no barril: abre o menu com o preço.
	game.player_hp = 60.0
	game.player_pos = RTMerchantVitalityBarrel.POS + Vector2(-60.0, 10.0)
	barrel.armed = true
	_tick(0.1)
	var pitch: String = _read_until_choice()
	_check("seiva" in pitch, "barril sem a fala de estreia: %s" % pitch)
	var labels: Array = game._dialogue().choice_labels()
	_check(not labels.is_empty() and String(labels[0]).begins_with("COMPRAR ORBE"), "barril não ofereceu o orbe: %s" % str(labels))
	var score_before: int = int(game.score)
	var expected: int = barrel.price()
	game._dialogue().choose(0)
	_check(int(game.score) == score_before - expected, "escolha no barril não cobrou")
	game._dialogue().clear()
	# Vida cheia: nao vende.
	game.player_hp = float(game.player_hp_max)
	barrel.flying.clear()
	_check(barrel.block_reason() == "cheia", "vendeu orbe com a vida cheia")
	# Fase nova: o juro zera.
	var bought: int = barrel.bought_this_phase
	_check(bought >= 2, "contador de compras da fase não subiu")
	game.current_phase = int(game.current_phase) + 1
	_check(barrel.price() == RTMerchantVitalityBarrel.price_for(int(game.card_cost), 0), "juro do orbe não zerou na fase nova")
	game.current_phase = int(game.current_phase) - 1
	game._dialogue().clear()
	dim.leave(false)
	game.mode = "game"


# ================================================================ tabela
func _test_stats_table() -> void:
	_check(RTMerchantStatsBoard.tier_for(0.0) == RTMerchantStatsBoard.RED, "base deveria ser vermelho")
	_check(RTMerchantStatsBoard.tier_for(-0.4) == RTMerchantStatsBoard.RED, "abaixo da base deveria ser vermelho")
	_check(RTMerchantStatsBoard.tier_for(0.25) == RTMerchantStatsBoard.YELLOW, "25% do teto deveria ser amarelo")
	_check(RTMerchantStatsBoard.tier_for(0.5) == RTMerchantStatsBoard.GREEN, "metade do teto deveria ser verde")
	_check(RTMerchantStatsBoard.tier_for(1.3) == RTMerchantStatsBoard.GREEN, "acima do teto deveria ser verde")
	_check(is_equal_approx(RTMerchantStatsBoard.progress(5.0, 7.5, 3.75, true), 2.5 / 3.75), "recarga (menor melhor) com progresso errado")
	var dim: RTMerchantDimension = game._merchant_dimension()
	var board: RTMerchantStatsBoard = dim.stats_board
	var rows: Array = board.rows()
	var ids: Array = rows.map(func(r): return String(r["id"]))
	for id in ["speed", "attack_speed", "damage", "crit", "crit_damage", "hp", "regen", "lifesteal", "defense", "range", "skill_cd", "dash_cd"]:
		_check(ids.has(id), "tabela sem o atributo %s" % id)
	var by_id: Dictionary = {}
	for r in rows:
		by_id[String(r["id"])] = r
	_check(int(by_id["crit"]["tier"]) == RTMerchantStatsBoard.RED, "crítico 0% deveria ser vermelho")
	_check(int(by_id["damage"]["tier"]) == RTMerchantStatsBoard.RED, "dano base deveria ser vermelho")
	var crit_before: float = float(game.player_crit_chance)
	var hp_max_before: int = int(game.player_hp_max)
	var damage_before: float = float(game.player_damage)
	game.player_crit_chance = 0.3
	game.player_damage = float(game._manifestation_base_damage()) * 2.6
	game.player_hp_max = int(round(float(game.PLAYER_BASE_HP) * 0.1))
	by_id.clear()
	for r in board.rows():
		by_id[String(r["id"])] = r
	_check(int(by_id["crit"]["tier"]) == RTMerchantStatsBoard.YELLOW, "crítico 30% deveria ser amarelo")
	_check(int(by_id["damage"]["tier"]) == RTMerchantStatsBoard.GREEN, "dano 2,6x deveria ser verde")
	_check(int(by_id["hp"]["tier"]) == RTMerchantStatsBoard.RED, "vida da Sedenta (10%) deveria ser vermelho")
	_check(String(by_id["crit"]["text"]) == "30%", "texto do crítico: %s" % String(by_id["crit"]["text"]))
	game.player_crit_chance = crit_before
	game.player_hp_max = hp_max_before
	game.player_damage = damage_before
	# Abrir pela balanca e fechar com Esc / toque.
	dim.enter()
	game.player_pos = RTMerchantStatsBoard.POS + Vector2(60.0, 30.0)
	board.armed = true
	_tick(0.1)
	_check(String(game.mode) == RTMerchantStatsBoard.MODE, "balança não abriu a tabela (modo %s)" % String(game.mode))
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	_check(board.handle_input(esc), "tabela não consumiu o Esc")
	_check(String(game.mode) == "game", "Esc não fechou a tabela")
	_tick(0.1)
	_check(String(game.mode) == "game", "tabela reabriu sem ela se afastar")
	game.player_pos = RTMerchantDimension.PLAYER_ENTRY
	_tick(0.1)
	game.player_pos = RTMerchantStatsBoard.POS + Vector2(60.0, 30.0)
	_tick(0.1)
	_check(String(game.mode) == RTMerchantStatsBoard.MODE, "tabela não reabriu depois de se afastar")
	board.opened_at -= 1.0
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	tap.position = Vector2(100, 100)
	board.handle_input(tap)
	_check(String(game.mode) == "game", "toque não fechou a tabela")
	game.player_pos = RTMerchantDimension.PLAYER_ENTRY
	dim.leave(false)
	game.mode = "game"


# ================================================================ emprestimo
func _give_items() -> void:
	for id in ["Speed Boost", "Defesa", "Sorte"]:
		game.cards_bought[id] = 1
	game._recalculate_common_card_stat_bonuses()


func _item_total() -> int:
	var total := 0
	for id in ["Speed Boost", "Defesa", "Sorte"]:
		total += int(game.cards_bought.get(id, 0))
	return total


func _test_loan() -> void:
	var dim: RTMerchantDimension = game._merchant_dimension()
	var loan: RTMerchantLoan = dim.loan
	var chips: RTQuantumChipController = game._quantum_chips()
	chips.active.erase(RTQuantumChipController.GANANCIA)
	dim.reset_run()
	game.card_cost = 500
	game.score = 0
	dim.enter()
	game.player_pos = RTMerchantDimension.PLAYER_ENTRY
	_check(loan.visit == 1, "visita não contou")
	_check(loan.unlocked_tiers() == 2, "começo deveria liberar 2 faixas")
	_check(not loan.borrow(2), "pegou faixa travada")
	# Pelo cofre: o Mercador explica e oferece as faixas.
	game.player_pos = RTMerchantLoan.SAFE_POS + Vector2(-70.0, 20.0)
	loan.armed = true
	_tick(0.1)
	var explained: String = _read_until_choice()
	for term in ["juro", "vermelho", "Ganância", "metade"]:
		_check(term.to_lower() in explained.to_lower(), "explicação do cofre sem '%s'" % term)
	var labels: Array = game._dialogue().choice_labels()
	_check(labels.size() == 4 and String(labels[1]).begins_with("PEGAR 100"), "ofertas do cofre: %s" % str(labels))
	game._dialogue().choose(1)
	_check(loan.principal == 1000 and loan.due == 1300, "faixa de 2 itens: %d deve %d" % [loan.principal, loan.due])
	_check(int(game.score) == 1000, "dinheiro do empréstimo não caiu: %d" % game.score)
	_check(not loan.blocks_shop(), "loja travou na visita do empréstimo")
	_check(loan.borrow_block_reason() == "divida", "deixou pegar dois empréstimos")
	game._dialogue().clear()
	game.player_pos = RTMerchantDimension.PLAYER_ENTRY
	# Gastou na loja: o HUD fica negativo.
	game.score = 0
	_check(loan.hud_balance() == -1300, "saldo do HUD: %d" % loan.hud_balance())
	game.score = 600
	_check(loan.hud_balance() == -700, "saldo não diminuiu juntando pontos")

	# Volta sem o valor: calote.
	_give_items()
	var items_before: int = _item_total()
	var hp_before: float = float(game.player_hp)
	game.score = 600
	_revisit()
	_check(loan.pending == "seize", "calote não ficou pendente (%s)" % loan.pending)
	_check(loan.blocks_shop(), "loja não travou na volta devendo")
	_tick(0.1)
	_check(loan.busy(), "cena do calote não começou")
	_tick(1.0)
	_check(loan.merchant_offset(RTMerchantDimension.MERCHANT_POS).length() > 50.0, "Mercador não foi até ela")
	var timer_before: float = dim.timer
	# Sem quadros de andar ele pula: o pe nao desliza (fica parado no pouso).
	_check(RTMerchantLoan._hop_progress(0.0) == 0.0 and is_equal_approx(RTMerchantLoan._hop_progress(1.0 / 3.0), 1.0 / 3.0), "pulinhos fora do lugar")
	_check(absf(RTMerchantLoan._hop_progress(0.33) - RTMerchantLoan._hop_progress(0.3333)) < 0.002, "ele deslizou no pouso")
	_tick(3.3)
	_check(not loan.busy(), "cena do calote não terminou")
	_check(is_equal_approx(dim.timer, timer_before), "relógio da fenda andou durante a surra")
	_check(float(game.player_hp) < hp_before and float(game.player_hp) >= 1.0, "a surra não doeu ou matou (%.0f -> %.0f)" % [hp_before, float(game.player_hp)])
	var taken: int = items_before - _item_total()
	_check(taken == 2 and loan.seized.size() == 2, "calote deveria tomar 2 itens (tomou %d)" % taken)
	_check(loan.due == 1300 - 2 * 250, "dívida depois do calote: %d" % loan.due)
	_check(loan.due > 0, "Mercador completou o valor (sem segunda chance)")
	_check(int(game.score) == 600, "calote mexeu nos pontos")
	_check(loan.unlocked_tiers() == 1 and is_equal_approx(loan.tier_rate(0), 0.30), "calote não piorou o crédito")
	var after: String = _read_until_choice()
	_check("chance" in after, "Mercador não explicou a segunda chance: %s" % after)
	game._dialogue().clear()
	# Balcao: COMPRAR travado, PAGAR DIVIDA aparece quando tem o valor.
	dim._open_counter()
	_check(String(game.mode) != "shop" and game._dialogue().busy(), "loja abriu devendo")
	_check("conta" in game._dialogue().full_text(), "recusa sem explicação")
	game._dialogue().clear()
	game.score = 900
	game._merchant_npc().open_menu(dim)
	_reveal()
	labels = game._dialogue().choice_labels()
	_check(not labels.is_empty() and String(labels[0]).begins_with("PAGAR DÍVIDA"), "balcão sem PAGAR DÍVIDA: %s" % str(labels))
	game._dialogue().choose(0)
	_check(not loan.has_debt() and int(game.score) == 100, "pagamento no balcão: deve %d, pontos %d" % [loan.due, game.score])
	_check(loan.trust == 0, "quitar depois do calote rendeu confiança")
	_check(not loan.blocks_shop(), "loja seguiu travada depois de quitar")
	game._dialogue().clear()

	# Emprestimo pago em dia: cobra na chegada e rende confianca.
	game.score = 0
	_check(loan.borrow(0) and loan.due == 650, "faixa 1 com juro de calote: deve %d" % loan.due)
	game.score = 700
	_revisit()
	_tick(0.2)
	_check(not loan.has_debt() and int(game.score) == 50, "cobrança na chegada: deve %d, pontos %d" % [loan.due, game.score])
	_check(loan.trust == 1 and loan.unlocked_tiers() == 2, "pagar em dia não liberou crédito")
	_check(is_equal_approx(loan.tier_rate(0), 0.25), "juro com confiança: %.2f" % loan.tier_rate(0))
	game._dialogue().clear()

	# Ganancia: recebe o normal, deve o dobro em pontos.
	chips.active[RTQuantumChipController.GANANCIA] = true
	game.score = 0
	var normal_due: int = RTMerchantLoan.round_points(500.0 * (1.0 + loan.tier_rate(0)))
	_check(absi(loan.tier_due(0) - normal_due * 2) <= RTMerchantLoan.ROUND_TO * 2, "Ganância deveria dobrar a conta: %d vs %d" % [loan.tier_due(0), normal_due])
	_check(loan.borrow(0), "não pegou com Ganância")
	_check(int(game.score) == 500, "empréstimo rendeu em dobro com Ganância: %d" % game.score)
	chips.active.erase(RTQuantumChipController.GANANCIA)

	# Dois calotes seguidos: perdoa e fecha o cofre.
	game.score = 0
	_revisit()
	_tick(4.6)
	game._dialogue().clear()
	_check(loan.has_debt() and loan.consecutive_defaults == 1, "primeiro calote seguido")
	_revisit()
	_tick(4.6)
	game._dialogue().clear()
	_check(loan.closed and not loan.has_debt(), "segundo calote não fechou o cofre")
	_check(loan.borrow_block_reason() == "fechado", "cofre fechado ainda empresta")

	# Save da run e multiplayer.
	var saved: Dictionary = loan.save_state()
	loan.reset_run()
	_check(not loan.closed and loan.visit == 0, "reset da run não limpou o cofre")
	loan.load_state(saved)
	_check(loan.closed and loan.defaults == saved["defaults"], "save do cofre não voltou")
	loan.reset_run()
	game.is_multiplayer = true
	_check(loan.borrow_block_reason() == "multiplayer", "cofre deveria travar em sala multiplayer")
	game.is_multiplayer = false
	_check(game._quantum_chips().is_active(RTQuantumChipController.GANANCIA) == false, "chip vazou do teste")
	game._dialogue().clear()
	dim.leave(false)
	game.mode = "game"
