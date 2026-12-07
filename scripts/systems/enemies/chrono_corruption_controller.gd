extends RefCounted
## Corrupcao Cronologica: a partir de 8 min farmando a MESMA fase, a ruptura
## altera o DNA dos inimigos comuns. Este owner guarda o relogio, sorteia quem
## sofre mutacao (35% aos 8 min, subindo ate no maximo 80% aos 12 min), avisa o
## jogador e aplica os efeitos no jogador (lentidao, raiz, cegueira, necrose).
## As evolucoes de cada inimigo moram nos owners por fase (chrono_corruption_pN).
##
## Decisoes do usuario (30/11/2026): relogio por fase (zera ao trocar de fase),
## so inimigos comuns (chefes e minibosses ficam de fora), teto de 80% e
## controle medio (lentidao 35% por 2 s, atordoamento 1,0 s, raiz 1,2 s).
##
## Ganchos (uma linha cada):
## - enemy_manager.update_enemies -> update(delta)
## - enemy_manager._update_enemies_body -> before_enemy / update_enemy / on_contact_hit
## - core._damage_enemy -> damage_taken_multiplier
## - core._kill_enemy -> intercept_death
## - core._environment_player_slow_mult -> player_move_mult
## Autoridade de mundo apenas: clientes nao veem a mutacao (ver backlog MP).

const P1 := preload("res://scripts/systems/enemies/chrono_corruption_phase1.gd")
const P2 := preload("res://scripts/systems/enemies/chrono_corruption_phase2.gd")
const P3 := preload("res://scripts/systems/enemies/chrono_corruption_phase3.gd")
const P4 := preload("res://scripts/systems/enemies/chrono_corruption_phase4.gd")
const P6 := preload("res://scripts/systems/enemies/chrono_corruption_phase6.gd")

const START_TIME := 480.0
const FULL_TIME := 720.0
const MIN_CHANCE := 0.35
const MAX_CHANCE := 0.80
const PREWARN_TIME := 450.0
const SLOW_MULT := 0.65
const SLOW_TIME := 2.0
const STUN_TIME := 1.0
const ROOT_TIME := 1.2
const BLIND_TIME := 3.2
const BLIND_MAX_STACKS := 4
const NECROSE_TIME := 4.2
const NECROSE_TICK := 0.6
const NECROSE_RATIO := 0.014
const ALERT_TIME := 3.2
const COLOR := Color(0.62, 1.0, 0.34)
const GLITCH := Color(0.3, 0.95, 1.0)
const PHASES := [1, 2, 3, 4, 6]

var game: Node = null
var active := false
var chance := 0.0
var alert_timer := 0.0
var _phase := -1
var _last_elapsed := 0.0
var _prewarned := false
## O Arauto (fases 1 e 6) tambem chega aos 8 min: o aviso espera a entrada dele.
var _alert_pending := false
var _alert_hold := 0.0
var _arauto_seen := false
## Perigos proprios (poeira, zonas, fogo, laser, chicote, onda, ecos, curas).
var hazards: Array[Dictionary] = []
## Disparos de inimigos corrompidos acompanhados ate sumirem.
var tracked: Array[Dictionary] = []
var _pending_summons: Array[Dictionary] = []
var slow_timer := 0.0
var root_timer := 0.0
var blind_timer := 0.0
var blind_stacks := 0
var necrose_timer := 0.0
var necrose_tick := 0.0
var bleed_timer := 0.0
var bleed_tick := 0.0
var psalm_timer := 0.0
var _snap_owner: Dictionary = {}
var _snap_bullets := 0
var _snap_p3 := 0
var _snap_p4 := 0


func bind_game(p_game: Node) -> void:
	game = p_game


static func chance_at(elapsed: float) -> float:
	if elapsed < START_TIME:
		return 0.0
	return minf(MAX_CHANCE, MIN_CHANCE + (elapsed - START_TIME) / (FULL_TIME - START_TIME) * (MAX_CHANCE - MIN_CHANCE))


