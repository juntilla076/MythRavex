class_name MatchFlow
extends Node
## Match progression: a best-of-three set of rounds.
##
## Round: ends when one fighter's health reaches zero; the other takes it.
## Match: first to `rounds_to_win()` (two) rounds wins the set. At 2-0 the set
##        is over after round two, so the final round is only played at 1-1.
##
## This is a pure rules engine: it never starts a round by itself after one
## ends. The scene listens to the signals, plays its KO / winner presentation
## and then either calls start_round() or leaves for the main menu.

signal round_started(round_number: int)
signal round_finished(round_number: int, winner: int)
signal match_finished(winner: int)

enum { PLAYER_ONE, PLAYER_TWO }

@export var best_of_rounds: int = 3

## Per-fighter health pools, set from the roster before start_match().
var max_health: Array[float] = [100.0, 100.0]

var round_wins: Array[int] = [0, 0]
var health: Array[float] = [100.0, 100.0]
var round_number: int = 1
var round_active: bool = false
var match_over: bool = false


## Rounds needed to take the match: best of three -> two.
func rounds_to_win() -> int:
	return best_of_rounds / 2 + 1


## True for the deciding round, i.e. 1-1 after two rounds.
func is_final_round() -> bool:
	return round_number == best_of_rounds and round_wins[0] == round_wins[1]


func start_match() -> void:
	round_wins = [0, 0]
	round_number = 1
	match_over = false
	start_round()


func start_round() -> void:
	health = [max_health[0], max_health[1]]
	round_active = true
	round_started.emit(round_number)


func apply_damage(player: int, amount: float) -> void:
	if not round_active or match_over:
		return
	health[player] = maxf(0.0, health[player] - amount)
	if health[player] <= 0.0:
		_end_round(1 - player)


func _end_round(winner: int) -> void:
	round_active = false
	round_wins[winner] += 1
	round_finished.emit(round_number, winner)

	if round_wins[winner] >= rounds_to_win():
		match_over = true
		match_finished.emit(winner)
		return

	round_number += 1
