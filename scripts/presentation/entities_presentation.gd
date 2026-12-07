extends RefCounted
const Lightning = preload("res://scripts/presentation/lightning_presentation.gd")
const HenryQuimeraPresentation = preload("res://scripts/presentation/henry_quimera_presentation.gd")
const PlayerStatusVfx = preload("res://scripts/presentation/player_status_vfx_presentation.gd")
const ChronoFx = preload("res://scripts/presentation/chrono_corruption_presentation.gd")
const Phase6CreatureAnimation := preload("res://scripts/presentation/phase6_creature_animation.gd")

const CROWD_BATCH_THRESHOLD := 32
const PERFORMANCE_CROWD_BATCH_THRESHOLD := 12
# Crowd renderer record layout (Array is much cheaper than a Dictionary here).
const R_ENEMY := 0
const R_KIND := 1
const R_UID := 2
const R_TEX := 3
const R_POS := 4
const R_DRAW_POS := 5
const R_SIZE := 6
const R_VISUAL_SIZE := 7
const R_FLIP := 8
const R_MODULATE := 9
const R_ALPHA := 10
const R_TARGET := 11
const R_PRISM := 12
const R_RECON := 13
const R_ROLLING := 14
const R_SHADOW_DONE := 15
const R_SPRITE_DONE := 16

const ENEMY_TINTS := {
	"atirador": Color(0.7, 0.86, 1.0),
	"devoto_febril": Color(0.76, 1.0, 0.56),
	"incensario": Color(0.88, 0.72, 1.0),
	"guardiao_sucata": Color(0.7, 0.76, 0.62),
	"flagelante": Color(1.0, 0.9, 0.76),
	"salmodiante": Color(0.94, 0.8, 1.0),
	"portador_relicario": Color(0.9, 0.96, 0.72),
	"cout_attack_speed": Color(1.0, 0.66, 0.18),
	"escudeiro_refletor": Color(0.62, 0.92, 1.0),
	"cartografo_vazio": Color(0.92, 0.24, 0.78),
	"cronofago": Color(1.0, 0.68, 0.16),
	"refrator_hostil": Color(0.24, 0.88, 1.0),
	"tecelao_vetorial": Color(0.2, 1.0, 0.64),
	"eco_entropico": Color(1.0, 0.34, 0.68, 0.82),
	"enguia_miasma": Color(0.58, 1.0, 0.78),
	"lodario": Color(0.86, 0.7, 0.46),
	"pustula_fossil": Color(1.0, 0.62, 0.32),
	"sanguessuga_cronal": Color(0.92, 0.42, 0.72),
	"suturador_ambar": Color(1.0, 0.96, 0.88),
	"cinerido": Color(1.0, 0.7, 0.42),
	"carapaca_brasa_pangoliro": Color(1.0, 0.82, 0.48),
	"fuligarra_corvol": Color(0.82, 0.82, 0.76),
}

# Draws through the main CanvasItem; state stays on the host during migration.


static func _draw_enemies(game: Node2D, camera: Vector2) -> void :
	var cost_started := Time.get_ticks_usec()
	_draw_enemies_body(game, camera)
	game.enemy_manager.horde.note_draw_cost(Time.get_ticks_usec() - cost_started)


static var _shadow_batch: RTRuntimeSpriteBatchRenderer = null


# Layered crowd renderer. Every pass keeps one kind of draw command together so
# the canvas renderer can merge them: all shadows (one MultiMesh per texture),
# ground decorations, all sprites (MultiMesh), overhead decorations and finally
# every health bar as plain untextured rects. The former per-enemy interleaving
# (shadow, sprite, bar, outline...) broke batching on every enemy and cost
# several draw calls each.
static func _draw_enemies_body(game: Node2D, camera: Vector2) -> void :
	var sizes: Dictionary = {}
	var styles: Dictionary = {}
	var prismatica_active: bool = not game._active_prismatica_secondary().is_empty()
	var prismatica_time := float(Time.get_ticks_msec()) * 0.001 if prismatica_active else 0.0
	var t: float = float(game.time_alive)
	var sprite_batch: RTRuntimeSpriteBatchRenderer = game.runtime_enemy_sprite_batch_renderer
	sprite_batch.begin_frame(game.current_phase)
	if _shadow_batch == null:
		_shadow_batch = RTRuntimeSpriteBatchRenderer.new()
	_shadow_batch.begin_frame(game.current_phase)
	var shadows_on: bool = game._shadows_enabled()
	var light_sway: float = sin(t * 0.72) * 2.0
	var cast_rotation: float = deg_to_rad(9.0) + sin(t * 0.45) * 0.018
	var kind_amber_node: String = game.ENEMY_AMBER_SUTURE_NODE
	var kind_eel: String = game.ENEMY_MIASMA_EEL
	var kind_kamikaze: String = game.ENEMY_KAMIKAZE
	var kind_pangoliro: String = game.ENEMY_PANGOLIRO
	var kind_leech: String = game.ENEMY_CHRONAL_LEECH
	var recon_time: float = game.COUT_AS_RECONSTITUTE_TIME
	var player_pos: Vector2 = game.player_pos
	var kind_common: String = game.ENEMY_COMMON
	var phase: int = game.current_phase
	var common_frames: Array = _valid_frames(game, "enemy_common_phase_1")
	if common_frames.is_empty():
		common_frames = _valid_frames(game, "enemy_left")
	var common_left_frames: Array = _valid_frames(game, "enemy_common_phase_2_left")
	var common_right_frames: Array = _valid_frames(game, "enemy_common_phase_2_right")
	var phase2_split: bool = phase == 2 and not common_left_frames.is_empty() and not common_right_frames.is_empty()
	var common_fast: bool = phase != 3 and phase != 4 and phase != 6 and not common_frames.is_empty()
	var phase7_kinds := {game.ENEMY_CINERIDO: true, game.ENEMY_PANGOLIRO: true, game.ENEMY_CORVOL: true}
	# Arte nova da fase 6 ja vem pintada: sem o tom de ENEMY_TINTS.
	var untinted: Dictionary = Phase6CreatureAnimation.untinted_kinds(game) if phase == 6 else {}
	var target_uid: int = -1
	if game.attack_lock_selecting:
		if game.attack_lock_candidate_kind == "enemy":
			target_uid = game.attack_lock_candidate_uid
	elif game.locked_target_kind == "enemy":
		target_uid = game.locked_target_uid
	var viewport_size: Vector2 = game.get_viewport_rect().size
	var view_min: Vector2 = camera - Vector2(180.0, 180.0)
	var view_max: Vector2 = camera + viewport_size + Vector2(180.0, 180.0)
	var records: Array = []
	var specials: Array = []
	for enemy_value in game.enemies:
		var enemy: Dictionary = enemy_value
		var world_pos: Vector2 = enemy.get("pos", Vector2.ZERO)
		if world_pos.x < view_min.x or world_pos.y < view_min.y or world_pos.x > view_max.x or world_pos.y > view_max.y:
			continue
		var kind: String = String(enemy.get("type", ""))
		if kind == kind_amber_node:
			specials.append(enemy)
			continue
		if kind == kind_eel and float(enemy.get("eel_relocating", 0.0)) > 0.0:
			specials.append(enemy)
			continue
		var pos: Vector2 = world_pos - camera
		var is_common: bool = common_fast and kind == kind_common
		var tex: Texture2D = null
		var enemy_flip := false
		var draw_pos: Vector2 = pos
		if is_common:
			# Same result as EntityVisualProfiles for a plain common in phases
			# 1/2/5/7, without its long kind/phase dispatch per enemy.
			var frames: Array = common_frames
			if phase2_split:
				frames = common_right_frames if player_pos.x >= world_pos.x else common_left_frames
			var phase_value: float = enemy.get("phase", 0.0)
			tex = frames[int(phase_value) % 2 % frames.size()]
			var facing: Vector2 = enemy.get("facing_dir", Vector2.LEFT)
			enemy_flip = facing.x >= 0.0
		else:
			tex = game._enemy_texture(enemy)
			draw_pos += game._enemy_visual_offset(enemy)
			enemy_flip = game._enemy_should_flip(enemy)
		if not sizes.has(kind):
			sizes[kind] = game._enemy_draw_size(enemy)
		var size: Vector2 = sizes[kind]
		var uid: int = int(enemy.get("uid", -1))
		var alpha: float = float(enemy.get("alpha", 1.0))
		var modulate_color: Color = ENEMY_TINTS.get(kind, Color.WHITE) if not (untinted.has(kind) or (kind == game.ENEMY_COUT_ATTACK_SPEED and game._texture_frame("rebobinador", 0) != null)) else Color.WHITE
		modulate_color.a *= alpha
		var rolling := false
		if kind == kind_kamikaze:
			if sin(t * 12.0) > 0.0:
				modulate_color = Color(1.0, 0.92, 0.9, alpha)
		elif kind == kind_pangoliro:
			if float(enemy.get("phase7_vulnerable", 0.0)) > 0.0:
				modulate_color = Color(1.0, 0.52, 0.22, alpha)
			rolling = String(enemy.get("phase7_state", "walk")) == "roll"
		var visual_size: Vector2 = size
		if rolling:
			visual_size *= game.PHASE7_PANGOLIRO_ROLL_VISUAL_SCALE
		var reconstitute_ratio: float = 0.0
		var recon_value: float = float(enemy.get("reconstitute_time", 0.0))
		if recon_value > 0.0:
			reconstitute_ratio = clampf(recon_value / recon_time, 0.0, 1.0)
			var rebuild := 1.0 - reconstitute_ratio
			visual_size *= 0.72 + rebuild * 0.28
			draw_pos += Vector2(sin(t * 36.0 + uid) * 4.0, -14.0 * reconstitute_ratio)
			modulate_color = modulate_color.lerp(Color(1.0, 0.58, 0.14, alpha), 0.55)
		if enemy.has("phase3_ritual_pose"):
			# Ritual da Catedral: dança, reverencia, ajoelhar e fervor.
			var ritual_tex: Texture2D = RTPhase3RitualPresentation.pose_texture(game, enemy, t)
			if ritual_tex != null:
				tex = ritual_tex
				# Frames do ritual tem margem no canvas 256: compensa para manter a escala do inimigo.
				visual_size *= 1.22
			var ritual_pose: Dictionary = RTPhase3RitualPresentation.pose(game, enemy, t)
			if not ritual_pose.is_empty():
				draw_pos += Vector2(ritual_pose["offset"])
				visual_size *= Vector2(ritual_pose["scale"])
				enemy["_ritual_rot"] = float(ritual_pose["rot"])
				rolling = true
		var is_attack_target: bool = uid == target_uid
		var prism := false
		if prismatica_active and world_pos.distance_to(player_pos) < 900.0:
			prism = true
			var hue := fmod(prismatica_time * 0.8 + uid * 0.15, 1.0)
			modulate_color = Color.from_hsv(hue, 1.0, 1.0, 0.5)
		if is_attack_target:
			modulate_color = modulate_color.lerp(Color(1.0, 0.92, 0.34, alpha), 0.48)
		var hit_flash_left: float = float(enemy.get("hit_flash_until", 0.0)) - t
		if hit_flash_left > 0.0:
			var hit_flash_k: float = clampf(hit_flash_left / 0.12, 0.0, 1.0)
			modulate_color = modulate_color.lerp(Color(1.0, 1.0, 1.0, alpha), 0.85 * hit_flash_k)
			visual_size *= 1.0 + 0.055 * hit_flash_k
		if enemy.has("chrono"):
			visual_size *= float(enemy.get("chrono_scale", 1.0))
			draw_pos.y -= float(enemy.get("chrono_lift", 0.0))
			modulate_color = ChronoFx.tint(modulate_color, t, uid)
		var batchable: bool = tex != null and not (tex is AtlasTexture)
		var shadow_done := false
		if shadows_on and batchable and alpha > 0.0:
			_append_enemy_shadow(tex, pos, visual_size, enemy_flip, 0.4 * alpha, light_sway, cast_rotation)
			shadow_done = true
		var sprite_done := false
		if batchable and not rolling:
			sprite_done = sprite_batch.append(tex, draw_pos, visual_size, modulate_color, enemy_flip)
		records.append([enemy, kind, uid, tex, pos, draw_pos, size, visual_size, enemy_flip, modulate_color, alpha, is_attack_target, prism, reconstitute_ratio, rolling, shadow_done, sprite_done])
	RTFrameProfiler.mark("de_collect")
	var canvas: RID = game.get_canvas_item()
	_shadow_batch.submit(canvas)
	RTFrameProfiler.mark("de_shadow_submit")

	# Ground pass: special entities and decorations that sit under the sprites.
	for enemy_value in specials:
		var special: Dictionary = enemy_value
		if String(special.get("type", "")) == kind_amber_node:
			game.AmberSuturerPresentation.draw_node(game, special, camera)
		else:
			# Rastro embaixo, mergulho por cima (senao o rastro esconde o mergulho).
			game._draw_miasma_eel_relocation_path(special, camera)
			Phase6CreatureAnimation.draw_eel_dive(game, special, camera)
	for record_value in records:
		var r: Array = record_value
		var enemy: Dictionary = r[R_ENEMY]
		var pos: Vector2 = r[R_POS]
		var draw_pos: Vector2 = r[R_DRAW_POS]
		var visual_size: Vector2 = r[R_VISUAL_SIZE]
		var uid: int = r[R_UID]
		if String(r[R_KIND]) == kind_leech:
			game._draw_sanguessuga_state(enemy, camera)
		var reconstitute_ratio: float = r[R_RECON]
		if reconstitute_ratio > 0.0:
			for shard in range(5):
				var angle: float = t * 4.5 + float(shard) * TAU / 5.0 + uid * 0.01
				var shard_pos: Vector2 = pos + Vector2.from_angle(angle) * (18.0 + reconstitute_ratio * 42.0)
				game.draw_line(shard_pos, draw_pos, Color(1.0, 0.48, 0.1, 0.3 + reconstitute_ratio * 0.34), 2.0)
		if not bool(r[R_SHADOW_DONE]):
			game._draw_dynamic_shadow(r[R_TEX], pos, visual_size, r[R_FLIP], 0.4 * float(r[R_ALPHA]))
		if bool(r[R_TARGET]):
			game._draw_attack_target_marker(draw_pos + Vector2(0, visual_size.y * 0.3), visual_size.x * 0.43, game.locked_target_kind == "enemy" and game.locked_target_uid == uid)
		if bool(r[R_PRISM]):
			var c: Color = r[R_MODULATE]
			game.draw_circle(draw_pos + Vector2(0, 16), 46, Color(c.r, c.g, c.b, 0.18))
		_draw_enemy_ground_decor(game, r, camera, t)
		if phase7_kinds.has(r[R_KIND]):
			game._draw_phase7_enemy_vfx(enemy, camera, pos, draw_pos, visual_size)

	RTFrameProfiler.mark("de_ground")
	# Sprite pass.
	sprite_batch.submit(canvas)
	RTFrameProfiler.mark("de_sprite_submit")
	for record_value in records:
		var r: Array = record_value
		if bool(r[R_SPRITE_DONE]):
			continue
		var tex: Texture2D = r[R_TEX]
		var enemy: Dictionary = r[R_ENEMY]
		if bool(r[R_ROLLING]):
			var roll_dir: Vector2 = Vector2(enemy.get("phase7_roll_dir", enemy.get("facing_dir", Vector2.LEFT))).normalized()
			var roll_sign: float = 1.0 if roll_dir.x >= 0.0 else -1.0
			var roll_turns: float = game.PHASE7_PANGOLIRO_ROLL_VISUAL_TURNS
			var roll_rotation: float = float(enemy.get("phase7_timer", 0.0)) / maxf(0.01, game.PHASE7_PANGOLIRO_ROLL_TIME) * TAU * roll_turns * roll_sign
			if enemy.has("phase3_ritual_pose"):
				roll_rotation = float(enemy.get("_ritual_rot", 0.0))
			game._draw_entity_stretched_rotated(tex, r[R_DRAW_POS], r[R_VISUAL_SIZE], roll_rotation, r[R_MODULATE], r[R_FLIP])
		else:
			game._draw_entity(tex, r[R_DRAW_POS], r[R_VISUAL_SIZE], r[R_MODULATE], r[R_FLIP])
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	RTFrameProfiler.mark("de_sprite_immediate")
	# Overhead decorations.
	for record_value in records:
		var r: Array = record_value
		_draw_enemy_overlays(game, r, camera, t)

	RTFrameProfiler.mark("de_overlays")
	# Health bars last: plain rects merge into a single batch.
	var execute_threshold: float = game.execute_threshold
	for record_value in records:
		var r: Array = record_value
		var enemy: Dictionary = r[R_ENEMY]
		var uid: int = r[R_UID]
		var kind: String = r[R_KIND]
		if _enemy_bar_concealed(game, enemy, kind):
			continue
		var draw_pos: Vector2 = r[R_DRAW_POS]
		var visual_size: Vector2 = r[R_VISUAL_SIZE]
		var enemy_bar_pos := draw_pos + Vector2(-30.0, -visual_size.y * 0.55 - 10.0)
		var enemy_hp_ratio := float(enemy["hp"]) / maxf(0.001, float(enemy["max_hp"]))
		var tesla_bar_shock := float(enemy.get("tesla_shock", 0.0))
		var enemy_bar_draw_pos: Vector2 = enemy_bar_pos
		if tesla_bar_shock > 0.0:
			var shake_power: float = clampf(tesla_bar_shock / 0.42, 0.0, 1.0)
			enemy_bar_draw_pos += Vector2(sin(t * 90.0 + uid) * 2.8, cos(t * 76.0 + uid * 0.37) * 1.8) * shake_power
			game._draw_tesla_health_bar_fx(enemy_bar_draw_pos, 60.0, enemy_hp_ratio, tesla_bar_shock, uid)
		elif _enemy_health_bar_visible(game, enemy, enemy_hp_ratio, bool(r[R_TARGET])):
			if not styles.has(kind):
				styles[kind] = game._enemy_health_bar_style(enemy)
			_draw_enemy_health_bar(game, enemy, enemy_bar_draw_pos, 60.0, enemy_hp_ratio, styles[kind])
		if bool(enemy.get("sanguinaria_hunt", false)):
			game._draw_sanguinaria_hunt_mark(enemy_bar_draw_pos, 60.0)
		var static_stacks := int(enemy.get("eletrica_static_stacks", 0))
		if static_stacks > 0:
			var static_timer := float(enemy.get("eletrica_static_timer", 0.0))
			if static_timer > 0.0:
				game._draw_eletrica_static_indicator(game, enemy_bar_draw_pos + Vector2(30, -10), static_stacks, static_timer, uid)
		if execute_threshold > 0.0:
			game._draw_collector_threshold(enemy_bar_draw_pos, 60.0, execute_threshold, enemy_hp_ratio)


