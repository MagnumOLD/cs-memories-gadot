extends SceneTree

const ConfigFactory = preload("res://scripts/cs16_movement_config.gd")
const Movement = preload("res://addons/pmove/movement.gd")
const InputCommand = preload("res://addons/pmove/input_command.gd")
const UNIT := 0.025


func _initialize() -> void:
	var cfg = ConfigFactory.create()
	var simulation = Movement.Simulation.new(cfg)
	var state = Movement.MovementState.new()
	state.speed_scale = 240.0 / 320.0
	var command = InputCommand.new()
	command.move_input = Vector2(1.0, 0.0)

	_check(simulation.get_max_speed(state, command) / UNIT, 240.0, "unarmed run cap")
	_check(simulation.get_wish_speed(state, command) / UNIT, 240.0, "unarmed forward run")

	command.walk = true
	_check(simulation.get_wish_speed(state, command) / UNIT, 120.0, "walk forward command")
	command.move_input = Vector2(1.0, 1.0)
	_check(simulation.get_wish_speed(state, command) / UNIT, 169.7056, "diagonal walk command")

	state.is_crouched = true
	_check(simulation.get_max_speed(state, command) / UNIT, 240.0, "crouch keeps weapon maxspeed")
	_check(simulation.get_wish_speed(state, command) / UNIT, 56.47, "crouched diagonal walk command")
	command.walk = false
	_check(simulation.get_wish_speed(state, command) / UNIT, 133.2, "crouched forward run command")

	state.is_crouched = false
	state.speed_scale = 221.0 / 320.0
	command.walk = false
	command.move_input = Vector2(1.0, 0.0)
	_check(simulation.get_max_speed(state, command) / UNIT, 221.0, "AK-47 maxspeed")

	print("CS16 movement config audit passed.")
	quit(0)


func _check(actual: float, expected: float, label: String) -> void:
	if absf(actual - expected) > 0.05:
		push_error("%s: expected %.4f, got %.4f" % [label, expected, actual])
		quit(1)
