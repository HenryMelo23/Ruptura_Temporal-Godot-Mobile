extends RefCounted

## Tela de upgrade de espectro do fim de partida.
## Entrada montada em sequencia, nucleos e niveis que sobem aos poucos e um
## estouro de VFX quando o espectro evolui. So anima e desenha (primitivas
## de _draw, sem shader nem nos de particula); custo, regras e save continuam
## no runtime. Toque/tecla durante a entrada pula direto para o estado final.

const ENTRY_TIME: float = 0.75
const COUNT_DELAY: float = 0.5
const COUNT_TIME: float = 0.9
const LEVEL_DELAY: float = 0.3
const LEVEL_TIME: float = 0.55
const BURST_TIME: float = 1.1
const SPARKS: int = 12
const ACCENT: Color = Color(0.0, 1.0, 0.82)
const LOCKED: Color = Color(1.0, 0.22, 0.42)
const GOLD: Color = Color(1.0, 0.86, 0.28)
const BUTTON_KEYS: Array[String] = ["specter_upgrade_prev", "specter_upgrade_next", "specter_upgrade_confirm", "specter_upgrade_continue"]
const TITLE: String = "UPGRADE DE ESPECTRO"

var age: float = 99.0
var entering: bool = false
var coins_from: float = 0.0
var coins_to: int = 0
var coins_elapsed: float = COUNT_TIME
var level_key: String = ""
var level_from: float = 0.0
var level_to: int = 0
var level_elapsed: float = LEVEL_TIME
var burst_t: float = -1.0
var burst_level: int = 0


func begin(game: Node) -> void:
	age = 0.0
	entering = true
	coins_to = int(game.spectral_coins)
	coins_from = float(maxi(0, coins_to - int(game.spectral_coins_collected)))
	coins_elapsed = -COUNT_DELAY
	level_key = String(game._current_specter_key())
	level_to = int(game._specter_level(level_key))
	level_from = 0.0
	level_elapsed = -LEVEL_DELAY
	burst_t = -1.0


func update(game: Node, delta: float) -> void:
	if String(game.mode) != "specter_upgrade":
		return
	tick(game, delta)


## Avanca contagens/nivel/estouro sem checar o modo (o catalogo reaproveita).
func tick(game: Node, delta: float) -> void:
	_sync(game)
	age += delta
	coins_elapsed += delta
	level_elapsed += delta
	if burst_t >= 0.0:
		burst_t += delta
		if burst_t >= BURST_TIME:
			burst_t = -1.0
	if entering and age >= ENTRY_TIME and coins_elapsed >= COUNT_TIME and level_elapsed >= LEVEL_TIME:
		entering = false


## Chamado no inicio de cada toque/tecla da tela. Conclui qualquer animacao e
## devolve true so durante a entrada, para o toque nao acionar um botao ainda
## em movimento. Fora da entrada o toque segue normalmente.
func consume_skip() -> bool:
	var was_entering: bool = entering
	finish()
	return was_entering


func finish() -> void:
	age = maxf(age, ENTRY_TIME)
	coins_elapsed = COUNT_TIME
	level_elapsed = LEVEL_TIME
	burst_t = -1.0
	entering = false


func busy() -> bool:
	return entering or burst_t >= 0.0 or coins_elapsed < COUNT_TIME or level_elapsed < LEVEL_TIME


func shown_coins() -> float:
	return lerpf(coins_from, float(coins_to), _ease_out(coins_elapsed / COUNT_TIME))


func shown_level() -> float:
	return lerpf(level_from, float(level_to), _ease_out(level_elapsed / LEVEL_TIME))


func _sync(game: Node) -> void:
	var coins: int = int(game.spectral_coins)
	if coins != coins_to:
		coins_from = shown_coins()
		coins_to = coins
		coins_elapsed = 0.0
	var key: String = String(game._current_specter_key())
	var level: int = int(game._specter_level(key))
	if key != level_key:
		level_key = key
		level_from = float(level)
		level_to = level
		level_elapsed = LEVEL_TIME
	elif level != level_to:
		var rising: bool = level > level_to
		level_from = shown_level()
		level_to = level
		level_elapsed = 0.0
		if rising:
			burst_t = 0.0
			burst_level = level


static func _ease_out(x: float) -> float:
	var t: float = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - t, 3.0)


