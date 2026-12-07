extends SceneTree

## Cena de entrada da Geovana (05/12): manifesto de cada manifestação, tempos dos
## fades (800 ms escurece, 400 ms de preto), cortes até o fim, pular com um toque
## (na cena e no meio do fade), guarda do toque que confirmou a escolha, online e
## Henry sem cena, texturas liberadas e partida normal depois.

const STEP: float = 1.0 / 60.0
const TOL: float = STEP * 1.5

var game: Node
var entry: RTManifestEntry
var failures: int = 0


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error("MANIFEST_ENTRY_FAIL " + message)


func _initialize() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _run() -> void:
	await process_frame
	game.set_process(false)
	game.set_physics_process(false)
	game.startup_thanks_done = true
	entry = game._manifest_entry()
	_check(not entry.enabled, "testes nao deveriam tocar a cena sozinhos")
	_check_manifests()
	entry.enabled = true
	await _check_full_scene("eletrica")
	await _check_full_scene("gravitante")
	for key in ["lacerante", "prismatica", "parasitica", "acorrentada"]:
		await _check_full_scene(key, false)
	_check_skip_in_scene()
	_check_skip_in_fade()
	_check_skip_guard()
	_check_disabled_paths()
	_check_match_runs()
	if failures == 0:
		print("MANIFEST_ENTRY_SMOKE_OK scenes=%d fade=800ms black=400ms skip=scene,fade guard=on online=off henry=off" % RTManifestEntryManifests.keys().size())
	_cleanup(1 if failures > 0 else 0)


# --- manifesto -------------------------------------------------------------------

func _check_manifests() -> void:
	var roster: Array = []
	for m in game.MANIFESTATIONS:
		roster.append(String(m.get("key", "")))
	for key in RTManifestEntryManifests.keys():
		_check(roster.has(key), "manifesto sem manifestacao no roster: " + key)
	for key in roster:
		_check(RTManifestEntryManifests.has_scene(key), "manifestacao sem cena de entrada: " + key)
		var shots: Array = RTManifestEntryManifests.scene(key).get("shots", [])
		_check(shots.size() >= 4, key + " com poucos planos")
		if shots.size() < 2:
			continue
		_check(String(shots[0].get("id", "")) == "eye_closed", key + " nao abre no olho fechado")
		_check(String(shots[1].get("id", "")) == "eye_open", key + " sem a abertura do olho")
		_check(String(shots[shots.size() - 1].get("kind", "")) in ["hand", "chain"], key + " nao termina na mao/corrente")
		var ids: Dictionary = {}
		for shot in shots:
			var id: String = String(shot.get("id", ""))
			_check(id != "" and not ids.has(id), key + " plano sem id ou repetido: " + id)
			ids[id] = true
			_check(String(shot.get("kind", "")) in ["eye", "hand", "face", "chain", "universe"], key + "/" + id + " kind invalido")
			_check(RTManifestEntryManifests.shot_duration(shot) > 0.2, key + "/" + id + " curto demais")
			_check(bool(shot.get("layer", false)) or RTManifestEntryManifests.shot_frame_count(shot) >= 2, key + "/" + id + " sem quadros")
		var total: float = RTManifestEntryManifests.scene_duration(key)
		_check(total > 3.0 and total < 9.0, key + " duracao fora do esperado: %.2f" % total)
	# A abertura do olho mira 24 fps (quadros de 42 ms).
	var open: Dictionary = RTManifestEntryManifests.scene("eletrica")["shots"][1]
	_check(int(open["ms"][0][1]) <= 42 and int(open["ms"][0][0]) >= 12, "abertura do olho abaixo de 24 fps")


# --- cena inteira ----------------------------------------------------------------

func _prepare_selection(key: String) -> void:
	game.mode = "manifest"
	game.active_character_key = game.CHARACTER_GEOVANA
	game.unlocked_manifestation_ids[key] = true
	var index: int = game._manifestation_index_for_key(key, -1)
	_check(index >= 0, "fora do roster: " + key)
	game.selected_manifestation = index
	game.is_multiplayer = false


func _step(seconds: float) -> void:
	var n: int = int(round(seconds / STEP))
	for i in range(n):
		entry.update(STEP)


func _run_until(phase: String, limit: float) -> float:
	var t: float = 0.0
	while entry.phase != phase and t < limit:
		entry.update(STEP)
		t += STEP
	return t


