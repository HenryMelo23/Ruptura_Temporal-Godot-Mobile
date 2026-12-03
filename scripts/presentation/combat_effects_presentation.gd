extends RefCounted

const Gravity = preload("res://scripts/presentation/gravitante_vfx_presentation.gd")
const Lightning = preload("res://scripts/presentation/lightning_presentation.gd")
const Miasma = preload("res://scripts/presentation/boss3_miasma_presentation.gd")
const CloneBurstFx = preload("res://scripts/presentation/boss3_clone_burst_presentation.gd")
const VigilFx = preload("res://scripts/presentation/umbra_candle_vigil_presentation.gd")
const BargainCapsule = preload("res://scripts/presentation/bargain_capsule_presentation.gd")
const BossReward = preload("res://scripts/presentation/boss_reward_presentation.gd")
const PrismaticaEvolution = preload("res://scripts/presentation/prismatica_evolution_presentation.gd")
const HenryFire = preload("res://scripts/presentation/henry_fire_presentation.gd")
const HenryBarometric = preload("res://scripts/presentation/henry_barometric_presentation.gd")
const HenryColossus = preload("res://scripts/presentation/henry_colossus_presentation.gd")
const ReactiveSurvivalCards = preload("res://scripts/presentation/reactive_survival_card_presentation.gd")
const MomentumItems = preload("res://scripts/presentation/momentum_items_presentation.gd")
const SkirmishItems = preload("res://scripts/presentation/skirmish_items_presentation.gd")
const CardPowerFeedback = preload("res://scripts/presentation/card_power_feedback_presentation.gd")
const Devorador = preload("res://scripts/presentation/devorador_destinos_presentation.gd")
const LaceranteVfx = preload("res://scripts/presentation/lacerante_vfx_presentation.gd")
const MerchantRiftPresentation = preload("res://scripts/presentation/merchant_rift_presentation.gd")
const MistGuidePresentation = preload("res://scripts/presentation/mist_guide_presentation.gd")
const ChronoFx = preload("res://scripts/presentation/chrono_corruption_presentation.gd")
const BossInterferenceFx = preload("res://scripts/presentation/boss_interference_presentation.gd")
const ADVANCED_WORLD_CHANNELS: Array[String] = []

# Draws through the main CanvasItem; state stays on the host during migration.


static func is_world_point_visible(world_pos: Vector2, camera: Vector2, viewport: Vector2, margin: float = 64.0) -> bool:
	return Rect2(-Vector2.ONE * margin, viewport + Vector2.ONE * margin * 2.0).has_point(world_pos - camera)


static func advanced_world_channels(manifestation_key: String, multiplayer: bool) -> PackedStringArray:
	if multiplayer:
		return PackedStringArray(ADVANCED_WORLD_CHANNELS)
	if ADVANCED_WORLD_CHANNELS.has(manifestation_key):
		return PackedStringArray([manifestation_key])
	return PackedStringArray()


static func _draw_eletrica_static_indicator(game: Node2D, ci: CanvasItem, pos: Vector2, stacks: int, timer: float, uid: int) -> void :
	if stacks <= 0 or timer <= 0.0:
		return
	var t = float(Time.get_ticks_msec()) * 0.001
	var timer_ratio = clampf(timer / 3.0, 0.0, 1.0)
	var draw_pos = pos + Vector2(0, -42)

	var base_col: Color = Color(0.2, 0.85, 1.0)
	if stacks == 2:
		base_col = Color(1.0, 0.9, 0.2)
	elif stacks >= 3:
		base_col = Color(1.0, 0.35, 0.15).lerp(Color.WHITE, sin(t * 30.0) * 0.5 + 0.5)

	base_col.a = clampf(timer_ratio * 1.2, 0.2, 1.0)

	var bar_w = 24.0
	var bar_h = 5.0
	var bar_rect = Rect2(draw_pos - Vector2(bar_w * 0.5, bar_h * 0.5), Vector2(bar_w, bar_h))

	ci.draw_rect(bar_rect.grow(1.0), Color(0.05, 0.06, 0.09, base_col.a * 0.85), true)

	var slot_w = (bar_w - 4.0) / 3.0
	for i in range(3):
		var slot_x = bar_rect.position.x + 1.0 + i * (slot_w + 1.0)
		var slot_r = Rect2(slot_x, bar_rect.position.y + 1.0, slot_w, bar_h - 2.0)
		if i < stacks:
			ci.draw_rect(slot_r, base_col, true)
			var spark_y = slot_r.position.y - 3.0 + sin(t * 18.0 + uid + i) * 1.5
			ci.draw_circle(Vector2(slot_r.get_center().x, spark_y), 1.5, Color.WHITE)
		else:
			ci.draw_rect(slot_r, Color(0.18, 0.22, 0.28, base_col.a * 0.5), true)

	var arc_rad = 16.0 + sin(t * 8.0 + uid) * 2.0
	var start_ang = t * (4.0 + stacks * 2.0) + uid
	var end_ang = start_ang + PI * (0.4 + stacks * 0.25)
	ci.draw_arc(draw_pos, arc_rad, start_ang, end_ang, 16, base_col, 2.0, true)


static func _draw_manifest_preview_ultimate(game: Node2D, rect: Rect2, key: String, t: float, accent: Color) -> void :
	var c = rect.get_center()
	var p = c + Vector2( - rect.size.x * 0.18, rect.size.y * 0.12)
	var pulse = 0.5 + 0.5 * sin(t * TAU)
	game._draw_preview_geovana(p, rect.size.y * 0.14, accent)
	for i in range(3):
		game._draw_preview_enemy(c + Vector2.from_angle(i * TAU / 3.0 + 0.35) * rect.size.y * 0.3, rect.size.y * 0.09, accent)
	match key:
		"eletrica":
			for i in range(8):
				var a = t * TAU + i * TAU / 8.0
				var endpoint = p + Vector2.from_angle(a) * (44.0 + pulse * 12.0)
				game._draw_preview_bolt(p, endpoint, accent, t + i, 1.5)
			game.draw_arc(p, 70.0, 0.0, TAU, 96, Color(0.5, 0.95, 1.0, 0.24), 2.0)
		"lacerante":
			for i in range(12):
				var a = t * TAU * 0.9 + i * TAU / 12.0
				game._draw_preview_slash(c + Vector2.from_angle(a) * (20.0 + i % 3 * 13.0), a, 58.0, Color(1.0, 0.06, 0.14, 0.6), 2.4)
			game.draw_circle(c, 76.0, Color(1.0, 0.02, 0.08, 0.08))
		"prismatica":
			for i in range(4):
				var a = t * TAU + i * PI * 0.5
				game.draw_line(c - Vector2.from_angle(a) * 78.0, c + Vector2.from_angle(a) * 78.0, Color.from_hsv(fposmod(t * 0.4 + i * 0.18, 1.0), 0.9, 1.0, 0.3), 8.0)
				game.draw_line(c - Vector2.from_angle(a) * 78.0, c + Vector2.from_angle(a) * 78.0, Color(1.0, 1.0, 1.0, 0.42), 2.0)
			game._draw_preview_diamond(c, 34.0 + pulse * 5.0, accent)
		"parasitica":
			for i in range(12):
				var edge = Vector2(rect.position.x + (rect.size.x if i % 2 == 0 else 0.0), rect.position.y + rect.size.y * float(i) / 12.0)
				var target = c + Vector2.from_angle(i) * 24.0
				game._draw_preview_worm_path(edge, target, t + i * 0.1, accent)
			game.draw_circle(c, 58.0, Color(0.22, 0.72, 0.12, 0.2))
		"gravitante":
			Gravity.singularity(game, c, minf(40.0, rect.size.y * 0.18), t * TAU, 0.8, Gravity.lod(game))
		_:
			for i in range(6):
				game.draw_arc(c, 34.0 + i * 13.0, t * TAU + i * 0.5, t * TAU + i * 0.5 + PI, 48, Color(accent.r, accent.g, accent.b, 0.38), 3.0)
			game.draw_line(c + Vector2(0, -68), c + Vector2(0, 68), Color(1.0, 0.78, 0.26, 0.46), 4.0)


static func _draw_preview_bolt(game: Node2D, start: Vector2, end: Vector2, color: Color, t: float, width: float) -> void :
	Lightning.bolt(game, start, end, 113, t, color, 0.9, width, -1, false)


static func _draw_preview_diamond(game: Node2D, center: Vector2, radius: float, color: Color) -> void :
	var points = PackedVector2Array([
		center + Vector2(0, - radius), 
		center + Vector2(radius * 0.72, 0), 
		center + Vector2(0, radius), 
		center + Vector2( - radius * 0.72, 0)
	])
	game.draw_colored_polygon(points, Color(color.r, color.g, color.b, 0.24))
	game.draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]), Color(1.0, 1.0, 1.0, 0.76), 2.0, true)


static func _draw_event_alert_world(game: Node2D, camera: Vector2, viewport: Vector2) -> void:
	if game.event_alert_timer <= 0.0:
		return
	var progress: float = clampf(1.0 - game.event_alert_timer / 4.0, 0.0, 1.0)
	var fade: float = sin(progress * PI)
	var center_world: Vector2 = game.player_pos.lerp(game.WORLD_SIZE * 0.5, 0.18)
	var center: Vector2 = center_world - camera
	var accent: Color = game.event_alert_color
	var t: float = game.time_alive * 2.8 + float(game.event_alert_seed % 97) * 0.013
	var max_radius: float = maxf(viewport.x, viewport.y) * 0.72
	game.draw_rect(Rect2(Vector2.ZERO, viewport), Color(accent.r, accent.g, accent.b, 0.035 * fade), true)
	for ring in range(4):
		var ring_p: float = fposmod(progress + float(ring) * 0.18, 1.0)
		var radius: float = lerpf(70.0, max_radius, ring_p)
		var alpha: float = (1.0 - ring_p) * 0.32 * fade
		game.draw_arc(center, radius, t + float(ring), t + float(ring) + TAU * 0.78, 96, Color(accent.r, accent.g, accent.b, alpha), 3.0, true)
		game.draw_arc(center, radius * 0.72, -t * 0.9 - float(ring), -t * 0.9 - float(ring) + TAU * 0.38, 64, Color(1.0, 0.94, 1.0, alpha * 0.45), 1.6, true)
	var cracks: int = 11 if not game._memory_saver_active() else 6
	for i in range(cracks):
		var base_angle: float = float(i) * TAU / float(cracks) + sin(t + float(i)) * 0.18
		var a: Vector2 = center + Vector2.from_angle(base_angle) * (70.0 + sin(t * 1.7 + i) * 16.0)
		var b: Vector2 = center + Vector2.from_angle(base_angle + sin(t + i) * 0.08) * (max_radius * (0.42 + 0.18 * sin(float(i) * 1.3)))
		game.draw_line(a, b, Color(accent.r, accent.g, accent.b, 0.16 * fade), 2.0, true)
		if i % 3 == 0:
			var mid: Vector2 = a.lerp(b, 0.58)
			game.draw_line(mid, mid + Vector2.from_angle(base_angle + 0.72) * 34.0, Color(1.0, 0.82, 1.0, 0.12 * fade), 1.2, true)


static func _draw_game(game: Node2D, viewport: Vector2) -> void :
	RTFrameProfiler.begin()
	var camera = game._camera(viewport)
	camera += game._screen_shake_offset()
	RTExecutionCamera.apply(game, viewport, camera)
	RTRewindCamera.apply(game, viewport, camera)
	RTDeathCamera.apply(game, viewport, camera)
	RTRationalVfx.apply(game, viewport, camera)
	Lightning.begin_frame(game, camera)
	# Oficina do Mercador: nada do mundo da fase e desenhado no chao dela.
	var phase_world: bool = not game._merchant_dimension().seals_phase_world()
	var map_texture = null if not phase_world else game._current_map_texture()
	if RTFrameProfiler.skipped("map"):
		map_texture = null
	if map_texture:
		if game.current_phase == 5 and game.phase5_transmute_active and not game.experimental_phase_controller.uses_definitive_world():
			RTMapPropPresentation.hide_for(game)
			game._draw_phase5_transmute_map_reveal(map_texture, game._desktop_stage_draw_rect(camera))
		else:
			if not is_instance_valid(game.phase_map_layer):
				game.phase_map_layer = game.PhaseMapPresentation.new()
				game.phase_map_layer.name = "PhaseMapLayer"
				game.phase_map_layer.show_behind_parent = true
				game.add_child(game.phase_map_layer)
			var surface: int = game.PhaseMapPresentation.surface_for(game)
			if game.experimental_phase_controller.uses_definitive_world():
				var terrain_chunks: Array[Dictionary] = game.experimental_phase_controller.terrain_chunks(camera, viewport)
				game.phase_map_layer.present_chunks(map_texture, terrain_chunks, camera, game.experimental_boss_altar_pos, game.experimental_phase_controller.altar_source_center(), surface, game.time_alive, game._runtime_visual_budget_active(), game._get_texture("map_phase_ex5") if game.experimental_phase_controller.terrain_phase() == 5 else null)
				RTUmbraTransmuteVfx.apply_ground(game)
				RTMapPropPresentation.present_for(game, map_texture, terrain_chunks, camera, game.experimental_boss_altar_pos, game._runtime_visual_budget_active())
			else:
				game.phase_map_layer.present(map_texture, game._desktop_stage_draw_rect(camera), surface, game.time_alive, game._runtime_visual_budget_active())
				RTMapPropPresentation.hide_for(game)
			game.PhaseMapPresentation.draw_ambient(game, camera, surface)
			game.ExperimentalPhasePresentation.draw_world(game, camera, viewport)
	else:
		RTMapPropPresentation.hide_for(game)
		game.draw_rect(Rect2( - camera, game.WORLD_SIZE), Color(0.05, 0.055, 0.08), true)
	RTMerchantDimensionPresentation.draw_world(game, camera)
	RTWorldLighting.collect_and_present(game, camera, viewport)
	RTFrameProfiler.mark("dm_map")
	game._draw_event_alert_world(camera, viewport)
	# Dentro da oficina a fenda de origem ficaria desenhada por cima do chao,
	# em coordenadas de um mundo que nao esta mais carregado.
	if phase_world:
		MerchantRiftPresentation.draw_world(game, camera, viewport)
		game._draw_boss6_necro_erosion(camera)
		game._draw_phase5_transmute_particles(camera)
		RTUmbraTransmuteVfx.draw_floor(game, camera)
	if game.vfx_director:
		game.vfx_director.draw_floor_effects(game, camera)

	if not game._active_prismatica_secondary().is_empty():
		var dr = Rect2( - camera, game.WORLD_SIZE)
		game.draw_rect(dr, Color(0.01, 0.0, 0.05, 0.85), true)
		var t = float(Time.get_ticks_msec()) * 0.001
		var p_pos = game.player_pos - camera
		if game.gfx_low_resource:
			var hue = fposmod(t * 0.32, 1.0)
			game.draw_circle(p_pos, 210.0 + sin(t * 2.4) * 18.0, Color.from_hsv(hue, 0.85, 1.0, 0.08))
			game.draw_arc(p_pos, 152.0, t * TAU, t * TAU + PI * 1.45, 96, Color.from_hsv(hue + 0.18, 0.9, 1.0, 0.28), 3.0)
			game.draw_arc(p_pos, 92.0, - t * TAU * 0.7, - t * TAU * 0.7 + PI * 1.2, 72, Color(1.0, 1.0, 1.0, 0.2), 2.0)
		else:


			var grid_size = 100.0
			var ox = fmod(camera.x, grid_size)
			var oy = fmod(camera.y, grid_size)
			for x in range(int(viewport.x / grid_size) + 2):
				for y in range(int(viewport.y / grid_size) + 2):
					if (x + y) % 2 == 0:
						var rect = Rect2(x * grid_size - ox, y * grid_size - oy, grid_size, grid_size)
						var hue = fmod(t * 0.4 + (x + y) * 0.05, 1.0)
						game.draw_rect(rect, Color.from_hsv(hue, 0.9, 1.0, 0.15), true)


			for i in range(4):
				var a = t * (1.2 + i * 0.3) + i * TAU / 4.0
				var center = Vector2(viewport.x / 2, viewport.y / 2) + Vector2(cos(a * 0.8), sin(a * 1.2)) * (300.0 + sin(t) * 50.0)
				var c = Color.from_hsv(fmod(t * 0.5 + i * 0.25, 1.0), 1.0, 1.0, 1.0)
				var base_r = 180.0 + sin(t * 3 + i) * 40.0

				for k in range(5):
					game.draw_circle(center, base_r * (1.0 - k * 0.15), Color(c.r, c.g, c.b, 0.04 + k * 0.02))

			for i in range(10):
				var r = 160.0 + sin(t * 2.5 + i) * 35.0 + i * 45.0
				var c = Color.from_hsv(fmod(t * 0.2 + i * 0.15, 1.0), 0.9, 1.0, 0.05)
				game.draw_circle(p_pos, r, c)

	RTFrameProfiler.mark("dm_floor_misc")
	if game.boss1_rain_active and game.weather_kind == "rain" and phase_world:
		game._draw_rain_puddles(camera)
	game.RangedAttackRange.draw_range_indicator(game, camera)
	RTLaceranteExecutionVfx.draw_reach_indicator(game, camera)
	RTFossilPustuleTetherPresentation.draw_pull(game, camera)
	LaceranteVfx.draw_ground_marks(game, camera)
	RTFrameProfiler.mark("dm_range_lacer")
	for prism in (game.prisms + game.net_prisms):
		game._draw_prismatica_prism(prism, camera)
	game._draw_teleport_effects(camera)
	game._draw_manifest_evolution_fields(camera)
	for link in (game.seed_links + game.net_seed_links):
		var enemy = game._enemy_by_uid(int(link.get("uid", -1)))
		if enemy:
			game.draw_arc(enemy["pos"] - camera, 34, 0, TAU, 32, Color(0.4, 1.0, 0.36, 0.66), 3)
	RTFrameProfiler.mark("dm_prism_tp_links")
	for slash in (game.slashes + game.net_slashes):
		_draw_slash_visual(game, slash, camera)
	for wave in game.shockwaves:
		_draw_shockwave_visual(game, wave, camera)
	RTFrameProfiler.mark("dm_slash_wave")
	game._draw_eletrica_kinetic_waves(camera)
	game._draw_eletrica_chains(camera)
	game._draw_manifestation_secondaries(camera)
	RTFrameProfiler.mark("dm_eletrica_secondaries")
	_draw_henry_ability_vfx(game, camera)
	game._draw_network_ability_visuals(camera)
	if game.vfx_director:
		game.vfx_director.draw_world_vfx(game, camera)
	RTFrameProfiler.mark("dm_henry_net_director")
	LaceranteVfx.draw_blood_spurts(game, camera)
	if phase_world:
		_draw_phase_world_ground(game, camera)
	else:
		RTBaileCrowdPresentation.hide(game)
	RTFrameProfiler.mark("dm_env")
	RTBossPactPresentation.draw_world(game, camera)
	RTFrameProfiler.mark("dm_boss_attacks")
	for orb in game.heal_orbs:
		if not is_world_point_visible(Vector2(orb.get("pos", Vector2.ZERO)), camera, viewport):
			continue
		if String(orb.get("kind", "heal")) == game.POINT_BOOST_PICKUP_KIND:
			_draw_point_boost_pickup(game, orb, camera)
			continue
		if String(orb.get("kind", "heal")) == game.PHASE_POINT_CRYSTAL_KIND:
			_draw_phase_point_crystal(game, orb, camera)
			continue
		if String(orb.get("kind", "heal")) == game.ENEMY_POINT_ORB_KIND:
			_draw_enemy_point_orb(game, orb, camera)
			continue
		var orb_pos: Vector2 = Vector2(orb.get("pos", Vector2.ZERO)) - camera
		if String(orb.get("kind", "heal")) == "voraz_hunger":
			var pulse: float = 0.5 + sin(game.time_alive * 8.0 + orb_pos.x) * 0.5
			game.draw_circle(orb_pos, 8.0 + pulse * 3.0, Color(0.68, 0.02, 0.03, 0.84))
			game.draw_arc(orb_pos, 13.0 + pulse * 3.0, - game.time_alive * 2.8, TAU - game.time_alive * 2.8, 20, Color(1.0, 0.34, 0.08, 0.56), 2.0)
		else:
			game.draw_circle(orb_pos, 15, Color(0.25, 1.0, 0.42, 0.78))
			game.draw_arc(orb_pos, 22, 0, TAU, 32, Color(0.65, 1.0, 0.75, 0.65), 2)
	RTFrameProfiler.mark("dm_orbs")
	if phase_world:
		game._draw_larapio_ultimate_portals(camera)
		RTLarapioPresentation.draw_world(game, camera)
		RTSuturerThreatPresentation.draw_world(game, camera)
		ChronoFx.draw_world(game, camera)
		BossInterferenceFx.draw_world(game, camera)
		game._draw_larapio_coin_drops(camera)
		game._draw_arauto_card_drops(camera)
		game._draw_arauto_evolution_fragment(camera)
	RTMerchantDimensionPresentation.draw_mission_world(game, camera)
	RTBossDnaFx.draw_ground(game, camera)
	game._draw_aura_world(camera)
	game._draw_remote_aura_world(camera)
	game._draw_devorador_world(camera)
	game._draw_common_card_world(camera)
	game._draw_rare_card_world(camera)
	if phase_world:
		game._draw_arauto(camera)
		RTArautoThreatPresentation.draw_world(game, camera)
		game._draw_crepuscular_arauto_cracks(camera)
	RTGravitanteMassVfx.draw_ground(game, camera)
	Gravity.orbitals(game, camera, true)
	RTFrameProfiler.mark("d_map_floor_world")
	if not RTFrameProfiler.skipped("enemies"):
		game._draw_enemies(camera)
		if game.current_phase == 3:
			RTPhase3RitualPresentation.draw_overlay(game, camera)
	RTFrameProfiler.mark("d_enemies")
	game._draw_projectiles(camera)
	RTSuturerThreatPresentation.draw_over(game, camera)
	RTFrameProfiler.mark("d_projectiles")
	if phase_world:
		game._draw_boss3_miasma_clones(camera)
	if phase_world:
		RTUmbraTransmuteVfx.draw_front(game, camera)
	if game.current_phase == 5 and phase_world:
		RTUmbraNecrosePresentation.draw_front(game, camera)
		VigilFx.draw_front(game, camera)
	if game.mode == RTUmbraIntro.MODE:
		RTUmbraIntroPresentation.draw_world(game, camera)
	if not game._merchant_dimension().active and game.current_phase == RTSertaoController.PHASE:
		RTSertaoPresentation.draw_bullets(game, camera)
	for gravity_secondary in game.manifestation_secondaries:
		if String(gravity_secondary.get("kind", "")) == "gravitante":
			Gravity.ultimate(game, gravity_secondary, camera)
	_draw_network_ability_visuals(game, camera, "foreground")
	if game.is_multiplayer or game.manifestation_key == "parasitica":
		game._draw_parasite_marks(camera)
		game._draw_parasite_foreground(camera)
		RTParasiticaPresentation.draw_world(game, camera)
	if not game.phase_fragment.is_empty() and phase_world:
		game._draw_phase_fragment(camera)
	RTDimensionRupturePresentation.draw_world(game, camera)
	game._draw_team_revival_world(camera)
	if not game.online_local_spectator:
		game._draw_companions(camera)
		if phase_world:
			game._draw_boss6_fossil_echo(camera)
		if not RTDeathCamera.active(game) and not RTLaceranteExecutionVfx.hides_player(game) and not RTUmbraIntroPresentation.hides_player(game) and not RTCriptaPresentation.hides_player(game):
			game._draw_player(camera)
			RTParasiticaPresentation.draw_symbiote(game, camera)
			_draw_frost_stacks(game, camera)
	RTLaceranteExecutionVfx.draw_world(game, camera)
	BossReward.draw(game, camera)
	game._draw_phantom_player(camera)
	# Boss pesado: sempre por cima dos jogadores (local e remotos).
	if phase_world:
		game._draw_boss_world(camera)
		game._draw_crepuscular_boss_cracks(camera)
	RTPropheticRewindPresentation.draw_world(game, camera)
	Devorador.draw_foreground(game, camera)
	Gravity.orbitals(game, camera, false)
	RTGravitanteMassVfx.draw_front(game, camera)
	Gravity.systems(game, camera)
	RTFrameProfiler.mark("d_boss_player_orbitals")
	if not RTFrameProfiler.skipped("effects"):
		game._draw_effects(camera)
	RTFrameProfiler.mark("d_effects")
	if game.boss1_rain_active and game.current_phase != 2 and phase_world:
		game._draw_weather_precipitation(camera)
	if game.boss1_rewind_sequence.is_empty() and (game.mode == "game" or game.mode == "shop_countdown" or game.mode == "boss_call" or game.mode == "pause_countdown"):
		game._draw_ground_target_preview(viewport, camera)
	if not game._boss3_miasma_qte_active() and phase_world:
		game._draw_boss3_miasma_overlay(viewport, camera)
	if phase_world and game.current_phase == 3:
		CloneBurstFx.draw(game, camera)
	if game._is_umbra_miasma_active() and phase_world:
		game._draw_umbra_miasma_overlay(viewport, camera)
	if phase_world:
		ChronoFx.draw_screen(game, viewport, camera)
		BossInterferenceFx.draw_screen(game, viewport, camera)
	if phase_world:
		game._draw_apolo_phase5_exhibition_world(camera)
	if not game._merchant_dimension().active and game.current_phase == RTSertaoController.PHASE:
		RTSertaoPresentation.draw_screen(game, viewport, camera)
	if not game._merchant_dimension().active and game.current_phase == RTCriptaController.PHASE:
		RTCriptaPresentation.draw_screen(game, viewport, camera)
	if not game._merchant_dimension().active and game.current_phase == RTBaileController.PHASE:
		RTBailePresentation.draw_screen(game, viewport, camera)
	Lightning.end_frame(game)
	HenryFire.draw_entrance(game, camera, viewport)
	RTWorldLighting.draw_screen(game, viewport, game.PhaseMapPresentation.surface_for(game))
	if phase_world:
		RTUmbraTransmuteVfx.draw_screen(game, viewport)
	if game.current_phase == 5 and phase_world:
		RTUmbraNecrosePresentation.draw_screen(game, viewport)
		VigilFx.draw_screen(game, viewport)
	RTPropheticRewindPresentation.draw_screen(game, viewport)
	RTMerchantDimensionPresentation.draw_overlay(game, viewport)
	if game.preview_capture_mode:
		return
	if game._dialogue().busy():
		# Fala em estilo RPG: a caixa e o retrato sao a tela inteira. HUD,
		# guia e controles reaparecem quando ela terminar de falar.
		return
	RTBossPactPresentation.draw_darkness(game, camera, viewport)
	MistGuidePresentation.draw_overlay(game, camera, viewport)
	var execution_focus: bool = RTExecutionCamera.active(game)
	if execution_focus:
		RTExecutionCamera.draw_overlay(game, viewport)
		return
	if RTRewindCamera.active(game):
		# Cinematica da Crono-Ruptura: sem HUD; relogio e tela em espaco de tela.
		RTRewindCamera.draw_overlay(game, viewport, camera)
		return
	if RTDeathCamera.active(game):
		# Na morte, o corpo e o mundo congelando sao a leitura principal. O HUD
		# reaparece somente depois, na evolucao dos espectros.
		return
	RTFrameProfiler.mark("d_overlays")
	RTLarapioPresentation.draw_indicator(game, camera, viewport)
	game.hud_feedback.overlay(game, viewport)
	if not RTFrameProfiler.skipped("hud"):
		game._draw_hud(viewport)
	RTSpectreVfx.draw_toasts(game, viewport)
	RTFrameProfiler.mark("d_hud")
	game._draw_apolo_phase5_exhibition_overlay(viewport)
	game._draw_boss1_rewind_overlay(viewport, camera)
	RTRewindCamera.draw_afterglow(game, viewport)
	if game.boss1_rewind_sequence.is_empty() and not game._spectator_controls_locked() and (game.mode == "game" or game.mode == "shop_countdown" or game.mode == "boss_call" or game.mode == "pause_countdown"):
		if game.teleport_dragging:
			game._draw_teleport_preview(viewport, camera)
		if not RTFrameProfiler.skipped("controls"):
			game._draw_touch_controls(viewport)
	game._draw_tutorial_overlay(viewport, camera)
	if game._boss3_miasma_qte_active():
		game._draw_boss3_miasma_overlay(viewport, camera)
	game._draw_revive_request(viewport)
	if game.secondary_drain_flash_timer > 0.0:
		game._draw_secondary_drain_border(viewport)
	RTFrameProfiler.mark("d_controls_tail")


static func _draw_companions(game: Node2D, camera: Vector2) -> void :
	if game.trembo_charges > 0:
		var trembo_texture = game._companion_frame("trembo_" + game.trembo_facing, game.trembo_anim_time, 7.0)
		var trembo_screen = game.trembo_pos - camera
		game._draw_dynamic_shadow_fit(trembo_texture, trembo_screen, Vector2(66, 92), false, true, 0.38)
		game._draw_entity_fit(trembo_texture, trembo_screen, Vector2(66, 92), Color.WHITE, true)
		var pulse = 0.5 + sin(game.trembo_anim_time * 4.0) * 0.12
		game.draw_arc(trembo_screen + Vector2(0, 34), 25.0, 0, TAU, 30, Color(0.32, 0.84, 1.0, pulse), 2.0)
	if game.petro_active:
		var petro_texture = game._petro_frame()
		var size = Vector2(58, 72) if game.petro_evolution == 1 else (Vector2(86, 104) if game.petro_evolution == 2 else Vector2(122, 138))
		var petro_screen = game.petro_pos - camera
		game._draw_dynamic_shadow_fit(petro_texture, petro_screen, size, false, true, 0.42)
		game._draw_entity_fit(petro_texture, petro_screen, size, Color.WHITE, true)
		game._draw_bar(petro_screen + Vector2(-28, - size.y * 0.55), 56, clamp(game.petro_hp / max(1.0, game.petro_hp_max), 0.0, 1.0), Color(0.18, 0.94, 1.0))
		game._draw_centered("PETRO %d" % game.petro_evolution, petro_screen + Vector2(0, - size.y * 0.55 - 8), 12, Color(0.78, 1.0, 1.0, 0.92))


static func _draw_devorador_world(game: Node2D, camera: Vector2) -> void :
	Devorador.draw_world(game, camera)


