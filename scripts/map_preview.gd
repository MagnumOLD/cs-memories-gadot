extends Node3D
## Diagnostic map viewer only. This is deliberately not the final CS 1.6 player controller.

const MAP_PATH := "res://maps/imported/de_dust2.scn"
const CAMERA_START := Vector3(-11.2, -1.775, 61.6) # CT spawn origin + CS standing view offset (17 units at provisional scale)
const LOOK_YAW := 0.56
const LOOK_PITCH := -0.08

var preview_camera: Camera3D


func _ready() -> void:
	if not ResourceLoader.exists(MAP_PATH):
		push_error("Imported de_dust2 scene is missing. Run the project bootstrap workflow first.")
		return

	var packed_map := load(MAP_PATH) as PackedScene
	if packed_map == null:
		push_error("The imported de_dust2 scene could not be loaded.")
		return

	var map_instance := packed_map.instantiate()
	map_instance.name = "de_dust2"
	add_child(map_instance)

	_create_sun_light()
	_create_world_environment()

	preview_camera = Camera3D.new()
	preview_camera.name = "PreviewCamera"
	preview_camera.position = CAMERA_START
	preview_camera.rotation = Vector3(LOOK_PITCH, LOOK_YAW, 0.0)
	preview_camera.current = true
	preview_camera.fov = 90.0
	add_child(preview_camera)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	print("CS Memories: de_dust2 scene instantiated. Preview camera is free-fly; gameplay physics is not implemented.")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
		return

	if preview_camera == null:
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		preview_camera.rotate_y(-event.relative.x * 0.0025)
		preview_camera.rotate_object_local(Vector3.RIGHT, -event.relative.y * 0.0025)
		var rotation := preview_camera.rotation
		rotation.x = clampf(rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))
		preview_camera.rotation = rotation


func _process(delta: float) -> void:
	if preview_camera == null:
		return

	var direction := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		direction -= preview_camera.global_basis.z
	if Input.is_key_pressed(KEY_S):
		direction += preview_camera.global_basis.z
	if Input.is_key_pressed(KEY_A):
		direction -= preview_camera.global_basis.x
	if Input.is_key_pressed(KEY_D):
		direction += preview_camera.global_basis.x
	if Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_E):
		direction += Vector3.UP
	if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_Q):
		direction -= Vector3.UP

	if direction.length_squared() > 0.0:
		var speed := 4.0
		if Input.is_key_pressed(KEY_SHIFT):
			speed *= 2.0
		preview_camera.global_position += direction.normalized() * speed * delta



func _create_sun_light() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.light_color = Color(1.0, 0.98, 0.93)
	sun.light_energy = 1.0
	sun.shadow_enabled = false
	var sun_ray_direction := Vector3(-0.42, -0.52, 0.74).normalized()
	sun.basis = Basis.looking_at(sun_ray_direction, Vector3.UP)
	add_child(sun)


func _create_world_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.45

	var sky := Sky.new()
	var sky_material := PhysicalSkyMaterial.new()
	sky_material.turbidity = 4.0
	sky_material.rayleigh_coefficient = 1.5
	sky_material.mie_coefficient = 0.003
	sky_material.energy_multiplier = 1.25
	sky_material.use_debanding = true
	sky.sky_material = sky_material
	environment.sky = sky

	var world_environment := WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	add_child(world_environment)
