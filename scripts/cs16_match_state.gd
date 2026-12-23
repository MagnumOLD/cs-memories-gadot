extends Node
class_name CS16MatchState
## Single-player match rules foundation. Only the classic CT and T teams exist.

signal team_changed(team: int)
signal money_changed(amount: int)
signal round_started(round_number: int)
signal round_finished(winner: int, reward: int)

enum Team {
	NONE,
	TERRORISTS,
	COUNTER_TERRORISTS,
}

const STARTING_MONEY := 16000
const MAX_MONEY := 16000
const ROUND_WIN_REWARD := 3250
const LOSS_BONUSES := [1400, 1900, 2400, 2900, 3400]
const BUY_TIME_SECONDS := 15.0
const ROUND_TIME_SECONDS := 115.0

var team: Team = Team.NONE
var money := STARTING_MONEY
var round_number := 0
var round_winner: Team = Team.NONE
var team_wins := {Team.TERRORISTS: 0, Team.COUNTER_TERRORISTS: 0}
var loss_streak := 0
var round_active := false
var round_started_at_msec := 0


func select_team(value: Team) -> bool:
	if value not in [Team.TERRORISTS, Team.COUNTER_TERRORISTS]:
		return false
	if round_active:
		return false
	team = value
	team_changed.emit(team)
	return true


func get_round_time_remaining() -> float:
	if not round_active:
		return 0.0
	return maxf(0.0, ROUND_TIME_SECONDS - float(Time.get_ticks_msec() - round_started_at_msec) / 1000.0)


func get_score_text() -> String:
	return "T %d : %d CT" % [int(team_wins[Team.TERRORISTS]), int(team_wins[Team.COUNTER_TERRORISTS])]


func can_buy() -> bool:
	return team != Team.NONE and round_active and get_buy_time_remaining() > 0.0


func get_buy_time_remaining() -> float:
	if not round_active:
		return 0.0
	return maxf(0.0, BUY_TIME_SECONDS - float(Time.get_ticks_msec() - round_started_at_msec) / 1000.0)


func can_afford(price: int) -> bool:
	return price >= 0 and money >= price


func spend_money(price: int) -> bool:
	if price <= 0 or not can_afford(price):
		return false
	money -= price
	money_changed.emit(money)
	return true


func add_money(amount: int) -> int:
	if amount <= 0:
		return 0
	var previous := money
	money = mini(MAX_MONEY, money + amount)
	var added := money - previous
	if added > 0:
		money_changed.emit(money)
	return added


func start_round() -> bool:
	if team == Team.NONE or round_active:
		return false
	round_number += 1
	round_winner = Team.NONE
	round_active = true
	round_started_at_msec = Time.get_ticks_msec()
	round_started.emit(round_number)
	return true


func finish_round(winner: Team) -> int:
	if not round_active or winner not in [Team.TERRORISTS, Team.COUNTER_TERRORISTS]:
		return 0
	round_active = false
	round_winner = winner
	team_wins[winner] = int(team_wins.get(winner, 0)) + 1
	var reward := 0
	if winner == team:
		reward = ROUND_WIN_REWARD
		loss_streak = 0
	else:
		reward = LOSS_BONUSES[mini(loss_streak, LOSS_BONUSES.size() - 1)]
		loss_streak = mini(loss_streak + 1, LOSS_BONUSES.size() - 1)
	add_money(reward)
	round_finished.emit(winner, reward)
	return reward
