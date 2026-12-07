extends SceneTree
## Lote 04/12: Boss 1 mais rapido e com alcance do mapa inteiro, mare do DNA do
## Caranguejo parada no mundo e mais opaca, bau raro do Mercador a cada 4 fases.
## godot4 --headless --path . --audio-driver Dummy --script tests/batch_dec04_reach_tide_chest_smoke.gd

const UserFileGuard = preload("res://tests/support/user_file_guard.gd")

var game: Node
var failures: Array[String] = []
var guards: Array = []
var notes: Array[String] = []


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
	_test_boss1_bubble_crosses_map()
	_test_boss1_retaliation_and_cap()
	_test_boss1_other_abilities()
	_test_tide_world_space()
	_test_chest()
	for guard in guards:
		guard.restore()
	if failures.is_empty():
		print("BATCH_DEC04_REACH_TIDE_CHEST_SMOKE_OK " + " ".join(notes))
		quit(0)
		return
	for failure in failures:
		push_error("BATCH_DEC04_FAIL " + failure)
	quit(1)


# ================================================================ Boss 1
func _setup_boss1() -> void:
	game.current_phase = 1
	game.boss_active = true
	game.boss_dead = false
	game.boss_hp_max = 4000.0
	game.boss_hp = 4000.0
	game.player_hp_max = 400
	game.player_hp = 400
	game.enemy_bullets.clear()
	game.boss_attacks.clear()
	game.boss_transition_waves.clear()
	game.boss1_absorb_timer = 0.0


func _test_boss1_bubble_crosses_map() -> void:
	_setup_boss1()
	var world: Vector2 = game.WORLD_SIZE
	var origin := Vector2(60.0, 60.0)
	var dir: Vector2 = (world - origin).normalized()
	# Jogadora fora da diagonal: a bolha nao pode bater nela no caminho.
	game.player_pos = Vector2(world.x * 0.85, world.y * 0.15)
	game._spawn_boss_pressure_bubble(origin, dir, 30.0, 1.34, game.BOSS1_ABSORB_BUBBLE_SCALE)
	_check(game.enemy_bullets.size() == 1, "bolha nao nasceu")
	var bubble: Dictionary = game.enemy_bullets[0]
	var final_mult: float = float(bubble["speed_mult"])
	_check(is_equal_approx(final_mult, 1.34 * RTBoss1Reach.SPEED_MULT), "bolha sem a aceleracao 1.5x: %.3f" % final_mult)
	var old_speed := 210.0 * 1.34
	var new_speed := 210.0 * final_mult
	_check(new_speed / old_speed >= 1.4 and new_speed / old_speed <= 1.8, "aceleracao fora de 1.4-1.8x")
	var reach_by_life: float = float(bubble["life"]) * new_speed
	_check(reach_by_life >= world.length(), "vida da bolha nao cobre a diagonal (%.0f < %.0f)" % [reach_by_life, world.length()])
	var dt := 1.0 / 30.0
	var frames := 0
	var traveled := 0.0
	var last_pos: Vector2 = origin
	var step_ok := true
	while not game.enemy_bullets.is_empty() and frames < 2000:
		frames += 1
		game._update_enemy_bullets(dt)
		if game.enemy_bullets.is_empty():
			break
		var now_pos: Vector2 = Vector2(game.enemy_bullets[0]["pos"])
		if absf(now_pos.distance_to(last_pos) - new_speed * dt) > 0.5:
			step_ok = false
		last_pos = now_pos
		traveled = origin.distance_to(now_pos)
	_check(step_ok, "bolha nao andou na velocidade nova")
	_check(game.player_hp == 400, "bolha bateu na jogadora fora do caminho")
	_check(traveled >= world.length() - 80.0, "bolha sumiu antes de cruzar o mapa (%.0f de %.0f)" % [traveled, world.length()])
	_check(RTBoss1Reach.outside_world(last_pos, world, RTBoss1Reach.WORLD_MARGIN - 30.0), "bolha acabou antes da borda: %s" % str(last_pos))
	notes.append("bubble=%.0fpx/s(old %.0f) crossed=%.0f/%.0f world=%s" % [new_speed, old_speed, traveled, world.length(), str(world)])


