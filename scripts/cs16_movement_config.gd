extends RefCounted
## CS 1.6 movement constants expressed in Godot units.
## BSP-to-Godot map scale 0.025 is measured from non-sky source faces.
## Player visual proportions and animation alignment still require independent verification.

const UNIT_SCALE := 0.025
const PmoveConfig = preload("res://addons/pmove/movement_config.gd")


static func create() -> Resource:
	var cfg = PmoveConfig.new()
	cfg.max_speed = 320.0 * UNIT_SCALE
	cfg.stop_speed = 100.0 * UNIT_SCALE
	cfg.command_speed = 400.0 * UNIT_SCALE
	cfg.accelerate = 10.0
	cfg.air_accelerate = 10.0
	cfg.air_speed_cap = 30.0 * UNIT_SCALE
	cfg.friction = 4.0
	cfg.gravity = 800.0 * UNIT_SCALE
	cfg.jump_speed = sqrt(2.0 * 800.0 * 45.0) * UNIT_SCALE
	cfg.ladder_speed = 200.0 * UNIT_SCALE
	cfg.ladder_jump = 270.0 * UNIT_SCALE
	cfg.max_velocity = 2000.0 * UNIT_SCALE
	cfg.water_speed = 200.0 * UNIT_SCALE
	cfg.water_friction = 1.0
	cfg.edge_friction = 2.0
	cfg.edge_check_distance = 16.0 * UNIT_SCALE
	cfg.edge_check_drop = 34.0 * UNIT_SCALE
	cfg.velocity_epsilon = 0.1 * UNIT_SCALE
	cfg.walk_stop_speed = 1.0 * UNIT_SCALE
	cfg.step_height = 18.0 * UNIT_SCALE
	cfg.stand_height = 72.0 * UNIT_SCALE
	cfg.crouch_height = 50.0 * UNIT_SCALE
	cfg.stand_eye = 53.0 * UNIT_SCALE
	cfg.crouch_eye = 30.0 * UNIT_SCALE
	cfg.crouch_air_lift = 18.0 * UNIT_SCALE
	cfg.duck_mult = 0.333
	cfg.walk_input_scale = 0.3
	cfg.duck_time = 0.4
	return cfg
