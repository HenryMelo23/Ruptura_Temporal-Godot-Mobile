extends Node
class_name RTShopController

## Local controller for the shop screen.
##
## The main game still owns shop rules, economy, multiplayer and card effects.
## This node owns the shop presentation lifecycle and translates input into
## calls to that game contract. Keeping the boundary here lets the UI move out
## of main.gd incrementally without introducing a second source of truth.

signal purchase_committed(card: Dictionary, paid_price: int)
signal interaction_changed(kind: String)

const AuraSystem = preload("res://scripts/aura_system.gd")
const SHOP_SPEND_ANIM_TIME: float = 0.72

var game: Object
var presentation = preload("res://scripts/ui/shop_presentation.gd").new()
var bargain_exit_confirmation_pending: bool = false


func configure(game_owner: Object) -> void:
	game = game_owner


func reset() -> void:
	presentation.reset()
	bargain_exit_confirmation_pending = false


func begin(kind: String, cards: Array, index: int = -1) -> void:
	presentation.begin(kind, cards, index)
	interaction_changed.emit(kind)


func busy() -> bool:
	return presentation.busy()


func can_exit() -> bool:
	if game == null:
		return not presentation.busy()
	return not purchase_animating() and not presentation.busy()


func bargain_discount_rate_for_offer(slot_index: int, generation_type: String, generation_index: int, card_id: String) -> float:
	if not game._bargain_discount_active_for_shop() or slot_index < 0 or card_id == "":
		return 0.0
	var session: Dictionary = game.shop_bargain_discount_session
	var min_rate: float = clampf(float(session.get("min", session.get("rate", 0.0))), 0.0, 0.75)
	var max_rate: float = clampf(float(session.get("max", min_rate)), min_rate, 0.75)
	var min_percent: int = clampi(int(ceil(min_rate * 100.0)), 0, 75)
	var max_percent: int = clampi(int(floor(max_rate * 100.0)), min_percent, 75)
	var offer_key: String = "%s:%d:%d:%d:%s:%d:%s" % [
		String(session.get("event_id", "")), int(session.get("seed", 0)),
		int(session.get("visit_index", game.shop_visit_index)), generation_index,
		generation_type, slot_index, card_id
	]
	var percent_span: int = maxi(1, max_percent - min_percent + 1)
	return float(min_percent + posmod(offer_key.hash(), percent_span)) / 100.0


func apply_bargain_discount_to_shop_picks(picks: Array, generation_type: String = "open", source_slots: Array = []) -> Array:
	if not game._bargain_discount_active_for_shop() or picks.is_empty():
		return picks
	var session: Dictionary = game.shop_bargain_discount_session
	var min_rate: float = clampf(float(session.get("min", session.get("rate", 0.0))), 0.0, 0.75)
	var max_rate: float = clampf(float(session.get("max", min_rate)), min_rate, 0.75)
	if max_rate <= 0.0:
		return picks
	var seed: int = int(session.get("seed", 0))
	var candidates: Array = []
	for i in range(picks.size()):
		var card: Dictionary = picks[i]
		if game._is_empty_shop_slot(card) or bool(card.get("locked_slot", false)) or bool(card.get("burned", false)):
			continue
		var card_id: String = game._card_id(card)
		var offer_slot: int = int(source_slots[i]) if i < source_slots.size() else i
		var score: int = abs(("%d:%d:%d:%s:%d:%s" % [seed, game.shop_visit_index, game.shop_generation_index, generation_type, offer_slot, card_id]).hash())
		candidates.append({"index": i, "slot": offer_slot, "score": score})
	if candidates.is_empty():
		return picks
	candidates.sort_custom(func(a, b): return int(Dictionary(a).get("score", 0)) < int(Dictionary(b).get("score", 0)))
	var result: Array = picks.duplicate(true)
	for candidate_index in range(mini(candidates.size(), 2)):
		var slot_index: int = int(Dictionary(candidates[candidate_index]).get("index", -1))
		if slot_index < 0 or slot_index >= result.size():
			continue
		var offer_slot: int = int(Dictionary(candidates[candidate_index]).get("slot", slot_index))
		var discounted: Dictionary = Dictionary(result[slot_index]).duplicate(true)
		var base_price: int = game._bargain_base_card_price(discounted)
		var card_id: String = game._card_id(discounted)
		var rate: float = bargain_discount_rate_for_offer(offer_slot, generation_type, game.shop_generation_index, card_id)
		discounted.merge({
			"bargain_discount_rate": rate,
			"bargain_base_price": base_price,
			"bargain_final_price": game._bargain_discounted_price(base_price, rate),
			"bargain_discount_id": String(session.get("event_id", "")),
			"bargain_discount_category_id": String(session.get("category_id", session.get("id", ""))),
			"bargain_discount_min": min_rate,
			"bargain_discount_max": max_rate,
			"bargain_discount_visit": game.shop_visit_index,
			"bargain_discount_generation": game.shop_generation_index,
			"bargain_discount_generation_type": generation_type,
			"bargain_discount_slot": offer_slot,
			"bargain_discount_offer_key": "%s:%d:%d:%d" % [card_id, game.shop_visit_index, game.shop_generation_index, offer_slot],
			"bargain_discount_label": "DESCONTAO -%d%%" % int(round(rate * 100.0))
		}, true)
		result[slot_index] = discounted
	return result


