extends SceneTree

## Smoke da tela de upgrade de espectro animada: entrada em sequencia,
## contagem gradual de nucleos/nivel, VFX de evolucao e toque para pular.

var game: Node
var fx: RefCounted


func _initialize() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if ok:
		return
	printerr("SPECTER_UPGRADE_ANIMATION_SMOKE_FAIL " + message)
	_cleanup(1)


func _cleanup(code := 0) -> void:
	if game != null:
		game.mode = "menu"
		game.enemies.clear()
		game.enemy_bullets.clear()
		game.visible = false
		game.set_process(false)
		game.set_physics_process(false)
		game._cleanup_runtime_resources()
		root.remove_child(game)
		game.free()
		game = null
	quit(code)


func _prepare(coins: int, collected: int) -> void:
	game.mode = "game"
	game.unlocked_spectrum_ids["racional"] = true
	game.specter_levels["racional"] = 1
	game.selected_aura = 0
	game.spectral_coins = coins
	game.spectral_coins_collected = collected
	game.persistent_spectral_coins = coins
	game._open_specter_upgrade("game_over", true)
	game.ui_input_block_until_msec = 0


func _run() -> void:
	game.is_multiplayer = false
	game.dedicated_server_mode = false
	game.selected_aura = 0
	game.unlocked_spectrum_ids["racional"] = true
	game._start_game()
	game.set_process(false)
	fx = game.specter_upgrade_fx
	var viewport: Vector2 = Vector2(1280.0, 720.0)

	# 1. Entrada animada e contagem gradual do saldo.
	_prepare(9, 6)
	_check(game.mode == "specter_upgrade", "screen did not open")
	_check(fx.entering and fx.age == 0.0, "entry animation did not start on open")
	_check(fx._phase(0.04, 0.38) == 0.0, "panel was fully visible on the first frame")
	_check(is_equal_approx(fx.shown_coins(), 3.0), "coin count did not start from the pre-run balance")
	_check(fx.shown_level() == 0.0, "level pips did not start empty")
	var last_coins: float = fx.shown_coins()
	var last_level: float = fx.shown_level()
	var rose_midway: bool = false
	var elapsed: float = 0.0
	while elapsed < 2.0:
		fx.update(game, 1.0 / 30.0)
		elapsed += 1.0 / 30.0
		_check(fx.shown_coins() + 0.0001 >= last_coins, "coin count went backwards during entry")
		_check(fx.shown_level() + 0.0001 >= last_level, "level fill went backwards during entry")
		if fx.shown_coins() > 3.2 and fx.shown_coins() < 8.8:
			rose_midway = true
		last_coins = fx.shown_coins()
		last_level = fx.shown_level()
	_check(rose_midway, "coin count jumped instead of rising gradually")
	_check(is_equal_approx(fx.shown_coins(), 9.0) and is_equal_approx(fx.shown_level(), 1.0), "entry did not settle on final values")
	_check(not fx.entering, "entry animation never ended (input would stay swallowed)")
	_check(not fx.consume_skip(), "tap after the entry was swallowed")

	# 2. Toque durante a entrada pula para o estado final sem acionar botao.
	_prepare(9, 6)
	fx.update(game, 0.1)
	_check(fx.entering, "entry should still be running at 0.1 s")
	var continue_rect: Rect2 = Rect2(game.buttons.get("specter_upgrade_continue", Rect2(640, 560, 200, 46)))
	game._handle_press(continue_rect.get_center(), viewport)
	_check(game.mode == "specter_upgrade", "tap during entry triggered CONTINUAR instead of skipping")
	_check(not fx.entering and not fx.busy(), "tap did not finish the animation")
	_check(is_equal_approx(fx.shown_coins(), 9.0) and is_equal_approx(fx.shown_level(), 1.0), "skip did not jump to final values")
	_check(fx._phase(0.44, fx.ENTRY_TIME) >= 1.0, "skip did not reveal the buttons")
	# Tecla tambem pula, e a seguinte ja age normalmente.
	_prepare(9, 6)
	var key_event: InputEventKey = InputEventKey.new()
	key_event.keycode = KEY_TAB
	key_event.pressed = true
	game._handle_key(key_event)
	_check(game.mode == "specter_upgrade" and not fx.entering, "key during entry did not only skip")

	# 3. Evolucao: nivel e barra sobem aos poucos, com VFX de nivel.
	game._confirm_specter_upgrade()
	_check(int(game.specter_levels.get("racional", 0)) == 2, "confirm did not raise the specter level")
	fx.update(game, 1.0 / 60.0)
	_check(fx.burst_t >= 0.0 and fx.burst_level == 2, "level-up VFX did not start")
	_check(fx.shown_level() > 1.0 and fx.shown_level() < 2.0, "level jumped instead of filling gradually")
	_check(fx.shown_coins() > float(game.spectral_coins), "coin balance snapped instead of draining")
	var burst_frames: int = 0
	while fx.burst_t >= 0.0 and burst_frames < 200:
		fx.update(game, 1.0 / 30.0)
		burst_frames += 1
	_check(burst_frames > 10 and burst_frames < 60, "level-up VFX duration out of range: %d frames" % burst_frames)
	_check(is_equal_approx(fx.shown_level(), 2.0) and is_equal_approx(fx.shown_coins(), float(game.spectral_coins)), "level-up did not settle on final values")

	# 4. O desenho real roda em todas as fases sem erro (entrada, VFX, final).
	game.set_process(true)
	_prepare(9, 6)
	for i in range(8):
		await process_frame
	game._confirm_specter_upgrade()
	for i in range(8):
		await process_frame
	_check(game.buttons.has("specter_upgrade_confirm") and game.buttons.has("specter_upgrade_continue"), "draw did not register the screen buttons")
	game.set_process(false)

	# 5. Voltar continua funcionando depois das animacoes.
	fx.finish()
	game._return_from_specter_upgrade()
	_check(game.mode == "game_over", "screen did not return to game over")

	print("SPECTER_UPGRADE_ANIMATION_SMOKE_OK entry=true count=true skip=true level_vfx=true")
	_cleanup(0)
