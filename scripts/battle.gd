extends Control
## Battle screen: fighters, HUD and match flow.
##
## Guarding is hold-back: the movement key that walks away from the opponent
## raises the block, and that same key keeps walking the fighter backwards.
## Because facing follows the opponent, the guard key flips automatically when
## the fighters swap sides. Crouch + backward is the low guard.
##
## The one-button combo plays three existing moves back to back from a single
## press of H (P1) or Num 6 (P2), then recharges for five seconds. Every step
## is an ordinary move from MOVES, so reach, power, animation, hit resolution
## and blocking are the same rules a single punch or kick uses.
##
## Each fighter also owns a Special and an Ultimate move. Both are ordinary
## entries in the shared move table (power, reach, recovery, hit resolution and
## guard), so a skill follows exactly the same rules as a punch, in both modes.
## One physical press plays one skill; the key has to be released first, so
## holding it never repeats the move.
##
## P1  A / D move, W jump, S crouch, F punch, G kick, H combo,
##     J special, K ultimate
## P2  arrows move / jump / crouch, Num 4 / 5 punch / kick, Num 6 combo,
##     Num 8 special, Num 9 ultimate
## ESC pause, R restart match, F2 debug overlay, BACKSPACE back to the main menu.

const MAIN_MENU := "res://scenes/main_menu.tscn"
const CHARACTER_SELECT := "res://scenes/character_select.tscn"
const DEFAULT_P1 := "kaelen"
const DEFAULT_P2 := "raze"

const P1_ACCENT := Color(0.208, 0.851, 1.0)
const P2_ACCENT := Color(1.0, 0.62, 0.247)
const PIP_EMPTY := Color(1, 1, 1, 0.16)

## power feeds the stats formula, reach is range in pixels, cooldown_ms is
## the recovery before that player can attack again.
const MOVES := {
	"punch": {"power": 26.0, "reach": 350.0, "cooldown_ms": 350, "shape": "forward", "active": 0.45, "contact": 0.56},
	"kick": {"power": 34.0, "reach": 400.0, "cooldown_ms": 500, "shape": "forward", "active": 0.45, "contact": 0.56},
}
## Every fighter's own Special and Ultimate. `shape` picks the hitbox: a forward
## band in front of the fighter, or a burst centred on the opponent. `active`
## is the fraction of the clip where the strike lands, matched to the drawn
## impact frame. `cooldown_ms` is the recovery shared with every other attack,
## so a skill never adds a second attack rule of its own.
const SKILLS := {
	"kaelen": {
		"special": {"name": "Azure Palm", "power": 48.0, "reach": 400.0, "shape": "forward", "active": 0.50, "contact": 0.56, "cooldown_ms": 900},
		"ultimate": {"name": "Azure Breaker", "power": 70.0, "reach": 600.0, "shape": "forward", "active": 0.571, "contact": 0.58, "cooldown_ms": 1600},
	},
	"kurogane": {
		"special": {"name": "Crimson Draw", "power": 48.0, "reach": 400.0, "shape": "forward", "active": 0.50, "contact": 0.56, "cooldown_ms": 900},
		"ultimate": {"name": "Crimson Execution", "power": 70.0, "reach": 470.0, "shape": "forward", "active": 0.571, "contact": 0.56, "cooldown_ms": 1600},
	},
	"nyx": {
		"special": {"name": "Shadow Feint", "power": 48.0, "reach": 400.0, "shape": "forward", "active": 0.50, "contact": 0.56, "cooldown_ms": 900},
		"ultimate": {"name": "Nightfall", "power": 70.0, "reach": 560.0, "shape": "area", "active": 0.571, "contact": 0.58, "cooldown_ms": 1600},
	},
	"seraphine": {
		"special": {"name": "Frost Lance", "power": 48.0, "reach": 560.0, "shape": "forward", "active": 0.50, "contact": 0.56, "cooldown_ms": 900},
		"ultimate": {"name": "Whiteout Blizzard", "power": 70.0, "reach": 560.0, "shape": "area", "active": 0.571, "contact": 0.58, "cooldown_ms": 1600},
	},
	"zephyr": {
		"special": {"name": "Sand Cutter", "power": 48.0, "reach": 560.0, "shape": "forward", "active": 0.50, "contact": 0.56, "cooldown_ms": 900},
		"ultimate": {"name": "Dune Cyclone", "power": 70.0, "reach": 560.0, "shape": "area", "active": 0.571, "contact": 0.58, "cooldown_ms": 1600},
	},
	"axiom": {
		"special": {"name": "Pulse Shot", "power": 48.0, "reach": 560.0, "shape": "forward", "active": 0.50, "contact": 0.56, "cooldown_ms": 900},
		"ultimate": {"name": "Protocol Override", "power": 70.0, "reach": 560.0, "shape": "area", "active": 0.571, "contact": 0.58, "cooldown_ms": 1600},
	},
	"brakka": {
		"special": {"name": "Ember Knuckle", "power": 48.0, "reach": 400.0, "shape": "forward", "active": 0.50, "contact": 0.56, "cooldown_ms": 900},
		"ultimate": {"name": "Forge Quake", "power": 70.0, "reach": 520.0, "shape": "area", "active": 0.571, "contact": 0.58, "cooldown_ms": 1600},
	},
	"raze": {
		"special": {"name": "Flame Burst", "power": 48.0, "reach": 400.0, "shape": "forward", "active": 0.50, "contact": 0.56, "cooldown_ms": 900},
		"ultimate": {"name": "Inferno Eruption", "power": 70.0, "reach": 520.0, "shape": "area", "active": 0.571, "contact": 0.58, "cooldown_ms": 1600},
	},
	"vek": {
		"special": {"name": "Gear Bash", "power": 48.0, "reach": 400.0, "shape": "forward", "active": 0.50, "contact": 0.56, "cooldown_ms": 900},
		"ultimate": {"name": "Iron Citadel", "power": 70.0, "reach": 520.0, "shape": "area", "active": 0.571, "contact": 0.58, "cooldown_ms": 1600},
	},
	"volt": {
		"special": {"name": "Arc Jab", "power": 48.0, "reach": 400.0, "shape": "forward", "active": 0.50, "contact": 0.56, "cooldown_ms": 900},
		"ultimate": {"name": "Volt Overload", "power": 70.0, "reach": 620.0, "shape": "forward", "active": 0.571, "contact": 0.58, "cooldown_ms": 1600},
	},
}
## Radius of an area-based strike, measured around the opponent's hurtbox.
const AREA_RADIUS := 230.0
## Point inside an attack clip where the strike actually connects, as a
## fraction of the sheet's frames. Damage is applied on that contact frame and
## never on the button press, so whiffs and late hits read correctly.
const ATTACK_ACTIVE_PROGRESS := 0.45
const BLOCK_DAMAGE_RATIO := 0.25
## Hit reaction per move: shove distance speed and stun time, both scaled by
## the move's power. A blocked hit only nudges the defender and never flinches
## them, so the guard pose survives the hit.
const KNOCKBACK_BASE := 520.0
const KNOCKBACK_PER_POWER := 6.0
const STUN_BASE := 0.18
const STUN_PER_POWER := 0.002
const BLOCK_KNOCKBACK_RATIO := 0.3
const BLOCK_STUN := 0.12
## One-button combo: a single press plays these moves back to back. Each entry
## names a move in MOVES, so the sequence adds no new damage, reach or
## animation rules of its own.
const COMBO_SEQUENCE := ["punch", "punch", "kick"]
## Per-character sequences can be added here later, keyed by fighter id.
## Anything absent uses the shared COMBO_SEQUENCE.
const CHARACTER_COMBOS := {}
## Seconds between the end (or interruption) of one combo and the next.
const COMBO_COOLDOWN := 5.0
## How long the final hit count stays on the indicator after the sequence ends.
const COMBO_RESULT_HOLD := 1.2
## Round start marks, one per player. Both fighters return here each round.
const P1_START_X := 430.0
const P2_START_X := 1490.0

