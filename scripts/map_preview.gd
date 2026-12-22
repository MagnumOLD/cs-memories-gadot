extends Node3D
## Diagnostic map viewer only. This is deliberately not the final CS 1.6 player controller.

const MAP_PATH := "res://maps/imported/de_dust2.scn"
const CAMERA_START := Vector3(-11.2, -1.5, 61.6)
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

	_create_world_environment()
	_create_cloud_field()
	_create_cloud_shadow_sun()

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



func _create_cloud_field() -> void:
	var cloud_script := load("res://scripts/sky_cloud_field.gd") as GDScript
	if cloud_script == null:
		push_error("The 3D sky cloud script could not be loaded.")
		return

	var cloud_field := cloud_script.new() as Node3D
	if cloud_field == null:
		push_error("The 3D sky cloud field could not be created.")
		return

	cloud_field.name = "SkyCloudField"
	add_child(cloud_field)



func _create_cloud_shadow_sun() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "CloudShadowSun"
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.light_energy = 0.28
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.42
	sun.shadow_bias = 0.035
	sun.shadow_normal_bias = 1.0
	sun.light_angular_distance = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 220.0
	sun.directional_shadow_fade_start = 0.9
	var sun_ray_direction := Vector3(-0.42, -0.52, 0.74).normalized()
	sun.basis = Basis.looking_at(sun_ray_direction, Vector3.UP)
	add_child(sun)

func _create_world_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.35

	var sky := Sky.new()
	var sky_material := ShaderMaterial.new()
	sky_material.shader = load("res://shaders/procedural_sky.gdshader") as Shader
	sky.sky_material = sky_material
	environment.sky = sky

	var world_environment := WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	add_child(world_environment)
