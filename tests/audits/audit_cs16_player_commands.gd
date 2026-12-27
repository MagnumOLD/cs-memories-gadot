extends SceneTree
## Verifies typed player command payloads and source-independent mouse-look execution.

const COMMAND := preload("res://scripts/cs16_player_command.gd")
const CONTEXT := preload("res://scripts/cs16_game_input_context.gd")
const PROCESSOR := preload("res://scripts/cs16_player_command_processor.gd")
const PLAYER_SCENE := preload("res://scenes/player.tscn")
const MATCH_STATE := preload("res://scripts/cs16_match_state.gd")


func _initialize() -> void:
	var command := COMMAND.new(COMMAND.Action.LOOK, Vector2(0.03, -0.015))
	if command.action != COMMAND.Action.LOOK or command.look_delta != Vector2(0.03, -0.015):
		_fail("Player command did not preserve its typed action payload.")
		return
	var processor := PROCESSOR.new()
	var empty_context := CONTEXT.new()
	processor.configure(empty_context)
	if processor.submit(command):
		_fail("A command without a player/camera context must be rejected.")
		return
	var player := PLAYER_SCENE.instantiate() as CharacterBody3D
	if player == null:
		_fail("The authored player scene could not be instantiated for the command audit.")
		return
	root.add_child(player)
	await process_frame
	var camera := player.get_node_or_null("Camera3D") as Camera3D
	if camera == null:
		_fail("The authored player scene has no first-person camera.")
		return
	var context := CONTEXT.new()
	context.player = player
	context.player_camera = camera
	context.match_state = MATCH_STATE.new()
	context.match_state.select_team(MATCH_STATE.Team.COUNTER_TERRORISTS)
	processor.configure(context)
	root.add_child(processor)
	var movement_command := COMMAND.new(COMMAND.Action.MOVE, Vector2.ZERO, Vector2(0.5, -1.0), COMMAND.MovementButton.JUMP | COMMAND.MovementButton.WALK)
	if not processor.submit(movement_command):
		_fail("A valid movement command was rejected.")
		return
	if player.move_input != Vector2(0.5, -1.0) or not player.jump or player.crouch or not player.walk:
		_fail("Movement axes and button flags were not applied to the PMove actor.")
		return
	if not processor.submit(command):
		_fail("A valid LOOK command was rejected.")
		return
	if not is_equal_approx(player.rotation.y, -0.03) or not is_equal_approx(float(player.get("pitch")), 0.015):
		_fail("LOOK command did not reproduce the configured default mouse sensitivity.")
		return
	if processor.submit(COMMAND.new(COMMAND.Action.NONE)):
		_fail("An empty player command must be rejected.")
		return
	print("CS16 player command audit passed: typed action payload, invalid-context rejection, PMove movement dispatch and source-independent mouse-look.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