func reset() -> void:
	active = false
	chance = 0.0
	alert_timer = 0.0
	_prewarned = false
	_alert_pending = false
	hazards.clear()
	tracked.clear()
	_pending_summons.clear()
	slow_timer = 0.0
	root_timer = 0.0
	blind_timer = 0.0
	blind_stacks = 0
	necrose_timer = 0.0
	bleed_timer = 0.0
	psalm_timer = 0.0
	_snap_owner = {}


## Estado visual autoritativo. Efeitos de combate continuam resolvidos apenas
## pela autoridade; a replica usa isto para desenhar alertas e perigos iguais.
func public_snapshot() -> Dictionary:
	return {
		"active": active,
		"chance": chance,
		"alert_timer": alert_timer,
		"phase": _phase,
		"hazards": hazards.duplicate(true),
	}


func apply_remote_snapshot(snapshot: Dictionary) -> void:
	active = bool(snapshot.get("active", false))
	chance = clampf(float(snapshot.get("chance", 0.0)), 0.0, MAX_CHANCE)
	alert_timer = maxf(0.0, float(snapshot.get("alert_timer", 0.0)))
	_phase = int(snapshot.get("phase", _phase))
	var incoming = snapshot.get("hazards", [])
	hazards.clear()
	if incoming is Array:
		for hazard_value in incoming:
			if hazard_value is Dictionary:
				hazards.append(Dictionary(hazard_value).duplicate(true))


## Efeitos individuais chegam por RPC da autoridade; so o peer atingido os
## avanca. Isso evita que um perigo do host afete todos os clientes por engano.
func apply_remote_status(effect_name: String, duration: float) -> void:
	var safe_duration := maxf(0.0, duration)
	match effect_name:
		"chrono_slow": slow_timer = maxf(slow_timer, safe_duration)
		"chrono_root": root_timer = maxf(root_timer, safe_duration)
		"chrono_blind":
			blind_stacks = mini(BLIND_MAX_STACKS, blind_stacks + 1)
			blind_timer = maxf(blind_timer, safe_duration)
		"chrono_necrose":
			if necrose_timer <= 0.0:
				necrose_tick = NECROSE_TICK
			necrose_timer = maxf(necrose_timer, safe_duration)
		"chrono_bleed":
			bleed_timer = maxf(bleed_timer, safe_duration)
			bleed_tick = 0.5 if bleed_tick <= 0.0 else minf(bleed_tick, 0.5)


func update_remote(delta: float) -> void:
	alert_timer = maxf(0.0, alert_timer - delta)
	_update_player_effects(delta)


## Todo quadro da autoridade, antes do laco de inimigos.
func update(delta: float) -> void:
	if game == null:
		return
	var phase: int = int(game.current_phase)
	var elapsed: float = float(game._phase_elapsed_time())
	if phase != _phase or elapsed + 5.0 < _last_elapsed:
		reset()
		_phase = phase
	_last_elapsed = elapsed
	if not PHASES.has(phase):
		return
	if not _prewarned and elapsed >= PREWARN_TIME and elapsed < START_TIME:
		_prewarned = true
		game._add_text("A RUPTURA ESTA INSTAVEL", game.player_pos + Vector2(0, -96), GLITCH, 1.6, 18)
	chance = chance_at(elapsed)
	if not active and chance > 0.0:
		active = true
		_alert_pending = true
		_alert_hold = 0.6
		_arauto_seen = bool(game.arauto_spawned)
	if not active:
		return
	if _alert_pending:
		_update_pending_alert(delta)
	alert_timer = maxf(0.0, alert_timer - delta)
	_update_player_effects(delta)
	_update_tracked(delta)
	_update_hazards(delta)
	for summon in _pending_summons:
		_do_summon(summon)
	_pending_summons.clear()
	match phase:
		3:
			P3.update_world(self, game, delta)
		4:
			P4.update_world(self, game, delta)