static func _valid_frames(game: Node2D, key: String) -> Array:
	var frames = game.textures.get(key, [])
	if not frames is Array:
		return []
	for frame in frames:
		if not frame is Texture2D:
			return []
	return frames


static func _append_enemy_shadow(tex: Texture2D, center: Vector2, size: Vector2, flip_h: bool, alpha: float, light_sway: float, cast_rotation: float) -> void:
	# Same geometry as _draw_dynamic_shadow: the sprite rect (bottom-anchored on
	# the foot) squashed and skewed on the ground, drawn twice in black.
	var foot := center + Vector2(0.0, size.y * 0.5)
	var horizontal := -1.0 if flip_h else 1.0
	var local := Transform2D(0.0, Vector2(size.x, -size.y), 0.0, Vector2(0.0, -size.y * 0.5))
	# Mancha de contato radial + um unico passe de silhueta (mesmo custo de
	# 2 instancias por inimigo de antes, com leitura bem mais macia).
	var contact := Transform2D(0.0, Vector2(size.x * 0.72, maxf(10.0, size.x * 0.28)), 0.0, foot + Vector2(light_sway * 0.4, 1.0))
	var core := Transform2D(cast_rotation, Vector2(horizontal, -0.26), 0.0, foot + Vector2(7.0 + light_sway, 3.0)) * local
	_shadow_batch.append_xform(RTWorldLighting.light_texture(), contact, Color(0.0, 0.0, 0.0, alpha * 0.72), center)
	_shadow_batch.append_xform(tex, core, Color(0.0, 0.0, 0.0, alpha * 0.6), center)


