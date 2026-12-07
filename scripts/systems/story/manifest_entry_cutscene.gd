class_name RTManifestEntry
extends RefCounted

## Cena de entrada da Geovana: toca entre a escolha (espectro + manifestação) e a
## chegada ao mapa, uma por manifestação (RTManifestEntryManifests).
##
## Fases:
##   fade_out     a tela da escolha escurece em 800 ms (modo ainda "manifest")
##   black        preto total por 400 ms; aqui a partida é montada (_start_game)
##                e o modo passa a MODE, então o mundo fica parado
##   shots        os planos da manifestação: olho fechado, abertura, efeito, mão
##   outro        a cena escurece do mesmo jeito (800 ms)
##   outro_black  preto (400 ms) e as texturas da cena são liberadas
##   reveal       o jogo já roda no mapa e o preto some (400 ms)
##   skip         um toque escurece rápido (até 250 ms) e vai direto ao reveal
##
## Online a cena fica desligada (não segura a partida dos outros). No co-op local,
## no Henry, nos testes automatizados e com a opção desligada também.
## Os quadros do Codex chegam em res://assets/sprites/manifest_entry/<key>/; sem
## eles, RTManifestEntryPresentation desenha o olho e a mão por código.

const MODE := "manifest_entry"
const FADE_OUT := 0.8
const BLACK_HOLD := 0.4
const OUTRO_FADE := 0.8
const OUTRO_BLACK := 0.4
const REVEAL := 0.4
const SKIP_FADE := 0.25
## O toque que confirmou a escolha não pode pular a cena.
const SKIP_GUARD := 0.2
const ART_DIR := "res://assets/sprites/manifest_entry/"
const LAYER_NAMES := ["universe", "orbit_body", "prism", "ooze_orb", "spark", "ember"]
const PREF_PATH := "user://story_progress.cfg"
const PREF_SECTION := "manifest_entry"

var core: Node
## Falso nos testes automatizados (não dispara sozinho nem grava preferência).
var enabled: bool = true
var persist: bool = true
## Opção do jogador (Configurações > Jogabilidade > CENA DE ENTRADA).
var pref_on: bool = true

var active: bool = false
var phase: String = "idle"
var phase_t: float = 0.0
var clock: float = 0.0
var key: String = ""
var scene: Dictionary = {}
var shots: Array = []
var shot_index: int = 0
var shot_t: float = 0.0
var scene_on: bool = false
var started_game: bool = false
var skipped: bool = false
var skip_from: float = 0.0
var resume_mode: String = "game"

## Texturas só da manifestação escolhida, liberadas no fim.
var frames: Dictionary = {}
var layers: Dictionary = {}
var anchors: Dictionary = {}
var props: Dictionary = {}
var _paths: Dictionary = {}
var _pending: Array = []


func configure(p_core: Node) -> void:
	core = p_core
	persist = RTUmbraIntroProgress.allowed()
	enabled = persist
	pref_on = _load_pref() if persist else true


# ================================================================ disparo
## Chamado pela escolha no lugar de `_start_game()`: toca a cena ou começa direto.
func start_game_from_selection() -> void:
	var k: String = _selected_key()
	if not can_play(k):
		core._start_game()
		return
	begin(k)


func can_play(k: String) -> bool:
	if core == null or not enabled or not pref_on or not RTManifestEntryManifests.has_scene(k):
		return false
	if bool(core.is_multiplayer) or core.local_coop.is_guest() or core.local_coop.session != null:
		return false
	return String(core.active_character_key) != String(core.CHARACTER_HENRY)


func begin(k: String) -> void:
	key = k
	scene = RTManifestEntryManifests.scene(k)
	shots = scene.get("shots", [])
	active = true
	scene_on = false
	started_game = false
	skipped = false
	shot_index = 0
	shot_t = 0.0
	clock = 0.0
	_set_phase("fade_out")
	_request_art()


func _selected_key() -> String:
	var list: Array = core.MANIFESTATIONS
	var index: int = clampi(int(core.selected_manifestation), 0, list.size() - 1)
	return String(list[index].get("key", ""))


# ================================================================ quadro a quadro
func update(delta: float) -> void:
	if not active:
		if not _pending.is_empty():
			_drain_pending()
		return
	clock += delta
	phase_t += delta
	match phase:
		"fade_out":
			if phase_t >= FADE_OUT:
				_start_match()
				_set_phase("black")
		"black":
			if phase_t >= BLACK_HOLD:
				scene_on = true
				_enter_shot(0)
				_set_phase("shots")
		"shots":
			_advance_shot(delta)
		"outro":
			_advance_shot(delta)
			if phase_t >= OUTRO_FADE:
				_set_phase("outro_black")
				scene_on = false
		"outro_black":
			if phase_t >= OUTRO_BLACK:
				_go_reveal()
		"skip":
			if scene_on:
				_advance_shot(delta)
			if phase_t >= skip_duration():
				scene_on = false
				_start_match()
				_go_reveal()
		"reveal":
			if phase_t >= REVEAL:
				finish()