@onready var _flow: MatchFlow = $MatchFlow
@onready var _cpu: CpuOpponent = $CpuOpponent
@onready var _impacts: CombatImpact = $CombatImpact
@onready var _skill_fx: SkillVfx = $SkillVfx
@onready var _background: TextureRect = %Background
@onready var _p1_fighter: TextureRect = %P1Fighter
@onready var _p2_fighter: TextureRect = %P2Fighter
@onready var _p1_name: Label = %P1Name
@onready var _p2_name: Label = %P2Name
@onready var _p1_fill: ColorRect = %P1Fill
@onready var _p2_fill: ColorRect = %P2Fill
@onready var _p1_combo_label: Label = %P1ComboLabel
@onready var _p1_combo_fill: ColorRect = %P1ComboFill
@onready var _p2_combo_label: Label = %P2ComboLabel
@onready var _p2_combo_fill: ColorRect = %P2ComboFill
@onready var _p1_round_pips: HBoxContainer = %P1RoundPips
@onready var _p2_round_pips: HBoxContainer = %P2RoundPips
@onready var _round_label: Label = %RoundLabel
@onready var _match_label: Label = %MatchLabel
@onready var _announcement: Label = %Announcement
@onready var _end_hint: Label = %EndHint
@onready var _control_hint: Label = %ControlHint
@onready var _pause_overlay: Control = %PauseOverlay
@onready var _results_overlay: Control = %ResultsOverlay
@onready var _result_title: Label = %ResultTitle
@onready var _result_score: Label = %ResultScore
@onready var _rematch_button: Button = %RematchButton
@onready var _results_select_button: Button = %ResultsSelectButton
@onready var _results_menu_button: Button = %ResultsMenuButton

var _fighter_ids: Array[String] = [DEFAULT_P1, DEFAULT_P2]
var _bodies: Array[FighterBody] = []
var _animators: Array[FighterAnimator] = []
## Attack clip currently playing for each fighter, empty when free to move.
var _action: Array[String] = ["", ""]
var _round_pips: Array = []
var _last_attack_ms: Array[int] = [-100000, -100000]
var _can_fight := false
var _paused := false
var _announce_tween: Tween
var _match_winner := -1
var _results_open := false
## True for a fighter who has been knocked out this round.
var _downed: Array[bool] = [false, false]
## Attack that has started but whose contact frame has not landed yet.
var _pending_move: Array[String] = ["", ""]
## Optional overlay (F2) showing hurtboxes, the pending hitbox, facing and
## animation state. Hidden during normal play.
var _debug_layer: Control
var _debug_visible := false
## Combo state per fighter. `_combo_step` is 0 when no combo is running, and
## otherwise the number of the move currently playing (1-based).
var _combo_step: Array[int] = [0, 0]
## Confirmed clean hits landed by the running combo, for the 1/2/3 HIT readout.
var _combo_hits: Array[int] = [0, 0]
## Seconds left before that fighter may start another combo. Independent.
var _combo_cd: Array[float] = [0.0, 0.0]
## How long the finished combo's hit count is still shown.
var _combo_result_left: Array[float] = [0.0, 0.0]
## True while the combo key is physically held, so holding it is still one press.
var _combo_held: Array[bool] = [false, false]
## True while a skill key is physically held, so holding it is still one press.
var _skill_held: Array = [
	{"special": false, "ultimate": false},
	{"special": false, "ultimate": false},
]
var _combo_labels: Array[Label] = []
var _combo_fills: Array[ColorRect] = []