func _phase(start: float, end: float) -> float:
	return _ease_out((age - start) / maxf(0.001, end - start))


func _push(game: Node2D, pivot: Vector2, p: float, slide: Vector2, min_scale: float = 1.0) -> void:
	var s: float = lerpf(min_scale, 1.0, p)
	game.draw_set_transform(pivot * (1.0 - s) + slide * (1.0 - p), 0.0, Vector2(s, s))


func _veil(game: Node2D, rect: Rect2, p: float) -> void:
	if p < 1.0:
		game.draw_rect(rect.grow(2.0), Color(0.0, 0.0, 0.0, 0.92 * (1.0 - p)), true)


func draw(game: Node2D, viewport: Vector2) -> void:
	for button_key in BUTTON_KEYS:
		game.buttons.erase(button_key)
	var portrait: bool = game._is_portrait(viewport)
	game.draw_rect(Rect2(Vector2.ZERO, viewport), Color(0.0, 0.0, 0.0, 0.68 * _phase(0.0, 0.25)), true)
	var panel_w: float = viewport.x * (0.82 if not portrait else 0.9)
	var panel_h: float = viewport.y * (0.68 if not portrait else 0.76)
	var panel: Rect2 = Rect2(viewport.x * 0.5 - panel_w * 0.5, viewport.y * 0.5 - panel_h * 0.5, panel_w, panel_h)
	var key: String = String(game._current_specter_key())
	var level: int = int(game._specter_level(key))
	var max_level: int = int(game.AuraSystem.RUN_MAX_LEVEL)
	var unlocked: bool = game._spectrum_unlocked(game.specter_upgrade_selected_index)
	var maxed: bool = level >= max_level
	var cost: int = int(game._specter_upgrade_cost_for_key(key))
	var accent: Color = ACCENT if unlocked else LOCKED
	var body_top: float = panel.position.y + 108.0
	var icon_box: Rect2 = Rect2(panel.position.x + panel.size.x * 0.08, body_top + 18.0, panel.size.x * 0.26, panel.size.y * 0.42)
	var info: Rect2 = Rect2(panel.position.x + panel.size.x * 0.39, body_top + 18.0, panel.size.x * 0.53, panel.size.y * 0.43)
	var nav_y: float = panel.end.y - 92.0
	var nav_w: float = 76.0
	var confirm_w: float = minf(300.0, panel.size.x * 0.34)
	var continue_w: float = minf(260.0, panel.size.x * 0.28)
	game.buttons["specter_upgrade_prev"] = Rect2(panel.position.x + 28.0, nav_y, nav_w, 46.0)
	game.buttons["specter_upgrade_next"] = Rect2(panel.end.x - 28.0 - nav_w, nav_y, nav_w, 46.0)
	game.buttons["specter_upgrade_confirm"] = Rect2(panel.get_center().x - confirm_w - 8.0, nav_y, confirm_w, 46.0)
	game.buttons["specter_upgrade_continue"] = Rect2(panel.get_center().x + 8.0, nav_y, continue_w, 46.0)

	var panel_p: float = _phase(0.04, 0.38)
	if panel_p <= 0.0:
		return
	_push(game, panel.get_center(), panel_p, Vector2(0.0, 36.0), 0.92)
	game._draw_holo_panel(panel, ACCENT, true, 0.86)
	_veil(game, panel, panel_p)
	game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_header(game, panel, portrait)

	var icon_p: float = _phase(0.24, 0.56)
	if icon_p > 0.0:
		_push(game, icon_box.get_center(), icon_p, Vector2(-44.0, 0.0))
		_draw_icon_column(game, icon_box, key, unlocked, accent, portrait, max_level)
		_veil(game, icon_box, icon_p)
		game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var info_p: float = _phase(0.32, 0.64)
	if info_p > 0.0:
		_push(game, info.get_center(), info_p, Vector2(44.0, 0.0))
		_draw_info(game, info, key, unlocked, maxed, cost, accent, portrait)
		var bar: Rect2 = Rect2(info.position.x, info.end.y + 12.0, info.size.x, 18.0)
		_draw_core_bar(game, bar, unlocked, maxed, cost)
		_veil(game, Rect2(info.position, Vector2(info.size.x, bar.end.y - info.position.y)), info_p)
		game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var buttons_p: float = _phase(0.44, ENTRY_TIME)
	if buttons_p > 0.0:
		var row: Rect2 = Rect2(panel.position.x + 20.0, nav_y - 4.0, panel.size.x - 40.0, 54.0)
		_push(game, row.get_center(), buttons_p, Vector2(0.0, 30.0))
		_draw_buttons(game, unlocked, maxed, cost)
		_veil(game, row, buttons_p)
		game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if burst_t >= 0.0 and icon_p >= 1.0:
		_draw_level_burst(game, icon_box, accent)


