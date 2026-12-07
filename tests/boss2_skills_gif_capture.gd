extends SceneTree

## Quadros dos GIFs do Boss 2 (geada e habilidades so de dano); montar com PIL.
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/boss2_skills_gif_capture.gd [-- only=icicles,toboggan,frost size=960x540]
## Saida: .agent_logs/gifs/boss2_skills/<cena>/f####.png
## Roda na sandbox de user:// (UserDataSandbox liga sozinho com tests/).

const Skills = preload("res://scripts/systems/bosses/boss2_frost_skills.gd")
const OUT := "res://.agent_logs/gifs/boss2_skills/"
const DT := 1.0 / 15.0
var game: Node
var frame := 0
var scene_dir := ""


func _initialize() -> void:
	OS.low_processor_usage_mode = false
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game = load("res://scenes/Main.tscn").instantiate()
	game.orientation_poll_timer = 9999.0
	root.add_child(game)
	call_deferred("_run")


func _args() -> Dictionary:
	var out := {}
	for arg in OS.get_cmdline_user_args():
		var parts := String(arg).split("=", true, 1)
		if parts.size() == 2:
			out[parts[0]] = parts[1]
	return out


func _run() -> void:
	await process_frame
	game.startup_thanks_done = true
	game.vol_master = 0.0
	var args := _args()
	var view := Vector2i(1280, 720)
	var wanted := String(args.get("size", "1280x720")).split("x")
	if wanted.size() == 2:
		view = Vector2i(int(wanted[0]), int(wanted[1]))
	for i in range(3):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
		DisplayServer.window_set_size(view)
		root.size = view
		await process_frame
	var only: Array = String(args.get("only", "icicles,toboggan,frost")).split(",")
	for scene in ["icicles", "toboggan", "frost"]:
		if only.has(scene):
			await call("_capture_" + scene)
	print("BOSS2_SKILLS_GIF_CAPTURE_DONE")
	quit(0)


func _begin_scene(name: String) -> void:
	scene_dir = OUT + name + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(scene_dir))
	for f in DirAccess.get_files_at(scene_dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(scene_dir + f))
	frame = 0


func _shot() -> void:
	game.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	frame += 1
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(scene_dir + "f%04d.png" % frame))


func _fresh_boss2() -> void:
	game.forced_initial_phase = 2
	game.run_tutorial_enabled = false
	game._start_game()
	if game._tutorial_active():
		game._finish_tutorial(false)
	game.set_process(false)
	game.tutorial_state = game.TUTORIAL_STATE_NONE
	game.player_start_down_fall_timer = 0.0
	game.player_start_down_landing_timer = 0.0
	game.mode = "game"
	game.is_multiplayer = false
	game.enemies.clear()
	game.enemy_bullets.clear()
	game.spawn_timer = 9999.0
	game.arauto_spawned = true
	game.player_hp_max = 5000.0
	game.player_hp = 5000.0
	game.event_alert_timer = 0.0
	game.phase_started_at = game.time_alive
	game.boss_ready = true
	game.experimental_boss_altar_authorized = true
	game.experimental_boss_altar_used = true
	game.boss_call_timer = -1.0
	game._start_boss_call_local()
	game.boss_call_timer = 0.0
	game._update_boss_call(0.016)
	for i in range(300):
		if game.boss_entry_timer <= 0.0:
			break
		game.player_hp = game.player_hp_max
		game._process(0.05)
	game.enemies.clear()
	game.enemy_bullets.clear()
	game.boss_attacks.clear()
	game.boss2_ultimate_used = true
	game.boss2_snow_zones.clear()
	game.player_frost_stacks = 0
	game.player_frost_timer = 0.0
	game.player_stun_timer = 0.0
	game.player_control_immunity_timer = 0.0


## Segura o chefe parado (so a habilidade em curso anda).
func _hold(anchor: Vector2) -> void:
	game.boss_pos = anchor
	game.boss2_action_timer = 999.0
	game.boss_attack_timer = 999.0
	game.enemies.clear()
	game.spawn_timer = 9999.0


func _record(seconds: float, walk: Callable, hold: Callable) -> void:
	for i in range(int(seconds / DT)):
		game.player_hp = maxf(game.player_hp, game.player_hp_max * 0.5)
		hold.call(i)
		var dir: Vector2 = walk.call(i)
		if dir.length() > 0.01 and game.mode == "game" and game.player_stun_timer <= 0.0:
			game.last_facing = dir.normalized()
			game.player_pos = game._clamp_player_world(game.player_pos + dir.normalized() * float(game.player_speed) * float(game._environment_player_slow_mult()) * DT)
		game._process(DT)
		await _shot()


func _toward(target: Vector2) -> Vector2:
	var d: Vector2 = target - Vector2(game.player_pos)
	return d if d.length() > 8.0 else Vector2.ZERO


