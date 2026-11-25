class_name FighterBody
extends RefCounted
## Position state for one fighter: walking, jumping and crouching.
##
## FighterAnimator anchors the sprite at the torso and ground line. Combat
## uses the hurt rectangle, while body spacing uses the art's torso width.
##
## Guarding is a hold-back state: the battle raises `blocking` while the player
## holds the movement key that walks away from the opponent, and the body keeps
## walking backwards (at BLOCK_WALK_SPEED) instead of freezing in place.

const WALK_SPEED := 420.0
## Backward walk while the guard is up. Slower than a normal step so retreating
## behind a guard reads as a defensive shuffle, but never zero: a blocking
## fighter always keeps their backward movement.
const BLOCK_WALK_SPEED := 300.0
const JUMP_VELOCITY := -1050.0
const GRAVITY := 3000.0
const GROUND_Y := 980.0
const MIN_X := 240.0
const MAX_X := 1680.0
const CROUCH_SCALE := 0.85
## Side swaps only happen outside this dead zone, so two fighters whose x is
## nearly equal do not mirror back and forth every frame.
const FACING_TOLERANCE := 24.0
## Torso width as a fraction of the displayed sprite height. Every fighter is
## drawn 620 px tall, so this gives the combat hurtbox a width of ~186 px.
const TORSO_WIDTH_RATIO := 0.30
const MIN_CENTER_GAP := FighterAnimator.TARGET_FIGURE_HEIGHT * TORSO_WIDTH_RATIO + 40.0
const BODY_MARGIN := 20.0
## Being hit shoves the fighter back and leaves them open for a moment. The
## shove decays with friction, and the lean / flash fade out with the stun.
const KNOCKBACK_FRICTION := 2400.0
const HURT_LEAN := 0.17
const HURT_FLASH := Color(1.0, 0.42, 0.38)

var x: float
## +1 faces right, -1 faces left. Only the opponent's side sets it; movement
## keys never do, so walking backwards keeps the guard towards the enemy.
var facing := 1
## Original artwork orientation of this fighter's sheets.
var _native_faces_right := true
var jump_offset: float = 0.0
var velocity_y: float = 0.0
var crouching: bool = false
## Guard is up: holding backward, or still inside a block stun.
var blocking: bool = false
## How long the guard keeps a caught hit from turning into a flinch.
var block_stun_left: float = 0.0
var block_stun_crouch: bool = false
## True from a knockout until the next round puts the fighter back up.
var downed: bool = false
## Set by the battle once it knows this fighter has a real crouch sheet, so the
## crouch pose is not squashed a second time by CROUCH_SCALE.
var crouch_sheet: bool = false
## A heavy strike plays the knockback sheet instead of the short flinch.
var stun_heavy: bool = false

var _view: TextureRect
var _animator: FighterAnimator
var _knockback_speed := 0.0
var _knockback_dir := 0.0
var _hurt_left := 0.0
var _hurt_total := 0.0


func _init(view: TextureRect, start_x: float, animator: FighterAnimator = null, faces_right: bool = true) -> void:
	_view = view
	_animator = animator
	_native_faces_right = faces_right
	x = start_x
	_apply_visual(x)


func is_airborne() -> bool:
	return jump_offset < 0.0


func is_stunned() -> bool:
	return _hurt_left > 0.0


func is_block_stunned() -> bool:
	return block_stun_left > 0.0


## True while a guard pose should be shown: holding backward, or finishing the
## short block stun of an absorbed hit.
func is_guarding() -> bool:
	return not downed and (blocking or block_stun_left > 0.0)


## Low guard wins while crouched, including the crouch the guard was caught in.
func guard_low() -> bool:
	return crouching or (block_stun_left > 0.0 and block_stun_crouch)


## Where the sprite of this fighter is drawn right now, in screen pixels. A
## skill's effect sheet is pinned to this rectangle so both line up exactly.
func sprite_rect() -> Rect2:
	return Rect2(_view.position, _view.size)


func sprite_flipped() -> bool:
	return _view.flip_h


func sprite_scale() -> Vector2:
	return _view.scale


## Box an opponent's attack has to reach: the torso, standing on the ground
## line. Height shrinks while crouching, so a crouch really does duck.
func hurt_rect() -> Rect2:
	var height := _view.size.y * (0.72 if crouching else 0.92)
	var width := maxf(96.0, _view.size.y * TORSO_WIDTH_RATIO)
	var bottom := GROUND_Y + jump_offset
	return Rect2(x - width * 0.5, bottom - height, width, height)


## Minimum centre distance with both fighters facing each other.
func separation_from(other: FighterBody) -> float:
	return maxf(MIN_CENTER_GAP, _front_radius() + other._front_radius() + BODY_MARGIN)


func _front_radius() -> float:
	if _animator == null:
		return 0.0
	# When mirrored, the same edge of the original art stays at the front.
	return _animator.torso_radii.y if _native_faces_right else _animator.torso_radii.x


