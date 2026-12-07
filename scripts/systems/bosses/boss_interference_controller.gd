extends RefCounted
## Interferencia do chefe: depois de 10 min dentro da MESMA fase, o chefe dela
## passa a atrapalhar de longe, com uma regra ligada ao tema dele. A cada minuto
## a mais a interferencia sobe um nivel (0..MAX_LEVEL). Quando o chefe morre, a
## interferencia acaba e a fase passa a gerar o DOBRO de inimigos ate a saida.
##
## Decisoes do usuario (30/11/2026):
## - relogio por fase (o mesmo _phase_elapsed_time da Corrupcao, que fica parado
##   na dimensao do Mercador), separado da Corrupcao Cronologica dos 8 min;
## - a interferencia pausa enquanto o chefe e chamado ou luta em pessoa;
## - o dobro de inimigos so vale se o chefe morrer com a interferencia ja ativa
##   e dura ate sair da fase (o teto de inimigos do aparelho continua valendo);
## - fase 5 / UMBRA e excecao.
##
## Interferencias (regras em boss_interference_fields.gd / _strikes.gd):
##  1 Cronoguejo: MARE fecha em circulo ate o altar; na agua o jogador fica lento.
##  2 Pinguim Rei: SOPRO empurra contra o movimento; o vento vira com aviso.
##  3 Pai-Rato: CIRCULOS DO RITUAL explodem em miasma depois do aviso.
##  4 Nexo Anfibio: LINGUA cruza a tela pela linha avisada e puxa para a borda.
##  6 Matriarca da Chaga: CHUVA ACIDA com sombra no chao e pocas.
##  7 Fenix: SOBREVOO deixa faixas de fogo no chao.
##  8 Casco-de-Sol: SOMBRA DO PONTEIRO gira no altar e deixa o tempo lento.
##  9 Oito Olhos: APAGAO (menos lamparinas e cone de visao menor).
## 10 Dona Boleta: HOLOFOTE trava num circulo e o ROJAO cai na batida.
##
## Ganchos (uma linha cada):
## - enemy_manager.update_enemies -> update(delta)
## - enemy_manager.get_desired_enemy_limit / spawn_wave -> enemy_multiplier()
## - core._environment_player_slow_mult -> player_move_mult()
## - cripta_controller (_update_lamps, cone_range, aura) -> cripta_lamp_want / cripta_vision_mult
## - combat_effects_presentation -> BossInterferencePresentation.draw_world / draw_screen
## Autoridade de mundo apenas: so o jogador local sofre os efeitos (ver backlog MP).

const Fields := preload("res://scripts/systems/bosses/boss_interference_fields.gd")
const Strikes := preload("res://scripts/systems/bosses/boss_interference_strikes.gd")

const START_TIME := 600.0
const PREWARN_TIME := 570.0
const STEP_TIME := 60.0
const MAX_LEVEL := 6
const ALERT_TIME := 3.4
const PHASES := [1, 2, 3, 4, 6, 7, 8, 9, 10]
const INFO := {
	1: {"name": "MARE DO CRONOGUEJO", "pre": "A MARE ESTA VOLTANDO", "step": "A MARE SOBE", "color": Color(0.36, 0.82, 1.0)},
	2: {"name": "SOPRO DO PINGUIM REI", "pre": "UM VENTO GELADO SE APROXIMA", "step": "O SOPRO ENGROSSA", "color": Color(0.78, 0.94, 1.0)},
	3: {"name": "RITUAL DO PAI-RATO", "pre": "OS SINOS DO ESGOTO TOCAM", "step": "O RITUAL SE ESPALHA", "color": Color(0.58, 1.0, 0.36)},
	4: {"name": "LINGUA DO NEXO", "pre": "ALGO TE OBSERVA DO NEXO", "step": "O NEXO TEM MAIS FOME", "color": Color(1.0, 0.34, 0.82)},
	6: {"name": "CHUVA DA MATRIARCA", "pre": "O CEU DA CHAGA ESCURECE", "step": "A CHUVA ENGROSSA", "color": Color(0.82, 1.0, 0.24)},
	7: {"name": "SOBREVOO DA FENIX", "pre": "UMA SOMBRA CRUZA AS CINZAS", "step": "A FENIX VOA MAIS BAIXO", "color": Color(1.0, 0.56, 0.16)},
	8: {"name": "SOMBRA DO PONTEIRO", "pre": "O RELOGIO DE SOL DESPERTA", "step": "O PONTEIRO ACELERA", "color": Color(1.0, 0.84, 0.36)},
	9: {"name": "APAGAO DOS OITO OLHOS", "pre": "AS LAMPARINAS TREMEM", "step": "A ESCURIDAO AVANCA", "color": Color(1.0, 0.22, 0.26)},
	10: {"name": "HOLOFOTE DA DONA BOLETA", "pre": "A DONA BOLETA ESTA DE OLHO", "step": "MAIS UM HOLOFOTE", "color": Color(1.0, 0.46, 0.86)},
}

