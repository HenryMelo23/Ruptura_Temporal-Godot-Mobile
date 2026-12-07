class_name RTManifestEntryManifests
extends RefCounted

## Roteiro da cena de entrada da Geovana: um manifesto por manifestação.
##
## Cada cena é uma lista de planos (`shots`). Cada plano diz:
##   id      prefixo dos quadros: res://assets/sprites/manifest_entry/<art>/<id>_NN.png
##   kind    o provisório desenhado por código enquanto a arte não chega:
##           eye | hand | face | chain | universe
##   ms      tempo de cada quadro como [[quantidade, ms], ...]; a soma é a duração
##           do plano, com ou sem arte. É a mesma tabela dos pedidos ao Codex
##           (.agents/codex_requests/manifest_entry_<key>.md).
##   art     (opcional) pasta de outra cena para reaproveitar os quadros.
##   layer   (opcional) true quando o plano não tem quadros, só camadas de código.
##   cam     trilhas de câmera: zoom, focus (palco 640x360) e shake (px).
##   eye     trilhas do olho provisório: open, squint, look, pupil, tremor,
##           shift (0..1 da cor nova `iris_to` tomando a íris) e shift_from.
##   hand    trilhas da mão provisória: close (0 aberta .. 1 punho), tremble.
##   fx      camadas animadas por código por cima dos quadros (também com arte);
##           as marcadas com "ph" só existem no provisório (com arte, vêm pintadas).
##   anchor  Vector3(x, y, r) no palco: onde nasce o efeito, se não houver
##           anchors.json da arte.
##
## Trilha = valor fixo ou lista de [t, valor] com t de 0 a 1 no plano.

const STAGE := Vector2(640, 360)
const EYE_CENTER := Vector2(320, 180)
const IRIS_R := 58.0
const HAND_ANCHOR := Vector3(320, 150, 70)

const BROWN := Color(0.42, 0.23, 0.12)
const ELECTRIC := Color(0.16, 0.66, 1.0)
const ELECTRIC_HOT := Color(0.72, 0.95, 1.0)
const BLOOD := Color(0.95, 0.1, 0.16)
const PARASITE_RED := Color(0.84, 0.12, 0.18)
const SLIME := Color(0.38, 1.0, 0.5)
const EMBER := Color(1.0, 0.48, 0.12)
const EMBER_HOT := Color(1.0, 0.83, 0.36)
const ICE := Color(0.46, 0.78, 1.0)

static var _cache: Dictionary = {}


static func keys() -> Array:
	return ["eletrica", "lacerante", "prismatica", "parasitica", "gravitante", "acorrentada"]


static func has_scene(key: String) -> bool:
	return _all().has(key)


static func scene(key: String) -> Dictionary:
	return _all().get(key, {})


## Duração de um plano em segundos (soma da tabela de quadros).
static func shot_duration(shot: Dictionary) -> float:
	var total: int = 0
	for entry in shot.get("ms", []):
		total += int(entry[0]) * int(entry[1])
	return float(total) / 1000.0


## Quantos quadros desenhados o plano espera (0 nos planos só de camadas).
static func shot_frame_count(shot: Dictionary) -> int:
	if bool(shot.get("layer", false)):
		return 0
	var total: int = 0
	for entry in shot.get("ms", []):
		total += int(entry[0])
	return total


## Índice do quadro no tempo `t` (segundos desde o início do plano).
static func frame_at(shot: Dictionary, t: float) -> int:
	var ms: float = t * 1000.0
	var index: int = 0
	for entry in shot.get("ms", []):
		for i in range(int(entry[0])):
			ms -= float(entry[1])
			if ms < 0.0:
				return index
			index += 1
	return maxi(0, index - 1)


static func scene_duration(key: String) -> float:
	var total: float = 0.0
	for shot in scene(key).get("shots", []):
		total += shot_duration(shot)
	return total


static func _all() -> Dictionary:
	if _cache.is_empty():
		_cache = {
			"eletrica": _eletrica(),
			"lacerante": _lacerante(),
			"prismatica": _prismatica(),
			"parasitica": _parasitica(),
			"gravitante": _gravitante(),
			"acorrentada": _acorrentada(),
		}
	return _cache


# ---------------------------------------------------------------- planos comuns

