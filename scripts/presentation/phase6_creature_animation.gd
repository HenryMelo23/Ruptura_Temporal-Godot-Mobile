extends RefCounted
## Quadros novos da Pustula Ossea e da Enguia do Miasma (fase 6). Pedidos de
## arte ao Codex: `.agents/codex_requests/phase6_pustule_frames.md` e `phase6_eel_frames.md`.
##
## Toda a arte nova olha para a DIREITA; o jogo espelha quando a criatura
## anda ou mira para a esquerda. Enquanto os quadros nao chegam (arquivo
## ausente), as funcoes de textura devolvem null e o perfil usa o sprite antigo.
##
## Pustula: `walk` em loop no ritmo de um coracao (8 quadros = 0,8 s por batida)
## e `attack` = 2 quadros de contracao antes do lancamento do cordao + 4 de
## lancamento/recuo (guiados por pustule_spit_cd e pustule_spit_flash).
## Enguia: `idle` ondulando em loop, `spit` = 2 de preparo + 4 de disparo/recuo
## (shoot_cd e eel_attack_flash) e `dive` = mergulho no inicio da realocacao;
## a emersao e o mesmo `dive` tocado ao contrario (eel_emerged_at).

const PUSTULE_WALK := "enemy_phase_6_pustula_walk"
const PUSTULE_ATTACK := "enemy_phase_6_pustula_attack"
const EEL_IDLE := "enemy_phase_6_enguia_idle"
const EEL_SPIT := "enemy_phase_6_enguia_spit"
const EEL_DIVE := "enemy_phase_6_enguia_dive"

## Quadros de preparo no inicio das animacoes de ataque.
const WINDUP_FRAMES := 2
## Batida do coracao: 8 quadros a 10 fps = 75 bpm.
const PUSTULE_WALK_FPS := 10.0
## Igual a pustule_spit_flash do core (0,42 s no lancamento).
const PUSTULE_RELEASE_TIME := 0.42
const PUSTULE_WINDUP_TIME := 0.2
const EEL_IDLE_FPS := 8.0
## Igual a MIASMA_EEL_ATTACK_FLASH_TIME.
const EEL_RELEASE_TIME := 0.8
const EEL_WINDUP_TIME := 0.22
const EEL_DIVE_TIME := 0.4
const FACE_DEADZONE := 0.05


## Quadros validos de uma chave; vazio se faltar qualquer arquivo.
static func frames(game: Node, key: String) -> Array:
	var list: Variant = game.textures.get(key, [])
	if not list is Array or (list as Array).is_empty():
		return []
	for frame in list:
		if not frame is Texture2D:
			return []
	return list


static func has_frames(game: Node, key: String) -> bool:
	return not frames(game, key).is_empty()


## Arte nova olha para a direita: espelha quando o alvo/movimento esta a esquerda.
static func faces_left(enemy: Dictionary) -> bool:
	return Vector2(enemy.get("facing_dir", Vector2.RIGHT)).x < -FACE_DEADZONE


## Indice dentro de uma animacao de ataque dividida em preparo + disparo.
## windup_left: segundos ate o disparo (0 = sem preparo); release_left: tempo
## restante do flash depois do disparo. Devolve -1 se nao esta atacando.
static func attack_index(count: int, windup_left: float, windup_time: float, release_left: float, release_time: float) -> int:
	if count <= 0:
		return -1
	var windup: int = mini(WINDUP_FRAMES, count - 1)
	if release_left > 0.0:
		var p: float = clampf(1.0 - release_left / maxf(0.01, release_time), 0.0, 0.999)
		return windup + int(p * float(count - windup))
	if windup > 0 and windup_left > 0.0 and windup_left <= windup_time:
		var q: float = clampf(1.0 - windup_left / maxf(0.01, windup_time), 0.0, 0.999)
		return int(q * float(windup))
	return -1