func _ready() -> void:
	_setup_fighters()
	_setup_stage()
	_setup_cpu()
	_animators = [
		FighterAnimator.new(_p1_fighter, _fighter_ids[0]),
		FighterAnimator.new(_p2_fighter, _fighter_ids[1]),
	]
	_bodies = [
		FighterBody.new(_p1_fighter, P1_START_X, _animators[0], FighterRoster.faces_right(_fighter_ids[0])),
		FighterBody.new(_p2_fighter, P2_START_X, _animators[1], FighterRoster.faces_right(_fighter_ids[1])),
	]
	# Fighters with crouch art keep their pose unsquashed.
	for i in 2:
		_bodies[i].crouch_sheet = _animators[i].has_clip("crouch")
	_face_each_other()
	_build_pips()
	_combo_labels = [_p1_combo_label, _p2_combo_label]
	_combo_fills = [_p1_combo_fill, _p2_combo_fill]
	_update_combo_hud()
	_end_hint.visible = false
	_pause_overlay.visible = false
	_results_overlay.visible = false
	_setup_debug_layer()
	_rematch_button.pressed.connect(_on_rematch_pressed)
	_results_select_button.pressed.connect(_on_results_select_pressed)
	_results_menu_button.pressed.connect(_on_results_menu_pressed)

	_flow.round_started.connect(_on_round_started)
	_flow.round_finished.connect(_on_round_finished)
	_flow.match_finished.connect(_on_match_finished)
	_flow.start_match()


func _process(delta: float) -> void:
	# Skill keys release-latch. Polling the release covers pause, KO and round
	# transitions, so a key held through a stop can never fire twice.
	for i in 2:
		for slot in _skill_held[i]:
			var action := "%s_%s" % ["p1" if i == MatchFlow.PLAYER_ONE else "p2", slot]
			if not Input.is_action_pressed(action):
				_skill_held[i][slot] = false

	if _bodies.is_empty() or _paused:
		return

	var p1 := _bodies[0]
	var p2 := _bodies[1]
	var active := _can_fight and not _flow.match_over

	# The combo cooldown is per fighter and only advances while the battle is
	# running, so a pause freezes it instead of draining it.
	for i in 2:
		_combo_cd[i] = maxf(0.0, _combo_cd[i] - delta)
		if _combo_result_left[i] > 0.0:
			_combo_result_left[i] = maxf(0.0, _combo_result_left[i] - delta)
			if _combo_result_left[i] <= 0.0:
				_combo_hits[i] = 0

	var p1_dir := 0.0
	var p1_jump := false
	var p1_crouch := false
	var p1_block := false
	var p2_dir := 0.0
	var p2_jump := false
	var p2_crouch := false
	var p2_block := false

	if active:
		# A fighter in hit stun cannot move, jump, crouch, block or attack.
		if not p1.is_stunned():
			p1_dir = Input.get_axis("p1_left", "p1_right")
			p1_jump = Input.is_action_just_pressed("p1_jump")
			p1_crouch = Input.is_action_pressed("p1_crouch")
			# Walk away from the opponent and the guard comes up. The facing is
			# this fighter's own, so holding A guards while facing right and
			# holding D guards after a side swap.
			p1_block = _is_holding_back(p1_dir, p1.facing)
		if MatchConfig.cpu_opponent:
			# The controller decides this frame's intent; the battle applies it
			# through the same movement and attack paths the human uses.
			_cpu.update(delta, p2.x, p1.x, active, p1.separation_from(p2))
			p2_dir = _cpu.move_dir
			p2_block = _cpu.wants_block
			# Low guard: the controller asks for the crouch that belongs to the
			# guard it is holding, and the battle feeds it through the same body
			# state a human crouch uses, so both share one defensive system.
			p2_crouch = _cpu.wants_crouch
			if p2.is_stunned():
				p2_dir = 0.0
				p2_block = false
				p2_crouch = false
		elif not p2.is_stunned():
			p2_dir = Input.get_axis("p2_left", "p2_right")
			p2_jump = Input.is_action_just_pressed("p2_jump")
			p2_crouch = Input.is_action_pressed("p2_crouch")
			p2_block = _is_holding_back(p2_dir, p2.facing)

	# An attack clip owns the body until its recovery frame, so a punch cannot
	# be cancelled into a walk and the two states never overlap.
	if _is_attacking(0):
		p1_dir = 0.0
		p1_jump = false
		p1_crouch = false
		p1_block = false
	if _is_attacking(1):
		p2_dir = 0.0
		p2_jump = false
		p2_crouch = false
		p2_block = false

	var p1_start := p1.x
	var p2_start := p2.x
	var gap := p1.separation_from(p2)
	p1.step(delta, p1_dir, p1_jump, p1_crouch, p1_block)
	p2.step(delta, p2_dir, p2_jump, p2_crouch, p2_block)
	_resolve_body_spacing(p1_start, p2_start, gap)

	# A fighter pressed against the opponent settles into their stance. A
	# switch to a wider pose can also need extra room before drawing the frame.
	_animate(0, active and (p1.x - p1_start) * p1_dir > 0.01, delta)
	_animate(1, active and (p2.x - p2_start) * p2_dir > 0.01, delta)
	var pose_gap := p1.separation_from(p2)
	if pose_gap > gap:
		_resolve_body_spacing(p1_start, p2_start, pose_gap)
	_face_each_other()
	_advance_attack(0)
	_advance_attack(1)
	_update_combo_hud()
	if _debug_layer != null and _debug_layer.visible:
		_debug_layer.queue_redraw()


## One pass that turns both fighters towards each other. Each body keeps its
## own facing state, so this is the only place combat orientation is decided.
func _face_each_other() -> void:
	if _bodies.size() < 2:
		return
	_bodies[0].update_facing_direction(_bodies[1].x)
	_bodies[1].update_facing_direction(_bodies[0].x)


## The movement key that walks away from the opponent is the guard key. It is
## read against the live facing, never against a fixed key, so both fighters
## keep the same keys for backward movement and for guarding after a swap.
func _is_holding_back(dir: float, facing: int) -> bool:
	return absf(dir) > 0.05 and signf(dir) != float(facing)


## True while an attack clip is still playing for that fighter.
func _is_attacking(player: int) -> bool:
	return _action[player] != ""


