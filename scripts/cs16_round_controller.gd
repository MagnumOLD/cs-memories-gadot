extends Node
class_name CS16RoundController
## Round timer, elimination checks and automatic next-round flow.

const TEAM_T_GROUP := "cs16_team_t"
const TEAM_CT_GROUP := "cs16_team_ct"
const RESTART_DELAY_SECONDS := 5.0

var match_state: CS16MatchState
var buy_system: CS16BuySystem
var bomb_controller: CS16BombController
var grenade_controller: CS16GrenadeController
var player: CharacterBody3D
var host


var _restart_remaining := -1.0
var _round_message := ""


func configure(state: CS16MatchState, purchases: CS16BuySystem,
		bomb: CS16BombController, grenades: CS16GrenadeController,
		controlled_player: CharacterBody3D, preview_host: Node) -> void:
	match_state = state
	buy_system = purchases
	bomb_controller = bomb
	grenade_controller = grenades
	player = controlled_player
	host = preview_host
	match_state.round_finished.connect(_on_round_finished)
	match_state.round_started.connect(_on_round_started)


func get_hud_text() -> String:
	if match_state == null:
		return ""
	if match_state.match_finished:
		return "%s   МАТЧ ЗАВЕРШЁН" % match_state.get_score_text()
	if match_state.round_active:
		return "%s   РАУНД %d   %.0f сек." % [
			match_state.get_score_text(),
			match_state.round_number,
			match_state.get_round_time_remaining()
		]
	if _restart_remaining >= 0.0:
		return "%s   %s   Следующий раунд через %.0f" % [
			match_state.get_score_text(),
			_round_message,
			ceil(_restart_remaining)
		]
	return match_state.get_score_text()


func _process(delta: float) -> void:
	if match_state == null:
		return
	if match_state.round_active:
		if _check_elimination():
			return
		if match_state.get_round_time_remaining() <= 0.0:
			if bomb_controller != null and bomb_controller.bomb_state in [
				CS16BombController.BombState.PLANTED,
				CS16BombController.BombState.DEFUSING
			]:
				return
			match_state.finish_round(CS16MatchState.Team.COUNTER_TERRORISTS)
			return
	elif _restart_remaining >= 0.0:
		_restart_remaining = maxf(0.0, _restart_remaining - delta)
		if _restart_remaining <= 0.0:
			_restart_round()


func _check_elimination() -> bool:
	var terrorists := get_tree().get_nodes_in_group(TEAM_T_GROUP)
	var counter_terrorists := get_tree().get_nodes_in_group(TEAM_CT_GROUP)
	if terrorists.is_empty() or counter_terrorists.is_empty():
		return false
	if _count_alive(terrorists) <= 0:
		if bomb_controller != null and bomb_controller.bomb_state in [
			CS16BombController.BombState.PLANTED,
			CS16BombController.BombState.DEFUSING
		]:
			return false
		match_state.finish_round(CS16MatchState.Team.COUNTER_TERRORISTS)
		return true
	if _count_alive(counter_terrorists) <= 0:
		match_state.finish_round(CS16MatchState.Team.TERRORISTS)
		return true
	return false


func _count_alive(players: Array) -> int:
	var alive := 0
	for candidate in players:
		if not is_instance_valid(candidate):
			continue
		var damageable := candidate.get_node_or_null("CS16Damageable") as CS16Damageable
		if damageable != null and damageable.is_alive:
			alive += 1
	return alive


func _on_round_finished(winner: int, _reward: int) -> void:
	if match_state != null and match_state.match_finished:
		_restart_remaining = -1.0
		_round_message = "МАТЧ ЗАВЕРШЁН"
		return
	_restart_remaining = RESTART_DELAY_SECONDS
	_round_message = "ПОБЕДА T" if winner == CS16MatchState.Team.TERRORISTS else "ПОБЕДА CT"


func _on_round_started(_round_number: int) -> void:
	_restart_remaining = -1.0
	_round_message = ""


func _restart_round() -> void:
	_restart_remaining = -1.0
	if match_state != null and match_state.match_finished:
		return
	if host != null and host.has_method("_clear_round_drops"):
		host.call("_clear_round_drops")
	if bomb_controller != null:
		bomb_controller.reset_for_new_round()
	if grenade_controller != null:
		grenade_controller.reset_inventory()
	if buy_system != null:
		buy_system.reset_for_new_round()
	if not match_state.start_round():
		return
	if host != null and host.has_method("_respawn_for_round"):
		host.call("_respawn_for_round")
