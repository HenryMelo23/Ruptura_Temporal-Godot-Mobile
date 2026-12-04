extends SceneTree

## Fase 6 (30/11): a Enguia do Miasma olha para o alvo (e para o aliado quando
## corrompida) e para onde vai ao se realocar; a logica de quadros novos da
## Pustula Ossea e da Enguia troca andar/ataque pelo estado e cai no sprite
## antigo enquanto os quadros do Codex nao chegam. Se os quadros ja existirem,
## confere canvas igual entre eles e proporcao do tamanho de desenho.
## godot4 --headless --path . --script tests/phase6_eel_facing_smoke.gd

const UserFileGuard = preload("res://tests/support/user_file_guard.gd")
const Anim = preload("res://scripts/presentation/phase6_creature_animation.gd")

var game: Node
var chrono
var failures: Array[String] = []
var guards: Array = []


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error("PHASE6_EEL_FACING_FAIL " + message)


func _initialize() -> void:
	for path in ["user://hud_config.save", "user://interrupted_run.save", "user://player_progress_cache.json", "user://player_profile.save", "user://merchant_npc.cfg", "user://story_progress.cfg", "user://quantum_chips.cfg"]:
		guards.append(UserFileGuard.new(path))
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _fresh_run(elapsed: float = 30.0) -> void:
	game._start_game()
	if game._tutorial_active():
		game._finish_tutorial(false)
	game.set_process(false)
	game.mode = "game"
	game.run_tutorial_enabled = false
	game.current_phase = 6
	game._prepare_phase_texture_assets(6)
	game.enemies.clear()
	game.enemy_bullets.clear()
	game.player_hp_max = 10000
	game.player_hp = 10000
	game.player_pos = Vector2(1600, 1200)
	chrono = game.enemy_manager.chrono
	chrono.reset()
	game.phase_started_at = game.time_alive - elapsed
	chrono.update(0.016)


func _spawn(kind: String, offset: Vector2) -> Dictionary:
	game._spawn_enemy(kind, game.player_pos + offset)
	return game.enemies.back()


func _run() -> void:
	await process_frame
	_check_eel_faces_target()
	_check_eel_relocation()
	_check_corrupted_eel_faces_ally()
	_check_animation_logic()
	_check_delivered_frames()
	for guard in guards:
		guard.restore()
	await _cleanup_game()
	if failures.is_empty():
		print("PHASE6_EEL_FACING_SMOKE_OK")
		quit(0)
	else:
		print("PHASE6_EEL_FACING_SMOKE_FAILED %d" % failures.size())
		for f in failures:
			print("  - " + f)
		quit(1)


func _cleanup_game() -> void:
	game.mode = "menu"
	game._cleanup_runtime_resources()
	game.music_player.stop()
	game.music_player.stream = null
	game.rain_audio_player.stop()
	game.rain_audio_player.stream = null
	for player in game.sfx_players:
		player.stop()
		player.stream = null
	game.audio_streams.clear()
	game.textures.clear()
	root.remove_child(game)
	game.free()
	game = null
	for _frame in range(4):
		await process_frame


func _check_eel_faces_target() -> void:
	_fresh_run()
	# Jogadora a ESQUERDA da enguia: a arte olha para a direita, entao espelha.
	var eel := _spawn(game.ENEMY_MIASMA_EEL, Vector2(400, 0))
	eel["eel_relocate_timer"] = 99.0
	eel["shoot_cd"] = 99.0
	game._update_miasma_eel(eel, 0.016)
	_check(game._enemy_should_flip(eel), "Enguia a direita da jogadora deveria espelhar (olhar para a esquerda)")
	# Jogadora a DIREITA: sem espelhar.
	var eel2 := _spawn(game.ENEMY_MIASMA_EEL, Vector2(-400, 30))
	eel2["eel_relocate_timer"] = 99.0
	eel2["shoot_cd"] = 99.0
	game._update_miasma_eel(eel2, 0.016)
	_check(not game._enemy_should_flip(eel2), "Enguia a esquerda da jogadora nao deveria espelhar")
	# Ao disparar continua olhando para o alvo.
	eel["shoot_cd"] = 0.0
	game._update_miasma_eel(eel, 0.016)
	_check(float(eel.get("eel_attack_flash", 0.0)) > 0.0, "Enguia deveria ter disparado")
	_check(game._enemy_should_flip(eel), "Enguia disparando para a esquerda deveria olhar para a esquerda")
	# Alvo exatamente acima: zona morta, sem tremer de lado.
	eel["facing_dir"] = Vector2(0.01, -1.0)
	_check(not game._enemy_should_flip(eel), "Zona morta vertical nao deveria espelhar")


