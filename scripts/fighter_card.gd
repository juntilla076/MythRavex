extends Button
class_name FighterCard
## One roster cell on the character select screen.

var fighter_id: String = ""
var display_name: String = ""
var portrait: Texture2D

@onready var _portrait_rect: TextureRect = %Portrait
@onready var _name_label: Label = %NameLabel


func setup(id: String, label_text: String, texture: Texture2D) -> void:
	fighter_id = id
	display_name = label_text
	portrait = texture
	_name_label.text = label_text
	_portrait_rect.texture = texture
	tooltip_text = label_text