static func _draw_enemy_overlays(game: Node2D, r: Array, camera: Vector2, t: float) -> void:
	var enemy: Dictionary = r[R_ENEMY]
	var kind: String = r[R_KIND]
	var pos: Vector2 = r[R_POS]
	var draw_pos: Vector2 = r[R_DRAW_POS]
	var visual_size: Vector2 = r[R_VISUAL_SIZE]
	var uid: int = r[R_UID]
	var ocaso := float(enemy.get("crepuscular_ocaso_mark", 0.0))
	if ocaso > 0.0:
		game._draw_crepuscular_ocaso_cracks(draw_pos, visual_size, uid, ocaso)
	if game.current_phase == 4:
		game._draw_phase4_enemy_identity(enemy, draw_pos, r[R_SIZE])
	var lac := int(enemy.get("laceracao", 0))
	if lac > 0:
		game._draw_centered("x%d" % lac, pos + Vector2(28, -36), 14, Color(1.0, 0.2, 0.25))
	if float(enemy.get("phase3_fervor_timer", 0.0)) > 0.0:
		var fervor_pulse := 0.5 + 0.5 * sin(t * 8.0 + float(uid % 17))
		game.draw_arc(pos, visual_size.x * (0.42 + fervor_pulse * 0.05), 0.0, TAU, 24, Color(0.68, 1.0, 0.28, 0.46), 2.0)
	if kind == game.ENEMY_COMMON:
		return
	if kind == game.ENEMY_AGGLOMERATOR:
		for i in range(8):
			var ang := t * 5.0 + i * TAU / 8.0
			game.draw_circle(pos + Vector2(cos(ang), sin(ang)) * 44.0, 3 + int(i % 3), Color(0.48, 0.48, 0.56, 0.75))
	elif kind == game.ENEMY_PROJECTOR:
		var pr := 24.0 + sin(t * 9.0) * 3.0
		game.draw_arc(pos, pr, 0, TAU, 40, Color(1.0, 0.76, 0.28, 0.86), 2)
		game.draw_circle(pos + Vector2(0, -12), 5, Color(1.0, 0.96, 0.62, 0.95))
	elif kind == game.ENEMY_CRYSTAL:
		game._draw_hex(pos, 38.0 + sin(t * 4.0) * 8.0, Color(0.0, 0.78, 1.0, 0.7))
	elif kind == game.ENEMY_LARAPIO:
		var stolen := int(enemy.get("stolen", 0))
		if stolen > 0:
			var bag_pulse := 0.5 + 0.5 * sin(t * 8.0)
			game.draw_circle(draw_pos + Vector2(23, -21), 11.0 + bag_pulse * 2.0, Color(1.0, 0.78, 0.18, 0.72))
			game.draw_circle(draw_pos + Vector2(23, -21), 5.0, Color(0.45, 0.24, 0.04, 0.88))
			game._draw_centered(str(stolen), draw_pos + Vector2(23, -39), 11, Color(1.0, 0.92, 0.42, 0.92))
	elif kind == game.ENEMY_COUT_ATTACK_SPEED:
		var stacks := int(enemy.get("as_stack", 0))
		var pulse := 0.5 + 0.5 * sin(t * 9.0 + uid)
		game.draw_arc(pos, 36.0 + pulse * 5.0, - t * 2.4, TAU - t * 2.4, 32, Color(1.0, 0.72, 0.16, 0.82), 2.6)
		if stacks > 0:
			game._draw_centered("x%d" % stacks, pos + Vector2(0, -66), 15, Color(1.0, 0.86, 0.34, 0.92))
	elif kind == game.ENEMY_GUARDIAO:
		var shield_dir := Vector2(enemy.get("facing_dir", Vector2.LEFT)).normalized()
		game.draw_arc(pos + shield_dir * 26.0, 42.0, shield_dir.angle() - PI * 0.45, shield_dir.angle() + PI * 0.45, 24, Color(0.78, 0.92, 0.56, 0.82), 5.0)
	elif kind == game.ENEMY_FLAGELANTE:
		if float(enemy.get("phase3_surge_timer", 0.0)) > 0.0:
			var trail_dir := -Vector2(enemy.get("last_move_dir", Vector2.RIGHT)).normalized()
			game.draw_line(pos + trail_dir * 18.0, pos + trail_dir * 54.0, Color(0.72, 1.0, 0.3, 0.58), 4.0)
	elif kind == game.ENEMY_SALMODIANTE:
		if float(enemy.get("phase3_chant_prepare", 0.0)) > 0.0:
			var chant_target := Vector2(enemy.get("phase3_chant_target", game.player_pos)) - camera
			var chant_dir := (chant_target - pos).normalized()
			for fan_angle in [-game.PHASE3_SALMODIANTE_FAN_ANGLE, 0.0, game.PHASE3_SALMODIANTE_FAN_ANGLE]:
				game.draw_line(pos, pos + chant_dir.rotated(float(fan_angle)) * 92.0, Color(0.82, 0.4, 1.0, 0.42), 2.0)
	elif kind == game.ENEMY_SHIELD_REFLECTOR:
		var shield_dir := Vector2(enemy.get("facing_dir", Vector2.LEFT)).normalized()
		if game._shield_reflector_active(enemy):
			var flash := clampf(float(enemy.get("shield_flash", 0.0)) / 0.32, 0.0, 1.0)
			var shield_color := Color(0.76, 0.96, 1.0, 0.76 + flash * 0.22)
			game.draw_arc(pos + shield_dir * 28.0, 44.0 + flash * 9.0, shield_dir.angle() - PI * 0.46, shield_dir.angle() + PI * 0.46, 28, shield_color, 5.0 + flash * 3.0)
			game.draw_line(pos + shield_dir * 32.0 + shield_dir.orthogonal() * 24.0, pos + shield_dir * 32.0 - shield_dir.orthogonal() * 24.0, Color(0.86, 1.0, 1.0, 0.52), 2.0)
		else:
			var speed_pulse := 0.5 + 0.5 * sin(t * 10.0 + uid)
			game.draw_line(pos - shield_dir * (30.0 + speed_pulse * 12.0), pos - shield_dir * 58.0, Color(1.0, 0.58, 0.18, 0.5), 3.0)
	elif kind == game.ENEMY_PYRO_PENGUIN:
		var flame_pulse := 0.5 + 0.5 * sin(t * 9.0 + uid)
		game.draw_arc(draw_pos, 45.0, t * 2.2, t * 2.2 + PI * 1.35, 30, Color(1.0, 0.44, 0.08, 0.82), 3.0)



# Ground decorations: wide auras/zones sit under every sprite so they tint the
# floor instead of washing over neighbouring enemies.
static func _draw_enemy_ground_decor(game: Node2D, r: Array, camera: Vector2, t: float) -> void:
	var kind: String = r[R_KIND]
	if Dictionary(r[R_ENEMY]).has("chrono"):
		ChronoFx.draw_aura(game, r[R_ENEMY], r[R_POS], r[R_VISUAL_SIZE], t, r[R_UID])
	if kind == game.ENEMY_COMMON:
		return
	var enemy: Dictionary = r[R_ENEMY]
	var pos: Vector2 = r[R_POS]
	var draw_pos: Vector2 = r[R_DRAW_POS]
	var uid: int = r[R_UID]
	if kind == game.ENEMY_LARAPIO:
		if int(enemy.get("stolen", 0)) > 0:
			if enemy["hp"] < enemy["max_hp"] * 0.7:
				var ratio := clampf(float(enemy.get("portal", 0.0)) / game.LARAPIO_PORTAL_TIME, 0.0, 1.0)
				var portal_center := pos + Vector2(0, 28)
				var portal_radius: float = 18.0 + 42.0 * ratio
				var portal_tilt := -0.18 + sin(t * 1.7 + uid) * 0.035
				game.draw_set_transform(portal_center, portal_tilt, Vector2(1.0 + ratio * 0.2, 0.34 + ratio * 0.06))
				game.draw_circle(Vector2.ZERO, portal_radius, Color(0.15, 0.0, 0.25, 0.44))
				game.draw_arc(Vector2.ZERO, portal_radius + 3.0, - t * 2.0, TAU - t * 2.0, 48, Color(0.75, 0.2, 1.0, 0.82), 3.2)
				game.draw_arc(Vector2.ZERO, portal_radius * 0.68, t * 2.4, t * 2.4 + PI * 1.45, 34, Color(1.0, 0.74, 0.32, 0.56), 2.0)
				game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif kind == game.ENEMY_COUT_ATTACK_SPEED:
		var stacks := int(enemy.get("as_stack", 0))
		var aura_alpha := 0.12 + stacks * 0.035
		var rebuild_pulse: float = clampf(float(enemy.get("reconstitute_pulse", 0.0)) / 0.55, 0.0, 1.0)
		game.draw_circle(pos, game.COUT_AS_AURA_RADIUS + rebuild_pulse * 18.0, Color(1.0, 0.5, 0.08, minf(0.3, aura_alpha + rebuild_pulse * 0.08)))
		if rebuild_pulse > 0.0:
			game.draw_arc(pos, game.COUT_AS_AURA_RADIUS + 12.0 + rebuild_pulse * 28.0, - t * 5.0, TAU - t * 5.0, 64, Color(1.0, 0.76, 0.2, 0.88 * rebuild_pulse), 4.0)
	elif kind == game.ENEMY_INCENSARIO:
		if float(enemy.get("prepare", 0.0)) > 0.0:
			var target := Vector2(enemy.get("miasma_target", game.player_pos)) - camera
			game.draw_circle(target, 64.0, Color(0.42, 0.72, 0.08, 0.13))
			game.draw_arc(target, 64.0, 0, TAU, 40, Color(0.72, 1.0, 0.28, 0.82), 3.0)
	elif kind == game.ENEMY_RELICARIO:
		if float(enemy.get("phase3_relic_pulse", 0.0)) > 0.0:
			var relic_ratio := clampf(float(enemy.get("phase3_relic_pulse", 0.0)) / 0.7, 0.0, 1.0)
			game.draw_arc(pos, game.PHASE3_RELIC_RADIUS * (1.0 - relic_ratio * 0.55), 0.0, TAU, 48, Color(0.7, 0.92, 0.3, 0.42 * relic_ratio), 3.0)
	elif kind == game.ENEMY_CURATER:
		game.draw_arc(pos, 92, 0, TAU, 48, Color(0.32, 1.0, 0.42, 0.35), 2)
		for i in range(7):
			var px := pos.x + cos(i * 1.7) * 30.0 + sin(t * 2.0 + i) * 2.0
			var py := pos.y + 26.0 + sin(i * 1.3) * 8.0
			game.draw_line(Vector2(px, py), Vector2(px, py - 10 - (i % 3) * 3), Color(0.28, 0.86, 0.36), 2)
			game.draw_circle(Vector2(px + 3, py - 12), 4, Color(0.5, 1.0, 0.58))
	elif kind == game.ENEMY_PYRO_PENGUIN:
		var flame_pulse := 0.5 + 0.5 * sin(t * 9.0 + uid)
		game.draw_circle(draw_pos + Vector2(0, 24), 25.0 + flame_pulse * 5.0, Color(1.0, 0.12, 0.02, 0.13))


static func _plain_common_enemy_for_batch(game: Node2D, enemy: Dictionary, kind: String, alpha: float, is_attack_target: bool, prismatica_active: bool) -> bool:
	if kind != game.ENEMY_COMMON or game.current_phase == 4 or prismatica_active or is_attack_target:
		return false
	if alpha < 0.999 or float(enemy.get("hp", 0.0)) < float(enemy.get("max_hp", 1.0)) * 0.999:
		return false
	if game.execute_threshold > 0.0 or bool(enemy.get("sanguinaria_hunt", false)):
		return false
	for key in ["reconstitute_time", "tesla_shock", "crepuscular_ocaso_mark", "eletrica_static_timer"]:
		if float(enemy.get(key, 0.0)) > 0.0:
			return false
	return int(enemy.get("laceracao", 0)) <= 0


static func _draw_crepuscular_player_aura(game: Node2D, camera: Vector2, player_screen: Vector2) -> void:
	var phase: String = String(game.aura_state.get("crepuscular_phase", "alvorada"))
	var timer_ratio: float = clampf(float(game.aura_state.get("crepuscular_phase_timer", 0.0)) / game.AuraSystem.CREPUSCULAR_PHASE_TIME, 0.0, 1.0)
	var approach: float = 1.0 - timer_ratio
	var dawn = Color(1.0, 0.88, 0.44, 0.0)
	var dusk = Color(0.82, 0.22, 1.0, 0.0)
	var base: Color = dawn.lerp(dusk, approach) if phase == "alvorada" else dusk.lerp(dawn, approach)
	var flash: float = clampf(game.crepuscular_phase_flash_timer / 0.95, 0.0, 1.0)
	for ring in range(4):
		var radius: float = 38.0 + ring * 14.0 + sin(game.time_alive * (2.1 + ring * 0.25)) * (2.0 + approach * 4.0)
		var alpha: float = 0.16 + approach * 0.16 + flash * 0.18 - ring * 0.025
		game.draw_arc(player_screen, radius, -game.time_alive * (0.75 + ring * 0.18), TAU - game.time_alive * (0.75 + ring * 0.18), 58, Color(base.r, base.g, base.b, maxf(0.03, alpha)), 2.0 + flash)
	if game.crepuscular_spotlight_timer > 0.0:
		var ratio: float = clampf(game.crepuscular_spotlight_timer / 0.7, 0.0, 1.0)
		var top: Vector2 = player_screen + Vector2(0, -360.0)
		var beam = PackedVector2Array([
			top + Vector2(-44.0 * ratio, 0.0),
			top + Vector2(44.0 * ratio, 0.0),
			player_screen + Vector2(52.0, 46.0),
			player_screen + Vector2(-52.0, 46.0)
		])
		game.draw_polygon(beam, PackedColorArray([Color(1.0, 0.93, 0.52, 0.0), Color(1.0, 0.93, 0.52, 0.0), Color(1.0, 0.93, 0.52, 0.22 * ratio), Color(1.0, 0.93, 0.52, 0.22 * ratio)]))
		game.draw_circle(player_screen, 54.0 + sin(game.time_alive * 18.0) * 3.0, Color(1.0, 0.86, 0.35, 0.18 * ratio))


