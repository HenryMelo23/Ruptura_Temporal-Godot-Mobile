class_name RTMerchantStatsBoard
extends RefCounted

## Balanca do Bussola (o "scales" no meio da oficina): pesa a Geovana e abre a
## tabela com os atributos dela, cada valor pintado por nivel (03/12).
##
## CORES (mesma regra para todos os atributos):
##   r = quanto do caminho entre o valor BASE e o TETO ela ja percorreu
##       (invertido nas recargas, onde menor e melhor).
##   VERMELHO  r <= 2%   : no valor inicial ou abaixo dele (nada investido ou
##                          penalizado por chip/aura).
##   AMARELO   2% < r < 50%: ja melhorou, mas nao chegou a metade do teto.
##   VERDE     r >= 50%  : passou da metade do caminho ate o teto.
## Base = valor de inicio da run do personagem. Teto = limite real do codigo
## quando existe (critico 100%, defesa 50, intervalo de ataque 0,28 s dos
## itens, recarga do dash 0,5 s, velocidade +90%) ou uma meta de build forte
## quando o jogo nao limita (dano e vida 3x a base, regeneracao 1% da vida/s,
## roubo de vida 24%, dano critico x9, alcance +6 Horizontes).
##
## Modo "merchant_stats": o mundo para enquanto a tabela esta aberta. Fecha
## com toque/clique em qualquer lugar, Esc/B ou se afastando da balanca.

const MODE := "merchant_stats"
const POS := Vector2(432.0, 422.0)
const USE_RADIUS := 92.0
const RED := 0
const YELLOW := 1
const GREEN := 2
const RED_MAX := 0.02
const GREEN_MIN := 0.5

var core: Node = null
var armed := true
var opened_at := 0.0
var _return_mode := "game"
var close_rect := Rect2()


func configure(runtime_core: Node) -> void:
	core = runtime_core


## Progresso 0..1 entre base e teto (lower_better inverte).
static func progress(value: float, base: float, top: float, lower_better: bool = false) -> float:
	var span: float = (base - top) if lower_better else (top - base)
	if absf(span) < 0.000001:
		return 0.0
	var gained: float = (base - value) if lower_better else (value - base)
	return gained / span


static func tier_for(ratio: float) -> int:
	if ratio <= RED_MAX:
		return RED
	if ratio < GREEN_MIN:
		return YELLOW
	return GREEN


static func tier_color(tier: int) -> Color:
	match tier:
		RED:
			return Color(1.0, 0.34, 0.32)
		YELLOW:
			return Color(1.0, 0.84, 0.3)
	return Color(0.42, 1.0, 0.5)


static func row(id: String, label: String, value: float, base: float, top: float, text: String, lower_better: bool = false) -> Dictionary:
	var r: float = progress(value, base, top, lower_better)
	return {"id": id, "label": label, "value": value, "base": base, "top": top, "text": text, "progress": clampf(r, 0.0, 1.0), "tier": tier_for(r)}