## Estalactites: 1a vez desvia (casa da 2a leva, depois volta para onde ja caiu);
## 2a vez fica parada e leva o golpe.
func _capture_icicles() -> void:
	_begin_scene("icicles")
	_fresh_boss2()
	var anchor: Vector2 = game.boss_pos
	var start: Vector2 = game._clamp_player_world(anchor + Vector2(330, 40))
	game.player_pos = start
	var hold := func(_i: int) -> void: _hold(anchor)
	await _record(0.4, func(_i): return Vector2.ZERO, hold)
	game._boss2_start_attack(Skills.ICICLE_KIND)
	var attack: Dictionary = game.boss_attacks[game.boss_attacks.size() - 1]
	var center := Vector2(attack["center"])
	var cell := float(attack["cell"])
	var under: Dictionary = {}
	for icicle in attack["icicles"]:
		if Vector2(icicle["pos"]).distance_to(center) < 1.0:
			under = icicle
	var center_wave: int = int(under.get("wave", 0))
	# Casa vizinha (a direita) e da outra leva.
	var side := center + Vector2(cell, 0)
	var first_target: Vector2 = side if center_wave == 0 else center
	var second_target: Vector2 = center if center_wave == 0 else side
	var warn := float(attack["warn"])
	var path := func(i: int) -> Vector2:
		var age := float(i) * DT
		return _toward(first_target) if age < warn + 0.15 else _toward(second_target)
	await _record(warn + float(attack["wave_gap"]) + 0.9, path, hold)
	# Segunda: fica parada no meio e leva.
	game._boss2_skills().reset()
	game._boss2_start_attack(Skills.ICICLE_KIND)
	attack = game.boss_attacks[game.boss_attacks.size() - 1]
	await _record(float(attack["duration"]) + 0.3, func(_i): return Vector2.ZERO, hold)


## Toboga: Geovana comeca no meio de uma faixa e passa para o vao.
func _capture_toboggan() -> void:
	_begin_scene("toboggan")
	_fresh_boss2()
	var anchor: Vector2 = game.boss_pos
	game.player_pos = game._clamp_player_world(anchor + Vector2(360, 30))
	var hold := func(_i: int) -> void: _hold(anchor)
	await _record(0.3, func(_i): return Vector2.ZERO, hold)
	game._boss2_start_attack(Skills.TOBOGGAN_KIND)
	var attack: Dictionary = game.boss_attacks[game.boss_attacks.size() - 1]
	var dir := Vector2(attack["sliders"][0]["dir"])
	var across := dir.orthogonal().abs()
	var lanes: Array = []
	for s in attack["sliders"]:
		lanes.append(Vector2(s["a"]).dot(across))
	lanes.sort()
	var me: float = Vector2(game.player_pos).dot(across)
	var nearest: float = lanes[0]
	for l in lanes:
		if absf(float(l) - me) < absf(nearest - me):
			nearest = float(l)
	var along: Vector2 = dir.abs()
	var on_lane: Vector2 = across * nearest + along * Vector2(game.player_pos).dot(along)
	game.player_pos = on_lane
	var gap: Vector2 = on_lane + across * Skills.TOBOGGAN_SPACING * 0.5
	var warn := float(attack["warn"])
	var path := func(i: int) -> Vector2:
		return Vector2.ZERO if float(i) * DT < warn * 0.55 else _toward(gap)
	await _record(float(attack["duration"]) + 0.2, path, hold)
	# Repete parada na faixa para mostrar o golpe.
	game._boss2_skills().reset()
	game.player_pos = on_lane
	game._boss2_start_attack(Skills.TOBOGGAN_KIND)
	attack = game.boss_attacks[game.boss_attacks.size() - 1]
	await _record(minf(float(attack["duration"]), 2.6), func(_i): return Vector2.ZERO, hold)


## Geada: 4 acertos que so gelam (cristais, pedrinhas e crosta crescem), a
## Geovana anda cada vez mais devagar e depois a geada derrete.
func _capture_frost() -> void:
	_begin_scene("frost")
	_fresh_boss2()
	var anchor: Vector2 = game.boss_pos
	var origin: Vector2 = game._clamp_player_world(anchor + Vector2(260, 0))
	game.player_pos = origin
	var sources := ["boss2_spin_spit", "boss2_hunt_mark", "boss2_blizzard_wave", "boss2_frost_chip", "boss2_spin_spit"]
	var hold := func(i: int) -> void:
		_hold(anchor)
		# Um acerto a cada 0,8 s nos primeiros 4 s.
		if i % 12 == 6 and i / 12 < sources.size():
			game._damage_player(20, String(sources[i / 12]))
	var path := func(i: int) -> Vector2:
		var leg: int = (i / 16) % 4
		return [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP][leg]
	await _record(9.0, path, hold)
