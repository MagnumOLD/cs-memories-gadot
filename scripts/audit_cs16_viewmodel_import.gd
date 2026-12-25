extends SceneTree
## Verifies native Godot scenes generated from original CS 1.6 weapon MDLs.

const MODEL_TEXTURE_BINDER = preload("res://scripts/cs16_model_texture_binder.gd")

const PISTOLS := {
	"glock18": {
		"viewmodel": {"path": "res://models/weapons/glock18/viewmodel.scn", "bones": 41, "animations": 13},
		"playermodel": {"path": "res://models/weapons/glock18/playermodel.scn", "bones": 13, "animations": 1},
		"worldmodel": {"path": "res://models/weapons/glock18/worldmodel.scn", "bones": 1, "animations": 1},
	},
	"usp": {
		"viewmodel": {"path": "res://models/weapons/usp/viewmodel.scn", "bones": 45, "animations": 16},
		"playermodel": {"path": "res://models/weapons/usp/playermodel.scn", "bones": 13, "animations": 1},
		"worldmodel": {"path": "res://models/weapons/usp/worldmodel.scn", "bones": 1, "animations": 1},
	},
}
const RIFLES := ["ak47", "m4a1", "galil", "famas", "aug", "sg552", "awp", "scout", "g3sg1", "sg550"]
const ROLES := ["viewmodel", "playermodel", "worldmodel"]


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var report := {"weapons": {}}
	for weapon_name in PISTOLS:
		var pistol_error := await _audit_weapon(weapon_name, PISTOLS[weapon_name], {}, report)
		if not pistol_error.is_empty():
			_fail(pistol_error)
			return

	var source_audit := _load_json("res://data/cs16_rifle_source_audit.json")
	var animation_manifest := _load_json("res://data/cs16_weapon_animation_manifest.json")
	if source_audit.is_empty() or animation_manifest.is_empty():
		_fail("Original rifle source audit or animation manifest is missing/invalid.")
		return
	if not source_audit.has("weapons") or not animation_manifest.has("scout"):
		_fail("Original rifle source audit is incomplete.")
		return

	for weapon_name in RIFLES:
		if not source_audit.weapons.has(weapon_name) or not animation_manifest.has(weapon_name):
			_fail("Original rifle source metadata is missing: " + weapon_name)
			return
		var specs := {}
		var expected_names := {}
		for role in ROLES:
			var source_model: Dictionary = source_audit.weapons[weapon_name][role]
			var names: Array[String] = []
			if role == "viewmodel":
				for sequence in animation_manifest[weapon_name].sequences:
					names.append(String(sequence.imported_name))
			else:
				for sequence in source_model.sequences:
					names.append(String(sequence.name))
			specs[role] = {
				"path": "res://models/weapons/%s/%s.scn" % [weapon_name, role],
				"bones": int(source_model.bones),
				"animations": source_model.sequences.size(),
				"expected_names": names,
				"source_bodyparts": source_model.bodyparts,
			}
			expected_names[role] = names
		var rifle_error := await _audit_weapon(weapon_name, specs, expected_names, report)
		if not rifle_error.is_empty():
			_fail(rifle_error)
			return

	var knife_source: Dictionary = source_audit.weapons.get("knife", {})
	if knife_source.is_empty():
		_fail("Original knife model metadata is missing from the source audit.")
		return
	var knife_specs := {}
	for role in ROLES:
		var source_model: Dictionary = knife_source[role]
		var names: Array[String] = []
		for sequence in source_model.sequences:
			names.append(String(sequence.name))
		knife_specs[role] = {
			"path": "res://models/weapons/knife/%s.scn" % role,
			"bones": int(source_model.bones),
			"animations": source_model.sequences.size(),
			"expected_names": names,
			"source_bodyparts": source_model.bodyparts,
		}
	var knife_error := await _audit_weapon("knife", knife_specs, {}, report)
	if not knife_error.is_empty():
		_fail(knife_error)
		return

	var file := FileAccess.open("res://cs16-viewmodel-import-audit.json", FileAccess.WRITE)
	if file == null:
		_fail("Could not write cs16-viewmodel-import-audit.json.")
		return
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.close()
	print("CS16 weapon import audit passed: 10 original rifle sets, original Glock18/USP pistols and original knife; all model scenes use the audited external texture binder without embedded importer textures.")
	quit(0)