static func _draw_common_card_world(game: Node2D, camera: Vector2) -> void :
	var t: float = float(Time.get_ticks_msec()) * 0.001
	for effect in game.common_card_effects:
		var pos: Vector2 = Vector2(effect.get("pos", game.player_pos)) - camera
		var life: float = float(effect.get("life", 0.0))
		var max_life: float = max(0.01, float(effect.get("max", 1.0)))
		var ratio: float = clamp(life / max_life, 0.0, 1.0)
		var radius: float = float(effect.get("radius", 46.0)) * (1.0 - ratio * 0.18)
		var color: Color = Color(effect.get("color", Color(0.86, 0.94, 1.0)))
		if CardPowerFeedback.draw_effect(game, camera, effect, pos, ratio, radius, color, t):
			continue
		match String(effect.get("kind", "")):
			"choque":
				color = Color(0.92, 0.86, 1.0, 0.7 * ratio)
				game.draw_circle(pos, radius * 0.25, Color(1.0, 1.0, 1.0, 0.2 * ratio))
				game.draw_arc(pos, radius, t * 4.0, t * 4.0 + PI * 1.35, 54, color, 4.0)
				game.draw_arc(pos, radius * 0.62, - t * 4.6, - t * 4.6 + PI * 1.1, 44, Color(0.42, 1.0, 1.0, 0.5 * ratio), 3.0)
			"choque_seed":
				game.draw_arc(pos, radius, 0.0, TAU, 20, Color(0.7, 0.92, 1.0, 0.26 * ratio), 2.0)
			"ferrolho_ready":
				game.draw_arc(pos, radius, - t * 2.8, - t * 2.8 + PI * 1.55, 52, Color(0.18, 0.62, 1.0, 0.62 * ratio), 3.0)
				game.draw_arc(pos, radius * 0.68, t * 3.4, t * 3.4 + PI * 1.35, 40, Color(0.72, 0.9, 1.0, 0.5 * ratio), 2.0)
				game.draw_line(pos + Vector2(0, - radius * 0.58), pos + Vector2(0, radius * 0.48), Color(0.82, 0.94, 1.0, 0.68 * ratio), 3.0, true)
			"ferrolho":
				game.draw_circle(pos, radius * 0.72, Color(0.08, 0.2, 0.52, 0.12 * ratio))
				game.draw_arc(pos, radius, t * 1.8, TAU + t * 1.8, 64, Color(0.18, 0.62, 1.0, 0.72 * ratio), 4.5)
				game.draw_arc(pos, radius * 0.7, - t * 2.4, TAU - t * 2.4, 48, Color(0.76, 0.58, 1.0, 0.58 * ratio), 2.5)
				game.draw_line(pos + Vector2(0, - radius * 0.92), pos + Vector2(0, radius * 0.44), Color(0.9, 0.97, 1.0, 0.86 * ratio), 6.0, true)
				for i in range(4):
					var pin_angle: float = PI * 0.25 + float(i) * PI * 0.5
					var pin_outer: Vector2 = pos + Vector2.from_angle(pin_angle) * radius * 0.92
					game.draw_line(pin_outer, pos + Vector2.from_angle(pin_angle) * radius * 0.48, Color(0.26, 0.72, 1.0, 0.62 * ratio), 2.5, true)
			"limiar":
				game.draw_arc(pos, radius, 0.0, TAU * 0.7, 52, Color(color.r, color.g, color.b, 0.64 * ratio), 5.0)
				game.draw_arc(pos, radius * 0.58, PI, PI + TAU * 0.55, 38, Color(color.r, color.g, color.b, 0.4 * ratio), 3.0)
			"desvio_gain":
				game.draw_arc(game.player_pos - camera, 54.0, t * 2.2, t * 2.2 + PI * 1.25, 48, Color(0.74, 0.48, 1.0, 0.52 * ratio), 3.0)
			"desvio_hit":
				game.draw_arc(pos, radius, - t * 3.0, - t * 3.0 + PI * 1.5, 48, Color(0.74, 0.48, 1.0, 0.68 * ratio), 4.0)
			"ponto_cego":
				game.draw_arc(pos, radius, PI * 0.18, PI * 1.82, 44, Color(1.0, 0.86, 0.34, 0.62 * ratio), 3.0)
				game.draw_line(pos + Vector2(-18, - radius * 0.45), pos + Vector2(18, - radius * 0.45), Color(1.0, 0.86, 0.34, 0.72 * ratio), 3.0, true)
			"tregua":
				game.draw_circle(pos, radius * 0.46, Color(0.38, 1.0, 0.72, 0.1 * ratio))
				game.draw_arc(pos, radius, - t * 1.4, TAU - t * 1.4, 48, Color(0.38, 1.0, 0.72, 0.48 * ratio), 2.5)
				game.draw_arc(pos, radius * 0.68, t * 1.2, t * 1.2 + PI * 1.3, 36, Color(0.44, 0.92, 1.0, 0.38 * ratio), 2.0)
			"cinzas":
				game.draw_arc(pos, radius, t * 3.0, t * 3.0 + PI * 1.45, 40, Color(1.0, 0.58, 0.28, 0.58 * ratio), 3.0)
				game.draw_circle(pos, radius * 0.25, Color(0.4, 0.18, 0.08, 0.18 * ratio))
			"casulo":
				for i in range(5):
					var a = t * 1.8 + float(i) * TAU / 5.0
					var p = pos + Vector2.from_angle(a) * radius * 0.72
					game.draw_circle(p, 7.0, Color(0.54, 1.0, 0.86, 0.46 * ratio))
				game.draw_arc(pos, radius, - t * 2.0, TAU - t * 2.0, 54, Color(0.54, 1.0, 0.86, 0.52 * ratio), 3.0)
			"passagem":
				game.draw_circle(pos, radius * 0.38, Color(0.72, 0.9, 1.0, 0.13 * ratio))
				game.draw_arc(pos, radius, t * 2.6, t * 2.6 + PI * 1.6, 48, Color(0.72, 0.9, 1.0, 0.55 * ratio), 2.4)
			"ancora":
				game.draw_arc(pos, radius, 0.0, TAU, 60, Color(0.34, 1.0, 0.66, 0.42 * ratio), 2.6)
				game.draw_line(pos + Vector2(0, -18), pos + Vector2(0, 18), Color(0.34, 1.0, 0.66, 0.62 * ratio), 3.0, true)
				game.draw_line(pos + Vector2(-14, 8), pos + Vector2(14, 8), Color(0.34, 1.0, 0.66, 0.5 * ratio), 2.0, true)
			"rastro_spawn":
				game.draw_circle(pos, radius * 0.35, Color(0.12, 0.46, 1.0, 0.16 * ratio))
				game.draw_arc(pos, radius, t * 2.2, t * 2.2 + PI * 1.55, 44, Color(0.18, 0.68, 1.0, 0.68 * ratio), 2.8)
				game.draw_arc(pos, radius * 0.68, - t * 2.8, - t * 2.8 + PI * 1.35, 34, Color(0.72, 0.92, 1.0, 0.52 * ratio), 1.8)
			"rastro_return":
				game.draw_circle(pos, radius * 0.52, Color(0.08, 0.28, 0.74, 0.12 * ratio))
				for i in range(3):
					var return_radius: float = radius * (0.46 + float(i) * 0.24)
					game.draw_arc(pos, return_radius, - t * (2.0 + i), TAU - t * (2.0 + i), 52, Color(0.24 + i * 0.14, 0.66 + i * 0.1, 1.0, (0.72 - i * 0.14) * ratio), 3.2 - i * 0.5)
			"rebate", "rebate_fail":
				game.draw_arc(pos, radius, - t * 4.0, - t * 4.0 + PI * 1.7, 42, Color(0.18, 0.62, 1.0, 0.72 * ratio), 3.4)
				game.draw_arc(pos, radius * 0.66, t * 5.2, t * 5.2 + PI * 1.25, 34, Color(0.72, 0.94, 1.0, 0.58 * ratio), 2.2)
				for i in range(3):
					var rebound_angle: float = -0.75 + float(i) * 0.75
					var inner: Vector2 = pos + Vector2.from_angle(rebound_angle) * radius * 0.18
					var outer: Vector2 = pos + Vector2.from_angle(-rebound_angle) * radius * 0.62
					game.draw_line(inner, outer, Color(0.34, 0.82, 1.0, 0.52 * ratio), 2.0, true)
			"impulso":
				game.draw_circle(pos, radius * 0.24, Color(0.12, 0.48, 1.0, 0.16 * ratio))
				game.draw_arc(pos, radius, - PI * 0.45, PI * 1.45, 48, Color(0.18, 0.62, 1.0, 0.72 * ratio), 3.4)
				game.draw_arc(pos, radius * 0.67, PI * 0.35, PI * 1.65, 34, Color(0.72, 0.94, 1.0, 0.58 * ratio), 2.4)
				for side in [-1.0, 1.0]:
					game.draw_line(pos + Vector2(side * radius * 0.9, radius * 0.18), pos + Vector2(side * radius * 0.32, 0), Color(0.34, 0.82, 1.0, 0.56 * ratio), 3.0, true)
			"eco_charge":
				var charge_progress: float = clampf(float(effect.get("progress", 0.0)), 0.0, 1.0)
				game.draw_arc(pos, radius, - PI * 0.5, - PI * 0.5 + TAU * charge_progress, 36, Color(0.18, 0.62, 1.0, 0.78 * ratio), 3.0)
				game.draw_circle(pos, 4.0 + charge_progress * 4.0, Color(0.82, 0.94, 1.0, 0.48 * ratio))
			"eco":
				game.draw_circle(pos, radius * 0.2, Color(0.88, 0.96, 1.0, 0.34 * ratio))
				for i in range(4):
					var eco_ring: float = radius * (0.4 + float(i) * 0.2)
					game.draw_arc(pos, eco_ring, t * (1.0 + i * 0.55), TAU + t * (1.0 + i * 0.55), 52, Color(0.18 + i * 0.08, 0.58 + i * 0.07, 1.0, (0.64 - i * 0.1) * ratio), 3.2 - i * 0.42)
				for i in range(6):
					var shard_dir: Vector2 = Vector2.from_angle(float(i) * TAU / 6.0 + t * 0.35)
					game.draw_line(pos + shard_dir * radius * 0.28, pos + shard_dir * radius * 0.72, Color(0.72, 0.9, 1.0, 0.48 * ratio), 2.0, true)
			"zona":
				game.draw_circle(pos, radius, Color(0.08, 0.36, 0.86, 0.065 * ratio))
				game.draw_arc(pos, radius, 0.0, TAU, 72, Color(0.18, 0.66, 1.0, 0.68 * ratio), 4.0)
				game.draw_arc(pos, radius * 0.72, - t * 1.8, PI * 1.4 - t * 1.8, 54, Color(0.78, 0.92, 1.0, 0.4 * ratio), 2.2)
				for i in range(8):
					var wave_dir: Vector2 = Vector2.from_angle(float(i) * TAU / 8.0)
					game.draw_line(pos + wave_dir * radius * 0.76, pos + wave_dir * radius * (0.94 + 0.12 * ratio), Color(0.3, 0.76, 1.0, 0.5 * ratio), 2.2, true)
			"folego":
				var dir = game.last_facing.normalized()
				if dir.length() <= 0.05:
					dir = Vector2.RIGHT
				game.draw_line(pos - dir * radius * 0.65, pos + dir * radius * 0.7, Color(1.0, 0.56, 0.22, 0.54 * ratio), 4.0, true)
				game.draw_arc(pos, radius, dir.angle() - 0.65, dir.angle() + 0.65, 28, Color(1.0, 0.86, 0.34, 0.58 * ratio), 2.0)
			"margem", "margem_reduce", "margem_clear":
				var clear_scale: float = 1.25 if String(effect.get("kind", "")) == "margem_clear" else 1.0
				game.draw_circle(pos, radius * 0.48 * clear_scale, Color(0.08, 0.34, 0.88, 0.1 * ratio))
				game.draw_arc(pos, radius * clear_scale, - t * 2.0, PI * 0.78 - t * 2.0, 30, Color(0.18, 0.62, 1.0, 0.72 * ratio), 3.2)
				game.draw_arc(pos, radius * clear_scale, PI * 0.92 - t * 2.0, TAU - t * 2.0, 36, Color(0.72, 0.94, 1.0, 0.58 * ratio), 2.4)
				for i in range(4):
					var margin_angle: float = float(i) * TAU / 4.0 + t * 0.45
					game.draw_line(pos + Vector2.from_angle(margin_angle) * radius * 0.34, pos + Vector2.from_angle(margin_angle) * radius * 0.62 * clear_scale, Color(0.38, 0.82, 1.0, 0.46 * ratio), 2.0, true)
			"ressonancia", "ressonancia_ready":
				for i in range(4):
					var a = t * 1.4 + float(i) * TAU / 4.0
					var sigil_pos: Vector2 = pos + Vector2.from_angle(a) * radius * 0.65
					game.draw_circle(sigil_pos, 5.4, Color(0.72, 0.94, 1.0, 0.78 * ratio))
					game.draw_line(pos + Vector2.from_angle(a) * radius * 0.18, sigil_pos, Color(0.18, 0.62, 1.0, 0.34 * ratio), 1.8, true)
				game.draw_arc(pos, radius, t, TAU + t, 64, Color(0.18, 0.62, 1.0, 0.52 * ratio), 2.6)
				game.draw_arc(pos, radius * 0.42, - t * 1.8, TAU - t * 1.8, 40, Color(0.62, 0.88, 1.0, 0.46 * ratio), 2.0)
			"intervalo":
				game.draw_arc(pos, radius, - t * 3.0, - t * 3.0 + PI * 1.65, 54, Color(0.58, 0.84, 1.0, 0.62 * ratio), 3.0)
				game.draw_arc(pos, radius * 0.62, t * 4.2, t * 4.2 + PI * 1.15, 36, Color(0.86, 0.96, 1.0, 0.46 * ratio), 2.0)
				game.draw_line(pos + Vector2(-18, 0), pos + Vector2(18, 0), Color(0.58, 0.84, 1.0, 0.58 * ratio), 2.0, true)
			"nucleo":
				game.draw_circle(pos, radius * 0.42, Color(0.36, 1.0, 0.58, 0.12 * ratio))
				game.draw_arc(pos, radius, t * 1.7, t * 1.7 + PI * 1.72, 58, Color(0.36, 1.0, 0.58, 0.54 * ratio), 2.6)
				game.draw_arc(pos, radius * 0.7, - t * 1.2, - t * 1.2 + PI * 1.2, 42, Color(0.66, 1.0, 0.9, 0.42 * ratio), 1.8)
			"limiar_ruina":
				game.draw_arc(pos, radius, PI * 0.08, PI * 1.92, 50, Color(1.0, 0.32, 0.22, 0.64 * ratio), 3.4)
				game.draw_line(pos + Vector2( - radius * 0.42, - radius * 0.28), pos + Vector2(radius * 0.42, radius * 0.28), Color(1.0, 0.72, 0.26, 0.58 * ratio), 2.2, true)
				game.draw_circle(pos, radius * 0.18, Color(1.0, 0.18, 0.12, 0.16 * ratio))
			"estase", "estase_ally":
				game.draw_circle(pos, radius * 0.48, Color(0.52, 1.0, 0.86, 0.1 * ratio))
				game.draw_arc(pos, radius, 0.0, TAU, 70, Color(0.52, 1.0, 0.86, 0.44 * ratio), 2.0)
				game.draw_arc(pos, radius * 0.78, PI * 0.15, PI * 0.85, 34, Color(0.86, 1.0, 0.96, 0.48 * ratio), 2.0)
			"manto_impulso", "manto_absorb":
				game.draw_circle(pos, radius * 0.52, Color(0.08, 0.52, 0.82, 0.12 * ratio))
				game.draw_arc(pos, radius, - t * 3.2, - t * 3.2 + PI * 1.58, 56, Color(0.3, 0.88, 1.0, 0.72 * ratio), 4.0)
				game.draw_arc(pos, radius * 0.72, t * 4.0, t * 4.0 + PI * 1.22, 42, Color(0.8, 0.96, 1.0, 0.52 * ratio), 2.2)
			"recusa_dano":
				game.draw_circle(pos, radius * 0.42, Color(0.36, 0.54, 1.0, 0.13 * ratio))
				for side in [-1.0, 1.0]:
					game.draw_arc(pos + Vector2(side * radius * 0.14, 0), radius * 0.82, PI * 0.2, PI * 1.8, 46, Color(0.7, 0.86, 1.0, 0.68 * ratio), 3.2)
			"carrasco_colossos":
				game.draw_arc(pos, radius, PI * 0.1, PI * 1.9, 48, Color(1.0, 0.3, 0.18, 0.7 * ratio), 4.0)
				game.draw_line(pos + Vector2(-radius * 0.45, -radius * 0.52), pos + Vector2(radius * 0.45, radius * 0.52), Color(1.0, 0.76, 0.3, 0.72 * ratio), 3.0, true)
			"sutura_gradual":
				game.draw_arc(pos, radius, t * 2.0, t * 2.0 + PI * 1.66, 50, Color(0.52, 1.0, 0.62, 0.64 * ratio), 3.0)
				for i in range(4):
					var stitch_angle: float = float(i) * TAU / 4.0 + t * 0.45
					var stitch_pos: Vector2 = pos + Vector2.from_angle(stitch_angle) * radius * 0.58
					game.draw_line(stitch_pos + Vector2(-5, -4), stitch_pos + Vector2(5, 4), Color(0.88, 1.0, 0.9, 0.7 * ratio), 2.0, true)
			"fragmentacao_reativa":
				game.draw_arc(pos, radius, 0.0, TAU, 72, Color(0.92, 0.1, 0.24, 0.22 * ratio), 2.0, true)
				for i in range(4):
					var shard_dir := Vector2.from_angle(float(i) * TAU / 4.0 + t * 0.35)
					game.draw_line(pos + shard_dir * 12.0, pos + shard_dir * (28.0 + 12.0 * (1.0 - ratio)), Color(0.38, 0.9, 1.0, 0.6 * ratio), 2.0, true)
			"bastiao_inercial":
				for i in range(4):
					var plate_dir := Vector2.from_angle(PI * 0.25 + float(i) * PI * 0.5)
					var plate_pos := pos + plate_dir * radius * (0.45 + 0.25 * (1.0 - ratio))
					game.draw_line(plate_pos - plate_dir.orthogonal() * 8.0, plate_pos + plate_dir.orthogonal() * 8.0, Color(0.84, 0.64, 0.3, 0.72 * ratio), 4.0, true)
					game.draw_line(plate_pos, plate_pos + plate_dir * 12.0, Color(0.3, 0.88, 1.0, 0.48 * ratio), 2.0, true)
	if game.desvio_probabilidade_charges > 0:
		var player_screen: Vector2 = game.player_pos - camera
		for i in range(game.desvio_probabilidade_charges):
			var angle: float = t * 2.4 + float(i) * TAU / float(max(1, game.desvio_probabilidade_charges))
			var p: Vector2 = player_screen + Vector2.from_angle(angle) * 58.0
			game.draw_circle(p, 5.5, Color(0.74, 0.48, 1.0, 0.76))
			game.draw_arc(p, 10.0, - angle, - angle + PI, 18, Color(0.92, 0.82, 1.0, 0.62), 1.8)
	var support_player_screen: Vector2 = game.player_pos - camera
	for vestige in game.rastro_vestiges:
		var vestige_pos: Vector2 = Vector2(vestige.get("pos", game.player_pos)) - camera
		var vestige_ratio: float = clamp(float(vestige.get("life", 0.0)) / maxf(0.01, float(vestige.get("max", 1.0))), 0.0, 1.0)
		var arm = float(vestige.get("arm", 0.0))
		var vestige_radius = game._rastro_activation_radius() * (0.62 + sin(t * 4.0 + float(vestige.get("phase", 0.0))) * 0.05)
		game.draw_circle(vestige_pos, vestige_radius, Color(0.08, 0.34, 0.82, 0.05 * vestige_ratio))
		game.draw_circle(vestige_pos, 7.0 + sin(t * 5.0) * 1.5, Color(0.72, 0.94, 1.0, 0.54 * vestige_ratio))
		game.draw_arc(vestige_pos, vestige_radius, t * 1.5, t * 1.5 + PI * 1.65, 56, Color(0.18, 0.66, 1.0, (0.42 if arm <= 0.0 else 0.16) * vestige_ratio), 2.6)
		game.draw_arc(vestige_pos, vestige_radius * 0.72, - t * 1.9, - t * 1.9 + PI * 1.35, 42, Color(0.7, 0.9, 1.0, (0.28 if arm <= 0.0 else 0.12) * vestige_ratio), 1.8)
	if game.ferrolho_ruptura_armed and game._new_common_card_count("ferrolho_ruptura") > 0:
		var ready_radius: float = 58.0 + sin(t * 4.5) * 4.0
		game.draw_arc(support_player_screen, ready_radius, - t * 1.9, - t * 1.9 + PI * 1.5, 48, Color(0.18, 0.62, 1.0, 0.42), 2.4)
		game.draw_line(support_player_screen + Vector2(0, - ready_radius * 0.72), support_player_screen + Vector2(0, ready_radius * 0.34), Color(0.76, 0.92, 1.0, 0.52), 2.4, true)
	if game.zona_charge > 0.0:
		var zona_ratio: float = clampf(game.zona_charge, 0.0, 1.0)
		var zona_preview_radius: float = 64.0 + zona_ratio * 26.0
		game.draw_circle(support_player_screen, zona_preview_radius, Color(0.08, 0.34, 0.86, 0.035 + zona_ratio * 0.055))
		game.draw_arc(support_player_screen, zona_preview_radius, - PI * 0.5, - PI * 0.5 + TAU * zona_ratio, 64, Color(0.18, 0.66, 1.0, 0.42 + zona_ratio * 0.3), 3.0)
	if game.tregua_regenerativa_active:
		var pulse: float = 0.5 + sin(t * 5.0) * 0.5
		game.draw_circle(support_player_screen, 48.0 + pulse * 5.0, Color(0.38, 1.0, 0.72, 0.08 + pulse * 0.04))
		game.draw_arc(support_player_screen, 54.0, - t * 1.2, TAU - t * 1.2, 56, Color(0.38, 1.0, 0.72, 0.46), 2.0)
	if game.estase_reparadora_active:
		var estase_pulse: float = 0.5 + sin(t * 4.0) * 0.5
		var estase_radius: float = game._estase_radius()
		game.draw_circle(support_player_screen, estase_radius, Color(0.16, 0.76, 0.48, 0.035 + estase_pulse * 0.025))
		game.draw_arc(support_player_screen, estase_radius, t * 0.8, t * 0.8 + PI * 1.75, 72, Color(0.52, 1.0, 0.86, 0.48), 2.2)
		game.draw_arc(support_player_screen, estase_radius * 0.72, - t * 1.1, - t * 1.1 + PI * 1.25, 52, Color(0.86, 1.0, 0.96, 0.32), 1.8)
	if game.manto_impulso_shield > 0.0 and game.manto_impulso_timer > 0.0:
		var manto_ratio: float = clampf(game.manto_impulso_shield / maxf(1.0, game._manto_impulso_capacity()), 0.0, 1.0)
		var manto_radius: float = 54.0 + sin(t * 6.0) * 2.5
		game.draw_circle(support_player_screen, manto_radius, Color(0.08, 0.5, 0.86, 0.07 + manto_ratio * 0.08))
		game.draw_arc(support_player_screen, manto_radius + 4.0, - t * 2.5, - t * 2.5 + TAU * manto_ratio, 58, Color(0.3, 0.88, 1.0, 0.72), 3.2)
	if game.sutura_gradual_pending > 0.0 and game.sutura_gradual_timer > 0.0:
		var sutura_ratio: float = clampf(game.sutura_gradual_timer / 3.2, 0.0, 1.0)
		for i in range(5):
			var sutura_angle: float = t * 0.8 + float(i) * TAU / 5.0
			var sutura_pos: Vector2 = support_player_screen + Vector2.from_angle(sutura_angle) * 48.0
			game.draw_line(sutura_pos + Vector2(-4, -3), sutura_pos + Vector2(4, 3), Color(0.52, 1.0, 0.62, 0.3 + sutura_ratio * 0.45), 2.0, true)
	if game.casulo_reativo_timer > 0.0:
		var casulo_world_ratio: float = clamp(game.casulo_reativo_timer / max(0.01, game._casulo_duration()), 0.0, 1.0)
		game.draw_circle(support_player_screen, 56.0, Color(0.54, 1.0, 0.86, 0.12 * casulo_world_ratio))
		game.draw_arc(support_player_screen, 62.0, t * 2.4, t * 2.4 + PI * 1.5, 52, Color(0.54, 1.0, 0.86, 0.68 * casulo_world_ratio), 4.0)
	if game.passagem_intangivel_timer > 0.0:
		var passagem_world_ratio: float = clamp(game.passagem_intangivel_timer / max(0.01, game._passagem_duration()), 0.0, 1.0)
		game.draw_circle(support_player_screen, 44.0, Color(0.72, 0.9, 1.0, 0.1 * passagem_world_ratio))
		game.draw_arc(support_player_screen, 50.0, - t * 3.0, - t * 3.0 + PI * 1.8, 48, Color(0.72, 0.9, 1.0, 0.64 * passagem_world_ratio), 2.6)
	if not game.ancora_vital_state.is_empty():
		var anchor_pos: Vector2 = Vector2(game.ancora_vital_state.get("pos", game.player_pos)) - camera
		var radius = float(game.ancora_vital_state.get("radius", game._ancora_radius()))
		var ancora_world_ratio: float = clamp(float(game.ancora_vital_state.get("life", 0.0)) / max(0.01, float(game.ancora_vital_state.get("max", game.ANCORA_VITAL_LIFE))), 0.0, 1.0)
		game.draw_circle(anchor_pos, radius, Color(0.34, 1.0, 0.66, 0.045 * ancora_world_ratio))
		game.draw_arc(anchor_pos, radius, t * 1.4, TAU + t * 1.4, 72, Color(0.34, 1.0, 0.66, 0.42 * ancora_world_ratio), 2.4)
		game.draw_circle(anchor_pos, 13.0 + sin(t * 7.0) * 2.0, Color(0.34, 1.0, 0.66, 0.48 * ancora_world_ratio))
	ReactiveSurvivalCards.draw(game, camera)
	MomentumItems.draw(game, camera)
	SkirmishItems.draw(game, camera)
	game.coletora_scythe_fx.draw(game, camera)


static func _draw_rare_card_world(game: Node2D, camera: Vector2) -> void :
	var t: float = float(Time.get_ticks_msec()) * 0.001
	for effect in game.rare_card_effects:
		var pos: Vector2 = Vector2(effect.get("pos", game.player_pos)) - camera
		var life: float = float(effect.get("life", 0.0))
		var max_life: float = max(0.01, float(effect.get("max", 1.0)))
		var ratio: float = clamp(life / max_life, 0.0, 1.0)
		var radius: float = float(effect.get("radius", 84.0))
		match String(effect.get("kind", "")):
			"mandamento":
				var law_color = Color(1.0, 0.78, 0.24, 0.68 * ratio)
				for i in range(3):
					var a = t * 2.6 + float(i) * TAU / 3.0
					game.draw_arc(pos, radius * (0.62 + float(i) * 0.18), a, a + PI * 1.05, 48, law_color, 3.0)
				game.draw_line(pos + Vector2( - radius * 0.52, 0.0), pos + Vector2(radius * 0.52, 0.0), Color(1.0, 0.96, 0.7, 0.48 * ratio), 2.0, true)
			"carta_zero":
				for i in range(4):
					var r = radius * (0.35 + float(i) * 0.18) * (1.0 + (1.0 - ratio) * 0.18)
					game.draw_arc(pos, r, t * (1.4 + i * 0.3), t * (1.4 + i * 0.3) + PI * 1.42, 54, Color(0.9, 0.96, 1.0, (0.42 - i * 0.06) * ratio), 2.0)
				game.draw_circle(pos, 10.0 + 10.0 * (1.0 - ratio), Color(1.0, 1.0, 1.0, 0.18 * ratio))
			"necro_collapse":
				RTNecroSpecterPresentation.draw_collapse_effect(game, pos, ratio, radius)
			"necro_spawn", "necro_ready":
				game.draw_circle(pos, radius * 0.36, Color(0.22, 0.02, 0.42, 0.2 * ratio))
				game.draw_arc(pos, radius, - t * 2.0, - t * 2.0 + PI * 1.7, 56, Color(0.46, 1.0, 0.94, 0.52 * ratio), 3.0)
				game.draw_arc(pos, radius * 0.68, t * 2.8, t * 2.8 + PI * 1.1, 38, Color(0.78, 0.38, 1.0, 0.46 * ratio), 2.0)
			"antimatter":
				game.draw_circle(pos, radius * (1.0 - ratio) * 0.72, Color(0.04, 0.0, 0.09, 0.42 * ratio))
				for i in range(7):
					var a = t * 5.0 + float(i) * TAU / 7.0
					var outer = pos + Vector2.from_angle(a) * radius * (0.92 - (1.0 - ratio) * 0.18)
					game.draw_line(outer, pos, Color(0.84, 0.28, 1.0, 0.36 * ratio), 2.2, true)
				game.draw_arc(pos, radius, t * 3.2, t * 3.2 + PI * 1.55, 72, Color(0.84, 0.28, 1.0, 0.72 * ratio), 4.0)
			"egide":
				game.draw_circle(pos, radius * 0.42, Color(0.4, 0.02, 0.02, 0.18 * ratio))
				game.draw_arc(pos, radius, t * 2.4, t * 2.4 + PI * 1.62, 62, Color(1.0, 0.72, 0.22, 0.66 * ratio), 3.2)
				game.draw_arc(pos, radius * 0.72, - t * 2.0, - t * 2.0 + PI * 1.22, 44, Color(1.0, 0.24, 0.3, 0.52 * ratio), 2.2)
				game.draw_line(pos + Vector2(-18, -10), pos + Vector2(0, 16), Color(1.0, 0.86, 0.44, 0.54 * ratio), 2.4, true)
				game.draw_line(pos + Vector2(18, -10), pos + Vector2(0, 16), Color(1.0, 0.86, 0.44, 0.54 * ratio), 2.4, true)
			"paradox_acquired", "paradox_open":
				game.draw_circle(pos, radius * 0.38, Color(0.04, 0.01, 0.01, 0.32 * ratio))
				for i in range(8):
					var a: float = t * 1.8 + float(i) * TAU / 8.0
					var shard_inner: Vector2 = pos + Vector2.from_angle(a) * radius * 0.42
					var shard_outer: Vector2 = pos + Vector2.from_angle(a + 0.12) * radius * (0.72 + 0.18 * (1.0 - ratio))
					game.draw_line(shard_inner, shard_outer, Color(1.0, 0.27, 0.06, 0.72 * ratio), 3.4, true)
				game.draw_arc(pos, radius, - t * 2.2, - t * 2.2 + PI * 1.52, 72, Color(1.0, 0.5, 0.12, 0.78 * ratio), 4.0)
				game.draw_arc(pos, radius * 0.64, t * 3.4, t * 3.4 + PI * 1.18, 48, Color(0.34, 0.94, 1.0, 0.62 * ratio), 2.4)
				game.draw_line(pos + Vector2(-13, -18), pos + Vector2(-3, 19), Color(1.0, 0.76, 0.32, 0.82 * ratio), 3.0, true)
				game.draw_line(pos + Vector2(13, -18), pos + Vector2(3, 19), Color(0.34, 0.94, 1.0, 0.72 * ratio), 3.0, true)
			"paradox_charge", "paradox_ready":
				game.draw_arc(pos, radius, - PI * 0.5, - PI * 0.5 + TAU * ratio, 54, Color(1.0, 0.42, 0.08, 0.72 * ratio), 3.2)
				game.draw_arc(pos, radius * 0.72, t * 2.8, t * 2.8 + PI * 1.3, 42, Color(0.34, 0.94, 1.0, 0.5 * ratio), 2.0)
				game.draw_circle(pos, 8.0 + 9.0 * (1.0 - ratio), Color(1.0, 0.74, 0.26, 0.46 * ratio))
			"paradox_echo":
				game.draw_circle(pos, radius * (0.25 + (1.0 - ratio) * 0.65), Color(0.08, 0.01, 0.01, 0.28 * ratio))
				game.draw_arc(pos, radius, t * 4.8, t * 4.8 + PI * 1.7, 46, Color(1.0, 0.34, 0.06, 0.82 * ratio), 3.2)
				game.draw_line(pos + Vector2(-radius * 0.5, -radius * 0.24), pos + Vector2(radius * 0.46, radius * 0.3), Color(0.42, 0.96, 1.0, 0.76 * ratio), 2.4, true)
			"paradox_close":
				game.draw_arc(pos, radius * ratio, 0.0, TAU, 54, Color(1.0, 0.32, 0.06, 0.6 * ratio), 3.0)
				game.draw_line(pos + Vector2(-radius * ratio, 0), pos + Vector2(radius * ratio, 0), Color(0.3, 0.86, 1.0, 0.46 * ratio), 2.0, true)
	if game._card_count_by_id(game.CARD_PARADOX_ID) > 0:
		var paradox_pos: Vector2 = game.player_pos - camera
		var paradox_pulse: float = 0.5 + sin(t * 7.0) * 0.5
		if game.paradox_active_timer > 0.0:
			var active_ratio: float = clampf(game.paradox_active_timer / game.PARADOX_ACTIVE_DURATION, 0.0, 1.0)
			game.draw_circle(paradox_pos, 52.0 + paradox_pulse * 5.0, Color(0.16, 0.015, 0.005, 0.08 + active_ratio * 0.06))
			game.draw_arc(paradox_pos, 62.0 + paradox_pulse * 7.0, t * 2.8, t * 2.8 + PI * 1.58, 60, Color(1.0, 0.34, 0.06, 0.48 + paradox_pulse * 0.18), 3.0)
			game.draw_arc(paradox_pos, 48.0, - t * 3.6, - t * 3.6 + PI * 1.28, 48, Color(0.34, 0.94, 1.0, 0.42 + paradox_pulse * 0.16), 2.2)
			for i in range(6):
				var a: float = - t * 1.9 + float(i) * TAU / 6.0
				var shard: Vector2 = paradox_pos + Vector2.from_angle(a) * (72.0 + paradox_pulse * 4.0)
				game.draw_line(shard, shard + Vector2.from_angle(a + PI * 0.5) * 7.0, Color(1.0, 0.58, 0.16, 0.58), 2.6, true)
		elif game.paradox_ready:
			game.draw_arc(paradox_pos, 55.0 + paradox_pulse * 4.0, - t * 2.4, TAU - t * 2.4, 58, Color(1.0, 0.48, 0.1, 0.58 + paradox_pulse * 0.18), 3.0)
			game.draw_arc(paradox_pos, 43.0, t * 3.0, t * 3.0 + PI * 1.35, 44, Color(0.34, 0.94, 1.0, 0.52), 2.0)
	if game._mandamento_count() > 0 and game.mandamento_invulnerability > 0.0:
		var p: Vector2 = game.player_pos - camera
		var r: float = 52.0 + sin(t * 12.0) * 4.0
		game.draw_circle(p, r, Color(1.0, 0.78, 0.24, 0.12))
		game.draw_arc(p, r, t * 2.8, t * 2.8 + PI * 1.6, 54, Color(1.0, 0.86, 0.36, 0.74), 3.0)
	if game.antimatter_armed:
		var p: Vector2 = game.player_pos - camera
		var pulse: float = 0.5 + sin(t * 9.0) * 0.5
		game.draw_arc(p, 64.0 + pulse * 9.0, - t * 3.4, TAU - t * 3.4, 70, Color(0.84, 0.26, 1.0, 0.54 + pulse * 0.18), 3.0)
	elif game._rare_card_count("coracao_antimateria") > 0 and game.antimatter_charge > 0.0:
		var ratio: float = clamp(game.antimatter_charge / max(1.0, game._antimatter_required_charge()), 0.0, 1.0)
		game.draw_arc(game.player_pos - camera, 48.0, - PI * 0.5, - PI * 0.5 + TAU * ratio, 48, Color(0.84, 0.26, 1.0, 0.5), 2.0)
	if game.stored_excess > 1.0:
		var vault_ratio: float = clamp(game.stored_excess / max(1.0, game.player_damage * 12.0), 0.0, 1.0)
		var p: Vector2 = game.player_pos - camera + Vector2(0, 30)
		game.draw_arc(p, 42.0 + vault_ratio * 18.0, t * 1.6, t * 1.6 + PI * 1.25, 42, Color(1.0, 0.72, 0.2, 0.4 + vault_ratio * 0.2), 3.0)
	if game.egide_hemofaga_shield > 0.0:
		var p: Vector2 = game.player_pos - camera
		var limit = maxf(1.0, game._egide_shield_limit())
		var shield_ratio = clampf(game.egide_hemofaga_shield / limit, 0.0, 1.0)
		var pulse = 0.5 + sin(t * 5.6) * 0.5
		var r = 56.0 + shield_ratio * 14.0 + pulse * 4.0
		game.draw_circle(p, r, Color(1.0, 0.28, 0.18, 0.05 + shield_ratio * 0.09))
		game.draw_arc(p, r, t * 1.5, t * 1.5 + PI * 1.62, 68, Color(1.0, 0.72, 0.22, 0.34 + shield_ratio * 0.26), 2.6)
		game.draw_arc(p, r * 0.78, - t * 1.8, - t * 1.8 + PI * 1.12, 44, Color(1.0, 0.22, 0.26, 0.26 + shield_ratio * 0.22), 1.8)
	RTNecroSpecterPresentation.draw(game, camera, t)