func _advance_shot(delta: float) -> void:
	shot_t += delta
	if shot_index >= shots.size() - 1:
		if phase == "shots" and shot_t >= current_duration():
			_set_phase("outro")
		return
	if shot_t >= current_duration():
		_enter_shot(shot_index + 1)


func _enter_shot(index: int) -> void:
	shot_index = index
	shot_t = 0.0
	_resolve_frames(current_shot())


func _start_match() -> void:
	if started_game:
		return
	started_game = true
	core._start_game()
	resume_mode = String(core.mode)
	if not active:
		return
	core.mode = MODE


func _go_reveal() -> void:
	if core.mode == MODE:
		core.mode = resume_mode
	release_art()
	_set_phase("reveal")


func finish() -> void:
	active = false
	scene_on = false
	_set_phase("idle")
	release_art()


func _set_phase(p: String) -> void:
	phase = p
	phase_t = 0.0


# ================================================================ pular
func handle_input(event: InputEvent) -> bool:
	if not active or phase == "reveal":
		return false
	if phase != "skip" and clock >= SKIP_GUARD and _is_press(event):
		skip()
	return true


static func _is_press(event: InputEvent) -> bool:
	if event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventJoypadButton:
		return event.is_pressed()
	if event is InputEventKey:
		return event.is_pressed() and not event.is_echo()
	return false


func skip() -> void:
	if not active or phase in ["skip", "reveal"]:
		return
	skip_from = black_alpha()
	skipped = true
	_set_phase("skip")


func skip_duration() -> float:
	return SKIP_FADE * (1.0 - skip_from)


# ================================================================ leitura (desenho e testes)
func current_shot() -> Dictionary:
	if shots.is_empty():
		return {}
	return shots[clampi(shot_index, 0, shots.size() - 1)]


func current_duration() -> float:
	return maxf(0.001, RTManifestEntryManifests.shot_duration(current_shot()))


func shot_progress() -> float:
	return clampf(shot_t / current_duration(), 0.0, 1.0)


## Preto por cima de tudo (0 = cena ou jogo à mostra, 1 = preto total).
func black_alpha() -> float:
	match phase:
		"fade_out":
			return clampf(phase_t / FADE_OUT, 0.0, 1.0)
		"black", "outro_black":
			return 1.0
		"outro":
			return clampf(phase_t / OUTRO_FADE, 0.0, 1.0)
		"skip":
			return lerpf(skip_from, 1.0, clampf(phase_t / maxf(0.001, skip_duration()), 0.0, 1.0))
		"reveal":
			return 1.0 - clampf(phase_t / REVEAL, 0.0, 1.0)
	return 0.0


func blocks_world() -> bool:
	return active and phase not in ["fade_out", "reveal"]


## Trilha do manifesto no progresso `p`: valor fixo ou lista de [t, valor].
static func track(spec: Variant, p: float, fallback: Variant) -> Variant:
	if spec == null:
		return fallback
	if not (spec is Array) or spec.is_empty() or not (spec[0] is Array):
		return spec
	var keys: Array = spec
	if p <= float(keys[0][0]):
		return keys[0][1]
	for i in range(1, keys.size()):
		var t1: float = float(keys[i][0])
		if p <= t1:
			var t0: float = float(keys[i - 1][0])
			var w: float = smoothstep(0.0, 1.0, (p - t0) / maxf(0.0001, t1 - t0))
			return lerp(keys[i - 1][1], keys[i][1], w)
	return keys[keys.size() - 1][1]


func shot_value(group: String, name: String, fallback: Variant) -> Variant:
	return track(Dictionary(current_shot().get(group, {})).get(name), shot_progress(), fallback)


func fx_list() -> Array:
	return current_shot().get("fx", [])


func camera_zoom() -> float:
	return float(shot_value("cam", "zoom", 1.0))


func camera_focus() -> Vector2:
	return shot_value("cam", "focus", RTManifestEntryManifests.STAGE * 0.5)


func camera_shake() -> Vector2:
	var amount: float = float(shot_value("cam", "shake", 0.0))
	if amount <= 0.0:
		return Vector2.ZERO
	return Vector2(sin(clock * 71.0), cos(clock * 57.0)) * amount


