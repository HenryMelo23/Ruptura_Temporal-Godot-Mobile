extends SceneTree

## Anel de Tesla com tempestade (03/12): raio base maior; raios caem em volta
## com aviso; raio em inimigo da dano e atordoa; raio na Eletrica tira vida e
## cresce o anel sem teto; anel maior = raio e sobrecarga mais fortes; recarga 25 s.

const Storm := preload("res://scripts/systems/abilities/eletrica_storm_field.gd")
const STEP := 1.0 / 60.0

var game: Node
var failures: Array[String] = []


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error("ELETRICA_STORM_FAIL " + message)


func _initialize() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _fresh() -> void:
	game.selected_manifestation = 0
	game._start_game()
	if game._tutorial_active():
		game._finish_tutorial(false)
	game.set_process(false)
	game.mode = "game"
	game.run_tutorial_enabled = false
	game.player_start_down_fall_timer = 0.0
	game.player_start_down_landing_timer = 0.0
	game.is_multiplayer = false
	game.enemies.clear()
	game.spawn_timer = 9999.0
	game.player_hp_max = 1000
	game.player_hp = 1000
	game.player_defense = 0.0
	game.player_pos = Vector2(1600, 1200)
	game.last_secondary_time = -999.0
	game.manifestation_secondaries.clear()


func _ring() -> Dictionary:
	return game._active_eletrica_secondary()


func _spawn_dummy(pos: Vector2) -> Dictionary:
	game._spawn_enemy(game.ENEMY_COMMON, pos)
	var e: Dictionary = game.enemies[-1]
	e["hp"] = 100000.0
	e["max_hp"] = 100000.0
	e["speed"] = 0.0
	return e


func _force_bolt(sec: Dictionary, pos: Vector2) -> Dictionary:
	var b := {"pos": pos, "t": Storm.BOLT_WARNING - 0.01, "hit_self": false, "struck": false}
	sec["storm_bolts"] = [b]
	sec["storm_cd"] = 999.0
	return b


func _clear_invuln() -> void:
	game.trembo_invulnerability = 0.0
	game.save_controller.run_retry_invulnerability_timer = 0.0
	for key in ["player_invulnerability", "player_hit_invulnerability", "hit_invulnerability", "damage_cooldown", "player_damage_cooldown"]:
		if key in game:
			game.set(key, 0.0)


func _run() -> void:
	await process_frame
	_fresh()
	_check(game.manifestation_key == "eletrica", "manifestacao eletrica (%s)" % game.manifestation_key)
	_check(is_equal_approx(game._secondary_skill_cooldown_base(), 25.0), "recarga base da ultimate 25 s")
	var dummy := _spawn_dummy(game.player_pos + Vector2(120, 0))
	game._use_secondary_skill(game.player_pos)
	var sec := _ring()
	_check(not sec.is_empty(), "anel liga")
	var r0: float = game._secondary_eletrica_radius(0.0)
	_check(r0 >= Storm.BASE_RADIUS - Storm.RADIUS_WOBBLE - 0.1 and r0 > 190.0, "raio base maior que o antigo 156 (%.0f)" % r0)

	# Raios aparecem sozinhos, com aviso antes de cair.
	var t := 0.0
	var saw_warning := false
	while t < 2.0:
		game.player_hp = game.player_hp_max
		game._update_secondary_eletrica(sec, STEP)
		for b in sec.get("storm_bolts", []):
			if float(b["t"]) < Storm.BOLT_WARNING:
				saw_warning = true
		t += STEP
	_check(saw_warning, "raios caem com aviso no chao")

	# Raio em inimigo: dano e atordoa.
	var hp_before: float = float(dummy["hp"])
	_force_bolt(sec, Vector2(dummy["pos"]))
	game.player_pos = Vector2(dummy["pos"]) + Vector2(-400, 0)
	sec["tick"] = 99.0
	game._update_secondary_eletrica(sec, STEP * 2.0)
	_check(float(dummy["hp"]) < hp_before and float(dummy.get("stun", 0.0)) > 0.0, "raio fere e atordoa inimigo")
	_check(Storm.stacks(sec) == 0, "raio longe da Eletrica nao acumula")

	# Raio na Eletrica: perde vida, anel cresce.
	game.player_pos = Vector2(dummy["pos"]) + Vector2(-150, 0)
	_clear_invuln()
	var hp0: float = game.player_hp
	var dmg1: int = Storm.self_bolt_damage(game, sec)
	_force_bolt(sec, game.player_pos)
	game._update_secondary_eletrica(sec, STEP * 2.0)
	_check(Storm.stacks(sec) == 1, "raio na Eletrica acumula (%d)" % Storm.stacks(sec))
	_check(game.player_hp < hp0, "raio na Eletrica tira vida")
	var r1: float = Storm.ring_radius(game, 0.0, sec)
	_check(r1 > r0 * 1.2, "anel cresce de forma consideravel (%.0f -> %.0f)" % [r0, r1])

	# Anel maior: raio doi mais e sobrecarga mais forte. Sem teto.
	sec["storm_stacks"] = 5
	var dmg5: int = Storm.self_bolt_damage(game, sec)
	_check(dmg5 > dmg1, "anel maior, raio doi mais (%d > %d)" % [dmg5, dmg1])
	_check(Storm.overload_mult(sec) > 2.0, "sobrecarga cresce com o anel")
	sec["storm_stacks"] = 40
	_check(Storm.ring_radius(game, 0.0, sec) > Storm.BASE_RADIUS * 12.0, "acumulo sem teto")

	# Sobrecarga: dreno com anel grande maior que com anel base.
	var drain_small := _drain_with_stacks(0)
	var drain_big := _drain_with_stacks(5)
	_check(drain_big > drain_small, "dreno da sobrecarga escala com o anel (%.0f vs %.0f)" % [drain_small, drain_big])

	# Fim do anel: recarga de 25 s.
	sec = _ring()
	if not sec.is_empty():
		game._finish_toggle_secondary(sec, "FIM", Color.WHITE)
	_check(is_equal_approx(game._secondary_skill_cooldown(), 25.0), "recarga 25 s (%.1f)" % game._secondary_skill_cooldown())

	game.mode = "menu"
	if failures.is_empty():
		print("ELETRICA_STORM_SMOKE_OK base=%.0f stack=+%.0f%% self=%.0f%%xratio" % [Storm.BASE_RADIUS, Storm.STACK_RADIUS * 100.0, Storm.BOLT_SELF_HP_RATE * 100.0])
		quit(0)
	else:
		print("ELETRICA_STORM_SMOKE_FAILED %d" % failures.size())
		for f in failures:
			print(" - " + f)
		quit(1)


func _drain_with_stacks(n: int) -> float:
	var sec := _ring()
	sec["storm_stacks"] = n
	sec["storm_bolts"] = []
	sec["storm_cd"] = 999.0
	sec["active_time"] = game.SECONDARY_ELETRICA_DRAIN_DELAY
	sec["health_drain_timer"] = 0.0
	sec["health_drain_carry"] = 0.0
	sec["empty_time"] = 0.0
	game.player_hp = game.player_hp_max
	var hp0: float = game.player_hp
	game._update_secondary_eletrica(sec, 1.2)
	return hp0 - float(game.player_hp)