## Antes das rotinas do tipo: guarda os tamanhos para saber o que o inimigo
## corrompido criou neste quadro (disparos, nuvens, fendas).
func before_enemy(enemy: Dictionary) -> void:
	if not active or not enemy.has("chrono"):
		return
	_snap_owner = enemy
	_snap_bullets = game.enemy_bullets.size()
	_snap_p3 = game.phase3_miasma_zones.size()
	_snap_p4 = game.phase4_enemy_hazards.size()


## Depois das rotinas do tipo (antes do movimento).
func update_enemy(enemy: Dictionary, delta: float) -> void:
	if not active:
		return
	if not enemy.has("chrono_roll"):
		_roll(enemy)
	if not enemy.has("chrono"):
		return
	var owns_snapshot: bool = is_same(_snap_owner, enemy)
	var new_bullets: int = game.enemy_bullets.size() - _snap_bullets if owns_snapshot else 0
	var kind: String = String(enemy.get("type", ""))
	match int(enemy["chrono"]):
		1:
			P1.update(self, game, enemy, kind, delta, _snap_bullets, new_bullets)
		2:
			P2.update(self, game, enemy, kind, delta, _snap_bullets, new_bullets)
		3:
			P3.update(self, game, enemy, kind, delta, _snap_bullets, new_bullets, _snap_p3 if owns_snapshot else game.phase3_miasma_zones.size())
		4:
			P4.update(self, game, enemy, kind, delta, _snap_p4 if owns_snapshot else game.phase4_enemy_hazards.size())
		6:
			P6.update(self, game, enemy, kind, delta, _snap_bullets, new_bullets)
	_snap_owner = {}


## Corpo a corpo de um inimigo acertou o jogador local.
func on_contact_hit(enemy: Dictionary) -> void:
	if not active or not enemy.has("chrono"):
		return
	match int(enemy["chrono"]):
		1:
			P1.on_contact(self, game, enemy)
		3:
			P3.on_contact(self, game, enemy)
		4:
			P4.on_contact(self, game, enemy)


func on_contact_hit_peer(enemy: Dictionary, peer_id: int) -> void:
	if not active or not enemy.has("chrono") or peer_id <= 0:
		return
	var kind := String(enemy.get("type", ""))
	match int(enemy["chrono"]):
		1:
			if kind == game.ENEMY_COMMON:
				game._request_peer_status(peer_id, "chrono_slow", game._hostile_control_duration(SLOW_TIME))
		3:
			if kind == "devoto_febril":
				game._request_peer_status(peer_id, "chrono_blind", game._hostile_control_duration(BLIND_TIME))
		4:
			if kind == "cartografo_vazio":
				game._request_peer_status(peer_id, "chrono_root", game._hostile_control_duration(ROOT_TIME))


func damage_taken_multiplier(enemy: Dictionary, amount: float) -> float:
	if not active:
		return 1.0
	var mult := 1.0
	if float(enemy.get("chrono_eel_buff", 0.0)) > float(game.time_alive):
		mult *= P6.EEL_BUFF_DAMAGE_TAKEN
	if not enemy.has("chrono"):
		return mult
	if int(enemy["chrono"]) == 1:
		mult *= P1.damage_taken_multiplier(game, enemy, amount)
	return mult


## Morte interceptada (segunda vida do Rebobinador).
func intercept_death(enemy: Dictionary) -> bool:
	if not active or not enemy.has("chrono") or int(enemy["chrono"]) != 1:
		return false
	return P1.intercept_death(self, game, enemy)


func player_move_mult() -> float:
	if not active:
		return 1.0
	if root_timer > 0.0:
		return 0.0
	return SLOW_MULT if slow_timer > 0.0 else 1.0


# ------------------------------------------------------------ sorteio
func _roll(enemy: Dictionary) -> void:
	enemy["chrono_roll"] = true
	if game.rng.randf() < chance:
		corrupt(enemy)