func _check_eel_relocation() -> void:
	_fresh_run()
	var eel := _spawn(game.ENEMY_MIASMA_EEL, Vector2(0, 0))
	game._start_miasma_eel_relocate(eel)
	var to: Vector2 = eel["eel_relocate_to"]
	var going_left: bool = to.x < Vector2(eel["eel_relocate_from"]).x - 1.0
	_check(game._enemy_should_flip(eel) == going_left, "Enguia se realocando deveria olhar para onde vai")
	# Ao emergir fica marcada para a emersao (dive ao contrario).
	for i in range(200):
		game._update_miasma_eel(eel, 0.05)
		if float(eel.get("eel_relocating", 0.0)) <= 0.0:
			break
	_check(float(eel.get("eel_relocating", 1.0)) <= 0.0, "Realocacao deveria terminar")
	_check(is_equal_approx(float(eel.get("eel_emerged_at", -1.0)), float(game.time_alive)), "Emersao deveria marcar eel_emerged_at")


func _check_corrupted_eel_faces_ally() -> void:
	_fresh_run(481.0)
	# Jogadora a esquerda, aliado a direita: a corrompida olha para o aliado.
	var eel := _spawn(game.ENEMY_MIASMA_EEL, Vector2(300, 0))
	var ally := _spawn(game.ENEMY_LODARIO, Vector2(520, 40))
	ally["chrono_roll"] = true
	_check(chrono.corrupt(eel), "Enguia deveria sofrer mutacao")
	eel["eel_relocate_timer"] = 99.0
	eel["shoot_cd"] = 99.0
	game._update_miasma_eel(eel, 0.016)
	_check(game._enemy_should_flip(eel), "Antes da corrupcao corrigir, o core vira para a jogadora")
	chrono.update_enemy(eel, 0.016)
	_check(not game._enemy_should_flip(eel), "Enguia corrompida deveria olhar para o aliado (direita)")
	# Varios quadros: o core vira para a jogadora e a corrupcao corrige toda vez.
	for i in range(20):
		game._update_miasma_eel(eel, 1.0 / 30.0)
		chrono.update_enemy(eel, 1.0 / 30.0)
	_check(not game._enemy_should_flip(eel), "Enguia corrompida deveria continuar olhando para o aliado")
	# Sem aliado no alcance volta a olhar para a jogadora.
	game.enemies.erase(ally)
	for i in range(12):
		game._update_miasma_eel(eel, 1.0 / 30.0)
		chrono.update_enemy(eel, 1.0 / 30.0)
	_check(game._enemy_should_flip(eel), "Sem aliado, a corrompida volta a olhar para a jogadora")


func _fake_frames(key: String, count: int) -> Array:
	var frames: Array = []
	for i in range(count):
		frames.append(PlaceholderTexture2D.new())
	game.textures[key] = frames
	return frames