## Resolve both attempted steps together. When the bodies share height, use
## their sides at the start of the step so they cannot pass through each other.
func _resolve_body_spacing(p1_start: float, p2_start: float, gap: float) -> void:
	var p1 := _bodies[0]
	var p2 := _bodies[1]
	var p1_hurt := p1.hurt_rect()
	var p2_hurt := p2.hurt_rect()
	if p1_hurt.end.y <= p2_hurt.position.y or p2_hurt.end.y <= p1_hurt.position.y:
		return
	var p1_is_left := p1_start < p2_start or (p1_start == p2_start and p1.facing > 0)
	var left := p1 if p1_is_left else p2
	var right := p2 if p1_is_left else p1
	var overlap := gap - (right.x - left.x)
	if overlap <= 0.0:
		return

	# Remove only movement towards the other fighter first. This lets a player
	# retreat freely and keeps a held direction from pushing a stationary rival.
	var left_advance := maxf(0.0, left.x - minf(p1_start, p2_start))
	var right_advance := maxf(0.0, maxf(p1_start, p2_start) - right.x)
	var closing := left_advance + right_advance
	if closing > 0.0:
		var blocked_fraction := minf(1.0, overlap / closing)
		left.x -= left_advance * blocked_fraction
		right.x += right_advance * blocked_fraction

	# Existing overlap can come from a wider pose or a landing. Clamp the pair
	# to the stage as one unit so a wall never leaves half the overlap unresolved.
	if right.x - left.x < gap:
		left.x = clampf((left.x + right.x - gap) * 0.5, FighterBody.MIN_X, FighterBody.MAX_X - gap)
		right.x = left.x + gap


## Attacks play their sheet once and take priority over the movement clips.
func _animate(player: int, moving: bool, delta: float) -> void:
	var animator := _animators[player]
	if not animator.is_ready():
		return
	animator.step(delta)

	# A knocked out fighter stays down on the last frame of the fall.
	if _downed[player]:
		_skill_fx.stop(player)
		if animator.has_clip("knockdown") and animator.current() != "knockdown":
			animator.attack("knockdown")
		return

	if _action[player] != "":
		if animator.current() != _action[player]:
			animator.attack(_action[player])
			return
		if not animator.finished():
			return
		_action[player] = ""
		_skill_fx.stop(player)
		# A running combo chains straight into its next move on the frame the
		# previous clip ends, so the three strikes read as one sequence and only
		# one clip is ever on screen.
		if _combo_step[player] > 0:
			_start_combo_step(player, _combo_step[player])
			return
	var body := _bodies[player]
	# Heavy strikes use the full knockback sheet; light hits use the flinch.
	if body.is_stunned():
		var clip := "knockback" if body.stun_heavy else "hurt"
		if not animator.has_clip(clip):
			clip = "hurt"
		if animator.has_clip(clip):
			if animator.current() != clip:
				animator.attack(clip)
			return
	# Guard poses: the block sheets are short stance sequences, so they play
	# their transition frames once and hold the last guarding frame. Starting
	# only on a clip change means the pose is never restarted each frame and the
	# standing and low guards can never run at the same time.
	if body.is_guarding():
		var guard := "crouch_block" if body.guard_low() else "block"
		if not animator.has_clip(guard):
			guard = "block" if animator.has_clip("block") else ""
		if guard != "":
			if animator.current() != guard:
				animator.attack(guard)
			return
	if body.crouching and animator.has_clip("crouch"):
		animator.hold("crouch", 0)
	elif body.is_airborne():
		animator.play("jump")
	elif moving:
		animator.play("walk")
	elif animator.has_clip("idle"):
		animator.play("idle")
	else:
		animator.hold("walk", 0)


func _unhandled_input(event: InputEvent) -> void:
	# While the results panel is up its buttons own the keyboard; only the
	# universal back key still leaves for the main menu.
	if _results_open:
		if event.is_action_pressed("menu_back"):
			_on_results_menu_pressed()
		return

	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2:
		_debug_visible = not _debug_visible
		_debug_layer.visible = _debug_visible
		return

	if _flow.match_over:
		return

	if event.is_action_pressed("pause"):
		_toggle_pause()
		return

	if event.is_action_pressed("restart_match"):
		get_tree().reload_current_scene()
		return

	if _paused:
		if event.is_action_pressed("menu_back"):
			get_tree().change_scene_to_file(MAIN_MENU)
		return

	# Combo keys are latched on the physical press: an echoed key repeat is not
	# a new press, and the key has to be released before it can start another
	# sequence, so holding it never re-triggers the combo.
	var p1_combo := _combo_pressed(event, "p1_combo", MatchFlow.PLAYER_ONE)
	var p2_combo := _combo_pressed(event, "p2_combo", MatchFlow.PLAYER_TWO)

	if not _can_fight:
		return

	if event.is_action_pressed("p1_punch"):
		_try_attack(MatchFlow.PLAYER_ONE, "punch")
	if event.is_action_pressed("p1_kick"):
		_try_attack(MatchFlow.PLAYER_ONE, "kick")
	if _skill_pressed(event, "p1_special", MatchFlow.PLAYER_ONE, "special"):
		_try_attack(MatchFlow.PLAYER_ONE, "special")
	if _skill_pressed(event, "p1_ultimate", MatchFlow.PLAYER_ONE, "ultimate"):
		_try_attack(MatchFlow.PLAYER_ONE, "ultimate")
	if p1_combo:
		_try_start_combo(MatchFlow.PLAYER_ONE)

	if MatchConfig.cpu_opponent:
		return

	if event.is_action_pressed("p2_punch"):
		_try_attack(MatchFlow.PLAYER_TWO, "punch")
	if event.is_action_pressed("p2_kick"):
		_try_attack(MatchFlow.PLAYER_TWO, "kick")
	if _skill_pressed(event, "p2_special", MatchFlow.PLAYER_TWO, "special"):
		_try_attack(MatchFlow.PLAYER_TWO, "special")
	if _skill_pressed(event, "p2_ultimate", MatchFlow.PLAYER_TWO, "ultimate"):
		_try_attack(MatchFlow.PLAYER_TWO, "ultimate")
	if p2_combo:
		_try_start_combo(MatchFlow.PLAYER_TWO)