static func _loop_index(game: Node, enemy: Dictionary, fps: float, count: int) -> int:
	# Deslocamento fixo por inimigo (uid) para as batidas nao ficarem em
	# unissono. Nao usar enemy["phase"]: ele cresce a cada quadro e aceleraria
	# o loop (2x a 7x o fps pedido).
	var t: float = float(game.time_alive) + float(posmod(int(enemy.get("uid", 0)) * 37, 100)) * 0.01
	return int(floor(t * fps)) % count


static func pustule_texture(game: Node, enemy: Dictionary) -> Texture2D:
	var attack: Array = frames(game, PUSTULE_ATTACK)
	if not attack.is_empty():
		var idx: int = attack_index(attack.size(), float(enemy.get("pustule_spit_cd", 0.0)), PUSTULE_WINDUP_TIME, float(enemy.get("pustule_spit_flash", 0.0)), PUSTULE_RELEASE_TIME)
		if idx >= 0:
			return attack[idx]
	var walk: Array = frames(game, PUSTULE_WALK)
	if walk.is_empty():
		return null
	return walk[_loop_index(game, enemy, PUSTULE_WALK_FPS, walk.size())]


static func pustule_has_new_art(game: Node) -> bool:
	return has_frames(game, PUSTULE_WALK)


## Tipos cuja arte nova ja vem pintada pelo Codex: o desenho dos inimigos nao
## aplica o tom antigo (laranja na pustula, menta na enguia). Sem a arte nova,
## o sprite antigo continua com o tom de sempre.
static func untinted_kinds(game: Node) -> Dictionary:
	var kinds: Dictionary = {}
	if has_frames(game, PUSTULE_WALK):
		kinds[game.ENEMY_FOSSIL_PUSTULE] = true
	if has_frames(game, EEL_IDLE):
		kinds[game.ENEMY_MIASMA_EEL] = true
	return kinds


static func eel_texture(game: Node, enemy: Dictionary) -> Texture2D:
	var dive: Array = frames(game, EEL_DIVE)
	if not dive.is_empty():
		var since: float = float(game.time_alive) - float(enemy.get("eel_emerged_at", -INF))
		if since >= 0.0 and since < EEL_DIVE_TIME:
			var p: float = clampf(since / EEL_DIVE_TIME, 0.0, 0.999)
			return dive[dive.size() - 1 - int(p * float(dive.size()))]
	var spit: Array = frames(game, EEL_SPIT)
	if not spit.is_empty():
		var idx: int = attack_index(spit.size(), float(enemy.get("shoot_cd", 0.0)), EEL_WINDUP_TIME, float(enemy.get("eel_attack_flash", 0.0)), EEL_RELEASE_TIME)
		if idx >= 0:
			return spit[idx]
	var idle: Array = frames(game, EEL_IDLE)
	if idle.is_empty():
		return null
	return idle[_loop_index(game, enemy, EEL_IDLE_FPS, idle.size())]


## Mergulho no inicio da realocacao (o sprite some e vira o rastro no chao).
static func draw_eel_dive(game: Node2D, enemy: Dictionary, camera: Vector2) -> void:
	var dive: Array = frames(game, EEL_DIVE)
	if dive.is_empty():
		return
	var elapsed: float = clampf(float(enemy.get("eel_relocating", 0.0)), 0.0, 1.0) * float(enemy.get("eel_relocate_duration", 1.0))
	if elapsed >= EEL_DIVE_TIME:
		return
	var tex: Texture2D = dive[int(clampf(elapsed / EEL_DIVE_TIME, 0.0, 0.999) * float(dive.size()))]
	var size: Vector2 = game._enemy_draw_size(enemy) * float(enemy.get("chrono_scale", 1.0))
	var center: Vector2 = Vector2(enemy.get("eel_relocate_from", enemy.get("pos", Vector2.ZERO))) - camera
	game._draw_enemy_texture_raw(tex, center, size, 0.0, Color(1, 1, 1, 0.92), faces_left(enemy))
