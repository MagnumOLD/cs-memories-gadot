extends Control
class_name CS16Scoreboard
## Local CS16-style scoreboard. Shows real match/team/player state; no fabricated remote players.

var match_state: CS16MatchState
var damageable: CS16Damageable
var round_controller: CS16RoundController
var bomb_controller: CS16BombController
var _refresh_elapsed := 0.0
var _score_label: Label
var _round_label: Label
var _team_headers: Dictionary = {}
var _player_rows: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_layout()


func configure(state: CS16MatchState, player_damageable: CS16Damageable, rounds: CS16RoundController, bomb: CS16BombController = null) -> void:
	match_state = state
	damageable = player_damageable
	round_controller = rounds
	bomb_controller = bomb
	_refresh()


func set_held(held: bool) -> void:
	visible = held
	if visible:
		_refresh()
	_refresh_elapsed = 0.0


func refresh() -> void:
	_refresh()


func _process(delta: float) -> void:
	if not visible:
		return
	_refresh_elapsed += delta
	if _refresh_elapsed >= 0.35:
		_refresh_elapsed = 0.0
		_refresh()


func _build_layout() -> void:
	var panel := PanelContainer.new()
	panel.name = "ScoreboardPanel"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -360.0
	panel.offset_top = -225.0
	panel.offset_right = 360.0
	panel.offset_bottom = 225.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.035, 0.05, 0.96)
	panel_style.border_color = Color(0.48, 0.52, 0.56, 0.85)
	panel_style.set_border_width_all(1)
	panel_style.set_content_margin_all(18.0)
	panel.add_theme_stylebox_override("panel", panel_style)
	add_child(panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	panel.add_child(root)
	var title := Label.new()
	title.text = "COUNTER-STRIKE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	root.add_child(title)
	_score_label = Label.new()
	_score_label.name = "ScoreboardTeamScore"
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score_label.add_theme_font_size_override("font_size", 18)
	root.add_child(_score_label)
	_add_team_section(root, CS16MatchState.Team.TERRORISTS, "TERRORISTS")
	_add_team_section(root, CS16MatchState.Team.COUNTER_TERRORISTS, "COUNTER-TERRORISTS")
	_add_team_section(root, CS16MatchState.Team.SPECTATOR, "SPECTATORS")
	_round_label = Label.new()
	_round_label.name = "ScoreboardRoundStatus"
	_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_round_label.add_theme_font_size_override("font_size", 13)
	root.add_child(_round_label)
	var footer := Label.new()
	footer.text = "HOLD TAB TO VIEW"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 11)
	footer.modulate = Color(0.68, 0.7, 0.73, 0.85)
	root.add_child(footer)


func _add_team_section(parent: VBoxContainer, team: int, title: String) -> void:
	var header := Label.new()
	header.add_theme_font_size_override("font_size", 15)
	parent.add_child(header)
	_team_headers[team] = header
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 4)
	parent.add_child(grid)
	for heading in ["PLAYER", "K", "D", "SCORE", "PING", "STATUS"]:
		var label := Label.new()
		label.text = heading
		label.add_theme_font_size_override("font_size", 11)
		label.modulate = Color(0.68, 0.72, 0.76, 0.9)
		grid.add_child(label)
	var row: Array[Label] = []
	for index in range(6):
		var label := Label.new()
		label.name = "ScoreboardPlayerName_%d" % team if index == 0 else ("ScoreboardDeaths_%d" % team if index == 2 else "ScoreboardColumn%d_%d" % [index, team])
		label.add_theme_font_size_override("font_size", 13)
		label.custom_minimum_size.x = 48.0 if index > 0 else 210.0
		grid.add_child(label)
		row.append(label)
	_player_rows[team] = row


func _refresh() -> void:
	if match_state == null or _score_label == null:
		return
	_score_label.text = match_state.get_score_text()
	for team in [CS16MatchState.Team.TERRORISTS, CS16MatchState.Team.COUNTER_TERRORISTS, CS16MatchState.Team.SPECTATOR]:
		var team_name := "TERRORISTS" if team == CS16MatchState.Team.TERRORISTS else ("COUNTER-TERRORISTS" if team == CS16MatchState.Team.COUNTER_TERRORISTS else "SPECTATORS")
		var count := 1 if match_state.team == team else 0
		var wins := int(match_state.team_wins.get(team, 0)) if team != CS16MatchState.Team.SPECTATOR else 0
		var wins_text := "  —  %d WINS" % wins if team != CS16MatchState.Team.SPECTATOR else ""
		_team_headers[team].text = "%s  (%d)%s" % [team_name, count, wins_text]
		var row: Array = _player_rows[team]
		if match_state.team == team:
			row[0].text = match_state.player_name
			row[1].text = str(match_state.player_kills)
			row[2].text = str(match_state.player_deaths)
			row[3].text = str(match_state.player_score)
			row[4].text = str(match_state.player_ping)
			row[5].text = "ALIVE" if damageable == null or damageable.health > 0.0 else "DEAD"
			if bomb_controller != null and bomb_controller.has_bomb and match_state.team == CS16MatchState.Team.TERRORISTS:
				row[5].text += " / C4"
			row[0].modulate = Color(0.95, 0.95, 0.95)
		else:
			for cell in row:
				cell.text = "—"
				cell.modulate = Color(0.55, 0.58, 0.62)
	_round_label.text = round_controller.get_hud_text() if round_controller != null else ""
	if bomb_controller != null:
		if bomb_controller.bomb_state == CS16BombController.BombState.PLANTED:
			_round_label.text = "BOMB PLANTED  ·  SITE " + bomb_controller.current_bomb_site
		elif bomb_controller.bomb_state == CS16BombController.BombState.DEFUSING:
			_round_label.text = "BOMB BEING DEFUSED"
