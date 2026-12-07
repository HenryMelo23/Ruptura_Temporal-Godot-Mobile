class_name RTNetContract
extends RefCounted

const PLAYER_SYNC_INTERVAL_MS: = 16
const WORLD_SYNC_INTERVAL_MS: = 25
const WORLD_VISUAL_SYNC_INTERVAL_MS: = 33
const PING_INTERVAL_MS: = 250
const CHANNEL_COUNT: = 5
const PLAYER_CHANNEL: = 1
const WORLD_CHANNEL: = 2
const CONTROL_CHANNEL: = 3
const VISUAL_CHANNEL: = 4
const DEDICATED_SERVER_NET_FPS: = 120
const INTERPOLATION_SHARPNESS: = 30.0
const EXTRAPOLATION_LIMIT: = 0.06
const SNAP_DISTANCE: = 360.0
const ENEMY_STRIDE: = 84
const PREVIOUS_ENEMY_STRIDE: = 73
const LEGACY_PHASE3_ENEMY_STRIDE: = 71
const LEGACY_EXTENDED_ENEMY_STRIDE: = 65
const PREVIOUS_LARAPIO_ENEMY_STRIDE: = 53
const LEGACY_ENEMY_STRIDE: = 34
const ENEMY_SNAPSHOT_SCHEMA: = 5.0
const PREVIOUS_ENEMY_SNAPSHOT_SCHEMA: = 4.0
const LEGACY_PHASE3_ENEMY_SNAPSHOT_SCHEMA: = 3.0
const LEGACY_EXTENDED_ENEMY_SNAPSHOT_SCHEMA: = 2.0
const ELECTRIC_SOURCE_TAGS: = ["", "atk", "skill_q", "skill_e", "skill_shift"]
const ENEMY_VISUAL_FIELDS: = ["chrono", "chrono_scale", "chrono_lift", "pustule_spit_cd", "pustule_spit_flash", "shoot_cd", "eel_attack_flash", "eel_emerged_at", "chrono_since", "chrono_fervor_until", "chrono_eel_buff"]
const ENEMY_VISUAL_DEFAULTS: = [0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, -INF, 0.0, 0.0, 0.0]
const UID_CHUNK_MASK: = 65535
const BULLET_STRIDE: = 11
const WORLD_CHUNK_PAYLOAD_BYTES: = 900
const WORLD_CHUNK_MAX_COUNT: = 128
const OWNER_CONNECT_TIMEOUT_MS: = 30000
const PRELOAD_TIMEOUT_MS: = 20000
const MANIFEST_SYNC_INTERVAL_MS: = 45
const REPORT_INTERVAL_MS: = 30000
const REPORT_EVENT_LIMIT: = 180
const ABILITY_ATTACK: = 0
const ABILITY_SKILL: = 1
const ABILITY_SECONDARY: = 2
const ABILITY_TELEPORT: = 3
const ABILITY_SECONDARY_END: = 4
const ABILITY_VISUAL_LIMIT: = 48
const REWIND_VISUAL_LIMIT: = 8
const ANIM_IDLE: = 0
const ANIM_UP: = 1
const ANIM_DOWN: = 2
const ANIM_RIGHT: = 3
const ANIM_FIRE: = 4
const ANIM_DAMAGE: = 5
const ANIM_LACERANTE: = 6
const ANIM_FROZEN: = 7
const DAMAGE_ENEMY: = 0
const DAMAGE_BOSS: = 1
const DAMAGE_ARAUTO: = 2
const MAX_PHASE_INDEX: = 10
static func estimate_packed_bytes(value) -> int:
	if value is PackedFloat32Array:
		return value.size() * 4
	if value is PackedInt32Array:
		return value.size() * 4
	if value is PackedByteArray:
		return value.size()
	if value is Array:
		return value.size() * 96
	if value is Dictionary:
		return max(64, value.size() * 40)
	return 32


static func estimate_world_bytes(enemies_data, boss_data, bullets_data) -> int:
	return 32 + estimate_packed_bytes(enemies_data) + estimate_packed_bytes(boss_data) + estimate_packed_bytes(bullets_data)


