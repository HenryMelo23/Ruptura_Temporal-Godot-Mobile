extends SceneTree

const ChronoController = preload("res://scripts/systems/enemies/chrono_corruption_controller.gd")
const InterferenceController = preload("res://scripts/systems/bosses/boss_interference_controller.gd")
const InterferenceStrikes = preload("res://scripts/systems/bosses/boss_interference_strikes.gd")

class FakeNetGame extends Node:
	var player_pos := Vector2(2000, 2000)
	var player_hp_max := 1000
	var is_dead := false
	var damage_events: Array = []
	var status_events: Array = []
	var reposition_events: Array = []

	func _combat_targets() -> Array:
		return [{"peer_id": 22, "pos": Vector2(500, 640), "local": false, "hp": 900.0, "hp_max": 1000.0}]

	func _send_peer_damage(peer_id: int, amount: int, source: String, _silent: bool = false) -> void:
		damage_events.append({"peer_id": peer_id, "amount": amount, "source": source})

	func _request_peer_status(peer_id: int, effect_name: String, duration: float) -> void:
		status_events.append({"peer_id": peer_id, "effect": effect_name, "duration": duration})

	func _send_peer_hostile_reposition(peer_id: int, destination: Vector2, source: String) -> void:
		reposition_events.append({"peer_id": peer_id, "destination": destination, "source": source})

	func _hostile_control_duration(duration: float) -> float:
		return duration

	func _player_invulnerable() -> bool:
		return false

	func _spawn_radial_particles(_pos: Vector2, _color: Color, _count: int) -> void:
		pass

var failures: Array[String] = []


func _initialize() -> void:
	_test_enemy_visual_contract()
	_test_world_visual_contracts()
	if failures.is_empty():
		print("MULTIPLAYER_NEW_SYSTEMS_PARITY_OK enemy_schema=5 chrono=true interference=true phase6_animation=true")
		quit(0)
		return
	for failure in failures:
		push_error("MULTIPLAYER_NEW_SYSTEMS_PARITY_FAIL " + failure)
	quit(1)


func _test_enemy_visual_contract() -> void:
	var types: Array = ["common", "pustula_fossil", "enguia_miasmatica"]
	var enemy := {
		"uid": 9001,
		"type": "enguia_miasmatica",
		"pos": Vector2(310.0, 420.0),
		"hp": 75.0,
		"max_hp": 100.0,
		"facing_dir": Vector2.LEFT,
		"chrono": 6,
		"chrono_scale": 1.35,
		"chrono_lift": 22.0,
		"pustule_spit_cd": 1.1,
		"pustule_spit_flash": 0.3,
		"shoot_cd": 2.2,
		"eel_attack_flash": 0.38,
		"eel_emerged_at": 91.0,
		"chrono_since": 80.0,
		"chrono_fervor_until": 105.0,
		"chrono_eel_buff": 112.0,
	}
	var packed := RTNetContract.pack_enemies([enemy], types, "common", ["dormant"], "dormant")
	_check(packed.size() == RTNetContract.ENEMY_STRIDE, "unexpected enemy stride")
	var unpacked := RTNetContract.unpack_enemy_snapshot(packed, {}, types, "common", ["dormant"], "sanguessuga_cronal", 1000)
	_check(unpacked.size() == 1, "current enemy snapshot was rejected")
	if unpacked.size() != 1:
		return
	var remote: Dictionary = unpacked[0]
	_check(String(remote.get("type", "")) == "enguia_miasmatica", "wire type identity changed")
	_check(int(remote.get("chrono", 0)) == 6, "chrono owner did not replicate")
	_check(is_equal_approx(float(remote.get("chrono_scale", 0.0)), 1.35), "chrono scale did not replicate")
	_check(is_equal_approx(float(remote.get("chrono_lift", 0.0)), 22.0), "chrono lift did not replicate")
	_check(is_equal_approx(float(remote.get("pustule_spit_flash", 0.0)), 0.3), "pustule release frame did not replicate")
	_check(is_equal_approx(float(remote.get("eel_attack_flash", 0.0)), 0.38), "eel attack frame did not replicate")
	_check(is_equal_approx(float(remote.get("eel_emerged_at", 0.0)), 91.0), "eel emergence frame did not replicate")

	# A sala e um cliente da geracao anterior ainda precisam ser decodificaveis
	# durante a janela do atualizador, mesmo sem conhecer os campos novos.
	var previous := PackedFloat32Array()
	previous.resize(RTNetContract.PREVIOUS_ENEMY_STRIDE)
	for i in range(previous.size()):
		previous[i] = packed[i]
	previous[53] = RTNetContract.PREVIOUS_ENEMY_SNAPSHOT_SCHEMA
	var previous_unpacked := RTNetContract.unpack_enemy_snapshot(previous, {}, types, "common", ["dormant"], "sanguessuga_cronal", 1000)
	_check(previous_unpacked.size() == 1, "schema 4 compatibility was lost")
	if previous_unpacked.size() == 1:
		_check(String(Dictionary(previous_unpacked[0]).get("type", "")) == "enguia_miasmatica", "schema 4 wire type identity changed")


