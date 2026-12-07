extends SceneTree

## GIF das habilidades de DNA com os quadros do Codex, em jogo de verdade
## (_update_game a 30 quadros/s, foto a 15/s): Foices de Ambar (projeteis em
## orbita), Nevasca Particular e Miasma (zonas), Couraca de Gelo e Casco de Sol
## (auras), Ressaca Temporal e Drop do Paredao (ondas), Congelamento Subito
## (explosao + inimigos congelados).
## Uso (com tela): godot4 --path . --windowed --resolution 960x540 --script tests/boss_dna_fx_gif_capture.gd
## Saida: res://.codex/boss_dna_gif/frame_<n>.png

const OUT := "res://.codex/boss_dna_gif"
const DT := 1.0 / 30.0

var game: Node
var shots := 0


func _initialize() -> void:
	root.size = Vector2i(960, 540)
	root.content_scale_size = root.size
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _shot() -> void:
	game.queue_redraw()
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "/frame_%03d.png" % shots))
	shots += 1


func _ring(count: int, radius: float) -> void:
	for i in range(count):
		game._spawn_enemy(game.ENEMY_COMMON, game.player_pos + Vector2.from_angle(TAU * float(i) / float(count) + float(shots)) * radius)
	for enemy in game.enemies:
		enemy["hp"] = maxf(float(enemy.get("hp", 1.0)), 400.0)
		enemy["max_hp"] = maxf(float(enemy.get("max_hp", 1.0)), 400.0)


func _play(seconds: float) -> void:
	var steps := int(round(seconds / DT))
	for i in range(steps):
		game.player_hp = game.player_hp_max
		game._update_game(DT)
		if i % 2 == 0:
			await _shot()
		if game.enemies.size() < 8:
			_ring(6, 330.0)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for file in DirAccess.get_files_at(ProjectSettings.globalize_path(OUT)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(OUT + "/" + file))
	await process_frame
	game.run_tutorial_enabled = false
	game.shop_tutorial_seen = true
	game._start_game()
	if game._tutorial_active():
		game._finish_tutorial(false)
	game._finish_startup_thanks()
	game.set_process(false)
	game.player_start_down_fall_timer = 0.0
	game.player_start_down_landing_timer = 0.0
	game.mode = "game"
	game.is_multiplayer = false
	game.boss_active = false
	game.spawn_timer = 99999.0
	game.shop_rift_controller.allow_rift = false
	game._rift_transition().reset_run()
	game.player_hp_max = 5000
	game.player_hp = 5000
	game.player_damage = 6
	game.player_pos = Vector2(game.WORLD_SIZE) * 0.5
	game.camera_follow_initialized = false
	game.enemies.clear()
	var dna: RTBossDnaController = game._merchant_dimension().dna
	dna.owned = {"foices_de_ambar": 1, "nevasca_particular": 1, "couraca_de_gelo": 1, "ressaca_temporal": 1, "miasma_do_esgoto": 1, "casco_de_sol": 1, "drop_do_paredao": 1, "congelamento_subito": 1}
	for id in dna.owned.keys():
		dna.cooldowns[id] = 999.0
	_ring(8, 260.0)
	await _play(0.3)
	dna.fire("foices_de_ambar")
	dna.fire("nevasca_particular")
	await _play(1.2)
	dna.fire("couraca_de_gelo")
	await _play(0.9)
	dna.fire("ressaca_temporal")
	await _play(1.4)
	dna.fire("miasma_do_esgoto")
	dna.fire("casco_de_sol")
	await _play(1.2)
	dna.fire("drop_do_paredao")
	await _play(1.3)
	dna.fire("congelamento_subito")
	await _play(1.6)
	print("BOSS_DNA_FX_GIF frames=%d" % shots)
	RTBossDnaFx.release()
	quit(0)