## Raw damage, already resolved against stats.
func apply_damage(player: int, amount: float) -> void:
	if not _can_fight or _paused or _flow.match_over:
		return
	_flow.apply_damage(player, amount)
	_update_health()


func _toggle_pause() -> void:
	_paused = not _paused
	_pause_overlay.visible = _paused
	_impacts.set_paused(_paused)
	_skill_fx.set_paused(_paused)
	if _paused:
		_cpu.stop()
	elif _can_fight and MatchConfig.cpu_opponent:
		_cpu.start()


func _try_attack(player: int, move_name: String) -> void:
	if not _can_fight or _paused or _flow.match_over:
		return
	if _bodies[player].is_stunned() or _bodies[player].downed:
		return
	# One attack at a time: the clip's recovery is part of the move.
	if _is_attacking(player):
		return
	var move := _move_data(player, move_name)
	var now := Time.get_ticks_msec()
	if now - _last_attack_ms[player] < int(move["cooldown_ms"]):
		return
	_last_attack_ms[player] = now
	# The computer reads the committed attack at its first frame, which is what
	# lets it raise the same hold-back guard a human would.
	if MatchConfig.cpu_opponent and player == MatchFlow.PLAYER_ONE:
		_cpu.watch_attack(absf(_bodies[1].x - _bodies[0].x) <= float(move["reach"]))
	_begin_move(player, move_name)


## Move definition for one fighter: the shared punch/kick table, or that
## fighter's own Special / Ultimate entry.
func _move_data(player: int, move_name: String) -> Dictionary:
	if move_name == "special" or move_name == "ultimate":
		var skills: Dictionary = SKILLS.get(_fighter_ids[player], {})
		if skills.has(move_name):
			return skills[move_name]
		return {"power": 48.0, "reach": 470.0, "shape": "forward", "active": 0.50, "contact": 0.56, "cooldown_ms": 900}
	return MOVES[move_name]


## Clip that plays for a move. Punch and kick keep their existing artwork; the
## skills use their own sheets, and a fighter without one falls back to the
## existing strike art instead of freezing in place.
func _move_clip(player: int, move_name: String) -> String:
	match move_name:
		"special":
			if _animators.size() > player and _animators[player].has_clip("skill_special"):
				return "skill_special"
			return "punch"
		"ultimate":
			if _animators.size() > player and _animators[player].has_clip("skill_ultimate"):
				return "skill_ultimate"
			return "kick"
		"kick":
			return "kick"
		_:
			return "punch"


## Starts one move: its clip, and the contact frame that resolves the strike.
## Shared by a single button press and by each step of a combo, so both use the
## same move table, reach, power, animation and hit resolution.
func _begin_move(player: int, move_name: String) -> void:
	_action[player] = _move_clip(player, move_name)
	# The strike itself is resolved on the sheet's contact frame, not here.
	_pending_move[player] = move_name
	# Starting the clip here (rather than on the next animation pass) is what
	# lets a combo restart the same sheet, punch into punch, without a frame of
	# the finished clip leaking through.
	if _animators.size() > player and _animators[player].is_ready():
		_animators[player].attack(_action[player])
	# A skill brings its own effect strip, drawn over the fighter for exactly as
	# long as the move's clip runs. Punches and kicks have no effect layer.
	if move_name == "special" or move_name == "ultimate":
		if _bodies.size() > player:
			_skill_fx.play(player, _fighter_ids[player], move_name, _bodies[player], _animators[player])
	else:
		_skill_fx.stop(player)


## One button press starts the whole three-move sequence. Only a fresh press
## while the cooldown is up can do it; an attack, stun or guard already in
## progress blocks it exactly like a single punch would.
func _try_start_combo(player: int) -> void:
	if not _can_fight or _paused or _flow.match_over:
		return
	if _combo_step[player] > 0 or _combo_cd[player] > 0.0:
		return
	var body := _bodies[player]
	if body.is_stunned() or body.downed:
		return
	if _is_attacking(player):
		return
	_combo_hits[player] = 0
	_combo_result_left[player] = 0.0
	_start_combo_step(player, 0)


## Plays one step of the sequence. Called on the press for the first move and
## from _animate() the moment the previous clip ends for the next ones.
func _start_combo_step(player: int, index: int) -> void:
	var sequence := _combo_sequence(player)
	if index >= sequence.size():
		_finish_combo(player)
		return
	_combo_step[player] = index + 1
	# A combo strike counts as the fighter's last attack, so the normal move
	# recovery still applies once the sequence is over.
	_last_attack_ms[player] = Time.get_ticks_msec()
	_begin_move(player, String(sequence[index]))


## Sequence finished: the cooldown starts, the last hit count lingers for a
## moment, and the fighter returns to the ordinary state machine.
func _finish_combo(player: int) -> void:
	_combo_step[player] = 0
	_action[player] = ""
	_pending_move[player] = ""
	_combo_cd[player] = COMBO_COOLDOWN
	_combo_result_left[player] = COMBO_RESULT_HOLD if _combo_hits[player] > 0 else 0.0


## Struck during a combo: the rest of the sequence is dropped and the full
## cooldown applies, so an interrupted combo cannot be immediately retried.
func _interrupt_combo(player: int) -> void:
	if _combo_step[player] <= 0:
		return
	_combo_step[player] = 0
	_combo_hits[player] = 0
	_combo_result_left[player] = 0.0
	_combo_cd[player] = COMBO_COOLDOWN


## Moves this fighter's combo plays. A per-character entry in CHARACTER_COMBOS
## overrides the shared sequence; the default needs no per-fighter code.
func _combo_sequence(player: int) -> Array:
	var custom: Array = CHARACTER_COMBOS.get(_fighter_ids[player], [])
	if not custom.is_empty():
		return custom
	return COMBO_SEQUENCE


## Latch for one combo key: true only on a fresh physical press. Releases
## always clear the latch, even while paused, so a held key never re-fires.
func _combo_pressed(event: InputEvent, action: String, player: int) -> bool:
	if event.is_action_released(action):
		_combo_held[player] = false
		return false
	if not event.is_action_pressed(action):
		return false
	if event is InputEventKey and event.echo:
		return false
	if _combo_held[player]:
		return false
	_combo_held[player] = true
	return true