func _test_boss1_retaliation_and_cap() -> void:
	_setup_boss1()
	game.boss_pos = game.WORLD_SIZE * 0.5
	game.player_pos = game.boss_pos + Vector2(500.0, 0.0)
	game.boss_attacks.append({"kind": "absorb_retaliation", "age": 0.0, "duration": 4.2, "absorbed": 900.0, "bursts": game.BOSS1_ABSORB_RETALIATE_BURSTS, "shots_per_burst": 3, "fired": 0, "spawn_cd": 0.0, "spin": 0.0})
	var dt := 1.0 / 30.0
	var peak := 0
	var oldest_life := 0.0
	for i in range(int(4.4 / dt)):
		game._update_boss_attacks(dt)
		game.player_pos = game.boss_pos + Vector2(0.0, -2000.0)
		game._update_enemy_bullets(dt)
		peak = maxi(peak, game.enemy_bullets.size())
	_check(peak >= 40, "devolucao soltou poucas bolhas (%d)" % peak)
	_check(peak <= RTBoss1Reach.BUBBLE_CAP, "bolhas passaram do teto (%d)" % peak)
	for bullet in game.enemy_bullets:
		var m: float = float(bullet.get("speed_mult", 0.0))
		_check(m >= 1.34 * RTBoss1Reach.SPEED_MULT - 0.001 and m <= 1.8 * RTBoss1Reach.SPEED_MULT + 0.001, "bolha da devolucao com velocidade errada %.2f" % m)
		oldest_life = maxf(oldest_life, float(bullet.get("life", 0.0)))
	# 3 s depois da ultima rajada, no mapa antigo (2,7 s) todas ja teriam sumido.
	_check(not game.enemy_bullets.is_empty(), "bolhas da devolucao sumiram por tempo")
	# Teto: muitas bolhas de uma vez ficam limitadas, as mais antigas saem.
	game.enemy_bullets.clear()
	game.enemy_bullets.append({"pos": Vector2(10, 10), "dir": Vector2.RIGHT, "life": 3.0, "damage": 1.0, "type": "arauto_shot"})
	for i in range(200):
		game._spawn_boss_pressure_bubble(game.boss_pos, Vector2.RIGHT.rotated(float(i) * 0.1), 10.0, 1.22)
	var bubbles: int = game.enemy_bullets.filter(func(b): return String(b.get("type", "")) == RTBoss1Reach.BUBBLE_TYPE).size()
	_check(bubbles == RTBoss1Reach.BUBBLE_CAP, "teto de bolhas nao segurou: %d" % bubbles)
	_check(game.enemy_bullets.any(func(b): return String(b.get("type", "")) == "arauto_shot"), "o teto tirou bala que nao era do caranguejo")
	game.enemy_bullets.clear()
	game.boss_attacks.clear()
	notes.append("retaliation_peak=%d cap=%d" % [peak, RTBoss1Reach.BUBBLE_CAP])


