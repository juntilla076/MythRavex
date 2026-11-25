extends Node
## Holds the match setup chosen in the menus so the battle scene can read it.
## Registered as the `MatchConfig` autoload in project.godot.

var mode: String = ""
var player_one: String = ""
var player_two: String = ""
var stage: String = ""
## True when player two is computer controlled (arcade / training).
var cpu_opponent: bool = true


func reset() -> void:
	mode = ""
	player_one = ""
	player_two = ""
	stage = ""
	cpu_opponent = true