## Latch for one skill key: true only on a fresh physical press. A repeat from
## a held key is ignored and the key has to be released before it can fire
## again, exactly like the combo key.
func _skill_pressed(event: InputEvent, action: String, player: int, slot: String) -> bool:
	if not event.is_action_pressed(action):
		return false
	if event is InputEventKey and event.echo:
		return false
	if _skill_held[player][slot]:
		return false
	_skill_held[player][slot] = true
	return true


## Compact status line under each health bar: ready, active hit count, or the
## remaining recharge time, drawn as a thin bar that fills back up.
func _update_combo_hud() -> void:
	if _combo_labels.size() < 2:
		return
	for player in 2:
		var label: Label = _combo_labels[player]
		var fill: ColorRect = _combo_fills[player]
		var accent: Color = P1_ACCENT if player == MatchFlow.PLAYER_ONE else P2_ACCENT
		var running := _combo_step[player] > 0
		var recharging := _combo_cd[player] > 0.0 and not running and _combo_result_left[player] <= 0.0
		label.text = _combo_status_text(player)
		label.modulate = Color(1, 1, 1, 0.7) if recharging else Color.WHITE
		fill.color = accent
		var ratio := 1.0
		if running:
			ratio = float(_combo_step[player]) / float(_combo_sequence(player).size())
		elif recharging:
			ratio = 1.0 - _combo_cd[player] / COMBO_COOLDOWN
		fill.anchor_left = 0.0
		fill.anchor_right = clampf(ratio, 0.0, 1.0)


func _combo_status_text(player: int) -> String:
	var hits := _combo_hits[player]
	if _combo_step[player] > 0 or _combo_result_left[player] > 0.0:
		if hits >= 3:
			return "3 HIT COMBO!"
		if hits == 2:
			return "2 HIT COMBO!"
		if hits == 1:
			return "1 HIT"
		return "COMBO"
	if _combo_cd[player] > 0.0:
		return "COMBO RECHARGING  %.1f" % _combo_cd[player]
	if MatchConfig.cpu_opponent and player == MatchFlow.PLAYER_TWO:
		return "CPU COMBO"
	return "%s  —  COMBO READY" % ("H" if player == MatchFlow.PLAYER_ONE else "NUM 6")


## Fires the pending strike once the clip reaches its active frame, then clears
## it, so one activation can damage the opponent at most once.
func _advance_attack(player: int) -> void:
	var move_name := _pending_move[player]
	if move_name.is_empty():
		return
	if _action[player] == "":
		_pending_move[player] = ""
		return
	var animator := _animators[player]
	if not animator.is_ready() or animator.current() != _action[player]:
		return
	var active_at: float = float(_move_data(player, move_name).get("active", ATTACK_ACTIVE_PROGRESS))
	if animator.progress() < active_at:
		return
	_pending_move[player] = ""
	_resolve_hit(player, move_name)


## Forward hitbox of one move: a band starting at the attacker's torso and
## reaching `reach` pixels in front of it, in the direction the fighter faces.
## Behind the body is outside the box, so a strike can never land backwards.
func _attack_box(attacker: int, reach: float) -> Rect2:
	var hurt := _bodies[attacker].hurt_rect()
	var center := hurt.position.x + hurt.size.x * 0.5
	var front := center + float(_bodies[attacker].facing) * reach
	return Rect2(
		minf(center, front),
		hurt.position.y + hurt.size.y * 0.18,
		absf(front - center),
		hurt.size.y * 0.64
	)


## Lands the hit only if the defender's hurtbox is inside the move's forward
## hitbox. Holding block cuts the damage down to chip.
func _resolve_hit(attacker: int, move_name: String) -> void:
	if not _can_fight or _flow.match_over:
		return
	var move := _move_data(attacker, move_name)
	var power: float = move["power"]
	var defender := 1 - attacker
	var defending := _bodies[defender]
	var facing := _bodies[attacker].facing
	var dx := _bodies[defender].x - _bodies[attacker].x
	# A move only extends in front of the fighter. The facing follows the
	# opponent, so this only rejects a target behind the body mid-crossing, and
	# it keeps hit geometry tied to the same value as the sprite.
	if absf(dx) > FighterBody.FACING_TOLERANCE and signf(dx) != float(facing):
		return
	# Area strikes resolve around the opponent, so the blow lands where the
	# target stands; forward strikes use the same front band a punch uses.
	var area: bool = String(move.get("shape", "forward")) == "area"
	if area and absf(dx) > float(move["reach"]):
		return
	var contact: Rect2
	if area:
		var hurt := defending.hurt_rect()
		contact = Rect2(
			hurt.position.x - AREA_RADIUS,
			hurt.position.y - hurt.size.y * 0.15,
			hurt.size.x + AREA_RADIUS * 2.0,
			hurt.size.y * 1.3
		)
	else:
		contact = _attack_box(attacker, move["reach"]).intersection(defending.hurt_rect())
		if not contact.has_area():
			return

	# The guard is read from the shared fighter state, so humans and the
	# computer block through exactly the same path. The computer may still be
	# granted a late reaction guard when this hit resolves.
	var blocked: bool = defending.blocking
	if not blocked and defender == MatchFlow.PLAYER_TWO and MatchConfig.cpu_opponent and _cpu.try_block():
		blocked = true
		defending.blocking = true
	var damage := FighterRoster.damage_against(_fighter_ids[attacker], _fighter_ids[defender], power)
	if blocked:
		damage *= BLOCK_DAMAGE_RATIO
	# Start at the attacking limb's height, clamped to the region where the
	# two boxes actually meet. A jumping defender can move that region.
	var impact := contact.get_center()
	if area:
		# The burst belongs on the target, not on the caster's outstretched arm.
		impact = defending.hurt_rect().get_center()
	else:
		var limb_y := float(move.get("contact", CombatImpact.contact_height(_fighter_ids[attacker], move_name)))
		var anchor_y := FighterBody.GROUND_Y + _bodies[attacker].jump_offset
		var sprite_y := anchor_y - (1.0 - limb_y) * FighterAnimator.TARGET_FIGURE_HEIGHT
		impact.y = clampf(sprite_y, contact.position.y, contact.end.y)
	_impacts.play_impact(_fighter_ids[attacker], move_name, impact, facing, blocked)
	apply_damage(defender, damage)
	# The combo counter follows confirmed clean hits only: a whiff or a caught
	# hit changes nothing, so three played animations are not three hits.
	if not blocked and _combo_step[attacker] > 0:
		_combo_hits[attacker] = mini(_combo_hits[attacker] + 1, _combo_sequence(attacker).size())

	# Knock the defender away from the attacker.
	var direction := signf(defending.x - _bodies[attacker].x)
	if direction == 0.0:
		direction = 1.0
	if blocked:
		# Chip damage, a short shove and block stun with the guard still up: no
		# flinch clip, no heavy lean and no knockdown from a caught hit.
		defending.apply_block_hit(
			(KNOCKBACK_BASE + power * KNOCKBACK_PER_POWER) * BLOCK_KNOCKBACK_RATIO,
			direction,
			BLOCK_STUN
		)
	else:
		defending.apply_hit(
			KNOCKBACK_BASE + power * KNOCKBACK_PER_POWER,
			direction,
			STUN_BASE + power * STUN_PER_POWER,
			power >= float(MOVES["kick"]["power"])
		)
		# Being hit interrupts an attack that had not landed yet, and drops the
		# rest of a combo that was in progress.
		_action[defender] = ""
		_pending_move[defender] = ""
		_skill_fx.stop(defender)
		_interrupt_combo(defender)


