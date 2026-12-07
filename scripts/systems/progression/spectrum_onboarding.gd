extends RefCounted
## Primeiro contato com os espectros (04/12).
## - O jogo comeca sem espectro: SPECTRUM_UNLOCK_ALWAYS_AVAILABLE e vazio.
##   Sem nenhum liberado, a selecao pula a etapa de espectro e a partida roda
##   com um aura_state sem nome (nenhuma regra de espectro dispara, como no
##   Henry, que usa o nome do efeito).
## - Na primeira vez que a etapa de espectro abre com algum liberado, aparece
##   uma nota da Geovana explicando o que e um espectro. Uma vez por save:
##   a flag fica em user://story_progress.cfg, junto da cena da UMBRA.

const Tracker := preload("res://scripts/systems/progression/unlock_challenge_tracker.gd")
const SAVE_PATH := "user://story_progress.cfg"
const SECTION := "spectrum_intro"
const TITLE := "ESPECTROS"
const KICKER := "NOTA DA GEOVANA"
const STORY := "Os espectros não vieram da Ruptura. Vieram de mim. Cada salto acorda um jeito meu de pensar, impulsiva, devota, racional, e o mundo passa a responder a esse estado como se fosse lei. Não escolho o que sinto, mas escolho qual deles levo comigo quando salto."
const HOW := "Espectro é uma passiva: um estado mental da Geovana que muda as regras da partida. Escolha um depois da manifestação. Cada um se libera com um desafio."
const BUTTON := "ENTENDI"

var save_path := SAVE_PATH
var open := false
## A selecao pulou a etapa de espectro: a partida que comeca agora fica sem
## espectro, mesmo se a fase sorteada liberar um no inicio (phase_reached).
var skip_next_run := false
var close_rect := Rect2()
var _seen := false
var _loaded := false


## Espectros escondidos (nao polidos) nao contam, mesmo liberados no save.
static func any_unlocked(core: Node) -> bool:
	return first_unlocked_index(core) >= 0


## Primeiro espectro liberado na ordem de AURAS, ou -1 sem nenhum.
static func first_unlocked_index(core: Node) -> int:
	for index in range(core.AURAS.size()):
		if core._spectrum_unlocked(index):
			return index
	return -1


## Sem espectro liberado (so a Geovana tem espectro; o Henry usa efeito).
static func no_spectrum_run(core: Node) -> bool:
	return core.active_character_key != core.CHARACTER_HENRY and not any_unlocked(core)


## Estado de aura de uma partida sem espectro: o nome vazio nao casa com
## nenhuma regra de AuraSystem, entao nada de espectro dispara.
static func empty_aura_state(aura_system: GDScript) -> Dictionary:
	var state: Dictionary = aura_system.create("Racional", 1)
	state["name"] = ""
	return state


static func notice_text() -> String:
	return "SEM ESPECTRO AINDA  ·  %d ABATES SEGUIDOS SEM PERDER VIDA LIBERAM O PRIMEIRO" % Tracker.STREAK_TARGET


func take_skip() -> bool:
	var skip := skip_next_run
	skip_next_run = false
	return skip


func seen() -> bool:
	if not _loaded:
		_loaded = true
		var cfg := ConfigFile.new()
		_seen = cfg.load(save_path) == OK and bool(cfg.get_value(SECTION, "seen", false))
	return _seen


## Chamado quando a etapa de espectro abre.
func maybe_open(core: Node) -> void:
	if not open and not seen() and any_unlocked(core):
		open = true


func close() -> void:
	open = false
	_seen = true
	_loaded = true
	var cfg := ConfigFile.new()
	cfg.load(save_path)
	cfg.set_value(SECTION, "seen", true)
	cfg.save(save_path)


## Toque/clique com o pop-up aberto: so o botao fecha; o resto fica bloqueado.
func handle_touch(pos: Vector2) -> bool:
	if not open:
		return false
	if close_rect.has_point(pos):
		close()
	return true


func handle_key(event: InputEventKey) -> bool:
	if not open:
		return false
	if event.keycode in [KEY_ENTER, KEY_SPACE, KEY_ESCAPE, KEY_KP_ENTER]:
		close()
	return true


func draw(game: Node2D, viewport: Vector2) -> void:
	if not open:
		return
	game.draw_rect(Rect2(Vector2.ZERO, viewport), Color(0.0, 0.0, 0.0, 0.72), true)
	var compact: bool = viewport.y < 620.0
	var w: float = minf(viewport.x - 48.0, 640.0)
	var h: float = minf(viewport.y - 40.0, 310.0 if compact else 350.0)
	var panel := Rect2(viewport * 0.5 - Vector2(w, h) * 0.5, Vector2(w, h))
	var accent := Color(0.74, 0.5, 1.0)
	game.draw_rect(panel, Color(0.03, 0.035, 0.06, 0.97), true)
	game.draw_rect(panel, Color(accent, 0.9), false, 2.0)
	game.draw_rect(Rect2(panel.position, Vector2(4.0, panel.size.y)), accent, true)
	var pad: float = 22.0 if compact else 30.0
	var x: float = panel.position.x + pad
	var inner: float = panel.size.x - pad * 2.0
	var y: float = panel.position.y + pad
	game._draw_ui_text(KICKER, Vector2(x, y + 10.0), 11, Color(accent, 0.95))
	game._draw_ui_text(TITLE, Vector2(x, y + 40.0), 26 if not compact else 22, Color(0.96, 0.95, 0.9))
	var story_rect := Rect2(x, y + 56.0, inner, h * 0.31)
	game._draw_ui_wrap("“%s”" % STORY, story_rect, 15 if not compact else 13, Color(1.0, 0.86, 0.55), 6)
	game._draw_ui_wrap(HOW, Rect2(x, story_rect.end.y + 6.0, inner, h * 0.2), 13 if not compact else 12, Color(0.72, 0.84, 0.88), 3)
	var bw: float = minf(inner, 240.0)
	var bh: float = 52.0 if not compact else 46.0
	close_rect = Rect2(panel.get_center().x - bw * 0.5, panel.end.y - pad - bh, bw, bh)
	game.draw_rect(close_rect, Color(accent, 0.22), true)
	game.draw_rect(close_rect, Color(accent, 0.95), false, 2.0)
	game._draw_centered(BUTTON, close_rect.get_center() + Vector2(0, 5.0), 16, Color(0.96, 0.95, 0.9))