func _test_boss1_other_abilities() -> void:
	_setup_boss1()
	# Mare: cruza o mapa em 4,2/1,5 = 2,8 s e a passagem rapida nao pula a jogadora.
	game._add_boss_tide()
	var tide: Dictionary = game.boss_attacks.back()
	_check(is_equal_approx(float(tide["duration"]), 4.2 / RTBoss1Reach.SPEED_MULT), "mare sem a aceleracao")
	_check(RTBoss1Reach.tide_crossed(100.0, 260.0, 180.0, 42.0) and not RTBoss1Reach.tide_crossed(100.0, 260.0, 320.0, 42.0), "varredura da mare errada")
	tide["horizontal"] = true
	tide["positive"] = true
	tide["age"] = 0.0
	tide["duration"] = 0.2
	game.player_pos = Vector2(game.WORLD_SIZE.x * 0.5, game.WORLD_SIZE.y * 0.5)
	game.player_hp = 400
	for i in range(8):
		game._update_boss_attacks(1.0 / 30.0)
	_check(game.player_hp < 400 or bool(tide.get("hit", false)), "mare rapida atravessou a jogadora sem acertar")
	game.boss_attacks.clear()
	# Ondas do cerco: vivem ate o canto mais distante (antes: raio 1250 / 7,5 s).
	var center: Vector2 = game.WORLD_SIZE * 0.5
	var corner: float = RTBoss1Reach.far_corner_distance(center, game.WORLD_SIZE)
	var wave := {"pos": center, "radius": corner - 10.0, "speed": game.BOSS_STAGE_WAVE_SPEED, "width": 20.0, "age": 3.0, "warning": 0.9}
	_check(RTBoss1Reach.stage_wave_alive(wave, game.WORLD_SIZE), "onda do cerco cortada antes do canto")
	wave["radius"] = corner + 200.0
	_check(not RTBoss1Reach.stage_wave_alive(wave, game.WORLD_SIZE), "onda do cerco nao termina depois do canto")
	_check(is_equal_approx(game.BOSS_STAGE_WAVE_SPEED, 230.0 * RTBoss1Reach.SPEED_MULT), "onda do cerco sem 1.5x")
	# Onda temporal: 1.5x ate o teto antigo.
	_check(is_equal_approx(RTBoss1TideUlt.wave_speed(400.0), (200.0 + 0.45 * 400.0) * 1.5), "onda temporal sem 1.5x")
	_check(RTBoss1TideUlt.wave_speed(99999.0) <= RTBoss1TideUlt.WAVE_MAX_SPEED, "onda temporal passou do teto")
	# Jato d'agua: 1.4x e vai ate sair do mapa (antes parava em 1500 px).
	var ult := RTBoss1TideUlt.new()
	ult.configure(game)
	var origin := Vector2(40.0, 40.0)
	game.player_pos = Vector2(game.WORLD_SIZE.x * 0.9, 60.0)
	ult._fire_jet({"origin": origin, "dir": (game.WORLD_SIZE - origin).normalized()})
	var max_travel := 0.0
	var frames := 0
	while not ult.drops.is_empty() and frames < 900:
		frames += 1
		ult._update_drops(1.0 / 30.0)
		for d in ult.drops:
			max_travel = maxf(max_travel, float(d["travel"]))
	_check(max_travel >= minf(game.WORLD_SIZE.length() - 120.0, 1500.0 + 1.0) and max_travel > 1500.0, "jato parou antes de cruzar o mapa (%.0f)" % max_travel)
	notes.append("jet_travel=%.0f tide=%.1fs stage_wave=%.0f" % [max_travel, 4.2 / RTBoss1Reach.SPEED_MULT, game.BOSS_STAGE_WAVE_SPEED])


# ================================================================ mare
func _test_tide_world_space() -> void:
	var world: Vector2 = Vector2(3200.0, 2250.0)
	var view := Vector2(1280.0, 720.0)
	var cam_a := Vector2(400.0, 300.0)
	var cam_b := cam_a + Vector2(237.0, 141.0)
	var a: Array[Vector2] = RTBossDnaFx.tide_tile_centers(cam_a, view, world)
	var b: Array[Vector2] = RTBossDnaFx.tide_tile_centers(cam_b, view, world)
	_check(not a.is_empty() and not b.is_empty(), "mare sem faixas na tela")
	# Faixa visivel nas duas cameras esta no MESMO ponto do mundo; na tela ela
	# anda exatamente o contrario da camera.
	var overlap := Rect2(cam_b, view - (cam_b - cam_a))
	var shared := 0
	for center in a:
		if overlap.has_point(center):
			shared += 1
			_check(b.has(center), "faixa da mare mudou de lugar no mundo quando a camera andou: %s" % str(center))
	_check(shared >= 2, "poucas faixas em comum para comparar (%d)" % shared)
	for center in a:
		_check(Rect2(Vector2.ZERO, world).grow(RTBossDnaFx.TIDE_TILE.y).has_point(center), "faixa da mare fora do mapa")
	# Camera fora do mapa: nada da mare la fora.
	_check(RTBossDnaFx.tide_tile_centers(Vector2(-5000.0, -5000.0), view, world).is_empty(), "mare desenhada fora do mapa")
	_check(RTBossDnaFx.TIDE_ALPHA >= 0.6 and RTBossDnaFx.TIDE_ALPHA > 0.42, "mare nao ficou mais opaca")
	notes.append("tide_tiles=%d shared=%d alpha=%.2f" % [a.size(), shared, RTBossDnaFx.TIDE_ALPHA])