## Os atributos atuais do jogador local, ja com cor.
func rows() -> Array:
	var c := core
	var out: Array = []
	var base_speed: float = float(c.PLAYER_BASE_SPEED)
	var speed: float = float(c.player_speed) * float(c._new_common_speed_multiplier())
	out.append(row("speed", "VELOCIDADE", speed, base_speed, base_speed * (1.0 + RTSpeedItemCurve.TOTAL_CAP), "%d" % int(round(speed))))
	var base_interval: float = float(c._manifestation_attack_interval())
	var aps: float = 1.0 / maxf(0.05, float(c._current_attack_interval()))
	out.append(row("attack_speed", "VEL. DE ATAQUE", aps, 1.0 / maxf(0.05, base_interval), 1.0 / 0.28, "%.2f/s" % aps))
	var base_damage: float = float(c._manifestation_base_damage())
	out.append(row("damage", "DANO", float(c.player_damage), base_damage, base_damage * 3.0, "%d" % int(round(float(c.player_damage)))))
	var crit: float = float(c.player_crit_chance) + float(c.skirmish_items_controller.crit_bonus())
	out.append(row("crit", "CRÍTICO", crit, 0.0, 1.0, "%d%%" % int(round(crit * 100.0))))
	var crit_mult: float = 3.0 * (1.0 + maxf(0.0, crit - 1.0)) * float(c.roguelike_point_card_controller.critical_damage_multiplier())
	out.append(row("crit_damage", "DANO CRÍTICO", crit_mult, 3.0, 9.0, "x%.1f" % crit_mult))
	var base_hp: float = float(c.PLAYER_BASE_HP)
	out.append(row("hp", "VIDA MÁXIMA", float(c.player_hp_max), base_hp, base_hp * 3.0, "%d" % int(c.player_hp_max)))
	var regen: float = float(c._tregua_regen_per_second())
	out.append(row("regen", "REGENERAÇÃO", regen / maxf(1.0, float(c.player_hp_max)), 0.0, 0.01, "%.1f/s" % regen))
	var lifesteal: float = float(c.player_lifesteal)
	out.append(row("lifesteal", "ROUBO DE VIDA", lifesteal, 0.0, 0.24, "%d%%" % int(round(lifesteal * 100.0))))
	var defense: float = float(c.player_defense)
	out.append(row("defense", "DEFESA", defense, 0.0, float(c.COMMON_DEFENSE_CAP), "%d" % int(round(defense))))
	var reach: float = float(c._auto_attack_range())
	var base_reach: float = RTRangedAttackRange.BASE_RANGE
	var top_reach: float = base_reach + RTRangedAttackRange.RANGE_PER_STACK * 6.0
	if reach < base_reach * 0.75:
		# Corpo a corpo: o alcance base e outro, conta so os Horizontes.
		var stacks: float = float(RTRangedAttackRange.card_count(c))
		out.append(row("range", "ALCANCE", stacks, 0.0, 6.0, "%d" % int(round(reach))))
	else:
		out.append(row("range", "ALCANCE", reach, base_reach, top_reach, "%d" % int(round(reach))))
	var skill_base: float = float(c._skill_cooldown_base())
	var skill: float = float(c._skill_cooldown())
	out.append(row("skill_cd", "RECARGA HAB.", skill, skill_base, skill_base * 0.5, "%.1fs" % skill, true))
	var dash_reduction: float = maxf(0.0, float(c.PLAYER_BASE_DASH_COOLDOWN) - float(c.player_dash_cooldown))
	out.append(row("dash_cd", "RECARGA DASH", dash_reduction, 0.0, float(c.PLAYER_BASE_DASH_COOLDOWN) - 0.5, "%.1fs" % float(c._current_dash_cooldown())))
	return out


# ================================================================ modo
func is_open() -> bool:
	return core != null and String(core.mode) == MODE


func _now() -> float:
	return float(Time.get_ticks_msec()) * 0.001


func open() -> bool:
	if core == null or is_open() or String(core.mode) != "game":
		return false
	_return_mode = String(core.mode)
	core.mode = MODE
	opened_at = _now()
	core._play_sfx("ui_manifest_switch", 0.01, 0.4, 0.95)
	return true


func close() -> void:
	if not is_open():
		return
	core.mode = _return_mode if _return_mode != MODE else "game"
	armed = false


## Chamado pela oficina com o mundo livre.
func update() -> void:
	if core._dialogue().busy() or String(core.mode) != "game":
		return
	var dist: float = Vector2(core.player_pos).distance_to(POS)
	if dist > USE_RADIUS * 1.35:
		armed = true
	if dist <= USE_RADIUS and armed:
		armed = false
		open()


func handle_input(event: InputEvent) -> bool:
	if not is_open():
		return false
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ESCAPE, KEY_BACKSPACE, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_F, KEY_E]:
			close()
		return true
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START]:
			close()
		return true
	var pressed: bool = (event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	# Meio segundo de folga: o toque que trouxe ela ate a balanca nao fecha.
	if pressed and _now() - opened_at > 0.35:
		close()
	return true