func _audit_weapon(weapon_name: String, specs: Dictionary, _expected_names: Dictionary, report: Dictionary) -> String:
	var weapon_report := {}
	for role in specs:
		var spec: Dictionary = specs[role]
		var packed := load(spec.path) as PackedScene
		if packed == null:
			return "Could not load imported model scene: " + String(spec.path)
		var instance := packed.instantiate() as Node3D
		if instance == null:
			return "Imported model root is not Node3D: " + String(spec.path)
		get_root().add_child(instance)
		await process_frame
		var embedded_texture_count := _count_embedded_albedo_textures(instance)
		if embedded_texture_count > 0:
			return "%s %s still carries %d importer-embedded albedo textures; runtime scenes must rely on the audited external texture binder." % [weapon_name, role, embedded_texture_count]
		var bound_surface_count := MODEL_TEXTURE_BINDER.apply(instance, weapon_name, role)
		if bound_surface_count <= 0:
			return "%s %s has no bound original GoldSrc textures" % [weapon_name, role]

		var skeleton := _find_skeleton(instance)
		var animation_player := _find_animation_player(instance)
		var mesh_count := _count_meshes(instance)
		if skeleton == null or animation_player == null:
			return "Imported model has no Skeleton3D or AnimationPlayer: " + String(spec.path)
		var animation_names := animation_player.get_animation_list()
		if skeleton.get_bone_count() != int(spec.bones):
			return "%s %s bone count mismatch: expected %d, got %d" % [
				weapon_name, role, int(spec.bones), skeleton.get_bone_count()
			]
		if animation_names.size() != int(spec.animations):
			return "%s %s animation count mismatch: expected %d, got %d" % [
				weapon_name, role, int(spec.animations), animation_names.size()
			]
		if mesh_count < 1:
			return "Imported model has no mesh geometry: " + String(spec.path)
		for expected_name in spec.get("expected_names", []):
			if not animation_player.has_animation(StringName(expected_name)):
				return "%s %s lost original sequence %s" % [weapon_name, role, expected_name]

		var mesh_details := _collect_mesh_details(instance, instance.global_transform.affine_inverse())
		var textured_surface_count := 0
		for mesh_detail in mesh_details:
			for surface_detail in mesh_detail.get("surfaces", []):
				if bool(surface_detail.get("has_texture", false)):
					textured_surface_count += 1
		if textured_surface_count < 1:
			return "%s %s has no imported textured mesh surfaces" % [weapon_name, role]
		if textured_surface_count != bound_surface_count:
			return "%s %s texture binding count mismatch: binder applied %d surfaces, audit found %d textured surfaces." % [weapon_name, role, bound_surface_count, textured_surface_count]
		weapon_report[role] = {
			"path": spec.path,
			"embedded_albedo_texture_count": embedded_texture_count,
			"bone_count": skeleton.get_bone_count(),
			"animation_count": animation_names.size(),
			"animation_names": animation_names,
			"mesh_count": mesh_count,
			"textured_surface_count": textured_surface_count,
			"source_bodyparts": spec.get("source_bodyparts", []),
			"root_transform": _transform_to_dictionary(instance.transform),
			"skeleton_transform": _transform_to_dictionary(skeleton.transform),
			"mesh_details": mesh_details,
			"bounds": _measure_bounds(instance),
		}
		instance.free()
		await process_frame
	report.weapons[weapon_name] = weapon_report
	return ""


func _count_embedded_albedo_textures(node: Node) -> int:
	var count := 0
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh != null:
			for surface_index in range(mesh_node.mesh.get_surface_count()):
				var material := mesh_node.get_active_material(surface_index)
				if material is BaseMaterial3D and (material as BaseMaterial3D).albedo_texture != null:
					count += 1
	for child in node.get_children():
		count += _count_embedded_albedo_textures(child)
	return count


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return parsed if parsed is Dictionary else {}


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


func _count_meshes(node: Node) -> int:
	var count := 1 if node is MeshInstance3D and (node as MeshInstance3D).mesh != null else 0
	for child in node.get_children():
		count += _count_meshes(child)
	return count


