extends SceneTree

## Quadros dos GIFs de 2026-12-02 (montar com PIL depois):
## - select_desktop: selecao de personagem 1280x720 com a escala corrigida;
## - select_android: a mesma tela no layout touch, em tela larga de celular;
## - chips: tela de chips ligando o Corruptor (MODO DROP) e a nota na selecao.
## godot4 --path . --audio-driver Dummy --resolution 1280x720 --script tests/drop_chip_select_gif_capture.gd
## Saida: .agent_logs/gifs/drop_chip/<cena>/f####.png (user:// fica na sandbox de teste)

const OUT := "res://.agent_logs/gifs/drop_chip/"
const DT := 1.0 / 15.0
var game: Node
var frame := 0
var scene_dir := ""


func _initialize() -> void:
	OS.low_processor_usage_mode = false
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game = load("res://scenes/Main.tscn").instantiate()
	game.orientation_poll_timer = 9999.0
	root.add_child(game)
	call_deferred("_run")


func _begin_scene(name: String) -> void:
	scene_dir = OUT + name + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(scene_dir))
	for file in DirAccess.get_files_at(ProjectSettings.globalize_path(scene_dir)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(scene_dir + file))
	frame = 0


func _shot() -> void:
	game.buttons.clear()
	game.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	frame += 1
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(scene_dir + "f%04d.png" % frame))


func _hold(seconds: float) -> void:
	for _i in range(int(seconds / DT)):
		await _shot()


func _resize(size: Vector2i) -> void:
	DisplayServer.window_set_size(size)
	root.size = size
	for _i in range(4):
		await process_frame


func _select_loop(seconds_per_card: float) -> void:
	for index in [0, 1, 0, 1]:
		game.character_select_index = index
		await _hold(seconds_per_card)


func _run() -> void:
	for _i in range(3):
		await process_frame
	game.set_process(false)
	game.ui_platform_override_unlocked = true
	game.henry_cheat_unlocked = true
	game.player_nickname = "GEOVANA"
	var chips: RTQuantumChipController = game._quantum_chips()
	chips.selected.clear()
	chips.random_mode = false
	chips.sync_core_run_mode()
	game.mode = "character_select"

	game.ui_platform_override = "desktop"
	await _resize(Vector2i(1280, 720))
	_begin_scene("select_desktop")
	await _select_loop(0.8)

	game.ui_platform_override = "android"
	await _resize(Vector2i(1560, 720))
	_begin_scene("select_android")
	await _select_loop(0.8)

	game.ui_platform_override = "desktop"
	await _resize(Vector2i(1280, 720))
	_begin_scene("chips")
	game.mode = "manifest"
	RTQuantumChipUI.open = true
	await _hold(1.4)
	chips.toggle(RTQuantumChipController.CORRUPTOR)
	await _hold(2.0)
	RTQuantumChipUI.open = false
	game.mode = "character_select"
	game.character_select_index = 0
	await _hold(2.0)
	chips.toggle(RTQuantumChipController.CORRUPTOR)
	print("DROP_CHIP_GIF_CAPTURE_OK")
	quit(0)
