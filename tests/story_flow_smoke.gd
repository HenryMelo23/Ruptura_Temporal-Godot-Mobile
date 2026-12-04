extends SceneTree

## Fluxo sem quadrinhos: a run comeca direto no mapa, nenhuma cena em HQ abre na
## chegada da dimensao, e o chefe leva direto ao pacto.
var game: Node
var failed := false


func _initialize() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _check(ok: bool, msg: String) -> void:
	if not ok:
		failed = true
		push_error("STORY_FLOW_FAIL " + msg)


func _pump(seconds: float) -> bool:
	var t := 0.0
	var stayed_in_game := true
	while t < seconds:
		t += 0.05
		game.time_alive += 0.05
		game._run_choice().update(0.05)
		if game.mode != "game" and game.mode != "run_choice":
			stayed_in_game = false
	return stayed_in_game


func _run() -> void:
	await process_frame
	game.startup_thanks_done = true
	game.run_tutorial_enabled = false
	game._start_game()
	game.set_process(false)
	game.is_multiplayer = false
	game.mode = "game"
	game.time_alive = 0.0
	_check(_pump(1.5), "a run saiu do mapa no inicio (sobrou alguma cena?)")
	_check(game.mode == "game", "a run nao comecou direto no mapa")
	_check(not game.has_method("_story"), "o controlador dos quadrinhos ainda existe")
	_check(not ResourceLoader.exists("res://scripts/systems/story/story_controller.gd"), "script dos quadrinhos ainda existe")
	_check(not DirAccess.dir_exists_absolute("res://assets/story"), "imagens dos quadrinhos ainda existem")
	game._advance_to_phase(2)
	game.mode = "game"
	_check(_pump(1.5), "a chegada da dimensao 2 abriu uma cena")
	game._boss_pacts().bosses_without_pact = RTBossPactController.OFFER_GUARANTEE_AFTER  # pacto garantido (gatilho 2026-11-27)
	game._queue_post_boss_choice(1)
	_pump(2.5)
	_check(game.mode == "run_choice", "pacto nao abriu direto depois do chefe")
	print("STORY_FLOW_SMOKE_OK start_on_map=true arrival_clean=true boss_then_pact=true")
	quit(1 if failed else 0)