static func _draw_aura_world(game: Node2D, camera: Vector2) -> void :
	if game.aura_state.is_empty():
		return
	var name = String(game.aura_state.get("name", ""))
	var color = game._aura_color()
	var player_screen: Vector2 = game.player_pos - camera
	if name == "Crepuscular":
		game._draw_crepuscular_player_aura(camera, player_screen)
	elif name == "Sanguinaria":
		game._draw_sanguinaria_blood_drop(camera)
	RTSpectreVfx.draw_world(game, camera)
	if name == "Racional":
		game._draw_rational_aura_world(camera, player_screen, color)
	elif name == "Abissal" and float(game.aura_state.get("abyss_tide", 0.0)) > 0.0:
		for i in range(5): game.draw_arc(player_screen, 190.0 - i * 27.0, game.time_alive * (0.4 + i * 0.12), game.time_alive * (0.4 + i * 0.12) + PI * 1.55, 54, Color(color.r, color.g, color.b, 0.26 - i * 0.025), 5.0 - i * 0.5)
	elif name == "Insana":
		for echo in Array(game.aura_state.get("insane_queue", [])):
			var p = Vector2(echo.get("pos", game.player_pos)) - camera
			game._draw_insane_echo_copy(p, Vector2(echo.get("dir", Vector2.RIGHT)), 0.58, game.time_alive + float(echo.get("delay", 0.0)))
		for echo in game.insane_echo_visuals:
			var ratio: float = clamp(float(echo.get("life", 0.0)) / maxf(0.01, float(echo.get("max", 1.0))), 0.0, 1.0)
			game._draw_insane_echo_copy(Vector2(echo.get("pos", game.player_pos)) - camera, Vector2(echo.get("dir", Vector2.RIGHT)), ratio * 0.72, game.time_alive + float(echo.get("phase", 0.0)))
	elif name == "Voraz":
		for drop in Array(game.aura_state.get("voracious_drops", [])):
			var p = Vector2(drop.get("pos", Vector2.ZERO)) - camera
			var pulse = 0.5 + sin(game.time_alive * 8.0 + p.x) * 0.5
			var boss_particle = bool(drop.get("boss_particle", false))
			game.draw_circle(p, (9.0 if boss_particle else 7.0) + pulse * 3.0, Color(0.92, 0.08, 0.02, 0.9) if boss_particle else Color(0.68, 0.02, 0.03, 0.84))
			game.draw_arc(p, (16.0 if boss_particle else 12.0) + pulse * 3.0, - game.time_alive * 2.8, TAU - game.time_alive * 2.8, 20, Color(1.0, 0.62, 0.08, 0.78) if boss_particle else Color(1.0, 0.34, 0.08, 0.56), 2.5 if boss_particle else 2.0)
	for enemy in game.enemies:
		var p = Vector2(enemy["pos"]) - camera
		if float(enemy.get("aura_null", 0.0)) > 0.0:
			game.draw_arc(p, 40.0, - game.time_alive * 2.0, TAU - game.time_alive * 2.0, 40, Color(0.76, 0.96, 1.0, 0.84), 3.0)
			game.draw_circle(p, 30.0, Color(0.0, 0.04, 0.08, 0.2))
		if float(enemy.get("aura_wound", 0.0)) > 0.0:
			for i in range(3): game.draw_line(p + Vector2(-18 + i * 12, -28), p + Vector2(-4 + i * 12, 24), Color(1.0, 0.04, 0.1, 0.82), 3.0)


static func _draw_crepuscular_ocaso_cracks(game: Node2D, center: Vector2, size: Vector2, seed: int, timer: float) -> void:
	var alpha: float = clampf(timer / 3.5, 0.0, 1.0)
	var radius: float = max(size.x, size.y) * 0.34
	for i in range(7):
		var seed_value: int = seed * 37 + i * 71
		var angle: float = float(posmod(seed_value, 360)) * PI / 180.0
		var start_jitter: float = 0.18 + float(posmod(seed * 17 + i * 43, 100)) * 0.0024
		var mid_jitter: float = 0.52 + float(i % 3) * 0.12
		var end_jitter: float = 0.86 + float(i % 2) * 0.14
		var start: Vector2 = center + Vector2.from_angle(angle) * radius * start_jitter
		var mid: Vector2 = center + Vector2.from_angle(angle + sin(float(seed + i)) * 0.35) * radius * mid_jitter
		var end: Vector2 = center + Vector2.from_angle(angle + cos(float(seed - i)) * 0.28) * radius * end_jitter
		game.draw_line(start, mid, Color(0.0, 0.0, 0.0, 0.62 * alpha), 2.8, true)
		game.draw_line(mid, end, Color(0.0, 0.0, 0.0, 0.56 * alpha), 2.2, true)
		if i % 2 == 0:
			game.draw_circle(end, 2.0 + float(i % 3), Color(0.02, 0.0, 0.0, 0.52 * alpha))


static func _draw_sanguinaria_hunt_path(game: Node2D, camera: Vector2) -> void:
	var hunted = game._sanguinaria_find_hunt_enemy()
	if hunted.is_empty():
		return
	var start: Vector2 = Vector2(hunted.get("pos", game.player_pos)) - camera
	var finish: Vector2 = game.player_pos - camera
	var dir: Vector2 = finish - start
	var dist: float = dir.length()
	if dist <= 10.0:
		return
	dir /= dist
	var normal = Vector2(-dir.y, dir.x)
	var steps = clampi(int(dist / 20.0), 10, 32)
	var flow = fmod(game.time_alive * 0.42, 1.0)
	for layer in range(3):
		var layer_offset = float(layer) * 1.71
		var previous = start
		for i in range(1, steps + 1):
			var t: float = float(i) / float(steps)
			var drift: float = sin(t * TAU * 1.65 + game.time_alive * (1.25 + layer * 0.18) + layer_offset) * (7.0 + layer * 4.0)
			drift += sin(t * TAU * 4.2 - game.time_alive * (1.7 + layer * 0.25)) * (2.5 + layer)
			var current = start.lerp(finish, t) + normal * drift
			current += dir * sin(game.time_alive * 2.1 + t * 8.0 + layer_offset) * 3.0
			var segment_alpha = (0.24 - float(layer) * 0.04) * (0.72 + 0.28 * sin(game.time_alive * 3.0 + t * 9.0 + layer_offset))
			var broken = fmod(t + flow + float(layer) * 0.18, 1.0)
			if broken < 0.72:
				game.draw_line(previous, current, Color(0.62 + layer * 0.08, 0.0, 0.045, segment_alpha), 1.2 + layer * 0.35, true)
			previous = current
	for i in range(steps):
		var t: float = (float(i) + 0.35) / float(steps)
		var wave: float = sin(t * TAU * 2.35 + game.time_alive * 2.4) * 13.0 + sin(t * TAU * 5.0 - game.time_alive * 1.8) * 4.0
		var p = start.lerp(finish, t) + normal * wave
		var pulse = 0.72 + 0.28 * sin(game.time_alive * 5.0 + float(i) * 1.37)
		var fade = 1.0 - t * 0.38
		var radius = (11.0 + 7.0 * pulse) * fade
		var alpha = 0.24 * fade
		game.draw_circle(p, radius * 1.25, Color(0.06, 0.0, 0.018, alpha * 0.72))
		game.draw_circle(p, radius, Color(0.62, 0.0, 0.05, alpha))
		if i % 3 == 0:
			game.draw_circle(p + normal * radius * 0.55, radius * 0.46, Color(1.0, 0.07, 0.13, alpha))
		if i % 4 == 1:
			game.draw_arc(p + normal * 3.0, radius * 0.74, game.time_alive * 1.8 + float(i), game.time_alive * 1.8 + float(i) + PI * 0.9, 10, Color(1.0, 0.05, 0.08, alpha * 1.15), 1.3, true)
	for spark in range(9):
		var t: float = fmod(float(spark) * 0.143 + game.time_alive * 0.18, 1.0)
		var jitter = sin(game.time_alive * 6.0 + spark * 2.4) * 8.0
		var p = start.lerp(finish, t) + normal * jitter
		game.draw_circle(p, 1.5 + 0.8 * sin(game.time_alive * 7.0 + spark), Color(1.0, 0.18, 0.16, 0.32))


static func _draw_remote_aura_world(game: Node2D, camera: Vector2) -> void :
	if not game.is_multiplayer or game.net_player_dead or not game.net_player_has_snapshot:
		return
	var aura_index = clampi(game.net_player_secondary_manifestation, 0, game.AURAS.size() - 1)
	var aura_name = String(game.AURAS[aura_index].get("name", ""))
	var color: Color = game.AuraSystem.COLORS.get(aura_name, Color.WHITE)
	var center: Vector2 = game.net_player_render_pos - camera
	var pulse: float = 0.5 + sin(game.time_alive * 5.0 + float(game.net_player_peer_id % 17)) * 0.5
	match aura_name:
		"Racional":
			for ring in range(3):
				game.draw_arc(center, 42.0 + ring * 16.0, - game.time_alive * (0.7 + ring * 0.2), TAU - game.time_alive * (0.7 + ring * 0.2), 42, Color(color.r, color.g, color.b, 0.22 - ring * 0.04), 1.8)
		"Impulsiva":
			for ray in range(8):
				var angle: float = game.time_alive * 1.8 + float(ray) * TAU / 8.0
				game.draw_line(center + Vector2.from_angle(angle) * 35.0, center + Vector2.from_angle(angle) * (52.0 + pulse * 13.0), Color(color.r, color.g, color.b, 0.54), 2.4)
		"Devota":
			for shield in range(3):
				var angle: float = game.time_alive * 0.8 + float(shield) * TAU / 3.0
				game.draw_arc(center + Vector2.from_angle(angle) * 45.0, 12.0, angle - 1.0, angle + 1.0, 16, Color(color.r, color.g, color.b, 0.66), 2.2)
		"Vanguarda":
			for flame in range(12):
				var angle: float = float(flame) * TAU / 12.0
				var foot: Vector2 = center + Vector2.from_angle(angle) * 52.0
				game.draw_line(foot, foot - Vector2(0, 8.0 + pulse * 11.0), Color(color.r, color.g, color.b, 0.58), 2.5)
		"Insana":
			for echo in range(3):
				var offset: Vector2 = - game.net_player_move.normalized() * (18.0 + echo * 13.0)
				game.draw_circle(center + offset, 24.0 - echo * 3.0, Color(color.r, color.g, color.b, 0.1 - echo * 0.02))
		"Voraz":
			for drop in range(5):
				var angle: float = - game.time_alive * 1.2 + float(drop) * TAU / 5.0
				game.draw_circle(center + Vector2.from_angle(angle) * (42.0 + pulse * 7.0), 4.0, Color(color.r, color.g, color.b, 0.72))
		"Nula":
			game.draw_circle(center, 48.0 + pulse * 8.0, Color(0.0, 0.025, 0.05, 0.22))
			game.draw_arc(center, 55.0, - game.time_alive * 1.7, TAU - game.time_alive * 1.7, 44, Color(color.r, color.g, color.b, 0.54), 2.2)
		"Abissal":
			for tide in range(4):
				game.draw_arc(center, 48.0 + tide * 13.0, game.time_alive * (0.35 + tide * 0.12), game.time_alive * (0.35 + tide * 0.12) + PI * 1.5, 44, Color(color.r, color.g, color.b, 0.24 - tide * 0.035), 2.5)
		"Profetica":
			var eye: Vector2 = center + Vector2(0, -54)
			game.draw_arc(eye, 14.0, PI * 0.12, PI * 0.88, 18, Color(color.r, color.g, color.b, 0.82), 2.5)
			game.draw_arc(eye, 14.0, PI * 1.12, PI * 1.88, 18, Color(color.r, color.g, color.b, 0.82), 2.5)
			game.draw_circle(eye, 3.5, Color.WHITE)
		"Sanguinaria":
			for cut in range(3):
				var x = -18.0 + cut * 18.0
				game.draw_line(center + Vector2(x - 8.0, -38.0), center + Vector2(x + 8.0, 38.0), Color(color.r, color.g, color.b, 0.58), 2.8)


static func _draw_rational_aura_world(game: Node2D, camera: Vector2, player_screen: Vector2, color: Color) -> void :
	var viewport = game.get_viewport_rect().size
	var dilation = float(game.aura_state.get("rational_dilation", 0.0))
	var rebound = float(game.aura_state.get("rational_rebound", 0.0))
	var still = float(game.aura_state.get("still", 0.0))
	var ready = float(game.aura_state.get("rational_cooldown", 0.0)) <= 0.0

	# 1. Passiva Parada - Campo de Análise Analítica (Idle Observation Field & Charge Arc)
	if still > 0.0:
		var still_ratio: float = clampf(still / 4.5, 0.0, 1.0)
		game._draw_rational_analysis_field(player_screen, still_ratio, color)

	# 2-3. Dilatacao (mundo lento, copias, raios) e Rebote: RTRationalVfx.
	RTRationalVfx.draw_world(game, camera, player_screen)
	if ready and dilation <= 0.0 and rebound <= 0.0:
		game._draw_rational_ready_sparks(player_screen, color)


static func _draw_rational_analysis_field(game: Node2D, player_screen: Vector2, progress: float, color: Color) -> void :
	# Concentric analytical circles
	game.draw_arc(player_screen, 38.0, game.time_alive * 0.8, game.time_alive * 0.8 + TAU * 0.82, 48, Color(color.r, color.g, color.b, 0.45 * progress), 2.0)
	game.draw_arc(player_screen, 58.0, - game.time_alive * 0.6, - game.time_alive * 0.6 + TAU * 0.7, 54, Color(0.18, 0.88, 1.0, 0.3 * progress), 1.6)
	game.draw_arc(player_screen, 78.0, game.time_alive * 0.4, game.time_alive * 0.4 + TAU * 0.6, 60, Color(0.72, 0.95, 1.0, 0.2 * progress), 1.2)

	# Clock ticks (12 notches)
	for i in range(12):
		var angle: float = float(i) * TAU / 12.0 + game.time_alive * 0.5
		var p1: Vector2 = player_screen + Vector2.from_angle(angle) * 34.0
		var p2: Vector2 = player_screen + Vector2.from_angle(angle) * 42.0
		game.draw_line(p1, p2, Color(color.r, color.g, color.b, 0.55 * progress), 1.5)

	# Digital crosshair scanning lines
	var line_len: float = 85.0 * progress
	game.draw_line(player_screen + Vector2(-line_len, 0), player_screen + Vector2(line_len, 0), Color(0.18, 0.88, 1.0, 0.22 * progress), 1.0)
	game.draw_line(player_screen + Vector2(0, -line_len), player_screen + Vector2(0, line_len), Color(0.18, 0.88, 1.0, 0.22 * progress), 1.0)

	# 360-degree radial charging arc & tip spark
	var arc_end: float = - PI * 0.5 + progress * TAU
	game.draw_arc(player_screen, 48.0, - PI * 0.5, arc_end, 52, Color(0.18, 0.88, 1.0, 0.88), 3.4)
	var tip: Vector2 = player_screen + Vector2.from_angle(arc_end) * 48.0
	game.draw_circle(tip, 4.0, Color(1.0, 0.95, 0.5, 0.95))

	# Floating badge showing percentage
	game._draw_centered("ANÁLISE %d%%" % int(progress * 100.0), player_screen + Vector2(0, -62), 11, Color(0.2, 0.9, 1.0, 0.92))


static func _draw_rational_border_oscilloscope(game: Node2D, viewport: Vector2, color: Color, alpha: float, is_rebound: bool) -> void :
	var time_factor: float = 14.0 if is_rebound else 9.0

	# Top and Bottom Oscilloscope Waveforms
	for i in range(24):
		var tx: float = float(i) / 24.0
		var x: float = tx * viewport.x
		var wave_t: float = sin(game.time_alive * time_factor + tx * 18.0) * (8.0 if is_rebound else 5.0)

		game.draw_line(Vector2(x, 0.0), Vector2(x, 14.0 + wave_t), Color(color.r, color.g, color.b, alpha * 0.42), 2.0)
		game.draw_line(Vector2(x, viewport.y), Vector2(x, viewport.y - 14.0 - wave_t), Color(color.r, color.g, color.b, alpha * 0.42), 2.0)

	# Left and Right Oscilloscope Waveforms
	for j in range(16):
		var ty: float = float(j) / 16.0
		var y: float = ty * viewport.y
		var wave_l: float = cos(game.time_alive * time_factor + ty * 14.0) * (8.0 if is_rebound else 5.0)

		game.draw_line(Vector2(0.0, y), Vector2(14.0 + wave_l, y), Color(color.r, color.g, color.b, alpha * 0.42), 2.0)
		game.draw_line(Vector2(viewport.x, y), Vector2(viewport.x - 14.0 - wave_l, y), Color(color.r, color.g, color.b, alpha * 0.42), 2.0)

	# Broken clock ticks along screen corners
	for corner in [Vector2(24, 24), Vector2(viewport.x - 24, 24), Vector2(24, viewport.y - 24), Vector2(viewport.x - 24, viewport.y - 24)]:
		game.draw_arc(corner, 18.0, game.time_alive * 3.0, game.time_alive * 3.0 + PI * 1.4, 16, Color(color.r, color.g, color.b, alpha * 0.7), 2.2)


static func _draw_rational_trail(game: Node2D, camera: Vector2, color: Color) -> void :
	var previous = Vector2.ZERO
	var has_previous = false
	var texture = game._player_texture()
	var draw_index = 0
	for point in game.rational_trail_points:
		var ratio: float = clamp(float(point.get("life", 0.0)) / maxf(0.01, float(point.get("max", 1.0))), 0.0, 1.0)
		var p = Vector2(point.get("pos", game.player_pos)) - camera
		if has_previous:
			game._draw_rational_speed_segment(previous, p, ratio, draw_index)
		if draw_index % 2 == 0:
			var ghost_size = Vector2(54, 80) * (0.78 + ratio * 0.18)
			var ghost_offset = Vector2(sin(game.time_alive * 18.0 + float(draw_index)) * 5.0, -4.0 + cos(game.time_alive * 13.0 + float(draw_index)) * 3.0)
			game._draw_entity_fit(texture, p + ghost_offset, ghost_size, Color(0.22, 0.86, 1.0, 0.13 * ratio), true)
			game._draw_entity_fit(texture, p + ghost_offset + Vector2(-4, 0), ghost_size * 0.96, Color(1.0, 0.86, 0.18, 0.11 * ratio), true)
		game._draw_rational_body_energy(p, ratio, draw_index)
		previous = p
		has_previous = true
		draw_index += 1


static func _draw_rational_speed_segment(game: Node2D, a: Vector2, b: Vector2, ratio: float, index: int) -> void :
	var delta: Vector2 = b - a
	if delta.length() <= 2.0:
		return
	var dir: Vector2 = delta.normalized()
	var normal: Vector2 = dir.orthogonal()
	game.draw_line(a, b, Color(0.04, 0.86, 1.0, 0.24 * ratio), 8.0 * ratio + 2.0, true)
	game.draw_line(a + normal * 5.0, b + normal * 5.0, Color(1.0, 0.82, 0.15, 0.42 * ratio), 3.2 * ratio + 1.0, true)
	game.draw_line(a - normal * 7.0, b - normal * 7.0, Color(0.42, 0.96, 1.0, 0.36 * ratio), 2.4 * ratio + 1.0, true)
	for branch in range(2):
		var t: float = 0.25 + float(branch) * 0.38
		var base: Vector2 = a.lerp(b, t)
		var z: float = sin(game.time_alive * 24.0 + float(index * 7 + branch))
		var end: Vector2 = base - dir * (18.0 + 18.0 * ratio) + normal * z * (22.0 + 12.0 * ratio)
		game.draw_line(base, end, Color(1.0, 0.9, 0.26, 0.56 * ratio), 2.0, true)
		game.draw_line(base + normal * 3.0, end, Color(0.56, 1.0, 1.0, 0.34 * ratio), 1.2, true)


static func _draw_rational_body_energy(game: Node2D, p: Vector2, ratio: float, index: int) -> void :
	var yellow: Color = Color(1.0, 0.86, 0.18, 0.78 * ratio)
	var cyan: Color = Color(0.32, 0.96, 1.0, 0.62 * ratio)
	for i in range(3):
		var angle: float = game.time_alive * (5.0 + float(i)) + float(index) * 0.31 + float(i) * TAU / 3.0
		var start: Vector2 = p + Vector2.from_angle(angle) * (20.0 + i * 7.0)
		var mid: Vector2 = p + Vector2.from_angle(angle + 0.7) * (34.0 + i * 5.0)
		var finish: Vector2 = mid + Vector2.from_angle(angle - 1.3) * (12.0 + 7.0 * ratio)
		game.draw_line(start, mid, yellow if i % 2 == 0 else cyan, 2.0, true)
		game.draw_line(mid, finish, cyan if i % 2 == 0 else yellow, 1.2, true)
	game.draw_circle(p + Vector2(0, -14), 16.0 + 8.0 * ratio, Color(1.0, 0.84, 0.12, 0.055 * ratio))


static func _draw_insane_echo_copy(game: Node2D, screen_pos: Vector2, direction: Vector2, alpha: float, phase: float) -> void :
	var frames: Array = game.textures.get("player_fire", [])
	if frames.is_empty():
		frames = game.textures.get("player_idle", [])
	var texture: Texture2D = null
	if not frames.is_empty():
		texture = frames[posmod(int(phase * 9.0), frames.size())]
	var wobble = Vector2(sin(phase * 11.0) * 3.0, cos(phase * 8.0) * 2.0)
	var rect = Rect2(screen_pos - game.PLAYER_DRAW_SHOT_SIZE * 0.5 + wobble, game.PLAYER_DRAW_SHOT_SIZE)
	game.draw_circle(screen_pos + Vector2(0, 26), 23.0, Color(0.34, 0.04, 0.58, 0.16 * alpha))
	game._draw_texture_contain(texture, rect.grow(3.0), Color(0.96, 0.16, 1.0, 0.25 * alpha))
	game._draw_texture_contain(texture, Rect2(rect.position + Vector2(3, -2), rect.size), Color(0.12, 1.0, 0.82, 0.34 * alpha))
	game._draw_texture_contain(texture, rect, Color(0.78, 0.38, 1.0, 0.78 * alpha))
	var dir = direction.normalized() if direction.length() > 0.05 else Vector2.RIGHT
	game.draw_line(screen_pos + dir * 16.0, screen_pos + dir * 48.0, Color(0.35, 1.0, 0.52, 0.58 * alpha), 4.0)
	game.draw_arc(screen_pos, 34.0 + sin(phase * 6.0) * 3.0, phase * 1.7, phase * 1.7 + TAU * 0.78, 32, Color(0.34, 1.0, 0.45, 0.64 * alpha), 3.0)


static func _draw_larapio_coin_drops(game: Node2D, camera: Vector2) -> void :
	for coin in game.larapio_coin_drops:
		var pos = Vector2(coin.get("pos", Vector2.ZERO)) - camera
		var life_ratio = clamp(float(coin.get("life", 0.0)) / max(0.01, float(coin.get("max", 1.0))), 0.0, 1.0)
		var collectable = bool(coin.get("collectable", false))
		var radius = 7.0 if collectable else 4.5
		var shine = 0.5 + 0.5 * sin(float(coin.get("phase", 0.0)) * 3.2)
		var alpha = 0.95 if collectable else clamp(life_ratio, 0.0, 0.85)
		game.draw_circle(pos + Vector2(0, 5), radius * 1.25, Color(0.05, 0.035, 0.0, 0.22 * alpha))
		game.draw_circle(pos, radius, Color(1.0, 0.76 + shine * 0.16, 0.12, alpha))
		game.draw_arc(pos, radius + 2.0, 0, TAU, 20, Color(0.5, 0.3, 0.03, 0.86 * alpha), 1.3)
		game.draw_line(pos + Vector2( - radius * 0.35, - radius * 0.35), pos + Vector2(radius * 0.35, radius * 0.35), Color(1.0, 1.0, 0.72, 0.55 * alpha), 1.2)
		if collectable:
			game.draw_arc(pos, radius + 7.0 + shine * 2.0, 0, TAU, 24, Color(1.0, 0.82, 0.2, 0.36), 1.4)


static func _draw_point_boost_pickup(game: Node2D, orb: Dictionary, camera: Vector2) -> void:
	var ground: Vector2 = Vector2(orb.get("pos", Vector2.ZERO)) - camera
	var phase: float = float(orb.get("phase", 0.0))
	var clock: float = game.time_alive
	var pulse: float = 0.5 + 0.5 * sin(clock * 4.6 + phase)
	var bob: float = sin(clock * 2.7 + phase) * 5.0 - 5.0
	var center := ground + Vector2(0.0, bob)
	var elapsed: float = maxf(0.0, float(orb.get("max_life", 1.0)) - float(orb.get("life", 0.0)))
	var spawn_ratio: float = clampf(elapsed / 0.28, 0.0, 1.0)
	var spawn_scale: float = lerpf(0.25, 1.0 + sin(spawn_ratio * PI) * 0.18, spawn_ratio)
	var tilt: float = sin(clock * 1.65 + phase) * 0.16
	var shadow_scale: float = clampf(1.0 - absf(bob) * 0.025, 0.72, 1.0)
	game.draw_ellipse(ground + Vector2(0.0, 15.0), 19.0 * shadow_scale, 6.0 * shadow_scale, Color(0.015, 0.025, 0.03, 0.34))
	game.draw_circle(center, 28.0 + pulse * 5.0, Color(1.0, 0.72, 0.08, 0.06 + pulse * 0.07))
	game.draw_arc(center, 28.0 + pulse * 4.0, clock * 0.9 + phase, clock * 0.9 + phase + TAU * 0.76, 32, Color(0.16, 1.0, 0.82, 0.30 + pulse * 0.2), 2.0, true)
	game.draw_set_transform(center, tilt, Vector2.ONE * spawn_scale)
	var medal := PackedVector2Array([
		Vector2(-10.0, -20.0), Vector2(10.0, -20.0), Vector2(20.0, -10.0), Vector2(20.0, 10.0),
		Vector2(10.0, 20.0), Vector2(-10.0, 20.0), Vector2(-20.0, 10.0), Vector2(-20.0, -10.0)
	])
	var kind: String = String(orb.get("artifact_type", RTFieldArtifactController.TYPE_POINTS))
	if kind != RTFieldArtifactController.TYPE_POINTS:
		_draw_field_artifact_medal(game, medal, kind, pulse)
		game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	game.draw_colored_polygon(medal, Color(0.08, 0.34, 0.3, 0.98))
	game.draw_polyline(PackedVector2Array([medal[0], medal[1], medal[2], medal[3], medal[4], medal[5], medal[6], medal[7], medal[0]]), Color(0.28, 1.0, 0.82, 0.96), 2.8, true)
	game.draw_circle(Vector2.ZERO, 15.8, Color(1.0, 0.7 + pulse * 0.12, 0.08, 1.0))
	game.draw_circle(Vector2.ZERO, 11.4, Color(0.68, 0.37, 0.025, 0.96))
	game.draw_arc(Vector2.ZERO, 12.8, 0.0, TAU, 28, Color(1.0, 0.94, 0.48, 0.9), 1.8, true)
	game.draw_line(Vector2(-6.0, -7.0), Vector2(-6.0, 7.0), Color(1.0, 0.9, 0.34, 0.96), 3.0, true)
	game.draw_line(Vector2(1.0, -7.0), Vector2(7.0, -7.0), Color(1.0, 0.9, 0.34, 0.96), 2.6, true)
	game.draw_line(Vector2(7.0, -7.0), Vector2(1.0, 7.0), Color(1.0, 0.9, 0.34, 0.96), 2.6, true)
	game.draw_line(Vector2(1.0, 7.0), Vector2(7.0, 7.0), Color(1.0, 0.9, 0.34, 0.96), 2.6, true)
	game.draw_line(Vector2(-9.0, -12.0), Vector2(-3.0, -15.0), Color(1.0, 1.0, 0.82, 0.8), 2.2, true)
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Medalha dos artefatos novos: mesma forma do x2, cor e simbolo proprios.
static func _draw_field_artifact_medal(game: Node2D, medal: PackedVector2Array, kind: String, pulse: float) -> void:
	var info: Dictionary = RTFieldArtifactController.info(kind)
	var main: Color = info["color"]
	var accent: Color = info["accent"]
	game.draw_colored_polygon(medal, Color(main.darkened(0.72), 0.98))
	game.draw_polyline(PackedVector2Array([medal[0], medal[1], medal[2], medal[3], medal[4], medal[5], medal[6], medal[7], medal[0]]), Color(accent, 0.96), 2.8, true)
	game.draw_circle(Vector2.ZERO, 15.8, Color(main.lightened(0.1 * pulse), 1.0))
	game.draw_circle(Vector2.ZERO, 11.4, Color(main.darkened(0.45), 0.96))
	var ink := Color(1.0, 0.98, 0.9, 0.98)
	match kind:
		RTFieldArtifactController.TYPE_MAGNET:
			# Ima em U com pontas vermelhas.
			game.draw_arc(Vector2(0.0, 0.0), 6.5, 0.0, PI, 14, ink, 3.6, true)
			game.draw_line(Vector2(-6.5, 0.0), Vector2(-6.5, -7.0), ink, 3.6, true)
			game.draw_line(Vector2(6.5, 0.0), Vector2(6.5, -7.0), ink, 3.6, true)
			game.draw_line(Vector2(-6.5, -5.0), Vector2(-6.5, -8.5), Color(1.0, 0.3, 0.34), 3.8, true)
			game.draw_line(Vector2(6.5, -5.0), Vector2(6.5, -8.5), Color(1.0, 0.3, 0.34), 3.8, true)
		RTFieldArtifactController.TYPE_FURY:
			# Chama/lamina para cima.
			game.draw_colored_polygon(PackedVector2Array([Vector2(0.0, -10.0), Vector2(6.0, 2.0), Vector2(2.5, 1.0), Vector2(4.0, 8.0), Vector2(-4.0, 8.0), Vector2(-2.5, 1.0), Vector2(-6.0, 2.0)]), Color(1.0, 0.86, 0.3))
			game.draw_colored_polygon(PackedVector2Array([Vector2(0.0, -4.0), Vector2(2.5, 4.0), Vector2(-2.5, 4.0)]), Color(1.0, 1.0, 0.86))
		RTFieldArtifactController.TYPE_PURGE:
			# Estrela de expurgo.
			for i in range(8):
				var dir := Vector2.from_angle(float(i) * TAU / 8.0 + pulse * 0.4)
				game.draw_line(dir * 2.5, dir * (9.0 if i % 2 == 0 else 6.0), ink, 2.4, true)
			game.draw_circle(Vector2.ZERO, 3.2, Color(accent.lightened(0.4), 1.0))