func update_countdown(delta: float) -> void:
	if not game.boss1_rewind_sequence.is_empty() or not game.boss1_time_wave.is_empty():
		game._update_audio_volumes()
		game._update_game(delta)
		return
	game.forced_shop_timer -= delta
	if game.forced_shop_timer <= 0.0:
		start_opening_animation(true)
		return
	game._update_audio_volumes()
	update_countdown_tick()
	game._update_game(delta * countdown_time_scale())


func start_opening_animation(forced: bool) -> void:
	if game._is_drop_game_mode():
		game.forced_shop_timer = -1.0
		game.mode = "game"
		return
	if not game.boss1_rewind_sequence.is_empty() or not game.boss1_time_wave.is_empty():
		return
	clear_mp_request()
	game.forced_shop_timer = 0.0
	game.shop_opening_timer = game.SHOP_OPENING_ANIM_TIME
	game.shop_opening_forced = forced
	game.mode = "shop_opening"
	game._update_audio_volumes()
	game.screen_shake_timer = max(game.screen_shake_timer, 0.42)
	game.screen_shake_strength = max(game.screen_shake_strength, 18.0)
	game._vibrate(460, 0.88)
	game._play_sfx("shop_countdown_tick", 0.0, 0.7, 0.72)


func update_opening(delta: float) -> void:
	game.shop_opening_timer -= delta
	if game.shop_opening_timer <= 0.0:
		game.shop_opening_timer = 0.0
		open_shop(game.shop_opening_forced)
		return
	game.screen_shake_timer = max(0.0, game.screen_shake_timer - delta)
	if game.shop_opening_timer <= game.SHOP_OPENING_ANIM_TIME * 0.42 and game.shop_opening_timer + delta > game.SHOP_OPENING_ANIM_TIME * 0.42:
		game._vibrate(240, 0.62)
		game._play_sfx("shop_countdown_tick", 0.0, 0.46, 1.08)
	game._update_effects(delta)
	game._update_audio_volumes()


func countdown_time_scale() -> float:
	if game.forced_shop_timer > game.FORCED_SHOP_SLOW_START:
		return 1.0
	var slow_progress: float = clamp(1.0 - game.forced_shop_timer / game.FORCED_SHOP_SLOW_START, 0.0, 1.0)
	return lerp(1.0, game.FORCED_SHOP_MIN_TIME_SCALE, slow_progress)


func countdown_visible_second() -> int:
	return int(ceil(max(0.01, game.forced_shop_timer)))


func countdown_tick_volume() -> float:
	var progress: float = clamp(1.0 - (game.forced_shop_timer - game.FORCED_SHOP_SLOW_START) / max(0.01, game.FORCED_SHOP_WARNING - game.FORCED_SHOP_SLOW_START), 0.0, 1.0)
	return lerp(0.1, 0.7, progress)


func countdown_audio_duck() -> float:
	if game.mode == "shop_opening":
		return 0.28
	if game.mode != "shop_countdown" or game.forced_shop_timer <= 0.0:
		return 1.0
	var progress: float = clamp(1.0 - game.forced_shop_timer / game.FORCED_SHOP_WARNING, 0.0, 1.0)
	return lerp(1.0, 0.32, progress)


func update_countdown_tick() -> void:
	var second: int = countdown_visible_second()
	if second == game.shop_countdown_last_second:
		return
	game.shop_countdown_last_second = second
	game._play_sfx("shop_countdown_tick", 0.0, countdown_tick_volume())


func purchase_animating() -> bool:
	return game.shop_purchase_anim_timer > 0.0 and not game.shop_purchase_pending_card.is_empty()


func rpc_available() -> bool:
	return game._multiplayer_peer_active()


func clear_mp_request() -> void:
	game.shop_mp_request_timer = 0.0
	game.shop_mp_request_incoming = false
	game.shop_mp_request_outgoing = false
	game.buttons.erase("shop_mp_accept")


func next_paid_reroll_cost() -> int:
	if game == null:
		return 0
	var base_cost: int = maxi(1, int(ceil(float(maxi(1, game.card_cost)) * game.SHOP_PAID_REROLL_FIRST_COST_RATIO)))
	var capped_cost: int = maxi(base_cost, int(ceil(float(maxi(1, game.card_cost)) * game.SHOP_PAID_REROLL_CAP_CARD_COST_MULT)))
	var paid_index: int = maxi(0, int(game.shop_paid_rerolls_this_visit))
	var scaled_cost: int = int(ceil(float(base_cost) * pow(maxf(1.0, game.SHOP_PAID_REROLL_MULTIPLIER), float(paid_index))))
	return clampi(scaled_cost, base_cost, capped_cost)


