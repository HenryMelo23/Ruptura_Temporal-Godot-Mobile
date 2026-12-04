class_name RTAudioManager
extends Node

var _game: Node
## Same-device co-op: >0 while the muted guest runtime (Henry) runs, so its
## replica of the world does not play every sound a second time.
var mute_depth: int = 0


func bind_game(game: Node) -> void:
	_game = game


func unbind_game(game: Node) -> void:
	if _game == game:
		_game = null


func play_sfx(name: String, pitch_variance: float = 0.0, volume_scale: float = 1.0, pitch_center: float = 1.0) -> void:
	var game: Node = _game
	if game == null or not is_instance_valid(game) or mute_depth > 0:
		return
	if game._is_silent_manifestation_shot_sfx(name):
		return
	if name in ["Inimigo1_hit.wav", "Inimigo3_hit.mp3", "Hit_Boss1.mp3", "eletrica_hit"]:
		return
	if name in ["Disparo_Geo.wav", "Disparo.MP3"]:
		name = "player_shot"
	elif name.begins_with("skill_") or name.begins_with("ult_") or (name.begins_with("atk_") and not name.begins_with("atk_lacerante_")):
		if name.contains("lacerante"):
			name = "atk_lacerante_3" if name.begins_with("ult_") else "atk_lacerante_2"
		else:
			name = "player_shot"
	if not game._ensure_audio_loaded(name):
		return
	var stream: AudioStream = game.audio_streams[name]
	var duck: float = 1.0 if name == "shop_countdown_tick" else game._shop_countdown_audio_duck()
	var channel_volume: float = game._sfx_channel_volume(name)
	if game.vol_master <= 0.001 or channel_volume <= 0.001:
		return
	var db: float = linear_to_db(max(0.001, game.vol_master * channel_volume * volume_scale * duck))
	var pitch: float = clamp(pitch_center + (game.rng.randf_range(-pitch_variance, pitch_variance) if pitch_variance > 0.0 else 0.0), 0.55, 1.65)
	for player in game.sfx_players:
		if not player.playing:
			player.stream = stream
			player.volume_db = db
			player.pitch_scale = pitch
			player.play()
			return
	if game.sfx_players.size() > 0:
		game.sfx_players[0].stream = stream
		game.sfx_players[0].volume_db = db
		game.sfx_players[0].pitch_scale = pitch
		game.sfx_players[0].play()


func play_music(name: String) -> void:
	var game: Node = _game
	if game == null or not is_instance_valid(game) or game.music_player == null or mute_depth > 0:
		return
	if game.current_music == name and not game.music_crossfade_active and game.music_player.playing:
		return
	if game.music_crossfade_active:
		game._finish_music_crossfade()
	var had_active_music: bool = game.music_player.stream != null and game.music_player.playing and game.current_music != ""
	game.music_pause_fade_mode = ""
	game.music_paused_by_pause = false
	if game._ensure_audio_loaded(name):
		game.current_music = name
		if had_active_music and game.music_crossfade_player != null:
			game.music_crossfade_player.stop()
			game.music_crossfade_player.stream = game.audio_streams[name]
			game.music_crossfade_player.stream_paused = false
			game.music_crossfade_player.volume_db = linear_to_db(0.001)
			game.music_crossfade_player.play()
			game.music_crossfade_active = true
			game.music_crossfade_target_track = name
			game.music_crossfade_timer = 0.0
			game.music_crossfade_duration = game.MUSIC_CROSSFADE_TIME
			game.music_crossfade_from_volume = game._current_music_linear_volume()
			game.music_crossfade_to_volume = max(0.001, game._music_target_volume())
			game.music_pause_fade_mode = ""
		else:
			game.music_player.stream = game.audio_streams[name]
			game.music_player.stream_paused = false
			game.music_player.volume_db = linear_to_db(max(0.001, game._music_target_volume()))
			game.music_player.play()
			game.music_pause_fade_mode = "in"
			game.music_pause_fade_timer = 0.0
			game.music_pause_resume_volume = max(0.001, game._music_target_volume())
			game._set_music_linear_volume(0.001)
		game._release_unused_music_streams(name)
	else:
		game.music_player.stop()
		game.music_player.stream = null
		game.current_music = ""


