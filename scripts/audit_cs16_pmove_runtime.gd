extends Node3D

const PLAYER_SCENE = preload("res://scenes/player.tscn")
const CONFIG = preload("res://scripts/cs16_movement_config.gd")

const PHASE_SETTLE := 0
const PHASE_STEP := 1
const PHASE_STEP_SETTLE := 2
const PHASE_JUMP_PRESS := 3
const PHASE_JUMP_ASCEND := 4
const PHASE_JUMP_LAND := 5
const PHASE_GROUND_DUCK := 6
const PHASE_GROUND_UNDUCK := 7
const PHASE_AIR_JUMP_PRESS := 8
const PHASE_AIR_JUMP_ASCEND := 9
const PHASE_AIR_DUCK := 10
const PHASE_AIR_UNDUCK := 11
const PHASE_EDGE := 12
const PHASE_RAMP := 13
const PHASE_LADDER := 14

var phase := PHASE_SETTLE
var phase_frames := 0
var failures := 0
var player
var edge_player
var ramp_player
var ladder_player
var feet_before_air_duck := 0.0


func _ready() -> void:
	Engine.physics_ticks_per_second = 60
	_add_box("Floor", Vector3(100.0, 1.0, 100.0), Vector3(0.0, -0.5, 0.0))
	_add_box("Step16Units", Vector3(10.0, 0.4, 12.0), Vector3(0.0, 0.2, -6.5))
	_add_box("EdgePlatform", Vector3(10.0, 0.5, 4.0), Vector3(20.0, 0.75, -1.0))

	player = PLAYER_SCENE.instantiate()
	player.config = CONFIG.create()
	player.game_speed_scale = 240.0 / 320.0
	player.read_input = false
	player.move_input = Vector2.ZERO
	player.jump = false
	player.crouch = false
	player.walk = false
	player.position = Vector3(0.0, 0.02, 0.0)
	add_child(player)
	player.contacts.unit = CONFIG.UNIT_SCALE

	edge_player = PLAYER_SCENE.instantiate()
	edge_player.config = CONFIG.create()
	edge_player.game_speed_scale = 240.0 / 320.0
	edge_player.read_input = false
	edge_player.move_input = Vector2.ZERO
	edge_player.position = Vector3(20.0, 1.02, -2.7)
	add_child(edge_player)
	edge_player.contacts.unit = CONFIG.UNIT_SCALE
	edge_player.set_physics_process(false)

	_add_convex_ramp()
	ramp_player = PLAYER_SCENE.instantiate()
	ramp_player.config = CONFIG.create()
	ramp_player.game_speed_scale = 240.0 / 320.0
	ramp_player.read_input = false
	ramp_player.move_input = Vector2.ZERO
	ramp_player.position = Vector3(-30.0, 0.02, -4.5)
	add_child(ramp_player)

	_add_ladder_area()
	ladder_player = PLAYER_SCENE.instantiate()
	ladder_player.config = CONFIG.create()
	ladder_player.game_speed_scale = 240.0 / 320.0
	ladder_player.read_input = false
	ladder_player.move_input = Vector2.ZERO
	ladder_player.ladder_layers = 4
	ladder_player.position = Vector3(30.0, 0.02, 0.0)
	add_child(ladder_player)


