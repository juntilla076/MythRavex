class_name StageList
extends RefCounted
## Stage ids, display names and background art paths.

const STAGES := [
	{"id": "cyberpunk_rooftop", "name": "CYBERPUNK ROOFTOP", "path": "res://MythRavex/Backgrounds/Cyberpunk_rooftop.jpg"},
	{"id": "frozen_mountains", "name": "FROZEN MOUNTAINS", "path": "res://MythRavex/Backgrounds/Frozen_mountains.jpg"},
	{"id": "japanese_temple", "name": "JAPANESE TEMPLE", "path": "res://MythRavex/Backgrounds/Japanese_temple.jpg"},
	{"id": "sky_city_arena", "name": "SKY CITY ARENA", "path": "res://MythRavex/Backgrounds/SkyCity_Arena.jpg"},
	{"id": "volcanic_fortress", "name": "VOLCANIC FORTRESS", "path": "res://MythRavex/Backgrounds/Volcanic_fortress.jpg"},
]


static func texture_path(id: String) -> String:
	for stage in STAGES:
		if stage["id"] == id:
			return stage["path"]
	return ""


static func display_name(id: String) -> String:
	for stage in STAGES:
		if stage["id"] == id:
			return stage["name"]
	return ""
