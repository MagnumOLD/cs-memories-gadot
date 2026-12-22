extends SceneTree

const PLAYER_SCENE = preload("res://scenes/player.tscn")
const CONFIG = preload("res://scripts/cs16_movement_config.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Engine.physics_ticks_per_second = 60
	var world := Node3D.new()
	root.add_child(world)

	_add_box(world, "Floor", Vector3(100.0, 1.0, 100.0), Vector3(0.0, -0.5, 0.0))
	_add_box(world, "Step16Units", Vector3(10.0, 0.4, 12.0), Vector3(0.0, 0.2, -6.5))
	_add_box(world, "EdgePlatform", Vector3(10.0, 0.5, 4.0), Vector3(20.0, 0.75, -1.0))

	var player = PLAYER_SCENE.instantiate()
	player.config = CONFIG.create()
	player.read_input = false
	player.move_input = Vector2.ZERO
	player.jump = false
	player.crouch = false
	player.walk = false
	player.position = Vector3(0.0, 0.02, 0.0)
	world.add_child(player)
	player.contacts.unit = CONFIG.UNIT_SCALE
	player.game_speed_scale = 240.0 / 320.0

	await _wait_frames(5)
	print("PMOVE initial: position=", player.position, " floor=", player.is_on_floor(), " velocity=", player.velocity)
	_check(player.is_on_floor(), "player settles on flat floor")
	_check(player._body.has_ground_ahead(Vector3(0.0, 0.0, -1.0), 16.0 * CONFIG.UNIT_SCALE, 34.0 * CONFIG.UNIT_SCALE),
		"ground-ahead ray detects floor")

	player.move_input = Vector2(0.0, -1.0)
	await _wait_frames(60)
	print("PMOVE after step: position=", player.position, " floor=", player.is_on_floor(), " velocity=", player.velocity)
	_check(player.position.z < -2.0, "player advances forward")
	_check(player.position.y > 0.25, "player steps onto a 16-Unit platform")
	_check(absf(player.velocity.z) <= 6.1 and absf(player.velocity.z) >= 5.0,
		"unarmed max speed is 240 Units/s (6 m/s)")
	_check(player.is_on_floor(), "player remains grounded on step")

	player.move_input = Vector2.ZERO
	await _wait_frames(20)
	player.jump = true
	await _wait_frames(1)
	player.jump = false
	await _wait_frames(20)
	print("PMOVE jump peak: position=", player.position, " floor=", player.is_on_floor(), " velocity=", player.velocity)
	_check(player.position.y > 0.8, "jump gains vertical height")
	await _wait_frames(45)
	print("PMOVE after landing: position=", player.position, " floor=", player.is_on_floor(), " velocity=", player.velocity)
	_check(player.is_on_floor(), "jump lands on raised platform")
	_check(absf(player.position.y - 0.4) < 0.08, "landing returns to step top")

	player.crouch = true
	await _wait_frames(24)
	print("PMOVE crouched: position=", player.position, " floor=", player.is_on_floor(), " eye=", player.eye_height)
	_check(player.state.is_crouched, "ground crouch switches hull after 0.4 seconds")
	_check(absf(player.eye_height - 0.75) < 0.02, "ground crouch reaches 30-Unit eye height")
	player.crouch = false
	await _wait_frames(1)
	_check(not player.state.is_crouched, "ground uncrouch restores hull immediately")
	_check(absf(player.eye_height - 1.325) < 0.02, "ground uncrouch restores 53-Unit eye height")

	player.jump = true
	await _wait_frames(1)
	player.jump = false
	await _wait_frames(3)
	var feet_before_air_duck: float = player.position.y
	player.crouch = true
	await _wait_frames(1)
	_check(player.state.is_crouched, "air crouch switches hull immediately")
	_check(player.position.y - feet_before_air_duck > 0.40, "air crouch raises feet by 18 Units")
	player.crouch = false
	await _wait_frames(1)
	_check(not player.state.is_crouched, "air uncrouch restores hull when headroom exists")

	var edge_player = PLAYER_SCENE.instantiate()
	edge_player.config = CONFIG.create()
	edge_player.read_input = false
	edge_player.move_input = Vector2.ZERO
	edge_player.position = Vector3(20.0, 1.02, -2.7)
	world.add_child(edge_player)
	edge_player.contacts.unit = CONFIG.UNIT_SCALE
	edge_player.game_speed_scale = 240.0 / 320.0
	edge_player.set_physics_process(false)
	await _wait_frames(2)
	_check(not edge_player._body.has_ground_ahead(Vector3(0.0, 0.0, -1.0), 16.0 * CONFIG.UNIT_SCALE, 34.0 * CONFIG.UNIT_SCALE),
		"ground-ahead ray detects platform edge")

	if failures > 0:
		push_error("CS16 pmove runtime audit failed with %d error(s)." % failures)
		quit(1)
		return
	print("CS16 pmove runtime audit passed.")
	quit(0)


func _add_box(parent: Node3D, node_name: String, size: Vector3, position: Vector3) -> void:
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
	parent.add_child(body)


func _wait_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame
	await process_frame


func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)
