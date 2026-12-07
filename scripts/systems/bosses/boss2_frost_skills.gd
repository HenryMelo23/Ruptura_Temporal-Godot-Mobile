class_name RTBoss2FrostSkills
extends RefCounted

## Controle e habilidades extras do Sentinela Pinguim (Boss 2, Imperio Artico).
##
## Congelar fica so nos golpes mais marcados e telegrafados: o Sopro Congelante,
## o Congelamento Subito e a ultimate (Nevasca do Sentinela). Os outros golpes
## so empilham GEADA, a mesma carga do Sineiro Boreal (`player_frost_stacks`):
## -10% de velocidade por carga, ate 4 cargas, e uma carga cai a cada 3,2 s sem
## acerto. A geada do chefe nunca vira congelamento; ela respeita as mesmas
## defesas do congelar (invulnerabilidade, giro/salto do Henry, imunidade de
## controle pos-congelamento e a Inercia Cronal, que encurta a duracao).
##
## Duas habilidades novas so causam dano (sem congelar, sem geada, sem empurrao):
## - Estalactites do Palacio: grade 5x5 em xadrez, as casas claras caem antes
##   das escuras. Pisar na casa que ja caiu (ou na quina) e o desvio.
## - Toboga Imperial: soldados pinguins descem de barriga em faixas paralelas;
##   os vaos entre as faixas sao seguros.
## Autoridade do mundo decide tudo; o estado vai em `boss_attacks`, que ja segue
## inteiro no snapshot visual do chefe.

## Geada aplicada por fonte de dano (so dano, nunca congela).
const CHILL_STACKS := {
	"boss2_spin_spit": 1,
	"boss2_glacial_stomp": 2,
	"boss2_ice_prison": 2,
	"boss2_blizzard_wave": 1,
	"boss2_hunt_mark": 1,
	"boss2_frost_chip": 1,
	"boss2_shield_pillar": 1,
}
## Fontes que continuam congelando (para o smoke e para o catalogo).
const FREEZE_SOURCES := ["frost_shard", "boss2_flash_freeze", "boss2_ice_pillar"]
const DAMAGE_ONLY_SOURCES := ["boss2_icicle", "boss2_toboggan"]
const FROST_CHIP_BULLET := "boss2_frost_chip"

const ICICLE_KIND := "icicle_curtain"
const TOBOGGAN_KIND := "penguin_toboggan"
const STATE_ICICLES := "boss2_icicle_curtain"
const STATE_TOBOGGAN := "boss2_penguin_toboggan"

## Estalactites: casas de 96 px, raio 44 (as quinas ficam livres).
const ICICLE_GRID := 5
const ICICLE_CELL := 96.0
const ICICLE_RADIUS := 44.0
const ICICLE_WARN := 1.15
const ICICLE_WAVE_GAP := 0.8
const ICICLE_LINGER := 0.55

## Toboga: faixas de 64 px a cada 136 px (vao seguro de 72 px).
const TOBOGGAN_HALF_WIDTH := 32.0
## Corpo: do bico (ponta) para tras. A capsula vai de `NOSE` a `BODY` atras do
## bico, com raio = meia faixa, entao o dano nunca chega antes do bico.
const TOBOGGAN_BODY := 44.0
const TOBOGGAN_NOSE := 20.0
const TOBOGGAN_SPACING := 136.0
const TOBOGGAN_WARN := 1.25
const TOBOGGAN_STAGGER := 0.16
const TOBOGGAN_SPEED := 900.0
const TOBOGGAN_SECOND_VOLLEY_GAP := 1.15
const TOBOGGAN_EDGE_MARGIN := 80.0

const SKILL_COOLDOWN := 9.0

var game: Node
var cooldowns := {ICICLE_KIND: 0.0, TOBOGGAN_KIND: 0.0}


func bind_game(p_game: Node) -> void:
	game = p_game


func reset() -> void:
	cooldowns = {ICICLE_KIND: 0.0, TOBOGGAN_KIND: 0.0}


func tick(delta: float) -> void:
	for key in cooldowns.keys():
		cooldowns[key] = maxf(0.0, float(cooldowns[key]) - delta)


# --- Geada (slow acumulativo) ---------------------------------------------

static func chill_stacks_for(source: String) -> int:
	return int(CHILL_STACKS.get(source, 0))


static func chills(source: String) -> bool:
	return CHILL_STACKS.has(source)


static func bullet_skips_projectile_freeze(bullet_type: String) -> bool:
	return bullet_type == FROST_CHIP_BULLET


