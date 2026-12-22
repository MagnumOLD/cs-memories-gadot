class_name PmoveConfig extends Resource
## Physics constants for one movement simulation instance.
## Construct one and pass it to PmoveServerMovement/PmoveClientMovement._init(), or save one as a .tres and
## give it to a PmoveCharacter3D.
## CS 1.6 movement constants scaled to Godot metres (1 unit = 1m).
## Scripts load it by path (preload("res://addons/pmove/movement_config.gd")); the class name is
## for the inspector, and is prefixed so it can't collide with a game's own MovementConfig.

@export_group("Movement")
@export var max_speed      := 8.0       # 320 sv_units — sv_maxspeed
@export var stop_speed     := 2.5       # 100 sv_units — sv_stopspeed
@export var command_speed  := 10.0      # 400 sv_units — client cl_forwardspeed/cl_sidespeed
@export var accelerate     := 10.0      # sv_accelerate (dimensionless)
@export var air_accelerate := 10.0      # sv_airaccelerate (dimensionless)
@export var air_speed_cap  := 0.75      # 30 sv_units — max wishspeed for air addspeed check
@export var friction       := 4.0       # sv_friction (dimensionless)
@export var gravity        := 20.0      # 800 sv_units — sv_gravity
@export var jump_speed     := 6.7082    # sqrt(2*gravity*1.125) — jump height ≈ 1.125m
@export var ladder_speed   := 5.0       # 200 sv_units — MAX_CLIMB_SPEED
@export var ladder_jump    := 6.75      # 270 sv_units — ladder dismount push-off speed
@export var max_velocity   := 50.0      # 2000 sv_units — sv_maxvelocity
@export var water_speed    := 5.0       # 200 sv_units — swim speed
@export var water_friction := 1.0       # water movement still needs parity validation
@export var edge_friction := 2.0        # sv_edgefriction
@export var edge_check_distance := 0.4 # 16 GoldSrc Units
@export var edge_check_drop := 0.85    # 34 GoldSrc Units
@export var velocity_epsilon := 0.0025 # 0.1 GoldSrc Units/s
@export var walk_stop_speed := 0.025   # 1 GoldSrc Unit/s
@export var step_height    := 0.45      # 18 sv_units — sv_stepsize
@export var min_step_rise  := 0.003125  # ~3mm — minimum vertical rise to classify as a real step

@export_group("Crouch & walk")
@export var stand_height   := 1.8       # 72 sv_units — standing hull height
@export var crouch_height  := 1.25      # 50 sv_units — CS 1.6 crouched hull height
@export var crouch_air_lift := 0.45    # 18 sv_units — CS PM_Duck airborne origin shift
@export var stand_eye      := 1.325    # 53 sv_units — standing eye from feet (36 + 17 view offset)
@export var crouch_eye     := 0.75      # 30 sv_units — crouched eye from floor
@export var duck_mult      := 0.333     # PLAYER_DUCKING_MULTIPLIER
@export var walk_input_scale := 0.3    # cl_movespeedkey — scales client command axes, not weapon maxspeed
@export var duck_time      := 0.4       # TIME_TO_DUCK (seconds)
