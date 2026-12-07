extends SceneTree

# Cacada da Sanguinaria: so a presa conta. Abater outros inimigos nao pune;
# matar a presa fora da regra arma Furia; repetir perde o combo.

var game: Node


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	push_error("SANGUINARIA_HUNT_FAIL " + message)
	quit(1)


func _initialize() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _spawn(offset: Vector2) -> Dictionary:
	game._spawn_enemy(game.ENEMY_COMMON, game.player_pos + offset)
	var enemy: Dictionary = game.enemies[game.enemies.size() - 1]
	enemy["speed"] = 0.0
	enemy["stun"] = 999.0
	return enemy


func _mark(enemy: Dictionary, rule: String) -> void:
	game.aura_state["blood_hunt_uid"] = int(enemy.get("uid", -1))
	game.aura_state["blood_hunt_rule"] = rule
	game.aura_state["blood_hunt_quadrant"] = -1
	enemy["sanguinaria_hunt"] = true


func _kill(enemy: Dictionary, source: String, category: String) -> void:
	enemy["hp"] = 0.0
	enemy["killed_by_source"] = source
	enemy["killed_by_category"] = category
	game._sanguinaria_handle_enemy_kill(enemy)


func _run() -> void:
	await process_frame
	var aura_index := -1
	for index in range(game.AURAS.size()):
		if String(game.AURAS[index].get("name", "")) == "Sanguinaria":
			aura_index = index
			break
	_check(aura_index >= 0, "Sanguinaria aura missing")
	game.selected_aura = aura_index
	game.selected_manifestation = 0
	game._start_game()
	game.mode = "game"
	game.vol_master = 0.0
	game.is_multiplayer = false
	game.player_pos = game.WORLD_SIZE * 0.5
	game.spawn_timer = 999.0
	game.enemies.clear()
	_check(game._sanguinaria_active(), "aura not active")

	var prey := _spawn(Vector2(200, 0))
	var bystander := _spawn(Vector2(-200, 0))
	var bystander2 := _spawn(Vector2(0, 220))
	_mark(prey, "basic_attack")
	game.aura_state["blood_combo"] = 3
	game._sanguinaria_apply_combo_buffs()
	game.aura_state["blood_grace"] = 0.0

	# 1) Abate de inimigo comum que nao e a presa: nada muda.
	_kill(bystander, "basic_attack", "basic_attack")
	_check(int(game.aura_state["blood_combo"]) == 3, "bystander kill changed combo")
	_check(float(game.aura_state["blood_grace"]) == 0.0, "bystander kill armed Furia")
	_check(int(game.aura_state["blood_hunt_uid"]) == int(prey["uid"]), "bystander kill changed prey")

	# 2) Presa morta do jeito certo: combo sobe.
	_kill(prey, "basic_attack", "basic_attack")
	_check(int(game.aura_state["blood_combo"]) == 4, "correct kill did not raise combo")

	# 3) Presa morta fora da regra: Furia de 10 s, combo mantido.
	var prey2 := _spawn(Vector2(260, 40))
	_mark(prey2, "ultimate")
	_kill(prey2, "basic_attack", "basic_attack")
	_check(float(game.aura_state["blood_grace"]) > 9.0, "wrong-rule kill did not arm Furia")
	_check(int(game.aura_state["blood_combo"]) == 4, "Furia should keep combo")

	# 4) Durante a Furia, matar outro inimigo nao derruba o combo.
	var prey3 := _spawn(Vector2(-260, -40))
	_mark(prey3, "ultimate")
	_kill(bystander2, "basic_attack", "basic_attack")
	_check(int(game.aura_state["blood_combo"]) == 4, "bystander kill during Furia lost combo")
	_check(float(game.aura_state["blood_grace"]) > 9.0, "bystander kill ended Furia")

	# 5) Errar a presa de novo na Furia: combo perdido.
	_kill(prey3, "basic_attack", "basic_attack")
	_check(int(game.aura_state["blood_combo"]) == 0, "second wrong-rule kill should reset combo")
	_check(float(game.aura_state["blood_combo_damage"]) == 0.0, "combo buffs not cleared")

	print("SANGUINARIA_HUNT_RULE_OK bystander=ignored correct=+1 wrong=furia repeat=reset")
	game.queue_free()
	await process_frame
	quit(0)
