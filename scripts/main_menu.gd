extends Control
## MythRavex main menu.
##
## Navigation uses Godot's built-in UI actions (ui_up / ui_down / ui_accept /
## ui_cancel), so keyboard and gamepad both work out of the box. Mouse hover
## moves the selection too.

## Emitted when the player picks a mode, before the target scene is loaded.
signal mode_selected(mode: String)

## Scenes each mode leads to. Missing files are reported instead of crashing,
## so the menu stays usable while the rest of the game is being built.
const MODE_SCENES := {
	"VERSUS": "res://scenes/character_select.tscn",
	"TRAINING": "res://scenes/character_select.tscn",
}
## Caption shown for a mode when a screen has to name it.
const MODE_TITLES := {"VERSUS": "PLAYER VS PLAYER", "TRAINING": "VS COMPUTER"}

@onready var _status: Label = %Status

var _status_tween: Tween


func _ready() -> void:
	_status.modulate.a = 0.0
	var first_button: Button = null
	for button: Button in _buttons():
		button.pressed.connect(_on_menu_button_pressed.bind(button))
		button.mouse_entered.connect(button.grab_focus)
		if first_button == null:
			first_button = button
	if first_button != null:
		first_button.grab_focus()


func _buttons() -> Array[Button]:
	var result: Array[Button] = []
	for child in %MenuButtons.get_children():
		if child is Button:
			result.append(child)
	return result


func _on_menu_button_pressed(button: Button) -> void:
	if button.name == "QuitButton":
		get_tree().quit()
		return

	# The button caption is only a label, so the mode id travels in metadata.
	var mode := str(button.get_meta("mode", ""))
	mode_selected.emit(mode)

	var scene_path: String = MODE_SCENES.get(mode, "")
	if scene_path != "" and ResourceLoader.exists(scene_path):
		MatchConfig.reset()
		MatchConfig.mode = mode
		MatchConfig.cpu_opponent = mode != "VERSUS"
		get_tree().change_scene_to_file(scene_path)
		return

	_show_status("%s MODE COMING SOON" % mode)


func _show_status(message: String) -> void:
	_status.text = message
	if _status_tween != null and _status_tween.is_valid():
		_status_tween.kill()
	_status.modulate.a = 1.0
	_status_tween = create_tween()
	_status_tween.tween_interval(1.6)
	_status_tween.tween_property(_status, "modulate:a", 0.0, 0.8)