static func _draw_phase_point_crystal(game: Node2D, orb: Dictionary, camera: Vector2) -> void:
	var pos: Vector2 = Vector2(orb.get("pos", Vector2.ZERO)) - camera
	var phase: float = game.time_alive * 4.0 + float(orb.get("pulse", 0.0))
	var pulse: float = 0.5 + 0.5 * sin(phase)
	var bob: float = sin(phase * 0.7) * 2.6
	var center: Vector2 = pos + Vector2(0.0, bob)
	var radius: float = 8.0 + pulse * 2.2
	var alpha: float = 0.84 + pulse * 0.14
	var points := PackedVector2Array([
		center + Vector2(0.0, -radius * 1.55),
		center + Vector2(radius * 0.86, -radius * 0.1),
		center + Vector2(0.0, radius * 1.42),
		center + Vector2(-radius * 0.86, -radius * 0.1)
	])
	game.draw_circle(pos + Vector2(0.0, 10.0), 12.0 + pulse * 2.5, Color(0.02, 0.08, 0.09, 0.20))
	game.draw_arc(center, radius + 9.0 + pulse * 2.4, phase * 0.8, phase * 0.8 + TAU * 0.72, 26, Color(0.28, 1.0, 0.92, 0.30), 1.4, true)
	game.draw_colored_polygon(points, Color(0.22, 0.96, 0.9, alpha))
	game.draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]), Color(0.88, 1.0, 0.96, 0.80), 1.5, true)
	game.draw_line(center + Vector2(-radius * 0.22, -radius * 0.82), center + Vector2(radius * 0.18, radius * 0.68), Color(1.0, 1.0, 1.0, 0.52), 1.2, true)


static func _draw_enemy_point_orb(game: Node2D, orb: Dictionary, camera: Vector2) -> void:
	var pos: Vector2 = Vector2(orb.get("pos", Vector2.ZERO)) - camera
	var phase: float = game.time_alive * 5.2 + float(orb.get("pulse", orb.get("phase", 0.0)))
	var pulse: float = 0.5 + 0.5 * sin(phase)
	var stack_scale: float = 1.0 + minf(0.45, log(float(maxi(1, int(orb.get("stack_count", 1))))) * 0.1)
	var large_prism: bool = bool(orb.get("large_prism_shard", false))
	if large_prism:
		stack_scale += 0.72
	var attracted: bool = int(orb.get("magnet_peer_id", 0)) != 0
	var emergency_budget: bool = game._runtime_emergency_visual_budget_active()
	var velocity: Vector2 = Vector2(orb.get("velocity", Vector2.ZERO))
	var speed_ratio: float = clampf(float(orb.get("magnet_speed", 0.0)) / game.ENEMY_POINT_MAGNET_MAX_SPEED, 0.0, 1.0)
	var direction: Vector2 = velocity.normalized() if velocity.length_squared() > 1.0 else Vector2.RIGHT
	var bob: float = 0.0 if attracted else sin(phase * 0.72) * 2.4
	var center: Vector2 = pos + Vector2(0.0, bob)
	if attracted:
		var trail_length: float = 14.0 + 34.0 * speed_ratio
		game.draw_line(center - direction * 3.0, center - direction * trail_length, Color(0.22, 0.94, 1.0, 0.18 + 0.34 * speed_ratio), 4.0 + 3.0 * speed_ratio, true)
		if not emergency_budget:
			for trail_index in range(1, 4):
				var trail_t: float = float(trail_index) / 4.0
				var trail_pos: Vector2 = center - direction * trail_length * trail_t
				game.draw_circle(trail_pos, (5.2 - trail_t * 2.8) * stack_scale, Color(1.0, 0.7, 0.12, (0.28 - trail_t * 0.16) * (0.5 + speed_ratio)))
	else:
		if not emergency_budget:
			game.draw_circle(pos + Vector2(0.0, 8.0), 10.0 * stack_scale, Color(0.025, 0.035, 0.05, 0.28))
			game.draw_arc(center, (13.0 + pulse * 2.0) * stack_scale, phase * 0.42, phase * 0.42 + TAU * 0.72, 22, Color(0.2, 0.92, 1.0, 0.28), 1.4, true)
	var radius: float = (6.8 + pulse * 1.2 + speed_ratio * 1.8) * stack_scale
	var points := PackedVector2Array([
		center + Vector2(0.0, -radius * 1.45),
		center + Vector2(radius * 0.9, 0.0),
		center + Vector2(0.0, radius * 1.25),
		center + Vector2(-radius * 0.9, 0.0)
	])
	var body_color: Color = Color(0.34, 0.82 + pulse * 0.14, 1.0, 0.96) if large_prism else Color(1.0, 0.66 + pulse * 0.18, 0.08, 0.94)
	var edge_color: Color = Color(0.88, 0.74, 1.0, 0.96) if large_prism else Color(1.0, 0.97, 0.62, 0.92)
	var glow_color: Color = Color(0.48, 0.3, 1.0, 0.16 + pulse * 0.12) if large_prism else Color(1.0, 0.7, 0.08, 0.10 + pulse * 0.08 + speed_ratio * 0.12)
	if not emergency_budget:
		game.draw_circle(center, radius * (1.9 if large_prism else 1.5), glow_color)
	game.draw_colored_polygon(points, body_color)
	game.draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]), edge_color, 2.2 if large_prism else 1.4, true)
	if not emergency_budget:
		game.draw_line(center + Vector2(-radius * 0.2, -radius * 0.78), center + Vector2(radius * 0.14, radius * 0.54), Color(1.0, 1.0, 0.86, 0.72), 1.1, true)
	if attracted and not emergency_budget:
		game.draw_arc(center, radius + 5.0 + pulse * 2.0, phase * 1.4, phase * 1.4 + TAU * 0.68, 20, Color(0.34, 1.0, 0.94, 0.48 + speed_ratio * 0.3), 1.6 + speed_ratio, true)


static func _draw_bargain_capsule(game: Node2D, camera: Vector2) -> void:
	BargainCapsule.draw(game, camera)


static func _draw_larapio_ultimate_portals(game: Node2D, camera: Vector2) -> void :
	# (Antes so desenhava com o Arauto ativo: os portais ficavam invisiveis.)
	for enemy in game.enemies:
		if String(enemy.get("type", "")) != game.ENEMY_LARAPIO:
			continue
		var timer = float(enemy.get("larapio_ult_timer", 0.0))
		if timer <= 0.0:
			continue
		var portals: Array = Array(enemy.get("larapio_ult_portals", []))
		var fade = clampf(timer / 1.2, 0.0, 1.0)
		for i in range(portals.size()):
			var portal: Dictionary = Dictionary(portals[i])
			var p = Vector2(portal.get("pos", Vector2.ZERO)) - camera
			var phase: float = float(portal.get("phase", 0.0)) + game.time_alive * (2.2 + float(i) * 0.08)
			var pulse = 0.5 + 0.5 * sin(phase * 2.1)
			# Portal em recarga: apagado, girando devagar e com o anel de volta enchendo.
			var cd: float = float(portal.get("cd", 0.0))
			var ready: bool = cd <= 0.0
			var live: float = 1.0 if ready else 0.35
			var spin: float = phase if ready else phase * 0.3
			game.draw_set_transform(p, -0.16 + sin(phase) * 0.035, Vector2(1.0, 0.36))
			game.draw_circle(Vector2.ZERO, game.LARAPIO_ULTIMATE_PORTAL_RADIUS * (1.25 + pulse * 0.1), Color(0.5, 0.1, 0.9, 0.12 * fade * live))
			game.draw_circle(Vector2.ZERO, game.LARAPIO_ULTIMATE_PORTAL_RADIUS * (0.82 + pulse * 0.1), Color(0.12, 0.0, 0.24, 0.55 * fade))
			game.draw_arc(Vector2.ZERO, game.LARAPIO_ULTIMATE_PORTAL_RADIUS, - spin, TAU - spin, 54, Color(0.76, 0.22, 1.0, 0.9 * fade * live), 3.0)
			game.draw_arc(Vector2.ZERO, game.LARAPIO_ULTIMATE_PORTAL_RADIUS * 0.58, spin * 1.35, spin * 1.35 + PI * 1.45, 38, Color(1.0, 0.76, 0.24, 0.7 * fade * live), 2.0)
			if not ready:
				var back: float = 1.0 - clampf(cd / game.LARAPIO_PORTAL_REUSE_COOLDOWN, 0.0, 1.0)
				game.draw_arc(Vector2.ZERO, game.LARAPIO_ULTIMATE_PORTAL_RADIUS + 9.0, -PI * 0.5, -PI * 0.5 + TAU * back, 48, Color(0.86, 0.86, 0.95, 0.75 * fade), 4.0)
			game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _draw_arauto_card_drops(game: Node2D, camera: Vector2) -> void :
	for drop in game.arauto_card_drops:
		var drop_id = String(drop.get("drop_id", ""))
		var is_drop_mode_reward := bool(drop.get("drop_mode", false))
		if (not is_drop_mode_reward and not game._reward_owned_by_local(drop)) or (drop_id != "" and game.net_collected_drop_ids.has(drop_id)):
			continue
		var card: Dictionary = drop.get("card", {})
		if not game._card_drop_texture_registered(card):
			continue
		var p = Vector2(drop.get("pos", game.player_pos)) - camera
		var age = float(drop.get("age", 0.0))
		var life := float(drop.get("life", 0.0))
		var alpha: float = clamp(life / 1.2, 0.0, 1.0)
		if is_drop_mode_reward and life <= game.drop_mode_controller.DROP_BLINK_WINDOW:
			var expiry_progress := 1.0 - clampf(life / game.drop_mode_controller.DROP_BLINK_WINDOW, 0.0, 1.0)
			var blink_speed := lerpf(7.0, 28.0, expiry_progress)
			alpha *= lerpf(0.18, 1.0, 0.5 + 0.5 * sin(age * blink_speed))
		var accent = game._card_rarity_color(card)
		var bob = sin(age * 5.0 + float(drop.get("phase", 0.0))) * 5.0
		var rect = Rect2(p + Vector2(-22, -30 + bob), Vector2(44, 60))
		game.draw_circle(rect.get_center(), 42.0, Color(accent.r, accent.g, accent.b, 0.12 * alpha))
		game.draw_rect(rect.grow(3.0), Color(0.01, 0.03, 0.05, 0.78 * alpha), true)
		game.draw_rect(rect.grow(3.0), accent, false, 2.0)
		var tex: Texture2D = game._card_texture(card) if game._card_drop_texture_loaded(card) else null
		if bool(drop.get("mystery", false)):
			# Corruptor Mercantil: so a raridade aparece.
			var pulse_q: float = 0.5 + 0.5 * sin(age * 6.0)
			game.draw_rect(rect.grow(-5.0), Color(accent.r * 0.25, accent.g * 0.25, accent.b * 0.25, 0.95 * alpha), true)
			game.draw_rect(rect.grow(-9.0), Color(accent.r, accent.g, accent.b, (0.25 + 0.2 * pulse_q) * alpha), true)
			game._draw_centered_outlined("?", rect.get_center() + Vector2(0, 13), 38, Color(1, 1, 1, alpha), Color(accent.r * 0.4, accent.g * 0.4, accent.b * 0.4, alpha), 4)
		elif tex:
			game._draw_texture_contain(tex, rect.grow(-5.0), Color(1, 1, 1, alpha))
		else:
			game.draw_rect(rect.grow(-9.0), Color(accent.r, accent.g, accent.b, 0.32 * alpha), true)
		if is_drop_mode_reward:
			var owner_color: Color = drop.get("owner_color", Color(0.18, 0.92, 1.0))
			var owner_name := String(drop.get("owner_name", "JOGADOR"))
			var arrow_tip: Vector2 = p + Vector2(0.0, -38.0 + bob)
			var arrow := PackedVector2Array([arrow_tip, arrow_tip + Vector2(-7.0, -10.0), arrow_tip + Vector2(7.0, -10.0)])
			game.draw_colored_polygon(arrow, Color(owner_color.r, owner_color.g, owner_color.b, alpha))
			game._draw_centered(owner_name, p + Vector2(0.0, -58.0 + bob), 12, Color(owner_color.r, owner_color.g, owner_color.b, alpha))
			game._draw_centered("SEU ITEM" if game._reward_owned_by_local(drop) else "RESERVADA", p + Vector2(0, 42 + bob), 10, Color(owner_color.r, owner_color.g, owner_color.b, 0.9 * alpha))
		else:
			game._draw_centered("ITEM", p + Vector2(0, 42 + bob), 10, Color(0.88, 0.96, 1.0, 0.86 * alpha))


static func _draw_arauto_evolution_fragment(game: Node2D, camera: Vector2) -> void :
	if game.is_multiplayer:
		for fragment in game.arauto_evolution_fragments:
			var fragment_id = String(fragment.get("fragment_id", ""))
			if game._reward_owned_by_local(fragment) and not game.net_collected_fragment_ids.has(fragment_id):
				game._draw_arauto_evolution_fragment_item(fragment, camera)
		return
	if not game.arauto_evolution_fragment.is_empty():
		game._draw_arauto_evolution_fragment_item(game.arauto_evolution_fragment, camera)


static func _draw_arauto_evolution_fragment_item(game: Node2D, fragment: Dictionary, camera: Vector2) -> void :
	var pos = Vector2(fragment.get("pos", game.player_pos)) - camera
	var pulse_t = float(fragment.get("pulse", 0.0))
	var age = float(fragment.get("life", 0.0))
	var pulse = 0.5 + 0.5 * sin(pulse_t)
	var hover = sin(age * 2.3) * 7.0
	pos.y += hover
	var accent = game._manifestation_color()
	var outer_r = 34.0 + pulse * 9.0
	game.draw_circle(pos, outer_r * 1.28, Color(0.06, 0.0, 0.12, 0.3))
	game.draw_circle(pos, outer_r, Color(accent.r, accent.g, accent.b, 0.16 + pulse * 0.08))
	game.draw_arc(pos, outer_r + 10.0, pulse_t, pulse_t + PI * 1.45, 64, Color(accent.r, accent.g, accent.b, 0.92), 3.0)
	game.draw_arc(pos, outer_r * 0.72, - pulse_t * 0.8, - pulse_t * 0.8 + PI * 1.65, 56, Color(0.24, 0.94, 1.0, 0.82), 2.0)
	for i in range(5):
		var ang = pulse_t * 1.4 + float(i) * TAU / 5.0
		var shard = pos + Vector2.from_angle(ang) * (outer_r + 9.0)
		var sz = 6.0 + float(i % 2) * 2.0
		var points = PackedVector2Array([
			shard + Vector2(0, - sz), 
			shard + Vector2(sz * 0.58, 0), 
			shard + Vector2(0, sz), 
			shard + Vector2( - sz * 0.58, 0)
		])
		game.draw_polygon(points, PackedColorArray([Color(0.9, 0.96, 1.0, 0.86)]))
		game.draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]), Color(accent.r, accent.g, accent.b, 0.78), 1.4, true)
	game.draw_circle(pos, 13.0 + pulse * 3.0, Color(0.94, 0.9, 1.0, 0.95))
	game._draw_centered("EVOLUCAO", pos + Vector2(0, 58.0), 11, Color(0.9, 0.96, 1.0, 0.92))


static func _draw_arauto(game: Node2D, camera: Vector2) -> void :
	game._draw_arauto_vfx(camera)
	if not game._arauto_active():
		return
	if game._arauto_is_aguilhao():
		game._draw_aguilhao_arauto(camera)
		return
	var pos = Vector2(game.arauto["pos"]) - camera
	var world_pos = Vector2(game.arauto["pos"])
	var phase = float(game.arauto.get("anim", 0.0))
	var entry_ratio: float = 1.0 - clamp(float(game.arauto.get("entry_timer", 0.0)) / game.ARAUTO_ENTRY_TIME, 0.0, 1.0)
	for enemy in game.enemies:
		if bool(enemy.get("eco_vinculado", false)):
			var ep = Vector2(enemy["pos"]) - camera
			var pulse = 0.35 + sin(game.time_alive * 5.0 + int(enemy["uid"]) * 0.01) * 0.1
			game.draw_line(pos, ep, Color(0.42, 0.78, 1.0, pulse), 2.0, true)
			game.draw_arc(ep, game._enemy_radius(enemy) + 9.0, phase * 1.8, phase * 1.8 + PI * 1.35, 24, Color(0.62, 0.92, 1.0, 0.72), 2.0)
	if bool(game.arauto.get("gaze_active", false)):
		var origin = game._arauto_eye_pos() - camera
		var target = Vector2(game.arauto.get("gaze_target", world_pos)) - camera
		var charge: float = game.ARAUTO_GAZE_CHARGE_PHASE2 if bool(game.arauto.get("phase2", false)) else game.ARAUTO_GAZE_CHARGE
		var ratio: float = clamp(float(game.arauto.get("gaze_age", 0.0)) / max(0.01, charge), 0.0, 1.0)
		var c = Color(1.0, 0.22, 0.78, 0.22 + ratio * 0.52)
		game.draw_line(origin, target, Color(c.r, c.g, c.b, 0.28), 12.0 + ratio * 8.0, true)
		game.draw_line(origin, target, Color(1.0, 0.78, 1.0, 0.82), 2.0 + ratio * 2.0, true)
		game.draw_arc(target, 42.0 + ratio * 16.0, 0.0, TAU, 42, Color(1.0, 0.22, 0.78, 0.82), 3.0)
	if bool(game.arauto.get("silence_active", false)):
		var target = Vector2(game.arauto.get("silence_target", world_pos)) - camera
		var charge: float = game.ARAUTO_SILENCE_WARNING * (0.82 if bool(game.arauto.get("phase2", false)) else 1.0)
		var ratio: float = clamp(float(game.arauto.get("silence_age", 0.0)) / max(0.01, charge), 0.0, 1.0)
		var radius: float = game.ARAUTO_SILENCE_RADIUS * (1.14 if bool(game.arauto.get("phase2", false)) else 1.0)
		game.draw_circle(target, radius, Color(0.18, 0.78, 1.0, 0.1 + ratio * 0.08))
		game.draw_arc(target, radius + ratio * 10.0, - PI * 0.5, TAU * ratio - PI * 0.5, 42, Color(0.66, 0.94, 1.0, 0.72), 3.0)
		game.draw_arc(target, radius * 0.55 + sin(game.time_alive * 12.0) * 4.0, 0.0, TAU, 32, Color(0.36, 0.84, 1.0, 0.42), 2.0)
	var tex = game._arauto_texture()
	var draw_size: Vector2 = game.ARAUTO_SIZE * (0.82 + entry_ratio * 0.18)
	var modulate = Color(0.88, 0.82, 1.0, 0.35 + entry_ratio * 0.65)
	if bool(game.arauto.get("phase2", false)):
		modulate = modulate.lerp(Color(1.0, 0.5, 0.92, modulate.a), 0.35 + 0.18 * sin(game.time_alive * 7.0))
	game._draw_dynamic_shadow_fit(tex, pos + Vector2(0, 14), draw_size, float(game.arauto.get("facing", 1.0)) < 0.0, true, 0.38 * entry_ratio)
	if tex:
		game._draw_entity_fit_flipped(tex, pos, draw_size, float(game.arauto.get("facing", 1.0)) < 0.0, modulate, true)
	else:
		game._draw_arauto_fallback(pos, draw_size, modulate)
	var eye = game._arauto_eye_pos() - camera
	game.draw_circle(eye, 9.0, Color(0.02, 0.0, 0.08, 0.92))
	game.draw_circle(eye, 4.0 + sin(game.time_alive * 8.0) * 1.2, Color(0.92, 0.26, 1.0, 0.95))
	game.draw_arc(pos + Vector2(0, 28), 68.0 + sin(game.time_alive * 3.2) * 5.0, phase, phase + PI * 1.65, 48, Color(0.48, 0.72, 1.0, 0.65), 2.0)
	if game._attack_target_is_arauto():
		game._draw_attack_target_marker(pos + Vector2(0, 44), 65.0, game.locked_target_kind == "arauto")
	var hp_ratio: float = float(game.arauto["hp"]) / max(1.0, float(game.arauto["max_hp"]))
	game._draw_bar(pos + Vector2(-74, -86), 148.0, hp_ratio, Color(0.66, 0.24, 1.0))
	RTLaceranteExecutionVfx.draw_arauto_stacks(game, pos + Vector2(-74, -86))
	var echo_count = game._count_arauto_echoes()
	var protect = int(min(game.ARAUTO_MAX_DAMAGE_REDUCTION, float(echo_count) * game.ARAUTO_ECHO_DAMAGE_REDUCTION) * 100.0)
	game._draw_centered("ARAUTO", pos + Vector2(0, -110), 16, Color(0.78, 0.92, 1.0))
	game._draw_centered("ECOS %d  PROTECAO %d%%" % [echo_count, protect], pos + Vector2(0, -62), 11, Color(0.64, 0.88, 1.0, 0.94))


static func _draw_arauto_vfx(game: Node2D, camera: Vector2) -> void :
	for ray in game.arauto_rays:
		var alpha: float = clamp(float(ray.get("life", 0.0)) / max(0.01, float(ray.get("max", 0.42))), 0.0, 1.0)
		var a = Vector2(ray.get("a", game.player_pos)) - camera
		var b = Vector2(ray.get("b", game.player_pos)) - camera
		var blocked = bool(ray.get("blocked", false))
		var c = Color(0.48, 0.92, 1.0, 0.55 * alpha) if blocked else Color(1.0, 0.18, 0.72, 0.62 * alpha)
		game.draw_line(a, b, Color(c.r, c.g, c.b, 0.18 * alpha), 18.0 * alpha, true)
		game.draw_line(a, b, c, 4.0 * alpha, true)
	for fx in game.arauto_echo_breaks:
		var alpha: float = clamp(float(fx.get("life", 0.0)) / max(0.01, float(fx.get("max", 0.5))), 0.0, 1.0)
		var p = Vector2(fx.get("pos", game.player_pos)) - camera
		var fx_color: Color = fx.get("color", Color(0.58, 0.92, 1.0))
		for i in range(8):
			var ang: float = float(i) * TAU / 8.0 + float(fx.get("phase", 0.0)) + game.time_alive * 1.4
			game.draw_line(p, p + Vector2.from_angle(ang) * (18.0 + 34.0 * (1.0 - alpha)), Color(fx_color.r, fx_color.g, fx_color.b, 0.58 * alpha), 2.0)


static func _draw_aguilhao_arauto(game: Node2D, camera: Vector2) -> void :
	var pos = Vector2(game.arauto["pos"]) - camera
	var world_pos = Vector2(game.arauto["pos"])
	var phase = float(game.arauto.get("anim", 0.0))
	var entry_ratio: float = 1.0 - clamp(float(game.arauto.get("entry_timer", 0.0)) / game.ARAUTO_ENTRY_TIME, 0.0, 1.0)
	for enemy in game.enemies:
		if bool(enemy.get("aguilhao_nodule", false)):
			var ep = Vector2(enemy["pos"]) - camera
			var pulse = 0.26 + sin(game.time_alive * 5.8 + float(enemy.get("phase", 0.0))) * 0.08
			game.draw_line(pos, ep, Color(0.46, 1.0, 0.18, pulse), 3.0, true)
			game.draw_arc(ep, game._enemy_radius(enemy) + 12.0, - phase * 1.4, TAU - phase * 1.4, 36, Color(0.62, 1.0, 0.24, 0.62), 2.2)
	var state = String(game.arauto.get("state", "idle"))
	if state == "charge_windup":
		var dir = Vector2(game.arauto.get("charge_dir", Vector2.RIGHT)).normalized()
		var end = world_pos + dir * 780.0
		var leg: int = int(game.arauto.get("charge_leg", 1))
		var windup: float = game.AGUILHAO_CHARGE_CHAIN_WINDUP if leg > 1 else game.AGUILHAO_CHARGE_WINDUP_PHASE2 if bool(game.arauto.get("phase2", false)) else game.AGUILHAO_CHARGE_WINDUP
		var ratio: float = 1.0 - clamp(float(game.arauto.get("state_timer", 0.0)) / windup, 0.0, 1.0)
		var lane_color: Color = Color(1.0, 0.78, 0.18, 0.82) if leg > 1 else Color(0.86, 1.0, 0.38, 0.76)
		game.draw_line(pos, end - camera, Color(0.38, 1.0, 0.12, 0.18 + ratio * 0.32), 26.0, true)
		game.draw_line(pos, end - camera, lane_color, 3.0 + ratio * 3.0, true)
		game.draw_arc(end - camera, game.AGUILHAO_CHARGE_HIT_WIDTH + ratio * 10.0, 0.0, TAU, 36, lane_color, 2.0)
		for barb_index in range(5):
			var barb_pos: Vector2 = pos.lerp(end - camera, 0.2 + float(barb_index) * 0.15)
			var side: Vector2 = dir.orthogonal() * (10.0 + ratio * 7.0)
			game.draw_line(barb_pos - side, barb_pos + side, Color(lane_color.r, lane_color.g, lane_color.b, 0.42), 1.5, true)
	elif state == "pulse":
		var stage = int(game.arauto.get("pulse_stage", 0))
		var warn = game.AGUILHAO_PULSE_WARNING if stage == 0 else game.AGUILHAO_PULSE_PHASE2_DELAY
		var ratio: float = 1.0 - clamp(float(game.arauto.get("state_timer", 0.0)) / maxf(0.01, warn), 0.0, 1.0)
		var radius = game.AGUILHAO_PULSE_RADIUS * (1.22 if bool(game.arauto.get("phase2", false)) and stage > 0 else 1.0)
		for target_value in Array(game.arauto.get("pulse_targets", [])):
			var target: Dictionary = target_value if target_value is Dictionary else {"pos": Vector2(target_value)}
			var target_pos: Vector2 = Vector2(target.get("pos", world_pos)) - camera
			game.draw_line(pos, target_pos, Color(0.52, 1.0, 0.18, 0.16 + ratio * 0.18), 2.0, true)
			game.draw_circle(target_pos, radius, Color(0.26, 1.0, 0.1, 0.06 + ratio * 0.08))
			game.draw_arc(target_pos, radius + ratio * 12.0, - PI * 0.5, TAU * ratio - PI * 0.5, 54, Color(0.7, 1.0, 0.22, 0.72), 3.0)
			game.draw_arc(target_pos, 24.0 + ratio * 8.0, game.time_alive * 2.2, game.time_alive * 2.2 + PI * 1.45, 28, Color(1.0, 0.86, 0.28, 0.74), 2.0)
	elif state == "seed":
		for spot_value in Array(game.arauto.get("seed_spots", [])):
			var spot: Vector2 = Vector2(spot_value.get("pos", world_pos)) if spot_value is Dictionary else Vector2(spot_value)
			var sp = spot - camera
			var ratio: float = 1.0 - clamp(float(game.arauto.get("state_timer", 0.0)) / game.AGUILHAO_SEED_WARNING, 0.0, 1.0)
			game.draw_circle(sp, 26.0 + ratio * 12.0, Color(0.36, 1.0, 0.12, 0.1))
			game.draw_arc(sp, 34.0, - game.time_alive * 2.0, TAU - game.time_alive * 2.0, 36, Color(0.74, 1.0, 0.24, 0.58), 2.2)
			for thorn in range(6):
				var thorn_dir: Vector2 = Vector2.from_angle(float(thorn) * TAU / 6.0 + game.time_alive * 0.4)
				game.draw_line(sp + thorn_dir * 25.0, sp + thorn_dir * (37.0 + ratio * 7.0), Color(0.82, 1.0, 0.28, 0.62), 2.0)
	var tex = game._arauto_texture()
	var draw_size: Vector2 = game.AGUILHAO_SIZE * (0.82 + entry_ratio * 0.18)
	var modulate = Color(0.82, 1.0, 0.64, 0.35 + entry_ratio * 0.65)
	if bool(game.arauto.get("phase2", false)):
		modulate = modulate.lerp(Color(0.56, 1.0, 0.18, modulate.a), 0.34 + 0.2 * sin(game.time_alive * 7.0))
	if float(game.arauto.get("aguilhao_vulnerable", 0.0)) > 0.0:
		modulate = modulate.lerp(Color(1.0, 0.88, 0.24, modulate.a), 0.48)
	game._draw_dynamic_shadow_fit(tex, pos + Vector2(0, 18), draw_size, float(game.arauto.get("facing", 1.0)) < 0.0, true, 0.42 * entry_ratio)
	if tex:
		game._draw_entity_fit_flipped(tex, pos, draw_size, float(game.arauto.get("facing", 1.0)) < 0.0, modulate, true)
	else:
		game._draw_arauto_fallback(pos, draw_size, modulate)
	game.draw_circle(pos + Vector2(14.0 * float(game.arauto.get("facing", 1.0)), -10), 12.0 + sin(game.time_alive * 6.0) * 2.5, Color(0.46, 1.0, 0.12, 0.34))
	game.draw_arc(pos + Vector2(0, 30), 82.0 + sin(game.time_alive * 3.4) * 5.0, phase, phase + PI * 1.45, 52, Color(0.46, 1.0, 0.18, 0.58), 2.0)
	if game._attack_target_is_arauto():
		game._draw_attack_target_marker(pos + Vector2(0, 34), 72.0, game.locked_target_kind == "arauto")
	var hp_ratio: float = float(game.arauto["hp"]) / max(1.0, float(game.arauto["max_hp"]))
	game._draw_bar(pos + Vector2(-84, -72), 168.0, hp_ratio, Color(0.44, 1.0, 0.2))
	RTLaceranteExecutionVfx.draw_arauto_stacks(game, pos + Vector2(-84, -72))
	var nodes = game._count_aguilhao_nodules()
	var protect = int(min(game.AGUILHAO_MAX_NODE_REDUCTION, float(nodes) * game.AGUILHAO_NODE_DAMAGE_REDUCTION) * 100.0)
	game._draw_centered("AGUILHAO", pos + Vector2(0, -96), 16, Color(0.78, 1.0, 0.46))
	game._draw_centered("NODULOS %d  PROTECAO %d%%" % [nodes, protect], pos + Vector2(0, -47), 11, Color(0.68, 1.0, 0.32, 0.94))


static func _draw_parasite_spit_zones(game: Node2D, camera: Vector2) -> void :
	for zone in game.parasite_spit_zones:
		var state = String(zone.get("state", "flying"))
		var phase = float(zone.get("phase", 0.0))
		if state == "flying":
			var progress = clamp(float(zone.get("age", 0.0)) / max(0.01, float(zone.get("travel", game.PARASITE_SPIT_TRAVEL))), 0.0, 1.0)
			var world_pos = Vector2(zone["origin"]).lerp(Vector2(zone["target"]), progress) + Vector2(0, - sin(progress * PI) * 92.0)
			var pos = world_pos - camera
			game.draw_circle(pos, 21.0, Color(0.18, 0.3, 0.05, 0.3))
			for worm_index in range(4):
				var angle = phase + progress * 10.0 + worm_index * TAU / 4.0
				game._draw_parasite_worm(pos + Vector2.from_angle(angle) * 13.0, angle + PI * 0.5, 0.62, game.time_alive * 8.0 + worm_index, 0.96)
			var shadow = Vector2(zone["origin"]).lerp(Vector2(zone["target"]), progress) - camera
			game.draw_set_transform(shadow, 0.0, Vector2(1.0, 0.34))
			game.draw_circle(Vector2.ZERO, 20.0 + progress * 10.0, Color(0.05, 0.04, 0.02, 0.28))
			game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			continue
		var center = Vector2(zone["target"]) - camera
		var fade = clamp(float(zone.get("life", 0.0)) / max(0.01, float(zone.get("max", game.PARASITE_SPIT_DURATION))), 0.0, 1.0)
		var pulse = 0.5 + 0.5 * sin(game.time_alive * 5.5 + phase)
		game.draw_circle(center, game.PARASITE_SPIT_RADIUS, Color(0.22, 0.34, 0.05, 0.1 * fade))
		game.draw_arc(center, game.PARASITE_SPIT_RADIUS + pulse * 5.0, 0.0, TAU, 56, Color(0.58, 0.88, 0.18, 0.54 * fade), 2.4)
		game.draw_arc(center, game.PARASITE_SPIT_RADIUS * 0.72, game.time_alive * 0.35, game.time_alive * 0.35 + PI * 1.55, 40, Color(0.78, 1.0, 0.32, 0.28 * fade), 1.2)
		for crack_index in range(11):
			var angle = phase + crack_index * TAU / 11.0
			var start = center + Vector2.from_angle(angle) * (24.0 + (crack_index % 3) * 13.0)
			var finish = center + Vector2.from_angle(angle + sin(crack_index * 2.4) * 0.1) * (72.0 + (crack_index % 4) * 14.0)
			game.draw_line(start, finish, Color(0.1, 0.075, 0.025, 0.58 * fade), 2.0)
		for worm_index in range(7):
			var angle = game.time_alive * (0.34 + worm_index * 0.015) + phase + worm_index * TAU / 7.0
			var radius = game.PARASITE_SPIT_RADIUS * (0.25 + 0.55 * float((worm_index % 3) + 1) / 3.0)
			var worm_pos = center + Vector2.from_angle(angle) * radius
			game._draw_parasite_worm(worm_pos, angle + PI * 0.58, 0.46 + (worm_index % 2) * 0.1, game.time_alive * 5.0 + worm_index, fade)