func _check_full_scene(key: String, timing: bool = true) -> void:
	_prepare_selection(key)
	game._manifest_entry().start_game_from_selection()
	_check(entry.active and entry.phase == "fade_out", key + " nao comecou no fade")
	_check(game.mode == "manifest", key + " trocou de tela antes do preto")
	if timing:
		_step(0.4)
		_check(absf(entry.black_alpha() - 0.5) < 0.04, key + " fade nao e linear em 800 ms: %.3f" % entry.black_alpha())
		var to_black: float = 0.4 + _run_until("black", 2.0)
		_check(absf(to_black - RTManifestEntry.FADE_OUT) <= TOL, key + " fade de %.3fs" % to_black)
	else:
		_run_until("black", 2.0)
	_check(entry.started_game and game.mode == RTManifestEntry.MODE, key + " partida nao montada no preto")
	_check(game.manifestation_key == key, key + " manifestacao errada: " + String(game.manifestation_key))
	_check(entry.black_alpha() >= 0.999, key + " preto nao e total")
	var black_time: float = _run_until("shots", 2.0)
	if timing:
		_check(absf(black_time - RTManifestEntry.BLACK_HOLD) <= TOL, key + " preto de %.3fs" % black_time)
	_check(entry.scene_on and entry.current_shot().get("id", "") == "eye_closed", key + " sem o corte para o olho fechado")
	_check(entry.black_alpha() <= 0.001, key + " cena coberta de preto")
	# Cada plano desenhado ao menos uma vez (provisório) e os cortes em ordem.
	var seen: Array = []
	var t: float = 0.0
	var limit: float = RTManifestEntryManifests.scene_duration(key) + 1.0
	while entry.phase == "shots" and t < limit:
		var id: String = String(entry.current_shot().get("id", ""))
		if not seen.has(id):
			seen.append(id)
			game.queue_redraw()
			await process_frame
		entry.update(STEP)
		t += STEP
	_check(seen.size() == entry.shots.size(), key + " planos vistos %d/%d" % [seen.size(), entry.shots.size()])
	if timing:
		_check(absf(t - RTManifestEntryManifests.scene_duration(key)) <= TOL * 2.0, key + " planos em %.3fs" % t)
	_check(entry.phase == "outro", key + " sem escurecer no fim")
	var outro: float = _run_until("outro_black", 2.0)
	var outro_black: float = _run_until("reveal", 2.0)
	if timing:
		_check(absf(outro - RTManifestEntry.OUTRO_FADE) <= TOL, key + " saida de %.3fs" % outro)
		_check(absf(outro_black - RTManifestEntry.OUTRO_BLACK) <= TOL, key + " preto da saida de %.3fs" % outro_black)
	_check(game.mode == "game", key + " nao voltou ao jogo no reveal: " + String(game.mode))
	_check(entry.loaded_texture_count() == 0, key + " texturas nao liberadas")
	game.queue_redraw()
	await process_frame
	_run_until("idle", 2.0)
	_check(not entry.active and game.mode == "game", key + " cena nao terminou")


# --- pular -----------------------------------------------------------------------

func _tap() -> InputEventScreenTouch:
	var ev := InputEventScreenTouch.new()
	ev.pressed = true
	ev.position = Vector2(400, 300)
	return ev


func _check_skip_in_scene() -> void:
	_prepare_selection("prismatica")
	entry.start_game_from_selection()
	_run_until("shots", 3.0)
	_step(1.0)
	_check(entry.handle_input(_tap()), "toque na cena nao foi consumido")
	_check(entry.phase == "skip" and entry.skipped, "toque nao pulou a cena")
	var t: float = _run_until("reveal", 2.0)
	_check(t <= RTManifestEntry.SKIP_FADE + TOL, "pular demorou %.3fs" % t)
	_check(game.mode == "game", "pular nao levou ao jogo: " + String(game.mode))
	_check(not entry.handle_input(_tap()), "toque no reveal deveria ir para o jogo")
	_run_until("idle", 2.0)
	_check(not entry.active, "cena ativa depois de pular")


func _check_skip_in_fade() -> void:
	_prepare_selection("lacerante")
	entry.start_game_from_selection()
	_step(0.3)
	entry.handle_input(_tap())
	_check(entry.phase == "skip", "toque no fade nao pulou")
	_run_until("reveal", 2.0)
	_check(entry.started_game and game.mode == "game" and game.manifestation_key == "lacerante", "pular no fade nao montou a partida")
	_run_until("idle", 2.0)


func _check_skip_guard() -> void:
	_prepare_selection("eletrica")
	entry.start_game_from_selection()
	_step(0.05)
	_check(entry.handle_input(_tap()), "toque inicial nao consumido")
	_check(entry.phase == "fade_out", "o toque que confirmou a escolha pulou a cena")
	var release := InputEventScreenTouch.new()
	release.pressed = false
	_step(0.3)
	entry.handle_input(release)
	_check(entry.phase == "fade_out", "soltar o dedo pulou a cena")
	entry.skip()
	_run_until("idle", 3.0)


func _check_disabled_paths() -> void:
	_prepare_selection("gravitante")
	game.is_multiplayer = true
	entry.start_game_from_selection()
	_check(not entry.active and game.mode == "game", "online deveria comecar direto")
	game.is_multiplayer = false
	_prepare_selection("gravitante")
	entry.pref_on = false
	entry.start_game_from_selection()
	_check(not entry.active and game.mode == "game", "opcao desligada deveria comecar direto")
	entry.pref_on = true
	_prepare_selection("eletrica")
	game.active_character_key = game.CHARACTER_HENRY
	_check(not entry.can_play("eletrica"), "Henry nao tem cena")
	game.active_character_key = game.CHARACTER_GEOVANA


# --- partida normal depois -------------------------------------------------------

func _check_match_runs() -> void:
	_prepare_selection("parasitica")
	entry.start_game_from_selection()
	entry.skip()
	_run_until("idle", 3.0)
	_check(game.mode == "game" and game.manifestation_key == "parasitica", "partida nao comecou")
	_check(game.player_hp > 0 and game.player_hp == game.player_hp_max, "vida inicial errada")
	_check(int(game.current_phase) >= 1, "fase inicial invalida")
	if game._tutorial_active():
		game._finish_tutorial(false)
	var before: float = float(game.time_alive)
	for i in range(30):
		game._update_game(STEP)
	_check(game.mode == "game" and float(game.time_alive) > before, "o jogo nao andou depois da cena")


func _cleanup(code: int) -> void:
	if game != null:
		game.mode = "menu"
		game.visible = false
		game.set_process(false)
		game.set_physics_process(false)
		game._cleanup_runtime_resources()
		root.remove_child(game)
		game.free()
		game = null
	quit(code)
