extends RefCounted

## Tempestade do Anel de Tesla (ultimate da Eletrica) — 2026-12-03.
##
## Com o anel ligado, a Eletrica vira um campo estatico: raios caem em pontos
## aleatorios em volta dela (com aviso no chao). Raio que acerta inimigo causa
## dano e atordoa. Raio que acerta a PROPRIA Eletrica tira um pouco de vida, mas
## cresce o anel de forma consideravel, sem teto (acumulos infinitos). Quanto
## maior o anel, mais dano o raio da nela e mais forte a sobrecarga (dreno).
##
## Estado guardado no proprio dicionario do anel (`storm_stacks`, `storm_bolts`,
## `storm_cd`): some junto quando o anel acaba.
## MULTIPLAYER (validacao adiada): roda onde o anel roda (dono do anel). Os
## raios e os acumulos ainda nao vao no snapshot visual remoto da Eletrica.

const BASE_RADIUS := 210.0
const RADIUS_WOBBLE := 10.0
## Cada raio recebido soma +30% do raio base.
const STACK_RADIUS := 0.30
const BOLT_INTERVAL := 0.55
const BOLT_WARNING := 0.9
const BOLT_FLASH := 0.25
const BOLT_RADIUS := 64.0
const BOLT_SPREAD := 620.0
## Chance de o raio cair perto dela (da para escolher pegar ou fugir).
const BOLT_NEAR_CHANCE := 0.35
const BOLT_NEAR_SPREAD := 130.0
const BOLT_ENEMY_DAMAGE := 1.4
const BOLT_ENEMY_STUN := 0.3
## Dano na Eletrica: 4% da vida maxima x (raio atual / raio base).
const BOLT_SELF_HP_RATE := 0.04
const MAX_BOLTS := 6


static func stacks(secondary: Dictionary) -> int:
	return int(secondary.get("storm_stacks", 0))


static func size_ratio(secondary: Dictionary) -> float:
	return 1.0 + STACK_RADIUS * float(stacks(secondary))


static func ring_radius(game: Node, active_time: float, secondary: Dictionary = {}) -> float:
	var sec: Dictionary = secondary if not secondary.is_empty() else game._active_eletrica_secondary()
	var ratio: float = size_ratio(sec)
	return BASE_RADIUS * ratio + sin((float(game.time_alive) + active_time * 0.12) * 5.4) * RADIUS_WOBBLE * ratio


## Multiplica o dreno da sobrecarga pelo tamanho do anel.
static func overload_mult(secondary: Dictionary) -> float:
	return size_ratio(secondary)


static func self_bolt_damage(game: Node, secondary: Dictionary) -> int:
	return maxi(1, int(round(float(game.player_hp_max) * BOLT_SELF_HP_RATE * size_ratio(secondary))))


static func update(game: Node, secondary: Dictionary, delta: float) -> void:
	var bolts: Array = secondary.get("storm_bolts", [])
	secondary["storm_bolts"] = bolts
	var cd: float = float(secondary.get("storm_cd", 0.35)) - delta
	if cd <= 0.0 and bolts.size() < MAX_BOLTS:
		cd = BOLT_INTERVAL
		bolts.append({"pos": _pick_spot(game), "t": 0.0, "hit_self": false, "struck": false})
	secondary["storm_cd"] = cd
	var i := 0
	while i < bolts.size():
		var b: Dictionary = bolts[i]
		var before: float = float(b["t"])
		b["t"] = before + delta
		if before < BOLT_WARNING and float(b["t"]) >= BOLT_WARNING:
			_strike(game, secondary, b)
			if float(game.player_hp) <= 0.0:
				return
		if float(b["t"]) >= BOLT_WARNING + BOLT_FLASH:
			bolts.remove_at(i)
			continue
		i += 1


static func _pick_spot(game: Node) -> Vector2:
	var center: Vector2 = Vector2(game.player_pos)
	var spread: float = BOLT_NEAR_SPREAD if game.rng.randf() < BOLT_NEAR_CHANCE else BOLT_SPREAD
	var offset: Vector2 = Vector2.from_angle(game.rng.randf_range(0.0, TAU)) * sqrt(game.rng.randf()) * spread
	return game._clamp_player_world(center + offset)


static func _strike(game: Node, secondary: Dictionary, b: Dictionary) -> void:
	var pos: Vector2 = Vector2(b["pos"])
	b["struck"] = true
	var dmg: float = float(game.player_damage) * BOLT_ENEMY_DAMAGE
	for enemy in game.enemies:
		if float(enemy.get("hp", 0.0)) <= 0.0:
			continue
		if Vector2(enemy["pos"]).distance_to(pos) <= BOLT_RADIUS + game._enemy_radius(enemy) * 0.5:
			enemy["stun"] = maxf(float(enemy.get("stun", 0.0)), BOLT_ENEMY_STUN)
			game._damage_enemy(enemy, dmg, "eletrica", false, true, pos, "skill_e")
	if bool(game.boss_active) and float(game.boss_hp) > 0.0 and Vector2(game.boss_pos).distance_to(pos) <= BOLT_RADIUS + 68.0:
		game._damage_boss(dmg, "eletrica", true, true, "skill_e", pos)
	if game._arauto_active() and Vector2(game.arauto["pos"]).distance_to(pos) <= BOLT_RADIUS + 68.0:
		game._damage_arauto(dmg, "eletrica", false, true, "skill_e", pos)
	if Vector2(game.player_pos).distance_to(pos) <= BOLT_RADIUS and game._local_player_damageable_by_contact():
		b["hit_self"] = true
		var self_dmg: int = self_bolt_damage(game, secondary)
		secondary["storm_stacks"] = stacks(secondary) + 1
		game._damage_player(self_dmg, "eletrica_storm_bolt")
		game._add_text("ANEL +%d" % stacks(secondary), Vector2(game.player_pos) + Vector2(-40, -120), Color(0.55, 1.0, 1.0), 0.9, 22)
		game._vibrate(60, 0.2)
	game.screen_shake_timer = maxf(float(game.screen_shake_timer), 0.12)
	game.screen_shake_strength = maxf(float(game.screen_shake_strength), 5.0)
	game._spawn_radial_particles(pos, Color(0.5, 0.95, 1.0), 6 if game._memory_saver_active() else 12)
	game._play_sfx("boss_impact", 0.015, 0.3, 1.45)