## Controle da fase 2 ao levar dano (chamado de `_damage_player`): congelar,
## geada do chefe ou geada do Sineiro (que congela ao encher).
func on_phase2_hit(source: String) -> void:
	if source == "boss2_flash_freeze":
		game._freeze_player(game.BOSS2_FLASH_FREEZE_STUN)
	elif source in FREEZE_SOURCES:
		game._freeze_player(game.PHASE2_FREEZE_VISUAL_MIN_TIME)
	elif chills(source):
		apply_chill(source)
	elif source == "sineiro_shard" or source == "sineiro_boreal":
		# Os estilhacos do Sineiro nao congelam de imediato: eles empilham geada.
		game._add_frost_stack(1, source)


## Empilha geada sem nunca congelar. Retorna se a carga entrou.
func apply_chill(source: String) -> bool:
	var amount := chill_stacks_for(source)
	if amount <= 0 or game.is_dead:
		return false
	if game.henry_incendiary_ability_controller.is_spin_invulnerable() or game.henry_colossus_ability_controller.is_leap_invulnerable():
		return false
	if game._player_invulnerable():
		return false
	if float(game.player_control_immunity_timer) > 0.0:
		return false
	var cap: int = int(game.FROST_MAX_STACKS)
	var was: int = int(game.player_frost_stacks)
	game.player_frost_stacks = mini(cap, was + amount)
	game.player_frost_timer = game._hostile_control_duration(float(game.FROST_DECAY_TIME))
	var label := "GEADA MAX" if was >= cap else "GEADA %d/%d" % [game.player_frost_stacks, cap]
	game._add_text(label, game.player_pos + Vector2(0, -58), Color(0.56, 0.9, 1.0), 0.7, 16)
	game._spawn_radial_particles(game.player_pos, Color(0.68, 0.94, 1.0), 4)
	return true


## Estilhaco menor do Escudo de Cristal: igual ao frost_shard, mas so gela.
func spawn_frost_chip(pos: Vector2, dir: Vector2, damage: float, speed: float = 5.8) -> void:
	game.enemy_bullets.append({
		"pos": pos,
		"dir": dir.normalized(),
		"life": 3.6,
		"damage": damage,
		"phase": game.rng.randf_range(0.0, TAU),
		"type": FROST_CHIP_BULLET,
		"trail_cd": 0.0,
		"speed_mult": speed / 5.8
	})


# --- Rodizio -----------------------------------------------------------------

func rotation_options(hp_pct: float) -> Array:
	var options: Array = []
	var icicle_weight := 11.0
	var toboggan_weight := 10.0
	if hp_pct <= 0.4:
		icicle_weight = 12.0
		toboggan_weight = 14.0
	elif hp_pct <= 0.6:
		icicle_weight = 12.0
		toboggan_weight = 12.0
	if float(cooldowns.get(ICICLE_KIND, 0.0)) <= 0.0:
		options.append([ICICLE_KIND, icicle_weight])
	if float(cooldowns.get(TOBOGGAN_KIND, 0.0)) <= 0.0:
		options.append([TOBOGGAN_KIND, toboggan_weight])
	return options


static func is_skill(action: String) -> bool:
	return action == ICICLE_KIND or action == TOBOGGAN_KIND


static func is_skill_state(state: String) -> bool:
	return state == STATE_ICICLES or state == STATE_TOBOGGAN


func start(action: String) -> void:
	cooldowns[action] = SKILL_COOLDOWN
	if action == ICICLE_KIND:
		_start_icicle_curtain()
	else:
		_start_toboggan()


# --- Estalactites do Palacio ------------------------------------------------

func _start_icicle_curtain() -> void:
	game.boss2_state = STATE_ICICLES
	var span := ICICLE_CELL * float(ICICLE_GRID)
	var margin := Vector2(span * 0.5 + 20.0, span * 0.5 + 20.0)
	var center: Vector2 = game.experimental_phase_controller.clamp_to_boss_encounter(game.player_pos, margin)
	var first_wave: int = game.rng.randi_range(0, 1)
	var icicles: Array = []
	var half := float(ICICLE_GRID - 1) * 0.5
	for row in range(ICICLE_GRID):
		for col in range(ICICLE_GRID):
			var pos := center + Vector2((float(col) - half) * ICICLE_CELL, (float(row) - half) * ICICLE_CELL)
			icicles.append({
				"pos": pos,
				"wave": 0 if (row + col) % 2 == first_wave else 1,
				"phase": game.rng.randf_range(0.0, TAU),
			})
	game.boss2_facing_dir = 1.0 if center.x >= game.boss_pos.x else -1.0
	game._add_boss_attack({
		"kind": ICICLE_KIND,
		"center": center,
		"icicles": icicles,
		"radius": ICICLE_RADIUS,
		"cell": ICICLE_CELL,
		"wave_gap": ICICLE_WAVE_GAP,
		"age": 0.0,
		"warn": ICICLE_WARN,
		"duration": ICICLE_WARN + ICICLE_WAVE_GAP + ICICLE_LINGER,
		"hit": {},
		"dropped": {},
	})
	game.boss2_action_timer = ICICLE_WARN + ICICLE_WAVE_GAP + 0.35
	game._add_text("ESTALACTITES DO PALACIO", center + Vector2(0, -span * 0.5 - 30.0), Color(0.72, 0.96, 1.0), 1.1, 22)
	game._play_sfx("boss_impact", 0.03, 0.3, 1.35)


