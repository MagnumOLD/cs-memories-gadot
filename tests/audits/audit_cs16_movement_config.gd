extends SceneTree

class MockBody:
	extends RefCounted
	var can_stand := true

	var ground_ahead := true

	func has_headroom(_rise: float, _from_offset: Vector3 = Vector3.ZERO) -> bool:
		return can_stand

	func has_ground_ahead(_velocity: Vector3, _distance: float, _drop: float) -> bool:
		return ground_ahead


const ConfigFactory = preload("res://scripts/cs16_movement_config.gd")
const Movement = preload("res://addons/pmove/movement.gd")
const InputCommand = preload("res://addons/pmove/input_command.gd")
const UNIT := 0.025

var failures := 0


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
	_check(simulation.get_wish_speed(state, command) / UNIT, 120.0, "diagonal walk command matches forward speed")
	command.move_input = Vector2(0.5, 0.5)
	_check(simulation.get_wish_speed(state, command) / UNIT, 60.0, "partial diagonal walk uses the strongest command axis")
	command.move_input = Vector2(1.0, 1.0)
	command.walk = false
	_check(simulation.get_wish_speed(state, command) / UNIT, 240.0, "diagonal run command matches forward speed")
	command.walk = true

	state.is_crouched = true
	state.duck_command_active = true
	_check(simulation.get_max_speed(state, command) / UNIT, 240.0, "crouch keeps weapon maxspeed")
	_check(simulation.get_wish_speed(state, command) / UNIT, 39.96, "crouched diagonal walk matches forward speed")
	command.move_input = Vector2(0.5, 0.5)
	_check(simulation.get_wish_speed(state, command) / UNIT, 19.98, "partial crouched diagonal walk uses the strongest command axis")
	command.move_input = Vector2(1.0, 1.0)
	command.walk = false
	_check(simulation.get_wish_speed(state, command) / UNIT, 133.2, "crouched diagonal run matches forward speed")
	command.move_input = Vector2(1.0, 0.0)
	_check(simulation.get_wish_speed(state, command) / UNIT, 133.2, "crouched forward run command")


	state.is_crouched = false
	state.duck_command_active = false
	state.speed_scale = 221.0 / 320.0
	command.walk = false
	command.move_input = Vector2(1.0, 0.0)
	_check(simulation.get_max_speed(state, command) / UNIT, 221.0, "AK-47 maxspeed")

	var jump_command = InputCommand.new()
	jump_command.jump = true
	jump_command.delta = 1.0 / 60.0
	var jump_state = Movement.MovementState.new()
	jump_state.on_floor = true
	jump_state.speed_scale = 240.0 / 320.0
	simulation.normal_movement(MockBody.new(), jump_state, jump_command)
	_check(jump_state.is_jumping as int, 1.0, "ground jump starts")
	_check(jump_state.velocity.y / UNIT, cfg.jump_speed / UNIT - 800.0 / 120.0, "jump applies the first half-gravity step before movement")

	var below_bhop_cap = Movement.MovementState.new()
	below_bhop_cap.on_floor = true
	below_bhop_cap.speed_scale = 240.0 / 320.0
	below_bhop_cap.velocity = Vector3(9.0, 0.0, 0.0)
	simulation.normal_movement(MockBody.new(), below_bhop_cap, jump_command)
	_check(below_bhop_cap.velocity.x / UNIT, 360.0, "bunnyhop cap leaves pre-jump speed below 1.7x maxspeed unchanged")

	var above_bhop_cap = Movement.MovementState.new()
	above_bhop_cap.on_floor = true
	above_bhop_cap.speed_scale = 240.0 / 320.0
	above_bhop_cap.velocity = Vector3(12.0, 0.0, 0.0)
	simulation.normal_movement(MockBody.new(), above_bhop_cap, jump_command)
	_check(above_bhop_cap.velocity.x / UNIT, 240.0 * 1.7 * 0.65, "vanilla PM_PreventMegaBunnyJumping caps pre-jump horizontal speed")
	_check(above_bhop_cap.velocity.y / UNIT, cfg.jump_speed / UNIT - 800.0 / 120.0, "bunnyhop cap runs before vertical jump impulse and pre-move half gravity")

	var friction_state = Movement.MovementState.new()
	friction_state.on_floor = true
	friction_state.velocity = Vector3(100.0 * UNIT, 0.0, 0.0)
	var normal_ground := MockBody.new()
	normal_ground.ground_ahead = true
	simulation.apply_friction(normal_ground, friction_state, 0.01)
	_check(friction_state.velocity.x / UNIT, 96.0, "normal ground friction")
	friction_state.velocity = Vector3(100.0 * UNIT, 0.0, 0.0)
	var edge_ground := MockBody.new()
	edge_ground.ground_ahead = false
	simulation.apply_friction(edge_ground, friction_state, 0.01)
	_check(friction_state.velocity.x / UNIT, 92.0, "edge friction multiplier")

	# GoldSrc PM_Accelerate: ground acceleration is bounded by the remaining
	# wishspeed, so a body already at the requested speed is not accelerated.
	var ground_accel_state = Movement.MovementState.new()
	simulation.ground_accelerate(ground_accel_state, Vector3.RIGHT, 6.0, 0.01)
	_check(ground_accel_state.velocity.x / UNIT, 24.0, "ground acceleration rate")
	ground_accel_state.velocity.x = 6.0
	simulation.ground_accelerate(ground_accel_state, Vector3.RIGHT, 6.0, 0.01)
	_check(ground_accel_state.velocity.x / UNIT, 240.0, "ground acceleration stops at wishspeed")

	# GoldSrc PM_AirAccelerate caps wishspeed for the addspeed test (30 Units/s),
	# but computes acceleration using the original uncapped wishspeed.
	var air_accel_state = Movement.MovementState.new()
	simulation.air_accelerate(air_accel_state, Vector3.RIGHT, 6.0, 0.01)
	_check(air_accel_state.velocity.x / UNIT, 24.0, "air acceleration uses uncapped wishspeed for acceleration")
	simulation.air_accelerate(air_accel_state, Vector3.RIGHT, 6.0, 0.01)
	_check(air_accel_state.velocity.x / UNIT, 30.0, "air acceleration caps addspeed at 30 Units/s")
	air_accel_state.velocity.x = 20.0 * UNIT
	simulation.air_accelerate(air_accel_state, Vector3.RIGHT, 6.0, 0.01)
	_check(air_accel_state.velocity.x / UNIT, 30.0, "air acceleration can add speed while below the air cap")

	# PM_Friction's stop-speed control and 0.1-Unit epsilon are easy to regress.
	var slow_friction_state = Movement.MovementState.new()
	slow_friction_state.on_floor = true
	slow_friction_state.velocity = Vector3(50.0 * UNIT, 0.0, 0.0)
	simulation.apply_friction(normal_ground, slow_friction_state, 0.01)
	_check(slow_friction_state.velocity.x / UNIT, 46.0, "ground friction uses sv_stopspeed below 100 Units/s")
	slow_friction_state.velocity = Vector3(0.05 * UNIT, 0.0, 0.0)
	simulation.apply_friction(normal_ground, slow_friction_state, 0.01)
	_check(slow_friction_state.velocity.x / UNIT, 0.05, "ground friction preserves velocity below 0.1 Units/s")
	slow_friction_state.velocity = Vector3(100.0 * UNIT, 0.0, 0.0)
	slow_friction_state.no_friction = true
	simulation.apply_friction(normal_ground, slow_friction_state, 0.01)
	_check(slow_friction_state.velocity.x / UNIT, 100.0, "no_friction suppresses PM_Friction")

	# sv_maxvelocity clamps each axis independently, not the vector magnitude.
	var clamp_state = Movement.MovementState.new()
	clamp_state.velocity = Vector3(60.0, -70.0, 10.0)
	simulation.clamp_velocity(clamp_state)
	_check(clamp_state.velocity.x / cfg.max_velocity, 1.0, "max velocity clamps positive X component")
	_check(clamp_state.velocity.y / cfg.max_velocity, -1.0, "max velocity clamps negative Y component")
	_check(clamp_state.velocity.z / cfg.max_velocity, 10.0 / cfg.max_velocity, "max velocity leaves in-range Z component unchanged")

	var body := MockBody.new()
	var duck_state = Movement.MovementState.new()
	duck_state.on_floor = true
	duck_state.eye_y = cfg.stand_eye
	var duck_command = InputCommand.new()
	duck_command.crouch = true
	duck_command.delta = cfg.duck_time * 0.5
	simulation.update_crouch(body, duck_state, duck_command)
	_check(duck_state.is_crouched as int, 0.0, "ground duck keeps standing hull during transition")
	_check(duck_state.eye_y / UNIT, 41.5, "ground duck spline midpoint")
	_check(duck_state.duck_command_active as int, 1.0, "ground duck command scaling starts immediately")
	duck_command.delta = cfg.duck_time * 0.5
	simulation.update_crouch(body, duck_state, duck_command)
	_check(duck_state.is_crouched as int, 1.0, "ground duck switches hull after TIME_TO_DUCK")
	_check(duck_state.eye_y / UNIT, 30.0, "ground duck final eye height")
	duck_command.crouch = false
	simulation.update_crouch(body, duck_state, duck_command)
	_check(duck_state.is_crouched as int, 0.0, "PM_UnDuck restores standing hull immediately")
	_check(duck_state.eye_y / UNIT, 53.0, "PM_UnDuck restores standing eye immediately")
	_check(duck_state.duck_command_active as int, 0.0, "PM_UnDuck clears crouch command scaling on the same tick")

	var cancel_state = Movement.MovementState.new()
	cancel_state.on_floor = true
	cancel_state.eye_y = cfg.stand_eye
	var cancel_command = InputCommand.new()
	cancel_command.crouch = true
	cancel_command.delta = cfg.duck_time * 0.25
	simulation.update_crouch(body, cancel_state, cancel_command)
	_check(cancel_state.duck_transition_active as int, 1.0, "early ground duck starts its transition")
	_check(cancel_state.duck_command_active as int, 1.0, "early ground duck immediately scales command speed")
	cancel_command.crouch = false
	cancel_command.delta = 1.0 / 60.0
	simulation.update_crouch(body, cancel_state, cancel_command)
	_check(cancel_state.duck_transition_active as int, 0.0, "releasing duck cancels an unfinished transition")
	_check(cancel_state.duck_command_active as int, 0.0, "cancelled duck clears command scaling immediately")
	_check(cancel_state.eye_y / UNIT, 53.0, "cancelled duck restores standing eye immediately")

	var air_state = Movement.MovementState.new()
	air_state.on_floor = false
	air_state.eye_y = cfg.stand_eye
	duck_command.crouch = true
	simulation.update_crouch(body, air_state, duck_command)
	_check(air_state.position.y / UNIT, 18.0, "air duck raises feet by 18 Units")
	_check(air_state.is_crouched as int, 1.0, "air duck switches hull immediately")
	_check(air_state.eye_y / UNIT, 30.0, "air duck eye height is immediate")

	body.can_stand = false
	duck_command.crouch = false
	simulation.update_crouch(body, air_state, duck_command)
	_check(air_state.is_crouched as int, 1.0, "blocked PM_UnDuck keeps crouch hull")
	_check(air_state.duck_command_active as int, 1.0, "blocked PM_UnDuck keeps duck command scaling")

	if failures > 0:
		push_error("CS16 movement config audit failed with %d error(s)." % failures)
		quit(1)
		return
	print("CS16 movement config audit passed.")
	quit(0)


func _check(actual: float, expected: float, label: String) -> void:
	if absf(actual - expected) > 0.05:
		failures += 1
		push_error("%s: expected %.4f, got %.4f" % [label, expected, actual])