static func _eye_closed(art: String = "") -> Dictionary:
	# Olho fechado em repouso; o globo mexe sob a pálpebra antes de abrir.
	return {
		"id": "eye_closed", "kind": "eye", "art": art, "ms": [[1, 300], [4, 83]],
		"eye": {"open": 0.0, "tremor": [[0.0, 0.0], [0.5, 0.0], [0.62, 1.0], [0.78, 0.0], [0.92, 1.0], [1.0, 0.4]]},
	}


static func _eye_open(art: String = "") -> Dictionary:
	# Abertura a 24 fps: fresta, íris aparecendo, passa um pouco e assenta.
	return {
		"id": "eye_open", "kind": "eye", "art": art, "ms": [[16, 42], [1, 250]],
		"cam": {"zoom": [[0.0, 1.0], [1.0, 1.03]]},
		"eye": {
			"open": [[0.0, 0.0], [0.08, 0.06], [0.2, 0.28], [0.42, 0.72], [0.6, 1.04], [0.68, 0.98], [0.76, 1.0], [1.0, 1.0]],
			"pupil": [[0.0, 1.3], [0.6, 1.3], [0.78, 0.92], [1.0, 1.0]],
		},
	}


static func _scene(glasses: bool, iris: Color, sleeve: Color, trim: Color, accent: Color, shots: Array) -> Dictionary:
	return {"glasses": glasses, "iris": iris, "sleeve": sleeve, "trim": trim, "accent": accent, "shots": shots}


# ---------------------------------------------------------------- cenas

static func _eletrica() -> Dictionary:
	return _scene(true, BROWN, Color(0.94, 0.96, 1.0), Color(0.2, 0.42, 0.78), ELECTRIC, [
		_eye_closed(),
		_eye_open(),
		{
			# Energia azul percorre a íris (de fora para dentro) e ela brilha forte.
			"id": "iris_charge", "kind": "eye", "ms": [[20, 42], [1, 200]],
			"cam": {"zoom": [[0.0, 1.03], [1.0, 1.09]], "shake": [[0.0, 0.0], [0.7, 0.0], [1.0, 2.5]]},
			"eye": {
				"iris_to": ELECTRIC, "shift_from": "rim",
				"shift": [[0.0, 0.0], [0.2, 0.0], [0.75, 1.0], [1.0, 1.0]],
				"pupil": [[0.0, 1.0], [0.6, 0.72], [1.0, 0.6]],
			},
			"fx": [
				{"fx": "iris_arcs", "color": ELECTRIC_HOT, "k": [[0.0, 0.0], [0.05, 0.35], [0.6, 1.0], [1.0, 1.0]]},
				{"fx": "glow", "color": ELECTRIC, "k": [[0.0, 0.0], [0.5, 0.35], [0.85, 1.0], [1.0, 1.25]]},
				{"fx": "screen_light", "color": Color(0.62, 0.9, 1.0), "k": [[0.0, 0.0], [0.82, 0.0], [0.95, 0.4], [1.0, 0.6]]},
			],
		},
		{
			# Corte seco para a mão: faíscas azuis pequenas entre os dedos.
			"id": "hand_sparks", "kind": "hand", "ms": [[1, 160], [4, 42], [8, 83], [1, 300]],
			"cam": {"zoom": [[0.0, 1.0], [1.0, 1.06]]},
			"hand": {"close": [[0.0, 0.55], [0.25, 0.05], [1.0, 0.0]], "tremble": [[0.0, 0.0], [0.3, 0.5], [1.0, 0.5]]},
			"fx": [
				{"fx": "hand_sparks", "color": ELECTRIC_HOT, "k": [[0.0, 0.0], [0.15, 0.3], [0.45, 1.0], [1.0, 1.0]]},
				{"fx": "glow", "color": ELECTRIC, "k": [[0.0, 0.0], [0.4, 0.6], [1.0, 0.8]]},
			],
		},
	])


