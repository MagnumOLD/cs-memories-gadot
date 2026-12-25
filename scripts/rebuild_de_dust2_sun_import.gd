extends SceneTree
## Rebuilds the authored de_dust2 scene with the GoldSrc sun-share atlas.
## The source roof scene remains untouched; only its derived copy gets new lightmap data.

const BSP_PATH := "res://maps/de_dust2.bsp"
const SOURCE_SCENE := "res://maps/imported/de_dust_2_roof_work.tscn"
const TARGET_SCENE := "res://maps/imported/de_dust_2_roof_sun_work.tscn"
const SUN_HOOK := "res://shaders/cs16_sun_hook.gdshaderinc"
const BAKED_SKY_RETENTION := Vector3(0.5355, 0.5355, 0.5355)


func _initialize() -> void:
	call_deferred("_rebuild")


func _rebuild() -> void:
	var bsp := GoldSrcBSP.new()
	bsp.scale_factor = 0.025
	bsp.shader_lightstyles = true
	bsp.overbright = 2.0
	bsp.shader_hook = SUN_HOOK

	var load_error: Error = bsp.load_bsp(BSP_PATH)
	if load_error != OK:
		_fail("Could not load original de_dust2 BSP: error %d." % load_error)
		return

	var missing_wads: PackedStringArray = bsp.load_declared_wads(["res://wads"])
	if not missing_wads.is_empty():
		_fail("Required de_dust2 WADs are missing: " + ", ".join(missing_wads))
		return

	var imported_root := bsp.build_scene() as Node3D
	if imported_root == null:
		_fail("GoldSrc importer did not build a sun-aware BSP scene.")
		return

	var source_packed := load(SOURCE_SCENE) as PackedScene
	if source_packed == null:
		_fail("Could not load the authoritative authored roof scene: " + SOURCE_SCENE)
		return
	var target_root := source_packed.instantiate() as Node3D
	if target_root == null:
		_fail("The authored roof scene root is not Node3D.")
		return
	root.add_child(target_root)
	await process_frame
	await process_frame

	var source_meshes := imported_root.find_children("*", "MeshInstance3D", true, false)
	if source_meshes.is_empty():
		_fail("Fresh GoldSrc import contains no MeshInstance3D nodes.")
		return

	var matched_meshes := 0
	var skipped_sky_meshes := 0
	var copied_surfaces := 0
	var maximum_sun_share := 0.0
	var sampled_textures: Dictionary = {}
	var patched_shaders: Dictionary = {}

	for source_node in source_meshes:
		var source_mesh := source_node as MeshInstance3D
		if source_mesh == null or source_mesh.mesh == null:
			continue
		var relative_path := imported_root.get_path_to(source_mesh)
		var target_mesh := target_root.get_node_or_null(relative_path) as MeshInstance3D
		if target_mesh == null or target_mesh.mesh == null:
			# The authored scene intentionally removed original sky brush faces.
			if source_mesh.name.to_lower() == "sky" or str(relative_path).to_lower().ends_with("/sky"):
				skipped_sky_meshes += 1
				continue
			_fail("Authored scene is missing imported non-sky map mesh at: " + str(relative_path))
			return
		if target_mesh.mesh.get_surface_count() != source_mesh.mesh.get_surface_count():
			_fail("Surface count differs at map mesh: " + str(relative_path))
			return
		matched_meshes += 1

		for surface_index in range(source_mesh.mesh.get_surface_count()):
			var source_material := source_mesh.mesh.surface_get_material(surface_index) as ShaderMaterial
			var target_material := target_mesh.mesh.surface_get_material(surface_index) as ShaderMaterial
			if source_material == null or target_material == null:
				continue
			var source_shader := source_material.shader
			var target_shader := target_material.shader
			if source_shader == null or target_shader == null:
				continue
			if not source_shader.code.contains("GOLDSRC_HOOK_WORLD") or not source_shader.code.contains("cs16_sun_hook.gdshaderinc"):
				continue

			var sun_texture := source_material.get_shader_parameter("lm_sun") as Texture2D
			if sun_texture == null:
				continue
			var texture_id := sun_texture.get_instance_id()
			if not sampled_textures.has(texture_id):
				var share_max := _sample_texture_max(sun_texture)
				sampled_textures[texture_id] = share_max
				maximum_sun_share = maxf(maximum_sun_share, share_max)

			var target_shader_id := target_shader.get_instance_id()
			if not patched_shaders.has(target_shader_id):
				target_shader.code = source_shader.code
				patched_shaders[target_shader_id] = true
			target_material.set_shader_parameter("lm_sun", sun_texture)
			target_material.set_shader_parameter("cs16_baked_sky_light", BAKED_SKY_RETENTION)
			copied_surfaces += 1

	if matched_meshes + skipped_sky_meshes != source_meshes.size():
		_fail("Not all imported map meshes were either matched or identified as intentionally removed sky geometry.")
		return
	if copied_surfaces == 0 or maximum_sun_share <= 0.01:
		_fail("No non-zero GoldSrc sun-share atlas was transferred to the authored map.")
		return

	var packed := PackedScene.new()
	var pack_error := packed.pack(target_root)
	if pack_error != OK:
		_fail("Could not pack the sun-aware authored map: error %d." % pack_error)
		return
	var save_error := ResourceSaver.save(packed, TARGET_SCENE)
	if save_error != OK:
		_fail("Could not save the sun-aware authored map: error %d." % save_error)
		return

	print("de_dust2 sun-aware authored scene export passed: ", matched_meshes,
			" map meshes, ", skipped_sky_meshes, " removed sky meshes skipped, ", copied_surfaces, " surfaces, ", patched_shaders.size(),
			" shader variants, max baked sun share=", maximum_sun_share,
			"; authored roof geometry copied unchanged.")
	quit(0)


func _sample_texture_max(texture: Texture2D) -> float:
	var image := texture.get_image()
	if image == null or image.is_empty():
		return 0.0
	var step_x := maxi(1, int(image.get_width() / 32))
	var step_y := maxi(1, int(image.get_height() / 32))
	var result := 0.0
	for y in range(0, image.get_height(), step_y):
		for x in range(0, image.get_width(), step_x):
			result = maxf(result, image.get_pixel(x, y).r)
	return result


func _fail(message: String) -> void:
	push_error("de_dust2 sun-share rebuild failed: " + message)
	quit(1)
