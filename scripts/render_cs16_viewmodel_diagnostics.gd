extends SceneTree
## Renders isolated original CS16 viewmodels at four camera-relative yaw angles for visual orientation review.

const VIEWPORT_SIZE := Vector2i(640, 360)
const OUTPUT_DIR := "res://cs16-viewmodel-diagnostics"
const VIEWMODEL_LAYER := 4


func _initialize() -> void:
	call_deferred("_render")


func _render() -> void:
	root.size = VIEWPORT_SIZE
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))

	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.10, 0.12, 0.15)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.8, 0.8, 0.8)
	environment.ambient_light_energy = 1.0
	var world := WorldEnvironment.new()
	world.environment = environment
	root.add_child(world)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35.0, -25.0, 0.0)
	light.light_energy = 1.2
	root.add_child(light)

	var camera := Camera3D.new()
	camera.fov = 90.0
	camera.near = 0.01
	camera.far = 5.0
	camera.cull_mask = VIEWMODEL_LAYER
	root.add_child(camera)
	camera.make_current()

	for weapon in ["glock18", "usp"]:
		var angles := [-60.0, -45.0, -30.0, 0.0, 30.0, 45.0, 60.0] if weapon == "glock18" else [-45.0, 45.0]
		for angle in angles:
			var packed := load("res://models/weapons/%s/viewmodel.scn" % weapon) as PackedScene
			if packed == null:
				_fail("Missing viewmodel scene for " + weapon)
				return
			var holder := Node3D.new()
			holder.name = "ViewModelHolder"
			holder.rotation.y = deg_to_rad(angle)
			holder.position = Vector3(0.0, 0.0, -0.5)
			camera.add_child(holder)
			var model := packed.instantiate() as Node3D
			if model == null:
				_fail("Viewmodel root is not Node3D for " + weapon)
				return
			_set_visual_layers(model, VIEWMODEL_LAYER)
			_disable_shadows(model)
			holder.add_child(model)

			for _frame in range(4):
				await process_frame
			var image := root.get_texture().get_image()
			if image == null or image.is_empty():
				_fail("Could not capture " + weapon + " yaw " + str(angle))
				return
			var path := "%s/%s-yaw-%s.png" % [OUTPUT_DIR, weapon, str(int(angle)).replace("-", "m")]
			var error := image.save_png(ProjectSettings.globalize_path(path))
			if error != OK:
				_fail("Could not save diagnostic image: " + path)
				return
			print("VIEWMODEL_CAPTURE ", path, " yaw=", angle)
			holder.queue_free()
			await process_frame

	print("CS16 viewmodel orientation captures completed.")
	quit(0)


func _set_visual_layers(node: Node, layer_mask: int) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = layer_mask
	for child in node.get_children():
		_set_visual_layers(child, layer_mask)


func _disable_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_disable_shadows(child)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
