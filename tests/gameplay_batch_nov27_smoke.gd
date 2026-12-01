extends SceneTree

## Lote de 2026-11-27: objetos da oficina pesados, ULT da Eletrica em 25 s,
## cordao da Pustula Ossea (some com ela morta, stun de 1,2 s na pegada),
## desbloqueios (aviso so com icone, resumo da partida, NOVO na loja),
## chamar o boss limpa o mapa e a Matriarca da Chaga anda pelo mapa todo.
## godot4 --headless --path . --script tests/gameplay_batch_nov27_smoke.gd

const UserFileGuard = preload("res://tests/support/user_file_guard.gd")
const DT := 1.0 / 30.0
const NEWS_PATH := "user://unlock_news_smoke.cfg"

var game: Node
var failures: Array[String] = []
var guards: Array = []


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error("GAMEPLAY_BATCH_NOV27_FAIL " + message)


func _initialize() -> void:
	for path in ["user://hud_config.save", "user://interrupted_run.save", "user://merchant_npc.cfg", "user://story_progress.cfg", "user://quantum_chips.cfg", "user://card_unlocks.save", "user://unlock_news.cfg", "user://player_progress_cache.json"]:
		guards.append(UserFileGuard.new(path))
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _fresh_run(phase: int = 1) -> void:
	game.forced_initial_phase = phase
	game.run_tutorial_enabled = false
	game._start_game()
	if game._tutorial_active():
		game._finish_tutorial(false)
	game.set_process(false)
	game.tutorial_state = game.TUTORIAL_STATE_NONE
	game.mode = "game"
	game.is_multiplayer = false
	game.player_start_down_fall_timer = 0.0
	game.player_start_down_landing_timer = 0.0
	game.fossil_pustule_tether.configure(game)
	game.fossil_pustule_tether.reset()


func _frames(count: int) -> void:
	for _i in range(count):
		game.player_hp_max = maxi(int(game.player_hp_max), 9999999)
		game.player_hp = game.player_hp_max
		game._process(DT)


func _run() -> void:
	await process_frame
	game.startup_thanks_done = true
	game.vol_master = 0.0
	game.unlock_feed.save_path = NEWS_PATH
	_check_workshop_props_are_heavy()
	_check_eletrica_ult_cooldown()
	_check_pustule_cord_vanishes_with_pustule()
	_check_pustule_pull_stuns()
	_check_unlock_feed()
	_check_boss_call_keeps_map_clear()
	_check_boss6_roams_whole_map()
	game.mode = "menu"
	game._cleanup_runtime_resources()
	root.remove_child(game)
	game.free()
	game = null
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(NEWS_PATH))
	for guard in guards:
		guard.restore()
	if failures.is_empty():
		print("GAMEPLAY_BATCH_NOV27_SMOKE_OK")
		quit(0)
	else:
		print("GAMEPLAY_BATCH_NOV27_SMOKE_FAILED ", failures)
		quit(1)


# ------------------------------------------------------------------ item 1
func _check_workshop_props_are_heavy() -> void:
	_fresh_run(1)
	var dim: RTMerchantDimension = game._merchant_dimension()
	_check(dim.enter(), "nao entrou na oficina")
	var physics: RTMerchantWorkshopPhysics = dim.physics
	var tested := 0
	for body in physics.drawable_bodies():
		if bool(body["ghost"]) or not RTMerchantWorkshopPhysics.SMALL_PROP_RADIUS.has(String(body["name"])):
			continue
		tested += 1
		var home: Vector2 = Vector2(body["pos"])
		game.player_pos = home + Vector2(-90, 0)
		var pushed: Vector2 = game._clamp_player_world(home + Vector2(-4, 0))
		_check(pushed.distance_to(home) >= float(body["radius"]) + RTMerchantWorkshopPhysics.PLAYER_RADIUS - 0.5, "Geovana atravessou " + String(body["name"]))
		_check(Vector2(body["pos"]) == home, String(body["name"]) + " saiu do lugar com o empurrao")
		# Disparo em cheio no objeto tambem nao o move.
		game.bullets.append({"pos": home, "dir": Vector2.RIGHT, "life": 1.0, "damage": 1.0})
	for i in range(30):
		dim.update(DT)
	for body in physics.drawable_bodies():
		_check(Vector2(body["pos"]) == Vector2(body["home"]), String(body["name"]) + " se mexeu sozinho ou com disparo")
	_check(tested >= 10, "poucas miudezas testadas na oficina: %d" % tested)
	game.bullets.clear()
	dim.leave(false)


# ------------------------------------------------------------------ item 2
func _check_eletrica_ult_cooldown() -> void:
	_fresh_run(1)
	game.active_character_key = game.CHARACTER_GEOVANA
	game.manifestation_key = "eletrica"
	_check(is_equal_approx(game._secondary_skill_cooldown_base(), 25.0), "ULT da Eletrica nao recarrega em 25 s: %.2f" % game._secondary_skill_cooldown_base())