func next_reroll_cost() -> int:
	if game == null or int(game.shop_rerolls) > 0:
		return 0
	return next_paid_reroll_cost()


func can_reroll() -> bool:
	if game == null:
		return false
	if purchase_animating() or busy():
		return false
	if int(game.shop_rerolls) > 0:
		return true
	return int(game.score) >= next_paid_reroll_cost()


func reroll_button_label() -> String:
	if game == null:
		return "REROLL"
	if int(game.shop_rerolls) > 0:
		return "REROLL %d" % int(game.shop_rerolls)
	return "REROLL %d" % next_paid_reroll_cost()


func start_mp_request_overlay(incoming: bool) -> void:
	if not game.is_multiplayer:
		return
	game.shop_mp_request_timer = game.SHOP_MP_REQUEST_TIME
	game.shop_mp_request_incoming = incoming
	game.shop_mp_request_outgoing = not incoming
	if game.mode == "shop_mp_waiting" or game.mode == "shop_mp_requested":
		game.mode = "game"


func mp_request_visible() -> bool:
	return game.is_multiplayer and game.mode == "game" and game.shop_mp_request_timer > 0.0 and (game.shop_mp_request_incoming or game.shop_mp_request_outgoing)


func update_mp_request(delta: float) -> void:
	if not mp_request_visible():
		return
	game.shop_mp_request_timer = max(0.0, game.shop_mp_request_timer - delta)
	if game.shop_mp_request_timer <= 0.0:
		clear_mp_request()


func begin_mp_open_locally() -> void:
	clear_mp_request()
	game.shop_mp_ready_count = 0
	game.shop_mp_expected_count = maxi(1, game._living_run_player_peer_ids().size())
	game.shop_mp_partner_ready = false
	game.shop_mp_ready_to_leave = false
	if game.is_dead or game.online_local_spectator:
		game.mode = "shop_mp_waiting"
		game._update_audio_volumes()
		return
	start_opening_animation(false)


func accept_mp_request() -> void:
	if not game.shop_mp_request_incoming:
		return
	if rpc_available():
		game.rpc("_rpc_accept_shop")
	game.shop_mp_request_incoming = false
	game.shop_mp_request_outgoing = true


func request_exit_or_finish() -> void:
	if not can_exit():
		return
	if not game.is_dead and not game.online_local_spectator and game.has_method("_bargain_discount_active_for_shop") and game._bargain_discount_active_for_shop():
		bargain_exit_confirmation_pending = true
		interaction_changed.emit("bargain_exit_confirmation")
		game._block_ui_input()
		return
	_commit_exit_or_finish()


func _commit_exit_or_finish() -> void:
	# Na oficina o portao do grupo e o portal de saida, nao a tela de cartas:
	# quem termina de comprar volta a andar e corre para a saida.
	if game._merchant_dimension().active:
		finish()
		return
	if game.is_multiplayer:
		if game.is_dead or game.online_local_spectator:
			game.mode = "shop_mp_waiting"
			game._update_audio_volumes()
			return
		game.shop_mp_ready_to_leave = true
		if rpc_available():
			game.rpc("_rpc_shop_ready")
		if not game._check_shop_mp_exit():
			game.mode = "shop_mp_waiting"
			game._update_audio_volumes()
	else:
		finish()


func bargain_exit_confirmation_active() -> bool:
	return bargain_exit_confirmation_pending


func confirm_bargain_exit() -> void:
	if not bargain_exit_confirmation_pending:
		return
	bargain_exit_confirmation_pending = false
	_commit_exit_or_finish()


func cancel_bargain_exit() -> void:
	if not bargain_exit_confirmation_pending:
		return
	bargain_exit_confirmation_pending = false
	game.shop_mp_ready_to_leave = false
	interaction_changed.emit("bargain_exit_cancelled")


func handle_key(event: InputEventKey) -> bool:
	if not bargain_exit_confirmation_pending:
		return false
	if event.keycode in [KEY_ENTER, KEY_SPACE]:
		confirm_bargain_exit()
	elif event.keycode == KEY_ESCAPE:
		cancel_bargain_exit()
	return true