static func enemy_type_wire_id(type_name: String) -> int:
	# FNV-1a is independent from NET_ENEMY_TYPES ordering. Splitting the result
	# into two 16-bit packet fields keeps every integer exact in Float32.
	var hash_value: int = 2166136261
	for byte in type_name.to_utf8_buffer():
		hash_value = ((hash_value ^ int(byte)) * 16777619) & 0xffffffff
	return hash_value


static func pack_boss(pos: Vector2, hp: float, dead: bool, active: bool, phase_index: int, hp_max: float, boss_phase: float, music_track_index: int = -1, electric_stacks: int = 0, electric_timer: float = 0.0, electric_source_index: int = 0) -> PackedFloat32Array:
	return PackedFloat32Array([
		pos.x,
		pos.y,
		hp,
		1.0 if dead else 0.0,
		1.0 if active else 0.0,
		float(phase_index),
		hp_max,
		boss_phase,
		float(music_track_index),
		float(electric_stacks),
		electric_timer,
		float(electric_source_index)
	])


static func unpack_boss_snapshot(
	snapshot_data,
	fallback_pos: Vector2,
	fallback_hp: float,
	fallback_dead: bool,
	fallback_active: bool,
	fallback_phase_index: int,
	fallback_hp_max: float,
	fallback_boss_phase: float,
	has_previous_snapshot: bool
) -> Dictionary:
	var result: = {
		"valid": false,
		"pos": fallback_pos,
		"hp": fallback_hp,
		"dead": fallback_dead,
		"active": fallback_active,
		"phase_index": fallback_phase_index,
		"hp_max": fallback_hp_max,
		"boss_phase": fallback_boss_phase,
		"music_track_index": -1,
		"electric_stacks": 0,
		"electric_timer": 0.0,
		"electric_source_index": 0
	}
	if snapshot_data is PackedFloat32Array:
		var packed: PackedFloat32Array = snapshot_data
		if packed.size() < 4:
			return result
		result["valid"] = true
		result["pos"] = Vector2(packed[0], packed[1])
		result["hp"] = packed[2]
		result["dead"] = packed[3] > 0.5
		if packed.size() >= 5:
			result["active"] = packed[4] > 0.5 and not bool(result["dead"])
		elif float(result["hp"]) > 0.0 and not bool(result["dead"]) and has_previous_snapshot:
			result["active"] = true
		if packed.size() >= 6:
			result["phase_index"] = clampi(int(packed[5]), 1, MAX_PHASE_INDEX)
		if packed.size() >= 7:
			result["hp_max"] = max(1.0, packed[6])
		if packed.size() >= 8:
			result["boss_phase"] = packed[7]
		if packed.size() >= 9:
			result["music_track_index"] = int(packed[8])
		if packed.size() >= 12:
			result["electric_stacks"] = int(packed[9])
			result["electric_timer"] = packed[10]
			result["electric_source_index"] = int(packed[11])
	elif snapshot_data is Dictionary:
		var data: Dictionary = snapshot_data
		result["valid"] = true
		result["pos"] = Vector2(data.get("pos", fallback_pos))
		result["hp"] = data.get("hp", fallback_hp)
		result["dead"] = data.get("dead", fallback_dead)
		result["active"] = bool(data.get("active", fallback_active)) and not bool(result["dead"])
		result["phase_index"] = int(data.get("phase_index", fallback_phase_index))
		result["hp_max"] = max(1.0, float(data.get("hp_max", fallback_hp_max)))
	return result


