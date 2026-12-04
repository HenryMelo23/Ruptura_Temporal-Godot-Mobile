extends RefCounted

## Guarda o conteudo de um arquivo de `user://` e o devolve em `restore()`.
## Desde 2026-12-01 os smokes rodam com `user://` isolado (ver
## scripts/systems/save/user_data_sandbox.gd); o guard liga a sandbox antes de
## ler, entao backup e restauracao acontecem so na pasta do teste e nunca nos
## saves reais do jogador.

const UserDataSandbox := preload("res://scripts/systems/save/user_data_sandbox.gd")

var path: String
var existed: bool
var contents: PackedByteArray


func _init(target_path: String) -> void:
	if not UserDataSandbox.activate_if_requested():
		push_error("USER_FILE_GUARD sandbox de user:// inativa; rode o smoke com --script tests/... ou -- test_sandbox")
	path = target_path
	existed = FileAccess.file_exists(path)
	if existed:
		contents = FileAccess.get_file_as_bytes(path)


func restore() -> void:
	if not UserDataSandbox.is_active():
		return
	if existed:
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file != null:
			file.store_buffer(contents)
			file.close()
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
