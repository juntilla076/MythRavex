class_name SkillVfx
extends Node2D
## Per-fighter Special and Ultimate effect sheets.
##
## Every skill can use its own effect strip (`<move>_vfx.png`) cut on the
## same frame grid as the move's character sheet, so effect frame i belongs
## over character frame i. The effect is pinned to the attacker's displayed
## sprite rectangle: it travels with the fighter, mirrors with them and is
## dropped the moment the move is interrupted, exactly like the sheet itself.
##
## The strip is drawn on the same cells as the fighter, so it adds no new hit
## geometry: damage, reach and blocking stay with the move table in battle.gd.

## Same normalisation the animator uses, so both sheets scale identically.
const TARGET_FIGURE_HEIGHT := 620.0

## One entry per player index while their skill is playing.
var _layers := {}
var _paused := false


## Starts the effect for `move_name`, replacing any effect still running for
## that player. Silently does nothing when the fighter has no effect strip.
func play(player: int, fighter_id: String, move_name: String, body: FighterBody, animator: FighterAnimator) -> void:
	stop(player)
	# The effect table is keyed by clip name, the battle passes the move name.
	var sheet := FighterSkillData.vfx(fighter_id, "skill_" + move_name)
	if sheet.is_empty():
		return
	var texture: Texture2D = load(String(sheet.get("path", "")))
	if texture == null:
		return
	var factor := TARGET_FIGURE_HEIGHT / maxf(1.0, float(sheet.get("scale_h", sheet["h"])))
	var margin: Rect2 = sheet.get("margin", Rect2())
	var textures := []
	for region in sheet["frames"]:
		var atlas := AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = region
		atlas.margin = margin
		atlas.filter_clip = margin.has_area()
		textures.append(atlas)
	if textures.is_empty():
		return
	var sprite := Sprite2D.new()
	sprite.centered = true
	sprite.texture = textures[0]
	add_child(sprite)
	_layers[player] = {
		"sprite": sprite,
		"textures": textures,
		"scale": factor,
		"body": body,
		"animator": animator,
	}
	_update_layer(player)


## Drops the effect of one player, if any.
func stop(player: int) -> void:
	if not _layers.has(player):
		return
	var sprite: Sprite2D = _layers[player]["sprite"]
	_layers.erase(player)
	if is_instance_valid(sprite):
		sprite.queue_free()


func clear() -> void:
	for player in _layers.keys():
		stop(player)


## Freezes the effects with the rest of the battle instead of letting them run
## on while the game is paused.
func set_paused(paused: bool) -> void:
	_paused = paused
	for player in _layers:
		_layers[player]["sprite"].visible = not paused


func _process(_delta: float) -> void:
	for player in _layers.keys():
		_update_layer(player)


func _update_layer(player: int) -> void:
	if not _layers.has(player):
		return
	var layer: Dictionary = _layers[player]
	var body: FighterBody = layer["body"]
	var animator: FighterAnimator = layer["animator"]
	var sprite: Sprite2D = layer["sprite"]
	if not is_instance_valid(sprite):
		_layers.erase(player)
		return
	var rect := body.sprite_rect()
	if rect.size.y <= 0.0:
		stop(player)
		return
	var textures: Array = layer["textures"]
	# The character sheet and its effect share a frame count, so the animator's
	# frame index is also the effect's frame index.
	var index := clampi(animator.frame_index(), 0, textures.size() - 1)
	sprite.texture = textures[index]
	sprite.scale = Vector2.ONE * float(layer["scale"]) * body.sprite_scale()
	sprite.flip_h = body.sprite_flipped()
	sprite.position = rect.position + rect.size * 0.5
	sprite.visible = not _paused