static func _draw_tesla_enemy_crown(game: Node2D, center: Vector2, shock_time: float, uid: int) -> void :
	var alpha: float = clamp(shock_time / 0.42, 0.18, 1.0)
	var radius: float = 34.0 + sin(game.time_alive * 12.0 + uid) * 3.0
	game.draw_arc(center, radius, game.time_alive * 2.2, game.time_alive * 2.2 + TAU * 0.72, 42, Color(0.35, 1.0, 1.0, 0.44 * alpha), 2.2)
	for i in range(3 if Lightning.quality(game) == Lightning.PERFORMANCE else 5):
		var ang: float = game.time_alive * 4.6 + float(i) * TAU / 5.0 + float(uid) * 0.017
		var a: Vector2 = center + Vector2.from_angle(ang) * (radius * 0.55)
		var b: Vector2 = center + Vector2.from_angle(ang + 0.36) * (radius + 8.0)
		Lightning.bolt(game, a, b, uid + i, game.time_alive, Color(0.35, 0.9, 1.0), alpha * 0.6, 1.5, Lightning.PERFORMANCE)


static func _draw_gravitante_enemy_distortion(game: Node2D, enemy: Dictionary, center_world: Vector2, camera: Vector2, radius: float, _progress: float, intensity: float) -> void :
	var pos: Vector2 = enemy["pos"]
	if not game._world_point_in_view(pos, camera, 100.0):
		return
	var radial := (pos - center_world).normalized()
	var proximity := 1.0 - clampf(pos.distance_to(center_world) / maxf(1.0, radius), 0.0, 1.0)
	var tangent := radial.orthogonal()
	var size: Vector2 = game._enemy_draw_size(enemy)
	var ghost_size := Vector2(size.x * (1.04 + proximity * 0.18), size.y * 0.94)
	# A single subtle echo. The real sprite/HP stay at the authoritative position.
	game._draw_enemy_texture_raw(game._enemy_texture(enemy), pos - camera - tangent * (5.0 + proximity * 10.0),
		ghost_size, 0.0, Color(0.48, 0.8, 0.94, 0.09 + minf(intensity, 1.0) * 0.07), game._enemy_should_flip(enemy))


static func _draw_player(game: Node2D, camera: Vector2) -> void :
	if game.henry_incendiary_ability_controller.entrance_active and game.active_character_key == game.CHARACTER_HENRY:
		return # Drawn after the temporal world tint, unaffected by it.
	# Mantem o ultimo quadro do personagem visivel enquanto a camera de morte
	# fecha sobre o corpo. Fora dessa curta cinematica, mortos continuam ocultos.
	if game.is_dead and game.mode != "death_slow":
		return
	if MerchantRiftTransitionPresentation.draw_player(game, camera):
		return
	if game._draw_player_start_down(camera):
		return
	if game.attack_dragging:
		var p = game.player_pos - camera
		var color = game._manifestation_color()
		color.a = 0.65
		game.draw_arc(p, 68.0, 0, TAU, 36, color, 2.5)
		var ball_p = p + game.attack_drag_direction * 68.0
		color.a = 1.0
		game.draw_circle(ball_p, 8.0, color)
		game.draw_circle(ball_p, 14.0, Color(color.r, color.g, color.b, 0.26))
	var tex = game._player_texture()
	var ground_center = game.player_pos - camera
	var colossus_leap_height: float = game.henry_colossus_ability_controller.leap_visual_height() if game.active_character_key == game.CHARACTER_HENRY else 0.0
	var center = ground_center + Vector2(0.0, -colossus_leap_height - RTAcorrentadaChainPresentation.draw_ground(game, camera))
	var profile = game._player_draw_profile()
	var move = game._read_move()
	if game.active_character_key == game.CHARACTER_HENRY and game.player_freeze_visual_timer > 0.0:
		move = Vector2.ZERO
	var rotation = 0.0
	var flip_h = game._should_flip_player_sprite()
	if move.y < -0.2 and abs(move.x) > 0.2:
		rotation = deg_to_rad(15.0) if move.x > 0.0 else deg_to_rad(-15.0)
	if game._shadows_enabled() and tex != null:
		var s_rot = rotation + deg_to_rad(-10.0 if flip_h else 10.0)
		var s_scale = Vector2(-1.0 if flip_h else 1.0, -0.35)
		game.draw_set_transform(ground_center + profile.get("offset", Vector2.ZERO) + Vector2(0, 38.0), s_rot, s_scale)
		var shadow_color = Color(0.0, 0.0, 0.0, 0.42)
		if bool(profile.get("preserve_height", false)):
			var tex_size = tex.get_size()
			if tex_size.y > 0.0:
				var target_height = float(profile.get("height", game.PLAYER_DRAW_LACERAR_HEIGHT))
				var draw_size = tex_size * (target_height / tex_size.y)
				var pos = Vector2( - draw_size.x * 0.5, game.PLAYER_DRAW_BOX_SIZE.y * 0.5 - draw_size.y)
				game.draw_texture_rect(tex, Rect2(pos, draw_size), false, shadow_color)
		else:
			var draw_size = profile["size"]
			var pos = Vector2( - draw_size.x * 0.5, game.PLAYER_DRAW_BOX_SIZE.y * 0.5 - draw_size.y)
			if bool(profile.get("fit_aspect", false)):
				var tex_size = tex.get_size()
				if tex_size.x > 0.0 and tex_size.y > 0.0:
					var fit_scale = min(draw_size.x / tex_size.x, draw_size.y / tex_size.y)
					draw_size = tex_size * fit_scale
					pos = Vector2( - draw_size.x * 0.5, game.PLAYER_DRAW_BOX_SIZE.y * 0.5 - draw_size.y)
			game.draw_texture_rect(tex, Rect2(pos, draw_size), false, shadow_color)
		game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var player_modulate = Color(1.0, 1.0, 1.0, game.skirmish_items_controller.player_alpha()) * RTAcorrentadaChainPresentation.body_tint(game)
	if bool(profile.get("preserve_height", false)):
		game._draw_entity_by_height_rotated(tex, center + profile["offset"], float(profile.get("height", game.PLAYER_DRAW_LACERAR_HEIGHT)), rotation, player_modulate, flip_h)
	else:
		if bool(profile.get("fit_aspect", false)):
			game._draw_entity_fit_flipped(tex, center + profile["offset"], profile["size"], flip_h, player_modulate, true)
		else:
			game._draw_entity_stretched_rotated(tex, center + profile["offset"], profile["size"], rotation, player_modulate, flip_h)
	HenryQuimeraPresentation.draw_local(game, tex, center, profile, rotation, player_modulate, flip_h)
	RTAcorrentadaChainPresentation.draw_chains(game, camera)
	PlayerStatusVfx.draw(game, center)
	if game.is_multiplayer and game._is_local_run_leader():
		game._draw_leader_crown(center + Vector2(0.0, -62.0), 0.82, Color(1.0, 0.86, 0.18, 0.95))


static func _draw_player_start_down(game: Node2D, camera: Vector2) -> bool:
	if not game._player_start_down_active():
		return false
	if game.active_character_key == game.CHARACTER_HENRY:
		return _draw_henry_entry(game, camera)
	if game._cancel_player_start_down_landing_on_move():
		return false
	if game.manifestation_key == "acorrentada":
		return _draw_acorrentada_start_down(game, camera)
	var intro_key := "player_start_down"
	if game.manifestation_key == "lacerante":
		intro_key = "player_lacerante_start_down"
	elif game.manifestation_key == "prismatica":
		intro_key = "player_prismatica_start_down"
	elif game.manifestation_key == "parasitica":
		intro_key = "player_parasitica_start_down"
	var frames: Array = game.textures.get(intro_key, [])
	if frames.is_empty():
		return false
	if game.manifestation_key == "lacerante":
		return _draw_lacerante_start_down(game, camera, frames)
	if game.manifestation_key == "parasitica":
		return _draw_parasitica_start_down(game, camera, frames)
	var center: Vector2 = game.player_pos - camera
	var tex: Texture2D = null
	var draw_size = Vector2(66.0, 92.0)
	var air_offset = Vector2.ZERO
	var v2: bool = frames.size() >= 8 and RTGeovanaV2.is_v2(frames[0])
	if game.player_start_down_fall_timer > 0.0:
		var progress: float = clampf(1.0 - game.player_start_down_fall_timer / game.PLAYER_START_DOWN_FALL_TIME, 0.0, 1.0)
		var eased: float = 1.0 - pow(1.0 - progress, 3.0)
		var frame_idx: int = 2 if progress >= 0.78 else (int(floor(progress / game.PLAYER_START_DOWN_FRAME_TIME)) % 2)
		if v2:
			frame_idx = RTGeovanaV2.start_down_frame(true, progress, 0.0, game.PLAYER_START_DOWN_LAND_TIME, game.PLAYER_START_DOWN_FRAME_TIME)
		tex = frames[clampi(frame_idx, 0, frames.size() - 1)]
		air_offset = Vector2(0.0, -lerpf(game.PLAYER_START_DOWN_HEIGHT, 0.0, eased))
		var shadow_alpha: float = lerpf(0.12, 0.38, eased)
		game.draw_set_transform(center + Vector2(0.0, 40.0), 0.0, Vector2(1.0 + eased * 0.55, 0.26 + eased * 0.12))
		game.draw_circle(Vector2.ZERO, lerpf(18.0, 42.0, eased), Color(0.0, 0.0, 0.0, shadow_alpha))
		game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		var elapsed: float = game.PLAYER_START_DOWN_LAND_TIME - game.player_start_down_landing_timer
		var landing_frame: int = int(floor(elapsed / game.PLAYER_START_DOWN_FRAME_TIME))
		var land_idx: int = 3 + landing_frame % 3
		if v2:
			land_idx = RTGeovanaV2.start_down_frame(false, 1.0, elapsed, game.PLAYER_START_DOWN_LAND_TIME, game.PLAYER_START_DOWN_FRAME_TIME)
		tex = frames[clampi(land_idx, 0, frames.size() - 1)]
		var squash: float = sin(clampf(elapsed / 0.32, 0.0, 1.0) * PI)
		draw_size = Vector2(70.0 + squash * 10.0, 86.0 - squash * 8.0)
		game.draw_set_transform(center + Vector2(0.0, 40.0), 0.0, Vector2(1.35, 0.32))
		game.draw_circle(Vector2.ZERO, 40.0, Color(0.0, 0.0, 0.0, 0.36))
		game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if tex == null:
		return false
	if v2:
		# Mesma escala e pes do resto da Geovana v2 (sem achatar no pouso: a arte ja tem o impacto).
		game._draw_entity_by_height_rotated(tex, center + air_offset + RTGeovanaV2.FEET_OFFSET, RTGeovanaV2.DRAW_HEIGHT, 0.0, Color.WHITE, game._should_flip_player_sprite())
		return true
	game._draw_entity_fit(tex, center + air_offset, draw_size, Color.WHITE, game._should_flip_player_sprite())
	return true