static func _draw_miasma_eel_relocation_path(game: Node2D, enemy: Dictionary, camera: Vector2) -> void :
	var progress = clampf(float(enemy.get("eel_relocating", 0.0)), 0.0, 1.0)
	if progress <= 0.0:
		return
	var from = Vector2(enemy.get("eel_relocate_from", enemy.get("pos", Vector2.ZERO)))
	var to = Vector2(enemy.get("eel_relocate_to", enemy.get("pos", Vector2.ZERO)))
	var bend = float(enemy.get("eel_relocate_bend", 0.0))
	var phase = float(enemy.get("eel_relocate_phase", 0.0))
	var head = game._parasite_curve_point(from, to, progress, bend) - camera
	var before = game._parasite_curve_point(from, to, maxf(0.0, progress - 0.025), bend) - camera
	var move_dir = (head - before).normalized()
	if move_dir.length() <= 0.05:
		move_dir = (to - from).normalized()
	var side = move_dir.orthogonal()
	var trail = PackedVector2Array()
	var samples = 9
	for i in range(samples):
		var back = minf(100.0, float(i) * 13.5)
		var t = maxf(0.0, progress - back / maxf(1.0, from.distance_to(to)))
		var base = game._parasite_curve_point(from, to, t, bend) - camera
		var wobble = sin(game.time_alive * 7.0 + phase + float(i) * 0.9) * (8.0 - float(i) * 0.45)
		trail.append(base + side * wobble)
	if trail.size() >= 2:
		game.draw_polyline(trail, Color(0.055, 0.06, 0.05, 0.62), 18.0, true)
		game.draw_polyline(trail, Color(0.42, 0.43, 0.35, 0.72), 8.0, true)
		game.draw_polyline(trail, Color(0.22, 0.78, 0.18, 0.2), 2.2, true)
	for i in range(18):
		var drift = fposmod(game.time_alive * (0.4 + float(i % 5) * 0.03) + phase + float(i) * 0.137, 1.0)
		var back = drift * 104.0
		var t = maxf(0.0, progress - back / maxf(1.0, from.distance_to(to)))
		var center = game._parasite_curve_point(from, to, t, bend) - camera
		var scatter = side * sin(phase + float(i) * 1.73) * (3.0 + fposmod(float(i) * 7.31 + phase, 16.0))
		var lift = Vector2(0, -1) * sin(drift * PI) * (2.0 + fposmod(float(i) * 3.17 + phase, 6.0))
		var alpha = (1.0 - drift) * 0.46
		var color = Color(0.38, 0.4, 0.33, alpha) if i % 3 != 0 else Color(0.3, 0.8, 0.18, alpha * 0.72)
		game.draw_circle(center + scatter + lift, 1.6 + fposmod(float(i) * 1.11 + phase, 3.2), color)
	game.draw_circle(head, 25.0, Color(0.1, 0.12, 0.09, 0.48))
	game.draw_circle(head + move_dir * 7.0, 15.0, Color(0.46, 0.48, 0.38, 0.58))
	game.draw_arc(head, 24.0, phase + game.time_alive * 2.2, phase + game.time_alive * 2.2 + PI * 1.3, 24, Color(0.54, 0.8, 0.28, 0.44), 2.2)


static func _draw_sanguessuga_state(game: Node2D, enemy: Dictionary, camera: Vector2) -> void :
	var state = String(enemy.get("leech_state", game.SANGUESSUGA_STATE_DORMANT))
	var center = Vector2(enemy.get("pos", Vector2.ZERO)) - camera
	match state:
		game.SANGUESSUGA_STATE_FALL_WARNING:
			var p = 1.0 - clampf(float(enemy.get("leech_timer", 0.0)) / game.SANGUESSUGA_FALL_WARNING_TIME, 0.0, 1.0)
			game.draw_circle(center, 28.0 + p * 9.0, Color(0.68, 1.0, 0.2, 0.12 + p * 0.12))
			game.draw_arc(center, 30.0 + p * 10.0, - game.time_alive * 2.0, TAU - game.time_alive * 2.0, 38, Color(0.78, 1.0, 0.24, 0.62), 2.0)
		game.SANGUESSUGA_STATE_FALLING:
			var p = clampf(1.0 - float(enemy.get("leech_timer", 0.0)) / maxf(0.01, float(enemy.get("leech_fall_duration", game.SANGUESSUGA_FALL_TIME_MAX))), 0.0, 1.0)
			game.draw_line(center + Vector2(0, -150.0 * (1.0 - p)), center, Color(0.58, 1.0, 0.18, 0.36), 3.0, true)
		game.SANGUESSUGA_STATE_DORMANT:
			var life = float(enemy.get("leech_life", game.SANGUESSUGA_DORMANT_TIME))
			var fade = clampf(life / 3.0, 0.28, 1.0) if life <= 3.0 else 1.0
			game.draw_circle(center, game.SANGUESSUGA_DETECTION_RADIUS, Color(0.28, 1.0, 0.18, 0.012 * fade))
			game.draw_arc(center, game.SANGUESSUGA_DETECTION_RADIUS + sin(game.time_alive * 4.4 + float(enemy.get("phase", 0.0))) * 4.0, - game.time_alive * 0.6, TAU - game.time_alive * 0.6, 72, Color(0.58, 1.0, 0.2, 0.07 * fade), 1.0)
		game.SANGUESSUGA_STATE_TRIGGERED:
			game.draw_circle(center, 38.0 + sin(game.time_alive * 18.0) * 4.0, Color(1.0, 0.18, 0.16, 0.2))
			game.draw_arc(center, 42.0, - game.time_alive * 4.0, TAU - game.time_alive * 4.0, 42, Color(1.0, 0.42, 0.18, 0.78), 2.4)
		game.SANGUESSUGA_STATE_LEAPING:
			var from = Vector2(enemy.get("leech_leap_from", enemy.get("pos", Vector2.ZERO))) - camera
			game.draw_line(from, center, Color(0.68, 1.0, 0.18, 0.44), 4.0, true)


static func _draw_parasite_marks(game: Node2D, camera: Vector2) -> void :
	for enemy in game.enemies:
		var mark_time = float(enemy.get("parasite_mark_time", 0.0))
		if mark_time <= 0.0 or float(enemy.get("hp", 0.0)) <= 0.0:
			continue
		game._draw_parasite_host(Vector2(enemy["pos"]) - camera, 30.0, int(enemy.get("seeds", 1)), int(enemy["uid"]), mark_time)
	if game.boss_active and game.boss_hp > 0.0 and game.boss_parasite_mark_time > 0.0:
		game._draw_parasite_host(game.boss_pos - camera, 78.0, max(3, game.boss_parasite_seeds), -9173, game.boss_parasite_mark_time)
	if game._arauto_active() and float(game.arauto.get("parasite_mark_time", 0.0)) > 0.0:
		game._draw_parasite_host(Vector2(game.arauto["pos"]) - camera, 58.0, max(2, int(game.arauto.get("seeds", 1))), -8121, float(game.arauto.get("parasite_mark_time", 0.0)))


static func _draw_parasite_host(game: Node2D, center: Vector2, radius: float, seeds: int, uid: int, mark_time: float) -> void :
	var pulse = 0.5 + 0.5 * sin(game.time_alive * 7.0 + uid * 0.013)
	var fade = clamp(mark_time / game.PARASITE_MARK_DURATION, 0.0, 1.0)
	game.draw_circle(center, radius * 0.82, Color(0.12, 0.22, 0.04, 0.07 + pulse * 0.04))
	for vein_index in range(5):
		var vein_angle = game.time_alive * 0.16 + uid * 0.007 + vein_index * TAU / 5.0
		var inner = center + Vector2.from_angle(vein_angle + sin(game.time_alive * 2.0 + vein_index) * 0.12) * radius * 0.34
		var outer = center + Vector2.from_angle(vein_angle) * radius * (0.78 + pulse * 0.1)
		game.draw_line(inner, outer, Color(0.36, 0.68, 0.12, 0.34 * fade), 3.4)
		game.draw_line(inner, outer, Color(0.76, 1.0, 0.32, 0.54 * fade), 1.0)
	var worm_count = clamp(seeds + 1, 3, 6)
	for worm_index in range(worm_count):
		var angle = game.time_alive * (0.72 + worm_index * 0.035) + worm_index * TAU / worm_count + uid * 0.001
		var orbit = radius * (0.7 + 0.13 * sin(game.time_alive * 2.7 + worm_index))
		var worm_pos = center + Vector2.from_angle(angle) * orbit
		game._draw_parasite_worm(worm_pos, angle + PI * 0.56, 0.72 + (worm_index % 3) * 0.1, game.time_alive * 5.0 + worm_index, fade)
	for drop_index in range(3):
		var cycle = fposmod(game.time_alive * (0.58 + drop_index * 0.08) + drop_index * 0.31 + abs(uid) * 0.0007, 1.0)
		var drop_alpha = sin(cycle * PI) * fade
		var x = center.x + sin(uid * 0.017 + drop_index * 2.1) * radius * 0.52
		var start_y = center.y + radius * 0.34
		var larva_pos = Vector2(x + sin(cycle * 8.0 + drop_index) * 3.0, start_y + cycle * (radius * 0.82 + 24.0))
		game.draw_line(Vector2(x, start_y - 3.0), larva_pos, Color(0.42, 0.7, 0.16, 0.18 * drop_alpha), 1.0)
		game._draw_parasite_larva_drop(larva_pos, 0.62 + drop_index * 0.08, drop_alpha)


static func _draw_parasite_worm(game: Node2D, origin: Vector2, angle: float, scale: float, phase: float, alpha: = 1.0) -> void :
	var points = PackedVector2Array()
	var segments = 8
	for segment in range(segments):
		var along = (float(segment) / float(segments - 1) - 0.5) * 30.0 * scale
		var local = Vector2(along, sin(phase + segment * 0.92) * 4.2 * scale)
		points.append(origin + local.rotated(angle))
	if points.size() < 2:
		return
	game.draw_polyline(points, Color(0.035, 0.055, 0.018, 0.92 * alpha), 9.0 * scale, true)
	game.draw_polyline(points, Color(0.42, 0.68, 0.15, 0.96 * alpha), 6.0 * scale, true)
	game.draw_polyline(points, Color(0.78, 0.96, 0.32, 0.46 * alpha), 1.4 * scale, true)
	for segment in range(1, segments - 1):
		var segment_radius = (2.4 + (segment % 2) * 0.7) * scale
		game.draw_circle(points[segment], segment_radius, Color(0.54, 0.78, 0.2, 0.88 * alpha))
	var head = points[points.size() - 1]
	var head_dir = (head - points[points.size() - 2]).normalized()
	var side = head_dir.orthogonal()
	game.draw_circle(head, 5.4 * scale, Color(0.2, 0.32, 0.08, 0.96 * alpha))
	game.draw_circle(head + head_dir * 1.4 * scale, 3.8 * scale, Color(0.62, 0.84, 0.22, 0.96 * alpha))
	game.draw_circle(head + side * 2.1 * scale, 0.85 * scale, Color(1.0, 0.76, 0.18, alpha))
	game.draw_circle(head - side * 2.1 * scale, 0.85 * scale, Color(1.0, 0.76, 0.18, alpha))
	game.draw_line(head + head_dir * 3.0 * scale, head + head_dir * 7.0 * scale + side * 3.0 * scale, Color(0.92, 0.92, 0.48, 0.92 * alpha), 1.4 * scale)
	game.draw_line(head + head_dir * 3.0 * scale, head + head_dir * 7.0 * scale - side * 3.0 * scale, Color(0.92, 0.92, 0.48, 0.92 * alpha), 1.4 * scale)


static func _draw_necro_aliado_health_bar(game: Node2D, pos: Vector2, width: float, ratio: float, alpha: float) -> void :
	var height = 6.0
	var rect = Rect2(pos, Vector2(width, height))
	game.draw_rect(rect.grow(1.5), Color(0.02, 0.08, 0.12, 0.85 * alpha), true)
	game.draw_rect(rect, Color(0.04, 0.16, 0.22, 0.9 * alpha), true)
	if ratio > 0.0:
		var fill_rect = Rect2(pos, Vector2(width * clampf(ratio, 0.0, 1.0), height))
		game.draw_rect(fill_rect, Color(0.22, 0.92, 0.62, 0.95 * alpha), true)
	game.draw_rect(rect, Color(0.42, 0.96, 1.0, 0.85 * alpha), false, 1.2)


static func _draw_manifest_evolution_fields(game: Node2D, camera: Vector2) -> void :
	if not game.MANIFEST_EVOLUTIONS_ENABLED:
		return
	if game.manifest_evolution_state.is_empty():
		return
	if game.manifestation_key == "prismatica":
		PrismaticaEvolution.draw(game, camera)
	for field in Array(game.manifest_evolution_state.get("fields", [])):
		if game.manifestation_key == "gravitante":
			Gravity.field(game, field, camera)
			continue
		var center = Vector2(field.get("pos", game.player_pos)) - camera
		var radius = float(field.get("radius", 150.0))
		var max_life = maxf(0.01, float(field.get("max", 1.0)))
		var alpha = clampf(float(field.get("life", 0.0)) / max_life, 0.0, 1.0)
		var color: Color = field.get("color", game._manifestation_color())
		game.draw_circle(center, radius, Color(color.r, color.g, color.b, 0.06 * alpha))
		game.draw_arc(center, radius, 0.0, TAU, 96, Color(color.r, color.g, color.b, 0.42 * alpha), 3.0)
		game.draw_arc(center, radius * (0.68 + 0.06 * sin(game.time_alive * 6.0)), 0.0, TAU, 72, Color(1.0, 1.0, 1.0, 0.16 * alpha), 1.5)


static func _draw_manifestation_secondaries(game: Node2D, camera: Vector2) -> void :
	for secondary in game.manifestation_secondaries:
		match String(secondary.get("kind", "")):
			"eletrica":
				game._draw_secondary_eletrica(secondary, camera)
			"lacerante":
				game._draw_secondary_lacerante(secondary, camera)
			"prismatica":
				game._draw_secondary_prismatica(secondary, camera)
			"parasitica":
				game._draw_secondary_parasitica(secondary, camera)
			"gravitante":
				pass # Drawn after entities so the horizon occludes captured matter.


static func _draw_eletrica_kinetic_wave_at(game: Node2D, pos_world: Vector2, direction: Vector2, age: float, phase: float, camera: Vector2, alpha: float) -> void :
	var dir = direction.normalized()
	if dir.length() <= 0.01:
		dir = Vector2.RIGHT
	var side = dir.orthogonal()
	var pos = pos_world - camera
	var pulse = 0.5 + 0.5 * sin(age * 22.0 + phase)
	game.draw_circle(pos, game.ELETRICA_WAVE_RADIUS * 1.42, Color(0.08, 0.7, 1.0, 0.055 * alpha))
	game.draw_circle(pos, game.ELETRICA_WAVE_RADIUS * 0.78, Color(0.56, 0.96, 1.0, 0.105 * alpha))
	game.draw_circle(pos, game.ELETRICA_WAVE_RADIUS * 0.4, Color(0.88, 1.0, 1.0, 0.28 * alpha))
	for arc_index in range(3):
		var radius = game.ELETRICA_WAVE_RADIUS * (0.42 + arc_index * 0.13) + pulse * 5.0
		var start = age * (5.0 + arc_index) + arc_index * TAU / 3.0
		game.draw_arc(pos, radius, start, start + PI * 1.45, 38, Color(0.56, 0.96, 1.0, (0.62 - arc_index * 0.12) * alpha), 2.0)
	var core_a = pos - dir * 28.0 + side * sin(age * 19.0 + phase) * 7.0
	var core_b = pos - dir * 4.0 - side * sin(age * 26.0 + phase) * 8.0
	var core_c = pos + dir * 24.0
	game.draw_polyline(PackedVector2Array([core_a, core_b, core_c]), Color(0.86, 0.28, 1.0, 0.46 * alpha), 11.0, true)
	game.draw_polyline(PackedVector2Array([core_a, core_b, core_c]), Color(0.74, 1.0, 1.0, 0.9 * alpha), 4.0, true)
	for spark_index in range(5):
		var spark_angle = phase + age * 9.0 + spark_index * TAU / 5.0
		var inner = pos + Vector2.from_angle(spark_angle) * (game.ELETRICA_WAVE_RADIUS * 0.28)
		var outer = pos + Vector2.from_angle(spark_angle + sin(age * 7.0 + spark_index) * 0.12) * (game.ELETRICA_WAVE_RADIUS * (0.7 + pulse * 0.18))
		game.draw_line(inner, outer, Color(0.74, 1.0, 1.0, 0.34 * alpha), 1.4)


static func _draw_eletrica_chains(game: Node2D, camera: Vector2) -> void :
	for chain in game.eletrica_chains:
		var age = float(chain.get("age", 0.0))
		var life = float(chain.get("life", 0.0))
		var max_life = maxf(0.01, float(chain.get("max", game.ELETRICA_WAVE_CHAIN_DURATION)))
		var alpha = clampf(life / max_life, 0.0, 1.0)
		var reached_depth = int(floor(age / game.ELETRICA_WAVE_CHAIN_LEVEL_DELAY))
		var seed = int(chain.get("seed", 0))
		var origin_fallback = Vector2(chain.get("origin_pos", Vector2.ZERO))
		for link in Array(chain.get("links", [])):
			var depth = int(link.get("depth", 0))
			if depth > reached_depth:
				continue
			var a_uid = int(link.get("a", -1))
			var b_uid = int(link.get("b", -1))
			var a_pos = game._eletrica_chain_entity_pos(a_uid, origin_fallback)
			var b_pos = game._eletrica_chain_entity_pos(b_uid, a_pos)
			if a_pos == Vector2.ZERO or b_pos == Vector2.ZERO:
				continue
			var link_alpha = alpha * clampf((age - float(depth) * game.ELETRICA_WAVE_CHAIN_LEVEL_DELAY) / 0.22, 0.0, 1.0)
			game._draw_tesla_bolt(a_pos - camera, b_pos - camera, seed + a_uid * 17 + b_uid * 31, link_alpha, 4.2)
		for uid_value in Array(chain.get("targets", [])):
			var uid = int(uid_value)
			var depths: Dictionary = chain.get("depths", {})
			if int(depths.get(uid, 999)) > reached_depth:
				continue
			var enemy = game._enemy_by_uid(uid)
			if enemy != null and float(enemy.get("hp", 0.0)) > 0.0:
				var t_shock = float(enemy.get("tesla_shock", 0.0))
				if t_shock > 0.0:
					game._draw_tesla_enemy_crown(Vector2(enemy["pos"]) - camera, clampf(t_shock / 0.42, 0.0, 1.0), uid)


static func _draw_slash_visual(game: Node2D, slash: Dictionary, camera: Vector2) -> void:
	var maximum := maxf(0.01, float(slash.get("max", 1.0)))
	var alpha := clampf(float(slash.get("life", 0.0)) / maximum, 0.0, 1.0)
	var slash_kind := String(slash.get("kind", ""))
	if slash_kind == "henry_colossus_impact":
		HenryColossus.draw_impact(game, slash, camera)
	elif slash_kind == "lacerante_spin":
		game._draw_lacerante_spin(slash, camera, alpha)
	elif slash_kind == "lacerante_blade":
		game._draw_lacerante_blade(slash, camera, alpha)
	elif slash_kind == "lacerante_tp":
		LaceranteVfx.draw_teleport_tear(game, slash, camera)
	elif slash.has("points"):
		var color: Color = slash.get("color", Color.WHITE)
		color.a = 0.22 + alpha * 0.55
		var packed := PackedVector2Array()
		for point in slash.get("points", []):
			packed.append(Vector2(point) - camera)
		if packed.size() >= 2:
			game.draw_polyline(packed, color, float(slash.get("width", 2.0)) * alpha, true)
	elif slash.has("a") and slash.has("b"):
		var color: Color = slash.get("color", Color.WHITE)
		color.a = 0.22 + alpha * 0.55
		game.draw_line(Vector2(slash["a"]) - camera, Vector2(slash["b"]) - camera, color, float(slash.get("width", 2.0)) * alpha)


static func _draw_shockwave_visual(game: Node2D, wave: Dictionary, camera: Vector2) -> void:
	var kind := String(wave.get("kind", ""))
	var maximum := maxf(0.01, float(wave.get("max_life", wave.get("max", 1.0))))
	var alpha := clampf(float(wave.get("life", 0.0)) / maximum, 0.0, 1.0)
	var center := Vector2(wave.get("pos", game.player_pos)) - camera
	var radius := float(wave.get("radius", 0.0))
	if kind == "sinfonia_silencio":
		game.draw_arc(center, radius, 0, TAU, 80, Color(1.0, 0.84, 0.2, alpha * 0.8), 6)
		game.draw_arc(center, maxf(0.0, radius - 10.0), 0, TAU, 60, Color(1.0, 0.6, 0.1, alpha * 0.4), 2)
	else:
		var color: Color = wave.get("color", Color(0.2, 1.0, 1.0))
		game.draw_arc(center, radius, 0, TAU, 80, Color(color.r, color.g, color.b, 0.6 * alpha), 4)


static func _draw_network_ability_visuals(game: Node2D, camera: Vector2, layer: String = "world") -> void :
	for visual in game.net_ability_visuals:
		if int(visual.get("schema", 1)) >= 3 and visual.get("canonical_state", null) is Dictionary:
			_draw_canonical_network_ability(game, visual, camera, layer)
			continue
		if layer != "world":
			continue
		var action = int(visual.get("action", game.NET_ABILITY_SKILL))
		var manifestation = int(visual.get("manifestation", 0))
		var kind = String(visual.get("manifestation_key", visual.get("kind", game._manifestation_key(manifestation))))
		var color: Color = Color(1.0, 0.42, 0.08) if kind == "incendiario" else (Color(0.72, 0.82, 0.58) if kind == "colosso" else Color(game.MANIFESTATIONS[clampi(manifestation, 0, game.MANIFESTATIONS.size() - 1)].get("color", Color.WHITE)))
		var origin = Vector2(visual.get("origin", game.net_player_render_pos)) - camera
		var target = Vector2(visual.get("target", game.net_player_render_pos)) - camera
		var maximum = maxf(0.01, float(visual.get("max", 1.0)))
		var life = maxf(0.0, float(visual.get("life", 0.0)))
		var progress = clampf(1.0 - life / maximum, 0.0, 1.0)
		var fade = clampf(minf(progress * 5.0, life * 4.0), 0.0, 1.0)
		match action:
			game.NET_ABILITY_ATTACK:
				var direction = (target - origin).normalized()
				if direction.length() <= 0.01:
					direction = Vector2.RIGHT
				var reach = minf(origin.distance_to(target), 260.0)
				var tip = origin + direction * reach * minf(1.0, progress * 3.0)
				if kind == "incendiario" and float(visual.get("extra", 0.0)) >= game.HENRY_INCANDESCENCE_NET_SENTINEL:
					_draw_henry_network_ability(game, visual, camera, action, progress, fade)
				elif kind == "lacerante":
					var side = direction.orthogonal() * (24.0 + float(visual.get("extra", 0.0)) * 8.0)
					var world_origin = Vector2(visual.get("origin", game.net_player_render_pos))
					var world_tip = Vector2(visual.get("target", game.net_player_render_pos))
					game._draw_lacerante_blade({"points": [world_origin - side, world_origin.lerp(world_tip, 0.55) + side, world_tip], "empowered": float(visual.get("extra", 0.0)) > 2.0}, camera, life / maximum)
				else:
					var orb = origin.lerp(target, minf(1.0, progress * 2.0))
					game.draw_circle(orb, 12.0, Color(color.r, color.g, color.b, 0.26 * fade))
					game.draw_circle(orb, 5.0, Color(1.0, 1.0, 1.0, 0.92 * fade))
			game.NET_ABILITY_SKILL:
				match kind:
					"incendiario":
						_draw_henry_network_ability(game, visual, camera, action, progress, fade)
					"colosso":
						HenryColossus.draw_remote(game, visual, camera, action, progress, fade)
					"eletrica":
						var wave_dir = (target - origin).normalized()
						if wave_dir.length() <= 0.01:
							wave_dir = Vector2.RIGHT
						var travel = minf(origin.distance_to(target), game.ELETRICA_WAVE_SPEED * maximum)
						var wave_pos = origin + wave_dir * minf(travel, game.ELETRICA_WAVE_SPEED * progress * maximum)
						game._draw_eletrica_kinetic_wave_at(wave_pos + camera, wave_dir, progress * maximum, float(visual.get("seed", 0)) * 0.001, camera, fade)
					"lacerante":
						game._draw_lacerante_spin({"center": Vector2(visual.get("origin", game.net_player_render_pos)), "radius": 128.0, "life": life, "max": maximum, "rotations": float(visual.get("rotations", game.LACERANTE_Q_ROTATIONS))}, camera, fade)
					"parasitica":
						game._draw_network_parasite_spit_replica(visual, camera)
					"prismatica":
						game._draw_prismatica_prism({
							"pos": Vector2(visual.get("target", target + camera)), 
							"life": life, 
							"max_life": maximum, 
							"network_fade": fade
						}, camera)
					_:
						_draw_network_manifestation_skill(game, visual, camera, kind, color, progress, fade)
			game.NET_ABILITY_SECONDARY:
				if kind == "colosso":
					HenryColossus.draw_remote(game, visual, camera, action, progress, fade)
				elif kind == "incendiario":
					_draw_henry_network_ability(game, visual, camera, action, progress, fade)
				else:
					game._draw_network_secondary_replica(visual, camera)
			game.NET_ABILITY_TELEPORT:
				if kind == "incendiario":
					_draw_henry_network_ability(game, visual, camera, action, progress, fade)
				else:
					game._draw_network_teleport_replica(visual, camera, kind, color, progress, fade)


static func _draw_canonical_network_ability(game: Node2D, visual: Dictionary, camera: Vector2, layer: String) -> void:
	var raw_state = visual.get("canonical_state", {})
	if not raw_state is Dictionary:
		return
	var event_elapsed := maxf(0.0, float(visual.get("max", 0.0)) - float(visual.get("life", 0.0)))
	var elapsed := maxf(0.0, event_elapsed - float(visual.get("canonical_base_elapsed", 0.0)))
	var state: Dictionary = _advance_canonical_visual_value(Dictionary(raw_state).duplicate(true), elapsed)
	var kind := String(state.get("manifestation_key", visual.get("manifestation_key", visual.get("kind", "eletrica"))))
	var action := int(visual.get("action", game.NET_ABILITY_SKILL))
	if kind == "barometrico":
		if layer == "world":
			var max_time := maxf(0.01, float(visual.get("max", 1.0)))
			var life_time := maxf(0.0, float(visual.get("life", 0.0)))
			var progress := clampf(1.0 - life_time / max_time, 0.0, 1.0)
			HenryBarometric.draw_remote(game, visual, camera, action, progress, clampf(minf(progress * 5.0, life_time * 4.0), 0.0, 1.0))
		return
	if kind == "colosso":
		if layer == "world":
			var colossus_max := maxf(0.01, float(visual.get("max", 1.0)))
			var colossus_life := maxf(0.0, float(visual.get("life", 0.0)))
			var colossus_progress := clampf(1.0 - colossus_life / colossus_max, 0.0, 1.0)
			HenryColossus.draw_remote(game, visual, camera, action, colossus_progress, clampf(minf(colossus_progress * 5.0, colossus_life * 4.0), 0.0, 1.0))
		return
	if kind == "incendiario":
		if layer == "world":
			var max_time := maxf(0.01, float(visual.get("max", 1.0)))
			var life_time := maxf(0.0, float(visual.get("life", 0.0)))
			var progress := clampf(1.0 - life_time / max_time, 0.0, 1.0)
			_draw_henry_network_ability(game, visual, camera, action, progress, clampf(minf(progress * 5.0, life_time * 4.0), 0.0, 1.0))
		return
	var source_peer := int(visual.get("source", 0))
	var source_state: Dictionary = game.net_players_by_peer.get(source_peer, {})
	var source_pos := Vector2(source_state.get("render_pos", source_state.get("pos", visual.get("origin", game.net_player_render_pos))))
	var overrides := {
		"manifestation_key": kind,
		"selected_manifestation": int(visual.get("manifestation", 0)),
		"player_pos": source_pos,
		"time_alive": float(state.get("source_time", game.time_alive)) + elapsed,
		"manifest_evolution_state": _canonical_evolution_state(Array(state.get("evolution_ids", [])))
	}
	for property_name in ["eletrica_waves", "slashes", "prisms", "parasite_spit_zones"]:
		if state.has(property_name):
			overrides[property_name] = state[property_name]
	if state.has("enemy_markers"):
		overrides["enemies"] = state["enemy_markers"]
	var previous := {}
	for property_name in overrides.keys():
		previous[property_name] = game.get(property_name)
		game.set(property_name, overrides[property_name])

	if layer == "foreground":
		if action == game.NET_ABILITY_SECONDARY and kind == "gravitante":
			var gravity_secondary := _canonical_secondary_state(visual, state)
			Gravity.ultimate(game, gravity_secondary, camera)
			Gravity.orbitals(game, camera, false)
		elif action == game.NET_ABILITY_SECONDARY and kind == "parasitica":
			var parasite_secondary := _canonical_secondary_state(visual, state)
			var saved_secondaries = game.manifestation_secondaries
			game.manifestation_secondaries = [parasite_secondary]
			game._draw_parasite_foreground(camera)
			game.manifestation_secondaries = saved_secondaries
		_restore_canonical_context(game, previous)
		return

	for slash_value in state.get("slashes", []):
		if slash_value is Dictionary:
			_draw_slash_visual(game, slash_value, camera)
	for prism_value in state.get("prisms", []):
		if prism_value is Dictionary:
			_draw_prismatica_prism(game, prism_value, camera)
	for shockwave_value in state.get("shockwaves", []):
		if shockwave_value is Dictionary:
			_draw_shockwave_visual(game, shockwave_value, camera)

	match action:
		game.NET_ABILITY_ATTACK:
			pass
		game.NET_ABILITY_SKILL:
			_draw_canonical_manifestation_skill(game, state, camera, kind)
		game.NET_ABILITY_SECONDARY:
			_draw_canonical_manifestation_supplement(game, state, camera, kind)
		game.NET_ABILITY_TELEPORT:
			if kind == "incendiario":
				var spin_max := maxf(0.01, float(visual.get("max", game.HENRY_SPIN_DURATION)))
				var spin_life := maxf(0.0, float(visual.get("life", 0.0)))
				_draw_henry_network_ability(game, visual, camera, action, clampf(1.0 - spin_life / spin_max, 0.0, 1.0), 1.0)
			else:
				game._draw_teleport_effects(camera)
			_draw_canonical_manifestation_supplement(game, state, camera, kind)

	_restore_canonical_context(game, previous)


## Geada do Sineiro: cristais em volta do corpo, um por carga, e um halo
## frio que fecha conforme o congelamento se aproxima.
static func _draw_frost_stacks(game: Node2D, camera: Vector2) -> void:
	var stacks: int = int(game.player_frost_stacks)
	if stacks <= 0:
		return
	var center: Vector2 = game.player_pos - camera
	var t: float = float(game.time_alive)
	var ratio: float = clampf(float(stacks) / float(game.FROST_MAX_STACKS), 0.0, 1.0)
	var chill := Color(0.58, 0.9, 1.0, 0.30 + 0.35 * ratio)
	game.draw_arc(center, 30.0 - 4.0 * ratio, 0.0, TAU, 26, Color(chill.r, chill.g, chill.b, chill.a * 0.5), 1.6, true)
	for i in range(stacks):
		var ang: float = t * 1.5 + float(i) * TAU / float(maxi(1, stacks))
		var at: Vector2 = center + Vector2.from_angle(ang) * (26.0 + sin(t * 3.0 + float(i)) * 2.0) + Vector2(0.0, -18.0)
		var up: Vector2 = Vector2.from_angle(ang - PI * 0.5) * 7.0
		var side: Vector2 = Vector2.from_angle(ang) * 3.4
		var shard := PackedVector2Array([at + up, at + side, at - up * 0.55, at - side])
		game.draw_colored_polygon(shard, Color(0.72, 0.95, 1.0, 0.86))
		game.draw_polyline(PackedVector2Array([shard[0], shard[1], shard[2], shard[3], shard[0]]), Color(1.0, 1.0, 1.0, 0.9), 1.0, true)


