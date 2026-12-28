extends SceneTree
## Verifies native scenes generated from the original CS16 grenade and C4 world MDLs.

const ITEM_SCENES := {
	"hegrenade": "res://models/items/hegrenade/worldmodel.scn",
	"flashbang": "res://models/items/flashbang/worldmodel.scn",
	"smokegrenade": "res://models/items/smokegrenade/worldmodel.scn",
	"c4_backpack": "res://models/items/c4_backpack/worldmodel.scn",
	"c4_planted": "res://models/items/c4_planted/worldmodel.scn",
}

const MODEL_TEXTURE_BINDER := preload("res://scripts/cs16_model_texture_binder.gd")

const VIEWMODEL_SCENES := {
	"hegrenade": "res://models/items/hegrenade/viewmodel.scn",
	"flashbang": "res://models/items/flashbang/viewmodel.scn",
	"smokegrenade": "res://models/items/smokegrenade/viewmodel.scn",
	"c4": "res://models/items/c4/viewmodel.scn",
}


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var source := _load_json("res://data/cs16_equipment_source_audit.json")
	if source.is_empty() or not source.has("models"):
		_fail("Original CS16 equipment source audit is missing or invalid.")
		return
	var report := {"models": {}}
	for item_name in ITEM_SCENES:
		if not source.models.has(item_name):
			_fail("Original equipment source metadata is missing: " + item_name)
			return
		var packed := load(ITEM_SCENES[item_name]) as PackedScene
		if packed == null:
			_fail("Could not load imported equipment scene: " + ITEM_SCENES[item_name])
			return
		var instance := packed.instantiate() as Node3D
		if instance == null:
			_fail("Imported equipment root is not Node3D: " + item_name)
			return
		root.add_child(instance)
		await process_frame
		var skeleton := _find_skeleton(instance)
		var animation_player := _find_animation_player(instance)
		var mesh_count := _count_meshes(instance)
		var expected: Dictionary = source.models[item_name]
		if skeleton == null or animation_player == null:
			_fail("Imported equipment scene lost its Skeleton3D or AnimationPlayer: " + item_name)
			return
		if skeleton.get_bone_count() != int(expected.bones):
			_fail("%s bone count mismatch: expected %d, got %d" % [item_name, int(expected.bones), skeleton.get_bone_count()])
			return
		var animation_names := animation_player.get_animation_list()
		if animation_names.size() != expected.sequences.size():
			_fail("%s animation count mismatch: expected %d, got %d" % [item_name, expected.sequences.size(), animation_names.size()])
			return
		for sequence in expected.sequences:
			if not animation_player.has_animation(StringName(sequence.name)):
				_fail("%s lost original animation sequence: %s" % [item_name, sequence.name])
				return
		if mesh_count < 1:
			_fail("Imported equipment model has no mesh geometry: " + item_name)
			return
		var bound_world_surfaces := MODEL_TEXTURE_BINDER.apply_equipment_world(instance, item_name)
		var world_surface_count := _count_mesh_surfaces(instance)
		var world_textured_count := _count_textured_surfaces(instance)
		if bound_world_surfaces != world_surface_count or world_textured_count != world_surface_count or world_surface_count < 1:
			_fail("%s world texture binding mismatch: bound %d, textured %d of %d surfaces." % [item_name, bound_world_surfaces, world_textured_count, world_surface_count])
			return
		report.models[item_name] = {
			"scene": ITEM_SCENES[item_name],
			"source_sha256": expected.sha256,
			"bone_count": skeleton.get_bone_count(),
			"animation_count": animation_names.size(),
			"animation_names": animation_names,
			"mesh_count": mesh_count,
			"bound_texture_surfaces": bound_world_surfaces,
			"actual_textured_surfaces": world_textured_count,
			"bounds": _measure_bounds(instance),
		}
		instance.free()
		await process_frame

	var viewmodel_source: Dictionary = source.get("viewmodels", {})
	report["viewmodels"] = {}
	for item_name in VIEWMODEL_SCENES:
		if not viewmodel_source.has(item_name):
			_fail("Original first-person equipment source metadata is missing: " + item_name)
			return
		var packed_viewmodel := load(VIEWMODEL_SCENES[item_name]) as PackedScene
		if packed_viewmodel == null:
			_fail("Could not load original first-person equipment scene: " + VIEWMODEL_SCENES[item_name])
			return
		var viewmodel_instance := packed_viewmodel.instantiate() as Node3D
		if viewmodel_instance == null:
			_fail("Original first-person equipment root is not Node3D: " + item_name)
			return
		root.add_child(viewmodel_instance)
		await process_frame
		var viewmodel_skeleton := _find_skeleton(viewmodel_instance)
		var viewmodel_animation_player := _find_animation_player(viewmodel_instance)
		var viewmodel_mesh_count := _count_meshes(viewmodel_instance)
		var viewmodel_expected: Dictionary = viewmodel_source[item_name]
		if viewmodel_skeleton == null or viewmodel_animation_player == null:
			_fail("Imported first-person equipment scene lost its Skeleton3D or AnimationPlayer: " + item_name)
			return
		if viewmodel_skeleton.get_bone_count() != int(viewmodel_expected.bones):
			_fail("%s viewmodel bone count mismatch: expected %d, got %d" % [item_name, int(viewmodel_expected.bones), viewmodel_skeleton.get_bone_count()])
			return
		var viewmodel_animation_names := viewmodel_animation_player.get_animation_list()
		if viewmodel_animation_names.size() != viewmodel_expected.sequences.size():
			_fail("%s viewmodel animation count mismatch: expected %d, got %d" % [item_name, viewmodel_expected.sequences.size(), viewmodel_animation_names.size()])
			return
		for sequence in viewmodel_expected.sequences:
			if not viewmodel_animation_player.has_animation(StringName(sequence.name)):
				_fail("%s viewmodel lost original sequence: %s" % [item_name, sequence.name])
				return
		if viewmodel_mesh_count < 1:
			_fail("Imported first-person equipment model has no mesh geometry: " + item_name)
			return
		var bound_texture_surfaces := MODEL_TEXTURE_BINDER.apply_equipment(viewmodel_instance, item_name)
		var expected_texture_surfaces := _count_mesh_surfaces(viewmodel_instance)
		var actual_textured_surfaces := _count_textured_surfaces(viewmodel_instance)
		if bound_texture_surfaces != expected_texture_surfaces or actual_textured_surfaces != expected_texture_surfaces or expected_texture_surfaces < 1:
			_fail("%s viewmodel texture binding mismatch: bound %d, actually textured %d of %d mesh surfaces." % [item_name, bound_texture_surfaces, actual_textured_surfaces, expected_texture_surfaces])
			return
		report["viewmodels"][item_name] = {
			"scene": VIEWMODEL_SCENES[item_name],
			"source_sha256": viewmodel_expected.sha256,
			"bone_count": viewmodel_skeleton.get_bone_count(),
			"animation_count": viewmodel_animation_names.size(),
			"animation_names": viewmodel_animation_names,
			"mesh_count": viewmodel_mesh_count,
			"bound_texture_surfaces": bound_texture_surfaces,
			"actual_textured_surfaces": actual_textured_surfaces,
			"bounds": _measure_bounds(viewmodel_instance),
		}
		viewmodel_instance.free()
		await process_frame

	var effect_manifest := _load_json("res://sprites/original_effects/manifest.json")
	if effect_manifest.is_empty() or not effect_manifest.has("sprites"):
		_fail("Original CS16 C4 explosion sprite manifest is missing.")
		return
	for effect_name in ["zerogxplode", "eexplo", "fexplo", "steam1"]:
		var effect_info: Dictionary = effect_manifest.sprites.get(effect_name, {})
		if effect_info.get("frames", []).is_empty():
			_fail("Original CS16 C4 explosion sprite has no imported frames: " + effect_name)
			return
		for frame_data in effect_info.frames:
			if not ResourceLoader.exists("res://" + String(frame_data.get("file", ""))):
				_fail("Original CS16 C4 sprite frame was not imported: " + String(frame_data.get("file", "")))
				return

	var scorch_manifest := _load_json("res://data/cs16_bomb_decal_import.json")
	if not scorch_manifest.is_empty():
		for scorch_name in ["scorch1", "scorch2"]:
			var scorch_info: Dictionary = scorch_manifest.get("decals", {}).get(scorch_name, {})
			if not scorch_info.is_empty() and not ResourceLoader.exists("res://" + String(scorch_info.get("file", ""))):
				_fail("Imported original C4 scorch decal texture is missing: " + scorch_name)
				return

	var debris_manifest := _load_json("res://data/cs16_bomb_debris_import.json")
	if not debris_manifest.is_empty():
		for sound_file in debris_manifest.get("files", []):
			if not ResourceLoader.exists("res://" + String(sound_file)):
				_fail("Imported original C4 debris sound is missing: " + String(sound_file))
				return

	var file := FileAccess.open("res://cs16-equipment-import-audit.json", FileAccess.WRITE)
	if file == null:
		_fail("Could not write cs16-equipment-import-audit.json.")
		return
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.close()
	print("CS16 equipment import audit passed: original grenade/C4 world and first-person models.")
	quit(0)


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var value: Variant = JSON.parse_string(file.get_as_text())
	return value if value is Dictionary else {}


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _count_textured_surfaces(node: Node) -> int:
	var count := 0
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mesh_node := node as MeshInstance3D
		for surface_index in range(mesh_node.mesh.get_surface_count()):
			var material := mesh_node.get_active_material(surface_index)
			if material is BaseMaterial3D and (material as BaseMaterial3D).albedo_texture != null:
				count += 1
	for child in node.get_children():
		count += _count_textured_surfaces(child)
	return count


