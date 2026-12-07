extends SceneTree

## Quadros das habilidades de DNA: a tabela embutida bate com o manifest do
## Codex, todos os quadros carregam, o warm so segura as habilidades fundidas
## e o controller marca disparo, aura, quebra de escudo e congelamento.

const UserFileGuard := preload("res://tests/support/user_file_guard.gd")

var game: Node
var failed := false
var checks := 0


func _initialize() -> void:
	UserFileGuard.new("user://merchant_npc.cfg")
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	call_deferred("_run")


func _check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failed = true
		push_error("BOSS_DNA_FX_FAIL " + msg)


func _run() -> void:
	await process_frame
	game._start_game()
	if game._tutorial_active():
		game._finish_tutorial(false)
	game.set_process(false)
	game.is_multiplayer = false
	_check_table_matches_manifest()
	_check_every_ability_has_art()
	_check_warm_only_owned()
	_check_controller_marks()
	RTBossDnaFx.release()
	game.queue_free()
	# Espera a liberacao do jogo e dos carregamentos em segundo plano: sair
	# no mesmo quadro deixava 2 objetos vivos de vez em quando.
	for i in range(8):
		await process_frame
	if failed:
		quit(1)
		return
	print("BOSS_DNA_FX_OK checks=%d animacoes=%d" % [checks, RTBossDnaFx.FX.size()])
	quit(0)


func _check_table_matches_manifest() -> void:
	var path := "res://assets/sprites/boss_dna/manifest.json"
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var expected := 0
	for key in manifest.keys():
		var name := String(key)
		if not name.begins_with("fx/") or name in ["fx/dna_cast", "fx/dna_extract"]:
			continue
		expected += 1
		var short := name.trim_prefix("fx/")
		var entry: Dictionary = manifest[key]
		_check(RTBossDnaFx.FX.has(short), "%s fora da tabela" % short)
		if not RTBossDnaFx.FX.has(short):
			continue
		var spec: Array = RTBossDnaFx.FX[short]
		_check(String(spec[0]) == String(entry.get("ability", "")) and String(spec[1]) == String(entry["type"]), "%s habilidade/tipo divergem" % short)
		_check(int(spec[2]) == int(entry["frames"]) and int(spec[3]) == int(entry["fps"]) and bool(spec[4]) == bool(entry["loop"]), "%s quadros/fps/loop divergem" % short)
		_check(int(spec[5]) == int(entry["anchor"][0]) and int(spec[6]) == int(entry["anchor"][1]) and bool(spec[7]) == bool(entry["tint"]), "%s ancora/tint divergem" % short)
		var frames: Array = RTBossDnaFx.frames(short)
		_check(frames.size() == int(entry["frames"]), "%s carregou %d de %d quadros" % [short, frames.size(), int(entry["frames"])])
		if not frames.is_empty():
			var size: Vector2 = (frames[0] as Texture2D).get_size()
			_check(int(size.x) == int(entry["size"][0]) and int(size.y) == int(entry["size"][1]), "%s canvas %s" % [short, str(size)])
	_check(expected == RTBossDnaFx.FX.size(), "tabela tem %d, manifest %d" % [RTBossDnaFx.FX.size(), expected])
	_check(not RTBossDnaFx.FX.has("dna_cast") and not RTBossDnaFx.FX.has("dna_extract"), "efeitos reprovados ainda na tabela")


func _check_every_ability_has_art() -> void:
	for id in RTBossDnaCatalog.ability_ids():
		var any := false
		for name in RTBossDnaFx.FX.keys():
			any = any or String(RTBossDnaFx.FX[name][0]) == String(id)
		_check(any, "%s sem animacao" % id)


func _check_warm_only_owned() -> void:
	var dna: RTBossDnaController = game._merchant_dimension().dna
	dna.owned = {"nevasca_particular": 1, "foices_de_ambar": 1}
	RTBossDnaFx._warm_key = "-"
	RTBossDnaFx.warm(dna)
	var cached: Array = RTBossDnaFx._frames.keys()
	_check(cached.has("nevasca_particular") and cached.has("foices_de_ambar"), "warm nao carregou as fundidas")
	_check(not cached.has("sol_a_pino") and not cached.has("teia_de_seda"), "warm carregou habilidade nao fundida")
	_check(cached.size() == 2 + RTBossDnaFx.SHARED.size(), "warm segurou quadros a mais: %s" % str(cached))
	dna.owned = {}


func _check_controller_marks() -> void:
	var dna: RTBossDnaController = game._merchant_dimension().dna
	game.mode = "game"
	game.enemies.clear()
	game.player_hp_max = 1000
	game.player_hp = 1000
	dna.owned = {"miasma_do_esgoto": 1, "mergulho_na_chaga": 1, "couraca_de_gelo": 1, "drop_do_paredao": 1, "foices_de_ambar": 1}
	dna.fire("miasma_do_esgoto")
	_check(String(dna.zones[-1].get("ability", "")) == "miasma_do_esgoto", "zona sem habilidade marcada")
	dna.fire("drop_do_paredao")
	_check(String(dna.waves[-1].get("ability", "")) == "drop_do_paredao", "onda sem habilidade marcada")
	dna.fire("foices_de_ambar")
	_check(String(dna.orbits[-1].get("ability", "")) == "foices_de_ambar", "orbita sem habilidade marcada")
	dna.fire("mergulho_na_chaga")
	var last: Dictionary = dna.fx.events[-1]
	_check(String(last["id"]) == "mergulho_na_chaga" and float(last["delay"]) > 1.0, "saida do mergulho nao espera a aura")
	_check(dna.fx.aura_ability == "mergulho_na_chaga" and dna.fx.aura_timer > 1.0, "aura do mergulho nao ligou")
	dna.fire("couraca_de_gelo")
	_check(dna.fx.shield_ability == "couraca_de_gelo" and dna.fx.freeze_timer > 0.0, "escudo/congelamento sem marca")
	var before: int = dna.fx.events.size()
	game.run_retry_invulnerability_timer = 0.0
	dna.on_player_hit(99999)
	_check(dna.fx.events.size() == before + 1 and String(dna.fx.events[-1]["kind"]) == "break", "quebra do escudo nao registrada")
	dna.update(RTBossDnaFxState.EVENT_TTL + 3.0)
	_check(dna.fx.events.is_empty(), "eventos antigos nao foram descartados")
	dna.reset_run()
	_check(dna.fx.events.is_empty() and dna.fx.aura_ability == "", "nova run manteve rastro visual")
