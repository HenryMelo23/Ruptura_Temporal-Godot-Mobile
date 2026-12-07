extends SceneTree

var game: Node


func _initialize() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	push_error("GAMEPLAY_SAFETY_PACK_FAIL " + message)
	quit(1)


func _run() -> void:
	game._start_game()
	game.mode = "game"
	game.current_phase = 2
	game.phase2_fire_walls = [{"pos": Vector2(400, 300), "life": 15.0, "max": 15.0}]
	var blocked: Vector2 = game._resolve_phase2_fire_wall_movement(Vector2(350, 300), Vector2(375, 300))
	_check(blocked.x == 350.0, "fire wall did not block player movement")
	var sliding: Vector2 = game._resolve_phase2_fire_wall_movement(Vector2(350, 300), Vector2(375, 330))
	_check(sliding.x == 350.0 and sliding.y == 330.0, "fire wall did not preserve movement along its edge")
	game.player_pos = Vector2(365, 300)
	var hp_before: int = game.player_hp
	game._update_phase2_fire_walls(0.01)
	_check(game.player_hp < hp_before, "solid fire wall did not apply contact damage")

	game.enemies.clear()
	game.boss_active = true
	game.boss_dead = false
	game.boss_hp = 1000.0
	game.boss_hp_max = 1000.0
	game.player_pos = Vector2(500, 400)
	game.boss_pos = Vector2(620, 400)
	game.boss2_ultimate_timer = 20.0
	game.boss2_ultimate_wind_active = 0.0
	game.boss2_ultimate_spit_timer = 4.0
	# A nevasca esconde o boss pela distancia ao centro da ultimate (nevoa
	# alem do raio seguro), nao mais pelo vento.
	game.boss2_ultimate_center = game.boss_pos + Vector2(game.BOSS2_ULTIMATE_SAFE_RADIUS + 200.0, 0.0)
	_check(game._nearest_target() == Vector2.ZERO, "automatic aim revealed boss2 inside the blizzard")
	game.boss2_ultimate_center = game.boss_pos
	_check(game._nearest_target() == game.boss_pos, "automatic aim ignored boss2 inside the safe circle")

	game.current_phase = 3
	game.boss2_ultimate_timer = 0.0
	game.boss3_miasma_variant = 1
	game.boss3_miasma_timer = 10.0
	_check(game._nearest_target() == Vector2.ZERO, "automatic aim revealed boss3 during miasma")
	game.boss3_miasma_timer = 0.0
	game.boss3_miasma_variant = 0
	_check(game._nearest_target() == game.boss_pos, "automatic aim did not return after miasma")

	game.current_phase = 1
	for manifestation in ["eletrica", "prismatica", "parasitica", "gravitante"]:
		game.manifestation_key = manifestation
		_check(is_equal_approx(game._auto_attack_range(), game.RangedAttackRange.BASE_RANGE), "automatic aim did not use the shared 420px range for " + manifestation)
	# A Lacerante corta de perto: alcance proprio (260 + bonus de alcance).
	game.manifestation_key = "lacerante"
	_check(game._auto_attack_range() >= 260.0 and game._auto_attack_range() < game.RangedAttackRange.BASE_RANGE + 200.0, "lacerante melee reach out of bounds")
	game.manifestation_key = "eletrica"
	game.boss_pos = game.player_pos + Vector2(game.RangedAttackRange.BASE_RANGE - 1.0, 0.0)
	_check(game._nearest_target() == game.boss_pos, "automatic aim rejected a target inside the shared range")
	game.boss_pos = game.player_pos + Vector2(game.RangedAttackRange.BASE_RANGE + 1.0, 0.0)
	_check(game._nearest_target() == Vector2.ZERO, "automatic aim acquired a boss beyond the shared range")
	game.locked_target_kind = "boss"
	_check(game._locked_attack_target_pos() == game.boss_pos, "target lock was lost outside the shared range")
	game._validate_attack_lock()
	_check(game.locked_target_kind == "boss", "out-of-range target lock was cleared")

	game.player_hp_max = 400
	game.player_hp = int(round(game.player_hp_max * game.gfx_health_warning_start))
	_check(is_zero_approx(game._low_health_red_alpha()), "red danger overlay started at or above the configured warning threshold")
	game.player_hp = int(round(game.player_hp_max * game.gfx_health_warning_start * 0.5))
	var half_danger: float = game._low_health_red_alpha()
	game.player_hp = 10
	_check(game._low_health_red_alpha() > half_danger, "red danger overlay did not intensify as health dropped")

	_check(is_equal_approx(game.BOSS3_MIASMA_QTE_OVERTIME_RATE, 0.008), "miasma overtime base damage was not reduced")
	_check(game.BOSS3_MIASMA_QTE_OVERTIME_GROWTH < 2.0, "miasma overtime still doubles every tick")

	var viewport := Vector2(1280, 720)
	game.manifestation_key = "eletrica"
	game.ui_platform_override = game.UI_PLATFORM_ANDROID
	game._open_edit_layout(viewport)
	game._update_button_layout(viewport)
	_check(game.buttons.has("lacerante_empower"), "plus button is missing from layout editor")
	var plus_center: Vector2 = game.buttons["lacerante_empower"].get_center()
	game._handle_edit_layout_press(7, plus_center, viewport)
	_check(game.edit_layout_selected == "lacerante_empower", "plus button cannot be selected")
	_check(game.edit_layout_resize_visible, "resize controls should remain visible after selecting a mobile HUD item")
	var plus_pos_before: Vector2 = game.hud_lacerante_empower_pos
	var moved_to := plus_center + Vector2(-120, 55)
	game._handle_edit_layout_drag(7, moved_to, viewport)
	_check(game.hud_lacerante_empower_pos.distance_to(plus_pos_before) > 20.0, "plus button cannot be moved")
	_check(not game.edit_layout_resize_visible, "dragging a HUD item should hide resize controls")

	game.mode = "game"
	game.player_pos = Vector2(500, 400)
	game.last_facing = Vector2.RIGHT
	game.last_dash_time = -999.0
	game.last_attack_time = -999.0
	game.bullets.clear()
	game.player_start_down_fall_timer = 0.1
	game.player_start_down_landing_timer = 0.0
	var locked_pos: Vector2 = game.player_pos
	game._try_dash()
	game._try_attack()
	_check(game.player_pos == locked_pos and game.bullets.is_empty(), "start-down intro did not lock player movement and attack")
	game.player_start_down_fall_timer = 0.0
	game.player_start_down_landing_timer = game.PLAYER_START_DOWN_LAND_TIME - game.PLAYER_START_DOWN_CONTROL_LOCK_AFTER_LAND - 0.01
	game._try_dash()
	_check(game.player_pos != locked_pos, "player stayed locked after landing grace window")
	game.move_touch_index = 0
	game.touch_move = Vector2.RIGHT
	game.player_start_down_landing_timer = game.PLAYER_START_DOWN_LAND_TIME - game.PLAYER_START_DOWN_CONTROL_LOCK_AFTER_LAND + 0.01
	_check(not game._cancel_player_start_down_landing_on_move(), "landing animation cancelled before movement unlock")
	game.player_start_down_landing_timer = game.PLAYER_START_DOWN_LAND_TIME - game.PLAYER_START_DOWN_CONTROL_LOCK_AFTER_LAND - 0.01
	_check(game._cancel_player_start_down_landing_on_move(), "landing animation did not cancel after movement unlock")
	_check(is_zero_approx(game.player_start_down_landing_timer), "landing animation timer was not cleared on movement")
	game.move_touch_index = -1
	game.touch_move = Vector2.ZERO

	print("GAMEPLAY_SAFETY_PACK_OK wall=solid auto_range=420 locked_outside_retained=true low_hp=progressive hidden_boss=no_auto_target miasma=softer plus=moves")
	game.queue_free()
	await process_frame
	quit(0)