## Puts the fighter back the way they stand when a round begins: starting spot,
## on the floor, no stun, no shove, no crouch, no guard.
func reset_for_round(start_x: float, opponent_x: float) -> void:
	x = clampf(start_x, MIN_X, MAX_X)
	jump_offset = 0.0
	velocity_y = 0.0
	crouching = false
	blocking = false
	block_stun_left = 0.0
	block_stun_crouch = false
	downed = false
	_knockback_speed = 0.0
	_knockback_dir = 0.0
	_hurt_left = 0.0
	_hurt_total = 0.0
	stun_heavy = false
	_view.rotation = 0.0
	_view.modulate = Color.WHITE
	_apply_visual(opponent_x)


## Knocked out: stops leaning and lets the knockdown clip take over.
func knock_down() -> void:
	downed = true
	_hurt_left = 0.0
	stun_heavy = false
	blocking = false
	block_stun_left = 0.0
	block_stun_crouch = false


func revive() -> void:
	downed = false


## Shoves the fighter along direction (1 = right) and holds them in hit stun.
func apply_hit(force: float, direction: float, stun: float, heavy: bool = false) -> void:
	_knockback_speed = force
	_knockback_dir = direction
	_hurt_left = stun
	_hurt_total = stun
	stun_heavy = heavy


## A caught hit: the guard stays up through a short block stun, the fighter only
## slides back a little and never flinches, leans or gets knocked down.
func apply_block_hit(force: float, direction: float, stun: float) -> void:
	block_stun_crouch = crouching
	block_stun_left = stun
	blocking = true
	_knockback_speed = force
	_knockback_dir = direction


func step(delta: float, move_dir: float, jump: bool, crouch: bool, block: bool) -> void:
	var grounded := not is_airborne() and not downed
	# Guard only exists on the ground, outside hit stun and outside a knockout.
	blocking = block and grounded and not is_stunned()
	# A guard that just caught a hit keeps the pose up until the block stun
	# ends, even if backward is released for that instant.
	if block_stun_left > 0.0:
		blocking = grounded
		block_stun_left = maxf(0.0, block_stun_left - delta)
		if block_stun_left <= 0.0:
			block_stun_crouch = false
	crouching = (crouch and grounded) or (block_stun_left > 0.0 and block_stun_crouch)

	if _knockback_speed > 0.0:
		_knockback_speed = maxf(0.0, _knockback_speed - KNOCKBACK_FRICTION * delta)
		x = clampf(x + _knockback_dir * _knockback_speed * delta, MIN_X, MAX_X)

	if _hurt_left > 0.0:
		_hurt_left = maxf(0.0, _hurt_left - delta)
		if _hurt_left <= 0.0:
			stun_heavy = false

	# Holding backward still walks: a guarded fighter steps back instead of
	# being pinned in place, just at the slower guard speed.
	if not crouching:
		var speed := BLOCK_WALK_SPEED if blocking else WALK_SPEED
		x = clampf(x + move_dir * speed * delta, MIN_X, MAX_X)

	if jump and not is_airborne() and not crouching:
		velocity_y = JUMP_VELOCITY

	if is_airborne() or velocity_y < 0.0:
		velocity_y += GRAVITY * delta
		jump_offset += velocity_y * delta
		if jump_offset >= 0.0:
			jump_offset = 0.0
			velocity_y = 0.0


## Update the sprite once both fighters' positions have been resolved.
func update_facing_direction(opponent_x: float) -> void:
	_apply_visual(opponent_x)


func _apply_visual(opponent_x: float) -> void:
	# Only the opponent's side turns a fighter; the movement keys never do, so
	# walking backwards keeps the guard towards the enemy. A near-tie keeps the
	# last facing instead of flipping, which stops close-range mirror jitter.
	var delta := opponent_x - x
	if absf(delta) > FACING_TOLERANCE:
		facing = 1 if delta > 0.0 else -1
	# The art keeps its own orientation (Player 1 sheets are drawn facing right,
	# Player 2 sheets facing left), so the sprite is mirrored only when the
	# wanted direction is not the direction the artwork already points.
	_view.flip_h = (facing > 0) != _native_faces_right
	var size := _view.size
	var anchor := size * 0.5
	if _animator != null:
		anchor = _animator.anchor
	if _view.flip_h:
		anchor.x = size.x - anchor.x
	_view.pivot_offset = anchor
	_view.position = Vector2(x, GROUND_Y + jump_offset) - anchor
	if crouching:
		# A real crouch sheet already has the lowered pose; the squash is only
		# the fallback for a fighter with no crouch art.
		_view.scale = Vector2.ONE if crouch_sheet else Vector2(1.0, CROUCH_SCALE)
	else:
		_view.scale = Vector2.ONE

	if downed:
		_view.rotation = 0.0
		_view.modulate = Color.WHITE
		return

	# Hit reaction: rock backwards around the feet and flash, both fading out
	# with the stun so the fighter settles back into their stance.
	var phase := clampf(_hurt_left / maxf(_hurt_total, 0.001), 0.0, 1.0)
	_view.rotation = _knockback_dir * HURT_LEAN * phase
	_view.modulate = Color.WHITE.lerp(HURT_FLASH, phase * 0.85)