func _test_world_visual_contracts() -> void:
	var chrono_host = ChronoController.new()
	chrono_host.active = true
	chrono_host.chance = 0.62
	chrono_host.alert_timer = 2.4
	chrono_host._phase = 6
	chrono_host.hazards.append({"kind": "laser", "pos": Vector2(500, 640), "life": 0.8, "max": 1.0})
	var chrono_client = ChronoController.new()
	chrono_client.apply_remote_snapshot(chrono_host.public_snapshot())
	_check(chrono_client.active and chrono_client._phase == 6, "chrono active phase did not replicate")
	_check(chrono_client.hazards.size() == 1 and String(chrono_client.hazards[0].get("kind", "")) == "laser", "chrono hazard did not replicate")

	var interference_host = InterferenceController.new()
	interference_host.active = true
	interference_host.level = 2
	interference_host._phase = 9
	interference_host.alert_timer = 1.3
	interference_host.hazards.append({"kind": "spot", "pos": Vector2(700, 300), "life": 1.0})
	interference_host.gnomon_angle = 1.25
	var interference_client = InterferenceController.new()
	interference_client.apply_remote_snapshot(interference_host.public_snapshot())
	_check(interference_client.running(), "interference active state did not replicate")
	_check(interference_client.phase() == 9 and interference_client.level == 2, "interference phase or level did not replicate")
	_check(interference_client.cripta_lamp_want(4) == 1, "phase 9 lamp rule differs on client")
	_check(is_equal_approx(interference_client.cripta_vision_mult(), 0.79), "phase 9 vision rule differs on client")
	_check(interference_client.hazards.size() == 1, "interference hazard did not replicate")

	var fake := FakeNetGame.new()
	root.add_child(fake)
	var authority = InterferenceController.new()
	authority.bind_game(fake)
	authority._phase = 3
	var ritual := {"kind": "ritual", "pos": Vector2(500, 640), "radius": 88.0, "life": 1.0, "age": 1.4, "fired": false}
	InterferenceStrikes._update_ritual(authority, fake, ritual)
	_check(fake.damage_events.size() == 1 and int(fake.damage_events[0].get("amount", 0)) == 60, "remote ritual damage was not authoritative")
	_check(fake.status_events.size() == 1 and String(fake.status_events[0].get("effect", "")) == "slow", "remote ritual control was not relayed")
	authority.remote_reposition(fake._combat_targets()[0], Vector2(30, 0), "tongue_test")
	_check(fake.reposition_events.size() == 1 and Vector2(fake.reposition_events[0].get("destination", Vector2.ZERO)) == Vector2(530, 640), "remote hostile reposition was not relayed")
	fake.queue_free()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
