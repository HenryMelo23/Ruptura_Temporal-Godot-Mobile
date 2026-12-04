class_name RTUmbraIntroProgress
extends RefCounted

## Guarda se a cena da UMBRA ja foi vista e qual resposta final vem a seguir.
## Fica no mesmo arquivo das antigas cenas em HQ, para quem ja assistiu nao ver
## de novo depois da atualizacao. Testes automatizados (SceneTree com script) nao
## leem nem gravam.

const PATH := "user://story_progress.cfg"


static func allowed() -> bool:
	var loop: MainLoop = Engine.get_main_loop()
	return loop == null or loop.get_script() == null


static func load_seen() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return {}
	return Dictionary(cfg.get_value("story", "seen", {}))


static func save_seen(seen: Dictionary) -> void:
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	cfg.set_value("story", "seen", seen)
	cfg.save(PATH)