# ---------------------------------------------------------------- Som 3D (lote 03/12)
## SFX posicional leve: volume e pan pela posicao no mundo em relacao a camera
## (que segue o jogador), com atenuacao por distancia. Pool fixo e pequeno de
## AudioStreamPlayer2D + um AudioListener2D no centro da tela; nada por frame.
const POSITIONAL_POOL_SIZE := 4
const POSITIONAL_POOL_SIZE_LOW := 2
const POSITIONAL_MAX_DISTANCE := 1700.0
const POSITIONAL_ATTENUATION := 1.25
const POSITIONAL_PANNING := 1.6
## Ganho extra para compensar a atenuacao de quem esta na tela (~-2 dB a 300 px).
const POSITIONAL_GAIN := 1.18

var _positional_players: Array[AudioStreamPlayer2D] = []
var _positional_listener: AudioListener2D = null
## Ultimo SFX posicional tocado (smokes): nome, offset relativo a camera, volume.
var last_positional: Dictionary = {}


func play_sfx_at(name: String, world_pos: Vector2, pitch_variance: float = 0.0, volume_scale: float = 1.0, pitch_center: float = 1.0) -> void:
	var game: Node = _game
	if game == null or not is_instance_valid(game) or mute_depth > 0:
		return
	if not game._ensure_audio_loaded(name):
		return
	var channel_volume: float = game._sfx_channel_volume(name)
	var viewport: Vector2 = game.get_viewport_rect().size
	var camera: Vector2 = game._camera(viewport)
	var screen_pos: Vector2 = world_pos - camera
	var center: Vector2 = viewport * 0.5
	var duck: float = game._shop_countdown_audio_duck()
	var linear: float = maxf(0.001, game.vol_master * channel_volume * volume_scale * duck * POSITIONAL_GAIN)
	last_positional = {"name": name, "offset": screen_pos - center, "distance": screen_pos.distance_to(center), "linear": linear}
	if game.vol_master <= 0.001 or channel_volume <= 0.001 or screen_pos.distance_to(center) >= POSITIONAL_MAX_DISTANCE:
		return
	var player := _free_positional_player(game)
	if player == null:
		return
	_positional_listener.position = center
	if not _positional_listener.is_current():
		_positional_listener.make_current()
	player.position = screen_pos
	player.stream = game.audio_streams[name]
	player.volume_db = linear_to_db(linear)
	player.pitch_scale = clampf(pitch_center + (game.rng.randf_range(-pitch_variance, pitch_variance) if pitch_variance > 0.0 else 0.0), 0.55, 1.65)
	player.play()


func positional_pan_estimate(offset: Vector2) -> float:
	## -1 esquerda, +1 direita (aproximacao para smoke; o motor faz o pan real).
	return clampf(offset.x / (POSITIONAL_MAX_DISTANCE * 0.5) * POSITIONAL_PANNING, -1.0, 1.0)


func _free_positional_player(game: Node) -> AudioStreamPlayer2D:
	var target: int = POSITIONAL_POOL_SIZE_LOW if bool(game.gfx_low_resource) or bool(game._memory_saver_active()) else POSITIONAL_POOL_SIZE
	if _positional_listener == null:
		_positional_listener = AudioListener2D.new()
		add_child(_positional_listener)
	while _positional_players.size() < target:
		var created := AudioStreamPlayer2D.new()
		created.bus = "Master"
		created.max_distance = POSITIONAL_MAX_DISTANCE
		created.attenuation = POSITIONAL_ATTENUATION
		created.panning_strength = POSITIONAL_PANNING
		created.max_polyphony = 1
		add_child(created)
		_positional_players.append(created)
	for index in range(_positional_players.size()):
		if index >= target:
			break
		if not _positional_players[index].playing:
			return _positional_players[index]
	return _positional_players[0]