func _draw_header(game: Node2D, panel: Rect2, portrait: bool) -> void:
	var title_pos: Vector2 = Vector2(panel.get_center().x, panel.position.y + 44.0)
	var title_size: int = 30 if not portrait else 24
	var title_p: float = _phase(0.14, 0.5)
	if title_p >= 1.0:
		game._draw_glitch_title(TITLE, title_pos, title_size, ACCENT)
	elif title_p > 0.0:
		# Titulo digitado letra a letra, ancorado na posicao final.
		var title_font: Font = game.menu_title_font if game.menu_title_font != null else game.font
		var full: Vector2 = title_font.get_string_size(TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size)
		var shown: String = TITLE.substr(0, ceili(float(TITLE.length()) * title_p))
		var origin: Vector2 = Vector2(title_pos.x - full.x * 0.5, title_pos.y + title_font.get_ascent(title_size) - full.y * 0.5)
		game.draw_string(title_font, origin, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, Color(0.96, 0.98, 1.0, 0.4 + 0.6 * title_p))
		var cursor_x: float = origin.x + title_font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x + 4.0
		game.draw_rect(Rect2(cursor_x, title_pos.y - full.y * 0.36, 10.0, full.y * 0.72), Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.85), true)
	var line_p: float = _phase(0.2, 0.5)
	if line_p > 0.0:
		var coins_text: String = "SALDO: %d NUCLEOS  //  NESTA RUN: +%d" % [roundi(shown_coins()), int(game.spectral_coins_collected)]
		game._draw_centered(coins_text, Vector2(panel.get_center().x, panel.position.y + 78.0), 15 if not portrait else 12, Color(0.76, 0.94, 1.0, 0.92 * line_p))


func _draw_icon_column(game: Node2D, icon_box: Rect2, key: String, unlocked: bool, accent: Color, portrait: bool, max_level: int) -> void:
	game.draw_rect(icon_box, Color(0.015, 0.026, 0.04, 0.88), true)
	game.draw_rect(icon_box, Color(accent.r, accent.g, accent.b, 0.8), false, 2)
	var pulse: float = 0.0
	if burst_t >= 0.0:
		pulse = sin(PI * clampf(burst_t / 0.45, 0.0, 1.0))
	var icon_rect: Rect2 = icon_box.grow(-22.0)
	icon_rect = icon_rect.grow(icon_rect.size.x * 0.12 * pulse)
	var aura_texture: Texture2D = game._get_texture("aura_" + key)
	var tint: Color = Color(1.0, 1.0, 1.0, 0.98 if unlocked else 0.28).lerp(Color(1.6, 1.6, 1.4, 1.0), pulse * 0.6)
	if aura_texture != null:
		game._draw_texture_contain(aura_texture, icon_rect, tint)
	else:
		game.draw_circle(icon_box.get_center(), minf(icon_box.size.x, icon_box.size.y) * 0.24 * (1.0 + 0.12 * pulse), Color(accent.r, accent.g, accent.b, 0.38))
	_draw_level_pips(game, icon_box, accent, max_level)
	var name: String = AuraSystem.display_name(String(game._current_specter_name()))
	game._draw_centered(name.to_upper() if unlocked else "???", Vector2(icon_box.get_center().x, icon_box.end.y + 28.0), 22 if not portrait else 17, accent)
	var level_pos: Vector2 = Vector2(icon_box.get_center().x, icon_box.end.y + 56.0)
	var punch: float = 1.0 + 0.4 * pulse
	if punch > 1.0:
		game.draw_set_transform(level_pos * (1.0 - punch), 0.0, Vector2(punch, punch))
	var level_color: Color = Color.WHITE.lerp(GOLD, pulse)
	game._draw_centered("NIVEL %d/%d" % [maxi(1, roundi(shown_level())), max_level], level_pos, 15, level_color)
	if punch > 1.0:
		# O pulso so roda depois da entrada, quando a coluna ja esta sem transform.
		game.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_level_pips(game: Node2D, icon_box: Rect2, accent: Color, max_level: int) -> void:
	var count: int = maxi(1, max_level)
	var gap: float = 3.0
	var row_w: float = icon_box.size.x - 24.0
	var pip_w: float = (row_w - gap * float(count - 1)) / float(count)
	var y: float = icon_box.end.y - 14.0
	var shown: float = shown_level()
	for i in range(count):
		var pip: Rect2 = Rect2(icon_box.position.x + 12.0 + float(i) * (pip_w + gap), y, pip_w, 6.0)
		game.draw_rect(pip, Color(0.12, 0.16, 0.2, 0.9), true)
		var fill: float = clampf(shown - float(i), 0.0, 1.0)
		if fill > 0.0:
			var color: Color = accent
			if burst_t >= 0.0 and i == burst_level - 1:
				color = Color.WHITE.lerp(GOLD, clampf(burst_t / BURST_TIME, 0.0, 1.0))
			game.draw_rect(Rect2(pip.position, Vector2(pip.size.x * fill, pip.size.y)), color, true)


