extends RefCounted

## Pinca Enterrada do Caranguejo (Boss 1) — 2026-12-03, substitui a Areia
## Movedica (3 pocos escuros que nasciam ja causando dano, sem aviso).
##
## O caranguejo crava as garras na areia (pose "sand" que ja existia). Um
## montinho de areia com anel de aviso nasce perto da Geovana e a segue mais
## devagar que ela; depois TRAVA, o anel fica vermelho e uma pinca gigante sai
## do chao e fecha. Um golpe por pinca, sem dano continuo. As pincas vem uma
## por vez: a proxima so comeca a seguir quando a anterior trava.
## Esquiva: continuar andando depois que o anel trava (ou dash).
##
## So a autoridade do mundo roda o estado (EarlyBossController). A apresentacao
## (RTBoss1BuriedPincerPresentation) le `claws`.
## MULTIPLAYER (validacao adiada): mira o alvo do boss (_boss_target_entry) e o
## dano remoto usa _damage_remote_player_in_radius, mas `claws` ainda nao vai
## no snapshot para as replicas.

const KIND := "buried_pincer"
const SPAWN_OFFSET := 230.0
const EMERGE := 0.3
const FOLLOW := 1.4
const LOCK := 0.6
const SNAP := 0.45
const FOLLOW_SPEED_RATIO := 0.72
const FOLLOW_SPEED_MAX := 260.0
const RADIUS := 74.0
const DAMAGE_RATE := 0.10
const DAMAGE_FLAT := 55.0
const CAST_TIME := 0.86
const MAX_CLAWS := 4

var game: Node = null
## Cada pinca: pos, target_peer, t (idade), state (emerge/follow/lock/snap),
## started (comecou a seguir), hit.
var claws: Array = []
var queued := 0
var cast_age := -1.0


func configure(root: Node) -> void:
	game = root


func reset() -> void:
	claws.clear()
	queued = 0
	cast_age = -1.0


func active() -> bool:
	return not claws.is_empty() or queued > 0


## Pose de garras na areia do caranguejo logo depois de lancar.
func casting() -> bool:
	return cast_age >= 0.0 and cast_age < CAST_TIME


func start(count: int) -> void:
	if game == null:
		return
	queued = clampi(queued + count, 0, MAX_CLAWS)
	cast_age = 0.0
	_spawn_next()
	game._add_text("PINÇA ENTERRADA", Vector2(game.boss_pos) + Vector2(-110, -150), Color(1.0, 0.78, 0.42), 1.2, 24)
	game._play_sfx("boss_impact", 0.02, 0.36, 0.7)


func update(delta: float) -> void:
	if game == null:
		return
	if int(game.current_phase) != 1 or not bool(game.boss_active) or bool(game.boss_dead):
		if active():
			reset()
		return
	if cast_age >= 0.0:
		cast_age += delta
		if cast_age >= CAST_TIME:
			cast_age = -1.0
	var i := 0
	while i < claws.size():
		var c: Dictionary = claws[i]
		var before_state: String = String(c["state"])
		_step(c, delta)
		if before_state == "follow" and String(c["state"]) == "lock":
			_spawn_next()
		if String(c["state"]) == "done":
			claws.remove_at(i)
			continue
		i += 1


func _spawn_next() -> void:
	if queued <= 0:
		return
	queued -= 1
	var target: Dictionary = game._boss_target_entry(false)
	var peer: int = int(target.get("peer_id", 0))
	var tpos: Vector2 = Vector2(target.get("pos", game.player_pos))
	var away: Vector2 = (tpos - Vector2(game.boss_pos))
	away = away.normalized() if away.length() > 1.0 else Vector2.RIGHT
	# Nasce entre o caranguejo e o alvo, de lado: da tempo de ver chegando.
	var side: float = 1.0 if game.rng.randf() < 0.5 else -1.0
	var dir: Vector2 = (-away).rotated(side * game.rng.randf_range(0.5, 1.1))
	var pos: Vector2 = game._clamp_player_world(tpos + dir * SPAWN_OFFSET)
	claws.append({"pos": pos, "target_peer": peer, "local": bool(target.get("local", true)), "t": 0.0, "state": "emerge", "hit": false})


func _target_pos(c: Dictionary) -> Vector2:
	if bool(c.get("local", true)):
		return Vector2(game.player_pos)
	var state: Dictionary = game.net_players_by_peer.get(int(c.get("target_peer", 0)), {})
	return Vector2(state.get("pos", game.player_pos))


func follow_speed() -> float:
	return minf(FOLLOW_SPEED_MAX, float(game.player_speed) * FOLLOW_SPEED_RATIO)


func _step(c: Dictionary, delta: float) -> void:
	c["t"] = float(c["t"]) + delta
	var t: float = float(c["t"])
	match String(c["state"]):
		"emerge":
			if t >= EMERGE:
				c["state"] = "follow"
				c["t"] = 0.0
		"follow":
			var to: Vector2 = _target_pos(c) - Vector2(c["pos"])
			var step: float = follow_speed() * delta
			c["pos"] = Vector2(c["pos"]) + (to if to.length() <= step else to.normalized() * step)
			if t >= FOLLOW:
				c["state"] = "lock"
				c["t"] = 0.0
				game._play_sfx("boss_impact", 0.015, 0.3, 1.25)
		"lock":
			if t >= LOCK:
				c["state"] = "snap"
				c["t"] = 0.0
				_resolve(c)
		"snap":
			if t >= SNAP:
				c["state"] = "done"


func _resolve(c: Dictionary) -> void:
	var pos: Vector2 = Vector2(c["pos"])
	if Vector2(game.player_pos).distance_to(pos) <= RADIUS and game._local_player_damageable_by_contact():
		c["hit"] = true
		game._damage_player(int(float(game.player_hp_max) * DAMAGE_RATE + DAMAGE_FLAT), "boss1_buried_pincer")
	if bool(game.is_multiplayer):
		game._damage_remote_player_in_radius(pos, RADIUS, int(float(game.net_player_hp_max) * DAMAGE_RATE + DAMAGE_FLAT), "boss1_buried_pincer", c, "pincer_remote")
	game.screen_shake_timer = maxf(float(game.screen_shake_timer), 0.16)
	game.screen_shake_strength = maxf(float(game.screen_shake_strength), 8.0)
	game._spawn_radial_particles(pos, Color(0.86, 0.68, 0.4), 6 if game._memory_saver_active() else 14)
	game._play_sfx("boss_impact", 0.02, 0.5, 0.9)