static func _draw_acorrentada_start_down(game: Node2D, camera: Vector2) -> bool:
	var center: Vector2 = game.player_pos - camera
	var falling: bool = game.player_start_down_fall_timer > 0.0
	var progress: float
	var air_offset := Vector2.ZERO
	if falling:
		progress = clampf(1.0 - game.player_start_down_fall_timer / game.PLAYER_START_DOWN_FALL_TIME, 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - progress, 3.0)
		air_offset.y = -lerpf(game.PLAYER_START_DOWN_HEIGHT, 0.0, eased)
		var shadow_alpha := lerpf(0.12, 0.38, eased)
		game.draw_set_transform(center + Vector2(0.0, 40.0), 0.0, Vector2(1.0 + eased * 0.55, 0.26 + eased * 0.12))
		game.draw_circle(Vector2.ZERO, lerpf(18.0, 42.0, eased), Color(0.0, 0.0, 0.0, shadow_alpha))
		game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		progress = clampf(1.0 - game.player_start_down_landing_timer / game.PLAYER_START_DOWN_LAND_TIME, 0.0, 1.0)
		game.draw_set_transform(center + Vector2(0.0, 40.0), 0.0, Vector2(1.35, 0.32))
		game.draw_circle(Vector2.ZERO, 40.0, Color(0.0, 0.0, 0.0, 0.36))
		game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var tex: Texture2D = RTAcorrentadaSprites.start_down_texture(falling, progress)
	if tex == null:
		return false
	game._draw_entity_by_height_rotated(
		tex,
		center + air_offset + RTAcorrentadaSprites.FEET_OFFSET,
		RTAcorrentadaSprites.DRAW_HEIGHT,
		0.0,
		Color.WHITE,
		false
	)
	return true


static func _draw_lacerante_start_down(game: Node2D, camera: Vector2, frames: Array) -> bool:
	if frames.size() < 6:
		return false
	var center: Vector2 = game.player_pos - camera
	var frame_idx := 0
	var sprite_offset := Vector2.ZERO
	var impact_strength := 0.0
	var smoke_strength := 0.0
	var character_alpha := 1.0
	if game.player_start_down_fall_timer > 0.0:
		var progress := clampf(1.0 - game.player_start_down_fall_timer / game.PLAYER_START_DOWN_FALL_TIME, 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - progress, 3.0)
		frame_idx = 0 if progress < 0.34 else (1 if progress < 0.70 else 2)
		sprite_offset.y = -lerpf(196.0, 0.0, eased)
		impact_strength = smoothstep(0.74, 1.0, progress)
		smoke_strength = smoothstep(0.78, 1.0, progress)
		# The smoke bomb falls slightly ahead of her and disappears in the burst.
		if progress > 0.36 and progress < 0.88:
			var bomb_progress := clampf((progress - 0.36) / 0.52, 0.0, 1.0)
			var bomb_pos := center + Vector2(16.0 + sin(progress * 12.0) * 3.0, lerpf(-104.0, 34.0, bomb_progress * bomb_progress))
			game.draw_circle(bomb_pos, 4.5, Color(0.035, 0.025, 0.045, 1.0))
			game.draw_arc(bomb_pos + Vector2(2.5, -4.0), 3.5, PI, PI * 1.65, 7, Color(0.92, 0.22, 0.18, 0.9), 1.4)
	else:
		var elapsed: float = game.PLAYER_START_DOWN_LAND_TIME - game.player_start_down_landing_timer
		var progress: float = clampf(elapsed / maxf(0.01, game.PLAYER_START_DOWN_LAND_TIME), 0.0, 1.0)
		frame_idx = 3 if progress < 0.34 else (4 if progress < 0.68 else 5)
		impact_strength = 1.0 - smoothstep(0.0, 0.44, progress)
		smoke_strength = 1.0 - smoothstep(0.18, 1.0, progress)
		character_alpha = lerpf(0.72, 1.0, smoothstep(0.06, 0.42, progress))

	var ring_alpha := clampf(impact_strength * 0.52, 0.0, 0.52)
	if ring_alpha > 0.01:
		var ring_radius := 24.0 + (1.0 - impact_strength) * 58.0
		game.draw_set_transform(center + Vector2(0.0, 39.0), 0.0, Vector2(1.65, 0.34))
		game.draw_circle(Vector2.ZERO, 42.0, Color(0.025, 0.015, 0.025, 0.34))
		game.draw_arc(Vector2.ZERO, ring_radius, 0.0, TAU, 36, Color(0.52, 0.08, 0.13, ring_alpha), 3.0)
		game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_lacerante_smoke_layer(game, center, smoke_strength, false)
	game._draw_entity_by_height_rotated(frames[frame_idx], center + sprite_offset, 112.0, 0.0, Color(1.0, 1.0, 1.0, character_alpha))
	_draw_lacerante_smoke_layer(game, center, smoke_strength, true)
	return true


static func _draw_lacerante_smoke_layer(game: Node2D, center: Vector2, strength: float, foreground: bool) -> void:
	if strength <= 0.01:
		return
	var expansion := smoothstep(0.0, 1.0, strength)
	var count := 7 if game.gfx_low_resource else 12
	for index in range(count):
		if (index % 2 == 0) != foreground:
			continue
		var side := -1.0 if index % 4 < 2 else 1.0
		var rank := float(index / 2)
		var horizontal := side * (10.0 + rank * 8.5) * (0.55 + expansion * 0.85)
		var rise := -6.0 - float(index % 5) * 5.0 - expansion * (4.0 + rank * 1.8)
		var puff_center := center + Vector2(horizontal, 35.0 + rise)
		var radius := (11.0 + float(index % 4) * 3.3) * (0.55 + expansion * 0.62)
		var alpha := strength * (0.54 if foreground else 0.42)
		var puff_color := Color(0.075, 0.055, 0.085, alpha)
		if index % 3 == 0:
			puff_color = Color(0.22, 0.055, 0.08, alpha * 0.82)
		game.draw_circle(puff_center, radius, puff_color)
		game.draw_arc(puff_center, radius * 0.78, PI * 0.12, PI * 1.34, 12, Color(0.64, 0.15, 0.18, alpha * 0.42), 1.4)
	var wisp_alpha := strength * (0.48 if foreground else 0.34)
	for wisp in range(3):
		var wisp_side := -1.0 if wisp % 2 == 0 else 1.0
		var start := center + Vector2(wisp_side * (19.0 + float(wisp) * 11.0), 32.0 - float(wisp) * 5.0)
		var end := start + Vector2(wisp_side * (19.0 + expansion * 12.0), -12.0 - float(wisp) * 5.0)
		game.draw_line(start, end, Color(0.50, 0.10, 0.14, wisp_alpha), 2.0 + expansion)


static func _draw_parasitica_start_down(game: Node2D, camera: Vector2, frames: Array) -> bool:
	const MONSTER_FRAME_COUNT := 5
	const GEOVANA_FRAME_OFFSET := MONSTER_FRAME_COUNT
	if frames.size() < GEOVANA_FRAME_OFFSET + 3:
		return false
	var center: Vector2 = game.player_pos - camera
	var creature_box := Vector2(235.0, 360.0)
	var creature_ground_center := center + Vector2(0.0, -120.0)
	var creature_center := creature_ground_center
	var creature_tex: Texture2D
	var landing_progress := 0.0
	var mouth_foreground := false
	var impact_pulse := 0.0

	if game.player_start_down_fall_timer > 0.0:
		var fall_progress := clampf(1.0 - game.player_start_down_fall_timer / game.PLAYER_START_DOWN_FALL_TIME, 0.0, 1.0)
		var fall_eased := 1.0 - pow(1.0 - fall_progress, 3.0)
		var fall_frame := 0 if fall_progress < 0.34 else (1 if fall_progress < 0.58 else (2 if fall_progress < 0.78 else (3 if fall_progress < 0.90 else 4)))
		creature_tex = frames[fall_frame]
		# The complete silhouette starts above the viewport. Its authored scale
		# never changes during the descent, so no part is revealed by clipping.
		creature_center.y = lerpf(-creature_box.y * 0.56, creature_ground_center.y, fall_eased)
		var shadow_alpha := lerpf(0.04, 0.40, fall_eased)
		game.draw_set_transform(center + Vector2(0.0, 42.0), 0.0, Vector2(0.7 + fall_eased * 0.75, 0.18 + fall_eased * 0.16))
		game.draw_circle(Vector2.ZERO, lerpf(12.0, 43.0, fall_eased), Color(0.0, 0.0, 0.0, shadow_alpha))
		game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if fall_progress > 0.58 and fall_progress < 0.94:
			impact_pulse = sin((fall_progress - 0.58) / 0.36 * PI)
	else:
		landing_progress = clampf(1.0 - game.player_start_down_landing_timer / game.PLAYER_START_DOWN_LAND_TIME, 0.0, 1.0)
		var reverse_frame := 4 if landing_progress < 0.40 else (3 if landing_progress < 0.55 else (2 if landing_progress < 0.68 else (1 if landing_progress < 0.84 else 0)))
		creature_tex = frames[reverse_frame]
		mouth_foreground = reverse_frame >= 3
		# Hold the downward-facing mouth around the crouched Geovana first,
		# then withdraw the creature through the same upper-screen path.
		var retreat := smoothstep(0.22, 1.0, landing_progress)
		creature_center.y = lerpf(creature_ground_center.y, -creature_box.y * 0.56, retreat)
		impact_pulse = sin(clampf(landing_progress * 3.0, 0.0, 1.0) * PI)

	game.draw_set_transform(center + Vector2(0.0, 43.0), 0.0, Vector2(1.0, 0.34))
	game.draw_circle(Vector2.ZERO, 38.0 + impact_pulse * 18.0, Color(0.45, 0.52, 0.04, 0.20 + impact_pulse * 0.22))
	game.draw_circle(Vector2.ZERO, 25.0 + impact_pulse * 9.0, Color(0.92, 0.18, 0.45, 0.14 + impact_pulse * 0.16))
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	game._draw_entity_fit(creature_tex, creature_center, creature_box, Color.WHITE, false)

	# Geovana is a separate layer so the giant entrance creature never changes
	# her scale. Frames 5-7 use the same 162x232 canvas and landing silhouettes
	# as Eletrica's original entrance.
	if game.player_start_down_fall_timer <= 0.0:
		var geo_index := GEOVANA_FRAME_OFFSET + mini(int(floor(landing_progress * 3.0)), 2)
		var geo_tex: Texture2D = frames[geo_index]
		if geo_tex != null:
			var geo_release := smoothstep(0.02, 0.58, landing_progress)
			var geo_alpha := smoothstep(0.0, 0.12, landing_progress)
			# Start inside the dark throat and settle onto the map as the jaw rises.
			# The foreground teeth below keep the crouched body visually enclosed.
			var geo_center := center + Vector2(0.0, lerpf(-34.0, 0.0, geo_release))
			var landing_elapsed: float = float(game.PLAYER_START_DOWN_LAND_TIME - game.player_start_down_landing_timer)
			var landing_squash: float = sin(clampf(landing_elapsed / 0.32, 0.0, 1.0) * PI)
			var geo_box := Vector2(70.0 + landing_squash * 10.0, 86.0 - landing_squash * 8.0)
			game._draw_entity_fit(geo_tex, geo_center, geo_box, Color(1.0, 1.0, 1.0, geo_alpha))
			if mouth_foreground:
				_draw_parasitica_mouth_foreground(game, creature_tex, creature_center, creature_box)

	if impact_pulse > 0.02:
		for streak_index in range(10):
			var streak_side := -1.0 if streak_index % 2 == 0 else 1.0
			var streak_rank := float(streak_index / 2)
			var streak_start := center + Vector2(streak_side * (18.0 + streak_rank * 5.0), 41.0 - streak_rank)
			var streak_end := streak_start + Vector2(streak_side * (20.0 + streak_rank * 7.0), -impact_pulse * (5.0 + streak_rank * 3.0))
			game.draw_line(streak_start, streak_end, Color(0.72, 0.78, 0.06, 0.72 * impact_pulse), 2.0 + impact_pulse * 1.5)
		for droplet_index in range(12):
			var angle := TAU * float(droplet_index) / 12.0
			var distance := 32.0 + impact_pulse * (22.0 + float(droplet_index % 3) * 7.0)
			var droplet_pos := center + Vector2(cos(angle) * distance, 37.0 + sin(angle) * distance * 0.28 - impact_pulse * float(5 + droplet_index % 4))
			game.draw_circle(droplet_pos, 2.0 + impact_pulse * 2.1, Color(0.72, 0.78, 0.06, 0.72 * impact_pulse))
	return true


