extends SceneTree

## Quadros do GIF da Acorrentada (05/12). Monte com:
##   python3 .agent_logs/gifs/make_acorrentada_gifs.py
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/acorrentada_gif_capture.gd [-- --scene=golpes]
## Cenas:
## - entrada: queda inicial e aterrissagem com os quadros proprios da Acorrentada.
## - golpes: correntes paradas (prontas), corrida arrastando com faisca e Impulso
##   acendendo a ponta, giro 360, golpe andando, combo chicote/chicote/arco, Agarrao em
##   inimigo pequeno (puxa) e grande (vai ate ele), corrente em recarga.
## - parry: seta amarela -> parry certo (close, camera lenta, tremor, contra-golpe),
##   seta vermelha, ult pronta (brasas), ult ativa (incandescente) e Absorcao.
## - pulo: TP vira Pulo na fase 2: por cima de um objeto solido, de inimigos pequenos,
##   no meio de tiros (no ar nao toma dano) e barrado por um inimigo grande.
## Saida: .agent_logs/gifs/acorrentada/<cena>/f####.png e player.json (posicao dela na
## tela por quadro, para recortar de perto ao revisar as maos).

const OUT := "res://.agent_logs/gifs/acorrentada/"
const DT := 1.0 / 15.0
var game: Node
var frame := 0
var scene_dir := ""
var only := ""
var screen_pos: Array = []


func _initialize() -> void:
	OS.low_processor_usage_mode = false
	Engine.max_fps = 0
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(1280, 720)
	game = load("res://scenes/Main.tscn").instantiate()
	game.orientation_poll_timer = 9999.0
	root.add_child(game)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--scene="):
			only = argument.trim_prefix("--scene=")
	call_deferred("_run")


func _begin_scene(name: String) -> void:
	scene_dir = OUT + name + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(scene_dir))
	for old in DirAccess.get_files_at(ProjectSettings.globalize_path(scene_dir)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(scene_dir + old))
	frame = 0
	screen_pos.clear()