func _physics_process(_delta: float) -> void:
	phase_frames += 1
	match phase:
		PHASE_SETTLE:
			if phase_frames >= 7:
				_check(player.on_floor, "player settles on flat floor")
				_check_hull(72.0, 36.0, "standing hull is 32x32x72 Units")
				_check(player._body.has_ground_ahead(Vector3(0.0, 0.0, -1.0), 16.0 * CONFIG.UNIT_SCALE, 34.0 * CONFIG.UNIT_SCALE),
					"ground-ahead ray detects floor")
				player.move_input = Vector2(0.0, -1.0)
				_set_phase(PHASE_STEP)
		PHASE_STEP:
			if phase_frames >= 60:
				print("PMOVE step: position=", player.position, " floor=", player.on_floor, " velocity=", player.velocity)
				_check(player.position.z < -2.0, "player advances forward")
				_check(player.position.y > 0.25, "player steps onto a 16-Unit platform")
				_check(player.on_floor, "player remains grounded on step")
				_check(absf(player.velocity.z) <= 6.1 and absf(player.velocity.z) >= 5.0,
					"unarmed max speed is 240 Units/s (6 m/s)")
				player.move_input = Vector2.ZERO
				_set_phase(PHASE_STEP_SETTLE)
		PHASE_STEP_SETTLE:
			if phase_frames >= 20:
				player.jump = true
				_set_phase(PHASE_JUMP_PRESS)
		PHASE_JUMP_PRESS:
			if phase_frames >= 1:
				var expected_jump_velocity := sqrt(2.0 * 800.0 * 45.0) * CONFIG.UNIT_SCALE - 800.0 * CONFIG.UNIT_SCALE / 60.0
				_check(absf(player.velocity.y - expected_jump_velocity) < 0.02, "jump velocity includes both GoldSrc half-gravity steps around movement")
				player.jump = false
				_set_phase(PHASE_JUMP_ASCEND)
		PHASE_JUMP_ASCEND:
			if phase_frames >= 20:
				print("PMOVE jump peak: position=", player.position, " floor=", player.on_floor)
				_check(player.position.y > 0.8, "jump gains vertical height")
				_set_phase(PHASE_JUMP_LAND)
		PHASE_JUMP_LAND:
			if phase_frames >= 45:
				print("PMOVE landing: position=", player.position, " floor=", player.on_floor)
				_check(player.on_floor, "jump lands on raised platform")
				_check(absf(player.position.y - 0.4) < 0.08, "landing returns to step top")
				player.crouch = true
				_set_phase(PHASE_GROUND_DUCK)
		PHASE_GROUND_DUCK:
			if phase_frames >= 25:
				_check(player.is_crouched, "ground crouch switches hull after 0.4 seconds")
				_check(absf(player.eye_height - 0.75) < 0.02, "ground crouch reaches 30-Unit eye height")
				_check_hull(50.0, 25.0, "ground crouch hull is 32x32x50 Units")
				player.crouch = false
				_set_phase(PHASE_GROUND_UNDUCK)
		PHASE_GROUND_UNDUCK:
			if phase_frames >= 1:
				_check(not player.is_crouched, "ground uncrouch restores hull immediately")
				_check(absf(player.eye_height - 1.325) < 0.02, "ground uncrouch restores 53-Unit eye height")
				_check_hull(72.0, 36.0, "ground uncrouch restores 32x32x72 Units hull")
				player.jump = true
				_set_phase(PHASE_AIR_JUMP_PRESS)
		PHASE_AIR_JUMP_PRESS:
			if phase_frames >= 1:
				player.jump = false
				_set_phase(PHASE_AIR_JUMP_ASCEND)
		PHASE_AIR_JUMP_ASCEND:
			if phase_frames >= 4:
				_check(not player.on_floor, "player is airborne before air crouch")
				feet_before_air_duck = player.position.y
				player.crouch = true
				_set_phase(PHASE_AIR_DUCK)
		PHASE_AIR_DUCK:
			if phase_frames >= 1:
				_check(player.is_crouched, "air crouch switches hull immediately")
				_check(player.position.y - feet_before_air_duck > 0.40, "air crouch raises feet by 18 Units")
				_check_hull(50.0, 25.0, "air crouch uses 32x32x50 Units hull")
				player.crouch = false
				_set_phase(PHASE_AIR_UNDUCK)
		PHASE_AIR_UNDUCK:
			if phase_frames >= 1:
				_check(not player.is_crouched, "air uncrouch restores hull when headroom exists")
				_check_hull(72.0, 36.0, "air uncrouch restores 32x32x72 Units hull")
				_set_phase(PHASE_EDGE)
		PHASE_EDGE:
			if phase_frames >= 3:
				_check(not edge_player._body.has_ground_ahead(Vector3(0.0, 0.0, -1.0), 16.0 * CONFIG.UNIT_SCALE, 34.0 * CONFIG.UNIT_SCALE),
					"ground-ahead ray detects platform edge")
				ramp_player.move_input = Vector2(0.0, -1.0)
				_set_phase(PHASE_RAMP)
		PHASE_RAMP:
			if phase_frames >= 60:
				_check(ramp_player.on_floor, "player remains grounded while traversing a ramp")
				_check(ramp_player.position.y > 0.8 and ramp_player.position.y < 2.8,
					"player climbs a 20-degree ramp without snapping or falling")
				ladder_player.move_input = Vector2(0.0, -1.0)
				_set_phase(PHASE_LADDER)
		PHASE_LADDER:
			if phase_frames >= 12:
				_check(ladder_player.on_ladder, "ladder Area3D is detected at player waist")
				_check(ladder_player.position.y > 0.5, "player climbs vertically using GoldSrc ladder movement")
				_finish()


