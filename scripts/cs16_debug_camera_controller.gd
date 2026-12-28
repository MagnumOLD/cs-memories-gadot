extends Node
class_name CS16DebugCameraController
## Owns the optional free-fly inspection camera.

const MATCH_STATE_SCRIPT := preload("res://scripts/cs16_match_state.gd")
var player: CharacterBody3D
var player_camera: Camera3D
var preview_camera: Camera3D
var match_state: CS16MatchState
var active := false

func configure(controlled_player: CharacterBody3D, controlled_camera: Camera3D, observer_camera: Camera3D, state: CS16MatchState) -> void:
	set_process(false)
	player = controlled_player
	player_camera = controlled_camera
	preview_camera = observer_camera
	match_state = state

func set_active(value: bool) -> void:
	active = value

func toggle() -> void:
	if match_state != null and match_state.team == MATCH_STATE_SCRIPT.Team.SPECTATOR:
		return
	if player == null or player_camera == null or preview_camera == null:
		return
	if not _is_player_alive():
		if not active:
			enter_death_spectator()
		return
	active = not active
	if active:
		preview_camera.global_transform = player_camera.global_transform
		preview_camera.make_current()
		player.set_physics_process(false)
	else:
		player.set_physics_process(true)
		player_camera.make_current()


func enter_death_spectator() -> void:
	if player == null or player_camera == null or preview_camera == null:
		return
	active = true
	player.set_physics_process(false)
	var focus := player.global_position + Vector3.UP * 0.9
	preview_camera.global_position = player.global_position + player.global_basis.z * 2.8 + Vector3.UP * 1.25
	preview_camera.look_at(focus, Vector3.UP)
	preview_camera.make_current()


func _is_player_alive() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var damageable := player.get_node_or_null("CS16Damageable") as CS16Damageable
	return damageable != null and damageable.is_alive

func rotate_camera(mouse_delta: Vector2, invert_y: float = 1.0) -> void:
	if not active or preview_camera == null:
		return
	preview_camera.rotate_y(-mouse_delta.x * 0.0025)
	preview_camera.rotate_object_local(Vector3.RIGHT, -mouse_delta.y * 0.0025 * invert_y)
	var camera_rotation := preview_camera.rotation
	camera_rotation.x = clampf(camera_rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))
	preview_camera.rotation = camera_rotation

func update(delta: float) -> void:
	if not active or preview_camera == null:
		return
	var direction := Vector3.ZERO
	if Input.is_action_pressed("cs_move_forward"):
		direction -= preview_camera.global_basis.z
	if Input.is_action_pressed("cs_move_back"):
		direction += preview_camera.global_basis.z
	if Input.is_action_pressed("cs_move_left"):
		direction -= preview_camera.global_basis.x
	if Input.is_action_pressed("cs_move_right"):
		direction += preview_camera.global_basis.x
	if Input.is_action_pressed("cs_jump"):
		direction += Vector3.UP
	if Input.is_action_pressed("cs_crouch"):
		direction -= Vector3.UP
	if direction.length_squared() > 0.0:
		var speed := 4.0
		if Input.is_action_pressed("cs_walk"):
			speed *= 2.0
		preview_camera.global_position += direction.normalized() * speed * delta