func _draw_info(game: Node2D, info: Rect2, key: String, unlocked: bool, maxed: bool, cost: int, accent: Color, portrait: bool) -> void:
	game.draw_rect(info, Color(0.01, 0.016, 0.028, 0.82), true)
	game.draw_rect(info, Color(accent.r, accent.g, accent.b, 0.64), false, 2)
	var headline: String = "PROXIMO NIVEL" if unlocked and not maxed else ("NIVEL MAXIMO" if maxed else "ESPECTRO BLOQUEADO")
	game._draw_centered(headline, Vector2(info.get_center().x, info.position.y + 30.0), 18, accent)
	var text_rect: Rect2 = Rect2(info.position + Vector2(24.0, 58.0), info.size - Vector2(48.0, 118.0))
	var lines: Array = []
	if not unlocked:
		lines.append("Desbloqueie este espectro antes de investir nucleos nele.")
		if not Dictionary(game._spectrum_unlock_rule(key)).is_empty():
			lines.append(game._spectrum_unlock_objective_text(key, true))
	elif maxed:
		lines.append("Este espectro ja atingiu o limite maximo da run.")
	else:
		lines = game._specter_upgrade_effect_lines()
		lines.append("Custo do upgrade: %d nucleos." % cost)
	game._draw_wrapped("\n".join(lines), text_rect, 14 if not portrait else 12, Color(0.86, 0.94, 1.0, 0.94))
	var status_text: String = String(game.specter_upgrade_message)
	if status_text == "":
		status_text = "Saldo suficiente." if game._specter_can_upgrade() else ("Colete mais nucleos instaveis nas proximas runs." if unlocked and not maxed else "")
	game._draw_centered(status_text, Vector2(info.get_center().x, info.end.y - 34.0), 13 if not portrait else 11, Color(GOLD.r, GOLD.g, GOLD.b, 0.96))


## Barra de nucleos rumo ao proximo nivel. Sobe junto com a contagem do saldo.
func _draw_core_bar(game: Node2D, bar: Rect2, unlocked: bool, maxed: bool, cost: int) -> void:
	game.draw_rect(bar, Color(0.02, 0.03, 0.05, 0.92), true)
	var coins: float = shown_coins()
	var ratio: float = 1.0 if maxed else (0.0 if not unlocked or cost <= 0 else clampf(coins / float(cost), 0.0, 1.0))
	var fill_color: Color = GOLD if maxed or ratio >= 1.0 else ACCENT
	if not unlocked:
		fill_color = Color(0.42, 0.48, 0.54)
	if ratio > 0.0:
		var fill: Rect2 = Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y))
		game.draw_rect(fill, Color(fill_color.r, fill_color.g, fill_color.b, 0.78), true)
		game.draw_rect(Rect2(fill.position, Vector2(fill.size.x, 3.0)), Color(1.0, 1.0, 1.0, 0.35), true)
		if coins_elapsed < COUNT_TIME and coins_elapsed > 0.0:
			game.draw_rect(Rect2(fill.end.x - 3.0, bar.position.y - 2.0, 3.0, bar.size.y + 4.0), Color(1.0, 1.0, 1.0, 0.9), true)
	if ratio >= 1.0 and unlocked and not maxed:
		var glow: float = 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.006)
		game.draw_rect(bar.grow(2.0), Color(GOLD.r, GOLD.g, GOLD.b, 0.35 + 0.4 * glow), false, 2)
	game.draw_rect(bar, Color(fill_color.r, fill_color.g, fill_color.b, 0.7), false, 1)
	var label: String = "NIVEL MAXIMO" if maxed else ("BLOQUEADO" if not unlocked else "NUCLEOS %d / %d" % [roundi(coins), cost])
	game._draw_centered(label, bar.get_center() + Vector2(0.0, 1.0), 12, Color(1.0, 1.0, 1.0, 0.95))


