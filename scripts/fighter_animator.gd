class_name FighterAnimator
extends RefCounted
## Plays the walk / jump / spunch / skick sheets of one fighter.
##
## Every animation is repacked into a regular grid of equal, transparent cells
## with one complete pose per cell. Each sheet is scaled to the same on-screen
## figure height, and `anchor` aligns the torso horizontally and the feet to
## the ground line vertically, in displayed pixels from the view's top left.

const TARGET_FIGURE_HEIGHT := 620.0
const SPACING_DATA := preload("res://scripts/fighter_spacing_data.gd")
## seconds is how long one full pass of the clip takes, so short and long
## clips of the same move read at the same speed.
const ANIMS := {
	"idle": {"sheet": "idle", "seconds": 1.4, "loop": true},
	"walk": {"sheet": "walk", "seconds": 0.62, "loop": true},
	"run": {"sheet": "run", "seconds": 0.5, "loop": true},
	"jump": {"sheet": "jump", "seconds": 0.58, "loop": false},
	"crouch": {"sheet": "crouch", "seconds": 0.5, "loop": false},
	"block": {"sheet": "block", "seconds": 0.5, "loop": false},
	"crouch_block": {"sheet": "crouch_block", "seconds": 0.5, "loop": false},
	"punch": {"sheet": "spunch", "seconds": 0.34, "loop": false},
	"kick": {"sheet": "skick", "seconds": 0.42, "loop": false},
	"skill_special": {"sheet": "skill_special", "seconds": 0.62, "loop": false},
	"skill_ultimate": {"sheet": "skill_ultimate", "seconds": 0.9, "loop": false},
	"hurt": {"sheet": "hit_reaction", "seconds": 0.3, "loop": false},
	"knockback": {"sheet": "knockback", "seconds": 0.42, "loop": false},
	"knockdown": {"sheet": "knockdown", "seconds": 0.55, "loop": false},
	"get_up": {"sheet": "get_up", "seconds": 0.6, "loop": false},
}

var anchor := Vector2.ZERO
## Distances from the anchor to the left and right edges of the torso.
var torso_radii := Vector2.ZERO

var _view: TextureRect
var _clips := {}
var _standing_radii := Vector2.ZERO
## Which clips came from real sheets rather than the walk-pose fallback.
var _available := {}
var _name := ""
var _index := 0
var _clock := 0.0
var _fps := 12.0
var _loop := true
var _done := true


func _init(view: TextureRect, fighter_id: String) -> void:
	_view = view
	var walk := _build(fighter_id, "walk")
	if walk.is_empty():
		push_error("FighterAnimator: no walk sheet for %s" % fighter_id)
		return
	_clips["walk"] = walk
	_available["walk"] = true
	for name in ANIMS:
		if name == "walk":
			continue
		var clip := _build(fighter_id, name)
		_available[name] = not clip.is_empty()
		_clips[name] = clip if not clip.is_empty() else _first_frame(walk)
	var walk_radii: Vector2 = walk["radii"]
	_standing_radii = walk_radii.max(_clips["idle"]["radii"])
	play("walk")


func is_ready() -> bool:
	return not _clips.is_empty()


## False when the fighter has no sheet for that clip and the walk pose is
## being used as its stand-in.
func has_clip(name: String) -> bool:
	return _available.get(name, false)


## Loops a clip from its first frame.
func play(name: String) -> void:
	if not _clips.has(name):
		return
	if _name == name and _loop and not _done:
		return
	_start(name, true)


## Freezes a clip on one frame, used for the standing pose.
func hold(name: String, frame_index: int = 0) -> void:
	if not _clips.has(name):
		return
	var clip: Dictionary = _clips[name]
	var index := clampi(frame_index, 0, clip["textures"].size() - 1)
	if _name == name and _done and not _loop and _index == index:
		return
	_name = name
	_index = index
	_clock = 0.0
	_loop = false
	_done = true
	_apply()


## Plays an attack clip once and stops on its last frame.
func attack(name: String) -> void:
	if not _clips.has(name):
		return
	if _name == name and not _loop and not _done:
		return
	_start(name, false)


func step(delta: float) -> void:
	if _done or not _clips.has(_name):
		return
	_clock += delta
	var frame_time := 1.0 / _fps
	if _clock < frame_time:
		return
	var count: int = _clips[_name]["textures"].size()
	_index += int(_clock / frame_time)
	_clock = fmod(_clock, frame_time)
	if _index >= count:
		if _loop:
			_index %= count
		else:
			_index = count - 1
			_done = true
	_apply()


func finished() -> bool:
	return _done


## How far through the current clip playback is, 0 at the first frame and 1 on
## the last one. The battle uses it to land a strike on its contact frame.
func progress() -> float:
	if not _clips.has(_name):
		return 1.0
	var count: int = _clips[_name]["textures"].size()
	if count <= 1:
		return 1.0
	return float(_index) / float(count - 1)


