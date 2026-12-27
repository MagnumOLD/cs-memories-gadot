extends SceneTree
## Verifies typed player command payloads and source-independent mouse-look execution.

const COMMAND := preload("res://scripts/cs16_player_command.gd")
const CONTEXT := preload("res://scripts/cs16_game_input_context.gd")
const PROCESSOR := preload("res://scripts/cs16_player_command_processor.gd")
const PLAYER_SCENE := preload("res://scenes/player.tscn")


func _initialize() -> void:
	var command := COMMAND.new(COMMAND.Action.LOOK, Vector2(12.0, -6.0))
	if command.action != COMMAND.Action.LOOK or command.look_delta != Vector2(12.0, -6.0):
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
	processor.configure(context)
	root.add_child(processor)
	if not processor.submit(command):
		_fail("A valid LOOK command was rejected.")
		return
	if not is_equal_approx(player.rotation.y, -12.0 * 0.0025) or not is_equal_approx(float(player.get("pitch")), 6.0 * 0.0025):
		_fail("LOOK command did not reproduce the configured default mouse sensitivity.")
		return
	if processor.submit(COMMAND.new(COMMAND.Action.NONE)):
		_fail("An empty player command must be rejected.")
		return
	print("CS16 player command audit passed: typed action payload, invalid-context rejection and source-independent mouse-look dispatch.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