# ------------------------------------------------------------------ item 3
func _spawn_pustule(pos: Vector2) -> Dictionary:
	game._spawn_enemy(game.ENEMY_FOSSIL_PUSTULE, pos)
	var pustule: Dictionary = game.enemies.back()
	pustule["pustule_mature_time"] = 99.0
	return pustule


func _check_pustule_cord_vanishes_with_pustule() -> void:
	_fresh_run(6)
	game.enemies.clear()
	game.enemy_bullets.clear()
	game.spawn_timer = 9999.0
	var pustule: Dictionary = _spawn_pustule(game.player_pos + Vector2(520, 0))
	game._fire_fossil_pustule_spit(pustule, game.player_pos)
	var cord: Dictionary = game.enemy_bullets.back()
	_check(String(cord.get("type", "")) == "pustula_fossil_spit", "cordao em voo nao nasceu")
	pustule["hp"] = 0.0
	game.fossil_pustule_tether.update(DT)
	_check(float(cord.get("life", 1.0)) <= 0.0, "cordao em voo seguiu depois da pustula morrer")
	# Puxao em andamento: a pustula morre e o cordao some na hora, sem estalo.
	game.enemies.clear()
	game.enemy_bullets.clear()
	var puller: Dictionary = _spawn_pustule(game.player_pos + Vector2(600, 0))
	var tether: RTFossilPustuleTether = game.fossil_pustule_tether
	_check(tether.begin(puller), "puxao do cordao nao comecou")
	tether.update(DT)
	puller["hp"] = 0.0
	tether.update(DT)
	_check(not tether.is_pulling(), "cordao continuou puxando com a pustula morta")
	_check(game.player_stun_timer <= 0.0, "pustula morta no caminho atordoou a Geovana")


func _check_pustule_pull_stuns() -> void:
	_fresh_run(6)
	game.enemies.clear()
	game.enemy_bullets.clear()
	game.spawn_timer = 9999.0
	game.player_stun_timer = 0.0
	var pustule: Dictionary = _spawn_pustule(game.player_pos + Vector2(420, 0))
	var tether: RTFossilPustuleTether = game.fossil_pustule_tether
	_check(tether.begin(pustule), "puxao nao comecou")
	var t := 0.0
	while tether.is_pulling() and t < 2.0:
		tether.update(DT)
		t += DT
	_check(bool(pustule.get("pustule_exploded", false)), "pustula nao estourou na chegada")
	var expected: float = game._hostile_control_duration(RTFossilPustuleTether.STUN_TIME)
	_check(absf(game.player_stun_timer - expected) < 0.01, "stun da pegada errado: %.2f (esperado %.2f)" % [game.player_stun_timer, expected])
	_check(is_equal_approx(RTFossilPustuleTether.STUN_TIME, 1.2), "stun base da pustula nao e 1,2 s")


# ------------------------------------------------------------------ item 5
func _check_unlock_feed() -> void:
	_fresh_run(1)
	var feed: RTUnlockFeed = game.unlock_feed
	_check(feed.run_unlocks.is_empty(), "resumo de desbloqueios nao zerou no inicio da partida")
	var locked_id := ""
	for card_id in game.CARD_UNLOCK_RULES.keys():
		if not bool(game.unlocked_card_ids.get(card_id, false)) and not game._find_card_by_id(String(card_id)).is_empty():
			locked_id = String(card_id)
			break
	_check(locked_id != "", "nenhum item bloqueado para testar")
	if locked_id == "":
		return
	game.unlock_notifications.clear()
	_check(game._unlock_card_by_id(locked_id), "desbloqueio do item falhou")
	_check(game.unlock_notifications.size() == 1, "aviso de desbloqueio nao entrou na fila")
	_check(feed.run_unlocks.size() == 1 and String(feed.run_unlocks[0].get("name", "")) != "", "resumo da partida nao guardou o item")
	_check(feed.run_unlocks[0].get("icon", null) is Texture2D, "resumo da partida sem icone do item")
	_check(feed.unseen_card_ids.has(locked_id), "item desbloqueado nao ficou marcado como NOVO")
	var card: Dictionary = game._find_card_by_id(locked_id).duplicate(true)
	# Primeira loja em que aparece: NOVO nesta visita e nunca mais.
	feed.begin_shop_visit()
	_check(not feed.is_new_in_shop(card), "NOVO antes de aparecer na loja")
	feed.note_shop_cards([card])
	_check(feed.is_new_in_shop(card), "item novo apareceu na loja sem a etiqueta NOVO")
	_check(not feed.unseen_card_ids.has(locked_id), "item continuou novo para as proximas lojas")
	var reloaded := RTUnlockFeed.new()
	reloaded.save_path = NEWS_PATH
	reloaded.note_shop_cards([card])
	_check(not reloaded.is_new_in_shop(card), "estado NOVO nao persistiu visto")
	feed.begin_shop_visit()
	feed.note_shop_cards([card])
	_check(not feed.is_new_in_shop(card), "NOVO apareceu de novo numa segunda loja")
	# Pendente persistido: outra instancia le o arquivo.
	feed.mark_card_new("teste_persistencia")
	var other := RTUnlockFeed.new()
	other.save_path = NEWS_PATH
	other.note_shop_cards([{"id": "teste_persistencia"}])
	_check(other.is_new_in_shop({"id": "teste_persistencia"}), "item NOVO pendente nao persistiu")
	# Reinicio de partida limpa o resumo.
	game.unlocked_card_ids.erase(locked_id)
	_fresh_run(1)
	_check(feed.run_unlocks.is_empty(), "resumo nao zerou na partida seguinte")


