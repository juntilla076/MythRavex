class_name CombatImpact
extends Node2D
## One-shot sprite and audio feedback for a strike confirmed by the battle.

const SHEET := preload("res://MythRavex/VFX/Impacts/impact_sparks.png")
const GUARD_SOUND := preload("res://MythRavex/Audio/Impacts/guard.wav")
const HEAVY_SOUND := preload("res://MythRavex/Audio/Impacts/heavy.wav")
const FRAME_SIZE := Vector2i(224, 224)
const FRAME_COUNT := 10
const SHEET_SCALE := 0.8
const GUARD_ROW := 10
const MAX_ACTIVE := 8

const MOVES := {
	"punch": {
		"scale": 0.84, "duration": 0.22, "pitch": 1.04,
		"sound": preload("res://MythRavex/Audio/Impacts/punch.wav"),
	},
	"kick": {
		"scale": 1.0, "duration": 0.25, "pitch": 1.0,
		"sound": preload("res://MythRavex/Audio/Impacts/kick.wav"),
	},
	"special": {"scale": 1.25, "duration": 0.33, "pitch": 1.08, "sound": HEAVY_SOUND},
	"ultimate": {"scale": 1.54, "duration": 0.41, "pitch": 0.88, "sound": HEAVY_SOUND},
}

# Atlas row, punch/kick contact heights, and the fighter's own sound layer.
const THEMES := {
	"kaelen": {
		"row": 0, "contact": Vector2(0.28, 0.56),
		"sound": preload("res://MythRavex/Audio/Impacts/kaelen.wav"),
	},
	"kurogane": {
		"row": 1, "contact": Vector2(0.30, 0.56),
		"sound": preload("res://MythRavex/Audio/Impacts/kurogane.wav"),
	},
	"nyx": {
		"row": 2, "contact": Vector2(0.28, 0.64),
		"sound": preload("res://MythRavex/Audio/Impacts/nyx.wav"),
	},
	"seraphine": {
		"row": 3, "contact": Vector2(0.25, 0.57),
		"sound": preload("res://MythRavex/Audio/Impacts/seraphine.wav"),
	},
	"zephyr": {
		"row": 4, "contact": Vector2(0.28, 0.55),
		"sound": preload("res://MythRavex/Audio/Impacts/zephyr.wav"),
	},
	"axiom": {
		"row": 5, "contact": Vector2(0.27, 0.56),
		"sound": preload("res://MythRavex/Audio/Impacts/axiom.wav"),
	},
	"brakka": {
		"row": 6, "contact": Vector2(0.30, 0.59),
		"sound": preload("res://MythRavex/Audio/Impacts/brakka.wav"),
	},
	"raze": {
		"row": 7, "contact": Vector2(0.33, 0.59),
		"sound": preload("res://MythRavex/Audio/Impacts/raze.wav"),
	},
	"vek": {
		"row": 8, "contact": Vector2(0.40, 0.61),
		"sound": preload("res://MythRavex/Audio/Impacts/vek.wav"),
	},
	"volt": {
		"row": 9, "contact": Vector2(0.37, 0.61),
		"sound": preload("res://MythRavex/Audio/Impacts/volt.wav"),
	},
}

static var _frames: SpriteFrames

var _active_sprites: Array[AnimatedSprite2D] = []
var _sound_player := AudioStreamPlayer.new()
var _rng := RandomNumberGenerator.new()


## Fist and foot heights, normalized from the top of the active sprite frame.
static func contact_height(fighter_id: String, move_name: String) -> float:
	var theme: Dictionary = THEMES.get(fighter_id, THEMES["kaelen"])
	var height: Vector2 = theme["contact"]
	return height.y if move_name == "kick" or move_name == "ultimate" else height.x


func _ready() -> void:
	if _frames == null:
		_frames = SpriteFrames.new()
		_frames.remove_animation(&"default")
		for fighter_id in THEMES:
			_add_animation(StringName(fighter_id), THEMES[fighter_id]["row"])
		_add_animation(&"guard", GUARD_ROW)
	var polyphonic := AudioStreamPolyphonic.new()
	polyphonic.polyphony = 12
	_sound_player.stream = polyphonic
	add_child(_sound_player)
	_rng.randomize()


static func _add_animation(animation: StringName, row: int) -> void:
	_frames.add_animation(animation)
	_frames.set_animation_loop(animation, false)
	# Normalize each animation to one second. Each move changes playback speed.
	_frames.set_animation_speed(animation, float(FRAME_COUNT))
	for frame in FRAME_COUNT:
		var cell := AtlasTexture.new()
		cell.atlas = SHEET
		var origin := Vector2i(frame, row) * FRAME_SIZE
		cell.region = Rect2(Vector2(origin), Vector2(FRAME_SIZE))
		cell.filter_clip = true
		_frames.add_frame(animation, cell)


func play_impact(fighter_id: String, move_name: String, at: Vector2, facing: int, blocked: bool) -> void:
	var theme: Dictionary = THEMES.get(fighter_id, THEMES["kaelen"])
	var move: Dictionary = MOVES[move_name]
	var animation := &"guard" if blocked else StringName(fighter_id)
	if not _frames.has_animation(animation):
		animation = &"kaelen"
	if _active_sprites.size() >= MAX_ACTIVE:
		_release_sprite(_active_sprites[0])

	var spark := AnimatedSprite2D.new()
	spark.sprite_frames = _frames
	spark.position = at
	spark.flip_h = facing < 0
	spark.rotation = _rng.randf_range(-0.18, 0.18) * facing
	var size: float = 0.85 if blocked else move["scale"]
	var duration: float = 0.22 if blocked else move["duration"]
	spark.scale = Vector2.ONE * (size / SHEET_SCALE)
	add_child(spark)
	_active_sprites.append(spark)
	spark.animation_finished.connect(_release_sprite.bind(spark), CONNECT_ONE_SHOT)
	spark.play(animation, 1.0 / duration)
	_play_sound(theme, move, blocked)


func set_paused(paused: bool) -> void:
	_sound_player.stream_paused = paused
	for spark in _active_sprites:
		spark.speed_scale = 0.0 if paused else 1.0


func clear() -> void:
	while not _active_sprites.is_empty():
		_release_sprite(_active_sprites.back())
	_sound_player.stop()


func _release_sprite(spark: AnimatedSprite2D) -> void:
	_active_sprites.erase(spark)
	spark.hide()
	spark.queue_free()


func _play_sound(theme: Dictionary, move: Dictionary, blocked: bool) -> void:
	if not _sound_player.playing:
		_sound_player.play()
	var voices := _sound_player.get_stream_playback() as AudioStreamPlaybackPolyphonic
	if voices == null:
		return
	var pitch := _rng.randf_range(0.96, 1.04)
	if blocked:
		voices.play_stream(GUARD_SOUND, 0.0, -7.0, pitch)
		return
	voices.play_stream(move["sound"], 0.0, -7.0, float(move["pitch"]) * pitch)
	var heavy: bool = move["scale"] > 1.0
	voices.play_stream(theme["sound"], 0.0, -7.5 if heavy else -11.0, pitch * (0.94 if heavy else 1.09))
