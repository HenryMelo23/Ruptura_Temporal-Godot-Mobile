extends Node

## Sandbox de `user://` para smokes e testes (2026-12-01).
##
## Ponto unico que decide para onde `user://` aponta. Quando ativo, troca em
## tempo de execucao `application/config/custom_user_dir_name`, o que faz TODO
## `user://` (FileAccess, DirAccess, ConfigFile, globalize_path) cair numa
## pasta isolada, irma da pasta real de saves:
##   <dados>/godot/app_userdata/Ruptura Temporal Mobile_test_sandbox/<id>/
## A pasta real (`.../Ruptura Temporal Mobile/`) nunca e escrita.
##
## Liga sozinho quando:
##   * o jogo roda com `--script` de `tests/...` ou `tools/agent_smoke_test.gd`;
##   * ha o argumento de usuario `test_sandbox` / `--test-sandbox` (apos `--`);
##   * a variavel `RT_TEST_SANDBOX` esta definida (processos filhos herdam).
## `--real-user-data` (apos `--`) desliga, para quem precisa da pasta real.
## `test_sandbox_clean` comeca sem copiar os saves reais.
##
## Por padrao a sandbox nova recebe uma COPIA (so leitura na origem) dos saves
## pequenos do topo, para os smokes verem o mesmo perfil de antes. O `id` e o
## pid do processo, ou `RT_TEST_SANDBOX_ID` herdado, para processos filhos de
## um smoke multiprocesso compartilharem a mesma pasta. Sandboxes de pids que
## ja morreram ha mais de 1 h sao removidas na proxima ativacao.
##
## Este script e o primeiro autoload; scripts de teste que tocam `user://` no
## `_init` (antes dos autoloads) chamam `activate_if_requested()` via preload.

const ENV_FLAG := "RT_TEST_SANDBOX"
const ENV_ID := "RT_TEST_SANDBOX_ID"
const USER_ARG_ON: Array[String] = ["test_sandbox", "--test-sandbox"]
const USER_ARG_OFF := "--real-user-data"
const USER_ARG_CLEAN := "test_sandbox_clean"
const ROOT_SUFFIX := "_test_sandbox"
const FALLBACK_ROOT := "ruptura_temporal_test_sandbox"
const STALE_SECONDS := 3600
const SEED_FILES: Array[String] = [
	"hud_config.save",
	"player_profile.save",
	"card_unlocks.save",
	"player_progress_cache.json",
	"player_progress_secret.save",
	"startup_video_config.save",
	"unlock_news.cfg",
	"quantum_chips.cfg",
	"merchant_npc.cfg",
	"story_progress.cfg",
	"tutorial_guide.cfg",
	"local_coop.cfg",
	"rt_integrity_install.dat",
	"memoria_predatoria_umbra_mobile.json",
]
const SETTING_USE_CUSTOM := "application/config/use_custom_user_dir"
const SETTING_CUSTOM_NAME := "application/config/custom_user_dir_name"

static var _resolved: bool = false
static var _active: bool = false
static var _real_user_dir: String = ""
static var _sandbox_dir: String = ""


func _init() -> void:
	activate_if_requested()


## Liga a sandbox se o processo for um teste. Idempotente. Retorna se esta ativa.
static func activate_if_requested() -> bool:
	if _resolved:
		return _active
	_resolved = true
	_real_user_dir = OS.get_user_data_dir()
	if not _is_requested():
		return false
	_active = _activate()
	if not _active:
		printerr("USER_DATA_SANDBOX_FAIL sandbox pedida mas nao ativada; abortando para nao gravar em %s" % _real_user_dir)
		OS.kill(OS.get_process_id())
	return _active


static func is_active() -> bool:
	return _active


## Pasta absoluta da sandbox ("" se inativa).
static func sandbox_dir() -> String:
	return _sandbox_dir


## Pasta absoluta real de saves do jogador (lida antes de qualquer troca).
static func real_user_dir() -> String:
	if _real_user_dir.is_empty():
		return OS.get_user_data_dir()
	return _real_user_dir