static func pack_enemies(enemies: Array, enemy_types: Array, default_enemy_type: String, leech_states: Array, dormant_leech_state: String) -> PackedFloat32Array:
	var packed: = PackedFloat32Array()
	packed.resize(enemies.size() * ENEMY_STRIDE)
	var offset: = 0
	for enemy_value in enemies:
		if not enemy_value is Dictionary:
			offset += ENEMY_STRIDE
			continue
		var enemy: Dictionary = enemy_value
		var uid: = int(enemy.get("uid", 0))
		var pos: = Vector2(enemy.get("pos", Vector2.ZERO))
		var facing_value = enemy.get("facing_dir", Vector2.RIGHT)
		var facing: Vector2 = facing_value if facing_value is Vector2 else Vector2(float(facing_value), 0.0)
		var last_move: = Vector2(enemy.get("last_move_dir", Vector2.ZERO))
		packed[offset] = float(uid & UID_CHUNK_MASK)
		packed[offset + 1] = float((uid >> 16) & UID_CHUNK_MASK)
		packed[offset + 2] = float(maxi(0, enemy_types.find(String(enemy.get("type", default_enemy_type)))))
		packed[offset + 3] = pos.x
		packed[offset + 4] = pos.y
		packed[offset + 5] = float(enemy.get("hp", 0.0))
		packed[offset + 6] = float(enemy.get("max_hp", enemy.get("hp", 1.0)))
		packed[offset + 7] = float(enemy.get("phase", 0.0))
		packed[offset + 8] = float(enemy.get("shield_flash", 0.0))
		# Preserve the old animation byte and use high bits for visual-only amber
		# variants. Old clients safely ignore the high bits; new clients can render
		# patched/elite Suturador enemies without widening the hot snapshot stride.
		var visual_bits: int = int(enemy.get("bit", 0)) & 0xff
		if bool(enemy.get("amber_patched", false)):
			visual_bits |= 1 << 8
		if bool(enemy.get("amber_elite", false)):
			visual_bits |= 1 << 9
		packed[offset + 9] = float(visual_bits)
		packed[offset + 10] = facing.x
		packed[offset + 11] = facing.y
		packed[offset + 12] = last_move.x
		packed[offset + 13] = last_move.y
		packed[offset + 14] = 1.0 if bool(enemy.get("invisible", false)) else 0.0
		packed[offset + 15] = float(enemy.get("alpha", 1.0))
		packed[offset + 16] = float(enemy.get("seeds", 0))
		packed[offset + 17] = float(enemy.get("parasite_mark_time", 0.0))
		packed[offset + 18] = float(enemy.get("tesla_shock", 0.0))
		packed[offset + 19] = 1.0 if bool(enemy.get("shield_active", true)) else 0.0
		packed[offset + 20] = float(enemy.get("reconstitute_time", 0.0))
		packed[offset + 21] = float(enemy.get("eel_relocating", 0.0))
		var eel_from: = Vector2(enemy.get("eel_relocate_from", pos))
		var eel_to: = Vector2(enemy.get("eel_relocate_to", pos))
		packed[offset + 22] = eel_from.x
		packed[offset + 23] = eel_from.y
		packed[offset + 24] = eel_to.x
		packed[offset + 25] = eel_to.y
		packed[offset + 26] = float(enemy.get("eel_relocate_bend", 0.0))
		packed[offset + 27] = float(maxi(0, leech_states.find(String(enemy.get("leech_state", dormant_leech_state)))))
		packed[offset + 28] = float(enemy.get("leech_timer", 0.0))
		packed[offset + 29] = float(enemy.get("leech_life", 0.0))
		var leech_to: = Vector2(enemy.get("leech_leap_to", pos))
		packed[offset + 30] = leech_to.x
		packed[offset + 31] = leech_to.y
		packed[offset + 32] = float(enemy.get("leech_target_peer", 0))
		packed[offset + 33] = 1.0 if bool(enemy.get("boss6_summoned", false)) else 0.0
		packed[offset + 34] = float(enemy.get("stolen", 0))
		packed[offset + 35] = float(enemy.get("portal", 0.0))
		packed[offset + 36] = float(enemy.get("portal_pause", 0.0))
		packed[offset + 37] = float(enemy.get("steal_cd", 0.0))
		packed[offset + 38] = float(enemy.get("throw_cd", 0.0))
		packed[offset + 39] = float(enemy.get("happy_timer", 0.0))
		packed[offset + 40] = float(enemy.get("coin_drop_cd", 0.0))
		packed[offset + 41] = 1.0 if bool(enemy.get("alerted", false)) else 0.0
		packed[offset + 42] = 1.0 if bool(enemy.get("direct_steal", false)) else 0.0
		packed[offset + 43] = float(enemy.get("spawned_at", 0.0))
		packed[offset + 44] = float(enemy.get("larapio_corner_time", 0.0))
		packed[offset + 45] = float(enemy.get("larapio_escape_timer", 0.0))
		packed[offset + 46] = float(enemy.get("larapio_patrol_timer", 0.0))
		var larapio_target: = Vector2(enemy.get("larapio_patrol_target", pos))
		packed[offset + 47] = larapio_target.x
		packed[offset + 48] = larapio_target.y
		packed[offset + 49] = float(enemy.get("larapio_ult_timer", 0.0))
		packed[offset + 50] = float(enemy.get("larapio_ult_cd", 0.0))
		packed[offset + 51] = float(enemy.get("larapio_ult_jump_cd", 0.0))
		packed[offset + 52] = float(enemy.get("target_peer_id", 0))
		# Schema marker prevents an old 53-float payload from being mistaken for
		# the extended packet when the enemy count happens to share a divisor.
		packed[offset + 53] = ENEMY_SNAPSHOT_SCHEMA
		packed[offset + 54] = float(enemy.get("eletrica_static_stacks", 0))
		packed[offset + 55] = float(enemy.get("eletrica_static_timer", 0.0))
		packed[offset + 56] = float(maxi(0, ELECTRIC_SOURCE_TAGS.find(String(enemy.get("eletrica_static_last_source", "")))))
		packed[offset + 57] = float(enemy.get("lodario_jump_progress", 0.0))
		packed[offset + 58] = float(enemy.get("lodario_hop_arc", 0.0))
		var lodario_from: = Vector2(enemy.get("lodario_jump_from", pos))
		var lodario_to: = Vector2(enemy.get("lodario_jump_to", pos))
		packed[offset + 59] = lodario_from.x
		packed[offset + 60] = lodario_from.y
		packed[offset + 61] = lodario_to.x
		packed[offset + 62] = lodario_to.y
		packed[offset + 63] = float(enemy.get("lodario_jump_duration", 0.0))
		packed[offset + 64] = 1.0 if bool(enemy.get("lodario_lunge_active", false)) else 0.0
		packed[offset + 65] = float(enemy.get("phase3_surge_timer", 0.0))
		packed[offset + 66] = float(enemy.get("phase3_chant_prepare", 0.0))
		var chant_target: = Vector2(enemy.get("phase3_chant_target", pos))
		packed[offset + 67] = chant_target.x
		packed[offset + 68] = chant_target.y
		packed[offset + 69] = float(enemy.get("phase3_relic_pulse", 0.0))
		packed[offset + 70] = float(enemy.get("phase3_fervor_timer", 0.0))
		var type_wire_id: int = enemy_type_wire_id(String(enemy.get("type", default_enemy_type)))
		packed[offset + 71] = float(type_wire_id & UID_CHUNK_MASK)
		packed[offset + 72] = float((type_wire_id >> 16) & UID_CHUNK_MASK)
		for visual_index in range(ENEMY_VISUAL_FIELDS.size()):
			packed[offset + 73 + visual_index] = float(enemy.get(ENEMY_VISUAL_FIELDS[visual_index], ENEMY_VISUAL_DEFAULTS[visual_index]))
		offset += ENEMY_STRIDE
	return packed


