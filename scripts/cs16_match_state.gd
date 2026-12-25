extends Node
class_name CS16MatchState
## Single-player match rules foundation. Classic CT/T teams plus spectator state.

signal team_changed(team: int)
signal money_changed(amount: int)
signal round_started(round_number: int)
signal round_finished(winner: int, reward: int)

enum Team {
	NONE,
	TERRORISTS,
	COUNTER_TERRORISTS,
	SPECTATOR,
}

const STARTING_MONEY := 16000
const MAX_MONEY := 16000
const ROUND_WIN_REWARD := 3250
const LOSS_BONUSES := [1400, 1900, 2400, 2900, 3400]
const BUY_TIME_SECONDS := 90.0
const ROUND_TIME_SECONDS := 115.0

var team: Team = Team.NONE
var money := STARTING_MONEY
var starting_money := STARTING_MONEY
var max_money := MAX_MONEY
var round_win_reward := ROUND_WIN_REWARD
var loss_bonuses: Array[int] = [1400, 1900, 2400, 2900, 3400]
var buy_time_seconds := BUY_TIME_SECONDS
var round_time_seconds := ROUND_TIME_SECONDS
var rounds_to_win := 16
var max_rounds := 30
var match_finished := false
var game_mode := "classic"
var player_name := "Player"
var player_kills := 0
var player_deaths := 0
var player_score := 0
var player_ping := 0
var round_number := 0
var round_winner: Team = Team.NONE
var team_wins := {Team.TERRORISTS: 0, Team.COUNTER_TERRORISTS: 0}
var loss_streak := 0
var round_active := false
var round_started_at_msec := 0


func select_team(value: Team) -> bool:
	if value not in [Team.TERRORISTS, Team.COUNTER_TERRORISTS] or match_finished:
		return false
	# GoldSrc allows reopening the team menu mid-match. Leaving a live team
	# abandons this local round; the selected team starts a fresh one.
	round_active = false
	team = value
	team_changed.emit(team)
	return true


func select_spectator() -> bool:
	if match_finished:
		return false
	round_active = false
	team = Team.SPECTATOR
	team_changed.emit(team)
	return true


func get_round_time_remaining() -> float:
	if not round_active:
		return 0.0
	return maxf(0.0, round_time_seconds - float(Time.get_ticks_msec() - round_started_at_msec) / 1000.0)


func get_score_text() -> String:
	return "T %d : %d CT" % [int(team_wins[Team.TERRORISTS]), int(team_wins[Team.COUNTER_TERRORISTS])]


func can_buy() -> bool:
	return team in [Team.TERRORISTS, Team.COUNTER_TERRORISTS] and round_active and get_buy_time_remaining() > 0.0


func get_buy_time_remaining() -> float:
	if not round_active:
		return 0.0
	return maxf(0.0, buy_time_seconds - float(Time.get_ticks_msec() - round_started_at_msec) / 1000.0)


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
	money = mini(max_money, money + amount)
	var added := money - previous
	if added > 0:
		money_changed.emit(money)
	return added


func start_round() -> bool:
	if team not in [Team.TERRORISTS, Team.COUNTER_TERRORISTS] or round_active or match_finished:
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
		reward = round_win_reward
		loss_streak = 0
	else:
		reward = loss_bonuses[mini(loss_streak, loss_bonuses.size() - 1)]
		loss_streak = mini(loss_streak + 1, loss_bonuses.size() - 1)
	add_money(reward)
	match_finished = int(team_wins[Team.TERRORISTS]) >= rounds_to_win or int(team_wins[Team.COUNTER_TERRORISTS]) >= rounds_to_win or round_number >= max_rounds
	round_finished.emit(winner, reward)
	return reward

func configure_rules(settings: Dictionary) -> bool:
	if round_active or round_number > 0:
		return false
	var requested_mode := String(settings.get("mode", "classic"))
	if requested_mode not in ["classic", "custom"]:
		return false
	game_mode = requested_mode
	player_name = String(settings.get("player_name", "Player")).strip_edges()
	if player_name.is_empty():
		player_name = "Player"
	player_kills = 0
	player_deaths = 0
	player_score = 0
	player_ping = 0
	starting_money = clampi(int(settings.get("starting_money", STARTING_MONEY)), 800, 16000)
	max_money = maxi(starting_money, clampi(int(settings.get("max_money", MAX_MONEY)), 16000, 65000))
	round_time_seconds = clampf(float(settings.get("round_time", ROUND_TIME_SECONDS)), 30.0, 180.0)
	buy_time_seconds = clampf(float(settings.get("buy_time", BUY_TIME_SECONDS)), 5.0, 60.0)
	round_win_reward = clampi(int(settings.get("round_win_reward", ROUND_WIN_REWARD)), 1000, 5000)
	rounds_to_win = clampi(int(settings.get("rounds_to_win", 16)), 1, 16)
	max_rounds = maxi(rounds_to_win, clampi(int(settings.get("max_rounds", 30)), 1, 30))
	money = starting_money
	return true

