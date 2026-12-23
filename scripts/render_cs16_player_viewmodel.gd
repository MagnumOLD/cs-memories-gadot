extends SceneTree
## Captures the live first-person player with original CS16 weapon viewmodels on de_dust2.

const PREVIEW_SCENE_PATH := "res://scenes/de_dust2_preview.tscn"
const CAPTURE_SIZE := Vector2i(800, 450)
const OUTPUT_DIR := "res://cs16-viewmodel-live-captures"


func _initialize() -> void:
	call_deferred("_render")


func _render() -> void:
	root.size = CAPTURE_SIZE
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	var packed := load(PREVIEW_SCENE_PATH) as PackedScene
	if packed == null:
		_fail("Could not load the playable de_dust2 preview scene.")
		return
	var preview := packed.instantiate()
	root.add_child(preview)
	for _frame in range(35):
		await process_frame

	var player := preview.find_child("Player", true, false) as CharacterBody3D
	if player == null:
		_fail("The live player was not created in the preview scene.")
		return
	var camera := player.get_node_or_null("Camera3D") as Camera3D
	if camera == null:
		_fail("The live first-person camera is missing.")
		return
	var viewmodel: Node = camera.get_node_or_null("ViewModel")
	if viewmodel == null or not bool(viewmodel.get("animation_ready")):
		_fail("The live first-person viewmodel did not initialize.")
		return

	camera.make_current()
	var active_camera := camera.get_viewport().get_camera_3d()
	var model_instance := viewmodel.get("model_instance") as Node3D
	print("LIVE_VIEWMODEL_PLAYER_ROTATION ", player.rotation)
	print("LIVE_VIEWMODEL_CAMERA_LOCAL_ROTATION ", camera.rotation)
	print("LIVE_VIEWMODEL_CAMERA_GLOBAL_ROTATION ", camera.global_rotation)
	print("LIVE_VIEWMODEL_ACTIVE_CAMERA ", active_camera.get_path() if active_camera != null else "none")
	print("LIVE_VIEWMODEL_HOLDER_TRANSFORM ", viewmodel.transform)
	print("LIVE_VIEWMODEL_MODEL_TRANSFORM ", model_instance.transform if model_instance != null else Transform3D.IDENTITY)
	for _frame in range(12):
		await process_frame
	_save_capture("usp-idle")

	viewmodel.call("play_fire", false)
	for _frame in range(5):
		await process_frame
	_save_capture("usp-fire")

	viewmodel.call("play_reload")
	for _frame in range(12):
		await process_frame
	_save_capture("usp-reload")

	viewmodel.call("set_weapon", "glock18")
	for _frame in range(12):
		await process_frame
	_save_capture("glock18-idle")

	var controller := player.get_node_or_null("WeaponController") as CS16WeaponController
	if controller == null:
		_fail("The live CS16 weapon controller is missing for optic captures.")
		return
	controller.set("action_lock_until", 0.0)
	controller.set("next_fire_time", 0.0)
	if not controller.switch_weapon("awp"):
		_fail("Could not equip AWP for the live scope capture.")
		return
	controller.set("action_lock_until", 0.0)
	controller.set("next_fire_time", 0.0)
	if not controller.try_secondary():
		_fail("AWP scope did not activate for the live capture.")
		return
	for _frame in range(5):
		await process_frame
	_save_capture("awp-scope")

	controller.set("action_lock_until", 0.0)
	controller.set("next_fire_time", 0.0)
	if not controller.switch_weapon("aug"):
		_fail("Could not equip AUG for the live optic capture.")
		return
	controller.set("action_lock_until", 0.0)
	controller.set("next_fire_time", 0.0)
	if not controller.try_secondary():
		_fail("AUG optic did not activate for the live capture.")
		return
	for _frame in range(5):
		await process_frame
	_save_capture("aug-scope")

	print("Live CS16 first-person viewmodel and optic captures completed.")
	quit(0)


func _save_capture(label: String) -> void:
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		_fail("Live first-person capture is empty: " + label)
		return
	var path := "%s/%s.png" % [OUTPUT_DIR, label]
	var error := image.save_png(ProjectSettings.globalize_path(path))
	if error != OK:
		_fail("Could not save live first-person capture: " + path)
		return
	print("LIVE_VIEWMODEL_CAPTURE ", path)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