static func _draw_parasitica_mouth_foreground(game: Node2D, texture: Texture2D, center: Vector2, max_size: Vector2) -> void:
	if texture == null:
		return
	var texture_size: Vector2 = texture.get_size()
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return
	var fit_scale: float = minf(max_size.x / texture_size.x, max_size.y / texture_size.y)
	var draw_size: Vector2 = texture_size * fit_scale
	var draw_top_left: Vector2 = center - draw_size * 0.5
	draw_top_left.y = center.y + max_size.y * 0.5 - draw_size.y
	# Repeat only the front/lower lip above Geovana. Including the upper teeth
	# would hide her completely instead of showing her inside the dark throat.
	var foreground_y: float = floorf(texture_size.y * 0.80)
	var source_rect := Rect2(0.0, foreground_y, texture_size.x, texture_size.y - foreground_y)
	var destination_rect := Rect2(
		draw_top_left + Vector2(0.0, foreground_y * fit_scale),
		Vector2(draw_size.x, source_rect.size.y * fit_scale)
	)
	game.draw_texture_rect_region(texture, destination_rect, source_rect)


static func _draw_henry_entry(game: Node2D, camera: Vector2) -> bool:
	return _draw_henry_entry_pose(game, camera, game.player_pos, game.henry_entry_timer)


static func _draw_henry_entry_pose(game: Node2D, camera: Vector2, position: Vector2, remaining: float) -> bool:
	var frames: Array = game.textures.get("henry_intro", [])
	if frames.size() < game.HENRY_ENTRY_FRAME_COUNT or remaining <= 0.0:
		return false
	var progress := clampf(1.0 - remaining / game.HENRY_ENTRY_DURATION, 0.0, 1.0)
	var frame_idx := clampi(int(floor(progress * float(game.HENRY_ENTRY_FRAME_COUNT))), 0, game.HENRY_ENTRY_FRAME_COUNT - 1)
	var tex: Texture2D = frames[frame_idx]
	if tex == null:
		return false
	var arrival_progress := smoothstep(0.0, 0.48, progress)
	var center: Vector2 = position - camera + Vector2(lerpf(-176.0, 0.0, arrival_progress), 0.0)
	var materialize_alpha := clampf(progress * 4.5 + 0.18, 0.18, 1.0)
	var shadow_alpha := lerpf(0.08, 0.36, arrival_progress)
	game.draw_set_transform(center + Vector2(0.0, 41.0), 0.0, Vector2(1.0 + arrival_progress * 0.28, 0.24 + arrival_progress * 0.08))
	game.draw_circle(Vector2.ZERO, 34.0, Color(0.0, 0.0, 0.0, shadow_alpha))
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if progress < 0.46:
		var fragment_count := 7 if game.gfx_low_resource else 15
		for index in range(fragment_count):
			var phase := float(index) * 2.417 + progress * 11.0
			var fragment_pos: Vector2 = center + Vector2(sin(phase) * (52.0 - arrival_progress * 18.0), -42.0 + fmod(float(index * 23), 86.0))
			var fragment_size := 2.0 + float(index % 3) * 1.5
			var fragment_alpha := clampf((0.52 - progress) * 1.8, 0.0, 0.72)
			var fragment_color := Color(0.02, 0.82 if index % 2 == 0 else 0.48, 1.0, fragment_alpha)
			game.draw_rect(Rect2(fragment_pos, Vector2(fragment_size, fragment_size)), fragment_color)
	game._draw_entity_by_height_rotated(tex, center, _henry_entry_draw_height(game, frame_idx), 0.0, Color(1.0, 1.0, 1.0, materialize_alpha))
	if progress >= 0.72 and progress <= 0.92:
		var glint := sin((progress - 0.72) / 0.2 * PI)
		game.draw_line(center + Vector2(-13.0, -29.0), center + Vector2(15.0, -24.0), Color(0.7, 0.96, 1.0, glint * 0.82), 1.6, true)
	return true


static func _henry_entry_draw_height(game: Node2D, frame_idx: int) -> float:
	var measured_height := float(game.HENRY_ENTRY_VISIBLE_HEIGHTS[clampi(frame_idx, 0, game.HENRY_ENTRY_VISIBLE_HEIGHTS.size() - 1)])
	return game.HENRY_IDLE_DRAW_HEIGHT * game.HENRY_IDLE_VISIBLE_HEIGHT / maxf(1.0, measured_height)


static func _draw_dynamic_shadow(game: Node2D, texture: Texture2D, center: Vector2, size: Vector2, flip_h: = false, alpha: = 0.42) -> void :
	if not game._shadows_enabled() or texture == null or alpha <= 0.0:
		return
	var foot = center + Vector2(0.0, size.y * 0.5)
	var light_sway = sin(game.time_alive * 0.72) * 2.0
	var cast_rotation = deg_to_rad(9.0) + sin(game.time_alive * 0.45) * 0.018
	var horizontal = -1.0 if flip_h else 1.0
	var rect = Rect2(Vector2( - size.x * 0.5, - size.y), size)
	# Mancha de contato macia: ancora a entidade no chao sem borda dura.
	var contact := Vector2(size.x * 0.72, maxf(10.0, size.x * 0.28))
	game.draw_texture_rect(RTWorldLighting.light_texture(), Rect2(foot + Vector2(light_sway * 0.4, 1.0) - contact * 0.5, contact), false, Color(0.0, 0.0, 0.0, alpha * 0.72))
	# Silhueta projetada em um unico passe mais leve (a mancha ja da o peso).
	game.draw_set_transform(foot + Vector2(7.0 + light_sway, 3.0), cast_rotation, Vector2(horizontal, -0.26))
	game.draw_texture_rect(texture, rect, false, Color(0.0, 0.0, 0.0, alpha * 0.6))
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
static func _draw_dynamic_shadow_fit(game: Node2D, texture: Texture2D, center: Vector2, max_size: Vector2, flip_h: = false, align_bottom: = false, alpha: = 0.42) -> void :
	if not game._shadows_enabled() or texture == null:
		return
	var texture_size = texture.get_size()
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return
	var fit_scale = min(max_size.x / texture_size.x, max_size.y / texture_size.y)
	var draw_size = texture_size * fit_scale
	var visual_center = center
	if align_bottom:
		var top = center.y + max_size.y * 0.5 - draw_size.y
		visual_center.y = top + draw_size.y * 0.5
	game._draw_dynamic_shadow(texture, visual_center, draw_size, flip_h, alpha)


static func _draw_entity_fit(game: Node2D, texture: Texture2D, center: Vector2, max_size: Vector2, modulate: = Color.WHITE, align_bottom: = false) -> void :
	if texture == null:
		game.draw_circle(center, min(max_size.x, max_size.y) * 0.34, Color(1.0, 0.2, 0.4))
		return
	var tex_size = texture.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		game._draw_entity(texture, center, max_size, modulate)
		return
	var scale = min(max_size.x / tex_size.x, max_size.y / tex_size.y)
	var draw_size = tex_size * scale
	var pos = center - draw_size * 0.5
	if align_bottom:
		pos.y = center.y + max_size.y * 0.5 - draw_size.y
	game.draw_texture_rect(texture, Rect2(pos, draw_size), false, modulate)


static func _draw_entity_fit_flipped(game: Node2D, texture: Texture2D, center: Vector2, max_size: Vector2, flip_h: = false, modulate: = Color.WHITE, align_bottom: = false) -> void :
	if texture == null:
		game.draw_circle(center, min(max_size.x, max_size.y) * 0.34, Color(1.0, 0.2, 0.4))
		return
	var tex_size = texture.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return
	var scale = min(max_size.x / tex_size.x, max_size.y / tex_size.y)
	var draw_size = tex_size * scale
	var local_pos = - draw_size * 0.5
	if align_bottom:
		local_pos.y = max_size.y * 0.5 - draw_size.y
	game.draw_set_transform(center, 0.0, Vector2(-1.0, 1.0) if flip_h else Vector2.ONE)
	game.draw_texture_rect(texture, Rect2(local_pos, draw_size), false, modulate)
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _draw_entity_by_height_rotated(game: Node2D, texture: Texture2D, center: Vector2, target_height: float, rotation: float, modulate: = Color.WHITE, flip_h: = false) -> void :
	if texture == null:
		return
	var tex_size = texture.get_size()
	if tex_size.y <= 0.0:
		return
	var scale = target_height / tex_size.y
	var draw_size = tex_size * scale
	game.draw_set_transform(center, rotation, Vector2(-1.0, 1.0) if flip_h else Vector2.ONE)
	var pos = Vector2( - draw_size.x * 0.5, game.PLAYER_DRAW_BOX_SIZE.y * 0.5 - draw_size.y)
	game.draw_texture_rect(texture, Rect2(pos, draw_size), false, modulate)
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Emboscadas so revelam a barra depois que o jogador entra na zona delas: a
## Sanguessuga Cronal fica sem barra enquanto cai ou dorme no chao.
static func _enemy_bar_concealed(game: Node2D, enemy: Dictionary, kind: String) -> bool:
	if kind != game.ENEMY_CHRONAL_LEECH:
		return false
	var state := String(enemy.get("leech_state", game.SANGUESSUGA_STATE_DORMANT))
	if state == game.SANGUESSUGA_STATE_FALLING or state == game.SANGUESSUGA_STATE_FALL_WARNING:
		return true
	if state != game.SANGUESSUGA_STATE_DORMANT:
		return false
	var zone: float = game.SANGUESSUGA_DETECTION_RADIUS
	return Vector2(enemy.get("pos", Vector2.ZERO)).distance_squared_to(game.player_pos) > zone * zone


static func _enemy_health_bar_visible(game: Node2D, enemy: Dictionary, health_ratio: float, is_attack_target: bool) -> bool:
	# Full-health bars repeat information already conveyed by the silhouette and
	# become one of the largest procedural draw batches in dense waves. Damage,
	# targeting and bar-dependent status effects reveal the bar immediately.
	return health_ratio < 0.999 \
		or is_attack_target \
		or game.execute_threshold > 0.0 \
		or bool(enemy.get("sanguinaria_hunt", false)) \
		or float(enemy.get("crepuscular_ocaso_mark", 0.0)) > 0.0 \
		or (game.manifestation_key == "lacerante" and game._lacerante_exec().can_be_executed(enemy))


# Outline from four filled rects: an unfilled draw_rect becomes a polyline
# (its own draw call), while filled rects merge with the rest of the bar pass.
static func _draw_rect_outline(game: Node2D, rect: Rect2, color: Color, width: float) -> void:
	var h := width * 0.5
	var p := rect.position
	var sz := rect.size
	game.draw_rect(Rect2(p.x - h, p.y - h, sz.x + width, width), color, true)
	game.draw_rect(Rect2(p.x - h, p.y + sz.y - h, sz.x + width, width), color, true)
	game.draw_rect(Rect2(p.x - h, p.y + h, width, sz.y - width), color, true)
	game.draw_rect(Rect2(p.x + sz.x - h, p.y + h, width, sz.y - width), color, true)