# ------------------------------------------------------------------ item 6
func _forced_echo_mimics(frames: int) -> int:
	var cripta: RTCriptaController = game.cripta_controller
	var mimics := 0
	for i in range(frames):
		cripta.echo_timer = 0.0
		cripta.echoes.clear()
		for e in game.enemies.duplicate():
			if String(e.get("type", "")) == RTCriptaController.MIMICA:
				mimics += 1
				game.enemies.erase(e)
		_frames(1)
	return mimics


func _check_boss_call_keeps_map_clear() -> void:
	_fresh_run(RTCriptaController.PHASE)
	game.spawn_timer = 0.0
	_frames(150)
	game.phase_started_at = game.time_alive - 60.0
	# Sanidade: fora da luta os ecos ainda viram Mimica as vezes.
	_check(_forced_echo_mimics(60) > 0, "ecos da Cripta deixaram de virar Mimica fora da luta")
	_check(not game.enemies.is_empty(), "fase 9 sem inimigos antes do chamado")
	game.boss_ready = true
	game.experimental_boss_altar_authorized = true
	_check(game._boss_call_can_start(false), "chamado do boss bloqueado na fase 9")
	game._start_boss_call()
	_check(game.mode == "boss_call", "chamado do boss nao comecou")
	_check(game.enemies.is_empty(), "chamar o boss deixou %d inimigos no mapa" % game.enemies.size())
	# Contagem + luta: os ecos seguem, mas nenhum vira inimigo.
	var mimics := _forced_echo_mimics(240)
	_check(game.boss_active, "boss da fase 9 nao entrou")
	_check(mimics == 0, "Mimica nasceu %d vezes depois do chamado do boss" % mimics)


# ------------------------------------------------------------------ item 7
func _check_boss6_roams_whole_map() -> void:
	_fresh_run(6)
	game.enemies.clear()
	game.boss_ready = true
	game.boss_call_timer = 0.05
	game.mode = "boss_call"
	var t := 0.0
	while game.mode == "boss_call" and t < 5.0:
		_frames(1)
		t += DT
	_frames(150)
	_check(game.boss_active, "Matriarca da Chaga nao entrou")
	var encounter: Rect2 = game.experimental_phase_controller.boss_encounter_rect()
	var stage = game.boss6_stage_controller
	# O altar muda de lugar: testa os cantos do mapa fora do retangulo dele.
	var world := Vector2(game.WORLD_SIZE)
	var corners: Array = []
	for corner in [Vector2(300, 300), world - Vector2(300, 300), Vector2(world.x - 300.0, 300.0), Vector2(300.0, world.y - 300.0)]:
		if not encounter.grow(150.0).has_point(corner):
			corners.append(corner)
	_check(corners.size() >= 2, "poucos cantos fora do retangulo do altar")
	for corner in corners:
		var target: Vector2 = corner
		var closest := INF
		for i in range(20 * 30):
			game.player_pos = target
			_frames(1)
			closest = minf(closest, game.boss_pos.distance_to(target))
		_check(closest < 420.0, "Matriarca nao alcancou a Geovana em %s (ficou a %d px)" % [str(target), int(closest)])
		_check(not encounter.has_point(game.boss_pos), "Matriarca continuou presa no retangulo do altar")
	# Sem evento ancorado, o centro da luta acompanha a Matriarca.
	if not game._boss6_miasma_ultimate_active():
		_check(stage.arena_center().distance_to(game.boss_pos) < 260.0, "centro da luta ficou no altar com a Matriarca longe")
	_check(stage.clamp_to_arena(Vector2(-500, 99999), Vector2(150, 130)) == Vector2(150, Vector2(game.WORLD_SIZE).y - 130.0), "limite da Matriarca nao e o mapa inteiro")