static func _lacerante() -> Dictionary:
	return _scene(false, BROWN, Color(0.36, 0.06, 0.08), Color(0.92, 0.9, 0.88), BLOOD, [
		_eye_closed(),
		_eye_open(),
		{
			# Do tom base para o vermelho, nascendo na pupila.
			"id": "iris_red", "kind": "eye", "ms": [[18, 42], [1, 120]],
			"cam": {"zoom": [[0.0, 1.03], [1.0, 1.05]]},
			"eye": {"iris_to": BLOOD, "shift_from": "pupil", "shift": [[0.0, 0.0], [0.05, 0.05], [0.62, 1.0], [1.0, 1.0]], "pupil": [[0.0, 1.0], [0.62, 0.78], [1.0, 0.78]]},
			"fx": [
				{"fx": "glow", "color": BLOOD, "k": [[0.0, 0.0], [0.7, 0.3], [1.0, 0.45]]},
				{"fx": "sclera_veins", "ph": true, "color": Color(0.8, 0.12, 0.14), "k": [[0.0, 0.0], [0.55, 0.0], [1.0, 0.8]]},
			],
		},
		{
			# Raiva: pálpebra cai até a metade; o foco segue no olho.
			"id": "eye_glare", "kind": "eye", "ms": [[12, 42], [1, 250]],
			"cam": {"zoom": [[0.0, 1.05], [1.0, 1.14]], "shake": [[0.0, 0.0], [0.45, 0.0], [0.55, 1.5], [1.0, 1.0]]},
			"eye": {"iris": BLOOD, "squint": [[0.0, 0.0], [0.45, 1.0], [1.0, 1.0]], "tremor": [[0.0, 0.0], [0.45, 0.0], [0.5, 0.8], [1.0, 0.8]], "pupil": 0.78},
			"fx": [
				{"fx": "glow", "color": BLOOD, "k": [[0.0, 0.45], [1.0, 0.7]]},
				{"fx": "sclera_veins", "ph": true, "color": Color(0.8, 0.12, 0.14), "k": 0.8},
			],
		},
		{
			# Corte para o punho fechando com força.
			"id": "fist_clench", "kind": "hand", "ms": [[1, 200], [6, 42], [4, 62], [1, 300]],
			"cam": {
				"zoom": [[0.0, 1.0], [0.45, 1.0], [0.47, 1.09], [1.0, 1.12]],
				"shake": [[0.0, 0.0], [0.44, 0.0], [0.46, 7.0], [0.7, 1.5], [1.0, 1.0]],
			},
			"hand": {"close": [[0.0, 0.0], [0.2, 0.0], [0.45, 1.0], [1.0, 1.0]], "tremble": [[0.0, 0.0], [0.44, 0.0], [0.5, 1.0], [1.0, 0.6]]},
			"fx": [
				{"fx": "glow", "color": BLOOD, "k": [[0.0, 0.0], [0.45, 0.2], [0.5, 0.9], [1.0, 0.6]]},
				{"fx": "screen_light", "color": BLOOD, "k": [[0.0, 0.0], [0.44, 0.0], [0.47, 0.28], [0.6, 0.0]]},
			],
		},
	])


static func _prismatica() -> Dictionary:
	return _scene(true, BROWN, Color(0.27, 0.22, 0.72), Color(0.55, 0.92, 1.0), Color(0.32, 1.0, 0.96), [
		_eye_closed(),
		_eye_open(),
		{
			# A íris ganha as cores do arco-íris, girando como um disco de cristal.
			"id": "iris_rainbow", "kind": "eye", "ms": [[20, 42], [1, 120]],
			"cam": {"zoom": [[0.0, 1.03], [1.0, 1.07]]},
			"eye": {"pupil": [[0.0, 1.0], [1.0, 0.85]]},
			"fx": [
				{"fx": "rainbow_iris", "ph": true, "k": [[0.0, 0.0], [0.15, 0.1], [0.65, 1.0], [1.0, 1.0]]},
				{"fx": "glow", "color": Color(1.0, 1.0, 1.0), "k": [[0.0, 0.0], [0.7, 0.3], [1.0, 0.5]]},
			],
		},
		{
			# O brilho do olho ilumina a tela inteira antes do corte.
			"id": "eye_flare", "kind": "eye", "ms": [[10, 42], [1, 300]],
			"cam": {"zoom": [[0.0, 1.07], [1.0, 1.12]]},
			"eye": {"pupil": 0.85},
			"fx": [
				{"fx": "rainbow_iris", "ph": true, "k": 1.0},
				{"fx": "glow", "color": Color(1.0, 1.0, 1.0), "k": [[0.0, 0.6], [0.6, 1.7], [1.0, 2.4]]},
				{"fx": "lens_flare", "k": [[0.0, 0.2], [0.7, 1.0], [1.0, 1.0]]},
				{"fx": "screen_light", "color": Color(1.0, 0.98, 0.94), "k": [[0.0, 0.0], [0.4, 0.15], [0.75, 0.85], [1.0, 1.0]]},
			],
		},
		{
			# Mão segurando com força o prisma preso no cordão, como colar.
			"id": "hand_prism", "kind": "hand", "ms": [[1, 200], [4, 42], [8, 83], [1, 300]],
			"cam": {"zoom": [[0.0, 1.0], [1.0, 1.05]]},
			"hand": {"close": [[0.0, 0.66], [0.3, 0.82], [1.0, 0.84]], "tremble": [[0.0, 0.0], [0.3, 0.4], [1.0, 0.4]]},
			"anchor": Vector3(326, 132, 48),
			"fx": [
				{"fx": "prism", "ph": true, "k": 1.0},
				{"fx": "prism_rays", "k": [[0.0, 0.0], [0.3, 0.35], [0.6, 1.0], [1.0, 1.0]]},
				{"fx": "screen_light", "color": Color(1.0, 0.98, 0.94), "k": [[0.0, 1.0], [0.3, 0.0]]},
			],
		},
	])