func _setup_fighters() -> void:
	var p1: String = MatchConfig.player_one if MatchConfig.player_one != "" else DEFAULT_P1
	var p2: String = MatchConfig.player_two if MatchConfig.player_two != "" else DEFAULT_P2
	_fighter_ids = [p1, p2]
	_flow.max_health = [float(FighterRoster.hp(p1)), float(FighterRoster.hp(p2))]
	_p1_name.text = FighterRoster.display_name(p1)
	var p2_label := FighterRoster.display_name(p2)
	_p2_name.text = "%s  (CPU)" % p2_label if MatchConfig.cpu_opponent else p2_label


func _setup_cpu() -> void:
	if MatchConfig.cpu_opponent:
		_cpu.attack.connect(_on_cpu_attack)
		_cpu.combo.connect(_on_cpu_combo)
		_control_hint.text = "P1   A/D MOVE  HOLD BACK BLOCK  S+BACK LOW BLOCK  W JUMP  S CROUCH  F PUNCH  G KICK  H COMBO  J SPECIAL  K ULTIMATE"
	else:
		_cpu.stop()
		_control_hint.text = "P1   A/D MOVE  HOLD BACK BLOCK  S+BACK LOW BLOCK  W JUMP  S CROUCH  F PUNCH  G KICK  H COMBO  J SPECIAL  K ULTIMATE\nP2   ARROWS MOVE  HOLD BACK BLOCK  DOWN+BACK LOW BLOCK  UP JUMP  DOWN CROUCH  NUM 4/5 PUNCH/KICK  NUM 6 COMBO  NUM 8 SPECIAL  NUM 9 ULTIMATE"


func _setup_stage() -> void:
	var path := StageList.texture_path(MatchConfig.stage)
	if path == "":
		path = StageList.STAGES[0]["path"]
	_background.texture = load(path)


## Debug overlay, off unless F2 is pressed: hurtboxes, the hitbox of a strike in
## progress, facing arrows and each fighter's clip / state.
func _setup_debug_layer() -> void:
	_debug_layer = Control.new()
	_debug_layer.name = "DebugOverlay"
	_debug_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_debug_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_debug_layer.visible = false
	_debug_layer.draw.connect(_draw_debug)
	add_child(_debug_layer)


func _draw_debug() -> void:
	if _bodies.size() < 2:
		return
	var font := ThemeDB.fallback_font
	for i in 2:
		var body := _bodies[i]
		var accent: Color = P1_ACCENT if i == MatchFlow.PLAYER_ONE else P2_ACCENT
		var hurt := body.hurt_rect()
		_debug_layer.draw_rect(hurt, accent, false, 2.0)
		var head := Vector2(body.x, hurt.position.y + 70.0)
		_debug_layer.draw_line(head, head + Vector2(body.facing * 90.0, 0.0), Color.WHITE, 3.0)
		if _pending_move[i] != "":
			_debug_layer.draw_rect(_attack_box(i, _move_data(i, _pending_move[i])["reach"]), Color(1.0, 0.36, 0.28), false, 2.0)
		var state := "DOWN"
		if not body.downed:
			if body.is_stunned():
				state = "STUN"
			elif body.is_block_stunned():
				state = "BLOCKSTUN"
			elif body.blocking:
				state = "LOWGUARD" if body.guard_low() else "GUARD"
			elif _is_attacking(i):
				state = _pending_move[i].to_upper() if _pending_move[i] != "" else "RECOVER"
			elif body.crouching:
				state = "CROUCH"
			elif body.is_airborne():
				state = "AIR"
			else:
				state = "FREE"
		var info := "%s  clip=%s  %s  face=%d" % [
			FighterRoster.display_name(_fighter_ids[i]), _animators[i].current(), state, body.facing,
		]
		var label_x := 60.0 if i == MatchFlow.PLAYER_ONE else 1020.0
		_debug_layer.draw_string(font, Vector2(label_x, 250.0), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)


## The AI throws the same moves as the human, through the same cooldown,
## reach, animation and damage resolution.
func _on_cpu_attack(move_name: String) -> void:
	_try_attack(MatchFlow.PLAYER_TWO, move_name)


## The computer asks for the same combo a human can: same sequence, same
## eligibility checks and the same shared five second cooldown.
func _on_cpu_combo() -> void:
	_try_start_combo(MatchFlow.PLAYER_TWO)