static func icicle_hit_time(attack: Dictionary, icicle: Dictionary) -> float:
	return float(attack.get("warn", ICICLE_WARN)) + float(icicle.get("wave", 0)) * float(attack.get("wave_gap", ICICLE_WAVE_GAP))


func _update_icicle_curtain(attack: Dictionary) -> void:
	var age := float(attack.get("age", 0.0))
	var radius := float(attack.get("radius", ICICLE_RADIUS))
	var icicles: Array = attack.get("icicles", [])
	var damage := int(game.player_hp_max * 0.05 + 50 + game.enemy_far_damage * 0.5)
	var remote_damage := int(game.net_player_hp_max * 0.05 + 50 + game.enemy_far_damage * 0.5)
	var landed_now := false
	for i in range(icicles.size()):
		var icicle: Dictionary = icicles[i]
		var key := str(i)
		if age < icicle_hit_time(attack, icicle) or attack["dropped"].has(key):
			continue
		attack["dropped"][key] = true
		landed_now = true
		var pos := Vector2(icicle.get("pos", game.player_pos))
		game._spawn_boss2_ice_burst(pos, 3, 0.45)
		if game._local_player_targetable() and game.player_pos.distance_to(pos) <= radius and not attack["hit"].has(key):
			attack["hit"][key] = true
			game._damage_player(maxi(1, damage), "boss2_icicle")
		game._damage_remote_player_in_radius(pos, radius, maxi(1, remote_damage), "boss2_icicle", attack["hit"], key + "_remote")
	if landed_now:
		game.screen_shake_timer = maxf(game.screen_shake_timer, 0.14)
		game.screen_shake_strength = maxf(game.screen_shake_strength, 6.5)
		game._play_sfx("boss_impact", 0.03, 0.34, 1.6)


# --- Toboga Imperial -----------------------------------------------------------

func _start_toboggan() -> void:
	game.boss2_state = STATE_TOBOGGAN
	var pct: float = game.boss_hp / maxf(1.0, game.boss_hp_max)
	var lane_count := 5
	if pct <= 0.6:
		lane_count = 6
	var horizontal: bool = game.rng.randf() < 0.5
	var sliders: Array = []
	var warn := TOBOGGAN_WARN
	sliders.append_array(_build_volley(horizontal, lane_count, 0.0))
	var last_launch := float(lane_count - 1) * TOBOGGAN_STAGGER
	if pct <= 0.4:
		# Segunda leva cruzada: os vaos das duas formam as casas seguras.
		var second := _build_volley(not horizontal, 4, last_launch + TOBOGGAN_SECOND_VOLLEY_GAP)
		sliders.append_array(second)
		last_launch += TOBOGGAN_SECOND_VOLLEY_GAP + 3.0 * TOBOGGAN_STAGGER
	var longest := 0.0
	for slider in sliders:
		longest = maxf(longest, float(slider["length"]) / TOBOGGAN_SPEED)
	game.boss2_facing_dir = 1.0 if game.player_pos.x >= game.boss_pos.x else -1.0
	game._add_boss_attack({
		"kind": TOBOGGAN_KIND,
		"sliders": sliders,
		"half_width": TOBOGGAN_HALF_WIDTH,
		"speed": TOBOGGAN_SPEED,
		"age": 0.0,
		"warn": warn,
		"duration": warn + last_launch + longest + 0.3,
		"hit": {},
	})
	game.boss2_action_timer = warn + last_launch + 0.45
	game._add_text("TOBOGA IMPERIAL", game.boss_pos + Vector2(0, -118), Color(0.72, 0.96, 1.0), 1.1, 22)
	game._play_sfx("boss_impact", 0.025, 0.3, 1.5)