func _collect_mesh_details(root: Node, root_inverse: Transform3D) -> Array[Dictionary]:
	var details: Array[Dictionary] = []
	_collect_mesh_details_recursive(root, root_inverse, details)
	return details


func _collect_mesh_details_recursive(node: Node, root_inverse: Transform3D, details: Array[Dictionary]) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mesh_node := node as MeshInstance3D
		var surface_details: Array[Dictionary] = []
		for surface_index in range(mesh_node.mesh.get_surface_count()):
			var material := mesh_node.get_active_material(surface_index)
			var texture_paths: Array[String] = []
			var texture_details: Array[Dictionary] = []
			if material is BaseMaterial3D:
				var standard := material as BaseMaterial3D
				if standard.albedo_texture != null:
					_add_texture_detail(standard.albedo_texture, texture_paths, texture_details)
			elif material is ShaderMaterial and (material as ShaderMaterial).shader != null:
				var shader_material := material as ShaderMaterial
				for uniform in shader_material.shader.get_shader_uniform_list():
					var uniform_name := String(uniform.get("name", ""))
					var uniform_value: Variant = shader_material.get_shader_parameter(uniform_name)
					if uniform_value is Texture2D:
						_add_texture_detail(uniform_value as Texture2D, texture_paths, texture_details)
			surface_details.append({
				"surface_index": surface_index,
				"surface_name": mesh_node.mesh.surface_get_name(surface_index),
				"material_class": material.get_class() if material != null else "null",
				"material_name": material.resource_name if material != null else "",
				"material_path": material.resource_path if material != null else "",
				"has_texture": not texture_paths.is_empty(),
				"texture_paths": texture_paths,
				"texture_details": texture_details,
			})
		details.append({
			"name": String(mesh_node.name),
			"transform": _transform_to_dictionary(root_inverse * mesh_node.global_transform),
			"local_aabb_min": _vector_to_array(mesh_node.get_aabb().position),
			"local_aabb_max": _vector_to_array(mesh_node.get_aabb().end),
			"surfaces": surface_details,
		})
	for child in node.get_children():
		_collect_mesh_details_recursive(child, root_inverse, details)


func _add_texture_detail(texture: Texture2D, texture_paths: Array[String], texture_details: Array[Dictionary]) -> void:
	texture_paths.append(texture.resource_path)
	var size := texture.get_size()
	var detail := {
		"path": texture.resource_path,
		"size": [size.x, size.y],
		"samples": [],
	}
	var image := texture.get_image()
	if image != null and not image.is_empty():
		for point in [
			Vector2i(0, 0),
			Vector2i(size.x / 2, size.y / 2),
			Vector2i(maxi(0, size.x - 1), maxi(0, size.y - 1)),
		]:
			var color := image.get_pixel(point.x, point.y)
			detail.samples.append([snappedf(color.r, 0.001), snappedf(color.g, 0.001), snappedf(color.b, 0.001), snappedf(color.a, 0.001)])
	texture_details.append(detail)


func _transform_to_dictionary(value: Transform3D) -> Dictionary:
	return {
		"basis_x": _vector_to_array(value.basis.x),
		"basis_y": _vector_to_array(value.basis.y),
		"basis_z": _vector_to_array(value.basis.z),
		"origin": _vector_to_array(value.origin),
	}


func _measure_bounds(root: Node3D) -> Dictionary:
	var state := {
		"has_bounds": false,
		"min": Vector3(INF, INF, INF),
		"max": Vector3(-INF, -INF, -INF),
	}
	_collect_bounds(root, root.global_transform.affine_inverse(), state)
	if not state["has_bounds"]:
		return {}
	var minimum: Vector3 = state["min"]
	var maximum: Vector3 = state["max"]
	return {
		"min": _vector_to_array(minimum),
		"max": _vector_to_array(maximum),
		"size": _vector_to_array(maximum - minimum),
	}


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
					var current_max: Vector3 = state["max"]
					state["min"] = current_min.min(point)
					state["max"] = current_max.max(point)
					state["has_bounds"] = true
	for child in node.get_children():
		_collect_bounds(child, root_inverse, state)


func _vector_to_array(value: Vector3) -> Array[float]:
	return [snappedf(value.x, 0.0001), snappedf(value.y, 0.0001), snappedf(value.z, 0.0001)]


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