static func _parasitica() -> Dictionary:
	return _scene(false, PARASITE_RED, Color(0.9, 0.9, 0.84), Color(0.46, 0.78, 0.3), SLIME, [
		_eye_closed(),
		_eye_open(),
		{
			# Um verme passa sob a pele indo para o olho, sem aparecer.
			"id": "skin_crawl", "kind": "eye", "ms": [[12, 83]],
			"eye": {"tremor": [[0.0, 0.0], [0.7, 0.0], [0.8, 1.0], [1.0, 0.5]], "squint": [[0.0, 0.0], [0.72, 0.0], [0.84, 0.28], [1.0, 0.1]]},
			"fx": [{"fx": "skin_bulge", "ph": true, "color": Color(0.46, 0.7, 0.42), "k": [[0.0, 0.0], [1.0, 1.0]]}],
		},
		{
			# A câmera chega mais perto: líquido verde no canto e um verme na íris.
			"id": "eye_closer", "kind": "eye", "ms": [[20, 42], [1, 200]],
			"cam": {"zoom": [[0.0, 1.0], [1.0, 1.38]], "focus": [[0.0, Vector2(320, 180)], [1.0, Vector2(336, 186)]]},
			"eye": {"squint": 0.08},
			"fx": [
				{"fx": "green_drip", "ph": true, "color": SLIME, "k": [[0.0, 0.0], [1.0, 1.0]]},
				{"fx": "iris_worm", "ph": true, "color": Color(0.18, 0.05, 0.06), "k": [[0.0, 0.0], [0.25, 0.0], [0.85, 1.0], [1.0, 1.0]]},
			],
		},
		{
			# Na mão, uma esfera gosmenta verde que parece um verme enrolado.
			"id": "hand_ooze", "kind": "hand", "ms": [[1, 200], [8, 83], [4, 42], [1, 300]],
			"cam": {"zoom": [[0.0, 1.0], [1.0, 1.06]]},
			"hand": {"close": 0.18, "tremble": 0.2},
			"anchor": Vector3(320, 128, 46),
			"fx": [
				{"fx": "ooze_orb", "ph": true, "color": SLIME, "k": [[0.0, 0.85], [0.6, 1.0], [1.0, 1.05]]},
				{"fx": "glow", "color": SLIME, "k": 0.5},
			],
		},
	])


static func _gravitante() -> Dictionary:
	# O olho da Gravitante é o da Geovana base: reaproveita a abertura da Elétrica.
	return _scene(true, BROWN, Color(0.15, 0.17, 0.24), Color(0.94, 0.96, 1.0), ICE, [
		_eye_closed("eletrica"),
		_eye_open("eletrica"),
		{
			# A câmera mergulha na íris até a pupila, que se abre para um universo.
			"id": "iris_dive", "kind": "eye", "ms": [[16, 42], [1, 400]],
			"cam": {"zoom": [[0.0, 1.03], [0.3, 1.25], [1.0, 4.4]], "focus": [[0.0, EYE_CENTER], [0.4, EYE_CENTER], [1.0, EYE_CENTER]]},
			"eye": {"pupil": [[0.0, 1.0], [0.47, 2.5], [1.0, 2.5]]},
			"fx": [
				{"fx": "universe", "k": [[0.0, 0.0], [0.25, 0.15], [1.0, 1.0]]},
				{"fx": "glow", "color": ICE, "k": [[0.0, 0.0], [1.0, 0.5]]},
			],
		},
		{
			# Dentro da pupila: um universo inteiro girando (camada, sem quadros).
			"id": "pupil_universe", "kind": "universe", "layer": true, "ms": [[1, 1400]],
			"fx": [{"fx": "universe_full", "k": [[0.0, 0.0], [1.0, 1.0]]}],
		},
		{
			# Corte para a mão, com um objeto redondo orbitando em volta dela.
			"id": "hand_orbit", "kind": "hand", "ms": [[1, 200], [8, 83], [1, 400]],
			"cam": {"zoom": [[0.0, 1.0], [1.0, 1.05]]},
			"hand": {"close": [[0.0, 0.22], [1.0, 0.32]]},
			"fx": [
				{"fx": "orbit", "color": ICE, "k": [[0.0, 0.0], [0.12, 1.0], [1.0, 1.0]]},
				{"fx": "glow", "color": ICE, "k": 0.4},
			],
		},
	])


