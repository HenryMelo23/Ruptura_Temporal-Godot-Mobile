class_name RTBossDnaFxState
extends RefCounted

## Rastro visual das habilidades de DNA para a apresentacao (RTBossDnaFx):
## disparos recentes, de quem e o escudo/guarda/aura e o congelamento.
## Nada de gameplay le isto; nao vai para o save.

const EVENT_TTL := 4.0

## {id, kind ("cast"|"break"), pos, radius, age, delay}
var events: Array[Dictionary] = []
var shield_ability := ""
var guard_ability := ""
## Aura de fuga/mergulho/casulo enquanto dura a invulnerabilidade dela.
var aura_ability := ""
var aura_timer := 0.0
var freeze_timer := 0.0
var freeze_color := Color.WHITE


func clear() -> void:
	events.clear()
	shield_ability = ""
	guard_ability = ""
	aura_ability = ""
	aura_timer = 0.0
	freeze_timer = 0.0


## Avanca os eventos e envelhece os flashes do controller (`bursts`).
func update(delta: float, bursts: Array = []) -> void:
	age(bursts, delta)
	aura_timer = maxf(0.0, aura_timer - delta)
	freeze_timer = maxf(0.0, freeze_timer - delta)
	for i in range(events.size() - 1, -1, -1):
		events[i]["age"] = float(events[i]["age"]) + delta
		if float(events[i]["age"]) > EVENT_TTL + float(events[i]["delay"]):
			events.remove_at(i)


## Disparo de `id`: marca os efeitos novos (indices a partir de `counts`) com
## a habilidade e registra o evento para tocar os quadros.
func on_fire(id: String, data: Dictionary, pos: Vector2, lists: Array, counts: Array) -> void:
	for l in range(lists.size()):
		var list: Array = lists[l]
		for i in range(int(counts[l]), list.size()):
			list[i]["ability"] = id
	var radius := 0.0
	var delay := 0.0
	for effect in data.get("effects", []):
		var spec := Dictionary(effect)
		radius = maxf(radius, float(spec.get("radius", 0.0)))
		match String(spec.get("kind", "")):
			"shield":
				shield_ability = id
			"guard":
				guard_ability = id
			"invuln":
				aura_ability = id
				delay = float(spec.get("duration", 1.5))
				aura_timer = delay
	events.append({"id": id, "kind": "cast", "pos": pos, "radius": radius, "age": 0.0, "delay": delay})


func on_shield_break(pos: Vector2) -> void:
	if shield_ability != "":
		events.append({"id": shield_ability, "kind": "break", "pos": pos, "radius": 0.0, "age": 0.0, "delay": 0.0})


## Envelhece flashes {life, ...} e remove os que acabaram.
func age(list: Array, delta: float) -> void:
	for i in range(list.size() - 1, -1, -1):
		list[i]["life"] = float(list[i]["life"]) - delta
		if float(list[i]["life"]) <= 0.0:
			list.remove_at(i)


## Mesmo para um efeito unico (rastro do rewind): {} quando acaba.
func age_one(effect: Dictionary, delta: float) -> Dictionary:
	if effect.is_empty():
		return effect
	effect["life"] = float(effect.get("life", 0.0)) - delta
	return {} if float(effect["life"]) <= 0.0 else effect


func on_freeze(seconds: float, color: Color) -> void:
	freeze_timer = maxf(freeze_timer, seconds)
	freeze_color = color