## Aplica a mutacao sem sortear (sorteio, testes e QA). false = nao evolui.
func corrupt(enemy: Dictionary) -> bool:
	enemy["chrono_roll"] = true
	var owner := _evolution_owner(enemy)
	if owner == 0 or enemy.has("chrono"):
		return owner != 0
	enemy["chrono"] = owner
	enemy["chrono_since"] = float(game.time_alive)
	match owner:
		1:
			P1.on_corrupt(self, game, enemy)
		2:
			P2.on_corrupt(self, game, enemy)
		3:
			P3.on_corrupt(self, game, enemy)
		6:
			P6.on_corrupt(self, game, enemy)
	game._spawn_radial_particles(Vector2(enemy["pos"]), COLOR, 6)
	add_hazard({"kind": "mutate", "pos": Vector2(enemy["pos"]), "life": 0.45, "max": 0.45})
	return true


## Qual owner de fase evolui este inimigo (0 = nao sofre mutacao).
func _evolution_owner(enemy: Dictionary) -> int:
	if bool(enemy.get("chrono_exempt", false)) or bool(enemy.get("skip_rewards", false)):
		return 0
	var kind: String = String(enemy.get("type", ""))
	if kind == game.ENEMY_COMMON:
		var phase: int = int(game.current_phase)
		return phase if phase == 1 or phase == 2 else 0
	if P1.KINDS.has(kind):
		return 1
	if P2.KINDS.has(kind):
		return 2
	if P3.KINDS.has(kind):
		return 3
	if P4.KINDS.has(kind):
		return 4
	if P6.KINDS.has(kind):
		return 6
	return 0


# ------------------------------------------------------------ jogador
func can_affect_player() -> bool:
	return not bool(game.is_dead) and not bool(game._player_invulnerable())


func slow_player(seconds: float = SLOW_TIME) -> void:
	if not can_affect_player():
		return
	if slow_timer <= 0.0:
		game._add_text("LENTO", game.player_pos + Vector2(0, -70), Color(0.78, 0.7, 0.5), 0.8, 16)
	slow_timer = maxf(slow_timer, float(game._hostile_control_duration(seconds)))


func root_player(seconds: float = ROOT_TIME) -> void:
	if not can_affect_player():
		return
	if root_timer <= 0.0:
		game._add_text("PRESO AO CHAO", game.player_pos + Vector2(0, -82), Color(0.36, 1.0, 0.82), 1.0, 18)
	root_timer = maxf(root_timer, float(game._hostile_control_duration(seconds)))


func stun_player(seconds: float = STUN_TIME, label: String = "ATORDOADO") -> void:
	if not can_affect_player():
		return
	game.player_stun_timer = maxf(float(game.player_stun_timer), float(game._hostile_control_duration(seconds)))
	game._add_text(label, game.player_pos + Vector2(0, -86), Color(1.0, 0.86, 0.4), 1.0, 18)
	game._vibrate(90, 0.4)


func blind_player() -> void:
	if not can_affect_player():
		return
	blind_stacks = mini(BLIND_MAX_STACKS, blind_stacks + 1)
	blind_timer = float(game._hostile_control_duration(BLIND_TIME))
	game._add_text("INCENSO x%d" % blind_stacks, game.player_pos + Vector2(0, -78), Color(0.82, 0.94, 0.5), 0.9, 17)


func necrose_player() -> void:
	if not can_affect_player():
		return
	if necrose_timer <= 0.0:
		necrose_tick = NECROSE_TICK
		game._add_text("NECROSE TEMPORAL", game.player_pos + Vector2(0, -84), Color(0.74, 0.46, 1.0), 1.1, 18)
	necrose_timer = NECROSE_TIME


func bleed_player(seconds: float) -> void:
	if not can_affect_player():
		return
	bleed_timer = maxf(bleed_timer, seconds)
	bleed_tick = minf(bleed_tick, 0.5) if bleed_tick > 0.0 else 0.5
	game._apply_boss6_heal_cut()


func shove_player(from: Vector2, force: float) -> void:
	if not can_affect_player():
		return
	var dir: Vector2 = (Vector2(game.player_pos) - from).normalized()
	if dir.length() <= 0.01:
		dir = Vector2.LEFT
	game._shove_player(game._hostile_knockback(dir * force))