func open_shop(forced: bool) -> void:
	if game._is_drop_game_mode():
		game.mode = "game"
		return
	if game.mode == "shop":
		return
	if not forced:
		if game.shop_opening_manual_already_tracked:
			game.shop_opening_manual_already_tracked = false
		else:
			track_manual_opening()
	else:
		game.shop_opening_manual_already_tracked = false
		game.shop_manual_visit_active = false
		game.shop_manual_visit_grace_on_close = false
	game.shop_manual_reopen_warning_until_ms = 0
	game.shop_manual_reopen_warning_text = ""
	game.shop_endurance_discount = game._shop_endurance_discount_from_elapsed(game.shop_auto_elapsed)
	game.previous_mode = "game"
	game.mode = "shop"
	game._update_audio_volumes()
	game.shop_rerolls = game.SHOP_FREE_REROLLS_PER_VISIT
	var rift_entry: bool = game.shop_rift_controller.apply_entry_bonus()
	game.shop_paid_rerolls_this_visit = 0
	reset()
	game.shop_mp_ready_count = 0
	game.shop_mp_expected_count = maxi(1, game._living_run_player_peer_ids().size())
	game.shop_purchase_anim_timer = 0.0
	game.shop_purchase_pending_card = {}
	game.shop_purchase_pending_can_continue = false
	game.shop_purchase_pending_price = 0
	game.shop_spend_anim_timer = 0.0
	game.shop_spend_anim_amount = 0
	game.shop_purchases_this_visit = 0
	game.shop_mp_ready_to_leave = false
	game.shop_mp_partner_ready = false
	clear_mp_request()
	game._begin_shop_visit()
	game.unlock_feed.begin_shop_visit()
	game.shop_cards = game._roll_shop_cards("open")
	game.shop_selected = 0
	game._record_telemetry_shop_open(forced)
	game.shop_select_pulse_index = 0
	game.shop_select_pulse_timer = 0.2
	game.shop_last_tap_index = -1
	game.shop_last_tap_msec = 0
	if forced and not rift_entry:
		game._add_text("Loja forcada", game.player_pos + Vector2(0, -92), Color(0.0, 1.0, 0.82), 1.4, 26)
	if game.shop_endurance_discount > 0.0:
		game._add_text("RESISTENCIA: -%d%%" % int(round(game.shop_endurance_discount * 100.0)), game.player_pos + Vector2(0, -128), Color(1.0, 0.86, 0.28), 1.6, 24)
	if game.has_method("_bargain_discount_active_for_shop") and game._bargain_discount_active_for_shop():
		var bargain_min: int = int(round(float(game.shop_bargain_discount_session.get("min", game.shop_bargain_discount_session.get("rate", 0.0))) * 100.0))
		var bargain_max: int = int(round(float(game.shop_bargain_discount_session.get("max", game.shop_bargain_discount_session.get("rate", 0.0))) * 100.0))
		game._add_text("DESCONTAO DA CAPSULA %d%%-%d%%" % [bargain_min, bargain_max], game.player_pos + Vector2(-120, -156), Color(1.0, 0.86, 0.24), 1.8, 22)


func track_manual_opening() -> void:
	var grace_reopen: bool = manual_grace_active()
	var rapid: bool = game.time_alive - game.shop_last_manual_open_time <= game.SHOP_MANUAL_REOPEN_COOLDOWN
	if rapid:
		game.shop_recent_manual_open_count += 1
	else:
		game.shop_recent_manual_open_count = 1
	game.shop_last_manual_open_time = game.time_alive
	game.shop_manual_visit_active = true
	game.shop_manual_visit_grace_on_close = not grace_reopen
	if grace_reopen:
		game.shop_manual_grace_reopen_available = false
		game.shop_manual_grace_until = -999.0
		game.shop_manual_reopen_warning_until_ms = 0
		game.shop_manual_reopen_warning_text = ""


func apply_abuse_penalty(reason: String) -> void:
	# Legacy facade kept for older callers/tests. Manual shop spam no longer
	# removes score; the explicit grace/cooldown state handles this flow.
	game._add_text(reason.to_upper(), game.player_pos + Vector2(0, -116), Color(0.0, 1.0, 0.82), 0.9, 18)
	game._vibrate(28, 0.14)


func manual_reopen_would_penalize() -> bool:
	return manual_cooldown_remaining() > 0.0 and not manual_grace_active()


func manual_penalty_value() -> int:
	return 0


func manual_reopen_warning_active() -> bool:
	return manual_grace_active() or game.shop_manual_reopen_warning_until_ms > Time.get_ticks_msec()


func warn_manual_reopen_penalty() -> void:
	game.shop_manual_reopen_warning_until_ms = Time.get_ticks_msec() + game.SHOP_MANUAL_REOPEN_CONFIRM_MS
	game.shop_manual_reopen_warning_text = "Loja disponivel em %.0fs. Pontos preservados." % ceil(manual_cooldown_remaining())
	game._add_text("LOJA EM COOLDOWN %.0fs" % ceil(manual_cooldown_remaining()), game.player_pos + Vector2(0, -112), Color(0.72, 0.9, 1.0), 0.9, 18)
	game._vibrate(32, 0.16)


func manual_grace_remaining() -> float:
	if not game.shop_manual_grace_reopen_available:
		return 0.0
	return maxf(0.0, float(game.shop_manual_grace_until) - float(game.time_alive))


func manual_grace_active() -> bool:
	return manual_grace_remaining() > 0.0


func manual_cooldown_remaining() -> float:
	if manual_grace_active():
		return 0.0
	return maxf(0.0, float(game.shop_manual_cooldown_until) - float(game.time_alive))


func manual_available() -> bool:
	return manual_grace_active() or manual_cooldown_remaining() <= 0.0