static func _acorrentada() -> Dictionary:
	return _scene(true, BROWN, Color(0.74, 0.69, 0.6), Color(0.43, 0.46, 0.51), EMBER, [
		_eye_closed(),
		_eye_open(),
		{
			# Ela olha para as mãos.
			"id": "look_down", "kind": "eye", "ms": [[12, 42], [1, 200]],
			"eye": {"look": [[0.0, Vector2.ZERO], [0.6, Vector2(-0.5, 0.62)], [0.72, Vector2(-0.45, 0.58)], [1.0, Vector2(-0.45, 0.58)]], "open": [[0.0, 1.0], [0.6, 0.8], [1.0, 0.8]]},
		},
		{
			# O rosto vira para a mão esquerda: corte para rosto e corrente.
			"id": "face_left", "kind": "face", "ms": [[8, 83], [1, 200]],
			"cam": {"zoom": [[0.0, 1.0], [1.0, 1.1]], "focus": [[0.0, Vector2(320, 180)], [1.0, Vector2(362, 200)]]},
			"fx": [{"fx": "chain", "ph": true, "color": Color(0.43, 0.46, 0.51), "k": 1.0}],
		},
		{
			# Depois para a direita.
			"id": "face_right", "kind": "face", "ms": [[8, 83], [1, 200]],
			"cam": {"zoom": [[0.0, 1.0], [1.0, 1.1]], "focus": [[0.0, Vector2(320, 180)], [1.0, Vector2(278, 200)]]},
			"fx": [{"fx": "chain", "ph": true, "color": Color(0.43, 0.46, 0.51), "k": 1.0}],
		},
		{
			# De volta ao olho: ele fica vermelho.
			"id": "eye_red", "kind": "eye", "ms": [[14, 42], [1, 150]],
			"cam": {"zoom": [[0.0, 1.04], [1.0, 1.1]]},
			"eye": {
				"look": Vector2(0, 0.15), "iris_to": Color(1.0, 0.2, 0.1), "shift_from": "pupil",
				"shift": [[0.0, 0.0], [0.15, 0.0], [0.8, 1.0], [1.0, 1.0]], "squint": [[0.0, 0.0], [1.0, 0.3]],
			},
			"fx": [{"fx": "glow", "color": EMBER, "k": [[0.0, 0.0], [1.0, 0.55]]}],
		},
		{
			# A corrente fica incandescente e se quebra em câmera lenta.
			"id": "chain_break", "kind": "chain", "ms": [[6, 83], [4, 83], [12, 83], [2, 200]],
			"cam": {"zoom": [[0.0, 1.0], [1.0, 1.14]], "shake": [[0.0, 0.0], [0.37, 0.0], [0.39, 4.0], [0.5, 0.5], [1.0, 0.0]]},
			"anchor": Vector3(330, 180, 60),
			"fx": [
				{"fx": "chain_link", "ph": true, "color": Color(0.43, 0.46, 0.51), "k": 1.0, "heat": [[0.0, 0.0], [0.27, 1.0], [1.0, 1.0]], "break": [[0.0, 0.0], [0.37, 0.0], [0.41, 0.06], [1.0, 1.0]]},
				{"fx": "embers", "color": EMBER_HOT, "k": [[0.0, 0.0], [0.25, 0.3], [0.4, 1.0], [1.0, 0.7]]},
				{"fx": "screen_light", "color": EMBER_HOT, "k": [[0.0, 0.0], [0.37, 0.0], [0.39, 0.5], [0.5, 0.0]]},
			],
		},
	])