func _check_animation_logic() -> void:
	_fresh_run()
	var saved := {}
	for key in [Anim.PUSTULE_WALK, Anim.PUSTULE_ATTACK, Anim.EEL_IDLE, Anim.EEL_SPIT, Anim.EEL_DIVE]:
		saved[key] = game.textures.get(key, null)
		game.textures[key] = [null, null]
	var pustule := _spawn(game.ENEMY_FOSSIL_PUSTULE, Vector2(500, 0))
	var eel := _spawn(game.ENEMY_MIASMA_EEL, Vector2(-500, 0))
	_check(Anim.untinted_kinds(game).is_empty(), "Sprite antigo deveria manter o tom antigo")
	# Sem quadros novos: cai no sprite antigo e a pustula antiga nao espelha.
	_check(Anim.pustule_texture(game, pustule) == null, "Pustula sem quadros novos deveria usar o sprite antigo")
	_check(Anim.eel_texture(game, eel) == null, "Enguia sem quadros novos deveria usar o sprite antigo")
	_check(game._enemy_texture(pustule) == game._texture_frame("enemy_phase_6_pustula_fossil", int(floor(game.time_alive / 0.5)) % 2), "Fallback da pustula mudou")
	pustule["facing_dir"] = Vector2.LEFT
	_check(not game._enemy_should_flip(pustule), "Pustula antiga nao deveria espelhar")
	# Com quadros: andar em loop, preparo antes do cordao e lancamento depois.
	var walk := _fake_frames(Anim.PUSTULE_WALK, 8)
	var attack := _fake_frames(Anim.PUSTULE_ATTACK, 6)
	pustule["pustule_spit_cd"] = 1.0
	pustule["pustule_spit_flash"] = 0.0
	_check(walk.has(game._enemy_texture(pustule)), "Pustula parada no ritmo deveria usar walk")
	var seen := {}
	for i in range(16):
		game.time_alive += 0.1
		seen[Anim.pustule_texture(game, pustule)] = true
	_check(seen.size() == 8, "Walk deveria passar pelos 8 quadros em 1,6 s (%d)" % seen.size())
	# O ritmo nao pode depender do contador "phase" do inimigo (cresce sozinho).
	var before: Texture2D = Anim.pustule_texture(game, pustule)
	pustule["phase"] = float(pustule.get("phase", 0.0)) + 0.9
	_check(Anim.pustule_texture(game, pustule) == before, "Loop do andar mudou com enemy.phase (aceleraria a batida)")
	pustule["pustule_spit_cd"] = 0.15
	_check(game._enemy_texture(pustule) in [attack[0], attack[1]], "Preparo do cordao deveria usar attack_0/1")
	pustule["pustule_spit_cd"] = 2.0
	pustule["pustule_spit_flash"] = 0.42
	_check(game._enemy_texture(pustule) == attack[2], "Lancamento deveria comecar em attack_2")
	pustule["pustule_spit_flash"] = 0.01
	_check(game._enemy_texture(pustule) == attack[5], "Fim do lancamento deveria ser attack_5")
	_check(game._enemy_should_flip(pustule), "Pustula nova indo para a esquerda deveria espelhar")
	pustule["facing_dir"] = Vector2.RIGHT
	_check(not game._enemy_should_flip(pustule), "Pustula nova indo para a direita nao espelha")
	# Pustula corrompida (2x): o tamanho de desenho nao depende do quadro.
	var size_a: Vector2 = game._enemy_draw_size(pustule)
	pustule["pustule_spit_flash"] = 0.0
	_check(game._enemy_draw_size(pustule) == size_a, "Tamanho da pustula nao pode variar entre andar e atacar")
	# Enguia: idle, preparo, disparo e emersao (dive ao contrario).
	var idle := _fake_frames(Anim.EEL_IDLE, 6)
	var spit := _fake_frames(Anim.EEL_SPIT, 6)
	var dive := _fake_frames(Anim.EEL_DIVE, 4)
	var plain: Dictionary = Anim.untinted_kinds(game)
	_check(plain.has(game.ENEMY_FOSSIL_PUSTULE) and plain.has(game.ENEMY_MIASMA_EEL), "Arte nova deveria sair sem o tom antigo")
	eel["shoot_cd"] = 1.5
	eel["eel_attack_flash"] = 0.0
	_check(idle.has(game._enemy_texture(eel)), "Enguia parada deveria ondular (idle)")
	eel["shoot_cd"] = 0.1
	_check(game._enemy_texture(eel) in [spit[0], spit[1]], "Preparo do disparo deveria usar spit_0/1")
	eel["eel_attack_flash"] = 0.8
	_check(game._enemy_texture(eel) == spit[2], "Disparo deveria comecar em spit_2")
	eel["eel_attack_flash"] = 0.0
	eel["eel_emerged_at"] = game.time_alive
	_check(game._enemy_texture(eel) == dive[3], "Emersao deveria comecar no ultimo quadro do mergulho")
	eel["eel_emerged_at"] = game.time_alive - 0.39
	_check(game._enemy_texture(eel) == dive[0], "Emersao deveria terminar no primeiro quadro do mergulho")
	for key in saved:
		if saved[key] == null:
			game.textures.erase(key)
		else:
			game.textures[key] = saved[key]


## So roda quando o Codex ja entregou: canvas igual e proporcao do desenho.
func _check_delivered_frames() -> void:
	var draw_sizes := {
		Anim.PUSTULE_WALK: Vector2(92, 102), Anim.PUSTULE_ATTACK: Vector2(92, 102),
		Anim.EEL_IDLE: Vector2(92, 82), Anim.EEL_SPIT: Vector2(92, 82), Anim.EEL_DIVE: Vector2(92, 82),
	}
	for key in draw_sizes:
		var frames: Array = Anim.frames(game, key)
		if frames.is_empty():
			print("PHASE6_FRAMES_PENDING %s" % key)
			continue
		var canvas: Vector2 = (frames[0] as Texture2D).get_size()
		for frame in frames:
			_check((frame as Texture2D).get_size() == canvas, "%s: quadros com canvas diferente" % key)
		var want: Vector2 = draw_sizes[key]
		var ratio_diff: float = absf(canvas.x / canvas.y - want.x / want.y)
		_check(ratio_diff < 0.03, "%s: canvas %s fora da proporcao do desenho %s" % [key, canvas, want])
		print("PHASE6_FRAMES_READY %s %d quadros %s" % [key, frames.size(), canvas])