func manual_status_text() -> String:
	if game.has_method("_bargain_pending_discount_remaining"):
		var bargain_remaining: float = game._bargain_pending_discount_remaining()
		if bargain_remaining > 0.0 and not is_inf(bargain_remaining):
			return "DESCONTAO %.0fs" % ceil(bargain_remaining)
	if manual_grace_active():
		return "Reabra em %.0fs" % ceil(manual_grace_remaining())
	var remaining: float = manual_cooldown_remaining()
	if remaining > 0.0:
		return "Loja disponivel em %.0fs" % ceil(remaining)
	return ""


func finish_manual_visit() -> void:
	if not game.shop_manual_visit_active:
		return
	var closed_at: float = float(game.time_alive)
	game.shop_manual_cooldown_until = closed_at + game.SHOP_MANUAL_REOPEN_COOLDOWN
	if game.shop_manual_visit_grace_on_close:
		game.shop_manual_grace_until = closed_at + game.SHOP_MANUAL_ACCIDENTAL_CLOSE_GRACE
		game.shop_manual_grace_reopen_available = true
		game.shop_manual_reopen_warning_until_ms = Time.get_ticks_msec() + int(game.SHOP_MANUAL_ACCIDENTAL_CLOSE_GRACE * 1000.0)
		game.shop_manual_reopen_warning_text = "Fechou sem querer? Reabra em ate %.0fs sem perder pontos." % game.SHOP_MANUAL_ACCIDENTAL_CLOSE_GRACE
	else:
		game.shop_manual_grace_until = -999.0
		game.shop_manual_grace_reopen_available = false
		game.shop_manual_reopen_warning_until_ms = 0
		game.shop_manual_reopen_warning_text = ""
	game.shop_manual_cooldown_pulse = 1.0
	game.shop_manual_visit_active = false
	game.shop_manual_visit_grace_on_close = false


func buy_selected_card() -> void:
	if busy() or game.mode != "shop":
		return
	if game.shop_cards.is_empty():
		return
	if purchase_animating():
		return
	var card: Dictionary = game.shop_cards[game.shop_selected]
	if game._is_empty_shop_slot(card):
		game._add_text("VAGA VAZIA", game.player_pos + Vector2(0, -92), Color(0.72, 0.46, 0.32), 0.7, 17)
		return
	var price: int = game._effective_card_price(card)
	if game.score < price:
		game._add_text("PONTOS INSUFICIENTES", game.player_pos + Vector2(0, -92), Color(1.0, 0.56, 0.28), 0.8, 18)
		return
	var next_score: int = game.score - price
	game.shop_purchase_pending_card = card.duplicate(true)
	game.shop_purchase_pending_price = price
	game.shop_purchase_pending_can_continue = next_score > 0
	game.shop_purchase_anim_timer = game.SHOP_PURCHASE_ANIM_TIME
	game.shop_select_pulse_index = game.shop_selected
	game.shop_select_pulse_timer = 0.26


func set_selection(index: int) -> void:
	if purchase_animating() or busy():
		return
	if index < 0 or index >= game.shop_cards.size():
		return
	if game.shop_selected == index:
		return
	game.shop_selected = index
	game.shop_select_pulse_index = index
	game.shop_select_pulse_timer = 0.26


func touch_card(index: int) -> void:
	if purchase_animating() or busy():
		return
	var now_msec: int = Time.get_ticks_msec()
	var is_double_tap: bool = game.shop_last_tap_index == index and now_msec - game.shop_last_tap_msec <= 360
	set_selection(index)
	if is_double_tap:
		game.shop_selected = index
		game.shop_select_pulse_index = index
		game.shop_select_pulse_timer = 0.36
		game._vibrate(42, 0.22)
	game.shop_last_tap_index = index
	game.shop_last_tap_msec = now_msec


func reserve_card(index: int) -> void:
	if purchase_animating() or index < 0 or index >= game.shop_cards.size():
		return
	var card: Dictionary = game.shop_cards[index]
	if game._shop_slot_locked(index):
		begin("unlock", game.shop_cards, index)
		game.shop_locked_slots.erase(game._shop_locked_key(index))
		if game.shop_cards.size() > index:
			game.shop_cards[index].erase("locked_slot")
			game.shop_cards[index].erase("locked_price")
		game._add_text("RESERVA SOLTA", game.player_pos + Vector2(-90, -92), Color(0.4, 0.94, 1.0), 0.9, 17)
		game._vibrate(32, 0.14)
		return
	if busy():
		return
	if not game._can_reserve_shop_card(card):
		return
	if not game._consume_card_count(game.CARD_ESCOLHA_ADIADA_ID):
		return
	begin("lock", game.shop_cards, index)
	var locked: Dictionary = card.duplicate(true)
	var locked_price: int = game._effective_card_price(card)
	locked["locked_slot"] = true
	locked["locked_price"] = locked_price
	game.shop_locked_slots[game._shop_locked_key(index)] = {"card": locked.duplicate(true), "price": locked_price, "locked_at_cost": game.card_cost}
	game.shop_cards[index] = locked
	game.shop_reserved_card_id = ""
	game._add_text("TRAVADA: %s" % String(card.get("nick", card.get("name", ""))), game.player_pos + Vector2(-90, -92), Color(card.get("color", Color.WHITE)), 1.1, 18)
	game._vibrate(44, 0.2)