static func unpack_enemy_snapshot(snapshot_data, existing_by_uid: Dictionary, enemy_types: Array, default_enemy_type: String, leech_states: Array, chronal_leech_type: String, now_ms: int) -> Array:
	var next_enemies: Array = []
	if snapshot_data is PackedFloat32Array:
		var packed: PackedFloat32Array = snapshot_data
		var stride: int = 0
		var has_current_schema: bool = packed.size() >= ENEMY_STRIDE and packed.size() % ENEMY_STRIDE == 0 and is_equal_approx(packed[53], ENEMY_SNAPSHOT_SCHEMA)
		var has_previous_schema: bool = packed.size() >= PREVIOUS_ENEMY_STRIDE and packed.size() % PREVIOUS_ENEMY_STRIDE == 0 and is_equal_approx(packed[53], PREVIOUS_ENEMY_SNAPSHOT_SCHEMA)
		var has_legacy_phase3_schema: bool = packed.size() >= LEGACY_PHASE3_ENEMY_STRIDE and packed.size() % LEGACY_PHASE3_ENEMY_STRIDE == 0 and is_equal_approx(packed[53], LEGACY_PHASE3_ENEMY_SNAPSHOT_SCHEMA)
		var has_legacy_extended_schema: bool = packed.size() >= LEGACY_EXTENDED_ENEMY_STRIDE and packed.size() % LEGACY_EXTENDED_ENEMY_STRIDE == 0 and is_equal_approx(packed[53], LEGACY_EXTENDED_ENEMY_SNAPSHOT_SCHEMA)
		if has_current_schema:
			stride = ENEMY_STRIDE
		elif has_previous_schema:
			stride = PREVIOUS_ENEMY_STRIDE
		elif has_legacy_phase3_schema:
			stride = LEGACY_PHASE3_ENEMY_STRIDE
		elif has_legacy_extended_schema:
			stride = LEGACY_EXTENDED_ENEMY_STRIDE
		elif packed.size() % PREVIOUS_LARAPIO_ENEMY_STRIDE == 0:
			stride = PREVIOUS_LARAPIO_ENEMY_STRIDE
		elif packed.size() % LEGACY_ENEMY_STRIDE == 0:
			stride = LEGACY_ENEMY_STRIDE
		if stride <= 0:
			return next_enemies
		var enemy_type_by_wire_id: Dictionary = {}
		if stride >= PREVIOUS_ENEMY_STRIDE:
			for enemy_type_value in enemy_types:
				var known_type: String = String(enemy_type_value)
				enemy_type_by_wire_id[enemy_type_wire_id(known_type)] = known_type
		for offset in range(0, packed.size() - stride + 1, stride):
			var uid: = int(packed[offset]) | (int(packed[offset + 1]) << 16)
			var incoming_pos: = Vector2(packed[offset + 3], packed[offset + 4])
			var type_index: = clampi(int(packed[offset + 2]), 0, enemy_types.size() - 1)
			var incoming_type: String = String(enemy_types[type_index]) if not enemy_types.is_empty() else default_enemy_type
			if stride >= PREVIOUS_ENEMY_STRIDE:
				var incoming_type_wire_id: int = int(packed[offset + 71]) | (int(packed[offset + 72]) << 16)
				incoming_type = String(enemy_type_by_wire_id.get(incoming_type_wire_id, incoming_type))
			var previous: Dictionary = existing_by_uid.get(uid, {})
			# A UID is only the same render/gameplay identity while its type also
			# matches. Reusing a dictionary after a type change leaves local-only
			# ability keys from the old enemy attached to the new sprite.
			var same_identity: bool = previous.is_empty() or not previous.has("type") or String(previous.get("type", default_enemy_type)) == incoming_type
			var enemy: Dictionary = previous if same_identity else {}
			apply_entity_motion(enemy, incoming_pos, now_ms)
			enemy["uid"] = uid
			enemy["type"] = incoming_type
			enemy["hp"] = packed[offset + 5]
			enemy["max_hp"] = packed[offset + 6]
			enemy["phase"] = packed[offset + 7]
			enemy["shield_flash"] = packed[offset + 8]
			var visual_bits: int = int(packed[offset + 9])
			enemy["bit"] = visual_bits & 0xff
			enemy["amber_patched"] = (visual_bits & (1 << 8)) != 0
			enemy["amber_elite"] = (visual_bits & (1 << 9)) != 0
			enemy["facing_dir"] = Vector2(packed[offset + 10], packed[offset + 11])
			enemy["last_move_dir"] = Vector2(packed[offset + 12], packed[offset + 13])
			enemy["invisible"] = packed[offset + 14] > 0.5
			enemy["alpha"] = packed[offset + 15]
			enemy["seeds"] = int(packed[offset + 16])
			enemy["parasite_mark_time"] = packed[offset + 17]
			enemy["tesla_shock"] = packed[offset + 18]
			enemy["shield_active"] = packed[offset + 19] > 0.5
			enemy["reconstitute_time"] = packed[offset + 20]
			enemy["eel_relocating"] = packed[offset + 21]
			enemy["eel_relocate_from"] = Vector2(packed[offset + 22], packed[offset + 23])
			enemy["eel_relocate_to"] = Vector2(packed[offset + 24], packed[offset + 25])
			enemy["eel_relocate_bend"] = packed[offset + 26]
			if String(enemy["type"]) == chronal_leech_type:
				var leech_index: = clampi(int(packed[offset + 27]), 0, leech_states.size() - 1)
				var leech_state: String = String(leech_states[leech_index]) if not leech_states.is_empty() else ""
				enemy["leech_state"] = leech_state
				enemy["state"] = leech_state
				enemy["leech_timer"] = packed[offset + 28]
				enemy["leech_life"] = packed[offset + 29]
				enemy["leech_leap_to"] = Vector2(packed[offset + 30], packed[offset + 31])
				enemy["leech_target_peer"] = int(packed[offset + 32])
				enemy["boss6_summoned"] = packed[offset + 33] > 0.5
			if stride >= PREVIOUS_LARAPIO_ENEMY_STRIDE and offset + 52 < packed.size():
				enemy["stolen"] = int(packed[offset + 34])
				enemy["portal"] = packed[offset + 35]
				enemy["portal_pause"] = packed[offset + 36]
				enemy["steal_cd"] = packed[offset + 37]
				enemy["throw_cd"] = packed[offset + 38]
				enemy["happy_timer"] = packed[offset + 39]
				enemy["coin_drop_cd"] = packed[offset + 40]
				enemy["alerted"] = packed[offset + 41] > 0.5
				enemy["direct_steal"] = packed[offset + 42] > 0.5
				enemy["spawned_at"] = packed[offset + 43]
				enemy["larapio_corner_time"] = packed[offset + 44]
				enemy["larapio_escape_timer"] = packed[offset + 45]
				enemy["larapio_patrol_timer"] = packed[offset + 46]
				enemy["larapio_patrol_target"] = Vector2(packed[offset + 47], packed[offset + 48])
				enemy["larapio_ult_timer"] = packed[offset + 49]
				enemy["larapio_ult_cd"] = packed[offset + 50]
				enemy["larapio_ult_jump_cd"] = packed[offset + 51]
				enemy["target_peer_id"] = int(packed[offset + 52])
			if stride >= LEGACY_EXTENDED_ENEMY_STRIDE and offset + 64 < packed.size():
				enemy["eletrica_static_stacks"] = int(packed[offset + 54])
				enemy["eletrica_static_timer"] = packed[offset + 55]
				var electric_source_index: int = clampi(int(packed[offset + 56]), 0, ELECTRIC_SOURCE_TAGS.size() - 1)
				enemy["eletrica_static_last_source"] = String(ELECTRIC_SOURCE_TAGS[electric_source_index])
				enemy["lodario_jump_progress"] = packed[offset + 57]
				enemy["_net_lodario_jump_progress"] = packed[offset + 57]
				enemy["lodario_hop_arc"] = packed[offset + 58]
				enemy["lodario_jump_from"] = Vector2(packed[offset + 59], packed[offset + 60])
				enemy["lodario_jump_to"] = Vector2(packed[offset + 61], packed[offset + 62])
				enemy["lodario_jump_duration"] = packed[offset + 63]
				enemy["lodario_lunge_active"] = packed[offset + 64] > 0.5
			if stride >= LEGACY_PHASE3_ENEMY_STRIDE and offset + 70 < packed.size():
				enemy["phase3_surge_timer"] = packed[offset + 65]
				enemy["phase3_chant_prepare"] = packed[offset + 66]
				enemy["phase3_chant_target"] = Vector2(packed[offset + 67], packed[offset + 68])
				enemy["phase3_relic_pulse"] = packed[offset + 69]
				enemy["phase3_fervor_timer"] = packed[offset + 70]
			if stride == ENEMY_STRIDE and offset + 83 < packed.size():
				for visual_index in range(ENEMY_VISUAL_FIELDS.size()):
					enemy[ENEMY_VISUAL_FIELDS[visual_index]] = packed[offset + 73 + visual_index]
			next_enemies.append(enemy)
		return next_enemies
	if snapshot_data is Array:
		for item in snapshot_data:
			if not item is Dictionary:
				continue
			var incoming: Dictionary = item
			var uid: = int(incoming.get("uid", -1))
			var incoming_type: String = String(incoming.get("type", default_enemy_type))
			var previous: Dictionary = existing_by_uid.get(uid, {})
			var same_identity: bool = previous.is_empty() or not previous.has("type") or String(previous.get("type", default_enemy_type)) == incoming_type
			var enemy: Dictionary = previous if same_identity else {}
			apply_entity_motion(enemy, Vector2(incoming.get("pos", Vector2.ZERO)), now_ms)
			for key in incoming.keys():
				if key != "pos":
					enemy[key] = incoming[key]
			next_enemies.append(enemy)
	return next_enemies


