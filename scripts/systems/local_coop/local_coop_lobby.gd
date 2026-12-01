class_name RTLocalCoopLobby
extends RefCounted

## Arcade column lobby for same-device co-op. Pure state: which input device
## sits in which column and which visual variation it rolled. No drawing and
## no Input polling here, so the smoke can drive it with simulated devices.

const COLUMN_GEOVANA := -1
const COLUMN_CENTER := 0
const COLUMN_HENRY := 1
const KEYBOARD_ID := "kb"
const KIND_KEYBOARD := "keyboard"
const KIND_GAMEPAD := "gamepad"
const GEOVANA_VARIATIONS: Array[String] = ["eletrica", "lacerante", "prisma", "verme", "orbes"]
const HENRY_VARIATIONS: Array[String] = ["fogo", "nuvem", "musculo"]
## "Às vezes não sai nenhuma": chance of a column entry with no animation.
const NO_VARIATION_CHANCE := 0.22

var devices: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()


static func joy_id(joy_device: int) -> String:
	return "joy:%d" % joy_device


func reset(seed_value: int = 0) -> void:
	devices.clear()
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()


## Mirrors the connected devices. Devices that vanished leave their column.
func sync_devices(joy_devices: Array, keyboard_present: bool, now_ms: int) -> void:
	var wanted: Array[String] = []
	if keyboard_present:
		wanted.append(KEYBOARD_ID)
	for joy in joy_devices:
		wanted.append(joy_id(int(joy)))
	for i in range(devices.size() - 1, -1, -1):
		if not wanted.has(String(devices[i].get("id", ""))):
			devices.remove_at(i)
	for id in wanted:
		if device(id).is_empty():
			devices.append({
				"id": id,
				"kind": KIND_KEYBOARD if id == KEYBOARD_ID else KIND_GAMEPAD,
				"joy": -1 if id == KEYBOARD_ID else int(id.trim_prefix("joy:")),
				"column": COLUMN_CENTER,
				"variation": "",
				"changed_ms": now_ms,
			})


func device(id: String) -> Dictionary:
	for entry in devices:
		if String(entry.get("id", "")) == id:
			return entry
	return {}


func occupant(column: int) -> Dictionary:
	if column == COLUMN_CENTER:
		return {}
	for entry in devices:
		if int(entry.get("column", COLUMN_CENTER)) == column:
			return entry
	return {}


func devices_in(column: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in devices:
		if int(entry.get("column", COLUMN_CENTER)) == column:
			result.append(entry)
	return result


## Moves a device one step: center -> side column (only if free), side column
## -> center. Returns true when the column changed.
func move(id: String, direction: int, now_ms: int) -> bool:
	var entry := device(id)
	if entry.is_empty() or direction == 0:
		return false
	var column: int = int(entry.get("column", COLUMN_CENTER))
	var target: int = COLUMN_CENTER
	if column == COLUMN_CENTER:
		target = COLUMN_GEOVANA if direction < 0 else COLUMN_HENRY
		if not occupant(target).is_empty():
			return false
	elif signi(direction) == column:
		return false
	return _set_column(entry, target, now_ms)


## Leaves a side column back to the neutral center (B / Esc).
func release(id: String, now_ms: int) -> bool:
	var entry := device(id)
	if entry.is_empty() or int(entry.get("column", COLUMN_CENTER)) == COLUMN_CENTER:
		return false
	return _set_column(entry, COLUMN_CENTER, now_ms)


func _set_column(entry: Dictionary, column: int, now_ms: int) -> bool:
	entry["column"] = column
	entry["changed_ms"] = now_ms
	entry["variation"] = roll_variation(column)
	return true


## Every entry or exit rolls again; the center is always neutral.
func roll_variation(column: int) -> String:
	if column == COLUMN_CENTER:
		return ""
	if rng.randf() < NO_VARIATION_CHANCE:
		return ""
	var pool: Array[String] = GEOVANA_VARIATIONS if column == COLUMN_GEOVANA else HENRY_VARIATIONS
	return pool[rng.randi_range(0, pool.size() - 1)]


func can_start() -> bool:
	return not occupant(COLUMN_GEOVANA).is_empty() and not occupant(COLUMN_HENRY).is_empty()


## {"geovana": device, "henry": device} for the session.
func assignment() -> Dictionary:
	return {"geovana": occupant(COLUMN_GEOVANA).duplicate(), "henry": occupant(COLUMN_HENRY).duplicate()}
