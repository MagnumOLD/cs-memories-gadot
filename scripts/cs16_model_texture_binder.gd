extends RefCounted
class_name CS16ModelTextureBinder

const SOURCE_AUDIT_PATH := "res://data/cs16_rifle_source_audit.json"

static var _manifest: Dictionary = {}
static var _manifest_loaded := false
static var _equipment_manifest: Dictionary = {}
static var _equipment_manifest_loaded := false


static func apply(root: Node, weapon_name: String, role: String) -> int:
	if root == null:
		return 0
	_load_manifest()
	var weapons: Dictionary = _manifest.get("weapons", {})
	var weapon_data: Dictionary = weapons.get(weapon_name, {})
	return _apply_role_data(root, weapon_name, role, weapon_data.get(role, {}))


static func apply_equipment(root: Node, equipment_name: String) -> int:
	if root == null:
		return 0
	_load_equipment_manifest()
	var viewmodels: Dictionary = _equipment_manifest.get("viewmodels", {})
	return _apply_role_data(root, equipment_name, "viewmodel", viewmodels.get(equipment_name, {}))


static func apply_equipment_world(root: Node, equipment_name: String) -> int:
	if root == null:
		return 0
	_load_equipment_manifest()
	var models: Dictionary = _equipment_manifest.get("models", {})
	return _apply_role_data(root, equipment_name, "worldmodel", models.get(equipment_name, {}))


static func _apply_role_data(root: Node, model_name: String, role: String, role_data: Dictionary) -> int:
	var mesh_texture_map: Dictionary = role_data.get("mesh_texture_map", {})
	if mesh_texture_map.is_empty():
		push_error("CS16ModelTextureBinder: no mesh texture map for %s/%s." % [model_name, role])
		return 0

	var normalized_mesh_map: Dictionary = {}
	for mesh_name in mesh_texture_map:
		normalized_mesh_map[String(mesh_name).to_lower()] = mesh_texture_map[mesh_name]

	var texture_files: Dictionary = {}
	var texture_flags: Dictionary = {}
	for texture_info in role_data.get("texture_files", []):
		var texture_name := String(texture_info.get("name", "")).to_lower()
		texture_files[texture_name] = String(texture_info.get("file", ""))
		texture_flags[texture_name] = int(texture_info.get("flags", 0))

	var state := {"applied": 0, "errors": []}
	_apply_recursive(root, model_name, role, normalized_mesh_map, texture_files, texture_flags, state)
	for error_text in state.errors:
		push_error(String(error_text))
	if int(state.applied) == 0:
		push_error("CS16ModelTextureBinder: no surfaces textured for %s/%s." % [model_name, role])
	return int(state.applied)


static func _load_manifest() -> void:
	if _manifest_loaded:
		return
	_manifest_loaded = true
	if not FileAccess.file_exists(SOURCE_AUDIT_PATH):
		push_error("CS16ModelTextureBinder: source audit manifest is missing.")
		return
	var file := FileAccess.open(SOURCE_AUDIT_PATH, FileAccess.READ)
	if file == null:
		push_error("CS16ModelTextureBinder: could not open source audit manifest.")
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		_manifest = parsed
	else:
		push_error("CS16ModelTextureBinder: source audit manifest is invalid.")


static func _load_equipment_manifest() -> void:
	if _equipment_manifest_loaded:
		return
	_equipment_manifest_loaded = true
	const path := "res://data/cs16_equipment_source_audit.json"
	if not FileAccess.file_exists(path):
		push_error("CS16ModelTextureBinder: equipment source audit manifest is missing.")
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("CS16ModelTextureBinder: could not open equipment source audit manifest.")
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		_equipment_manifest = parsed
	else:
		push_error("CS16ModelTextureBinder: equipment source audit manifest is invalid.")


static func _apply_recursive(
	node: Node,
	weapon_name: String,
	role: String,
	mesh_texture_map: Dictionary,
	texture_files: Dictionary,
	texture_flags: Dictionary,
	state: Dictionary
) -> void:
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh != null:
			var bodypart_name := String(mesh_node.name).to_lower()
			var texture_names: Array = mesh_texture_map.get(bodypart_name, [])
			if not texture_names.is_empty():
				var surface_count := mesh_node.mesh.get_surface_count()
				if texture_names.size() != surface_count:
					state.errors.append(
						"CS16ModelTextureBinder: %s/%s bodypart %s has %d surfaces but MDL maps %d textures."
						% [weapon_name, role, bodypart_name, surface_count, texture_names.size()]
					)
				var count := mini(surface_count, texture_names.size())
				for surface_index in range(count):
					var source_texture_name := String(texture_names[surface_index]).to_lower()
					var relative_path := String(texture_files.get(source_texture_name, ""))
					if relative_path.is_empty():
						state.errors.append(
							"CS16ModelTextureBinder: missing extracted texture mapping for %s/%s/%s."
							% [weapon_name, role, source_texture_name]
						)
						continue
					var texture_path := "res://" + relative_path.trim_prefix("res://")
					var texture := ResourceLoader.load(texture_path) as Texture2D
					if texture == null:
						state.errors.append("CS16ModelTextureBinder: failed to load %s." % texture_path)
						continue
					var current_material := mesh_node.get_active_material(surface_index)
					var material: StandardMaterial3D
					if current_material is StandardMaterial3D:
						material = (current_material as StandardMaterial3D).duplicate() as StandardMaterial3D
					else:
						material = StandardMaterial3D.new()
					material.albedo_color = Color.WHITE
					material.albedo_texture = texture
					material.roughness = 1.0
					material.metallic = 0.0
					if (int(texture_flags.get(source_texture_name, 0)) & 0x40) != 0:
						material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					mesh_node.set_surface_override_material(surface_index, material)
					state.applied = int(state.applied) + 1
	for child in node.get_children():
		_apply_recursive(child, weapon_name, role, mesh_texture_map, texture_files, texture_flags, state)