static func apply_entity_motion(entity: Dictionary, incoming_pos: Vector2, now_ms: int) -> void:
	if entity.is_empty():
		entity["pos"] = incoming_pos
		entity["_net_velocity"] = Vector2.ZERO
	else:
		var previous_target: = Vector2(entity.get("_net_target_pos", entity.get("pos", incoming_pos)))
		var previous_ms: = int(entity.get("_net_snapshot_ms", now_ms))
		var elapsed: = maxf(float(PLAYER_SYNC_INTERVAL_MS) / 1000.0, float(now_ms - previous_ms) / 1000.0)
		if previous_target.distance_squared_to(incoming_pos) >= SNAP_DISTANCE * SNAP_DISTANCE:
			entity["pos"] = incoming_pos
			entity["_net_velocity"] = Vector2.ZERO
		else:
			entity["_net_velocity"] = (incoming_pos - previous_target) / elapsed
	entity["_net_target_pos"] = incoming_pos
	entity["_net_snapshot_ms"] = now_ms


static func pack_enemy_bullets(enemy_bullets: Array, bullet_types: Array, next_uid: int) -> Dictionary:
	var packed: = PackedFloat32Array()
	packed.resize(enemy_bullets.size() * BULLET_STRIDE)
	var offset: = 0
	for bullet_value in enemy_bullets:
		if not bullet_value is Dictionary:
			offset += BULLET_STRIDE
			continue
		var bullet: Dictionary = bullet_value
		if not bullet.has("_net_uid"):
			bullet["_net_uid"] = next_uid
			next_uid += 1
		var pos: = Vector2(bullet.get("pos", Vector2.ZERO))
		var direction: = Vector2(bullet.get("dir", Vector2.ZERO))
		packed[offset] = float(bullet.get("_net_uid", 0))
		packed[offset + 1] = pos.x
		packed[offset + 2] = pos.y
		packed[offset + 3] = direction.x
		packed[offset + 4] = direction.y
		packed[offset + 5] = float(bullet.get("life", 0.0))
		packed[offset + 6] = float(bullet.get("damage", 0.0))
		packed[offset + 7] = float(maxi(0, bullet_types.find(String(bullet.get("type", "")))))
		packed[offset + 8] = float(bullet.get("radius", 0.0))
		packed[offset + 9] = float(bullet.get("phase", 0.0))
		packed[offset + 10] = float(bullet.get("speed_mult", 1.0))
		offset += BULLET_STRIDE
	return {"packed": packed, "next_uid": next_uid}


