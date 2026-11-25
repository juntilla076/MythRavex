class_name FighterRoster
extends RefCounted
## Single source of truth for the roster: stats, selection card, preview and
## battle portrait all come from here.

## `faces_right` records the orientation the artwork was drawn in. Player 1's
## sheets point right, Player 2's sheets point left; the battle mirrors a
## fighter only when its artwork points away from the opponent.
const FIGHTERS := [
	{"id": "kaelen", "name": "KAELEN", "attack": 88, "defense": 72, "hp": 850, "dir": "res://MythRavex/Fighters/Player 1/Kaelen", "portrait": "Kaelen", "faces_right": true},
	{"id": "kurogane", "name": "KUROGANE", "attack": 84, "defense": 86, "hp": 950, "dir": "res://MythRavex/Fighters/Player 1/Kurogane", "portrait": "Kurogane", "faces_right": true},
	{"id": "nyx", "name": "NYX", "attack": 93, "defense": 58, "hp": 700, "dir": "res://MythRavex/Fighters/Player 1/Nyx", "portrait": "Nyx", "faces_right": true},
	{"id": "seraphine", "name": "SERAPHINE", "attack": 82, "defense": 74, "hp": 800, "dir": "res://MythRavex/Fighters/Player 1/Seraphine", "portrait": "Seraphine", "faces_right": true},
	{"id": "zephyr", "name": "ZEPHYR", "attack": 89, "defense": 62, "hp": 750, "dir": "res://MythRavex/Fighters/Player 1/Zephyr", "portrait": "Zephyr", "faces_right": true},
	{"id": "axiom", "name": "AXIOM", "attack": 76, "defense": 91, "hp": 1000, "dir": "res://MythRavex/Fighters/Player 2/Axiom", "portrait": "Axiom", "faces_right": false},
	{"id": "brakka", "name": "BRAKKA", "attack": 85, "defense": 96, "hp": 1200, "dir": "res://MythRavex/Fighters/Player 2/Brakka", "portrait": "Brakka", "faces_right": false},
	{"id": "raze", "name": "RAZE", "attack": 97, "defense": 67, "hp": 850, "dir": "res://MythRavex/Fighters/Player 2/Raze", "portrait": "Raze", "faces_right": false},
	{"id": "vek", "name": "VEK", "attack": 73, "defense": 100, "hp": 1400, "dir": "res://MythRavex/Fighters/Player 2/Vek", "portrait": "Vek", "faces_right": false},
	{"id": "volt", "name": "VOLT", "attack": 91, "defense": 70, "hp": 800, "dir": "res://MythRavex/Fighters/Player 2/Volt", "portrait": "Volt", "faces_right": false},
]


## VS Computer: the human picks from the Player 1 side, the computer from
## the Player 2 side.
const PLAYER_ROSTER := ["kaelen", "kurogane", "nyx", "seraphine", "zephyr"]
const CPU_ROSTER := ["axiom", "brakka", "raze", "vek", "volt"]


static func human_fighters() -> Array:
	return _roster(PLAYER_ROSTER)


static func cpu_fighters() -> Array:
	return _roster(CPU_ROSTER)


static func _roster(ids: Array) -> Array:
	var result: Array = []
	for fighter in FIGHTERS:
		if ids.has(fighter["id"]):
			result.append(fighter)
	return result


static func find(id: String) -> Dictionary:
	for fighter in FIGHTERS:
		if fighter["id"] == id:
			return fighter
	return {}


## Direction this fighter's sprite sheets were drawn facing.
static func faces_right(id: String) -> bool:
	var fighter := find(id)
	return fighter.get("faces_right", true)


static func display_name(id: String) -> String:
	var fighter := find(id)
	return fighter["name"] if not fighter.is_empty() else "FIGHTER"


static func portrait(id: String) -> Texture2D:
	var fighter := find(id)
	if fighter.is_empty():
		return null
	return load("%s/%s.png" % [fighter["dir"], fighter["portrait"]])


## Folder holding this fighter's animation sheets.
static func folder(id: String) -> String:
	var fighter := find(id)
	return fighter["dir"] if not fighter.is_empty() else ""


static func attack(id: String) -> int:
	var fighter := find(id)
	return fighter["attack"] if not fighter.is_empty() else 0


static func defense(id: String) -> int:
	var fighter := find(id)
	return fighter["defense"] if not fighter.is_empty() else 0


static func hp(id: String) -> int:
	var fighter := find(id)
	return fighter["hp"] if not fighter.is_empty() else 0


## Damage of one hit. Defense softens damage instead of blocking it outright,
## so a 30-power strike lands for roughly 29-35 across this roster.
static func damage_against(attacker_id: String, defender_id: String, move_power: float) -> float:
	var atk := float(attack(attacker_id))
	var dfn := float(defense(defender_id))
	if atk <= 0.0:
		return 0.0
	return move_power * (atk / (atk + dfn)) * 2.0
