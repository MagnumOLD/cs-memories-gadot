extends SceneTree
## Deterministic checks for classic CT/T selection and round economy.

const MATCH_STATE := preload("res://scripts/cs16_match_state.gd")


func _initialize() -> void:
	var state := MATCH_STATE.new()
	if state.select_team(MATCH_STATE.Team.NONE):
		_fail("NONE must not be selectable.")
		return
	if not state.select_team(MATCH_STATE.Team.COUNTER_TERRORISTS):
		_fail("CT selection failed.")
		return
	if state.game_mode != "classic" or state.team != MATCH_STATE.Team.COUNTER_TERRORISTS or state.money != 16000:
		_fail("Team selection or default $16000 starting money is incorrect.")
		return
	# Use a controlled balance below the cap to test round rewards and spending.
	state.money = 800
	if not state.start_round() or state.start_round():
		_fail("Round start state is not guarded.")
		return
	if not state.can_buy() or state.spend_money(801):
		_fail("Buy eligibility or insufficient-funds check failed.")
		return
	if not state.spend_money(300) or state.money != 500:
		_fail("Purchase deduction failed.")
		return
	if not state.select_team(MATCH_STATE.Team.TERRORISTS) or state.round_active:
		_fail("The in-match team menu must allow switching teams and abandon the current local round.")
		return
	if not state.select_spectator() or state.team != MATCH_STATE.Team.SPECTATOR or state.round_active:
		_fail("Spectator selection must end active participation without awarding a round.")
		return
	if not state.select_team(MATCH_STATE.Team.COUNTER_TERRORISTS) or not state.start_round():
		_fail("A spectator must be able to rejoin a playable team and start a fresh round.")
		return
	if state.finish_round(MATCH_STATE.Team.COUNTER_TERRORISTS) != 3250:
		_fail("Round win reward is incorrect.")
		return
	if state.money != 3750 or state.loss_streak != 0:
		_fail("Win reward or loss-streak reset is incorrect.")
		return
	var expected_losses := [1400, 1900, 2400, 2900, 3400, 3400]
	for expected in expected_losses:
		if not state.start_round():
			_fail("Could not start the next round.")
			return
		if state.finish_round(MATCH_STATE.Team.TERRORISTS) != expected:
			_fail("Loss bonus progression is incorrect.")
			return
	if state.money != MATCH_STATE.MAX_MONEY:
		_fail("Money cap was not enforced.")
		return
	if state.add_money(100) != 0 or state.money != MATCH_STATE.MAX_MONEY:
		_fail("Money cap allows excess money.")
		return
	var unsupported := MATCH_STATE.new()
	if unsupported.configure_rules({"mode": "deathmatch"}):
		_fail("Deathmatch must remain unavailable until opponents are implemented.")
		return
	var custom := MATCH_STATE.new()
	var custom_rules := {
		"mode": "custom",
		"starting_money": 3200,
		"max_money": 18000,
		"round_time": 90.0,
		"buy_time": 20.0,
		"round_win_reward": 2500,
		"rounds_to_win": 2,
		"max_rounds": 3,
	}
	if not custom.configure_rules(custom_rules):
		_fail("Custom match rules could not be configured before team selection.")
		return
	if custom.game_mode != "custom" or custom.money != 3200 or custom.max_money != 18000 or custom.round_time_seconds != 90.0 or custom.buy_time_seconds != 20.0:
		_fail("Custom economy or timer values were not applied.")
		return
	if not custom.select_team(MATCH_STATE.Team.COUNTER_TERRORISTS) or not custom.start_round():
		_fail("Custom match could not start its first round.")
		return
	custom.round_started_at_msec = Time.get_ticks_msec() - 90000
	if custom.get_round_time_remaining() > 0.0 or custom.get_buy_time_remaining() > 0.0:
		_fail("Custom round and buy timers do not use configured durations.")
		return
	custom.finish_round(MATCH_STATE.Team.COUNTER_TERRORISTS)
	if custom.match_finished or not custom.start_round():
		_fail("Custom match ended before its configured win threshold.")
		return
	custom.finish_round(MATCH_STATE.Team.COUNTER_TERRORISTS)
	if not custom.match_finished or custom.start_round():
		_fail("Custom match did not finish at its configured rounds-to-win threshold.")
		return
	if custom.money != 8200:
		_fail("Custom round rewards did not use the configured economy.")
		return
	print("CS16 match economy audit passed: CT/T selection, $16000 default start, buy eligibility, spending, win reward, loss progression and $16000 cap. No VIP team.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
