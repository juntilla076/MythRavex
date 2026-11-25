extends AudioStreamPlayer
## Keeps the soundtrack playing between scenes and across rounds.

const TRACK_PATH := "res://MythRavex/Audio/Music/bg_music.mp3"
const BATTLE_SCENE := "res://scenes/battle.tscn"
const MENU_VOLUME_DB := -22.0
const BATTLE_VOLUME_DB := -17.0


func _ready() -> void:
	bus = &"Music"
	get_tree().scene_changed.connect(_update_volume)
	_update_volume()

	if not ResourceLoader.exists(TRACK_PATH, "AudioStreamMP3"):
		return
	var track := load(TRACK_PATH) as AudioStreamMP3
	if track == null:
		return
	track.loop = true
	stream = track
	play()


func _update_volume() -> void:
	var scene := get_tree().current_scene
	var in_battle := scene != null and scene.scene_file_path == BATTLE_SCENE
	volume_db = BATTLE_VOLUME_DB if in_battle else MENU_VOLUME_DB