# ================================================================ bau
func _key(code: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	return ev


func _touch(pos: Vector2) -> InputEventScreenTouch:
	var ev := InputEventScreenTouch.new()
	ev.position = pos
	ev.pressed = true
	return ev


func _reveal_dialogue() -> void:
	var talk: RTDialogueController = game._dialogue()
	var guard := 0
	while talk.busy() and not talk.awaiting_choice() and guard < 40:
		guard += 1
		talk.grace = 0.0
		talk.revealed = 99999.0
		if talk.awaiting_choice():
			break
		talk.advance_input()
	talk.grace = 0.0
	talk.revealed = 99999.0


func _test_chest() -> void:
	game.boss_active = false
	game.enemy_bullets.clear()
	game.boss_attacks.clear()
	game._merchant_npc().seen["intro"] = true
	var dim: RTMerchantDimension = game._merchant_dimension()
	var chest: RTMerchantRareChest = dim.chest
	chest.reset_run()
	# Raros elegiveis: libera os que a run de teste tiver travados.
	if chest.rare_pool().is_empty():
		for card in game.CARDS:
			if game._is_rare_card(card):
				game.unlocked_card_ids[game._card_id(card)] = true
	var pool: Array = chest.rare_pool()
	_check(not pool.is_empty(), "nenhum raro elegivel para o bau")
	_check(dim.enter(), "oficina nao abriu")
	game.mode = "game"
	# Marcos: 4a, 8a, 12a fase.
	var offered: Array = []
	for n in range(0, 13):
		game.dimension_route_completed_count = n
		if chest.available():
			offered.append(n)
	_check(offered == [4, 8, 12], "bau apareceu fora da 4a/8a/12a fase: %s" % str(offered))
	# Preco: 2,75x o raro da vitrine naquele momento.
	game.card_cost = 1000
	game.shop_endurance_discount = 0.0
	_check(chest.price() == RTMerchantLoan.round_points(1000.0 * RTMerchantRareChest.PRICE_MULT), "preco sem desconto errado: %d" % chest.price())
	game.shop_endurance_discount = 0.12
	var rare_now: int = game._effective_card_price(pool[0])
	_check(chest.price() == RTMerchantLoan.round_points(float(rare_now) * RTMerchantRareChest.PRICE_MULT), "preco nao segue o raro da vitrine (%d vs raro %d)" % [chest.price(), rare_now])
	_check(float(chest.price()) >= 2.5 * float(rare_now) and float(chest.price()) <= 3.0 * float(rare_now) + 10.0, "preco fora de 2,5-3x")
	game.shop_endurance_discount = 0.0
	var price: int = chest.price()
	# Sem pontos: recusa e nao abre a roleta.
	game.dimension_route_completed_count = 4
	game.score = price - 10
	_check(not chest.buy(), "comprou sem pontos")
	_check(game.mode == "game" and not chest.has_pending(), "roleta abriu sem pontos")
	game._dialogue().clear()
	# Proposta ao encostar no balcao.
	game.score = price + 777
	chest.proposed_visit = false
	dim.talked_this_visit = true
	dim.counter_armed = true
	game.player_pos = RTMerchantDimension.MERCHANT_POS
	dim.update(1.0 / 30.0)
	_reveal_dialogue()
	var talk: RTDialogueController = game._dialogue()
	_check(talk.awaiting_choice(), "Mercador nao fez a proposta do bau no balcao")
	var labels: Array = talk.choice_labels()
	_check(not labels.is_empty() and String(labels[0]).begins_with("ABRIR O BAÚ"), "proposta sem a opcao de abrir: %s" % str(labels))
	var cost_before: int = game.card_cost
	var score_before: int = game.score
	talk.choose(0)
	_check(game.mode == RTMerchantRareChest.MODE, "roleta nao abriu ao comprar")
	var prize: Dictionary = chest.prize
	_check(game._is_rare_card(prize), "premio nao e raro")
	_check(pool.any(func(c): return game._card_id(c) == game._card_id(prize)), "premio fora do pool de raros elegiveis")
	_check(not game._card_at_max(prize), "premio no maximo de copias")
	_check(chest.reel.size() == RTMerchantRareChest.REEL_LENGTH and game._card_id(chest.reel[RTMerchantRareChest.STOP_INDEX]) == game._card_id(prize), "roleta nao para na sorteada")
	var count_before: int = game._card_count(prize)
	# Giro: desacelera e para exatamente na sorteada.
	_check(RTMerchantRareChest.reel_position(0.0) == 0.0 and is_equal_approx(RTMerchantRareChest.reel_position(RTMerchantRareChest.SPIN_TIME), float(RTMerchantRareChest.STOP_INDEX)), "posicao da fita errada")
	var early_speed: float = RTMerchantRareChest.reel_position(0.3) - RTMerchantRareChest.reel_position(0.0)
	var late_speed: float = RTMerchantRareChest.reel_position(RTMerchantRareChest.SPIN_TIME) - RTMerchantRareChest.reel_position(RTMerchantRareChest.SPIN_TIME - 0.3)
	_check(late_speed < early_speed * 0.2, "roleta nao desacelera")
	for i in range(int(ceil(RTMerchantRareChest.SPIN_TIME / 0.1)) + 1):
		chest.update(0.1)
	_check(chest.revealed() and game.mode == RTMerchantRareChest.MODE, "roleta fechou sozinha depois de parar")
	_check(game._card_count(prize) == count_before and game.score == score_before, "item/pontos mudaram antes do toque")
	# Espera muito: continua na tela sem entregar.
	for i in range(100):
		chest.update(0.1)
	_check(game._card_count(prize) == count_before and chest.has_pending(), "entregou sem o toque")
	# Toque fora do botao nao pega.
	chest.take_rect = Rect2(Vector2(900.0, 560.0), Vector2(240.0, 64.0))
	chest.handle_input(_touch(Vector2(100.0, 100.0)))
	_check(game._card_count(prize) == count_before, "toque fora do PEGAR entregou")
	# Toque no PEGAR entrega pelo caminho normal.
	chest.handle_input(_touch(chest.take_rect.get_center()))
	_check(game._card_count(prize) == count_before + 1, "PEGAR nao entregou o item")
	_check(game.score == score_before - price, "pontos nao debitados certo (%d -> %d, preco %d)" % [score_before, game.score, price])
	_check(game.card_cost > cost_before, "card_cost nao subiu como numa compra normal")
	_check(game.mode == "game", "nao voltou ao jogo depois de pegar")
	# Exatamente uma vez.
	_check(not chest.claim(), "claim repetido aceito")
	chest.handle_input(_key(KEY_E))
	_check(game._card_count(prize) == count_before + 1 and chest.delivered == 1, "entregou mais de uma vez")
	_check(not chest.available(), "bau continua a venda no mesmo marco")
	game.dimension_route_completed_count = 5
	_check(not chest.available(), "bau na 5a fase")
	game.dimension_route_completed_count = 8
	_check(chest.available(), "bau nao voltou na 8a fase")
	# Desktop: tecla pula o giro e, depois da folga, pega.
	game.score = chest.price() + 50
	game.mode = "game"
	game._dialogue().clear()
	_check(chest.buy(), "segunda compra (8a fase) falhou")
	var prize2: Dictionary = chest.prize
	var count2: int = game._card_count(prize2)
	chest.handle_input(_key(KEY_E))
	_check(chest.revealed() and game._card_count(prize2) == count2, "tecla no giro entregou em vez de pular")
	chest.handle_input(_key(KEY_E))
	_check(game._card_count(prize2) == count2, "a mesma tecla que pulou ja pegou (sem folga)")
	chest.update(RTMerchantRareChest.TAKE_LOCK + 0.05)
	chest.handle_input(_key(KEY_ENTER))
	_check(game._card_count(prize2) == count2 + 1 and chest.delivered == 2, "Enter nao pegou")
	# Online: sem bau (sorte teria de vir da autoridade).
	game.dimension_route_completed_count = 12
	game.is_multiplayer = true
	_check(not chest.available(), "bau oferecido em sala online")
	game.is_multiplayer = false
	# Save/load com item pago e nao pego volta para o PEGAR.
	chest.start_roll(Dictionary(pool[0]).duplicate(true), 100, pool)
	var saved: Dictionary = dim.save_state()
	chest.close()
	chest._clear_roll()
	dim.load_state(saved)
	game.mode = "game"
	chest.update_world()
	_check(game.mode == RTMerchantRareChest.MODE and chest.revealed() and chest.has_pending(), "item pendente nao voltou depois de carregar")
	chest._clear_roll()
	chest.close()
	dim.leave(false)
	notes.append("chest_offers=%s price=%d prize=%s" % [str(offered), price, String(prize.get("name", ""))])