func hit_player(ratio: float, source: String) -> void:
	game._damage_player(maxi(1, int(float(game.player_hp_max) * ratio)), source)


func _update_pending_alert(delta: float) -> void:
	if bool(game.arauto_spawned) and not _arauto_seen:
		_arauto_seen = true
		_alert_hold = maxf(_alert_hold, 3.5)
	_alert_hold -= delta
	if _alert_hold > 0.0 or float(game.event_alert_timer) > 0.0:
		return
	_alert_pending = false
	alert_timer = ALERT_TIME
	game._show_event_alert("CORRUPCAO CRONOLOGICA", COLOR)
	game._add_text("O DNA DA FASE FOI REESCRITO", game.player_pos + Vector2(0, -112), COLOR, 2.2, 19)


func _update_player_effects(delta: float) -> void:
	slow_timer = maxf(0.0, slow_timer - delta)
	root_timer = maxf(0.0, root_timer - delta)
	psalm_timer = maxf(0.0, psalm_timer - delta)
	if blind_timer > 0.0:
		blind_timer = maxf(0.0, blind_timer - delta)
		if blind_timer <= 0.0:
			blind_stacks = 0
	if necrose_timer > 0.0:
		necrose_timer = maxf(0.0, necrose_timer - delta)
		necrose_tick -= delta
		if necrose_tick <= 0.0:
			necrose_tick += NECROSE_TICK
			game._apply_direct_dot_player_damage(maxi(1, int(float(game.player_hp_max) * NECROSE_RATIO)), "necrose_temporal")
	if bleed_timer > 0.0:
		bleed_timer = maxf(0.0, bleed_timer - delta)
		bleed_tick -= delta
		if bleed_tick <= 0.0:
			bleed_tick += 0.5
			game._apply_direct_dot_player_damage(maxi(1, int(float(game.player_hp_max) * 0.009)), "sanguessuga_corrompida")


## Visao restante (px) com o incenso do Devoto; 0 = sem cegueira.
func vision_radius() -> float:
	if blind_timer <= 0.0 or blind_stacks <= 0:
		return 0.0
	return maxf(120.0, 300.0 - float(blind_stacks - 1) * 55.0)


# ------------------------------------------------------------ disparos
## Marca os disparos criados agora por um inimigo corrompido.
func track_new_bullets(enemy: Dictionary, from_index: int, count: int, tag: String) -> void:
	var bullets: Array = game.enemy_bullets
	for i in range(from_index, mini(bullets.size(), from_index + count)):
		var bullet: Dictionary = bullets[i]
		bullet["chrono_tag"] = tag
		tracked.append({"b": bullet, "tag": tag, "uid": int(enemy.get("uid", 0)), "age": 0.0, "last": Vector2(bullet["pos"])})


func _update_tracked(delta: float) -> void:
	var keep: Array[Dictionary] = []
	for entry in tracked:
		var bullet: Dictionary = entry["b"]
		entry["age"] = float(entry["age"]) + delta
		var pos := Vector2(bullet.get("pos", entry["last"]))
		if float(bullet.get("life", 0.0)) > 0.0:
			P2.while_flying(self, game, entry, pos, delta)
			P6.while_flying(self, game, entry, pos, delta)
			entry["last"] = pos
			keep.append(entry)
			continue
		var radius: float = float(bullet.get("hit_radius", bullet.get("radius", 34.0))) + 6.0
		var hit: bool = pos.distance_to(game.player_pos) <= radius
		_resolve_bullet(entry, pos, hit)
	tracked = keep


func _resolve_bullet(entry: Dictionary, pos: Vector2, hit: bool) -> void:
	match String(entry["tag"]):
		"necrose":
			if hit:
				necrose_player()
		"slide":
			P2.spawn_slide_zone(self, game, pos)
		"incense":
			if hit:
				blind_player()
				add_hazard({"kind": "incense", "pos": Vector2(game.player_pos), "life": 1.4, "max": 1.4})
		"psalm":
			if hit and psalm_timer <= 0.0:
				psalm_timer = STUN_TIME
				stun_player(STUN_TIME, "ESCUTE O SALMO")