var game: Node = null
## Passou dos 10 min e o chefe ainda nao morreu.
var active := false
## Chefe sendo chamado/lutando ou jogador no Mercador: nada acontece.
var paused := false
## Chefe morto: a interferencia acabou nesta fase.
var ended := false
## Chefe morto com a interferencia ativa: dobro de inimigos ate sair da fase.
var doubled := false
var level := 0
## Teto efetivo de inimigos quando o chefe morreu (antes do dobro).
var cap_at_end := 0
var alert_timer := 0.0
var step_flash := 0.0
var _phase := -1
var _last_elapsed := 0.0
var _prewarned := false
var _alert_pending := false
var _alert_hold := 0.0
## Perigos telegrafados (circulos, linguas, gotas, faixas, holofotes).
var hazards: Array[Dictionary] = []
## Lentidao de impacto (miasma do ritual, sombra do ponteiro).
var slow_timer := 0.0
var slow_mult := 1.0
## Lentidao continua da agua (recalculada a cada quadro).
var water_mult := 1.0
var dot_tick := 0.0
var strike_timer := 0.0
var spawn_acc := 0.0
var beat_count := 0
## Mare (fase 1).
var tide_center := Vector2.ZERO
var tide_full := 0.0
var tide_radius := 0.0
var in_water := false
## Sopro (fase 2).
var wind_dir := Vector2.LEFT
var wind_next := Vector2.LEFT
var wind_force := 0.0
var wind_timer := 0.0
var wind_turn := 0.0
## Ponteiro (fase 8).
var gnomon_angle := 0.0
## Voo da Fenix (fase 7): passagens que faltam no voo atual.
var fire_passes_left := 0
var fire_pass_index := 0
var fire_pass_timer := 0.0
var fire_angle := 0.0
var fire_spin := 1.0
var remote_cadence: Dictionary = {}
## Recompensa do dobro de inimigos (cristal bonus e item do modo Drop).
var rewards := RTBossInterferenceRewards.new()


func bind_game(p_game: Node) -> void:
	game = p_game
	rewards.bind(p_game, self)


func unbind_game() -> void:
	# Break the RefCounted controller <-> rewards cycle when Main leaves the tree.
	# Dedicated multiplayer smokes create and destroy several runtimes in one
	# process, so leaving this pair bound kept both scripts/resources alive.
	rewards.bind(null, null)
	game = null


func reset() -> void:
	active = false
	paused = false
	ended = false
	doubled = false
	level = 0
	alert_timer = 0.0
	step_flash = 0.0
	_prewarned = false
	_alert_pending = false
	hazards.clear()
	slow_timer = 0.0
	slow_mult = 1.0
	water_mult = 1.0
	in_water = false
	dot_tick = 0.0
	strike_timer = 0.0
	spawn_acc = 0.0
	beat_count = 0
	tide_radius = 0.0
	wind_force = 0.0
	wind_turn = 0.0
	fire_passes_left = 0
	fire_pass_index = 0
	fire_pass_timer = 0.0
	remote_cadence.clear()