func reroll() -> void:
	if purchase_animating() or busy():
		return
	var paid_cost: int = 0
	var is_free: bool = game.shop_rerolls > 0
	if is_free:
		game.shop_rerolls -= 1
	else:
		paid_cost = next_paid_reroll_cost()
		if game.score < paid_cost:
			game._add_text("PONTOS INSUFICIENTES", game.player_pos + Vector2(0, -92), Color(1.0, 0.56, 0.28), 0.8, 18)
			game._vibrate(28, 0.16)
			return
		game.score -= paid_cost
		game._play_sfx("shop_spend", 0.01, 0.72, 0.98)
		game.run_points_spent += paid_cost
		game.shop_paid_rerolls_this_visit += 1
		game.shop_spend_anim_amount = paid_cost
		game.shop_spend_anim_timer = SHOP_SPEND_ANIM_TIME
		game._record_telemetry_score_delta(-paid_cost, "shop_reroll")
		game._add_text("REROLL -%d" % paid_cost, game.player_pos + Vector2(0, -104), Color(0.0, 0.86, 1.0), 0.8, 18)
	begin("reroll", game.shop_cards)
	if is_free or paid_cost > 0:
		game.shop_reroll_index += 1
		game._record_telemetry_shop_reroll(is_free, paid_cost)
		game._add_card_unlock_progress("shop_rerolls", 1.0)
		game._merchant_dimension().on_shop_reroll()
		game.shop_cards = game._roll_shop_cards("reroll")
		game.shop_selected = 0
		game.shop_select_pulse_index = 0
		game.shop_select_pulse_timer = 0.2
		game.shop_last_tap_index = -1
		game.shop_last_tap_msec = 0


func finish() -> void:
	bargain_exit_confirmation_pending = false
	game.shop_last_exit_had_purchase = game.shop_purchases_this_visit > 0
	game.shop_last_exit_time = game.time_alive
	game.shop_rift_controller.on_shop_closed()
	finish_manual_visit()
	game.shop_purchase_anim_timer = 0.0
	game.shop_purchase_pending_card = {}
	game.shop_purchase_pending_can_continue = false
	game.shop_purchase_pending_price = 0
	clear_mp_request()
	game.shop_mp_ready_to_leave = false
	game.shop_mp_partner_ready = false
	game.shop_mp_ready_count = 0
	game.shop_mp_expected_count = maxi(1, game._active_run_player_count())
	game.mode = "shop_return"
	game.shop_return_timer = game.SHOP_RETURN_TIME
	game.shop_return_visual_timer = game.SHOP_RETURN_VISUAL_TIME
	game.forced_shop_timer = -1.0
	game.forced_shop_triggered = false
	game.shop_opening_timer = 0.0
	game.shop_opening_forced = false
	game.shop_last_tap_index = -1
	game.shop_last_tap_msec = 0
	game.shop_auto_elapsed = 0.0
	game.shop_endurance_discount = 0.0
	if game.has_method("_consume_bargain_discount_shop_session"):
		game._consume_bargain_discount_shop_session()
	game.next_forced_shop_time = game.shop_auto_interval if game.shop_auto_enabled else INF
	game._update_audio_volumes()
	game._block_ui_input()


func update_return(delta: float) -> void:
	game.shop_return_timer -= delta
	game.shop_return_visual_timer = maxf(0.0, game.shop_return_visual_timer - delta)
	game.shop_manual_cooldown_pulse = maxf(0.0, game.shop_manual_cooldown_pulse - delta * 1.8)
	game._update_effects(delta)
	if game.shop_return_timer <= 0.0:
		game.mode = game.previous_mode if game.previous_mode != "" else "game"
		game.shop_return_timer = 0.0


func update_waiting(delta: float) -> void:
	game._update_effects(delta)
	game._check_shop_mp_exit()


func should_trigger_forced() -> bool:
	if game._is_drop_game_mode():
		return false
	if game.shop_rift_controller.replaces_forced_countdown():
		return false
	if not game.shop_auto_enabled or game.forced_shop_triggered or game.forced_shop_timer >= 0.0 or game.shop_opening_timer > 0.0:
		return false
	return game.shop_auto_elapsed >= game.shop_auto_interval


func set_auto_enabled(enabled: bool) -> void:
	game.shop_auto_enabled = enabled
	game.forced_shop_enabled = enabled
	game.forced_shop_timer = -1.0
	game.forced_shop_triggered = false
	game.shop_opening_timer = 0.0
	game.shop_opening_forced = false
	game.shop_countdown_last_second = -1
	game.shop_auto_elapsed = 0.0
	if enabled:
		game.next_forced_shop_time = game.shop_auto_interval
	else:
		game.next_forced_shop_time = INF
		if game.mode == "shop_countdown" or game.mode == "shop_opening":
			game.mode = "game"
		if game.previous_mode == "shop_countdown":
			game.previous_mode = "game"
		if game.settings_previous_mode == "shop_countdown":
			game.settings_previous_mode = "game"