func _build_pips() -> void:
	_round_pips = [
		_create_pips(_p1_round_pips, _flow.rounds_to_win(), Vector2(26, 10)),
		_create_pips(_p2_round_pips, _flow.rounds_to_win(), Vector2(26, 10)),
	]


func _create_pips(container: HBoxContainer, count: int, size: Vector2) -> Array:
	var pips: Array = []
	for _i in count:
		var pip := ColorRect.new()
		pip.custom_minimum_size = size
		pip.color = PIP_EMPTY
		container.add_child(pip)
		pips.append(pip)
	return pips


func _update_pips() -> void:
	for player in 2:
		var accent: Color = P1_ACCENT if player == MatchFlow.PLAYER_ONE else P2_ACCENT

		var round_list: Array = _round_pips[player]
		for i in round_list.size():
			round_list[i].color = accent if i < _flow.round_wins[player] else PIP_EMPTY


func _update_health() -> void:
	var p1_ratio := clampf(_flow.health[0] / _flow.max_health[0], 0.0, 1.0)
	var p2_ratio := clampf(_flow.health[1] / _flow.max_health[1], 0.0, 1.0)
	_p1_fill.anchor_left = 0.0
	_p1_fill.anchor_right = p1_ratio
	_p2_fill.anchor_left = 1.0 - p2_ratio
	_p2_fill.anchor_right = 1.0


func _on_round_started(round_number: int) -> void:
	_can_fight = false
	_impacts.clear()
	_skill_fx.clear()
	_action = ["", ""]
	_pending_move = ["", ""]
	# A new round starts with a clean combo: no leftover sequence, no hit
	# count, no cooldown and no held-key latch from a previous round.
	for i in 2:
		_combo_step[i] = 0
		_combo_hits[i] = 0
		_combo_cd[i] = 0.0
		_combo_result_left[i] = 0.0
		_combo_held[i] = false
		_skill_held[i] = {"special": false, "ultimate": false}
	_update_combo_hud()
	# Both fighters go back to their marks, standing and clear of any leftover
	# stun, shove, crouch or guard from the previous round.
	var starts := [P1_START_X, P2_START_X]
	for i in 2:
		_downed[i] = false
		_bodies[i].reset_for_round(starts[i], starts[1 - i])
	_face_each_other()
	var final := _flow.is_final_round()
	_round_label.text = "FINAL ROUND" if final else "ROUND %d" % round_number
	_match_label.text = "BEST OF THREE   •   FIRST TO 2"
	_update_health()
	_update_pips()

	_announce("FINAL ROUND" if final else "ROUND %d" % round_number)
	if not (await _wait(0.9)):
		return
	_announce("FIGHT!")
	if not (await _wait(0.6)):
		return
	_clear_announcement()
	_can_fight = true
	if MatchConfig.cpu_opponent and not _paused:
		_cpu.start()


func _on_round_finished(_round_number: int, winner: int) -> void:
	_can_fight = false
	_action = ["", ""]
	# No strike may land while the round is being presented.
	_pending_move = ["", ""]
	# Any unfinished combo is dropped; no delayed step may bleed into the next
	# round's presentation.
	for i in 2:
		_combo_step[i] = 0
		_combo_hits[i] = 0
		_combo_result_left[i] = 0.0
	_cpu.stop()
	# The loser drops to the floor and stays there until the next round.
	var loser := 1 - winner
	_downed[loser] = true
	_bodies[loser].knock_down()
	_bodies[loser].blocking = false
	_update_health()
	_update_pips()

	_announce("K.O.")
	if not (await _wait(1.0)):
		return
	_announce("%s TAKES THE ROUND" % FighterRoster.display_name(_fighter_ids[winner]))
	if not (await _wait(1.2)):
		return

	if _match_winner >= 0:
		_announce("%s WINS THE MATCH" % FighterRoster.display_name(_fighter_ids[_match_winner]))
		if not (await _wait(1.4)):
			return
		_show_results()
		return

	_flow.start_round()


func _on_match_finished(winner: int) -> void:
	_match_winner = winner
	_update_pips()


## Final panel: who won, the round score and the two ways out of the set.
func _show_results() -> void:
	_results_open = true
	_can_fight = false
	_cpu.stop()
	_clear_announcement()
	var winner_name := FighterRoster.display_name(_fighter_ids[_match_winner])
	if MatchConfig.cpu_opponent:
		_result_title.text = "%s WINS" % winner_name
		_result_score.text = "ROUNDS  %d  —  %d" % [_flow.round_wins[0], _flow.round_wins[1]]
	else:
		_result_title.text = "PLAYER %d WINS" % (_match_winner + 1)
		_result_score.text = "%s   •   ROUNDS  %d  —  %d" % [
			winner_name, _flow.round_wins[0], _flow.round_wins[1],
		]
	_results_overlay.visible = true
	_rematch_button.grab_focus()


## Same fighters and stage, fresh set of rounds.
func _on_rematch_pressed() -> void:
	get_tree().reload_current_scene()


## Pick both characters again in the current mode.
func _on_results_select_pressed() -> void:
	get_tree().change_scene_to_file(CHARACTER_SELECT)


func _on_results_menu_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_MENU)


func _announce(text: String) -> void:
	_announcement.text = text
	if _announce_tween != null and _announce_tween.is_valid():
		_announce_tween.kill()
	_announcement.modulate.a = 0.0
	_announce_tween = create_tween()
	_announce_tween.tween_property(_announcement, "modulate:a", 1.0, 0.12)


func _clear_announcement() -> void:
	if _announce_tween != null and _announce_tween.is_valid():
		_announce_tween.kill()
	_announce_tween = create_tween()
	_announce_tween.tween_property(_announcement, "modulate:a", 0.0, 0.25)


## True while this scene is still alive, so coroutines stop after a scene change.
func _wait(seconds: float) -> bool:
	await get_tree().create_timer(seconds).timeout
	return is_inside_tree()
