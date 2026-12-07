extends SceneTree

## Quadros dos visuais do lote 27/11-B (montar os GIFs com PIL depois):
## - crab: ultimate do Caranguejo (onda que acelera, relampagos que perseguem,
##   6 jatos d'agua depois da onda evitada);
## - cord: cordao da Pustula errando, recolhendo, relancando e se desintegrando;
## - guides: seta das capsulas (missao) e seta da maquina de DNA na oficina;
## - skip: PULAR na conversa do Mercador e no tutorial; HUD da Fratura em m:ss.
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/batch_nov27b_gif_capture.gd
## Saida: .agent_logs/gifs/nov27b/<cena>/f####.png
## Saves: guarda o conteudo dos arquivos de user:// e regrava so se havia
## conteudo; arquivo novo criado aqui NAO e apagado (fica para ser movido).

const OUT := "res://.agent_logs/gifs/nov27b/"
const DT := 1.0 / 15.0
const GUARDED := ["user://hud_config.save", "user://merchant_npc.cfg", "user://story_progress.cfg", "user://quantum_chips.cfg", "user://card_unlocks.save", "user://player_progress_cache.json", "user://tutorial_guide.cfg"]
var game: Node
var frame := 0
var scene_dir := ""
var saved: Dictionary = {}


func _initialize() -> void:
	for path in GUARDED:
		if FileAccess.file_exists(path):
			var bytes := FileAccess.get_file_as_bytes(path)
			if bytes.size() > 0:
				saved[path] = bytes
	root.size = Vector2i(1280, 720)
	game = load("res://scenes/Main.tscn").instantiate()
	game.orientation_poll_timer = 9999.0
	root.add_child(game)
	call_deferred("_run")


func _restore_saves() -> void:
	for path in saved.keys():
		var file := FileAccess.open(String(path), FileAccess.WRITE)
		if file != null:
			file.store_buffer(saved[path])
			file.close()


func _begin_scene(name: String) -> void:
	scene_dir = OUT + name + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(scene_dir))
	frame = 0


func _shot() -> void:
	game.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	frame += 1
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(scene_dir + "f%04d.png" % frame))


func _record(seconds: float, step: Callable = Callable(), simulate := true) -> void:
	for i in range(int(seconds / DT)):
		if step.is_valid():
			step.call(i)
		if simulate:
			game._process(DT)
		await _shot()


func _fresh_run(phase: int = 1) -> void:
	game.forced_initial_phase = phase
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
	game.spawn_timer = 9999.0
	game.player_hp_max = 5000.0
	game.player_hp = 5000.0


func _run() -> void:
	await process_frame
	game.startup_thanks_done = true
	game.vol_master = 0.0
	# --  only=cord,skip  (argumentos de usuario) refaz so essas cenas.
	var only: Array = []
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("only="):
			only = String(arg).trim_prefix("only=").split(",")
	if only.is_empty() or only.has("crab"):
		await _capture_crab()
	if only.is_empty() or only.has("cord"):
		await _capture_cord()
	if only.is_empty() or only.has("guides"):
		await _capture_guides()
	if only.is_empty() or only.has("skip"):
		await _capture_skip()
	game.mode = "menu"
	_restore_saves()
	print("NOV27B_GIF_CAPTURE_DONE")
	quit(0)


# ------------------------------------------------------------ Caranguejo
func _crab_step(_i: int) -> void:
	game.player_hp = game.player_hp_max
	var wave: Dictionary = game.boss1_time_wave
	if wave.is_empty():
		return
	var origin: Vector2 = Vector2(wave["origin"])
	var r: float = float(wave.get("radius", 0.0))
	var dir: float = float(wave.get("direction", 1.0))
	var to: Vector2 = game.player_pos - origin
	if to.length() < 1.0:
		to = Vector2(1, 0)
	var d: float = to.length()
	# Simula o TP por cima da onda (passar pela linha sem tocar nela).
	if dir > 0.0 and d > r and d - r < 140.0:
		game.player_pos = origin + to.normalized() * maxf(60.0, r - 110.0)
		game.last_dash_time = game.time_alive
	elif dir < 0.0 and d < r and r - d < 140.0:
		game.player_pos = origin + to.normalized() * (r + 110.0)
		game.last_dash_time = game.time_alive
	else:
		# Anda de lado: os relampagos vem atras.
		game.player_pos = game._clamp_player_world(game.player_pos + to.normalized().orthogonal() * 150.0 * DT)


func _capture_crab() -> void:
	_begin_scene("crab")
	_fresh_run(1)
	game.boss_active = true
	game.boss_dead = false
	game.boss_entry_timer = 0.0
	game.boss_hp_max = 20000.0
	game.boss_hp = 4000.0
	game.boss1_rewind_cooldown = 0.0
	game.boss1_absorb_cooldown = 999.0
	game.boss_pos = Vector2(1500, 1000)
	game.player_pos = Vector2(1500, 1240)
	game.early_boss_controller.start_boss1_time_wave()
	await _record(9.0, _crab_step)
	# Depois da onda evitada: os 6 jatos.
	await _record(6.5, func(i: int) -> void:
		game.player_hp = game.player_hp_max
		game.boss1_absorb_cooldown = 999.0
		game.player_pos = game._clamp_player_world(game.player_pos + Vector2(0.0, 1.0).rotated(float(i) * 0.05) * 120.0 * DT))
	game.boss_active = false
	print("CRAB frames=", frame, " jets=", game.early_boss_controller.tide_ult.volleys_fired)