static func _draw_henry_ability_vfx(game: Node2D, camera: Vector2) -> void:
	HenryBarometric.draw_local(game, camera, game.henry_barometric_ability_controller)
	HenryColossus.draw_local(game, camera, game.henry_colossus_ability_controller)
	HenryFire.draw_ember_trail(game, camera, game.henry_incendiary_ability_controller.ember_trail)
	HenryFire.draw_combustion(game, camera, game.henry_incendiary_ability_controller.combustion_bursts)
	if not game.henry_incendiary_ability_controller.fireballs.is_empty():
		for bullet_value in game.bullets:
			if int(Dictionary(bullet_value).get("henry_fireball_id", 0)) > 0:
				HenryFire.fireball(game, Vector2(bullet_value["pos"]) - camera, Vector2(bullet_value.get("dir", Vector2.RIGHT)))
	if game.mutation_key == "incendiario" and game.henry_spin_active:
		var dash_progress := clampf(game.henry_spin_elapsed / maxf(0.01, game.HENRY_SPIN_DURATION), 0.0, 1.0)
		HenryFire.dash(game, game.player_pos - camera, game.henry_spin_dash_direction, dash_progress, 1.0)
	if game.mutation_key == "incendiario" and game.henry_ultimate_cast_active:
		HenryFire.ignition(game, game.henry_ultimate_center - camera, game.henry_ultimate_cast_elapsed, game.henry_ultimate_pulses_released)
	for cone_value in game.henry_flame_cones:
		if not cone_value is Dictionary:
			continue
		var cone: Dictionary = cone_value
		var maximum := maxf(0.01, float(cone.get("max", game.HENRY_SKILL_CAST_DURATION)))
		var progress := clampf(1.0 - float(cone.get("life", 0.0)) / maximum, 0.0, 1.0)
		_draw_henry_cone(game, Vector2(cone.get("origin", game.player_pos)) - camera, Vector2(cone.get("dir", Vector2.RIGHT)), progress, 1.0)
	for wave_value in game.henry_heat_waves:
		if not wave_value is Dictionary:
			continue
		var wave: Dictionary = wave_value
		if String(wave.get("kind", "")) == "ultimate":
			HenryFire.eruption(game, Vector2(wave.get("center", game.player_pos)) - camera, float(wave.get("radius", 0.0)), float(wave.get("max_radius", game.HENRY_ULTIMATE_RADIUS)), int(wave.get("pulse", 0)))
			continue
		_draw_henry_heat_wave(game, Vector2(wave.get("center", game.player_pos)) - camera, float(wave.get("radius", 0.0)), float(wave.get("max_radius", game.HENRY_ULTIMATE_RADIUS)), 1.0)
	for zone_value in game.henry_incandescence_zones:
		if not zone_value is Dictionary:
			continue
		var zone: Dictionary = zone_value
		var maximum := maxf(0.01, float(zone.get("max", game.HENRY_INCANDESCENCE_DURATION)))
		var progress := clampf(1.0 - float(zone.get("life", 0.0)) / maximum, 0.0, 1.0)
		_draw_henry_incandescence_zone(game, Vector2(zone.get("center", game.player_pos)) - camera, progress, float(zone.get("intensity", 0.35)), 1.0)
	for enemy_value in game.enemies:
		if not enemy_value is Dictionary:
			continue
		var enemy: Dictionary = enemy_value
		var heat := float(enemy.get("henry_incandescence_heat", 0.0))
		var burn_stacks := clampi(int(enemy.get("henry_burn_stacks", 0)), 0, game.HENRY_BURN_STACK_MAX)
		if (heat <= 0.0 and burn_stacks <= 0) or float(enemy.get("hp", 0.0)) <= 0.0:
			continue
		var enemy_center := Vector2(enemy.get("pos", game.player_pos)) - camera
		if heat > 0.0:
			var flame_count := 2 if game.gfx_low_resource else 4
			for flame_index in range(flame_count):
				var phase: float = game.time_alive * 8.0 + float(flame_index) * 1.9
				var base: Vector2 = enemy_center + Vector2(sin(phase) * 13.0, 12.0 - float(flame_index) * 8.0)
				game.draw_line(base, base + Vector2(sin(phase * 1.37) * 4.0, -10.0 - float(flame_index % 2) * 4.0), Color(1.0, 0.28 + float(flame_index) * 0.1, 0.04, clampf(heat * 2.0, 0.0, 0.82)), 3.0, true)
		if burn_stacks > 0:
			_draw_henry_burn_stacks(game, enemy_center + Vector2(0.0, -48.0), burn_stacks, float(enemy.get("henry_burn_stack_flash", 0.0)))
	if game.boss_active and game.boss_hp > 0.0:
		var boss_stacks := clampi(int(game.henry_boss_burn_state.get("stacks", 0)), 0, game.HENRY_BURN_STACK_MAX)
		if boss_stacks > 0:
			_draw_henry_burn_stacks(game, game.boss_pos - camera + Vector2(0.0, -102.0), boss_stacks, float(game.henry_boss_burn_state.get("stack_flash", 0.0)))


static func _draw_henry_network_ability(game: Node2D, visual: Dictionary, camera: Vector2, action: int, progress: float, fade: float) -> void:
	var origin := Vector2(visual.get("origin", game.net_player_render_pos)) - camera
	var target := Vector2(visual.get("target", game.net_player_render_pos)) - camera
	var extra := float(visual.get("extra", 0.0))
	if action == game.NET_ABILITY_ATTACK and extra >= game.HENRY_INCANDESCENCE_NET_SENTINEL:
		var source_peer := int(visual.get("source", 0))
		var source_state: Dictionary = game.net_players_by_peer.get(source_peer, {})
		var center := Vector2(source_state.get("render_pos", source_state.get("pos", visual.get("origin", game.net_player_render_pos)))) - camera
		_draw_henry_incandescence_zone(game, center, progress, clampf(extra - game.HENRY_INCANDESCENCE_NET_SENTINEL, 0.08, 1.0), fade)
		return
	if _draw_henry_canonical_network_ability(game, visual, camera, action, fade):
		return
	if action == game.NET_ABILITY_SKILL:
		_draw_henry_cone(game, origin, (target - origin).normalized(), progress, fade)
		var skill_elapsed := progress * maxf(0.01, float(visual.get("max", game.HENRY_SKILL_CAST_DURATION)))
		for pulse in range(3):
			var pulse_progress := clampf((skill_elapsed - game.HENRY_SKILL_IMPACT_TIME - float(pulse) * 0.09) / 0.34, 0.0, 1.0)
			if pulse_progress > 0.0 and pulse_progress < 1.0:
				_draw_henry_heat_wave(game, origin, game.HENRY_SKILL_GUARD_RADIUS * pulse_progress, game.HENRY_SKILL_GUARD_RADIUS, fade * (1.0 - pulse_progress * 0.35))
	elif action == game.NET_ABILITY_SECONDARY:
		var maximum := maxf(0.01, float(visual.get("max", game.HENRY_ULTIMATE_CAST_DURATION + game.HENRY_ULTIMATE_WAVE_DURATION)))
		var charge_duration := clampf(float(visual.get("extra", game.HENRY_ULTIMATE_CAST_DURATION)), 0.0, maximum)
		var elapsed := progress * maximum
		var pulse_span := maxf(0.01, charge_duration)
		var total_pulses: int = game.HENRY_ULTIMATE_PULSE_COUNT
		var pulse_elapsed := fposmod(elapsed, pulse_span)
		if elapsed < pulse_span * total_pulses:
			_draw_henry_ultimate_charge(game, origin, pulse_elapsed / pulse_span, fade)
		for pulse in range(total_pulses):
			var wave_progress := clampf((elapsed - pulse_span * float(pulse + 1)) / maxf(0.01, game.HENRY_ULTIMATE_WAVE_DURATION), 0.0, 1.0)
			if wave_progress > 0.0 and wave_progress < 1.0:
				_draw_henry_heat_wave(game, origin, game.HENRY_ULTIMATE_RADIUS * wave_progress, game.HENRY_ULTIMATE_RADIUS, fade)
	elif action == game.NET_ABILITY_TELEPORT:
		var spin_duration := clampf(float(visual.get("extra", game.HENRY_SPIN_DURATION)), 0.01, maxf(0.01, float(visual.get("max", game.HENRY_SPIN_DURATION))))
		var spin_progress := clampf(progress * float(visual.get("max", spin_duration)) / spin_duration, 0.0, 1.0)
		var turns := 3.5 * (1.0 - pow(1.0 - spin_progress, 2.15))
		HenryFire.spin(game, origin.lerp(target, smoothstep(0.0, game.HENRY_SPIN_DASH_DURATION / spin_duration, spin_progress)), turns, spin_progress, fade)
		if progress * float(visual.get("max", spin_duration)) > spin_duration:
			var final_progress := clampf((progress * float(visual.get("max", spin_duration)) - spin_duration) / maxf(0.01, game.HENRY_ULTIMATE_WAVE_DURATION), 0.0, 1.0)
			_draw_henry_heat_wave(game, target, game.HENRY_SPIN_EXPLOSION_RADIUS * final_progress, game.HENRY_SPIN_EXPLOSION_RADIUS, fade)


static func _draw_henry_canonical_network_ability(game: Node2D, visual: Dictionary, camera: Vector2, action: int, fade: float) -> bool:
	var canonical = visual.get("canonical_state", null)
	if not canonical is Dictionary or not Dictionary(canonical).has("incendiary"):
		return false
	var state_value = Dictionary(canonical).get("incendiary", {})
	if not state_value is Dictionary:
		return false
	var state: Dictionary = state_value
	var event_elapsed := maxf(0.0, float(visual.get("max", 0.0)) - float(visual.get("life", 0.0)))
	var advance := maxf(0.0, event_elapsed - float(visual.get("canonical_base_elapsed", 0.0)))
	var trail: Array = []
	for point_value in state.get("trail", []):
		if point_value is Dictionary:
			var point := Dictionary(point_value).duplicate(true)
			point["life"] = maxf(0.0, float(point.get("life", 0.0)) - advance)
			if float(point["life"]) > 0.0:
				trail.append(point)
	HenryFire.draw_ember_trail(game, camera, trail)
	var bursts: Array = []
	for burst_value in state.get("bursts", []):
		if burst_value is Dictionary:
			var burst := Dictionary(burst_value).duplicate(true)
			burst["life"] = maxf(0.0, float(burst.get("life", 0.0)) - advance)
			if float(burst["life"]) > 0.0:
				bursts.append(burst)
	HenryFire.draw_combustion(game, camera, bursts)
	for fireball_value in state.get("fireballs", []):
		if not fireball_value is Dictionary:
			continue
		var fireball: Dictionary = fireball_value
		if float(fireball.get("life", 0.0)) - advance <= 0.0:
			continue
		var fireball_dir := Vector2(fireball.get("dir", Vector2.RIGHT)).normalized()
		var fireball_pos := Vector2(fireball.get("pos", visual.get("origin", game.net_player_render_pos))) + fireball_dir * float(fireball.get("speed", 0.0)) * advance
		HenryFire.fireball(game, fireball_pos - camera, fireball_dir)
	for cone_value in state.get("flame_cones", []):
		if not cone_value is Dictionary:
			continue
		var cone: Dictionary = cone_value
		var cone_max := maxf(0.01, float(cone.get("max", game.HENRY_SKILL_CAST_DURATION)))
		var cone_life := maxf(0.0, float(cone.get("life", 0.0)) - advance)
		if cone_life > 0.0:
			_draw_henry_cone(game, Vector2(cone.get("origin", visual.get("origin", game.net_player_render_pos))) - camera, Vector2(cone.get("dir", Vector2.RIGHT)), clampf(1.0 - cone_life / cone_max, 0.0, 1.0), fade)
	for wave_value in state.get("heat_waves", []):
		if not wave_value is Dictionary:
			continue
		var wave: Dictionary = wave_value
		var delay := maxf(0.0, float(wave.get("delay", 0.0)))
		if advance < delay:
			continue
		var wave_max := maxf(0.01, float(wave.get("max", game.HENRY_ULTIMATE_WAVE_DURATION)))
		var wave_life := maxf(0.0, float(wave.get("life", 0.0)) - maxf(0.0, advance - delay))
		if wave_life <= 0.0:
			continue
		var wave_radius_max := float(wave.get("max_radius", game.HENRY_ULTIMATE_RADIUS))
		var wave_radius := wave_radius_max * clampf(1.0 - wave_life / wave_max, 0.0, 1.0)
		if String(wave.get("kind", "")) == "ultimate":
			HenryFire.eruption(game, Vector2(wave.get("center", visual.get("origin", game.net_player_render_pos))) - camera, wave_radius, wave_radius_max, int(wave.get("pulse", 0)))
		else:
			_draw_henry_heat_wave(game, Vector2(wave.get("center", visual.get("origin", game.net_player_render_pos))) - camera, wave_radius, wave_radius_max, fade)
	var spin = state.get("spin", {})
	if action == game.NET_ABILITY_TELEPORT and spin is Dictionary and bool(Dictionary(spin).get("active", false)):
		var spin_state: Dictionary = spin
		var spin_duration := maxf(0.01, float(spin_state.get("duration", game.HENRY_SPIN_DURATION)))
		var spin_elapsed := float(spin_state.get("elapsed", 0.0)) + advance
		if spin_elapsed < spin_duration:
			var dash_duration := maxf(0.01, float(spin_state.get("dash_duration", game.HENRY_SPIN_DASH_DURATION)))
			var dash_progress := clampf(spin_elapsed / dash_duration, 0.0, 1.0)
			var dash_pos := Vector2(spin_state.get("origin", visual.get("origin", game.net_player_render_pos))).lerp(Vector2(spin_state.get("target", visual.get("target", game.net_player_render_pos))), smoothstep(0.0, 1.0, dash_progress))
			HenryFire.dash(game, dash_pos - camera, Vector2(spin_state.get("direction", Vector2.RIGHT)), clampf(spin_elapsed / spin_duration, 0.0, 1.0), fade)
	var ultimate = state.get("ultimate", {})
	if action == game.NET_ABILITY_SECONDARY and ultimate is Dictionary and bool(Dictionary(ultimate).get("active", false)):
		var ultimate_state: Dictionary = ultimate
		var ultimate_elapsed := float(ultimate_state.get("elapsed", 0.0)) + advance
		if ultimate_elapsed < float(ultimate_state.get("duration", 0.0)):
			HenryFire.ignition(game, Vector2(ultimate_state.get("center", visual.get("origin", game.net_player_render_pos))) - camera, ultimate_elapsed, int(ultimate_state.get("pulses", 0)))
	return true


static func _draw_henry_burn_stacks(game: Node2D, center: Vector2, stacks: int, flash: float) -> void:
	HenryFire.burn_pips(game, center, clampi(stacks, 0, game.HENRY_BURN_STACK_MAX), flash)


static func _draw_henry_cone(game: Node2D, origin: Vector2, direction: Vector2, progress: float, alpha: float) -> void:
	HenryFire.cone(game, origin, direction, progress, alpha)


static func _draw_henry_heat_wave(game: Node2D, center: Vector2, radius: float, max_radius: float, alpha: float) -> void:
	HenryFire.wave(game, center, radius, max_radius, alpha)


static func _draw_henry_ultimate_charge(game: Node2D, center: Vector2, progress: float, alpha: float) -> void:
	HenryFire.charge(game, center, progress, alpha)


static func _draw_henry_incandescence_zone(game: Node2D, center: Vector2, progress: float, intensity: float, alpha: float) -> void:
	var enter := smoothstep(0.0, 0.12, progress)
	var exit := 1.0 - smoothstep(0.82, 1.0, progress)
	var fade := clampf(enter * exit * alpha, 0.0, 1.0)
	var pulse := 0.5 + 0.5 * sin(game.time_alive * 7.4)
	var radius: float = game.HENRY_INCANDESCENCE_RADIUS * (0.92 + pulse * 0.025)
	game.draw_circle(center, radius, Color(0.95, 0.1, 0.015, (0.025 + intensity * 0.035) * fade))
	game.draw_arc(center, radius, -game.time_alive * 0.7, TAU - game.time_alive * 0.7, 42 if game.gfx_low_resource else 76, Color(1.0, 0.32, 0.04, (0.52 + intensity * 0.2) * fade), 4.0 if game.gfx_low_resource else 6.0, true)
	game.draw_arc(center, radius - 11.0, game.time_alive * 0.9, TAU + game.time_alive * 0.9, 34 if game.gfx_low_resource else 64, Color(1.0, 0.82, 0.22, (0.26 + intensity * 0.24) * fade), 1.7, true)
	var flame_count := 8 if game.gfx_low_resource else 16
	for index in range(flame_count):
		var angle: float = TAU * float(index) / float(flame_count) + game.time_alive * (0.18 if index % 2 == 0 else -0.14)
		var base: Vector2 = center + Vector2.RIGHT.rotated(angle) * (radius - 7.0)
		var height := 8.0 + intensity * 12.0 + sin(game.time_alive * 9.0 + float(index) * 1.7) * 4.0
		var inward: Vector2 = (center - base).normalized()
		game.draw_line(base, base + inward.rotated(sin(angle * 3.0) * 0.22) * height, Color(1.0, 0.36, 0.04, 0.64 * fade), 3.0, true)
		if not game.gfx_low_resource:
			game.draw_circle(base + inward * (height + 3.0), 2.2, Color(1.0, 0.9, 0.34, 0.78 * fade))


static func _draw_canonical_manifestation_skill(game: Node2D, state: Dictionary, camera: Vector2, kind: String) -> void:
	match kind:
		"eletrica": game._draw_eletrica_kinetic_waves(camera)
		"parasitica": RTParasiticaPresentation.draw_remote(game, Dictionary(state.get("parasitica_visual", {})), camera, game.player_pos)
		"gravitante": game._draw_teleport_effects(camera)
		_:
			pass


static func _draw_canonical_manifestation_supplement(game: Node2D, _state: Dictionary, camera: Vector2, kind: String) -> void:
	match kind:
		_:
			pass


static func _canonical_secondary_state(visual: Dictionary, state: Dictionary) -> Dictionary:
	var secondary := Dictionary(state.get("secondary", {})).duplicate(true)
	if secondary.is_empty():
		secondary = visual.duplicate(true)
	for key in ["life", "max", "active_time", "angle", "charge", "cuts", "cut_timer", "cut_index", "ghost_tick", "ghosts", "zaps", "zap_tick", "trail", "drops", "impacts", "targets", "center", "seed", "final_frame"]:
		if not secondary.has(key) and visual.has(key):
			secondary[key] = visual[key]
	secondary["network_replica"] = true
	return secondary


static func _canonical_evolution_state(evolution_ids: Array) -> Dictionary:
	var choices: Array = []
	for evolution_id in evolution_ids:
		choices.append({"evolution": String(evolution_id)})
	return {"choices": choices, "fields": []}


static func _restore_canonical_context(game: Node2D, previous: Dictionary) -> void:
	for property_name in previous.keys():
		game.set(property_name, previous[property_name])


static func _advance_canonical_visual_value(value, elapsed: float):
	if value is Dictionary:
		var result: Dictionary = Dictionary(value).duplicate(true)
		if result.has("life"):
			result["life"] = maxf(0.0, float(result["life"]) - elapsed)
		if result.has("age"):
			result["age"] = float(result["age"]) + elapsed
		if result.has("active_time"):
			result["active_time"] = float(result["active_time"]) + elapsed
		for key in result.keys():
			if result[key] is Dictionary or result[key] is Array:
				result[key] = _advance_canonical_visual_value(result[key], elapsed)
		return result
	if value is Array:
		var result: Array = []
		for item in value:
			result.append(_advance_canonical_visual_value(item, elapsed))
		return result
	return value


static func _draw_prismatica_prism(game: Node2D, prism: Dictionary, camera: Vector2) -> void :
	var p: Vector2 = Vector2(prism.get("pos", game.player_pos)) - camera
	var life = float(prism.get("life", prism.get("max_life", 1.0)))
	var fade = clampf(float(prism.get("network_fade", 1.0)), 0.0, 1.0)
	var pulse = 0.5 + 0.5 * sin(life * 8.0)
	var size = float(prism.get("radius", 42.0)) + pulse * (9.0 if bool(prism.get("tp_prism", false)) else 6.0)
	var points = PackedVector2Array([
		p + Vector2(0, - size), 
		p + Vector2(size, 0), 
		p + Vector2(0, size), 
		p + Vector2( - size, 0)
	])
	game.draw_polygon(points, PackedColorArray([Color(0.27, 0.96, 1.0, 0.14 * fade)]))
	game.draw_polyline(points, Color(0.27, 0.96, 1.0, 0.82 * fade), 3.0)
	game.draw_circle(p, size * 0.45, Color(1.0, 0.45, 0.72, (0.22 + pulse * 0.15) * fade))
	game.draw_arc(p, size * 0.45, 0, TAU, 32, Color(1.0, 0.45, 0.72, 0.82 * fade), 1.5)


static func _draw_network_secondary_replica(game: Node2D, visual: Dictionary, camera: Vector2) -> void :
	match String(visual.get("kind", "")):
		"eletrica": game._draw_secondary_eletrica(visual, camera)
		"lacerante": game._draw_secondary_lacerante(visual, camera)
		"prismatica": game._draw_secondary_prismatica(visual, camera)
		"parasitica": game._draw_secondary_parasitica(visual, camera)
		"gravitante": game._draw_secondary_gravitante(visual, camera)


static func _draw_network_manifestation_skill(game: Node2D, visual: Dictionary, camera: Vector2, kind: String, color: Color, progress: float, fade: float) -> void:
	var origin := Vector2(visual.get("origin", game.net_player_render_pos)) - camera
	var target := Vector2(visual.get("target", game.net_player_render_pos)) - camera
	var seed := int(visual.get("seed", 0))
	match kind:
		"gravitante":
			var points: Array = visual.get("marked_points", [])
			var center := target if not points.is_empty() else origin
			game.draw_circle(center, 34.0 + progress * 58.0, Color(0.12, 0.22, 0.5, 0.16 * fade))
			game.draw_arc(center, 48.0 + progress * 72.0, -game.time_alive * 2.4, TAU - game.time_alive * 2.4, 56, Color(color.r, color.g, color.b, 0.84 * fade), 4.0)
			for point_value in points:
				var point := Vector2(point_value) - camera
				game.draw_line(point, center, Color(0.66, 0.86, 1.0, 0.55 * fade), 3.0, true)
				game.draw_circle(point.lerp(center, minf(1.0, progress * 1.8)), 7.0, Color(0.9, 0.96, 1.0, 0.78 * fade))
		_:
			var radius := lerpf(24.0, 170.0, minf(1.0, progress * 2.0))
			game.draw_circle(origin, radius, Color(color.r, color.g, color.b, 0.055 * fade))
			game.draw_arc(origin, radius, -game.time_alive * 1.8, TAU - game.time_alive * 1.8, 64, Color(color.r, color.g, color.b, 0.72 * fade), 4.0)


static func _draw_network_parasite_spit_replica(game: Node2D, visual: Dictionary, camera: Vector2) -> void :
	var maximum = maxf(0.01, float(visual.get("max", 3.2)))
	var elapsed = maximum - float(visual.get("life", maximum))
	var travel = game.PARASITE_SPIT_TRAVEL
	var origin = Vector2(visual.get("origin", game.net_player_render_pos))
	var target = Vector2(visual.get("target", origin))
	var phase = float(visual.get("phase", 0.0))
	if elapsed < travel:
		var progress = clampf(elapsed / travel, 0.0, 1.0)
		var world_pos = origin.lerp(target, progress) + Vector2(0, - sin(progress * PI) * 92.0)
		var pos = world_pos - camera
		game.draw_circle(pos, 21.0, Color(0.18, 0.3, 0.05, 0.3))
		for worm_index in range(4):
			var angle = phase + progress * 10.0 + worm_index * TAU / 4.0
			game._draw_parasite_worm(pos + Vector2.from_angle(angle) * 13.0, angle + PI * 0.5, 0.62, game.time_alive * 8.0 + worm_index, 0.96)
		return
	var center = target - camera
	var fade = clampf(float(visual.get("life", 0.0)) / maximum, 0.0, 1.0)
	var pulse = 0.5 + 0.5 * sin(game.time_alive * 5.5 + phase)
	game.draw_circle(center, game.PARASITE_SPIT_RADIUS, Color(0.22, 0.34, 0.05, 0.1 * fade))
	game.draw_arc(center, game.PARASITE_SPIT_RADIUS + pulse * 5.0, 0.0, TAU, 56, Color(0.58, 0.88, 0.18, 0.54 * fade), 2.4)
	for worm_index in range(7):
		var angle: float = game.time_alive * (0.34 + worm_index * 0.015) + phase + float(worm_index) * TAU / 7.0
		var radius = game.PARASITE_SPIT_RADIUS * (0.25 + 0.55 * float((worm_index % 3) + 1) / 3.0)
		game._draw_parasite_worm(center + Vector2.from_angle(angle) * radius, angle + PI * 0.58, 0.46 + (worm_index % 2) * 0.1, game.time_alive * 5.0 + worm_index, fade)


static func _draw_network_teleport_replica(game: Node2D, visual: Dictionary, camera: Vector2, kind: String, color: Color, progress: float, fade: float) -> void :
	var origin = Vector2(visual.get("origin", game.net_player_render_pos)) - camera
	var target = Vector2(visual.get("target", game.net_player_render_pos)) - camera
	var direction = (target - origin).normalized()
	if direction.length() <= 0.01:
		direction = Vector2.RIGHT
	if kind == "eletrica":
		game._draw_tesla_bolt(origin, target, int(visual.get("seed", 0)), fade, 5.0)
	elif kind == "prismatica":
		for endpoint in [origin, target]:
			var radius = 22.0 + progress * 28.0
			var diamond = PackedVector2Array([endpoint + Vector2(0, - radius), endpoint + Vector2(radius, 0), endpoint + Vector2(0, radius), endpoint + Vector2( - radius, 0), endpoint + Vector2(0, - radius)])
			game.draw_polyline(diamond, Color(0.72, 1.0, 1.0, 0.88 * fade), 3.0, true)
	elif kind == "parasitica":
		for index in range(6):
			var point = origin.lerp(target, float(index) / 5.0)
			game.draw_circle(point, 9.0, Color(0.38, 0.72, 0.12, 0.72 * fade))
	elif kind == "lacerante":
		LaceranteVfx.draw_network_teleport_tear(game, visual, camera, progress, fade)
	else:
		var side = direction.orthogonal()
		var middle = origin.lerp(target, 0.5) + side * sin(progress * PI) * 18.0
		var path = PackedVector2Array([origin, middle, target])
		game.draw_polyline(path, Color(color.r, color.g, color.b, 0.24 * fade), 28.0, true)
		game.draw_polyline(path, Color(color.r, color.g, color.b, 0.88 * fade), 6.0, true)
	game.draw_circle(origin, 28.0 * (1.0 - progress), Color(color.r, color.g, color.b, 0.36 * fade))
	game.draw_circle(target, 18.0 + progress * 20.0, Color(color.r, color.g, color.b, 0.3 * fade))


static func _draw_secondary_eletrica(game: Node2D, secondary: Dictionary, camera: Vector2) -> void :
	var active_time = float(secondary.get("active_time", 0.0))
	var ring_radius = preload("res://scripts/systems/abilities/eletrica_storm_field.gd").ring_radius(game, active_time, secondary)
	var center_world = Vector2(secondary.get("center", game.player_pos))
	var center = center_world - camera
	preload("res://scripts/presentation/eletrica_storm_presentation.gd").draw(game, secondary, camera)


	var shock_age: float = game.time_alive - float(secondary.get("last_shock_time", -999.0))
	var shock_pulse_bonus = 0.0
	if shock_age >= 0.0 and shock_age < 0.2:
		shock_pulse_bonus = (1.0 - shock_age / 0.2) * 6.0


	var drain_age: float = game.time_alive - float(secondary.get("last_drain_time", -999.0))
	var drain_pulse_shrink = 0.0
	if drain_age >= 0.0 and drain_age < 0.25:
		drain_pulse_shrink = (1.0 - drain_age / 0.25) * 8.0

	var effective_radius = ring_radius + shock_pulse_bonus - drain_pulse_shrink


	var state_hue = Color(0.36, 0.98, 1.0)
	var rot_speed = 0.45
	var outer_alpha = 0.22

	if active_time >= 15.0:
		state_hue = Color(1.0, 0.12, 0.24)
		rot_speed = 1.65
		outer_alpha = 0.45
	elif active_time >= 13.0:
		var t = (active_time - 13.0) / 2.0
		state_hue = Color(1.0, lerpf(0.55, 0.15, t), 0.1)
		rot_speed = 1.2
		outer_alpha = 0.38
	elif active_time >= 10.0:
		var t = (active_time - 10.0) / 3.0
		state_hue = Color(lerpf(0.36, 1.0, t), lerpf(0.98, 0.85, t), lerpf(1.0, 0.2, t))
		rot_speed = 0.8
		outer_alpha = 0.3


	game.draw_circle(center, effective_radius, Color(state_hue.r, state_hue.g, state_hue.b, 0.04))
	game.draw_circle(center, effective_radius * 0.66, Color(state_hue.r, state_hue.g, state_hue.b, 0.03))

	for band in range(3):
		var radius: float = effective_radius - float(band) * 18.0 + sin(game.time_alive * (2.2 + band * 0.3)) * 3.0
		var band_rot: float = game.time_alive * (rot_speed + float(band) * 0.12)
		game.draw_arc(center, radius, - band_rot, TAU - band_rot, 96, Color(state_hue.r, state_hue.g, state_hue.b, outer_alpha - float(band) * 0.045), 1.6)


	var ray_count = 22
	var pulse: float = 0.5 + sin(game.time_alive * (7.0 if active_time < 13.0 else 14.0)) * 0.5
	for i in range(ray_count):
		var ang: float = game.time_alive * (rot_speed * 1.2) + float(i) * TAU / float(ray_count)
		var inner: Vector2 = center + Vector2.from_angle(ang + sin(game.time_alive * 2.0 + float(i)) * 0.04) * (effective_radius * game.rng_deterministic_wave(i, 0.5, 0.8))
		var outer: Vector2 = center + Vector2.from_angle(ang) * (effective_radius + sin(game.time_alive * 8.0 + float(i)) * 8.0)
		game.draw_line(inner, outer, Color(state_hue.r, state_hue.g, state_hue.b, 0.13 + pulse * 0.1), 1.3)


	if active_time >= 13.0:
		var tendon_count = 6
		var chest_pos = center + Vector2(0, -14)
		for t in range(tendon_count):
			var ang: float = game.time_alive * 2.4 + float(t) * TAU / float(tendon_count)
			var rim_pt = center + Vector2.from_angle(ang) * (effective_radius * 0.45)
			var tendon_col = Color(1.0, 0.4, 0.2, 0.45 + pulse * 0.3) if active_time < 15.0 else Color(1.0, 0.9, 0.95, 0.7 + pulse * 0.25)
			game.draw_line(rim_pt, chest_pos, tendon_col, 1.5)


	for enemy in game.enemies:
		var dist = Vector2(enemy["pos"]).distance_to(center_world)
		if dist <= ring_radius + game._enemy_radius(enemy) * 0.55:
			var target = Vector2(enemy["pos"]) - camera
			var shock_alpha: float = 0.34 + clamp(float(enemy.get("tesla_shock", 0.0)) / 0.42, 0.0, 1.0) * 0.58
			game._draw_tesla_bolt(center + Vector2(0, -18), target + Vector2(0, -16), int(enemy.get("uid", 0)) + int(active_time * 10.0), shock_alpha, 4.2)
			game._draw_tesla_enemy_crown(target, float(enemy.get("tesla_shock", 0.0)), int(enemy.get("uid", 0)))
	if game.boss_active and game.boss_hp > 0.0 and game.boss_pos.distance_to(center_world) <= ring_radius + 68.0:
		var boss_alpha: float = 0.34 + clamp(float(secondary.get("boss_tesla_shock", 0.0)) / 0.42, 0.0, 1.0) * 0.48
		game._draw_tesla_bolt(center + Vector2(0, -18), game.boss_pos - camera + Vector2(0, -30), int(secondary.get("seed", 0)) + 99, boss_alpha, 5.2)


	game._draw_tesla_bar(secondary, camera)