static func _draw_enemy_health_bar(game: Node2D, enemy: Dictionary, pos: Vector2, width: float, ratio: float, shared_style: Dictionary = {}) -> void :
	var style: Dictionary = shared_style if not shared_style.is_empty() else game._enemy_health_bar_style(enemy)
	var health_ratio: float = clamp(ratio, 0.0, 1.0)
	var height: float = float(style.get("height", 7.0))
	var fill = Color(style.get("fill", Color(0.3, 1.0, 0.42)))
	var back = Color(style.get("back", Color(0.04, 0.06, 0.06, 0.9)))
	var border = Color(style.get("border", Color(0.7, 1.0, 0.7)))
	var accent = Color(style.get("accent", fill.darkened(0.35)))
	if bool(enemy.get("sanguinaria_hunt", false)):
		fill = Color(1.0, 0.04, 0.08)
		back = Color(0.12, 0.0, 0.015, 0.94)
		border = Color(1.0, 0.18, 0.18)
		accent = Color(0.42, 0.0, 0.04)
	elif float(enemy.get("crepuscular_ocaso_mark", 0.0)) > 0.0:
		fill = fill.lerp(Color(0.18, 0.01, 0.035), 0.42)
		border = border.lerp(Color(0.02, 0.0, 0.0), 0.55)
		accent = Color(0.0, 0.0, 0.0, 0.82)
	var shape = String(style.get("shape", "common"))
	var outer = Rect2(pos + Vector2(-2.0, -2.0), Vector2(width + 4.0, height + 4.0))
	var inner = Rect2(pos, Vector2(width, height))
	game.draw_rect(outer, Color(0.0, 0.0, 0.0, 0.62), true)
	game.draw_rect(inner, back, true)
	var exec_overlay: Dictionary = game._lacerante_exec().bar_overlay(enemy) if game.manifestation_key == "lacerante" else {}
	if not exec_overlay.is_empty() and bool(exec_overlay.get("executable", false)):
		fill = Color(0.86, 0.04, 0.12)
	if health_ratio > 0.0:
		game.draw_rect(Rect2(pos, Vector2(width * health_ratio, height)), fill, true)
	if not exec_overlay.is_empty():
		RTLaceranteExecutionVfx.draw_bar_overlay(game, pos, width, height, health_ratio, exec_overlay)
	_draw_rect_outline(game, inner, border, 1.2)
	match shape:
		"swift":
			game.draw_line(pos + Vector2(width * 0.18, -2.0), pos + Vector2(width * 0.06, height + 3.0), accent, 1.4, true)
			game.draw_line(pos + Vector2(width * 0.88, -2.0), pos + Vector2(width * 0.76, height + 3.0), accent, 1.4, true)
		"projector":
			game.draw_circle(pos + Vector2(width + 4.0, height * 0.5), 3.0, border)
			game.draw_line(pos + Vector2(width * 0.72, height * 0.5), pos + Vector2(width + 3.0, height * 0.5), accent, 1.2, true)
		"crystal":
			var crystal = PackedVector2Array([
				pos + Vector2(width + 2.0, height * 0.5), 
				pos + Vector2(width - 4.0, -4.0), 
				pos + Vector2(width - 10.0, height * 0.5), 
				pos + Vector2(width - 4.0, height + 4.0)
			])
			game.draw_polygon(crystal, PackedColorArray([Color(border.r, border.g, border.b, 0.54)]))
			game.draw_polyline(crystal, border, 1.1, true)
		"curater":
			game.draw_line(pos + Vector2(width + 3.0, 1.0), pos + Vector2(width + 3.0, height + 5.0), border, 1.4)
			game.draw_line(pos + Vector2(width - 1.0, height * 0.5), pos + Vector2(width + 7.0, height * 0.5), border, 1.4)
		"stone":
			for i in range(3):
				var x = pos.x + width * (0.25 + i * 0.22)
				game.draw_line(Vector2(x, pos.y - 1.0), Vector2(x - 5.0, pos.y + height + 2.0), accent, 1.0, true)
		"thief":
			game.draw_circle(pos + Vector2(width + 5.0, height * 0.5), 3.8, Color(1.0, 0.82, 0.25, 0.92))
			game.draw_circle(pos + Vector2(width + 5.0, height * 0.5), 1.5, Color(0.35, 0.18, 0.04, 0.92))
		"ice":
			var cap = PackedVector2Array([
				pos + Vector2(-1.0, -3.0), 
				pos + Vector2(width * 0.22, -5.0), 
				pos + Vector2(width * 0.38, -2.0), 
				pos + Vector2(width * 0.56, -5.0), 
				pos + Vector2(width * 0.78, -2.0), 
				pos + Vector2(width + 1.0, -4.0)
			])
			game.draw_polyline(cap, Color(border.r, border.g, border.b, 0.72), 1.2, true)
		"shield":
			game.draw_arc(pos + Vector2(width + 3.0, height * 0.5), 5.0, - PI * 0.45, PI * 0.45, 8, border, 1.6, true)
		"nexus":
			var core = pos + Vector2(width + 4.0, height * 0.5)
			game.draw_circle(core, 5.0, Color(accent.r, accent.g, accent.b, 0.72))
			game.draw_arc(core, 8.0, game.time_alive * 2.0, game.time_alive * 2.0 + PI * 1.45, 14, border, 1.5, true)


static func _draw_multiplayer_menu(game: Node2D, viewport: Vector2) -> void :
	game._draw_holo_background(viewport, null, Color(1.0, 0.44, 0.88))
	game._draw_glitch_title("MULTIPLAYER ONLINE", Vector2(viewport.x * 0.5, 64), 34, Color(1.0, 0.44, 0.88))

	var panel = Rect2(viewport.x * 0.5 - 180, viewport.y * 0.5 - 120, 360, 240)
	if game.multiplayer_notice != "":
		var notice_rect = Rect2(panel.position.x, panel.position.y - 50.0, panel.size.x, 38.0)
		game._draw_holo_panel(notice_rect, Color(1.0, 0.24, 0.34), false, 0.78)
		game._draw_centered(game.multiplayer_notice, notice_rect.get_center() + Vector2(0, 5), 13, Color(1.0, 0.88, 0.9))
	game._draw_holo_panel(panel, Color(1.0, 0.44, 0.88), true, 0.6)

	game.buttons["mp_host"] = Rect2(panel.position.x + 20, panel.position.y + 40, panel.size.x - 40, 50)
	game.buttons["mp_client"] = Rect2(panel.position.x + 20, panel.position.y + 110, panel.size.x - 40, 50)
	game.buttons["mp_back"] = Rect2(panel.position.x + 20, panel.position.y + 180, panel.size.x - 40, 40)

	game._draw_big_button(game.buttons["mp_host"], "CRIAR SALA ONLINE", Color(0.1, 0.05, 0.1, 0.9), Color(1.0, 1.0, 1.0) if (game.is_gamepad_active and game.multiplayer_menu_selected == 0) else Color(1.0, 0.44, 0.88))
	game._draw_big_button(game.buttons["mp_client"], "ENTRAR ONLINE", Color(0.05, 0.1, 0.1, 0.9), Color(1.0, 1.0, 1.0) if (game.is_gamepad_active and game.multiplayer_menu_selected == 1) else Color(0.0, 1.0, 0.82))
	game._draw_big_button(game.buttons["mp_back"], "VOLTAR", Color(0.1, 0.05, 0.05, 0.9), Color(1.0, 1.0, 1.0) if (game.is_gamepad_active and game.multiplayer_menu_selected == 2) else Color(1.0, 0.2, 0.2))


static func _draw_phantom_player(game: Node2D, camera: Vector2) -> void :
	if not game.is_multiplayer:
		return
	if game.net_players_by_peer.is_empty():
		if not game.net_player_dead and game.net_player_has_snapshot:
			game._draw_remote_player_state(camera, game.net_player_peer_id, {
				"render_pos": game.net_player_render_pos, "dead": game.net_player_dead, "has_snapshot": game.net_player_has_snapshot, 
				"anim_state": game.net_player_anim_state, "frame_idx": game.net_player_frame_idx, "flip_h": game.net_player_flip_h, 
				"move": game.net_player_move, "name": game.net_player_name, "stealthed": false, 
				"manifestation": game.net_player_manifestation,
				"hp": game.net_player_hp, "hp_max": game.net_player_hp_max
			})
		return
	var peer_ids = game.net_players_by_peer.keys()
	peer_ids.sort()
	for peer_key in peer_ids:
		game._draw_remote_player_state(camera, int(peer_key), game.net_players_by_peer[peer_key])


