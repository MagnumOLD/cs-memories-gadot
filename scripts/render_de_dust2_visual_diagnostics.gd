extends SceneTree

const PREVIEW_SCENE_PATH := "res://scenes/de_dust2_preview.tscn"
const CAPTURE_SIZE := Vector2i(800, 450)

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

	camera.position = Vector3(40.0, 13.0, 68.0)
	camera.look_at(Vector3(40.0, 0.0, 68.0), Vector3.FORWARD)
	camera.make_current()
	for _frame in range(12):
		await process_frame
	_emit_capture("B_SITE", root.get_texture().get_image())

	# Controlled A/B captures isolate the baked sky share from the dynamic sun.
	var sun := preview.find_child("SunLight", true, false) as DirectionalLight3D
	if sun != null:
		var original_sun_energy := sun.light_energy
		sun.light_energy = 0.0
		for _frame in range(12):
			await process_frame
		_emit_capture("B_SITE_NO_DYNAMIC_SUN", root.get_texture().get_image())
		sun.light_energy = 2.0
		for _frame in range(12):
			await process_frame
		_emit_capture("B_SITE_HIGH_DYNAMIC_SUN", root.get_texture().get_image())
		sun.light_energy = original_sun_energy

	for node in preview.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var material := mesh_instance.mesh.surface_get_material(surface_index) as ShaderMaterial
			if material != null and material.shader != null and material.shader.code.contains("cs16_sun_hook.gdshaderinc"):
				material.set_shader_parameter("cs16_baked_sky_light", Vector3.ZERO)
	for _frame in range(12):
		await process_frame
	_emit_capture("B_SITE_NO_BAKED_SKY", root.get_texture().get_image())
	if sun != null:
		sun.light_energy = 2.0
		for _frame in range(12):
			await process_frame
		_emit_capture("B_SITE_NO_BAKED_SKY_HIGH_SUN", root.get_texture().get_image())
		if sun != null:
			for dynamic_sun_energy in [0.5, 0.75, 1.0]:
				sun.light_energy = dynamic_sun_energy
				for _frame in range(12):
					await process_frame
				var energy_capture_name := "B_SITE_NO_BAKED_SKY_SUN_%03d" % int(round(dynamic_sun_energy * 100.0))
				_emit_capture(energy_capture_name, root.get_texture().get_image())
			sun.light_energy = 0.2692

	for baked_sky_multiplier in [0.35, 0.25, 0.15]:
		for node in preview.find_children("*", "MeshInstance3D", true, false):
			var mesh_instance := node as MeshInstance3D
			if mesh_instance == null or mesh_instance.mesh == null:
				continue
			for surface_index in range(mesh_instance.mesh.get_surface_count()):
				var material := mesh_instance.mesh.surface_get_material(surface_index) as ShaderMaterial
				if material != null and material.shader != null and material.shader.code.contains("cs16_sun_hook.gdshaderinc"):
					material.set_shader_parameter("cs16_baked_sky_light", Vector3.ONE * baked_sky_multiplier)
		for _frame in range(12):
			await process_frame
		var capture_name := "B_SITE_SKY_%03d" % int(round(baked_sky_multiplier * 100.0))
		_emit_capture(capture_name, root.get_texture().get_image())

	if sun != null:
		sun.light_energy = 0.75
		for baked_sky_multiplier in [0.15, 0.10]:
			for node in preview.find_children("*", "MeshInstance3D", true, false):
				var mesh_instance := node as MeshInstance3D
				if mesh_instance == null or mesh_instance.mesh == null:
					continue
				for surface_index in range(mesh_instance.mesh.get_surface_count()):
					var material := mesh_instance.mesh.surface_get_material(surface_index) as ShaderMaterial
					if material != null and material.shader != null and material.shader.code.contains("cs16_sun_hook.gdshaderinc"):
						material.set_shader_parameter("cs16_baked_sky_light", Vector3.ONE * baked_sky_multiplier)
			for _frame in range(12):
				await process_frame
			var capture_name := "B_SITE_SKY_%03d_SUN_075" % int(round(baked_sky_multiplier * 100.0))
			_emit_capture(capture_name, root.get_texture().get_image())
		sun.light_energy = 0.2692

	camera.position = Vector3(40.0, 1.6, 68.0)
	camera.look_at(Vector3(40.0, 30.0, 68.0), Vector3.FORWARD)
	camera.make_current()
	for _frame in range(12):
		await process_frame
	_emit_capture("SKY_FROM_B", root.get_texture().get_image())

	# CSGPolygon3D10 is the authored B-site roof at (52.4, 7.19, 65.2).
	# Look upward from beneath it to verify that the camera sees through the roof.
	camera.position = Vector3(55.0, 6.0, 68.0)
	camera.look_at(Vector3(55.0, 10.0, 68.0), Vector3.FORWARD)
	camera.make_current()
	for _frame in range(12):
		await process_frame
	_emit_capture("ROOF_UNDERSIDE", root.get_texture().get_image())

	print("Visual diagnostic captures completed.")
	quit(0)

func _emit_capture(label: String, image: Image) -> void:
	if image == null or image.is_empty():
		_fail("Viewport capture is empty: " + label)
		return
	var directory := "res://de_dust2-visual-captures"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var output_path := ProjectSettings.globalize_path(directory.path_join(label.to_lower() + ".png"))
	var error := image.save_png(output_path)
	if error != OK:
		_fail("Could not save viewport capture: " + label)
		return
	print("de_dust2 visual capture saved: ", output_path)
	var capture_token := label.to_upper()
	print("VISUAL_CAPTURE_%s_BASE64_BEGIN" % capture_token)
	print(Marshalls.raw_to_base64(image.save_png_to_buffer()))
	print("VISUAL_CAPTURE_%s_BASE64_END" % capture_token)

func _fail(message: String) -> void:
	push_error("Visual diagnostic failed: " + message)
	quit(1)