func _count_mesh_surfaces(node: Node) -> int:
	var count := 0
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		count += (node as MeshInstance3D).mesh.get_surface_count()
	for child in node.get_children():
		count += _count_mesh_surfaces(child)
	return count


func _count_meshes(node: Node) -> int:
	var count := 1 if node is MeshInstance3D and (node as MeshInstance3D).mesh != null else 0
	for child in node.get_children():
		count += _count_meshes(child)
	return count


func _measure_bounds(root_node: Node3D) -> Dictionary:
	var state := {"has_bounds": false, "min": Vector3(INF, INF, INF), "max": Vector3(-INF, -INF, -INF)}
	_collect_bounds(root_node, root_node.global_transform.affine_inverse(), state)
	if not state.has_bounds:
		return {}
	var minimum: Vector3 = state.min
	var maximum: Vector3 = state.max
	return {"min": _vector_to_array(minimum), "max": _vector_to_array(maximum), "size": _vector_to_array(maximum - minimum)}


func _collect_bounds(node: Node, root_inverse: Transform3D, state: Dictionary) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mesh_node := node as MeshInstance3D
		var transform := root_inverse * mesh_node.global_transform
		var aabb := mesh_node.get_aabb()
		for x in [aabb.position.x, aabb.end.x]:
			for y in [aabb.position.y, aabb.end.y]:
				for z in [aabb.position.z, aabb.end.z]:
					var point := transform * Vector3(x, y, z)
					var current_min: Vector3 = state["min"]
					state["min"] = current_min.min(point)
					var current_max: Vector3 = state["max"]
					state["max"] = current_max.max(point)
					state.has_bounds = true
	for child in node.get_children():
		_collect_bounds(child, root_inverse, state)


func _vector_to_array(value: Vector3) -> Array[float]:
	return [snappedf(value.x, 0.0001), snappedf(value.y, 0.0001), snappedf(value.z, 0.0001)]


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
