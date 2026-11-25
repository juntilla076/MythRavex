extends Control
## Stage select. Thumbnails live in the scene in StageList order; the focused
## one is shown full-screen behind the UI.

const BATTLE_SCENE := "res://scenes/battle.tscn"
const CHARACTER_SELECT := "res://scenes/character_select.tscn"

@onready var _background: TextureRect = %StageBackground
@onready var _stage_name: Label = %StageName
@onready var _notice: Label = %Notice
@onready var _matchup: Label = %Matchup
@onready var _thumbs: HBoxContainer = %ThumbRow

var _notice_tween: Tween


func _ready() -> void:
	_notice.modulate.a = 0.0
	_update_matchup()

	var thumbs := _thumbs.get_children()
	for index in thumbs.size():
		var thumb: Button = thumbs[index]
		thumb.focus_entered.connect(_on_thumb_focused.bind(index))
		thumb.pressed.connect(_on_thumb_pressed.bind(index))
		thumb.mouse_entered.connect(thumb.grab_focus)
	if thumbs.size() > 0:
		thumbs[0].grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("menu_back"):
		get_tree().change_scene_to_file(CHARACTER_SELECT)


func _update_matchup() -> void:
	var parts := PackedStringArray()
	if MatchConfig.player_one != "":
		parts.append("P1  " + FighterRoster.display_name(MatchConfig.player_one))
	if MatchConfig.player_two != "":
		var label := "CPU" if MatchConfig.cpu_opponent else "P2"
		parts.append("%s  %s" % [label, FighterRoster.display_name(MatchConfig.player_two)])
	_matchup.text = "      ".join(parts)
	_matchup.visible = not parts.is_empty()


func _thumb_texture(button: Button) -> Texture2D:
	var image := button.get_child(0) as TextureRect
	return image.texture if image != null else null


func _on_thumb_focused(index: int) -> void:
	var thumb: Button = _thumbs.get_child(index)
	_background.texture = _thumb_texture(thumb)
	_background.modulate = Color(1, 1, 1, 0.6)
	create_tween().tween_property(_background, "modulate", Color.WHITE, 0.18)
	_stage_name.text = StageList.STAGES[index]["name"]


func _on_thumb_pressed(index: int) -> void:
	MatchConfig.stage = StageList.STAGES[index]["id"]
	if ResourceLoader.exists(BATTLE_SCENE):
		get_tree().change_scene_to_file(BATTLE_SCENE)
		return
	_show_notice("%s  LOCKED IN — BATTLE SCENE COMING SOON" % StageList.STAGES[index]["name"])


func _show_notice(message: String) -> void:
	_notice.text = message
	if _notice_tween != null and _notice_tween.is_valid():
		_notice_tween.kill()
	_notice.modulate.a = 1.0
	_notice_tween = create_tween()
	_notice_tween.tween_interval(2.0)
	_notice_tween.tween_property(_notice, "modulate:a", 0.0, 0.9)
