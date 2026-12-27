extends SceneTree
## Renders the scope masks and reticles independently of imported weapon meshes.

const CAPTURE_SIZE := Vector2i(800, 450)
const OUTPUT_DIR := "res://cs16-optic-captures"


func _initialize() -> void:
	call_deferred("_render")


func _render() -> void:
	root.size = CAPTURE_SIZE
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	var world := Node3D.new()
	world.name = "OpticPreviewWorld"
	root.add_child(world)
	var environment := WorldEnvironment.new()
	var environment_resource := Environment.new()
	environment_resource.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	environment_resource.sky = sky
	environment.environment = environment_resource
	world.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35.0, -25.0, 0.0)
	world.add_child(light)
	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 1.2, 8.0)
	world.add_child(camera)
	camera.look_at(Vector3.ZERO, Vector3.UP)
	camera.current = true
	for index in range(5):
		var target := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.8, 1.1, 0.45)
		target.mesh = mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.24 + float(index) * 0.11, 0.35, 0.48 - float(index) * 0.05)
		target.material_override = material
		target.position = Vector3(float(index - 2) * 1.5, 0.0, -float(index % 2) * 1.2)
		world.add_child(target)

	var layer := CanvasLayer.new()
	layer.layer = 20
	root.add_child(layer)
	var overlay := CS16ScopeOverlay.new()
	overlay.name = "ScopeOverlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(overlay)
	await process_frame
	await process_frame
	overlay.set_scope(true, "awp", 1)
	for _frame in range(3):
		await process_frame
	_save_capture("awp-scope")
	overlay.set_scope(true, "aug", 1)
	for _frame in range(3):
		await process_frame
	_save_capture("aug-scope")
	print("CS16 optic overlay captures completed.")
	quit(0)


func _save_capture(label: String) -> void:
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		push_error("Optic overlay capture is empty: " + label)
		quit(1)
		return
	var path := "%s/%s.png" % [OUTPUT_DIR, label]
	var error := image.save_png(ProjectSettings.globalize_path(path))
	if error != OK:
		push_error("Could not save optic overlay capture: " + path)
		quit(1)
		return
	print("CS16_OPTIC_CAPTURE ", path)
