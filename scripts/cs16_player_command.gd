extends RefCounted
class_name CS16PlayerCommand
## Device-independent player intent. Look deltas are radians; movement axes are GoldSrc input values.

enum Action {
	NONE,
	MOVE,
	USE,
	DROP,
	CYCLE_GRENADE,
	RELOAD,
	PRIMARY_ATTACK,
	PRIMARY_ATTACK_RELEASE,
	SECONDARY_ATTACK,
	TOGGLE_NIGHTVISION,
	LOOK,
}

enum MovementButton {
	JUMP = 1,
	CROUCH = 2,
	WALK = 4,
}

var action: Action = Action.NONE
var look_delta := Vector2.ZERO
var move_input := Vector2.ZERO
var buttons := 0


func _init(command_action: Action = Action.NONE, mouse_delta: Vector2 = Vector2.ZERO,
		movement_input: Vector2 = Vector2.ZERO, movement_buttons: int = 0) -> void:
	action = command_action
	look_delta = mouse_delta
	move_input = movement_input
	buttons = movement_buttons
