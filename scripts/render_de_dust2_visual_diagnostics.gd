extends SceneTree

const PREVIEW_SCENE_PATH := "res://scenes/de_dust2_preview.tscn"
const CAPTURE_SIZE := Vector2i(1280, 720)

func _initialize() -> void:
	call_deferred("_render_diagnostics")

func _render_diagnostics() -> void:
	root.size = CAPTURE_SIZE
	var packed := load(PREVIEW_SCENE_PATH) as PackedScene
	if packed == null:
		_fail("Could not load the playable de_dust2 preview scene.")
		return
	var preview := packed.instantiate()
	root.add_child(preview)
	for _frame in range(20):
		await process_frame

	var camera := Camera3D.new()
	camera.name = "DiagnosticCamera"
	camera.fov = 70.0
	camera.near = 0.05
	camera.far = 1000.0
	preview.add_child(camera)

	# GoldSrc NAV BombsiteB coordinates near the central floor/crate area,
	# converted with the project's (-X, Z, Y) axis mapping and 0.025 scale.
	camera.position = Vector3(40.0, 13.0, 68.0)
	camera.look_at(Vector3(40.0, 0.0, 68.0), Vector3.FORWARD)
	camera.make_current()
	for _frame in range(12):
		await process_frame
	_emit_capture("B_SITE", root.get_texture().get_image())

	camera.position = Vector3(40.0, 1.6, 68.0)
	camera.look_at(Vector3(40.0, 30.0, 68.0), Vector3.FORWARD)
	camera.make_current()
	for _frame in range(12):
		await process_frame
	_emit_capture("SKY_FROM_B", root.get_texture().get_image())

	print("Visual diagnostic captures completed.")
	quit(0)

func _emit_capture(label: String, image: Image) -> void:
	if image == null or image.is_empty():
		_fail("Viewport capture is empty: " + label)
		return
	var jpg := image.save_jpg_to_buffer(0.78)
	print("VISUAL_CAPTURE_" + label + "_BASE64_BEGIN")
	print(Marshalls.raw_to_base64(jpg))
	print("VISUAL_CAPTURE_" + label + "_BASE64_END")

func _fail(message: String) -> void:
	push_error("Visual diagnostic failed: " + message)
	quit(1)