## Quadro da arte para o plano atual, ou null (usa o provisório).
func frame_texture() -> Texture2D:
	var list: Array = frames.get(_shot_key(current_shot()), [])
	if list.is_empty():
		return null
	return list[clampi(RTManifestEntryManifests.frame_at(current_shot(), shot_t), 0, list.size() - 1)]


## Onde nasce o efeito: anchors.json da arte (por quadro) ou o do manifesto.
func anchor() -> Vector3:
	var shot: Dictionary = current_shot()
	var per_frame: Array = anchors.get(_shot_key(shot), [])
	if not per_frame.is_empty():
		var row: Array = per_frame[clampi(RTManifestEntryManifests.frame_at(shot, shot_t), 0, per_frame.size() - 1)]
		if row.size() >= 3:
			return Vector3(float(row[0]), float(row[1]), float(row[2]))
	if shot.has("anchor"):
		return shot["anchor"]
	if String(shot.get("kind", "")) == "hand":
		return RTManifestEntryManifests.HAND_ANCHOR
	var look: Vector2 = shot_value("eye", "look", Vector2.ZERO)
	var c: Vector2 = RTManifestEntryManifests.EYE_CENTER + look * Vector2(64.0, 26.0)
	return Vector3(c.x, c.y, RTManifestEntryManifests.IRIS_R)


# ================================================================ arte sob demanda
func _shot_key(shot: Dictionary) -> String:
	var art: String = String(shot.get("art", ""))
	return "%s/%s" % [art if art != "" else key, String(shot.get("id", ""))]


func _request_art() -> void:
	release_art()
	var folders: Dictionary = {key: true}
	for shot in shots:
		var sk: String = _shot_key(shot)
		folders[sk.get_slice("/", 0)] = true
		var list: Array = []
		for i in range(1, RTManifestEntryManifests.shot_frame_count(shot) + 1):
			var path: String = "%s%s_%02d.png" % [ART_DIR, sk, i]
			if not ResourceLoader.exists(path):
				break
			list.append(path)
			_queue(path)
		_paths[sk] = list
	for layer in LAYER_NAMES:
		var path: String = "%s%s/%s.png" % [ART_DIR, key, layer]
		if ResourceLoader.exists(path):
			_queue(path)
			_paths["layer:" + String(layer)] = [path]
	for folder in folders.keys():
		_load_anchors(String(folder))


func _queue(path: String) -> void:
	if ResourceLoader.load_threaded_request(path, "Texture2D") == OK:
		_pending.append(path)


func _take(path: String) -> Texture2D:
	if _pending.has(path):
		_pending.erase(path)
		return ResourceLoader.load_threaded_get(path) as Texture2D
	return load(path) as Texture2D


func _resolve_frames(shot: Dictionary) -> void:
	var sk: String = _shot_key(shot)
	if frames.has(sk):
		return
	var list: Array = []
	for path in _paths.get(sk, []):
		var tex: Texture2D = _take(String(path))
		if tex != null:
			list.append(tex)
	frames[sk] = list
	for layer in LAYER_NAMES:
		var lk: String = "layer:" + String(layer)
		if not layers.has(layer) and _paths.has(lk):
			layers[layer] = _take(String(_paths[lk][0]))


## Pedidos em segundo plano que ninguém pegou (pulou antes): solta quando terminam.
func _drain_pending() -> void:
	for path in _pending.duplicate():
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_pending.erase(path)
			ResourceLoader.load_threaded_get(path)


func _load_anchors(folder: String) -> void:
	var path: String = "%s%s/anchors.json" % [ART_DIR, folder]
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary:
		for shot_id in data.keys():
			anchors["%s/%s" % [folder, shot_id]] = data[shot_id]


## Textura provisória pedida pela presentation (só durante a cena).
func prop(path: String) -> Texture2D:
	if not props.has(path):
		props[path] = load(path) if ResourceLoader.exists(path) else null
	return props[path]


func release_art() -> void:
	frames.clear()
	layers.clear()
	anchors.clear()
	props.clear()
	_paths.clear()


func loaded_texture_count() -> int:
	var total: int = layers.size() + props.size()
	for list in frames.values():
		total += list.size()
	return total


# ================================================================ opção
func set_pref(on: bool) -> void:
	pref_on = on
	if not persist:
		return
	var cfg := ConfigFile.new()
	cfg.load(PREF_PATH)
	cfg.set_value(PREF_SECTION, "enabled", on)
	cfg.save(PREF_PATH)


func _load_pref() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(PREF_PATH) != OK:
		return true
	return bool(cfg.get_value(PREF_SECTION, "enabled", true))