func _draw_buttons(game: Node2D, unlocked: bool, maxed: bool, cost: int) -> void:
	var can_upgrade: bool = game._specter_can_upgrade()
	game._draw_big_button(game.buttons["specter_upgrade_prev"], "<", Color(0.02, 0.08, 0.12, 0.88), Color(0.5, 0.94, 1.0))
	game._draw_big_button(game.buttons["specter_upgrade_next"], ">", Color(0.02, 0.08, 0.12, 0.88), Color(0.5, 0.94, 1.0))
	var confirm_label: String = "EVOLUIR (%d)" % cost if unlocked and not maxed else "INDISPONIVEL"
	game._draw_big_button(game.buttons["specter_upgrade_confirm"], confirm_label, Color(0.02, 0.16, 0.14, 0.88) if can_upgrade else Color(0.09, 0.09, 0.11, 0.72), ACCENT if can_upgrade else Color(0.42, 0.48, 0.54))
	game._draw_big_button(game.buttons["specter_upgrade_continue"], "CONTINUAR", Color(0.12, 0.04, 0.08, 0.88), Color(1.0, 0.24, 0.42))


## Estouro de nivel: clarao, dois aneis, raios fixos e "+1 NIVEL" subindo.
## Tudo em primitivas; ~20 chamadas de desenho por quadro durante 1,1 s.
func _draw_level_burst(game: Node2D, icon_box: Rect2, accent: Color) -> void:
	var k: float = clampf(burst_t / BURST_TIME, 0.0, 1.0)
	var fade: float = 1.0 - k
	var c: Vector2 = icon_box.get_center()
	var r: float = minf(icon_box.size.x, icon_box.size.y) * 0.5
	game.draw_circle(c, r * 0.9, Color(accent.r, accent.g, accent.b, 0.32 * fade * fade))
	for ring in range(2):
		var rk: float = clampf((burst_t - 0.14 * float(ring)) / (BURST_TIME * 0.75), 0.0, 1.0)
		if rk > 0.0 and rk < 1.0:
			var ring_color: Color = (GOLD if ring == 0 else accent)
			game.draw_arc(c, r * (0.45 + 1.25 * _ease_out(rk)), 0.0, TAU, 40, Color(ring_color.r, ring_color.g, ring_color.b, 0.9 * (1.0 - rk)), 3.0 - float(ring))
	var reach: float = r * (0.5 + 1.1 * _ease_out(k))
	for i in range(SPARKS):
		var dir: Vector2 = Vector2.RIGHT.rotated(TAU * float(i) / float(SPARKS) + 0.26)
		var length: float = r * (0.22 if i % 2 == 0 else 0.14) * fade
		game.draw_line(c + dir * (reach - length), c + dir * reach, Color(GOLD.r, GOLD.g, GOLD.b, 0.95 * fade), 2.0)
	var rise: float = _ease_out(k * 1.4)
	var text_alpha: float = clampf(k * 6.0, 0.0, 1.0) * clampf((1.0 - k) * 2.5, 0.0, 1.0)
	game._draw_centered_outlined("+1 NIVEL", c + Vector2(0.0, -r * 0.35 - 46.0 * rise), 22, Color(GOLD.r, GOLD.g, GOLD.b, text_alpha), Color(0.0, 0.0, 0.0, 0.8 * text_alpha), 3)