## Estado publico necessario para que clientes renderizem a mesma interferencia
## e a Cripta aplique o mesmo alcance visual e quantidade de lamparinas.
func public_snapshot() -> Dictionary:
	return {
		"active": active,
		"paused": paused,
		"ended": ended,
		"doubled": doubled,
		"level": level,
		"alert_timer": alert_timer,
		"step_flash": step_flash,
		"phase": _phase,
		"hazards": hazards.duplicate(true),
		"tide_center": tide_center,
		"tide_full": tide_full,
		"tide_radius": tide_radius,
		"in_water": in_water,
		"wind_dir": wind_dir,
		"wind_next": wind_next,
		"wind_force": wind_force,
		"wind_timer": wind_timer,
		"wind_turn": wind_turn,
		"gnomon_angle": gnomon_angle,
	}


func apply_remote_snapshot(snapshot: Dictionary) -> void:
	active = bool(snapshot.get("active", false))
	paused = bool(snapshot.get("paused", false))
	ended = bool(snapshot.get("ended", false))
	doubled = bool(snapshot.get("doubled", false))
	level = clampi(int(snapshot.get("level", 0)), 0, MAX_LEVEL)
	alert_timer = maxf(0.0, float(snapshot.get("alert_timer", 0.0)))
	step_flash = maxf(0.0, float(snapshot.get("step_flash", 0.0)))
	_phase = int(snapshot.get("phase", _phase))
	var incoming = snapshot.get("hazards", [])
	hazards.clear()
	if incoming is Array:
		for hazard_value in incoming:
			if hazard_value is Dictionary:
				hazards.append(Dictionary(hazard_value).duplicate(true))
	tide_center = Vector2(snapshot.get("tide_center", tide_center))
	tide_full = maxf(0.0, float(snapshot.get("tide_full", tide_full)))
	tide_radius = maxf(0.0, float(snapshot.get("tide_radius", tide_radius)))
	in_water = bool(snapshot.get("in_water", false))
	wind_dir = Vector2(snapshot.get("wind_dir", wind_dir))
	wind_next = Vector2(snapshot.get("wind_next", wind_next))
	wind_force = maxf(0.0, float(snapshot.get("wind_force", wind_force)))
	wind_timer = maxf(0.0, float(snapshot.get("wind_timer", wind_timer)))
	wind_turn = maxf(0.0, float(snapshot.get("wind_turn", wind_turn)))
	gnomon_angle = float(snapshot.get("gnomon_angle", gnomon_angle))


## Replica apenas os campos continuos contra o jogador local. Golpes e dano
## continuam confirmados pela autoridade por RPC.
func update_remote(delta: float) -> void:
	if game == null or not running():
		water_mult = 1.0
		return
	alert_timer = maxf(0.0, alert_timer - delta)
	step_flash = maxf(0.0, step_flash - delta)
	slow_timer = maxf(0.0, slow_timer - delta)
	if slow_timer <= 0.0:
		slow_mult = 1.0
	water_mult = 1.0
	match _phase:
		1:
			in_water = Fields.in_tide(self, Vector2(game.player_pos))
			if in_water:
				water_mult = Fields.TIDE_SLOW
		2:
			push_player(Vector2(wind_dir) * wind_force * delta)
		8:
			if Fields.in_gnomon(self, Vector2(game.player_pos)):
				slow_player(Fields.GNOMON_SLOW, 0.24)


func remote_targets() -> Array:
	var result: Array = []
	if game == null:
		return result
	for target_value in game._combat_targets():
		var target: Dictionary = target_value
		if not bool(target.get("local", false)) and int(target.get("peer_id", 0)) > 0:
			result.append(target)
	return result


func remote_hit_ratio(target: Dictionary, ratio: float, source: String) -> void:
	var peer_id := int(target.get("peer_id", 0))
	var hp_max := maxf(1.0, float(target.get("hp_max", 1.0)))
	if peer_id > 0:
		game._send_peer_damage(peer_id, maxi(1, int(round(hp_max * ratio))), source)