## Name of the clip currently assigned to the view.
func current() -> String:
	return _name


## Frame shown right now, counted inside the current clip. Skill effects are
## cut on the same frame grid and follow this index frame for frame.
func frame_index() -> int:
	return _index


func _start(name: String, loop: bool) -> void:
	var clip: Dictionary = _clips[name]
	_name = name
	_index = 0
	_clock = 0.0
	_loop = loop
	_done = false
	_fps = maxf(1.0, float(clip["textures"].size()) / float(ANIMS[name]["seconds"]))
	_apply()


func _apply() -> void:
	var clip: Dictionary = _clips[_name]
	_view.texture = clip["textures"][_index]
	_view.size = clip["sizes"][_index]
	var bottom: float = _view.size.y
	if clip.has("bottoms"):
		bottom = float(clip["bottoms"][_index])
	anchor = Vector2(clip["centers"][_index], bottom)
	torso_radii = _standing_radii.max(clip["radii"])


func _build(fighter_id: String, name: String) -> Dictionary:
	var sheet_name: String = ANIMS[name]["sheet"]

	var sheet := FighterAnimationData.sheet(fighter_id, sheet_name)
	if sheet.is_empty():
		return {}
	var texture_path: String = sheet.get("path", "")
	if texture_path == "":
		return {}
	var texture: Texture2D = load(texture_path)
	if texture == null:
		return {}
	if sheet.has("source_frames"):
		texture = _pack_atlas(texture, sheet)
		if texture == null:
			return {}

	# scale_h is the height of the fighter's body inside the cell. Skill sheets
	# leave room for effects, so the body height, not the cell height, keeps
	# every fighter at the same on-screen size.
	var factor := TARGET_FIGURE_HEIGHT / maxf(1.0, float(sheet.get("scale_h", sheet["h"])))
	var frames: Array = sheet["frames"]
	var feet: Array = sheet["feet"]
	var feet_y: Array = sheet.get("feet_y", [])
	var spacing := SPACING_DATA.sheet(fighter_id, sheet_name)
	var margin: Rect2 = sheet.get("margin", Rect2())
	var centers: Array = spacing.get("centers", sheet.get("centers", feet))
	var radii: Vector2 = spacing.get("radii", Vector2.ZERO)
	var textures := []
	var sizes := []
	var anchors := []
	var bottoms := []
	for i in frames.size():
		var region: Rect2 = frames[i]
		var atlas := AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = region
		atlas.margin = margin
		atlas.filter_clip = margin.has_area()
		textures.append(atlas)
		sizes.append(atlas.get_size() * factor)
		anchors.append(float(centers[i] if i < centers.size() else feet[i]) * factor)
		# The foot row, so a cell with transparent room under the feet still
		# stands exactly on the arena's ground line.
		bottoms.append(float(feet_y[i] if i < feet_y.size() else atlas.get_height()) * factor)
	return {
		"textures": textures, "sizes": sizes, "centers": anchors,
		"bottoms": bottoms, "radii": radii * factor,
	}


## Assemble the original poses into the aligned cells used by the battle and
## torso measurements. The result lives in memory with this fighter's clips.
static func _pack_atlas(texture: Texture2D, sheet: Dictionary) -> ImageTexture:
	var source := texture.get_image()
	if source == null or (source.is_compressed() and source.decompress() != OK):
		return null
	source.convert(Image.FORMAT_RGBA8)
	var size: Vector2i = sheet["atlas_size"]
	var packed := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var frames: Array = sheet["frames"]
	var source_frames: Array = sheet["source_frames"]
	for i in frames.size():
		var cell := Rect2i(frames[i])
		var pose: Rect2i = source_frames[i]
		var gap := cell.size - pose.size
		var position := cell.position + Vector2i(floori(gap.x * 0.5), gap.y)
		packed.blit_rect(source, pose, position)

	if sheet.has("erase_runs"):
		var bytes := Marshalls.base64_to_raw(sheet["erase_runs"])
		var runs := bytes.decompress(sheet["erase_runs_bytes"], FileAccess.COMPRESSION_DEFLATE).to_int32_array()
		for i in range(0, runs.size(), 3):
			packed.fill_rect(Rect2i(runs[i], runs[i + 1], runs[i + 2], 1), Color.TRANSPARENT)
	packed.fix_alpha_edges()
	return ImageTexture.create_from_image(packed)


func _first_frame(clip: Dictionary) -> Dictionary:
	return {
		"textures": [clip["textures"][0]],
		"sizes": [clip["sizes"][0]],
		"centers": [clip["centers"][0]],
		"bottoms": [clip["bottoms"][0]],
		"radii": clip["radii"],
	}