static func _draw_tesla_bar(game: Node2D, secondary: Dictionary, camera: Vector2) -> void :
	var active_time = float(secondary.get("active_time", 0.0))
	var safe_progress = clampf(active_time / game.SECONDARY_ELETRICA_DRAIN_DELAY, 0.0, 1.0)
	var overload_time = maxf(0.0, active_time - game.SECONDARY_ELETRICA_DRAIN_DELAY)
	var overload_tier = int(floor(overload_time / game.SECONDARY_ELETRICA_DRAIN_TIER_SECONDS))
	var tier_progress_sec = fmod(overload_time, game.SECONDARY_ELETRICA_DRAIN_TIER_SECONDS)


	var bar_base: Vector2 = game.player_pos - camera + Vector2(0, -58)


	var vibrate_offset = Vector2.ZERO
	var allow_vibration: bool = bool(game.gfx_screen_shake)

	if allow_vibration:
		if active_time >= 15.0:
			var drain_age: float = game.time_alive - float(secondary.get("last_drain_time", -999.0))
			if drain_age >= 0.0 and drain_age < 0.25:
				var p = 1.0 - drain_age / 0.25
				vibrate_offset = Vector2(round(sin(drain_age * 60.0) * 3.0 * p), round(cos(drain_age * 50.0) * 2.0 * p))
			else:
				vibrate_offset = Vector2(round(sin(game.time_alive * 30.0) * 0.8), round(cos(game.time_alive * 24.0) * 0.5))
		elif active_time >= 14.0:
			vibrate_offset = Vector2(round(sin(game.time_alive * 44.0) * 1.5), round(cos(game.time_alive * 36.0) * 1.0))
		elif active_time >= 13.0:
			vibrate_offset = Vector2(round(sin(game.time_alive * 28.0) * 1.0), round(cos(game.time_alive * 22.0) * 0.5))
		elif active_time >= 10.0:
			vibrate_offset = Vector2(round(sin(game.time_alive * 18.0) * 0.5), 0)

	var bar_center: Vector2 = bar_base + vibrate_offset


	var bar_w = 44.0
	var bar_h = 6.0
	var inner_w = 42.0
	var inner_h = 4.0

	var frame_rect = Rect2(bar_center.x - bar_w * 0.5, bar_center.y - bar_h * 0.5, bar_w, bar_h)
	var inner_rect = Rect2(bar_center.x - inner_w * 0.5, bar_center.y - inner_h * 0.5, inner_w, inner_h)


	var fill_color = Color(0.02, 0.7, 1.0)
	if active_time >= 15.0:
		var red_pulse = 0.5 + 0.5 * sin(game.time_alive * 16.0)
		fill_color = Color(1.0, 0.05 + red_pulse * 0.15, 0.12 + red_pulse * 0.2)
	elif active_time >= 14.0:
		var t = active_time - 14.0
		fill_color = Color(1.0, lerpf(0.45, 0.12, t), 0.05)
	elif active_time >= 13.0:
		var t = active_time - 13.0
		fill_color = Color(1.0, lerpf(0.9, 0.45, t), 0.05)
	elif active_time >= 10.0:
		var t = (active_time - 10.0) / 3.0
		fill_color = Color(lerpf(0.02, 1.0, t), lerpf(0.7, 0.9, t), lerpf(1.0, 0.05, t))


	game.draw_rect(frame_rect, Color(0.03, 0.05, 0.09, 0.92), true)
	game.draw_rect(inner_rect, Color(0.02, 0.04, 0.07, 0.95), true)


	var fill_px = int(round(safe_progress * inner_w))
	if fill_px > 0:
		var fill_rect = Rect2(inner_rect.position.x, inner_rect.position.y, float(fill_px), inner_h)
		game.draw_rect(fill_rect, fill_color, true)
		game.draw_line(fill_rect.position + Vector2(0, 1), fill_rect.position + Vector2(fill_rect.size.x, 1), Color(1.0, 1.0, 1.0, 0.5), 1.0)


	game.draw_rect(frame_rect, Color(0.18, 0.24, 0.34, 0.85), false, 1.0)


	var pin_count = 4
	for p in range(pin_count):
		var pin_x = inner_rect.position.x + (float(p + 1) / float(pin_count + 1)) * inner_w
		var pin_lit = false
		if active_time >= 15.0:
			pin_lit = (tier_progress_sec >= float(p + 1))
		var pin_col = Color(1.0, 0.92, 0.35) if pin_lit else Color(0.12, 0.16, 0.24)
		game.draw_rect(Rect2(pin_x - 1.0, inner_rect.position.y - 1.0, 2.0, 2.0), pin_col, true)
		if pin_lit:
			game.draw_rect(Rect2(pin_x - 1.0, inner_rect.position.y + inner_h - 1.0, 2.0, 2.0), pin_col, true)


	if overload_tier > 0:
		var notch_col = Color(1.0, 0.3, 0.2, 0.9)
		for t in range(mini(overload_tier, 5)):
			var notch_x = inner_rect.position.x + (float(t + 1) * 7.0)
			game.draw_line(Vector2(notch_x, frame_rect.position.y - 2.0), Vector2(notch_x + 2.0, frame_rect.position.y + bar_h + 2.0), notch_col, 1.0)


	if active_time >= 10.0:
		var spark_count = 1 if active_time < 13.0 else (3 if active_time <= 15.0 else 2)
		for s in range(spark_count):
			var spark_t: float = game.time_alive * 12.0 + float(s) * 2.3
			var spark_x = inner_rect.position.x + fmod(abs(sin(spark_t)) * inner_w, inner_w)
			var spark_y = inner_rect.position.y + sin(spark_t * 3.1) * 3.0
			var spark_col = Color(1.0, 0.9, 0.3) if active_time < 13.0 else Color(1.0, 0.35, 0.15)
			game.draw_rect(Rect2(spark_x, spark_y, 1.5, 1.5), spark_col, true)


static func _draw_tesla_bolt(game: Node2D, start: Vector2, finish: Vector2, seed: int, alpha: float, width: float) -> void :
	Lightning.bolt(game, start, finish, seed, game.time_alive, Color(0.23, 0.86, 1.0), alpha, width)


static func _draw_lacerante_blade(game: Node2D, slash: Dictionary, camera: Vector2, alpha: float) -> void :
	var path = PackedVector2Array()
	for point in slash.get("points", []):
		path.append(Vector2(point) - camera)
	if path.size() < 2:
		return
	var empowered = bool(slash.get("empowered", false))
	var appear = clamp((1.0 - alpha) * 5.0, 0.0, 1.0)
	var fade = clamp(alpha * 1.7, 0.0, 1.0) * appear
	var glow = 22.0 if empowered else 15.0
	game.draw_polyline(path, Color(0.2, 0.0, 0.025, 0.72 * fade), glow + 10.0, true)
	game.draw_polyline(path, Color(1.0, 0.01, 0.08, (0.3 if empowered else 0.2) * fade), glow + 18.0, true)
	game.draw_polyline(path, Color(0.82, 0.015, 0.08, 0.94 * fade), 8.5 if empowered else 6.5, true)
	game.draw_polyline(path, Color(1.0, 0.28, 0.34, 0.94 * fade), 4.2, true)
	game.draw_polyline(path, Color(1.0, 0.92, 0.9, 0.96 * fade), 1.7, true)
	var finish = path[path.size() - 1]
	var direction = (finish - path[path.size() - 2]).normalized()
	var side = direction.orthogonal()
	var blade = PackedVector2Array([
		finish + direction * (24.0 if empowered else 18.0), 
		finish + side * (8.0 if empowered else 6.0), 
		finish - direction * 9.0, 
		finish - side * (8.0 if empowered else 6.0)
	])
	game.draw_polygon(blade, PackedColorArray([Color(1.0, 0.16, 0.22, 0.86 * fade)]))
	game.draw_polyline(PackedVector2Array([blade[0], blade[1], blade[2], blade[3], blade[0]]), Color(1.0, 0.88, 0.86, 0.9 * fade), 1.4, true)


static func _draw_lacerante_spin(game: Node2D, slash: Dictionary, camera: Vector2, alpha: float) -> void :
	var center = Vector2(slash.get("center", game.player_pos)) - camera
	var radius = float(slash.get("radius", 128.0))
	var max_life = max(0.01, float(slash.get("max", game.LACERANTE_Q_DURATION)))
	var progress = clamp(1.0 - float(slash.get("life", 0.0)) / max_life, 0.0, 1.0)
	var rotations = float(slash.get("rotations", game.LACERANTE_Q_ROTATIONS))
	var head_angle = - PI * 0.5 + progress * TAU * rotations
	var fade = clamp(alpha * 1.8, 0.0, 1.0)
	var opening := clampf(1.0 - progress * 5.5, 0.0, 1.0)
	game.draw_circle(center, radius + 24.0, Color(0.075, 0.025, 0.035, (0.075 + opening * 0.07) * fade))
	game.draw_circle(center, 34.0 + opening * 46.0, Color(0.02, 0.015, 0.02, 0.24 * opening * fade))
	for ring_index in range(3):
		var ring_radius: float = radius - 14.0 + float(ring_index) * 14.0
		var ring_phase: float = head_angle * (0.24 + float(ring_index) * 0.08) + float(ring_index) * 1.8
		game.draw_arc(center, ring_radius, ring_phase, ring_phase + 1.65, 26, Color(0.86, 0.035, 0.075, (0.22 - float(ring_index) * 0.035) * fade), 1.6 + float(ring_index) * 0.45)
	# Short orbiting after-blades connect Geovana's authored spin poses to the damage ring.
	for blade_index in range(4):
		var blade_angle: float = head_angle - 0.42 - float(blade_index) * 0.52
		var blade_radius: float = radius * (0.62 + float(blade_index % 2) * 0.14)
		var blade_center: Vector2 = center + Vector2.from_angle(blade_angle) * blade_radius
		var blade_tangent: Vector2 = Vector2.from_angle(blade_angle + PI * 0.5)
		var blade_half: float = 17.0 + float(blade_index) * 2.5
		var blade_fade: float = fade * (0.62 - float(blade_index) * 0.09)
		game.draw_line(blade_center - blade_tangent * blade_half, blade_center + blade_tangent * blade_half, Color(0.08, 0.01, 0.018, 0.92 * blade_fade), 8.0, true)
		game.draw_line(blade_center - blade_tangent * blade_half, blade_center + blade_tangent * blade_half, Color(0.96, 0.025, 0.07, 0.92 * blade_fade), 4.0, true)
		game.draw_line(blade_center - blade_tangent * blade_half * 0.7, blade_center + blade_tangent * blade_half, Color(1.0, 0.9, 0.82, 0.86 * blade_fade), 1.25, true)
	var trail = PackedVector2Array()
	var trail_span = 1.55
	for i in range(30):
		var t = float(i) / 29.0
		var angle = head_angle - trail_span + trail_span * t
		var wobble = sin(t * PI) * 4.0
		trail.append(center + Vector2.from_angle(angle) * (radius + wobble))
	game.draw_polyline(trail, Color(0.28, 0.0, 0.035, 0.72 * fade), 24.0, true)
	game.draw_polyline(trail, Color(1.0, 0.0, 0.08, 0.2 * fade), 34.0, true)
	game.draw_polyline(trail, Color(0.94, 0.03, 0.1, 0.92 * fade), 9.0, true)
	game.draw_polyline(trail, Color(1.0, 0.42, 0.44, 0.96 * fade), 4.0, true)
	game.draw_polyline(trail, Color(1.0, 0.96, 0.9, 0.94 * fade), 1.6, true)
	var tip = center + Vector2.from_angle(head_angle) * radius
	var tangent = Vector2.from_angle(head_angle + PI * 0.5)
	var radial = Vector2.from_angle(head_angle)
	var blade = PackedVector2Array([
		tip + tangent * 31.0, 
		tip + radial * 10.0, 
		tip - tangent * 18.0, 
		tip - radial * 10.0
	])
	game.draw_polygon(blade, PackedColorArray([Color(0.94, 0.04, 0.1, 0.94 * fade)]))
	game.draw_polyline(PackedVector2Array([blade[0], blade[1], blade[2], blade[3], blade[0]]), Color(1.0, 0.92, 0.88, 0.96 * fade), 2.0, true)
	for i in range(6):
		var spark_angle = head_angle - float(i) * 0.19
		var spark = center + Vector2.from_angle(spark_angle) * (radius + sin(game.time_alive * 17.0 + i) * 9.0)
		game.draw_line(spark, spark - Vector2.from_angle(spark_angle + PI * 0.5) * (10.0 + i * 2.0), Color(1.0, 0.34, 0.4, (0.72 - i * 0.08) * fade), 1.5, true)


static func _draw_teleport_effects(game: Node2D, camera: Vector2) -> void :
	for effect in game.gravitante_vfx_events:
		Gravity.event(game, effect, camera)
	for effect in game.tp_effects:
		var kind = String(effect.get("kind", ""))
		var fade: float = clampf(float(effect.get("life", 0.0)) / max(0.01, float(effect.get("max", 1.0))), 0.0, 1.0)
		var progress: float = 1.0 - fade
		if kind == "parasite_egg":
			var pos: Vector2 = Vector2(effect.get("pos", game.player_pos)) - camera
			var phase: float = float(effect.get("phase", 0.0))
			var forward = Vector2.from_angle(phase) * 9.0
			game.draw_circle(pos, 10.0, Color(0.18, 0.08, 0.02, 0.88 * fade))
			game.draw_arc(pos, 10.0, 0.0, TAU, 18, Color(0.62, 1.0, 0.22, 0.92 * fade), 2.0)
			game.draw_line(pos - forward, pos + forward, Color(0.82, 1.0, 0.42, 0.78 * fade), 3.0, true)
		elif kind == "eletrica":
			var a: Vector2 = Vector2(effect.get("a", game.player_pos)) - camera
			var b: Vector2 = Vector2(effect.get("b", game.player_pos)) - camera
			var points = PackedVector2Array([a])
			for i in range(1, 12):
				var t = float(i) / 12.0
				var base = a.lerp(b, t)
				var normal = (b - a).normalized().orthogonal()
				points.append(base + normal * sin(game.time_alive * 24.0 + i * 2.1) * 14.0)
			points.append(b)
			game.draw_polyline(points, Color(0.08, 0.5, 1.0, 0.25 * fade), 22.0, true)
			game.draw_polyline(points, Color(0.3, 0.96, 1.0, 0.88 * fade), 5.0, true)
			game.draw_polyline(points, Color.WHITE, 1.4, true)
			for endpoint in [a, b]:
				game.draw_circle(endpoint, 34.0 * (0.35 + progress), Color(0.22, 0.92, 1.0, 0.16 * fade))
				for i in range(8):
					var angle: float = game.time_alive * 5.0 + float(i) * TAU / 8.0
					game.draw_line(endpoint, endpoint + Vector2.from_angle(angle) * (22.0 + 18.0 * progress), Color(0.72, 1.0, 1.0, 0.62 * fade), 2.0, true)
		elif kind == "prismatica":
			var path: Array = effect.get("path", [Vector2(effect.get("a", game.player_pos)), Vector2(effect.get("b", game.player_pos))])
			var points: PackedVector2Array = PackedVector2Array()
			for raw_point in path:
				points.append(Vector2(raw_point) - camera)
			if points.size() >= 2:
				var spark: Vector2 = game._point_on_polyline(points, progress)
				for i in range(points.size()):
					var hue: float = fposmod(game.time_alive * 0.72 + float(i) * 0.18, 1.0)
					var radius: float = 8.0 + sin(progress * PI + float(i)) * 4.0
					game.draw_circle(points[i], radius + 12.0 * fade, Color.from_hsv(hue, 0.85, 1.0, 0.18 * fade))
					game.draw_arc(points[i], radius + 18.0, game.time_alive * 2.4 + float(i), game.time_alive * 2.4 + float(i) + PI * 1.35, 30, Color.from_hsv(hue, 0.65, 1.0, 0.74 * fade), 2.0, true)
				game.draw_circle(spark, 12.0 + 10.0 * sin(progress * PI), Color(0.85, 1.0, 1.0, 0.78 * fade))
		elif kind == "parasitica":
			var a: Vector2 = Vector2(effect.get("a", game.player_pos)) - camera
			var b: Vector2 = Vector2(effect.get("b", game.player_pos)) - camera
			var dir: Vector2 = (b - a).normalized()
			if dir.length() <= 0.01:
				dir = Vector2.RIGHT
			var side: Vector2 = dir.orthogonal()
			var trail: PackedVector2Array = PackedVector2Array()
			for i in range(12):
				var t: float = float(i) / 11.0
				trail.append(a.lerp(b, t) + side * sin(t * PI * 3.0 + game.time_alive * 6.0) * 8.0)
			game.draw_polyline(trail, Color(0.06, 0.12, 0.02, 0.72 * fade), 28.0, true)
			game.draw_polyline(trail, Color(0.48, 0.95, 0.18, 0.5 * fade), 8.0, true)
			var head: Vector2 = a.lerp(b, progress) + side * sin(progress * PI * 3.0 + game.time_alive * 6.0) * 8.0
			game.draw_circle(head, 14.0, Color(0.58, 1.0, 0.22, 0.65 * fade))
			game.draw_circle(a, 26.0, Color(0.1, 0.05, 0.02, 0.38 * fade))
			game.draw_circle(b, 30.0, Color(0.18, 0.1, 0.04, 0.42 * fade))
		elif kind == "gravitante":
			Gravity.teleport(game, effect, camera)
static func _draw_secondary_lacerante(game: Node2D, secondary: Dictionary, camera: Vector2) -> void :
	var center_world: Vector2 = secondary.get("center", game.player_pos)
	var center = center_world - camera
	var pulse = 132.0 + 30.0 * pow(sin(game.time_alive * 5.0), 2.0)
	game.draw_circle(center, pulse, Color(0.12, 0.0, 0.03, 0.12))
	game.draw_arc(center, pulse, 0, TAU, 56, Color(0.55, 0.0, 0.1, 0.75), 2.0)
	game.draw_arc(center, max(42.0, pulse * 0.58), 0, TAU, 42, Color(1.0, 0.18, 0.24, 0.82), 1.5)
	for cut in secondary.get("cuts", []):
		var fade = clamp(float(cut.get("life", 0.0)) / max(0.01, float(cut.get("max", 0.36))), 0.0, 1.0)
		var world_a: Vector2 = cut["a"]
		var world_b: Vector2 = cut["b"]
		var a = world_a - camera
		var b = world_b - camera
		var width = max(1.0, 10.0 * fade)
		game.draw_line(a, b, Color(0.37, 0.0, 0.05, 0.82), width + 5.0)
		game.draw_line(a, b, Color(1.0, 0.16, 0.22, 0.94), width)
		game.draw_line(a, b, Color(1.0, 0.9, 0.88, 0.92), max(1.0, width * 0.26))


static func _draw_secondary_prismatica(game: Node2D, secondary: Dictionary, camera: Vector2) -> void :
	var center_world: Vector2 = secondary.get("center", game.player_pos)
	var center = center_world - camera
	var ring = 42.0 + sin(game.time_alive * 4.2) * 6.0
	game.draw_arc(center, ring, 0.0, TAU, 32, Color(0.42, 1.0, 0.96, 0.68), 2.2)
	game.draw_arc(center, ring + 12.0, game.time_alive * 1.4, game.time_alive * 1.4 + PI * 1.3, 26, Color(1.0, 0.54, 0.78, 0.82), 1.8)
	var angle = float(secondary.get("angle", 0.0))
	var beam_dirs = game._secondary_prismatica_beam_dirs(angle)
	for beam_index in range(beam_dirs.size()):
		var dir: Vector2 = beam_dirs[beam_index]
		var hue = fposmod(game.time_alive * 0.65 + float(beam_index) * 0.19, 1.0)
		var disco = Color.from_hsv(hue, 0.82, 1.0, 0.22)
		var disco_alt = Color.from_hsv(fposmod(hue + 0.34, 1.0), 0.76, 1.0, 0.16)
		var beam_start = center_world - dir * game.SECONDARY_PRISMATICA_BEAM_RANGE - camera
		var beam_end = center_world + dir * game.SECONDARY_PRISMATICA_BEAM_RANGE - camera
		game.draw_line(beam_start, beam_end, disco, game.SECONDARY_PRISMATICA_BEAM_WIDTH * 0.78)
		game.draw_line(beam_start, beam_end, disco_alt, game.SECONDARY_PRISMATICA_BEAM_WIDTH * 0.36)
		game.draw_line(beam_start, beam_end, Color(1.0, 1.0, 1.0, 0.28), 1.4)
		game.draw_line(beam_start, beam_end, Color.from_hsv(hue, 0.55, 1.0, 0.24), 0.8)
		var side = dir.orthogonal().normalized()
		for tip_dir in [-1.0, 1.0]:
			var tip = center + dir * game.SECONDARY_PRISMATICA_BEAM_RANGE * tip_dir
			var diamond_dir = dir * tip_dir
			var diamond = PackedVector2Array([
				tip + diamond_dir * 10.0, 
				tip + side * 6.0, 
				tip - diamond_dir * 10.0, 
				tip - side * 6.0
			])
			game.draw_polygon(diamond, PackedColorArray([Color(disco_alt.r, disco_alt.g, disco_alt.b, 0.18)]))
			game.draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), Color(1.0, 1.0, 1.0, 0.34), 1.0, true)
	for i in range(3):
		var phase_offset = float(i + 1) * 0.08
		var ghost_alpha = 0.1 - i * 0.025
		for ghost_index in range(beam_dirs.size()):
			var dir: Vector2 = game._secondary_prismatica_beam_dirs(angle - phase_offset)[ghost_index]
			var ghost_color = Color.from_hsv(fposmod(game.time_alive * 0.65 + float(ghost_index) * 0.19 - phase_offset, 1.0), 0.82, 1.0, ghost_alpha)
			var ga = center_world - dir * game.SECONDARY_PRISMATICA_BEAM_RANGE - camera
			var gb = center_world + dir * game.SECONDARY_PRISMATICA_BEAM_RANGE - camera
			game.draw_line(ga, gb, ghost_color, max(1.0, game.SECONDARY_PRISMATICA_BEAM_WIDTH * (0.16 - i * 0.035)))
	for beam in secondary.get("beams", []):
		var fade = clamp(float(beam.get("life", 0.0)) / max(0.01, float(beam.get("max", 0.28))), 0.0, 1.0)
		var beam_color: Color = beam.get("color", Color(0.32, 1.0, 0.96))
		for segment in beam.get("segments", []):
			var a = Vector2(segment["a"]) - camera
			var b = Vector2(segment["b"]) - camera
			game.draw_line(a, b, Color(beam_color.r, beam_color.g, beam_color.b, 0.18 + fade * 0.22), 6.0)
			game.draw_line(a, b, Color(beam_color.r, beam_color.g, beam_color.b, 0.85), 3.0)
			game.draw_line(a, b, Color(1.0, 1.0, 1.0, 0.92), 1.0)
	for zap in secondary.get("zaps", []):
		game._draw_secondary_prismatica_zap(zap, camera)


static func _draw_prismatica_ultimate_dance(game: Node2D, secondary: Dictionary, center: Vector2) -> void :
	var tex = game._prismatica_ultimate_frame_texture(secondary)
	if tex == null:
		return
	var max_life = maxf(0.01, float(secondary.get("max", game.SECONDARY_PRISMATICA_DURATION)))
	var life = float(secondary.get("life", max_life))
	var start_ratio = clampf((max_life - life) / 0.45, 0.0, 1.0)
	var end_ratio = clampf(life / 0.35, 0.0, 1.0)
	var alpha = minf(start_ratio, end_ratio)
	var pulse = 1.0 + sin(game.time_alive * TAU * 2.0) * 0.025
	game._draw_entity_fit(tex, center, Vector2(60, 86) * pulse, Color(1.0, 1.0, 1.0, alpha), true)


static func _draw_secondary_prismatica_zap(game: Node2D, zap: Dictionary, camera: Vector2) -> void :
	var life = float(zap.get("life", 0.0))
	var max_life = maxf(0.01, float(zap.get("max", game.SECONDARY_PRISMATICA_ZAP_LIFE)))
	var alpha = clampf(life / max_life, 0.0, 1.0)
	if alpha <= 0.0:
		return
	var start = Vector2(zap.get("start", game.player_pos)) - camera
	var target = Vector2(zap.get("target", game.player_pos)) - camera
	var hue = float(zap.get("hue", 0.0))
	var color = Color.from_hsv(hue, 0.72, 1.0, alpha)
	game._draw_prismatica_colored_bolt(start, target, int(zap.get("seed", 0)), color, alpha, 3.6)


static func _draw_prismatica_colored_bolt(game: Node2D, start: Vector2, finish: Vector2, seed: int, color: Color, alpha: float, width: float) -> void :
	Lightning.bolt(game, start, finish, seed, game.time_alive, color, alpha, width)


static func _draw_secondary_parasitica(game: Node2D, secondary: Dictionary, camera: Vector2) -> void :
	for target in secondary.get("targets", []):
		if bool(target.get("done", false)):
			continue
		var target_world = game._parasite_ultimate_target_pos(target)
		if target_world == Vector2.ZERO:
			continue
		var age = float(target.get("age", 0.0))
		if not bool(target.get("arrived", false)):
			for worm in target.get("worms", []):
				var travel = clamp((age - float(worm.get("delay", 0.0))) / max(0.01, float(worm.get("duration", 1.2))), 0.0, 1.0)
				if age < float(worm.get("delay", 0.0)):
					continue
				game._draw_parasite_burrow(worm, target_world + Vector2(0, 26), travel, camera)
			var warning = clamp(age / max(0.01, float(target.get("arrival", 1.95))), 0.0, 1.0)
			game._draw_parasite_emergence(target_world + Vector2(0, 26) - camera, warning, int(target.get("seed", 0)))
		else:
			game._draw_parasite_feast_ground(target, target_world, camera)


static func _draw_parasite_burrow(game: Node2D, worm: Dictionary, finish: Vector2, t: float, camera: Vector2) -> void :
	var start = Vector2(worm.get("start", finish))
	var bend = float(worm.get("bend", 0.0))
	var phase = float(worm.get("phase", 0.0))
	var scale = float(worm.get("scale", 1.0))
	var trail = PackedVector2Array()
	var trail_start = max(0.0, t - 0.11)
	for sample in range(9):
		var sample_t = lerp(trail_start, t, float(sample) / 8.0)
		trail.append(game._parasite_curve_point(start, finish, sample_t, bend) - camera)
	if trail.size() >= 2:
		game.draw_polyline(trail, Color(0.07, 0.055, 0.025, 0.52), 8.0 * scale, true)
		game.draw_polyline(trail, Color(0.34, 0.28, 0.1, 0.6), 3.5 * scale, true)
		game.draw_polyline(trail, Color(0.64, 0.74, 0.18, 0.18), 1.0 * scale, true)
		for groove_index in range(1, trail.size(), 2):
			var groove = trail[groove_index]
			var groove_side = Vector2.from_angle(phase + groove_index * 1.7) * 6.0 * scale
			game.draw_line(groove - groove_side, groove + groove_side, Color(0.22, 0.15, 0.05, 0.48), 1.5)
	for break_index in range(1, 9):
		var break_t = float(break_index) / 9.0
		if break_t > t:
			continue
		var break_world = game._parasite_curve_point(start, finish, break_t, bend)
		var before = game._parasite_curve_point(start, finish, max(0.0, break_t - 0.015), bend)
		var after = game._parasite_curve_point(start, finish, min(1.0, break_t + 0.015), bend)
		var break_heading = (after - before).angle()
		var break_fade = clamp(1.0 - (t - break_t) * 1.15, 0.18, 1.0)
		game._draw_parasite_ground_break(break_world - camera, break_heading, scale, phase + break_index * 1.73, break_fade)
	var mound = game._parasite_curve_point(start, finish, t, bend) - camera
	var next_t = min(1.0, t + 0.02)
	var heading = (game._parasite_curve_point(start, finish, next_t, bend) - game._parasite_curve_point(start, finish, max(0.0, t - 0.02), bend)).normalized()
	game.draw_set_transform(mound, heading.angle(), Vector2(1.0, 0.42))
	game.draw_circle(Vector2.ZERO, 15.0 * scale, Color(0.08, 0.055, 0.025, 0.72))
	game.draw_circle(Vector2.ZERO, 10.5 * scale, Color(0.42, 0.31, 0.1, 0.72))
	game.draw_arc(Vector2.ZERO, 18.0 * scale, 0.0, TAU, 28, Color(0.72, 0.82, 0.22, 0.3), 1.6)
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for dirt_index in range(5):
		var dirt_angle = phase + dirt_index * 2.3 + t * 10.0
		var dirt_pos = mound + Vector2.from_angle(dirt_angle) * (10.0 + dirt_index * 2.1) * scale
		game.draw_circle(dirt_pos, (2.6 - dirt_index * 0.24) * scale, Color(0.38, 0.27, 0.08, 0.72))
	if t > 0.76:
		var emerge = smoothstep(0.76, 1.0, t)
		var worm_pos = finish - camera + Vector2(0, 12.0 - emerge * 26.0)
		game._draw_parasite_worm(worm_pos, - PI * 0.5 + sin(phase + t * 8.0) * 0.18, scale, phase + t * 12.0, emerge)


static func _draw_parasite_ground_break(game: Node2D, center: Vector2, heading: float, scale: float, seed: float, fade: float) -> void :
	var forward = Vector2.from_angle(heading)
	var side = forward.orthogonal()
	game.draw_set_transform(center, heading, Vector2(1.0, 0.42))
	game.draw_circle(Vector2.ZERO, 13.0 * scale, Color(0.045, 0.032, 0.014, 0.46 * fade))
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for branch_index in range(5):
		var branch_angle = heading + (branch_index - 2) * 0.48 + sin(seed + branch_index * 2.2) * 0.16
		var inner = center + forward * sin(seed + branch_index) * 3.0 * scale
		var joint = inner + Vector2.from_angle(branch_angle) * (7.0 + branch_index % 2 * 3.0) * scale
		var outer = joint + Vector2.from_angle(branch_angle + sin(seed * 1.7 + branch_index) * 0.34) * (6.0 + branch_index % 3 * 2.0) * scale
		game.draw_line(inner, joint, Color(0.035, 0.025, 0.01, 0.86 * fade), 2.4 * scale)
		game.draw_line(joint, outer, Color(0.12, 0.075, 0.018, 0.72 * fade), 1.5 * scale)
	var chunk_center = center + side * sin(seed * 2.4) * 8.0 * scale - Vector2(0, 3.0 * scale)
	var chunk = PackedVector2Array([
		chunk_center + Vector2(-5.0, 3.0) * scale, 
		chunk_center + Vector2(-1.0, -5.0) * scale, 
		chunk_center + Vector2(6.0, 1.0) * scale
	])
	game.draw_polygon(chunk, PackedColorArray([Color(0.34, 0.24, 0.075, 0.72 * fade)]))
	game.draw_polyline(PackedVector2Array([chunk[0], chunk[1], chunk[2], chunk[0]]), Color(0.09, 0.055, 0.016, 0.82 * fade), 1.2, true)


static func _draw_parasite_emergence(game: Node2D, foot: Vector2, progress: float, seed: int) -> void :
	if progress < 0.58:
		return
	var reveal = smoothstep(0.58, 1.0, progress)
	game.draw_set_transform(foot, 0.0, Vector2(1.0, 0.38))
	game.draw_circle(Vector2.ZERO, 34.0 * reveal, Color(0.1, 0.07, 0.025, 0.34 * reveal))
	game.draw_arc(Vector2.ZERO, 37.0 * reveal, 0.0, TAU, 36, Color(0.58, 0.72, 0.16, 0.52 * reveal), 2.0)
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for crack_index in range(7):
		var angle = seed * 0.001 + crack_index * TAU / 7.0
		var inner = foot + Vector2.from_angle(angle) * 8.0 * reveal
		var outer = foot + Vector2.from_angle(angle + sin(seed + crack_index) * 0.08) * (24.0 + (crack_index % 3) * 7.0) * reveal
		game.draw_line(inner, outer, Color(0.16, 0.1, 0.03, 0.78 * reveal), 2.2)


static func _draw_parasite_feast_foreground(game: Node2D, target: Dictionary, target_world: Vector2, camera: Vector2) -> void :
	var center = target_world - camera
	var scale = 1.45 if bool(target.get("boss", false)) else 1.0
	var seed = int(target.get("seed", 0))
	for worm_index in range(4):
		var angle = game.time_alive * (0.84 + worm_index * 0.05) + worm_index * TAU / 4.0 + seed * 0.002
		var orbit = (31.0 + worm_index * 5.0 + sin(game.time_alive * 3.0 + worm_index) * 4.0) * scale
		var worm_pos = center + Vector2.from_angle(angle) * orbit + Vector2(0, 5.0 * sin(angle * 2.0))
		var facing = (center - worm_pos).angle()
		game._draw_parasite_worm(worm_pos, facing, (0.78 + worm_index * 0.07) * scale, game.time_alive * 7.0 + worm_index, 1.0)
	for drip_index in range(5):
		var cycle = fposmod(game.time_alive * (0.72 + drip_index * 0.035) + drip_index * 0.19 + seed * 0.0003, 1.0)
		var drip = center + Vector2(sin(seed * 0.03 + drip_index * 1.8) * 30.0 * scale, 14.0 * scale + cycle * 54.0 * scale)
		game._draw_parasite_larva_drop(drip, (0.58 + drip_index * 0.045) * scale, sin(cycle * PI))
	var feed_left = float(target.get("feed_left", 0.0))
	game._draw_centered("DEVORANDO %.1fs" % feed_left, center + Vector2(0, -68.0 * scale), 13, Color(0.74, 1.0, 0.38, 0.88))