func remote_status(target: Dictionary, effect_name: String, duration: float, cadence_key: String = "", interval: float = 0.0) -> void:
	var peer_id := int(target.get("peer_id", 0))
	if peer_id <= 0:
		return
	var key := "%d:%s" % [peer_id, cadence_key if cadence_key != "" else effect_name]
	if interval > 0.0 and float(remote_cadence.get(key, 0.0)) > 0.0:
		return
	game._request_peer_status(peer_id, effect_name, game._hostile_control_duration(duration))
	if interval > 0.0:
		remote_cadence[key] = interval


func remote_reposition(target: Dictionary, offset: Vector2, source: String, cadence_key: String = "", interval: float = 0.0) -> void:
	var peer_id := int(target.get("peer_id", 0))
	if peer_id <= 0:
		return
	var key := "%d:%s" % [peer_id, cadence_key if cadence_key != "" else source]
	if interval > 0.0 and float(remote_cadence.get(key, 0.0)) > 0.0:
		return
	game._send_peer_hostile_reposition(peer_id, Vector2(target.get("pos", Vector2.ZERO)) + offset, source)
	if interval > 0.0:
		remote_cadence[key] = interval


func remote_dot(target: Dictionary, ratio: float, source: String) -> void:
	var peer_id := int(target.get("peer_id", 0))
	var key := "%d:dot:%s" % [peer_id, source]
	if float(remote_cadence.get(key, 0.0)) > 0.0:
		return
	remote_hit_ratio(target, ratio, source)
	remote_cadence[key] = Strikes.DOT_PERIOD


func _advance_remote_cadence(delta: float) -> void:
	for key in remote_cadence.keys():
		var value := float(remote_cadence[key]) - delta
		if value <= 0.0:
			remote_cadence.erase(key)
		else:
			remote_cadence[key] = value


## Nivel da interferencia para este tempo de fase (-1 = ainda nao comecou).
static func level_at(elapsed: float) -> int:
	if elapsed < START_TIME:
		return -1
	return mini(MAX_LEVEL, int(floor((elapsed - START_TIME) / STEP_TIME)))


## Todo quadro da autoridade, antes do laco de inimigos.
func update(delta: float) -> void:
	if game == null:
		return
	var phase: int = int(game.current_phase)
	var elapsed: float = float(game._phase_elapsed_time())
	_advance_remote_cadence(delta)
	if phase != _phase or elapsed + 5.0 < _last_elapsed:
		reset()
		_phase = phase
	_last_elapsed = elapsed
	if not PHASES.has(phase) or ended:
		return
	if bool(game.boss_dead):
		_end()
		return
	paused = bool(game.boss_active) or float(game.boss_call_timer) >= 0.0 or bool(game._merchant_dimension().active)
	if paused:
		_clear_transient()
		return
	if not _prewarned and elapsed >= PREWARN_TIME and elapsed < START_TIME:
		_prewarned = true
		game._add_text(String(INFO[phase]["pre"]), game.player_pos + Vector2(0, -100), Color(INFO[phase]["color"]), 2.0, 19)
		alert_timer = 1.6
	var lv: int = level_at(elapsed)
	if lv < 0:
		alert_timer = maxf(0.0, alert_timer - delta)
		return
	if not active:
		active = true
		level = lv
		_alert_pending = true
		_alert_hold = 0.4
		_begin(phase)
	elif lv > level:
		level = lv
		step_flash = 1.6
		game._add_text("%s  (%d)" % [String(INFO[phase]["step"]), level + 1], game.player_pos + Vector2(0, -104), Color(INFO[phase]["color"]), 1.8, 18)
	if _alert_pending:
		_update_pending_alert(delta)
	alert_timer = maxf(0.0, alert_timer - delta)
	step_flash = maxf(0.0, step_flash - delta)
	slow_timer = maxf(0.0, slow_timer - delta)
	if slow_timer <= 0.0:
		slow_mult = 1.0
	water_mult = 1.0
	match phase:
		1:
			Fields.update_tide(self, game, delta)
		2:
			Fields.update_wind(self, game, delta)
		8:
			Fields.update_gnomon(self, game, delta)
		9:
			pass
		_:
			Strikes.update(self, game, phase, delta)