## A loja manual foi aposentada: a Fenda do Mercador e a unica entrada da loja.
## O atalho segue so para ferramentas de QA (dados QA ou fase inicial forcada).
func manual_dev_access() -> bool:
	return not game._is_drop_game_mode() and (bool(game.qa_data_unlocked) or game._sanitize_forced_initial_phase(game.forced_initial_phase) > 0)


func try_open_manual() -> void:
	if game._is_drop_game_mode():
		return
	if game._local_player_controls_locked():
		return
	if not manual_dev_access() or game.mode != "game":
		return
	if not manual_available():
		warn_manual_reopen_penalty()
		return
	if game._affordable_card_count() <= 0:
		game._add_text("FALTAM PONTOS", game.player_pos + Vector2(0, -96), Color(1.0, 0.56, 0.28), 0.9, 20)
		return
	if not manual_grace_active() and game._maybe_start_context_tutorial(game.TUTORIAL_STATE_SHOP):
		return
	if game.is_multiplayer:
		if mp_request_visible():
			return
		start_mp_request_overlay(false)
		if rpc_available():
			game.rpc("_rpc_request_shop")
		return
	start_opening_animation(false)


func start_forced_countdown() -> void:
	if game._is_drop_game_mode():
		return
	if game._local_player_controls_locked():
		return
	if not game.shop_auto_enabled:
		return
	if game.is_multiplayer and not game._is_world_authority():
		return
	if game.is_multiplayer and game._is_world_authority():
		game.rpc("_rpc_trigger_shop", true)
	game.forced_shop_triggered = true
	game.forced_shop_timer = game.FORCED_SHOP_WARNING
	game.shop_countdown_last_second = -1
	game.mode = "shop_countdown"


func update(delta: float) -> void:
	if game == null:
		return
	presentation.update(delta)
	# Item desbloqueado aparecendo pela primeira vez ganha a etiqueta NOVO.
	game.unlock_feed.note_shop_cards(game.shop_cards)
	game.shop_select_pulse_timer = max(0.0, game.shop_select_pulse_timer - delta)
	game.shop_spend_anim_timer = max(0.0, game.shop_spend_anim_timer - delta)
	game.shop_manual_cooldown_pulse = maxf(0.0, game.shop_manual_cooldown_pulse - delta * 1.8)
	game._update_effects(delta)
	if not game._shop_purchase_animating():
		return
	game.shop_purchase_anim_timer = max(0.0, game.shop_purchase_anim_timer - delta)
	if game.shop_purchase_anim_timer > 0.0:
		return
	var card: Dictionary = game.shop_purchase_pending_card
	var paid_price: int = game.shop_purchase_pending_price
	game.shop_purchase_pending_card = {}
	game.shop_purchase_pending_price = 0
	commit_purchase(card, paid_price, true)
	game.shop_locked_slots.clear()
	game.shop_cards = game._roll_shop_cards("purchase")
	game.shop_selected = clamp(game.shop_selected, 0, max(0, game.shop_cards.size() - 1))
	game.shop_select_pulse_index = game.shop_selected
	game.shop_select_pulse_timer = 0.22
	game.shop_last_tap_index = -1
	game.shop_last_tap_msec = 0
	game.shop_purchase_pending_can_continue = false
	purchase_committed.emit(card, paid_price)
	interaction_changed.emit("purchase_committed")


## Debito e entrega de uma compra. A vitrine chama com from_showcase (ela
## mesma rola a vitrine de novo e avisa depois); fora dela (bau raro do
## Mercador) o caminho e o mesmo, sem mexer na vitrine.
func commit_purchase(card: Dictionary, paid_price: int, from_showcase: bool = false) -> void:
	game.shop_purchases_this_visit += 1
	game.run_points_spent += paid_price
	game._record_telemetry_score_delta(-paid_price, "shop_purchase")
	game._record_telemetry_shop_purchase(card, paid_price)
	game._apply_aura_events(AuraSystem.on_points_spent(game.aura_state, paid_price, game.player_hp_max))
	game.score -= paid_price
	game._play_sfx("shop_spend", 0.01, 0.84, 1.0)
	game.shop_spend_anim_amount = paid_price
	game.shop_spend_anim_timer = SHOP_SPEND_ANIM_TIME
	game._apply_card(card)
	game._register_card_purchase_unlock_progress(card)
	game.card_cost += game._shop_price_increment_after_purchase()
	if from_showcase:
		return
	# A animacao do gasto e da tela da loja; fora dela vira texto no mundo.
	game.shop_spend_anim_timer = 0.0
	game._add_text("-%s" % String(game._format_points(paid_price)), game.player_pos + Vector2(0, -96), Color(1.0, 0.76, 0.12), 1.3, 22)
	purchase_committed.emit(card, paid_price)


