extends Node
class_name CS16LocalPlayerInputAdapter
## Samples local InputMap state and translates it into device-independent movement commands.

const COMMAND := preload("res://scripts/cs16_player_command.gd")

var player: PmoveCharacter3D
var command_processor: CS16PlayerCommandProcessor


func configure(controlled_player: PmoveCharacter3D, processor: CS16PlayerCommandProcessor) -> void:
	player = controlled_player
	command_processor = processor
	process_physics_priority = -1
	if player != null:
		player.read_input = false
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	if player == null or command_processor == null:
		return
	var movement := Vector2(
		Input.get_action_strength(&"cs_move_right") - Input.get_action_strength(&"cs_move_left"),
		Input.get_action_strength(&"cs_move_back") - Input.get_action_strength(&"cs_move_forward")
	)
	var buttons := 0
	if Input.is_action_pressed(&"cs_jump"):
		buttons |= COMMAND.MovementButton.JUMP
	if Input.is_action_pressed(&"cs_crouch"):
		buttons |= COMMAND.MovementButton.CROUCH
	if Input.is_action_pressed(&"cs_walk"):
		buttons |= COMMAND.MovementButton.WALK
	command_processor.submit(COMMAND.new(COMMAND.Action.MOVE, Vector2.ZERO, movement, buttons))
