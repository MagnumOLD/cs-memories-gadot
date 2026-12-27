extends Node3D
class_name CS16MapManager
## Owns map scene loading, entity lookup, spawn metadata and coordinate conversion.

const ROOF_RUNTIME_SCRIPT := preload("res://scripts/cs16_roof_runtime.gd")

var map_definition: CS16MapDefinition
var map_instance: Node3D


func load_map(definition: CS16MapDefinition, map_parent: Node) -> bool:
	clear_map()
	if definition == null or definition.scene == null:
		push_error("CS16MapManager received an invalid map definition.")
		return false
	map_definition = definition
	map_instance = definition.scene.instantiate() as Node3D
	if map_instance == null:
		push_error("Map scene must have a Node3D root: " + String(definition.map_id))
		return false
	map_instance.name = String(definition.map_id)
	map_instance.visible = true
	if definition.apply_roof_shadow_overrides:
		var changed_roofs := ROOF_RUNTIME_SCRIPT.apply_shadow_material_overrides(map_instance)
		print(definition.display_name, " runtime roof shadow materials assigned: ", changed_roofs)
	map_parent.add_child(map_instance)
	var visible_meshes := count_visible_map_meshes()
	if definition.requires_visible_meshes and visible_meshes == 0:
		push_error("Selected map contains no visible MeshInstance3D geometry: " + String(definition.map_id))
		clear_map()
		return false
	return true


func clear_map() -> void:
	if map_instance != null and is_instance_valid(map_instance):
		map_instance.queue_free()
	map_instance = null
	map_definition = null


func count_visible_map_meshes() -> int:
	if map_instance == null or not is_instance_valid(map_instance):
		return 0
	return _count_visible_map_meshes(map_instance)


func find_entity_by_class(entity_class: String) -> Node:
	if map_instance == null or not is_instance_valid(map_instance):
		return null
	return _find_entity_by_class(map_instance, entity_class)


func get_spawn_data(spawn_class: String) -> Dictionary:
	var origin := map_definition.default_spawn_origin_goldsrc
	var yaw_degrees := map_definition.default_spawn_yaw_degrees
	var spawn := find_entity_by_class(spawn_class)
	if spawn != null:
		var entity: Dictionary = spawn.get_meta("entity", {})
		var origin_values := str(entity.get("origin", "")).split(" ", false)
		if origin_values.size() >= 3:
			origin = Vector3(float(origin_values[0]), float(origin_values[1]), float(origin_values[2]))
		var angles := str(entity.get("angles", "0 0 0")).split(" ", false)
		if angles.size() >= 2:
			yaw_degrees = float(angles[1])
	else:
		push_warning("Map %s has no %s spawn; using its configured fallback." % [String(map_definition.map_id), spawn_class])
	return {
		"position": goldsrc_spawn_to_godot_feet(origin),
		"yaw": deg_to_rad(yaw_degrees + map_definition.bsp_importer_yaw_offset_degrees),
	}


func goldsrc_spawn_to_godot_feet(origin: Vector3) -> Vector3:
	return map_definition.goldsrc_spawn_to_godot_feet(origin)


func _find_entity_by_class(node: Node, entity_class: String) -> Node:
	var entity: Dictionary = node.get_meta("entity", {})
	if str(entity.get("classname", "")) == entity_class:
		return node
	for child in node.get_children():
		var found := _find_entity_by_class(child, entity_class)
		if found != null:
			return found
	return null


func _count_visible_map_meshes(node: Node) -> int:
	var count := 0
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null and mesh_instance.is_visible_in_tree():
			count += 1
	for child in node.get_children():
		count += _count_visible_map_meshes(child)
	return count