static func _draw_remote_player_state(game: Node2D, camera: Vector2, peer_id: int, state: Dictionary) -> void :
	if game.henry_incendiary_ability_controller.entrance_active and game.henry_incendiary_ability_controller.entrance_peers.has(peer_id):
		return
	if not game._remote_player_state_targetable(state):
		return
	var p = Vector2(state.get("render_pos", state.get("pos", Vector2.ZERO))) - camera
	var anim_state = int(state.get("anim_state", game.NET_ANIM_IDLE))
	var frame_idx = int(state.get("frame_idx", 0))
	var flip_h = bool(state.get("flip_h", false))
	var remote_manifestation_key: String = String(state.get("manifestation_key", ""))
	var is_remote_henry: bool = int(state.get("manifestation", -1)) == game.HENRY_SELECTION_INDEX or remote_manifestation_key in ["incendiario", "barometrico", "colosso"]
	var remote_colossus_giant: bool = remote_manifestation_key == "colosso" and (int(state.get("visual_flags", 0)) & 4) != 0
	var remote_leap_height: float = 0.0
	if remote_colossus_giant:
		var leap_visual: Dictionary = _remote_colossus_leap_visual(game, peer_id)
		if not leap_visual.is_empty():
			var leap_progress: float = clampf(1.0 - float(leap_visual.get("life", 0.0)) / maxf(0.01, float(leap_visual.get("max", 0.92))), 0.0, 1.0)
			var leap_origin: Vector2 = Vector2(leap_visual.get("origin", state.get("pos", Vector2.ZERO)))
			var leap_target: Vector2 = Vector2(leap_visual.get("target", leap_origin))
			remote_leap_height = sin(leap_progress * PI) * 142.0
			p = leap_origin.lerp(leap_target, smoothstep(0.0, 1.0, leap_progress)) - camera + Vector2(0.0, -remote_leap_height)
	var is_frozen_henry: bool = anim_state == game.NET_ANIM_FROZEN and is_remote_henry
	var overhead: Vector2 = p + Vector2(0.0, -66.0 if remote_colossus_giant else (-18.0 if is_frozen_henry else 0.0))
	var size = game.PLAYER_DRAW_FROZEN_SIZE if anim_state == game.NET_ANIM_FROZEN else (game.PLAYER_DRAW_DAMAGE_SIZE if anim_state == game.NET_ANIM_DAMAGE else game.PLAYER_DRAW_BOX_SIZE)
	var rect = Rect2(p - size * 0.5, size)
	var accent = Color(1.0, 0.44, 0.88) if peer_id % 2 == 0 else Color(0.0, 1.0, 0.82)
	var is_leader: bool = game.is_multiplayer and peer_id == game.run_leader_peer_id
	if is_leader:
		accent = Color(1.0, 0.86, 0.18)
	game._draw_centered(String(state.get("name", "Player %d" % peer_id)), overhead + Vector2(0, -58), 12, accent)
	game._draw_ally_health_bar(overhead + Vector2(0, -44), 62.0, game._remote_player_health_ratio(state), accent)
	if is_leader:
		game._draw_leader_crown(overhead + Vector2(0, -62), 0.72, accent)
	game._draw_centered("%d/%d" % [int(state.get("hp", 0)), int(max(1.0, float(state.get("hp_max", 1.0))))], overhead + Vector2(0, -34), 9, Color(0.86, 1.0, 0.92, 0.96))
	var tex = game._net_player_texture_for_state(anim_state, frame_idx, int(state.get("manifestation", -1)), remote_manifestation_key, remote_colossus_giant, int(state.get("visual_flags", 0)))
	var remote_henry_draw_height: float = 0.0
	if is_frozen_henry and tex != null:
		flip_h = false
		size = tex.get_size() * (game.EntityVisualProfiles.HENRY_FROZEN_DRAW_HEIGHT / tex.get_height())
		rect = Rect2(p + game.EntityVisualProfiles.HENRY_FROZEN_DRAW_OFFSET + Vector2(-size.x * 0.5, game.PLAYER_DRAW_BOX_SIZE.y * 0.5 - size.y), size)
	elif is_remote_henry and tex != null:
		remote_henry_draw_height = game.HENRY_IDLE_DRAW_HEIGHT * (1.78 if remote_colossus_giant else 1.0)
		size = tex.get_size() * (remote_henry_draw_height / maxf(1.0, tex.get_height()))
		rect = Rect2(p + Vector2(-size.x * 0.5, game.PLAYER_DRAW_BOX_SIZE.y * 0.5 - size.y), size)
	var is_lacerante: bool = remote_manifestation_key == "lacerante" or game.LaceranteSprites.is_manifestation(game, int(state.get("manifestation", -1)))
	var prismatica_secondary := _remote_prismatica_secondary(game, peer_id) if remote_manifestation_key == "prismatica" else {}
	var is_prismatica_dancing := not prismatica_secondary.is_empty()
	if is_prismatica_dancing:
		var dance_texture: Texture2D = game._prismatica_ultimate_frame_texture(prismatica_secondary)
		if dance_texture != null:
			tex = dance_texture
			size = dance_texture.get_size() * (84.0 / maxf(1.0, dance_texture.get_height()))
			rect = Rect2(p - size * 0.5, size)
	if is_lacerante:
		flip_h = false
		if tex != null:
			var lacerante_height: float = float(game.LaceranteSprites.draw_height(game, tex))
			size = tex.get_size() * (lacerante_height / tex.get_height())
			rect = Rect2(p - size * 0.5, size)
	var directional_fire: bool = not is_remote_henry and anim_state == game.NET_ANIM_FIRE and frame_idx >= 2 and frame_idx < 14
	if directional_fire and tex != null:
		size = tex.get_size() * (game.PLAYER_FIRE_CANVAS_HEIGHT / tex.get_height())
		rect = Rect2(p + Vector2(-size.x * 0.5, game.PLAYER_DRAW_BOX_SIZE.y * 0.5 - size.y), size)
	if not is_remote_henry and not is_lacerante and RTGeovanaV2.is_v2(tex):
		size = tex.get_size() * (RTGeovanaV2.DRAW_HEIGHT / tex.get_height())
		rect = Rect2(p + RTGeovanaV2.FEET_OFFSET + Vector2(-size.x * 0.5, game.PLAYER_DRAW_BOX_SIZE.y * 0.5 - size.y), size)

	var rotation = 0.0
	# Input intent comes from the compact visual snapshot. Positional velocity is
	# only a fallback, because interpolation can briefly point opposite to a dash.
	var move = Vector2(state.get("input_move", state.get("move", Vector2.ZERO))).normalized()
	if is_frozen_henry:
		move = Vector2.ZERO
	if move.y < -0.2 and abs(move.x) > 0.2:
		rotation = deg_to_rad(15.0) if move.x > 0.0 else deg_to_rad(-15.0)

	if game._shadows_enabled() and tex != null:
		var s_rot = rotation + deg_to_rad(-10.0 if flip_h else 10.0)
		var s_scale = Vector2(-1.0 if flip_h else 1.0, -0.35)
		game.draw_set_transform(rect.get_center() + Vector2(0, 38.0 + remote_leap_height), s_rot, s_scale)
		var shadow_color = Color(0.0, 0.0, 0.0, 0.42)
		var draw_size = size
		var pos = Vector2( - draw_size.x * 0.5, game.PLAYER_DRAW_BOX_SIZE.y * 0.5 - draw_size.y)
		game.draw_texture_rect(tex, Rect2(pos, draw_size), false, shadow_color)
		game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var alpha = 0.34 if bool(state.get("stealthed", false)) else 0.86
	if is_frozen_henry:
		game._draw_entity_by_height_rotated(tex, p + game.EntityVisualProfiles.HENRY_FROZEN_DRAW_OFFSET, game.EntityVisualProfiles.HENRY_FROZEN_DRAW_HEIGHT, 0.0, Color(1.0, 1.0, 1.0, alpha))
	elif is_remote_henry:
		game._draw_entity_by_height_rotated(tex, p, remote_henry_draw_height, rotation, Color(accent.r, accent.g, accent.b, alpha), flip_h)
	elif is_lacerante:
		game._draw_entity_by_height_rotated(tex, p, size.y, rotation, Color(1.0, 1.0, 1.0, alpha))
	elif is_prismatica_dancing:
		game._draw_entity_by_height_rotated(tex, p, 84.0, rotation, Color(accent.r, accent.g, accent.b, alpha), flip_h)
	else:
		game._draw_entity_fit_flipped(tex, rect.get_center(), size, flip_h, Color(accent.r, accent.g, accent.b, alpha))
	if is_remote_henry:
		HenryQuimeraPresentation.draw_remote(game, state, tex, rect.get_center(), size, Color(accent.r, accent.g, accent.b, alpha), flip_h)


static func _remote_colossus_leap_visual(game: Node2D, peer_id: int) -> Dictionary:
	for index in range(game.net_ability_visuals.size() - 1, -1, -1):
		var value = game.net_ability_visuals[index]
		if not value is Dictionary:
			continue
		var visual: Dictionary = value
		if int(visual.get("source", 0)) == peer_id and int(visual.get("action", -1)) == game.NET_ABILITY_TELEPORT and String(visual.get("manifestation_key", "")) == "colosso" and float(visual.get("extra", 0.0)) >= 100.0 and float(visual.get("life", 0.0)) > 0.0:
			return visual
	return {}


static func _remote_prismatica_secondary(game: Node2D, peer_id: int) -> Dictionary:
	for index in range(game.net_ability_visuals.size() - 1, -1, -1):
		var visual_value = game.net_ability_visuals[index]
		if not visual_value is Dictionary:
			continue
		var visual: Dictionary = visual_value
		if int(visual.get("source", 0)) != peer_id:
			continue
		if int(visual.get("action", -1)) != game.NET_ABILITY_SECONDARY:
			continue
		if String(visual.get("manifestation_key", visual.get("kind", ""))) != "prismatica":
			continue
		if float(visual.get("life", 0.0)) <= 0.0:
			continue
		var canonical_state = visual.get("canonical_state", {})
		if not canonical_state is Dictionary:
			continue
		var secondary_value = Dictionary(canonical_state).get("secondary", {})
		if not secondary_value is Dictionary or Dictionary(secondary_value).is_empty():
			continue
		var secondary := Dictionary(secondary_value).duplicate(true)
		var event_elapsed := maxf(0.0, float(visual.get("max", 0.0)) - float(visual.get("life", 0.0)))
		var elapsed := maxf(0.0, event_elapsed - float(visual.get("canonical_base_elapsed", 0.0)))
		if secondary.has("life"):
			secondary["life"] = maxf(0.0, float(secondary.get("life", 0.0)) - elapsed)
		secondary["active_time"] = float(secondary.get("active_time", 0.0)) + elapsed
		return secondary
	return {}


static func _draw_leader_crown(game: Node2D, center: Vector2, scale: float, color: Color) -> void:
	var s: float = maxf(0.45, scale)
	var base = PackedVector2Array([
		center + Vector2(-14.0, 7.0) * s,
		center + Vector2(14.0, 7.0) * s,
		center + Vector2(12.0, -3.0) * s,
		center + Vector2(5.0, 3.0) * s,
		center + Vector2(0.0, -12.0) * s,
		center + Vector2(-5.0, 3.0) * s,
		center + Vector2(-12.0, -3.0) * s
	])
	game.draw_polygon(base, PackedColorArray([Color(color.r, color.g, color.b, color.a * 0.92)]))
	game.draw_polyline(PackedVector2Array([base[0], base[1], base[2], base[3], base[4], base[5], base[6], base[0]]), Color(1.0, 1.0, 0.78, color.a), 1.4 * s, true)
	game.draw_line(center + Vector2(-10.0, 9.0) * s, center + Vector2(10.0, 9.0) * s, Color(0.08, 0.05, 0.01, color.a * 0.72), 2.0 * s, true)


static func _draw_ally_health_bar(game: Node2D, center: Vector2, width: float, ratio: float, accent: Color) -> void :
	var height: float = 6.0
	var pos: Vector2 = center + Vector2( - width * 0.5, - height * 0.5)
	var health_ratio: float = clampf(ratio, 0.0, 1.0)
	var fill: Color = Color(1.0, 0.18, 0.2).lerp(Color(0.22, 1.0, 0.42), health_ratio)
	game.draw_rect(Rect2(pos + Vector2(-2.0, -2.0), Vector2(width + 4.0, height + 4.0)), Color(0.0, 0.0, 0.0, 0.64), true)
	game.draw_rect(Rect2(pos, Vector2(width, height)), Color(0.02, 0.06, 0.05, 0.86), true)
	if health_ratio > 0.0:
		game.draw_rect(Rect2(pos, Vector2(width * health_ratio, height)), fill, true)
	game.draw_rect(Rect2(pos, Vector2(width, height)), Color(accent.r, accent.g, accent.b, 0.82), false, 1.2)


static func _draw_multiplayer_preload(game: Node2D, viewport: Vector2) -> void :
	game._draw_holo_background(viewport, null, Color(0.2, 0.82, 1.0))
	game._draw_glitch_title("PREPARANDO ONLINE", Vector2(viewport.x * 0.5, 64), 34, Color(0.2, 0.82, 1.0))
	var panel = Rect2(viewport.x * 0.5 - 220, viewport.y * 0.5 - 112, 440, 224)
	game._draw_holo_panel(panel, Color(0.2, 0.82, 1.0), true, 0.66)
	var stage = game.online_preload_stage if game.online_preload_stage != "" else "AGUARDANDO..."
	game._draw_centered(stage, panel.position + Vector2(220, 52), 18, Color.WHITE)
	var bar = Rect2(panel.position.x + 38, panel.position.y + 88, panel.size.x - 76, 18)
	game.draw_rect(bar, Color(0.02, 0.08, 0.12, 0.88), true)
	game.draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(game.online_preload_progress, 0.0, 1.0), bar.size.y)), Color(0.2, 0.82, 1.0, 0.92), true)
	game.draw_rect(bar, Color(0.78, 1.0, 1.0, 0.76), false, 2.0)
	var local_text = "LOCAL PRONTO" if game.online_preload_local_ready else "CARREGANDO LOCAL"
	var remote_text = game.online_preload_remote_stage if game.online_preload_remote_stage != "" else "AGUARDANDO PARES"
	game._draw_centered(local_text, panel.position + Vector2(220, 132), 14, Color(0.0, 1.0, 0.82) if game.online_preload_local_ready else Color(1.0, 0.82, 0.24))
	game._draw_centered(remote_text, panel.position + Vector2(220, 162), 14, Color(0.0, 1.0, 0.82) if game.online_preload_remote_ready else Color(0.72, 0.9, 1.0))
	if game.online_preload_started_ms > 0:
		var elapsed = float(Time.get_ticks_msec() - game.online_preload_started_ms) / 1000.0
		game._draw_centered("%.1fs" % elapsed, panel.position + Vector2(220, 194), 12, Color(0.74, 0.92, 1.0, 0.86))
