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
	if state.team != MATCH_STATE.Team.COUNTER_TERRORISTS or state.money != 16000:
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
	if state.select_team(MATCH_STATE.Team.TERRORISTS):
		_fail("Team switching must be blocked during an active round.")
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
	print("CS16 match economy audit passed: CT/T selection, $16000 default start, buy eligibility, spending, win reward, loss progression and $16000 cap. No VIP team.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
