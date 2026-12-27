extends RefCounted
class_name CS16PlayerCommand
## Serializable intent boundary between local input and authoritative gameplay.

enum Action {
	NONE,
	USE,
	DROP,
	CYCLE_GRENADE,
	RELOAD,
	PRIMARY_ATTACK,
	PRIMARY_ATTACK_RELEASE,
	SECONDARY_ATTACK,
	TOGGLE_NIGHTVISION,
	TOGGLE_DEBUG_CAMERA,
	LOOK,
}

var action: Action = Action.NONE
var look_delta := Vector2.ZERO


func _init(command_action: Action = Action.NONE, mouse_delta: Vector2 = Vector2.ZERO) -> void:
	action = command_action
	look_delta = mouse_delta