static func _is_requested() -> bool:
	var user_args := OS.get_cmdline_user_args()
	if USER_ARG_OFF in user_args:
		return false
	for flag in USER_ARG_ON:
		if flag in user_args:
			return true
	if not OS.get_environment(ENV_FLAG).is_empty():
		return true
	for argument in OS.get_cmdline_args():
		var normalized := argument.replace("\\", "/")
		if not normalized.ends_with(".gd"):
			continue
		if normalized.begins_with("tests/") or normalized.contains("/tests/") or normalized.ends_with("agent_smoke_test.gd"):
			return true
	return false


static func _activate() -> bool:
	var data_dir := OS.get_data_dir().replace("\\", "/").trim_suffix("/")
	var real_dir := _real_user_dir.replace("\\", "/").trim_suffix("/")
	var root_rel := FALLBACK_ROOT
	if not data_dir.is_empty() and real_dir.begins_with(data_dir + "/"):
		root_rel = real_dir.substr(data_dir.length() + 1) + ROOT_SUFFIX
	var sandbox_id := OS.get_environment(ENV_ID).strip_edges()
	if sandbox_id.is_empty() or not sandbox_id.is_valid_filename():
		sandbox_id = str(OS.get_process_id())
	var root_abs := data_dir.path_join(root_rel)
	var sandbox_abs := root_abs.path_join(sandbox_id)
	var fresh := not DirAccess.dir_exists_absolute(sandbox_abs)
	if DirAccess.make_dir_recursive_absolute(sandbox_abs) != OK:
		return false
	ProjectSettings.set_setting(SETTING_USE_CUSTOM, true)
	ProjectSettings.set_setting(SETTING_CUSTOM_NAME, root_rel.path_join(sandbox_id))
	var resolved := OS.get_user_data_dir().replace("\\", "/").trim_suffix("/")
	if resolved != sandbox_abs:
		printerr("USER_DATA_SANDBOX_FAIL esperado %s, obtido %s" % [sandbox_abs, resolved])
		return false
	_sandbox_dir = sandbox_abs
	OS.set_environment(ENV_FLAG, "1")
	OS.set_environment(ENV_ID, sandbox_id)
	if fresh and not (USER_ARG_CLEAN in OS.get_cmdline_user_args()):
		_seed_from(real_dir, sandbox_abs)
	_prune_stale(root_abs, sandbox_id)
	print("USER_DATA_SANDBOX %s" % sandbox_abs)
	return true


## Copia (sem tocar a origem) os saves pequenos do topo da pasta real.
static func _seed_from(real_dir: String, sandbox_abs: String) -> void:
	for file_name in SEED_FILES:
		var source := real_dir.path_join(file_name)
		if FileAccess.file_exists(source):
			DirAccess.copy_absolute(source, sandbox_abs.path_join(file_name))


static func _prune_stale(root_abs: String, keep_id: String) -> void:
	var now := int(Time.get_unix_time_from_system())
	for entry in DirAccess.get_directories_at(root_abs):
		if entry == keep_id or not entry.is_valid_int():
			continue
		if _process_is_running(int(entry)):
			continue
		var path := root_abs.path_join(entry)
		if now - int(FileAccess.get_modified_time(path)) < STALE_SECONDS:
			continue
		_remove_tree(path)


static func _process_is_running(process_id: int) -> bool:
	# Godot 4.7 reports an engine ERROR when OS.is_process_running() receives a
	# PID that is not a child of this process. Linux exposes this check without
	# that side effect through /proc; other platforms keep the engine fallback.
	if OS.get_name() == "Linux":
		return DirAccess.dir_exists_absolute("/proc/%d" % process_id)
	return OS.is_process_running(process_id)


static func _remove_tree(path: String) -> void:
	for entry in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(entry))
	for entry in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(entry))
	DirAccess.remove_absolute(path)
