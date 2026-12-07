extends SceneTree

# Avarenta: o escudo dos fragmentos de Teleporte vale fora do Cofre por
# AVARENTO_FRAGMENT_SHIELD_TIME, absorve dano e depois some.

const AuraSystem = preload("res://scripts/aura_system.gd")

var failed: bool = false


func _check(condition: bool, message: String) -> void:
	if condition or failed:
		return
	failed = true
	push_error("AVARENTO_FRAGMENT_SHIELD_FAIL " + message)


func _initialize() -> void:
	var ctx := {"player_pos": Vector2.ZERO, "score": 0, "card_cost": 500, "hp_max": 450.0}
	var state := AuraSystem.create("Avarento", 1)
	AuraSystem.update(state, 0.1, ctx)
	_check(float(state["avarento_cofre"]) <= 0.0, "Cofre should start closed")

	# Teleporte saindo da origem deixa 3 fragmentos a 38 px; ela fica na origem.
	AuraSystem.on_dash(state, {"origin_pos": Vector2.ZERO, "player_pos": Vector2.ZERO})
	_check(Array(state["avarento_fragments"]).size() == 3, "dash did not drop 3 fragments")
	AuraSystem.update(state, 1.0 / 60.0, ctx)
	var shield := float(state["avarento_shield"])
	_check(shield >= 450.0 * 0.035 - 0.01, "fragment did not grant shield")

	# Varios quadros sem Cofre: o escudo continua.
	for i in range(60):
		AuraSystem.update(state, 1.0 / 60.0, ctx)
	_check(float(state["avarento_shield"]) > 0.0, "fragment shield vanished outside the Cofre")

	var hit := AuraSystem.on_player_hit(state, 10.0, 400.0, 450.0)
	_check(float(hit["amount"]) < 10.0, "fragment shield did not absorb damage")

	# Depois do tempo do fragmento, o escudo some.
	AuraSystem.update(state, AuraSystem.AVARENTO_FRAGMENT_SHIELD_TIME, ctx)
	_check(float(state["avarento_shield"]) == 0.0, "fragment shield did not expire")

	# Escudo do Cofre dura o Cofre.
	AuraSystem.update(state, 0.1, {"player_pos": Vector2.ZERO, "score": 3500, "card_cost": 500, "hp_max": 450.0})
	AuraSystem.on_points_spent(state, 3500, 450.0)
	var cofre := AuraSystem.release_avarento_cofre(state, 450.0)
	_check(not cofre.is_empty() and float(state["avarento_shield"]) > 0.0, "Cofre did not grant shield")
	AuraSystem.update(state, float(state["avarento_cofre"]) - 0.2, ctx)
	_check(float(state["avarento_shield"]) > 0.0, "Cofre shield ended before the Cofre")
	AuraSystem.update(state, 0.5, ctx)
	_check(float(state["avarento_shield"]) == 0.0, "Cofre shield outlived the Cofre")

	if failed:
		quit(1)
		return
	print("AVARENTO_FRAGMENT_SHIELD_OK fragment_shield=%.1f duration=%.1fs cofre_shield=%.1f" % [shield, AuraSystem.AVARENTO_FRAGMENT_SHIELD_TIME, float(cofre.get("shield", 0.0))])
	quit(0)