static func _draw_parasite_foreground(game: Node2D, camera: Vector2) -> void :
	for secondary in game.manifestation_secondaries:
		if String(secondary.get("kind", "")) != "parasitica":
			continue
		for target in secondary.get("targets", []):
			if bool(target.get("done", false)) or not bool(target.get("arrived", false)):
				continue
			var target_world = game._parasite_ultimate_target_pos(target)
			if target_world != Vector2.ZERO:
				game._draw_parasite_feast_foreground(target, target_world, camera)


static func _draw_secondary_gravitante(game: Node2D, secondary: Dictionary, camera: Vector2) -> void :
	Gravity.ultimate(game, secondary, camera)


static func _draw_projectiles(game: Node2D, camera: Vector2) -> void :
	if not game.boss1_rewind_sequence.is_empty():
		return
	# Walk both live arrays without allocating and copying a combined projectile
	# list on every rendered frame.
	var local_bullet_count: int = game.bullets.size()
	var bullet_count: int = local_bullet_count + game.remote_bullets.size()
	# Batch dense basic fire before it can push the governor into a degraded
	# stage. Ultra keeps the full 32x12 streak source; only authored special
	# projectiles stay on their bespoke procedural path.
	var batch_basic_projectiles: bool = bullet_count >= 36
	var batch_colors_by_kind: Dictionary = {}
	game.runtime_projectile_batch_renderer.begin_frame(game._runtime_visual_performance_stage())
	for bullet_index in range(bullet_count):
		var bullet: Dictionary = game.bullets[bullet_index] if bullet_index < local_bullet_count else game.remote_bullets[bullet_index - local_bullet_count]
		if not game._world_point_in_view(Vector2(bullet.get("pos", Vector2.ZERO)), camera, 150.0):
			continue
		var kind = String(bullet.get("kind", ""))
		var pos = bullet["pos"] - camera
		var dir: Vector2 = bullet["dir"]
		var side = dir.orthogonal().normalized()
		var age = float(bullet.get("age", 0.0))
		var phase = float(bullet.get("phase", 0.0))
		if batch_basic_projectiles and String(bullet.get("source_category", "")) == "basic_attack" and game.RangedAttackRange.visual_presence(bullet) >= 0.995:
			# Preserve palette/direction in a retained GPU batch. Special attacks keep
			# their authored procedural geometry and are never routed through this path.
			# Resolve one palette per kind, rather than allocating one Dictionary for
			# every projectile on every rendered frame.
			if not batch_colors_by_kind.has(kind):
				var batch_palette: Dictionary = game._projectile_palette(kind)
				batch_colors_by_kind[kind] = Color(batch_palette.get("core", bullet.get("color", Color.WHITE)))
			var basic_color: Color = batch_colors_by_kind[kind]
			game.runtime_projectile_batch_renderer.append(pos, dir, basic_color, clampf(float(bullet.get("speed_mult", 1.0)), 0.8, 1.5))
			continue
		var palette = game._projectile_palette(kind)
		if not game.RangedAttackRange.begin_projectile_draw(game, bullet, pos):
			continue
		match kind:
			"henry_pressure", "henry_nimbo_pressure":
				HenryBarometric.draw_projectile(game, bullet, pos)
			"prismatica":
				var start = pos - dir * 30.0
				var end = pos + dir * 8.0
				game.draw_line(start, end, Color(1.0, 1.0, 1.0, 0.95), 2.2)
				game.draw_line(start, end, Color(0.32, 1.0, 0.96, 0.42), 7.0)
				var diamond = PackedVector2Array([
					pos + dir * 10.0, 
					pos + side * 7.0, 
					pos - dir * 10.0, 
					pos - side * 7.0
				])
				game.draw_polygon(diamond, PackedColorArray([Color(0.9, 1.0, 1.0, 0.96)]))
				game.draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), Color(1.0, 0.62, 0.86, 0.72), 1.5, true)
			"parasitica":
				var wobble = side * sin(age * 13.0 + phase) * 5.0
				var draw_pos = pos + wobble
				game.draw_circle(draw_pos, 9.0, palette["glow"])
				game.draw_circle(draw_pos, 5.2, palette["core"])
				for i in range(3):
					var ang = age * 7.0 + phase + i * TAU / 3.0
					game.draw_circle(draw_pos + Vector2.from_angle(ang) * 7.0, 2.2, Color(0.72, 1.0, 0.4, 0.82))
			"gravitante":
				Gravity.projectile(game, pos, dir, age)
			"eletrica", "eletrica_charged":
				var charge_mult = 1.45 if kind == "eletrica_charged" else 1.0
				var a = pos - dir * (16.0 * charge_mult)
				var c = pos + dir * (7.0 * charge_mult)
				# A projectile is only 23-33 px long: ULTRA's five forks and actor
				# silhouette scan are visually indistinguishable at this scale but
				# multiply draw calls in rapid-fire builds. Keep the animated cyan
				# channel/core and reserve the denser HIGH tier for charged shots.
				var projectile_tier := Lightning.PERFORMANCE if kind == "eletrica" else mini(Lightning.quality(game), Lightning.HIGH)
				var branch_limit := 0 if kind == "eletrica" else -1
				Lightning.bolt(game, a, c, int(phase * 100.0), game.time_alive, Color(0.38, 0.84, 1.0), 0.96, 3.0 * charge_mult, projectile_tier, false, branch_limit)
				if kind == "eletrica_charged":
					game.draw_arc(pos, 18.0, 0, TAU, 28, Color(1.0, 1.0, 1.0, 0.68), 2)
			"petro":
				var body = PackedVector2Array([
					pos + dir * 9.0, 
					pos + side * 5.0, 
					pos - dir * 9.0, 
					pos - side * 5.0
				])
				game.draw_polygon(body, PackedColorArray([Color(0.24, 1.0, 1.0, 0.92)]))
				game.draw_polyline(PackedVector2Array([body[0], body[1], body[2], body[3], body[0]]), Color.WHITE, 1.2, true)
			_:
				var c: Color = bullet["color"]
				var speed_stretch: float = clampf(float(bullet.get("speed_mult", 1.0)), 0.8, 1.6)
				game.draw_line(pos - dir * 19.0 * speed_stretch, pos + dir * 4.0, Color(c.r, c.g, c.b, 0.30), 7.0, true)
				game.draw_circle(pos, 10.5, Color(c.r, c.g, c.b, 0.2))
				game.draw_circle(pos, 6.2, c)
				game.draw_circle(pos + dir * 1.5, 2.8, Color(1.0, 1.0, 1.0, 0.92))
		game.RangedAttackRange.end_projectile_draw(game)
	game.runtime_projectile_batch_renderer.submit(game.get_canvas_item(), game)
	var batch_simple_enemy_shots: bool = game._runtime_visual_budget_active() and game.enemy_bullets.size() >= 32
	game.runtime_enemy_projectile_batch_renderer.begin_frame(game._runtime_visual_performance_stage())
	for bullet in game.enemy_bullets:
		if not game._world_point_in_view(Vector2(bullet.get("pos", Vector2.ZERO)), camera, 180.0):
			continue
		if String(bullet.get("type", "")) in ["sineiro_shard", "suturer_needle", "suturer_hook"]:
			continue
		if bullet.get("type") == "boss4_comet":
			var comet_pos: Vector2 = Vector2(bullet["pos"]) - camera
			var comet_dir: Vector2 = Vector2(bullet.get("dir", Vector2.LEFT)).normalized()
			var comet_side: Vector2 = comet_dir.orthogonal()
			var comet_phase: float = float(bullet.get("phase", 0.0))
			var comet_radius: float = game.BOSS4_COMET_RADIUS
			var tail = PackedVector2Array()
			for i in range(7):
				var tail_t: float = float(i) / 6.0
				var curve: float = sin(comet_phase * 0.7 + game.time_alive * 6.0 + tail_t * 5.0) * (1.0 - tail_t) * 12.0
				tail.append(comet_pos - comet_dir * (comet_radius * (0.3 + tail_t * 2.1)) + comet_side * curve)
			game.draw_polyline(tail, Color(0.2, 0.56, 1.0, 0.18), 18.0, true)
			game.draw_polyline(tail, Color(0.72, 0.9, 1.0, 0.62), 5.0, true)
			var rock = PackedVector2Array()
			for i in range(8):
				var rock_angle: float = float(i) * TAU / 8.0 + comet_phase * 0.08
				rock.append(comet_pos + Vector2.from_angle(rock_angle) * comet_radius * (0.82 + 0.16 * sin(comet_phase + i * 2.3)))
			game.draw_circle(comet_pos, comet_radius * 1.45, Color(0.16, 0.52, 1.0, 0.16))
			game.draw_colored_polygon(rock, Color(0.2, 0.18, 0.22, 0.98))
			var rock_outline: PackedVector2Array = rock.duplicate()
			rock_outline.append(rock[0])
			game.draw_polyline(rock_outline, Color(1.0, 0.7, 0.22, 0.96), 3.2, true)
			game.draw_circle(comet_pos - comet_dir * 7.0 - comet_side * 7.0, 7.0, Color(0.44, 0.76, 0.96, 0.72))
			game.draw_arc(comet_pos, comet_radius * 1.18, comet_phase, comet_phase + PI * 1.4, 32, Color(0.42, 0.92, 1.0, 0.78), 2.4)
		elif bullet.get("type") == "boss7_dive_fireball":
			var pos: Vector2 = Vector2(bullet["pos"]) - camera
			var dir: Vector2 = Vector2(bullet.get("dir", Vector2.DOWN)).normalized()
			var phase: float = float(bullet.get("phase", 0.0))
			var radius: float = float(bullet.get("radius", game.BOSS7_DIVE_FIREBALL_RADIUS))
			game.PhoenixFire.draw_projectile(game, pos, dir, radius, game.time_alive, phase, game._phase7_visual_budget_enabled())
		elif bullet.get("type") == "phase7_fireball":
			var pos: Vector2 = Vector2(bullet["pos"]) - camera
			var dir: Vector2 = Vector2(bullet.get("dir", Vector2.RIGHT)).normalized()
			game.PhoenixFire.draw_projectile(game, pos, dir, float(bullet.get("radius", 14.0)), game.time_alive, float(bullet.get("phase", 0.0)), game._phase7_visual_budget_enabled())
		elif bullet.get("type") == "pyro_wall_seed":
			var pos = Vector2(bullet["pos"]) - camera
			var dir = Vector2(bullet.get("dir", Vector2.RIGHT)).normalized()
			var side = dir.orthogonal()
			var flame = PackedVector2Array([pos + dir * 19.0, pos + side * 10.0, pos - dir * 14.0, pos - side * 10.0])
			game.draw_circle(pos, 22.0, Color(1.0, 0.1, 0.02, 0.2))
			game.draw_colored_polygon(flame, Color(1.0, 0.24, 0.04, 0.96))
			game.draw_polyline(PackedVector2Array([flame[0], flame[1], flame[2], flame[3], flame[0]]), Color(1.0, 0.86, 0.28, 0.95), 2.4, true)
		elif bullet.get("type") == "miasma_cheese_spit":
			var pos = Vector2(bullet["pos"]) - camera
			var cheese_tex: Texture2D = game.textures.get("boss3_cheese")
			game.draw_circle(pos, 31.0, Color(0.34, 0.48, 0.02, 0.38))
			game.draw_arc(pos, 30.0, 0.0, TAU, 30, Color(0.88, 1.0, 0.28, 0.94), 3.0)
			game._draw_entity_fit(cheese_tex, pos, Vector2(48, 42), Color(0.88, 1.0, 0.42))
		elif bullet.get("type") == "miasma_eel_spit":
			var pos = Vector2(bullet["pos"]) - camera
			var dir = Vector2(bullet.get("dir", Vector2.LEFT)).normalized()
			var side = dir.orthogonal()
			var phase = float(bullet.get("phase", 0.0))
			var glob = PackedVector2Array([
				pos + dir * 20.0, 
				pos + side * (11.0 + sin(phase) * 2.0), 
				pos - dir * 15.0, 
				pos - side * (10.0 + cos(phase) * 2.0)
			])
			game.draw_circle(pos, 30.0, Color(0.1, 0.78, 0.1, 0.22))
			game.draw_colored_polygon(glob, Color(0.28, 1.0, 0.16, 0.92))
			game.draw_polyline(PackedVector2Array([glob[0], glob[1], glob[2], glob[3], glob[0]]), Color(0.9, 1.0, 0.38, 0.92), 2.2, true)
			game.draw_arc(pos, 24.0, phase + game.time_alive * 6.0, phase + game.time_alive * 6.0 + PI * 1.4, 24, Color(0.64, 1.0, 0.2, 0.72), 2.0)
		elif bullet.get("type") == "pustula_fossil_spit":
			RTFossilPustuleTetherPresentation.draw_projectile(game, bullet, camera)
		elif bullet.get("type") == "rat_flask" or bullet.get("type") == "rat_spit":
			var pos = Vector2(bullet["pos"]) - camera
			var tex: Texture2D = game.textures.get("boss3_flask")
			game.draw_circle(pos, 31.0, Color(0.14, 0.01, 0.24, 0.72))
			game.draw_arc(pos, 31.0, 0.0, TAU, 30, Color(0.92, 0.58, 1.0, 0.96), 3.2)
			game._draw_entity_fit(tex, pos, Vector2(48, 60), Color(0.72, 1.0, 0.3) if bullet.get("type") == "rat_spit" else Color.WHITE)
			game.draw_circle(pos, 34.0, Color(0.5, 0.88, 0.12, 0.14))
		elif bullet.get("type") == "rat_shot":
			var idx = int(float(bullet.get("phase", 0.0))) % 2
			var rat_frames: Array = game.textures.get("enemy_phase_3_bullet", [])
			var rat_tex: Texture2D = rat_frames[idx] if rat_frames.size() > idx else null
			var pos = Vector2(bullet["pos"]) - camera
			game.draw_circle(pos, 25.0, Color(0.1, 0.01, 0.2, 0.76))
			game.draw_arc(pos, 25.0, 0.0, TAU, 28, Color(0.94, 0.64, 1.0, 0.98), 3.0)
			game._draw_entity_fit(rat_tex, pos, Vector2(52, 38), Color.WHITE)
		elif bullet.get("type") == "phase4_magic":
			var idx = int(float(bullet.get("phase", 0.0))) % 2
			var magic_frames: Array = game.textures.get("enemy_phase_4_bullet", [])
			var magic_tex: Texture2D = magic_frames[idx] if magic_frames.size() > idx else null
			var pos = Vector2(bullet["pos"]) - camera
			var phase = float(bullet.get("phase", 0.0))
			game.draw_circle(pos, 27.0, Color(0.52, 0.08, 0.94, 0.26))
			game.draw_arc(pos, 24.0, phase, phase + PI * 1.7, 28, Color(1.0, 0.7, 0.22, 0.92), 3.0)
			game._draw_entity_fit(magic_tex, pos, Vector2(42, 42), Color(0.92, 0.72, 1.0))
		elif bullet.get("type") == "umbra_plasma":
			var pos = Vector2(bullet["pos"]) - camera
			var dir = Vector2(bullet.get("dir", Vector2.RIGHT)).normalized()
			var side = dir.orthogonal()
			var phase = float(bullet.get("phase", 0.0))
			if RTUmbraSkillPresentation.draw_plasma(game, pos, dir, game.time_alive + phase):
				continue
			var core = PackedVector2Array([pos + dir * 22.0, pos + side * 10.0, pos - dir * 16.0, pos - side * 10.0])
			game.draw_circle(pos, 31.0, Color(0.05, 0.72, 0.18, 0.22))
			game.draw_colored_polygon(core, Color(0.25, 1.0, 0.34, 0.96))
			game.draw_polyline(PackedVector2Array([core[0], core[1], core[2], core[3], core[0]]), Color(0.86, 1.0, 0.74, 0.95), 2.2, true)
			game.draw_arc(pos, 30.0, phase + game.time_alive * 7.5, phase + game.time_alive * 7.5 + PI * 1.55, 32, Color(0.58, 1.0, 0.64, 0.8), 2.5)
		elif bullet.get("type") == "nexus_refracted":
			var pos = Vector2(bullet["pos"]) - camera
			var dir = Vector2(bullet.get("dir", Vector2.RIGHT)).normalized()
			var side = dir.orthogonal()
			var shard = PackedVector2Array([pos + dir * 18.0, pos + side * 8.0, pos - dir * 14.0, pos - side * 8.0])
			game.draw_circle(pos, 22.0, Color(0.18, 0.76, 1.0, 0.18))
			game.draw_colored_polygon(shard, Color(1.0, 0.26, 0.72, 0.92))
			game.draw_polyline(PackedVector2Array([shard[0], shard[1], shard[2], shard[3], shard[0]]), Color(0.62, 1.0, 1.0, 0.94), 2.0, true)
		elif bullet.get("type") == "arauto_shot":
			var pos = Vector2(bullet["pos"]) - camera
			var dir = Vector2(bullet.get("dir", Vector2.RIGHT)).normalized()
			var side = dir.orthogonal()
			var phase = float(bullet.get("phase", 0.0))
			var core = PackedVector2Array([pos + dir * 20.0, pos + side * 8.0, pos - dir * 18.0, pos - side * 8.0])
			game.draw_circle(pos, 28.0, Color(0.7, 0.18, 1.0, 0.2))
			game.draw_colored_polygon(core, Color(0.82, 0.34, 1.0, 0.94))
			game.draw_polyline(PackedVector2Array([core[0], core[1], core[2], core[3], core[0]]), Color(0.72, 0.94, 1.0, 0.92), 2.2, true)
			game.draw_arc(pos, 28.0, phase + game.time_alive * 5.0, phase + game.time_alive * 5.0 + PI * 1.45, 32, Color(1.0, 0.72, 1.0, 0.76), 2.2)
		elif bullet.get("type") == "larapio_coin" or bullet.get("type") == "larapio_stone":
			var pos = Vector2(bullet["pos"]) - camera
			var phase = float(bullet.get("phase", 0.0))
			var is_coin = bullet.get("type") == "larapio_coin"
			if is_coin:
				var body = Color(1.0, 0.78, 0.14)
				var rim = Color(0.52, 0.28, 0.04)
				game.draw_circle(pos, 10.0, Color(body.r, body.g, body.b, 0.82))
				game.draw_arc(pos, 12.5, phase, phase + TAU * 0.92, 28, rim, 2.0)
				game.draw_line(pos + Vector2(cos(phase), sin(phase)) * -6.0, pos + Vector2(cos(phase), sin(phase)) * 6.0, Color(1.0, 1.0, 0.72, 0.75), 1.6)
			else:
				var spin: float = float(bullet.get("spin", 1.0))
				var angle: float = phase * (0.72 + absf(spin) * 0.42) * signf(spin if spin != 0.0 else 1.0)
				var forward: Vector2 = Vector2.from_angle(angle)
				var side: Vector2 = forward.orthogonal()
				var wobble: float = sin(phase * 1.8)
				var rock = PackedVector2Array([
					pos + forward * (15.0 + wobble * 2.0) - side * 2.0,
					pos + forward * 4.0 + side * (13.0 + cos(phase) * 2.0),
					pos - forward * (10.0 + sin(phase * 0.7) * 2.0) + side * 9.0,
					pos - forward * (15.0 + cos(phase * 1.1) * 2.0) - side * 4.0,
					pos - forward * 2.0 - side * (12.0 + wobble * 2.0)
				])
				var crack_col: Color = Color(0.72, 0.16, 1.0, 0.88).lerp(Color(1.0, 0.28, 0.72, 0.94), 0.5 + 0.5 * sin(phase * 2.3))
				game.draw_circle(pos, 20.0, Color(0.42, 0.14, 0.68, 0.2))
				game.draw_colored_polygon(rock, Color(0.54, 0.5, 0.56, 0.96))
				game.draw_polyline(PackedVector2Array([rock[0], rock[1], rock[2], rock[3], rock[4], rock[0]]), Color(0.06, 0.045, 0.065, 0.9), 2.2, true)
				game.draw_line(pos - forward * 9.0 - side * 4.0, pos + forward * 7.0 + side * 3.0, crack_col, 1.8, true)
				game.draw_line(pos - forward * 2.0 + side * 8.0, pos + forward * 4.0 + side * 1.0, crack_col, 1.4, true)
				game.draw_circle(pos + forward * 6.0 - side * 7.0, 2.5, Color(0.02, 0.015, 0.02, 0.92))
				game.draw_circle(pos - forward * 7.0 + side * 2.0, 2.0, Color(0.02, 0.015, 0.02, 0.86))
		elif bullet.get("type") == "atirador":
			if batch_simple_enemy_shots:
				game.runtime_enemy_projectile_batch_renderer.append(
					Vector2(bullet["pos"]) - camera,
					Vector2(bullet.get("dir", Vector2.RIGHT)),
					Color(0.65, 0.85, 1.0)
				)
			else:
				var c = Color(0.65, 0.85, 1.0)
				game.draw_circle(bullet["pos"] - camera, 14, c)
				game.draw_circle(bullet["pos"] - camera, 24, Color(0.3, 0.7, 1.0, 0.3))
		elif bullet.get("type") == "boss_pressure_bubble":
			var pos = Vector2(bullet["pos"]) - camera
			var phase = float(bullet.get("phase", 0.0))
			var radius = float(bullet.get("radius", 18.0)) * (1.0 + sin(game.time_alive * 15.0 + phase) * 0.07)
			game.Boss1VFX.streak(game, pos - Vector2(bullet.get("dir", Vector2.LEFT)) * radius * 3.6, pos, Color(0.2, 0.86, 1.0, 0.62), radius * 0.8)
			game.Boss1VFX.bubble(game, pos, radius, game.time_alive + phase, game.Boss1VFX.CYAN, game._get_boss_wave_quality_profile() == "LOW")
		elif bullet.get("type") == "cout_attack_speed":
			var pos = Vector2(bullet["pos"]) - camera
			var phase = float(bullet.get("phase", 0.0))
			var radius = float(bullet.get("radius", 14.0))
			game.draw_circle(pos, radius + 12.0, Color(1.0, 0.52, 0.08, 0.18))
			game.draw_arc(pos, radius + 8.0, phase + game.time_alive * 8.0, phase + game.time_alive * 8.0 + PI * 1.65, 28, Color(1.0, 0.8, 0.22, 0.9), 3.0)
			game.draw_line(pos - Vector2(bullet.get("dir", Vector2.RIGHT)) * 16.0, pos + Vector2(bullet.get("dir", Vector2.RIGHT)) * 10.0, Color(1.0, 0.95, 0.7, 0.84), 3.0)
		elif bullet.get("type") == "reflected_player":
			var pos = Vector2(bullet["pos"]) - camera
			var phase = float(bullet.get("phase", 0.0))
			var radius = float(bullet.get("radius", 11.0))
			game.draw_circle(pos, radius + 12.0, Color(0.54, 0.92, 1.0, 0.18))
			game.draw_circle(pos, radius, Color(0.82, 1.0, 1.0, 0.42))
			game.draw_arc(pos, radius + 6.0, - phase - game.time_alive * 9.0, - phase - game.time_alive * 9.0 + TAU * 0.7, 24, Color(0.96, 1.0, 1.0, 0.94), 2.6)
		elif bullet.get("type") == "frost_shard":
			var pos: Vector2 = bullet["pos"] - camera
			var dir: Vector2 = bullet["dir"]
			game.draw_line(pos - dir * 44.0, pos, Color(0.04, 0.13, 0.24, 0.64), 9.0)
			game.draw_line(pos - dir * 34.0, pos, Color(0.35, 0.88, 1.0, 0.56), 4.0)
			game.Boss2VFX.crystal(game, pos, dir, 15.0)
		else:
			var t = 0.5 + sin(float(bullet["phase"])) * 0.5
			var c = Color(0.45 + t * 0.28, 0.42, 0.5 + t * 0.5)
			game.draw_circle(bullet["pos"] - camera, 9, c)
			game.draw_circle(bullet["pos"] - camera, 16, Color(0.54, 0.16, 0.9, 0.22))
	game.runtime_enemy_projectile_batch_renderer.submit(game.get_canvas_item(), game)


static func _draw_miasma_eye_mask(game: Node2D, viewport: Vector2, openness: float) -> void :
	Miasma.eyelids(game, viewport, openness)


static func _draw_miasma_darkness_fog(game: Node2D, player_screen: Vector2, viewport: Vector2) -> void :
	Miasma.darkness(game, player_screen, viewport)


static func _draw_miasma_qte_cheese_gunk(game: Node2D, viewport: Vector2, openness: float) -> void :
	Miasma.cheese(game, viewport, openness)


static func _draw_miasma_faith_link(game: Node2D, camera: Vector2) -> void :
	Miasma.faith_link(game, camera)


static func _draw_umbra_miasma_overlay(game: Node2D, viewport: Vector2, camera: Vector2) -> void :
	if not game._is_umbra_miasma_active():
		return
	var center: Vector2 = game.player_pos - camera
	var inner_r: float = 120.0 + sin(game.time_alive * 3.2) * 6.0


	game.draw_rect(Rect2(Vector2.ZERO, viewport), Color(0.02, 0.07, 0.03, 0.32), true)


	for i in range(12):
		var ang: float = game.time_alive * 0.45 + float(i) * (TAU / 12.0)
		var dist: float = inner_r + 45.0 + sin(game.time_alive * 1.8 + float(i) * 1.3) * 22.0
		var mist_pos: Vector2 = center + Vector2.from_angle(ang) * dist
		var mist_radius: float = 34.0 + sin(game.time_alive * 2.2 + float(i)) * 10.0
		game.draw_circle(mist_pos, mist_radius, Color(0.04, 0.16, 0.06, 0.14))
		game.draw_circle(mist_pos + Vector2(sin(ang) * 6.0, cos(ang) * 6.0), mist_radius * 0.6, Color(0.14, 0.42, 0.12, 0.1))


	var pulse: float = 0.5 + 0.5 * sin(game.time_alive * 4.0)
	game.draw_arc(center, inner_r, 0.0, TAU, 72, Color(0.18, 0.52, 0.16, 0.35 + pulse * 0.15), 3.0, true)
	game.draw_arc(center, inner_r + 14.0, - game.time_alive * 0.8, TAU - game.time_alive * 0.8, 64, Color(0.38, 0.82, 0.26, 0.22 + pulse * 0.12), 1.5, true)
	game.draw_arc(center, inner_r - 12.0, game.time_alive * 1.1, game.time_alive * 1.1 + PI * 1.4, 48, Color(0.58, 0.95, 0.32, 0.28), 2.0, true)


	for i in range(20):
		var ang: float = game.time_alive * (0.8 + float(i % 5) * 0.2) + float(i) * (TAU / 20.0)
		var orbit_dist: float = inner_r * (0.35 + 0.58 * fposmod(float(i) * 0.17 + game.time_alive * 0.12, 1.0))
		var particle_pos: Vector2 = center + Vector2(cos(ang), sin(ang)) * orbit_dist
		var spore_size: float = 3.0 + sin(game.time_alive * 3.0 + i) * 1.2
		game.draw_circle(particle_pos, spore_size * 2.0, Color(0.12, 0.45, 0.1, 0.3))
		game.draw_circle(particle_pos, spore_size, Color(0.48, 0.92, 0.28, 0.85))
		game.draw_circle(particle_pos + Vector2(-0.8, -0.8), spore_size * 0.4, Color(0.85, 1.0, 0.65, 0.95))


static func _draw_procedural_lightning_bolt(game: Node2D, from: Vector2, to_angle: float, max_dist: float, color: Color, thickness: float, b_seed: int) -> void :
	Lightning.bolt(game, from, from + Vector2.from_angle(to_angle) * max_dist, b_seed, game.time_alive, color, color.a, thickness)


static func _draw_network_rewind_visuals(game: Node2D, camera: Vector2) -> void :
	for visual in game.net_remote_rewind_visuals:
		var duration = maxf(0.01, float(visual.get("duration", game.BOSS1_CLOCK_TRAVEL_TIME + game.BOSS1_CLOCK_TURN_TIME)))
		var elapsed = float(visual.get("elapsed", 0.0))
		var progress = clampf(elapsed / duration, 0.0, 1.0)
		var fade = clampf(minf(progress * 4.0, float(visual.get("life", 0.0)) / duration * 3.0), 0.0, 1.0)
		var from_pos = Vector2(visual.get("from", Vector2.ZERO))
		var to_pos = Vector2(visual.get("to", from_pos))
		var boss_screen = Vector2(visual.get("boss_pos", game.boss_pos)) - camera
		var color = game._chrono_variant_color(int(visual.get("variant", 0)))
		var current = from_pos.lerp(to_pos, smoothstep(0.0, 1.0, progress))
		var from_screen = from_pos - camera
		var to_screen = to_pos - camera
		var current_screen = current - camera
		game.draw_line(from_screen, to_screen, Color(0.04, 0.11, 0.18, 0.46 * fade), 12.0, true)
		game.draw_line(from_screen, to_screen, Color(color.r, color.g, color.b, 0.62 * fade), 4.0, true)
		game.draw_line(boss_screen, current_screen, Color(0.32, 0.88, 1.0, 0.22 * fade), 2.0, true)
		for echo_index in range(5):
			var echo_t = clampf(progress - float(echo_index) * 0.1, 0.0, 1.0)
			var echo_pos = from_pos.lerp(to_pos, smoothstep(0.0, 1.0, echo_t)) - camera
			var alpha = (0.3 - float(echo_index) * 0.045) * fade
			game._draw_entity_fit(game._player_texture(), echo_pos, Vector2(74, 88), Color(0.42, 0.92, 1.0, alpha), game._should_flip_player_sprite())
		game.draw_circle(current_screen, 44.0 + sin(game.time_alive * 9.0) * 4.0, Color(color.r, color.g, color.b, 0.09 * fade))
		game.draw_arc(current_screen, 47.0, - game.time_alive * 3.0, TAU - game.time_alive * 3.0, 48, Color(color.r, color.g, color.b, 0.72 * fade), 3.0)
		game.draw_arc(current_screen, 58.0, game.time_alive * 2.0, TAU + game.time_alive * 2.0, 54, Color(0.82, 1.0, 1.0, 0.36 * fade), 2.0)
		game._draw_centered("REWIND", current_screen + Vector2(0, -64), 13, Color(0.82, 1.0, 1.0, 0.9 * fade))


static func _draw_teleport_preview(game: Node2D, viewport: Vector2, camera: Vector2) -> void :
	var dest = game._desktop_dash_target() if game.desktop_aim_action == "dash" else game._teleport_destination_from_drag(game.teleport_drag_screen, viewport)
	var a = game.player_pos - camera
	var b = dest - camera
	if game.manifestation_key == "lacerante":
		game.draw_line(a, b, Color(0.25, 0.95, 1.0, 0.72), 8)
		game.draw_line(a, b, Color(1.0, 0.14, 0.95, 0.42), 3)
	else:
		game.draw_arc(a, 18.0, - game.time_alive * 3.0, TAU - game.time_alive * 3.0, 36, Color(0.25, 0.95, 1.0, 0.44), 2.0)
	game.draw_circle(b, 28, Color(0.05, 0.85, 1.0, 0.22))
	game.draw_arc(b, 34, 0, TAU, 48, Color(0.8, 0.15, 1.0, 0.88), 4)


## Chao do mundo da fase (hazards, ambientes, ataques de chefe, capsula). Fora
## da oficina do Mercador apenas: la dentro o mundo da fase nao esta carregado.
static func _draw_phase_world_ground(game: Node2D, camera: Vector2) -> void:
	game._draw_parasite_spit_zones(camera)
	game._draw_phase6_pustule_pools(camera)
	game._draw_phase7_ember_patches(camera)
	if game.current_phase == RTSertaoController.PHASE:
		RTSertaoPresentation.draw_ground(game, camera)
	if game.current_phase == RTCriptaController.PHASE:
		RTCriptaPresentation.draw_ground(game, camera)
	if game.current_phase == RTBaileController.PHASE:
		RTBailePresentation.draw_ground(game, camera)
	else:
		RTBaileCrowdPresentation.hide(game)
	game._draw_boss7_flame_waves(camera)
	game._draw_boss7_ultimate(camera)
	game._draw_boss7_ground_indicators(camera)
	game._draw_boss2_environment(camera)
	game._draw_phase3_environment(camera)
	game._draw_phase4_environment(camera)
	game._draw_phase5_environment(camera)
	if game.boss1_rain_active and game.current_phase == 2:
		game._draw_weather_precipitation(camera)
	game._draw_boss_attacks(camera)
	game._draw_boss6_miasma_ultimate(camera)
	game._draw_boss3_faith_link(camera)
	game._draw_boss1_rewind_world(camera)
	game._draw_network_rewind_visuals(camera)
	_draw_bargain_capsule(game, camera)