func draw(viewport: Vector2) -> void:
	if game == null:
		return
	presentation.draw(game, viewport)
	if bargain_exit_confirmation_pending:
		presentation.draw_bargain_exit_confirmation(game, viewport)


func draw_exit(viewport: Vector2) -> void:
	if game == null:
		return
	presentation.draw_exit(game, viewport)


func draw_waiting(viewport: Vector2) -> void:
	if game == null:
		return
	presentation.draw_waiting(game, viewport)


func layout(viewport: Vector2) -> Dictionary:
	return presentation.layout(viewport)


func handle_touch(pos: Vector2, viewport: Vector2) -> void:
	if game == null or game._shop_purchase_animating() or presentation.busy():
		return
	if bargain_exit_confirmation_pending:
		var confirmation: Dictionary = presentation.bargain_exit_confirmation_layout(viewport)
		if Rect2(confirmation.get("confirm", Rect2())).has_point(pos):
			confirm_bargain_exit()
		elif Rect2(confirmation.get("cancel", Rect2())).has_point(pos):
			cancel_bargain_exit()
		return
	if not game._is_portrait(viewport):
		var areas: Dictionary = presentation.layout(viewport)
		if Rect2(areas.buy).has_point(pos):
			game._buy_selected_card()
		elif Rect2(areas.exit).has_point(pos):
			game._request_shop_exit_or_finish()
		elif Rect2(areas.reroll).has_point(pos):
			game._reroll_shop()
		elif Rect2(areas.deck).has_point(pos) and game._deck_total_cards() > 0:
			game._open_deck("shop")
		elif game.buttons.has("shop_burn_%d" % game.shop_selected) and Rect2(game.buttons["shop_burn_%d" % game.shop_selected]).has_point(pos):
			game._burn_shop_card(game.shop_selected)
		else:
			for i in range(mini(3, game.shop_cards.size())):
				if Rect2(areas.cards[i]).has_point(pos):
					game._touch_shop_card(i)
		return
	for i in range(game.shop_cards.size()):
		var burn_key: = "shop_burn_%d" % i
		if game.buttons.has(burn_key) and Rect2(game.buttons[burn_key]).has_point(pos):
			game._burn_shop_card(i)
			return
	var round_r: float = game._shop_round_button_radius(viewport) + 10.0
	if pos.distance_to(game._shop_reroll_center(viewport)) <= round_r:
		game._reroll_shop()
		return
	if pos.distance_to(game._shop_deck_center(viewport)) <= round_r and game._deck_total_cards() > 0:
		game._open_deck("shop")
		return
	if game._is_portrait(viewport):
		var card_w: float = viewport.x * 0.74
		var card_h: float = min(242.0, viewport.y * 0.19)
		for i in range(game.shop_cards.size()):
			var card_x: float = viewport.x * 0.5 - card_w * 0.5
			var card_y: float = 188.0 + i * (card_h + 22.0)
			if Rect2(card_x, card_y, card_w, card_h).has_point(pos):
				game._touch_shop_card(i)
				return

		var portrait_btn_h: float = 44.0
		var portrait_btn_w: float = viewport.x * 0.4
		var portrait_btn_y: float = viewport.y - portrait_btn_h - 24.0
		var portrait_buy_rect: = Rect2(viewport.x * 0.25 - portrait_btn_w * 0.5, portrait_btn_y, portrait_btn_w, portrait_btn_h)
		var portrait_exit_rect: = Rect2(viewport.x * 0.75 - portrait_btn_w * 0.5, portrait_btn_y, portrait_btn_w, portrait_btn_h)
		if portrait_buy_rect.has_point(pos):
			game._buy_selected_card()
		elif portrait_exit_rect.has_point(pos) and can_exit():
			game._request_shop_exit_or_finish()
		return

	var btn_w: float = 220.0
	var btn_h: float = 42.0
	var btn_y: float = viewport.y - btn_h - 24.0
	var btn_buy_rect: = Rect2(viewport.x * 0.38 - btn_w * 0.5, btn_y, btn_w, btn_h)
	var btn_exit_rect: = Rect2(viewport.x * 0.62 - btn_w * 0.5, btn_y, btn_w, btn_h)
	if btn_buy_rect.has_point(pos):
		game._buy_selected_card()
		return
	if btn_exit_rect.has_point(pos):
		if can_exit():
			game._request_shop_exit_or_finish()
		return

	var card_w: float = 150.0
	var card_h: float = 200.0
	var card_y: float = 158.0
	for i in range(game.shop_cards.size()):
		var is_selected: bool = i == game.shop_selected
		var card_scale: float = 1.15 if is_selected else 0.85
		var current_w: float = card_w * card_scale
		var current_h: float = card_h * card_scale
		var card_x: float = viewport.x * 0.5 + (i - 1) * 200.0 - current_w * 0.5
		var current_y: float = card_y - 10.0 if is_selected else card_y + 15.0
		if Rect2(card_x, current_y, current_w, current_h).has_point(pos):
			game._touch_shop_card(i)
			return
