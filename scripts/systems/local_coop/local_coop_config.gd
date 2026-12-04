class_name RTLocalCoopConfig
extends RefCounted

## Persistent local co-op preferences, kept apart from hud_config.save so the
## second player's simplified control settings never overwrite the profile
## owner's bindings.

const PATH := "user://local_coop.cfg"
const DEFAULT_EXIT_KEY := KEY_BACKSPACE

var exit_keycode: int = DEFAULT_EXIT_KEY
var p2_gamepad_bindings: Dictionary = {}
var p2_keyboard_bindings: Dictionary = {}


func load_from_disk(path: String = PATH) -> void:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	exit_keycode = int(file.get_value("lobby", "exit_keycode", DEFAULT_EXIT_KEY))
	p2_gamepad_bindings = Dictionary(file.get_value("player2", "gamepad_bindings", {}))
	p2_keyboard_bindings = Dictionary(file.get_value("player2", "keyboard_bindings", {}))


func save_to_disk(path: String = PATH) -> void:
	var file := ConfigFile.new()
	file.set_value("lobby", "exit_keycode", exit_keycode)
	file.set_value("player2", "gamepad_bindings", p2_gamepad_bindings)
	file.set_value("player2", "keyboard_bindings", p2_keyboard_bindings)
	file.save(path)


func exit_key_label() -> String:
	return OS.get_keycode_string(exit_keycode).to_upper()


## Copies the stored player-2 bindings onto the guest runtime (only keys that
## the runtime still knows, so removed actions are ignored).
func apply_player2(guest: Node) -> void:
	for action in p2_gamepad_bindings.keys():
		if guest.gamepad_bindings.has(action):
			guest.gamepad_bindings[action] = p2_gamepad_bindings[action]
	for action in p2_keyboard_bindings.keys():
		if guest.keyboard_bindings.has(action):
			guest.keyboard_bindings[action] = p2_keyboard_bindings[action]


func capture_player2(guest: Node) -> void:
	p2_gamepad_bindings = Dictionary(guest.gamepad_bindings).duplicate()
	p2_keyboard_bindings = Dictionary(guest.keyboard_bindings).duplicate()