static func unpack_bullet_snapshot(snapshot_data, existing_by_uid: Dictionary, bullet_types: Array, now_ms: int):
	if not snapshot_data is PackedFloat32Array:
		return snapshot_data
	var next_bullets: Array = []
	var packed: PackedFloat32Array = snapshot_data
	for offset in range(0, packed.size() - BULLET_STRIDE + 1, BULLET_STRIDE):
		var uid: = int(packed[offset])
		var incoming_pos: = Vector2(packed[offset + 1], packed[offset + 2])
		var bullet: Dictionary = existing_by_uid.get(uid, {})
		apply_entity_motion(bullet, incoming_pos, now_ms)
		bullet["_net_uid"] = uid
		bullet["dir"] = Vector2(packed[offset + 3], packed[offset + 4])
		bullet["life"] = packed[offset + 5]
		bullet["damage"] = packed[offset + 6]
		var type_index: = clampi(int(packed[offset + 7]), 0, bullet_types.size() - 1)
		bullet["type"] = bullet_types[type_index] if not bullet_types.is_empty() else ""
		bullet["radius"] = packed[offset + 8]
		bullet["phase"] = packed[offset + 9]
		bullet["speed_mult"] = packed[offset + 10]
		next_bullets.append(bullet)
	return next_bullets


static func merged_remote_player_state(current_state: Dictionary, incoming: Dictionary) -> Dictionary:
	var state: Dictionary = current_state.duplicate(true)
	for key in incoming.keys():
		state[key] = incoming[key]
	return state


static func legacy_remote_peer_id(players_by_peer: Dictionary, preferred_peer_id: int) -> int:
	if preferred_peer_id != 0 and players_by_peer.has(preferred_peer_id):
		return preferred_peer_id
	var keys: = players_by_peer.keys()
	if keys.is_empty():
		return 0
	keys.sort()
	return int(keys[0])