# ------------------------------------------------------------ perigos
func add_hazard(hazard: Dictionary) -> Dictionary:
	if hazards.size() >= 96:
		hazards.pop_front()
	hazard["age"] = 0.0
	hazards.append(hazard)
	return hazard


func _update_hazards(delta: float) -> void:
	var keep: Array[Dictionary] = []
	for hazard in hazards:
		hazard["age"] = float(hazard["age"]) + delta
		hazard["life"] = float(hazard["life"]) - delta
		match String(hazard["kind"]):
			"slide_zone":
				P2.update_slide_zone(self, game, hazard)
			"fire_patch":
				P2.update_fire_patch(self, game, hazard, delta)
			"laser":
				P1.update_laser(self, game, hazard)
			"heal_bolt", "eel_bolt":
				if not _update_bolt(hazard, delta):
					continue
			"whip":
				P3.update_whip(self, game, hazard)
			"relic_wave":
				P3.update_relic_wave(self, game, hazard)
			"echo3":
				P4.update_echo(self, game, hazard)
			"kami_blast", "land_blast":
				P2.update_blast(self, game, hazard)
		if float(hazard["life"]) > 0.0:
			keep.append(hazard)
	hazards = keep


## Projetil de suporte (cura do Curater, bencao da Enguia) indo ate um aliado.
func _update_bolt(hazard: Dictionary, delta: float) -> bool:
	var target: Dictionary = enemy_by_uid(int(hazard["target"]))
	if target.is_empty():
		return false
	var pos := Vector2(hazard["pos"])
	var to := Vector2(target["pos"])
	var step: float = float(hazard.get("speed", 520.0)) * delta
	if pos.distance_to(to) <= step + 10.0:
		hazard["life"] = 0.0
		if String(hazard["kind"]) == "heal_bolt":
			P1.apply_heal(game, target, float(hazard.get("amount", 0.12)))
		else:
			P6.apply_eel_buff(game, target)
		return true
	var dir := (to - pos).normalized()
	var bend: float = sin(float(hazard["age"]) * 9.0 + float(hazard.get("seed", 0.0))) * 0.5
	hazard["pos"] = pos + dir.rotated(bend) * step
	hazard["trail"] = pos
	return true


func enemy_by_uid(uid: int) -> Dictionary:
	for enemy in game.enemies:
		if int(enemy.get("uid", -1)) == uid and float(enemy.get("hp", 0.0)) > 0.0:
			return enemy
	return {}


## Aliado vivo mais proximo (ignora o proprio inimigo e as exclusoes).
func nearest_ally(origin: Vector2, self_uid: int, min_dist: float, max_dist: float, skip_kind: String = "") -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	for enemy in game.enemies:
		if int(enemy.get("uid", -1)) == self_uid or float(enemy.get("hp", 0.0)) <= 0.0:
			continue
		if skip_kind != "" and String(enemy.get("type", "")) == skip_kind:
			continue
		var d: float = origin.distance_to(Vector2(enemy["pos"]))
		if d < min_dist or d > max_dist or d >= best_d:
			continue
		best = enemy
		best_d = d
	return best


func queue_summon(pos: Vector2, kind: String, count: int) -> void:
	_pending_summons.append({"pos": pos, "kind": kind, "count": count})


func _do_summon(summon: Dictionary) -> void:
	var center := Vector2(summon["pos"])
	var count: int = int(summon["count"])
	for i in range(count):
		var before: int = game.enemies.size()
		var offset := Vector2.from_angle(TAU * float(i) / float(count) + 0.4) * 70.0
		game._spawn_enemy(String(summon["kind"]), (center + offset).clamp(Vector2(40, 40), game.WORLD_SIZE - Vector2(40, 40)))
		if game.enemies.size() > before:
			var spawned: Dictionary = game.enemies.back()
			spawned["chrono_roll"] = true
			spawned["chrono_exempt"] = true
			spawned["chrono_summoned"] = true
		game._spawn_radial_particles(center + offset, COLOR, 5)
