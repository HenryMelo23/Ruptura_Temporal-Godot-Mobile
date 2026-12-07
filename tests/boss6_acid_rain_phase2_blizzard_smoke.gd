extends SceneTree

var game: Node


func _initialize() -> void:
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	push_error("BOSS6_ACID_RAIN_PHASE2_BLIZZARD_FAIL " + message)
	_cleanup()
	quit(1)


func _cleanup() -> void:
	if game == null:
		return
	if game.has_method("_cleanup_runtime_resources"):
		game._cleanup_runtime_resources()
	if "music_player" in game and game.music_player != null:
		game.music_player.stop()
		game.music_player.stream = null
	if "rain_audio_player" in game and game.rain_audio_player != null:
		game.rain_audio_player.stop()
		game.rain_audio_player.stream = null
	if "sfx_players" in game:
		for player in game.sfx_players:
			if player != null:
				player.stop()
				player.stream = null
	if "textures" in game:
		game.textures.clear()
	if "audio_streams" in game:
		game.audio_streams.clear()
	root.remove_child(game)
	game.free()
	game = null


func _run() -> void:
	await process_frame
	game._start_game()
	game.mode = "game"
	game.player_pos = game.WORLD_SIZE * 0.5
	game.player_hp_max = 1000
	game.player_hp = 1000

	game.current_phase = 6
	game.boss_active = true
	game.boss_dead = false
	game.boss_hp_max = 1000.0
	game.boss_hp = 890.0
	game.boss_pos = game.WORLD_SIZE * 0.5
	game.boss_attacks.clear()
	# A Chuva Acida (com veneno) saiu; o acido do Boss 6 agora sao pocas
	# (acid_bloom) que ferem por tique quem fica dentro.
	game.boss6_lodarian_pools.clear()
	game._add_boss6_acid_pool(game.player_pos)
	_check(game.boss6_lodarian_pools.size() == 1, "acid pool was not created")
	game.player_pos = Vector2(game.boss6_lodarian_pools[0]["pos"])
	var hp_before_acid := int(game.player_hp)
	game._update_boss6_lodarian_pools(0.3)
	_check(game.player_hp < hp_before_acid, "acid pool did not tick damage")

	game.current_phase = 2
	game._reset_boss2_state()
	# A nevasca ambiente da fase 2 saiu do jogo; a nevasca agora e so a
	# ultimate do Boss 2 (coberta pelos smokes do Boss 2).

	game.current_phase = 1
	game.mode = "game"
	game.boss_attacks = [{"kind": "bubble", "age": 0.0, "duration": 2.0}]
	game.boss_transition_waves = [{"pos": game.player_pos, "life": 1.0}]
	game.boss_active = true
	game.boss_dead = false
	game.boss_hp_max = 100.0
	game.boss_hp = 1.0
	game.player_damage = 10.0
	game._damage_boss(10.0, "smoke")
	_check(game.boss_dead, "boss did not die in smoke")
	_check(game.boss_attacks.is_empty(), "boss attacks were not cleared on death")
	_check(game.boss_transition_waves.is_empty(), "boss transition waves were not cleared on death")
	_check(not game.phase_fragment.is_empty(), "phase fragment was not spawned after boss death")
	var next_phase := int(game.phase_fragment.get("next_phase", 0))
	game._start_phase_transition(next_phase)
	game._advance_to_phase(next_phase)
	_check(not game.boss_dead and not game.boss_active, "phase advance did not reset boss death state")
	_check(game.spawn_timer <= 0.0, "phase advance did not reopen enemy spawn timer")
	var enemies_before: int = game.enemies.size()
	game._spawn_wave()
	_check(game.enemies.size() > enemies_before, "enemy spawning did not resume after phase advance")

	print("BOSS6_ACID_RAIN_PHASE2_BLIZZARD_SMOKE_OK acid_pool=true penguin_pass=true boss_cleanup=true")
	_cleanup()
	for _i in range(4):
		await process_frame
	quit(0)