func _build_volley(horizontal: bool, lane_count: int, launch_offset: float) -> Array:
	var encounter: Rect2 = game.experimental_phase_controller.boss_encounter_rect()
	var axis := Vector2.RIGHT if horizontal else Vector2.DOWN
	# Os pinguins descem do lado em que o chefe esta, passando pela Geovana.
	var boss_side: float = (game.boss_pos - game.player_pos).dot(axis)
	var dir := -axis if boss_side > 0.0 else axis
	var across := Vector2.DOWN if horizontal else Vector2.RIGHT
	var player_across: float = game.player_pos.dot(across)
	var lo: float = (encounter.position.dot(across)) + TOBOGGAN_HALF_WIDTH + 30.0
	var hi: float = (encounter.end.dot(across)) - TOBOGGAN_HALF_WIDTH - 30.0
	var first: float = player_across - float(lane_count - 1) * 0.5 * TOBOGGAN_SPACING + game.rng.randf_range(-40.0, 40.0)
	var start_along: float = (encounter.position.dot(axis) - TOBOGGAN_EDGE_MARGIN) if dir == axis else (encounter.end.dot(axis) + TOBOGGAN_EDGE_MARGIN)
	var length: float = encounter.size.dot(axis) + TOBOGGAN_EDGE_MARGIN * 2.0
	var order: Array = range(lane_count)
	order.shuffle()
	var sliders: Array = []
	for i in range(lane_count):
		var lane_across := clampf(first + float(i) * TOBOGGAN_SPACING, lo, hi)
		sliders.append({
			"a": axis * start_along + across * lane_across,
			"dir": dir,
			"length": length,
			"launch": launch_offset + float(order[i]) * TOBOGGAN_STAGGER,
			"phase": game.rng.randf_range(0.0, TAU),
		})
	return sliders


static func slider_launch_age(attack: Dictionary, slider: Dictionary) -> float:
	return float(attack.get("warn", TOBOGGAN_WARN)) + float(slider.get("launch", 0.0))


## Ponta da barriga do pinguim na idade dada (Vector2.INF antes de sair).
static func slider_head(attack: Dictionary, slider: Dictionary, age: float) -> Vector2:
	var travel := (age - slider_launch_age(attack, slider)) * float(attack.get("speed", TOBOGGAN_SPEED))
	if travel < 0.0 or travel > float(slider.get("length", 0.0)) + TOBOGGAN_BODY:
		return Vector2.INF
	return Vector2(slider["a"]) + Vector2(slider["dir"]) * travel


func _update_toboggan(attack: Dictionary, delta: float) -> void:
	var age := float(attack.get("age", 0.0))
	var half := float(attack.get("half_width", TOBOGGAN_HALF_WIDTH))
	var sliders: Array = attack.get("sliders", [])
	var damage := int(game.player_hp_max * 0.055 + 54 + game.enemy_far_damage * 0.5)
	var remote_damage := int(game.net_player_hp_max * 0.055 + 54 + game.enemy_far_damage * 0.5)
	for i in range(sliders.size()):
		var slider: Dictionary = sliders[i]
		var head := slider_head(attack, slider, age)
		if not head.is_finite():
			continue
		var prev := slider_head(attack, slider, maxf(slider_launch_age(attack, slider), age - delta))
		if not prev.is_finite():
			prev = head
		var dir := Vector2(slider["dir"])
		# Capsula varrida: do rabo no quadro anterior ate o peito atual.
		var tail := prev - dir * TOBOGGAN_BODY
		head -= dir * TOBOGGAN_NOSE
		var key := str(i)
		if game._local_player_targetable() and not attack["hit"].has(key) and game._distance_to_segment(game.player_pos, tail, head) <= half:
			attack["hit"][key] = true
			game._damage_player(maxi(1, damage), "boss2_toboggan")
			game._spawn_boss2_ice_burst(game.player_pos, 4, 0.4)
		game._damage_remote_player_on_segment(tail, head, half, maxi(1, remote_damage), "boss2_toboggan", attack["hit"], key + "_remote")


# --- Hooks do runtime -------------------------------------------------------

## Retorna true se a habilidade e deste owner.
func update_attack(attack: Dictionary, delta: float) -> bool:
	match String(attack.get("kind", "")):
		ICICLE_KIND:
			_update_icicle_curtain(attack)
			return true
		TOBOGGAN_KIND:
			if float(attack.get("age", 0.0)) >= float(attack.get("warn", TOBOGGAN_WARN)):
				_update_toboggan(attack, delta)
			return true
	return false
