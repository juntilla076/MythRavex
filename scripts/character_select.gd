extends Control
## Character select. Highlights drive the large portrait, name plate and stats.
## VERSUS is two human picks; the other modes let the computer choose player two.

const CARD_SCENE: PackedScene = preload("res://scenes/fighter_card.tscn")
const MODE_TITLES := {"VERSUS": "PLAYER VS PLAYER", "TRAINING": "VS COMPUTER"}
const STAGE_SELECT := "res://scenes/stage_select.tscn"
const MAIN_MENU := "res://scenes/main_menu.tscn"
const CPU_PICK_DELAY := 1.1

@onready var _grid: GridContainer = %Grid
@onready var _preview: TextureRect = %Preview
@onready var _fighter_name: Label = %FighterName
@onready var _player_tag: Label = %PlayerTag
@onready var _mode_label: Label = %ModeLabel
@onready var _locked: Label = %Locked
@onready var _stat_atk: Label = %Atk
@onready var _stat_def: Label = %Def
@onready var _stat_hp: Label = %Hp

var _picking_player: int = 1


func _ready() -> void:
	if MatchConfig.mode == "":
		_mode_label.visible = false
	else:
		_mode_label.text = "%s   —   %s" % [
			MODE_TITLES.get(MatchConfig.mode, MatchConfig.mode),
			"VS CPU" if MatchConfig.cpu_opponent else "2 PLAYERS",
		]
	# Two humans always make both picks in order, even when this screen is
	# reached again from the results panel.
	if MatchConfig.mode == "VERSUS":
		MatchConfig.player_one = ""
		MatchConfig.player_two = ""
	_build_grid(_roster_for(_picking_player))
	_update_turn()
	_focus_first_card()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("menu_back"):
		get_tree().change_scene_to_file(MAIN_MENU)


## Player 1 picks from the Player 1 roster, Player 2 from the Player 2 roster.
## VS Computer keeps the Player 1 roster while the CPU picks its own fighter.
func _roster_for(player: int) -> Array:
	if MatchConfig.cpu_opponent or player == 1:
		return FighterRoster.human_fighters()
	return FighterRoster.cpu_fighters()


func _build_grid(roster: Array) -> void:
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	for fighter in roster:
		var card := CARD_SCENE.instantiate() as FighterCard
		_grid.add_child(card)
		card.setup(fighter["id"], fighter["name"], FighterRoster.portrait(fighter["id"]))
		card.pressed.connect(_on_card_pressed.bind(card))
		card.focus_entered.connect(_on_card_focused.bind(card))
		card.mouse_entered.connect(card.grab_focus)


func _focus_first_card() -> void:
	var first_card := _grid.get_child(0) as FighterCard
	if first_card != null:
		first_card.grab_focus()


func _update_turn() -> void:
	_player_tag.text = "PLAYER %d" % _picking_player


func _on_card_focused(card: FighterCard) -> void:
	_preview.texture = card.portrait
	_fighter_name.text = card.display_name
	_stat_atk.text = "ATK  %d" % FighterRoster.attack(card.fighter_id)
	_stat_def.text = "DEF  %d" % FighterRoster.defense(card.fighter_id)
	_stat_hp.text = "HP  %d" % FighterRoster.hp(card.fighter_id)


func _on_card_pressed(card: FighterCard) -> void:
	if _picking_player == 1:
		MatchConfig.player_one = card.fighter_id
		MatchConfig.player_two = ""
		_locked.text = "P1  %s" % card.display_name
		if MatchConfig.cpu_opponent:
			_let_cpu_pick()
			return
		# Second human: swap the grid to the Player 2 roster.
		_picking_player = 2
		_update_turn()
		_build_grid(_roster_for(2))
		_focus_first_card()
		return

	MatchConfig.player_two = card.fighter_id
	get_tree().change_scene_to_file(STAGE_SELECT)


## Computer opponent picks its fighter, shows it on the grid, then moves on.
func _let_cpu_pick() -> void:
	_player_tag.text = "CPU SELECTING..."

	var candidates: Array = FighterRoster.cpu_fighters()
	if candidates.is_empty():
		candidates = FighterRoster.FIGHTERS
	var pick: Dictionary = candidates[randi() % candidates.size()]

	MatchConfig.player_two = pick["id"]
	_locked.text = "CPU   %s" % pick["name"]

	for child in _grid.get_children():
		var card := child as FighterCard
		if card != null and card.fighter_id == pick["id"]:
			card.grab_focus()
			break

	await get_tree().create_timer(CPU_PICK_DELAY).timeout
	get_tree().change_scene_to_file(STAGE_SELECT)