func color() -> Color:
	return Color(INFO.get(_phase, INFO[1])["color"])


func phase() -> int:
	return _phase


## Efeito no mapa agora (ativo, sem pausa).
func running() -> bool:
	return active and not paused and not ended


## Dobro de inimigos depois do chefe (1 = normal). So na fase em que o chefe morreu.
func enemy_multiplier() -> int:
	return 2 if doubled and game != null and int(game.current_phase) == _phase else 1


## A densidade levada para a proxima fase ignora o dobro desta.
func carry_cap(previous_effective_cap: int) -> int:
	if not doubled:
		return previous_effective_cap
	return mini(previous_effective_cap, maxi(cap_at_end, int(ceil(float(previous_effective_cap) / 2.0))))


func player_move_mult() -> float:
	if not running():
		return 1.0
	return minf(water_mult, slow_mult if slow_timer > 0.0 else 1.0)


## Fase 9: lamparinas acesas ao mesmo tempo (base = o que a fase queria).
func cripta_lamp_want(base: int) -> int:
	if not running() or _phase != 9:
		return base
	return maxi(0, base - (level + 1))


## Fase 9: o cone de visao encurta a cada minuto.
func cripta_vision_mult() -> float:
	if not running() or _phase != 9:
		return 1.0
	return maxf(0.5, 1.0 - 0.07 * float(level + 1))


# ------------------------------------------------------------ jogador
func can_affect_player() -> bool:
	return not bool(game.is_dead) and not bool(game._player_invulnerable())


func slow_player(mult: float, seconds: float, label: String = "") -> void:
	if not can_affect_player():
		return
	if slow_timer <= 0.0 and label != "":
		game._add_text(label, game.player_pos + Vector2(0, -72), color(), 0.9, 16)
	slow_mult = minf(slow_mult, mult) if slow_timer > 0.0 else mult
	slow_timer = maxf(slow_timer, float(game._hostile_control_duration(seconds)))


func hit_player(ratio: float, source: String) -> void:
	if not can_affect_player():
		return
	game._damage_player(maxi(1, int(float(game.player_hp_max) * ratio)), source)


func dot_player(ratio: float, source: String) -> void:
	if not can_affect_player():
		return
	game._apply_direct_dot_player_damage(maxi(1, int(float(game.player_hp_max) * ratio)), source)


func push_player(offset: Vector2) -> void:
	if not can_affect_player() or offset.length_squared() < 0.0001:
		return
	game._shove_player(game._hostile_knockback(offset))


func add_hazard(hazard: Dictionary) -> Dictionary:
	if hazards.size() >= 48:
		hazards.pop_front()
	hazard["age"] = 0.0
	hazards.append(hazard)
	return hazard


# ------------------------------------------------------------ ciclo
func _begin(phase: int) -> void:
	strike_timer = 1.2
	spawn_acc = 0.0
	match phase:
		1:
			Fields.begin_tide(self, game)
		2:
			Fields.begin_wind(self, game)
		8:
			Fields.begin_gnomon(self, game)


func _end() -> void:
	ended = true
	if active:
		cap_at_end = int(game._enemy_limit())
		doubled = true
		game._add_text("A INTERFERENCIA ACABOU... A HORDA DOBRA", game.player_pos + Vector2(0, -118), color(), 2.4, 18)
	active = false
	_clear_transient()


func _clear_transient() -> void:
	hazards.clear()
	slow_timer = 0.0
	slow_mult = 1.0
	water_mult = 1.0
	in_water = false
	wind_force = 0.0
	fire_passes_left = 0


func _update_pending_alert(delta: float) -> void:
	_alert_hold -= delta
	if _alert_hold > 0.0 or float(game.event_alert_timer) > 0.0:
		return
	_alert_pending = false
	alert_timer = ALERT_TIME
	game._show_event_alert(String(INFO[_phase]["name"]), color())
	game._vibrate(120, 0.5)
	game._play_sfx("Boss-Onda.mp3", 0.0, 0.5, 0.8)