func _shot() -> void:
	root.size = Vector2i(1280, 720)
	game.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	frame += 1
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(scene_dir + "f%04d.png" % frame))
	# Posicao dela na tela (para recortar de perto ao revisar as maos).
	var on_screen: Vector2 = Vector2(game.player_pos) - Vector2(game._camera(Vector2(1280.0, 720.0)))
	screen_pos.append([roundi(on_screen.x), roundi(on_screen.y)])
	var file := FileAccess.open(ProjectSettings.globalize_path(scene_dir + "player.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(screen_pos))


func _record(seconds: float, step: Callable = Callable()) -> void:
	for i in range(int(round(seconds / DT))):
		if step.is_valid():
			step.call(i)
		_freeze_enemies()
		game._process(DT)
		await _shot()


func _freeze_enemies() -> void:
	for enemy in game.enemies:
		enemy["stun"] = maxf(float(enemy.get("stun", 0.0)), 0.2)
		enemy["hp"] = maxf(float(enemy.get("hp", 1.0)), 1.0e6)


func _fresh_run(keep_entry: bool = false) -> void:
	var index: int = game._manifestation_index_for_key("acorrentada", 0)
	game.active_character_key = game.CHARACTER_GEOVANA
	game.selected_manifestation = index
	game.unlocked_manifestation_ids["acorrentada"] = true
	game.forced_initial_phase = 1
	game.run_tutorial_enabled = false
	game._start_game()
	if game._tutorial_active():
		game._finish_tutorial(false)
	game.set_process(false)
	game.tutorial_state = game.TUTORIAL_STATE_NONE
	if not keep_entry:
		game.player_start_down_fall_timer = 0.0
		game.player_start_down_landing_timer = 0.0
	game.mode = "game"
	game.is_multiplayer = false
	game.enemies.clear()
	game.enemy_bullets.clear()
	game.spawn_timer = 9999.0
	game.shop_auto_enabled = false
	game.shop_rift_controller.allow_rift = false
	game.bargain_capsule_next_check_time = 1.0e9
	game.next_larapio_spawn_time = 1.0e9
	game.player_hp_max = 5000.0
	game.player_hp = 5000.0
	game.player_pos = Vector2(game.WORLD_SIZE) * 0.5
	game.camera_follow_initialized = false
	game.last_skill_time = -99.0
	game.last_secondary_time = game.time_alive


func _spawn(offset: Vector2, large: bool) -> Dictionary:
	game._spawn_enemy(game.ENEMY_COMMON, game.player_pos + offset)
	var enemy: Dictionary = game.enemies[game.enemies.size() - 1]
	enemy["pos"] = game.player_pos + offset
	enemy["elite"] = large
	enemy["hp"] = 1.0e6
	enemy["max_hp"] = 1.0e6
	return enemy


## Teclas simuladas (o toque falso e descartado por nao existir toque real).
func _move(dir: Vector2) -> void:
	_key(KEY_D, dir.x > 0.3)
	_key(KEY_A, dir.x < -0.3)
	_key(KEY_S, dir.y > 0.3)
	_key(KEY_W, dir.y < -0.3)
	Input.flush_buffered_events()


func _key(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)


func _wanted(name: String) -> bool:
	return only == "" or only == name


func _run() -> void:
	await process_frame
	game.startup_thanks_done = true
	game.vol_master = 0.0
	if _wanted("entrada"):
		await _capture_entry()
	if _wanted("golpes"):
		await _capture_strikes()
	if _wanted("parry"):
		await _capture_parry()
	if _wanted("pulo"):
		await _capture_jump()
	game.mode = "menu"
	print("ACORRENTADA_GIF_CAPTURE_DONE frames_dir=%s" % OUT)
	quit(0)


func _capture_entry() -> void:
	_fresh_run(true)
	_begin_scene("entrada")
	await _record(game.PLAYER_START_DOWN_FALL_TIME + game.PLAYER_START_DOWN_LAND_TIME + 0.2)


# ------------------------------------------------------------ golpes
func _capture_strikes() -> void:
	_fresh_run()
	_begin_scene("golpes")
	await _record(0.8)
	# Corrida: correntes arrastando, faiscas e a ponta acendendo com o Impulso.
	_move(Vector2(1.0, 0.0))
	await _record(1.4)
	_spawn(Vector2(220.0, -30.0), false)
	_spawn(Vector2(250.0, 60.0), false)
	await _record(0.2)
	game._try_attack() # Impulso cheio + correndo = giro 360
	await _record(0.7)
	_move(Vector2(0.4, 1.0).normalized())
	await _record(0.3)
	game._try_attack() # andando com pouco Impulso = combo (o salto do ataque saiu)
	await _record(0.6)
	_move(Vector2.ZERO)
	game.enemies.clear()
	_spawn(Vector2(170.0, 0.0), false)
	_spawn(Vector2(190.0, 70.0), false)
	_spawn(Vector2(160.0, -70.0), false)
	await _record(0.3)
	for i in range(3):
		game.last_attack_time = -99.0
		game._try_attack()
		await _record(0.55)
	# Agarrao: pequeno vem ate ela; depois o grande, e ela vai ate ele.
	game.enemies.clear()
	var small: Dictionary = _spawn(Vector2(-300.0, 0.0), false)
	await _record(0.3)
	game._use_skill(Vector2(small["pos"]))
	await _record(1.0)
	game.last_skill_time = -99.0
	game.enemies.clear()
	var big: Dictionary = _spawn(Vector2(330.0, 40.0), true)
	await _record(0.3)
	game._use_skill(Vector2(big["pos"]))
	await _record(1.3)


# ------------------------------------------------------------ parry e ult
func _bullet_from(offset: Vector2, speed_mult: float = 1.0) -> void:
	var origin: Vector2 = game.player_pos + offset
	game.enemy_bullets.append({"pos": origin, "dir": (Vector2(game.player_pos) - origin).normalized(), "life": 4.0, "damage": 40, "phase": 0.0, "type": "projetador", "speed_mult": speed_mult})


func _capture_parry() -> void:
	_fresh_run()
	_begin_scene("parry")
	_spawn(Vector2(-260.0, 0.0), false)
	await _record(0.5)
	_bullet_from(Vector2(-360.0, -20.0), 1.0)
	# Espera a seta ficar amarela forte e aperta o Reforco na hora certa.
	var pressed := false
	for i in range(40):
		var parry = game._acorrentada().parry
		if not pressed and not parry.threats.is_empty() and float(parry.threats[0]["eta"]) <= 0.24:
			game._try_arm_lacerante_empower()
			pressed = true
		_freeze_enemies()
		game._process(DT)
		await _shot()
		if pressed and not parry.cine_active() and parry.last_outcome == "success" and i > 6:
			break
	await _record(0.5)
	# Seta vermelha: tarde demais para apertar.
	_bullet_from(Vector2(300.0, -40.0), 1.6)
	await _record(1.4)
	# Ult pronta: brasas nos elos. Depois ativa: incandescente, queimacao e Absorcao.
	game.last_secondary_time = game.time_alive - 999.0
	await _record(1.0)
	game.enemies.clear()
	_spawn(Vector2(150.0, 0.0), false)
	_spawn(Vector2(-140.0, 60.0), false)
	_spawn(Vector2(40.0, -150.0), false)
	game._use_secondary_skill()
	await _record(0.9)
	for i in range(2):
		game.last_attack_time = -99.0
		game._try_attack()
		await _record(0.5)
	game.last_skill_time = -99.0
	game.player_hp = 3000.0
	game._use_skill()
	await _record(1.6)


# ------------------------------------------------------------ pulo (TP)
## Partida a esquerda de um objeto solido, com pouso livre depois dele.
func _prop_lane(jump_len: float) -> Vector2:
	var world: Vector2 = Vector2(game.WORLD_SIZE)
	var feet: Vector2 = RTMapPropColliders.PLAYER_FEET
	var y: float = 500.0
	while y < world.y - 500.0:
		var x: float = 500.0
		while x < world.x - 800.0:
			var start := Vector2(x, y)
			if RTMapPropColliders.distance_at(game, start + feet) > 40.0 and RTMapPropColliders.distance_at(game, start + Vector2(jump_len, 0.0) + feet) > 40.0:
				var d: float = 60.0
				while d < jump_len - 60.0:
					if RTMapPropColliders.distance_at(game, start + Vector2(d, 0.0) + feet) < -10.0:
						return start
					d += 8.0
			x += 48.0
		y += 48.0
	return Vector2(world) * 0.5


func _jump(dir: Vector2) -> void:
	game.tp_cooldown_pending = false
	game.last_dash_time = -999.0
	game._execute_teleport(Vector2(game.player_pos) + dir * float(game.PLAYER_DASH_DISTANCE))


func _capture_jump() -> void:
	_fresh_run()
	game._advance_to_phase(2)
	game.mode = "game"
	game.enemies.clear()
	game.enemy_bullets.clear()
	var jump_len: float = float(game.PLAYER_DASH_DISTANCE) * RTAcorrentadaJump.DISTANCE_RATIO
	game.player_pos = _prop_lane(jump_len)
	game.camera_follow_initialized = false
	_begin_scene("pulo")
	await _record(0.6)
	# Por cima do objeto solido (no chao ela seria barrada).
	_jump(Vector2.RIGHT)
	await _record(0.9)
	# Por cima de dois inimigos pequenos.
	_spawn(Vector2(110.0, -10.0), false)
	_spawn(Vector2(160.0, 20.0), false)
	await _record(0.4)
	_jump(Vector2.RIGHT)
	await _record(0.6)
	game.enemies.clear()
	await _record(0.3)
	# No meio de tiros: depois da decolagem, tiros rapidos cruzam o caminho; no ar ela
	# nao toma dano nem congela.
	game.enemies.clear()
	await _record(0.3)
	_jump(Vector2.RIGHT)
	await _record(0.07)
	for k in range(3):
		var origin: Vector2 = game.player_pos + Vector2(70.0 + 55.0 * k, -90.0)
		game.enemy_bullets.append({"pos": origin, "dir": Vector2(0.0, 1.0), "life": 0.5, "damage": 40, "phase": 0.0, "type": "projetador", "speed_mult": 3.0})
	await _record(0.9)
	# Inimigo grande barra o pulo.
	game.enemy_bullets.clear()
	game.player_freeze_visual_timer = 0.0
	game.player_stun_timer = 0.0
	_spawn(Vector2(140.0, 0.0), true)
	await _record(0.4)
	_jump(Vector2.RIGHT)
	await _record(0.6)
