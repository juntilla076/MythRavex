class_name CpuOpponent
extends Node
## Computer-controlled player two.
##
## The battle drives this controller once per frame with both fighters' x
## positions, then applies the intent it reads back (`move_dir`, `wants_block`)
## and turns `attack` signals into the same attacks the human can throw. All
## damage, reach, cooldown and animation handling stays in the battle scene, so
## the AI never bypasses the combat rules.
##
## Behaviour: close the distance until it is inside attack range, then punch or
## kick; occasionally guard or back off to reset spacing; always retreat out of
## an overlap so the fighters never cross through each other; and do nothing at
## all once the round stops or the fight is over.
##
## Guarding uses the same hold-back rule as a human: the controller asks for a
## guard, steps away from the opponent, and the shared fighter body decides what
## a raised guard does to damage. There is no separate AI immunity. Guards
## alternate between the standing block and the crouching block, so the
## computer uses both defensive sheets and never squats on a low guard forever.

signal attack(move_name: String)
## Asked for when the CPU decides to spend its one-button combo. The battle
## applies the same sequence, eligibility checks and shared five second
## cooldown it uses for a human, so the AI gets no special privileges.
signal combo

## Stop walking towards the player once this close; it is inside punch range,
## so the CPU fights from a spacing where both fighters can reach.
@export var engage_distance: float = 260.0
## Furthest gap the CPU will punch from. Further out it closes in or kicks.
@export var strike_range: float = 330.0
## Being closer than this counts as an overlap; back away instead of pushing.
@export var personal_space: float = 190.0
## Chance to raise a guard when a human attack comes in, and to guard on its
## own turn. Higher values make a more defensive opponent.
@export var block_chance: float = 0.4
## How long a reaction guard is held; long enough to cover the contact frame of
## the attack that triggered it, short enough to never become a permanent wall.
@export var guard_time_min: float = 0.32
@export var guard_time_max: float = 0.55
## Chance, on an in-range turn, to open with the three-move combo instead of a
## single strike. The battle's own cooldown decides whether it actually runs.
@export var combo_chance: float = 0.25

## Read after update(): -1 / 0 / 1 along the x axis, whether to hold guard, and
## whether that guard is the low (crouching) one.
var move_dir: float = 0.0
var wants_block: bool = false
var wants_crouch: bool = false

var _active := false
var _think_left := 0.0
var _guard_left := 0.0
var _guard_low := false
var _next_guard_low := false
var _retreat_left := 0.0
var _rng := RandomNumberGenerator.new()


func start() -> void:
	if _active:
		return
	_active = true
	_rng.randomize()
	move_dir = 0.0
	wants_block = false
	wants_crouch = false
	_guard_left = 0.0
	_guard_low = false
	_next_guard_low = false
	_retreat_left = 0.0
	_think_left = _rng.randf_range(0.35, 0.7)


func stop() -> void:
	_active = false
	move_dir = 0.0
	wants_block = false
	wants_crouch = false
	_guard_left = 0.0
	_guard_low = false
	_next_guard_low = false
	_retreat_left = 0.0


## Called every frame by the battle. `can_act` is false while the round is
## paused, between rounds or after the match ends, which freezes all intent.
func update(delta: float, self_x: float, opponent_x: float, can_act: bool, minimum_gap: float = 0.0) -> void:
	if not _active:
		return

	move_dir = 0.0
	_guard_left = maxf(0.0, _guard_left - delta)
	wants_block = _guard_left > 0.0
	wants_crouch = wants_block and _guard_low
	if not can_act:
		return

	var to_opponent := signf(opponent_x - self_x)
	var distance := absf(opponent_x - self_x)
	var target_distance := maxf(engage_distance, minimum_gap + 1.0)

	if distance < personal_space:
		_retreat_left = maxf(_retreat_left, 0.28)
	if _retreat_left > 0.0:
		_retreat_left = maxf(0.0, _retreat_left - delta)
		var backwards := -to_opponent
		# Backing into a wall would pin it in the corner forever, so a cornered
		# CPU holds its ground and fights instead of retreating.
		var cornered := (backwards < 0.0 and self_x <= FighterBody.MIN_X + 16.0) \
			or (backwards > 0.0 and self_x >= FighterBody.MAX_X - 16.0)
		if not cornered:
			move_dir = backwards
			return
		_retreat_left = 0.0
	if wants_block:
		# Guarding still walks backwards, exactly like a human holding back, so a
		# blocking CPU gives ground instead of standing frozen. A cornered CPU
		# holds its ground rather than pressing itself into the wall.
		var back := -to_opponent
		var cornered := (back < 0.0 and self_x <= FighterBody.MIN_X + 16.0) \
			or (back > 0.0 and self_x >= FighterBody.MAX_X - 16.0)
		if not cornered:
			move_dir = back
		return

	_think_left = maxf(0.0, _think_left - delta)
	if _think_left > 0.0:
		if distance > target_distance:
			move_dir = to_opponent
		return

	# Think pause is always longer than the shortest attack cooldown, so the CPU
	# cannot mash: it commits to a spacing decision between strikes.
	_think_left = _rng.randf_range(0.55, 1.05)
	if distance > target_distance:
		move_dir = to_opponent
		return
	if distance > maxf(strike_range, minimum_gap + 1.0):
		# Out of punch range: step in, or throw the longer kick to close the gap.
		if distance <= strike_range * 1.3 and _rng.randf() < 0.45:
			attack.emit("kick")
		else:
			move_dir = to_opponent
		return

	# In range: sometimes guard, sometimes reset spacing, sometimes open with
	# the combo, otherwise a single strike. Kicks cover more ground and are
	# picked when the gap is at its widest.
	var roll := _rng.randf()
	var guard_cut := block_chance * 0.35
	if roll < guard_cut:
		_begin_guard(_rng.randf_range(0.3, 0.6))
	elif roll < guard_cut + 0.18:
		_retreat_left = _rng.randf_range(0.25, 0.45)
	elif roll < guard_cut + 0.18 + combo_chance:
		combo.emit()
	else:
		attack.emit("kick" if distance > 290.0 or _rng.randf() < 0.35 else "punch")


## Rolled when a human attack is committed, before its contact frame: a
## successful read raises the guard so the block pose is already up when the
## strike lands. One roll per attack, and only for attacks that could actually
## reach, so the CPU is neither perfect nor permanently turtling.
func watch_attack(in_range: bool) -> void:
	if not _active or not in_range:
		return
	if _guard_left > 0.0:
		return
	if _rng.randf() > block_chance:
		return
	_begin_guard(_rng.randf_range(guard_time_min, guard_time_max))


## Last-moment guard when a hit is already resolving: only true when a guard is
## still up, so damage stays on the shared block path.
func try_block() -> bool:
	if not _active:
		return false
	if _guard_left > 0.0:
		return true
	if _rng.randf() > block_chance * 0.5:
		return false
	_begin_guard(_rng.randf_range(guard_time_min, guard_time_max))
	return true


## Raises the shared guard for `seconds`. Successive guards alternate between
## the standing and the low block, so the low guard only ever lasts as long as
## the guard it belongs to and the computer never stays crouched.
func _begin_guard(seconds: float) -> void:
	_guard_left = seconds
	_guard_low = _next_guard_low
	_next_guard_low = not _next_guard_low
	wants_block = true
	wants_crouch = _guard_low