# ------------------------------------------------------------ cordao
func _capture_cord() -> void:
	_begin_scene("cord")
	_fresh_run(6)
	game.fossil_pustule_tether.configure(game)
	game._spawn_enemy(game.ENEMY_FOSSIL_PUSTULE, Vector2(1300, 900))
	var p: Dictionary = game.enemies[-1]
	p["pos"] = Vector2(1300, 900)
	p["speed"] = 0.0
	p["pustule_mature_time"] = 99.0
	p["pustule_spit_cd"] = 0.3
	game.player_pos = Vector2(1700, 900)
	# A cada lancamento ela desvia de lado (como um TP): o cordao passa do
	# ponto mirado, volta e a pustula relanca.
	var dodge := [1.0]
	await _record(7.0, func(_i: int) -> void:
		game.player_hp = game.player_hp_max
		p["speed"] = 0.0
		p["pos"] = Vector2(1300, 900)
		for b in game.enemy_bullets:
			if String(b.get("type", "")) == RTFossilPustuleTether.SPIT_TYPE and not b.has("capture_seen"):
				b["capture_seen"] = true
				game.player_pos = Vector2(1700, 900 + 230.0 * float(dodge[0]))
				dodge[0] = -float(dodge[0])
		if game.fossil_pustule_tether.is_pulling():
			game.fossil_pustule_tether.reset())
	# Pustula morre com o cordao no ar: desintegra.
	p["pustule_spit_cd"] = 0.0
	await _record(0.6, func(_i: int) -> void:
		game.player_hp = game.player_hp_max
		p["pos"] = Vector2(1300, 900))
	p["hp"] = 0.0
	await _record(1.6, func(_i: int) -> void: game.player_hp = game.player_hp_max)
	print("CORD frames=", frame)


# ------------------------------------------------------------- setas
func _capture_guides() -> void:
	_begin_scene("guides")
	_fresh_run(1)
	var npc: RTMerchantNpc = game._merchant_npc()
	npc.mission_offered = true
	npc.mission_done = false
	game.player_pos = Vector2(500, 500)
	game._spawn_bargain_capsule(Vector2(2600, 1800))
	await _record(2.6, func(i: int) -> void:
		game.player_hp = game.player_hp_max
		game.player_pos += Vector2(70.0, 40.0) * DT)
	# Oficina: DNA no banco, seta ate a maquina.
	var dim: RTMerchantDimension = game._merchant_dimension()
	npc.seen["intro"] = true
	npc.seen["cripta"] = true
	npc.seen["stolen"] = true
	npc.mission_done = true
	dim.dna.bank[1] = 1
	dim.dna.bank[3] = 1
	dim.dna.presented = true
	dim.enter()
	dim.talked_this_visit = true
	game.player_pos = Vector2(1380, 220)
	var target: Vector2 = RTBossDnaMachine.POS + Vector2(140, -40)
	await _record(4.2, func(_i: int) -> void:
		game._dialogue().clear()
		game.player_pos = game.player_pos.move_toward(target, 300.0 * DT))
	dim.leave(false)
	print("GUIDES frames=", frame)


# ------------------------------------------------------- pular / HUD
func _capture_skip() -> void:
	_begin_scene("skip")
	_fresh_run(1)
	var dim: RTMerchantDimension = game._merchant_dimension()
	dim.enter()
	game.player_pos = RTMerchantDimension.MERCHANT_POS + Vector2(120, 40)
	game._dialogue().start([
		{"who": "mercador", "text": "Quintiliano Bussolaro, terceiro da linhagem, mercador de sete camadas. Pode me chamar de Bússola."},
		{"who": "mercador", "text": "E relaxa: aqui dentro o tempo não corre. Lá fora o seu relógio fica parado esperando você voltar."},
		{"who": "mercador", "text": "Mais alguma coisa?", "choices": [{"label": "COMPRAR", "id": "buy"}, {"label": "NADA AGORA", "id": "leave"}]},
	])
	var talk: RTDialogueController = game._dialogue()
	await _record(1.6, func(_i: int) -> void: talk.update(DT), false)
	talk.skip_rest()
	await _record(1.2, func(_i: int) -> void: talk.update(DT), false)
	talk.clear()
	dim.leave(false)
	# Tutorial no passo pratico com o PULAR TUTORIAL.
	game.tutorial_state = game.TUTORIAL_STATE_OFFER
	game._accept_tutorial_offer(true)
	game._continue_tutorial_story()
	await _record(1.6, func(_i: int) -> void: game.player_hp = game.player_hp_max)
	game._tutorial_guide().skip_now()
	# HUD da Fratura em minutos.
	game._phase_flow()._spawn_phase_fragment(game.player_pos + Vector2(400, 0), 2)
	await _record(1.6, func(_i: int) -> void: game.player_hp = game.player_hp_max)
	game.phase_fragment.clear()
	print("SKIP frames=", frame)