func _add_convex_ramp() -> void:
	var body := StaticBody3D.new()
	body.name = "Ramp20Degrees"
	body.collision_layer = 1
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array([
		Vector3(-5.0, 0.0, -6.0), Vector3(5.0, 0.0, -6.0),
		Vector3(-5.0, 0.0, -18.0), Vector3(5.0, 0.0, -18.0),
		Vector3(-5.0, 0.35, -6.0), Vector3(5.0, 0.35, -6.0),
		Vector3(-5.0, 4.7, -18.0), Vector3(5.0, 4.7, -18.0),
	])
	collision.shape = shape
	body.add_child(collision)
	body.position = Vector3(-30.0, 0.0, 0.0)
	add_child(body)


func _add_ladder_area() -> void:
	var area := Area3D.new()
	area.name = "GoldSrcLadderVolume"
	area.collision_layer = 4
	area.collision_mask = 0
	area.position = Vector3(30.0, 1.0, 0.0)
	area.set_meta(&"ladder_normal", Vector3(0.0, 0.0, 1.0))
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0, 3.0, 2.0)
	collision.shape = shape
	area.add_child(collision)
	add_child(area)


func _add_box(node_name: String, size: Vector3, position: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = position
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


func _set_phase(next_phase: int) -> void:
	phase = next_phase
	phase_frames = 0


func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)


func _finish() -> void:
	player.set_physics_process(false)
	if edge_player != null:
		edge_player.set_physics_process(false)
	if ramp_player != null:
		ramp_player.set_physics_process(false)
	if ladder_player != null:
		ladder_player.set_physics_process(false)
	if failures > 0:
		push_error("CS16 pmove runtime audit failed with %d error(s)." % failures)
		get_tree().quit(1)
		return
	print("CS16 pmove runtime audit passed.")
	get_tree().quit(0)


func _check_hull(height_units: float, center_units: float, label: String) -> void:
	var collision := player.get_node("CollisionShape3D") as CollisionShape3D
	var shape := collision.shape as BoxShape3D
	_check(shape != null, label + " uses BoxShape3D")
	if shape == null:
		return
	_check(absf(shape.size.x / CONFIG.UNIT_SCALE - 32.0) < 0.05, label + " keeps 32-Unit X width")
	_check(absf(shape.size.z / CONFIG.UNIT_SCALE - 32.0) < 0.05, label + " keeps 32-Unit Z width")
	_check(absf(shape.size.y / CONFIG.UNIT_SCALE - height_units) < 0.05, label + " has correct height")
	_check(absf(collision.position.y / CONFIG.UNIT_SCALE - center_units) < 0.05, label + " has correct feet-relative center")
