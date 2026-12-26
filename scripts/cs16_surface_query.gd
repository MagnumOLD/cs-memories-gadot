extends Node
class_name CS16SurfaceQuery
## Creates hidden, texture-tagged collision proxies for non-concrete BSP surfaces.
## The imported map scene and its geometry are never modified.

const SURFACE_PROXY_LAYER := 8
const DEFAULT_MATERIAL := "C"

var proxy_count := 0
var _map_root: Node3D
var _material_prefixes: Dictionary = {}
var _moving_proxies: Array[Dictionary] = []


func build_from_map(map_root: Node3D) -> int:
	_map_root = map_root
	_load_material_table()
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(_map_root, meshes)
	var counts: Dictionary = {}
	for mesh_node in meshes:
		if mesh_node.mesh == null:
			continue
		if bool(mesh_node.get_meta("is_sky_surface", false)) or bool(mesh_node.get_meta("is_water_surface", false)):
			continue
		if String(mesh_node.name).ends_with("_depth"):
			continue
		var texture_name := String(mesh_node.name)
		var material_type := _resolve_material_type(texture_name)
		if material_type == DEFAULT_MATERIAL:
			continue
		var shape := mesh_node.mesh.create_trimesh_shape()
		if shape == null:
			continue
		var proxy := StaticBody3D.new()
		proxy.name = "CS16SurfaceProxy_%d" % proxy_count
		proxy.collision_layer = SURFACE_PROXY_LAYER
		proxy.collision_mask = 0
		proxy.set_meta("cs16_texture_name", texture_name)
		proxy.set_meta("cs16_material_type", material_type)
		var collision := CollisionShape3D.new()
		collision.shape = shape
		proxy.add_child(collision)
		_map_root.add_child(proxy)
		proxy.global_transform = mesh_node.global_transform
		if _has_moving_ancestor(mesh_node):
			_moving_proxies.append({"mesh": mesh_node, "proxy": proxy})
		proxy_count += 1
		counts[material_type] = int(counts.get(material_type, 0)) + 1
	print("CS16 surface material proxies: ", proxy_count, " ", JSON.stringify(counts))
	return proxy_count


func resolve_material_type(world_hit: Dictionary, ray_start: Vector3, ray_end: Vector3) -> String:
	var world_collider: Object = world_hit.get("collider")
	if world_collider != null and world_collider.has_meta("cs16_material_type"):
		return String(world_collider.get_meta("cs16_material_type"))
	if _map_root == null or not is_instance_valid(_map_root):
		return DEFAULT_MATERIAL
	var query := PhysicsRayQueryParameters3D.create(ray_start, ray_end, SURFACE_PROXY_LAYER)
	query.collide_with_areas = false
	var proxy_hit := _map_root.get_world_3d().direct_space_state.intersect_ray(query)
	if proxy_hit.is_empty():
		return DEFAULT_MATERIAL
	var world_distance := ray_start.distance_to(world_hit.position)
	var proxy_distance := ray_start.distance_to(proxy_hit.position)
	if absf(world_distance - proxy_distance) > 0.12:
		return DEFAULT_MATERIAL
	var proxy_collider: Object = proxy_hit.collider
	if proxy_collider == null or not proxy_collider.has_meta("cs16_material_type"):
		return DEFAULT_MATERIAL
	return String(proxy_collider.get_meta("cs16_material_type"))


func _load_material_table() -> void:
	_material_prefixes.clear()
	var file := FileAccess.open("res://data/cs16_materials.txt", FileAccess.READ)
	if file == null:
		push_warning("Original CS16 materials.txt is unavailable; BSP surfaces default to concrete.")
		return
	while not file.eof_reached():
		var line := file.get_line()
		var comment_start := line.find("//")
		if comment_start >= 0:
			line = line.substr(0, comment_start)
		line = line.strip_edges()
		if line.is_empty():
			continue
		var fields := line.replace("\t", " ").split(" ", false)
		if fields.size() < 2:
			continue
		var material_type := String(fields[0]).substr(0, 1).to_upper()
		var texture_prefix := _normalize_texture_name(String(fields[1]))
		if not texture_prefix.is_empty():
			_material_prefixes[texture_prefix] = material_type


func _resolve_material_type(texture_name: String) -> String:
	var prefix := _normalize_texture_name(texture_name)
	return String(_material_prefixes.get(prefix, DEFAULT_MATERIAL))


func _normalize_texture_name(texture_name: String) -> String:
	var value := texture_name.strip_edges()
	if value.length() >= 2 and (value.begins_with("+") or value.begins_with("-")):
		value = value.substr(2)
	while not value.is_empty() and (value.begins_with("{") or value.begins_with("!") or value.begins_with("~") or value.begins_with(" ")):
		value = value.substr(1)
	return value.substr(0, 12).to_lower()


func _collect_meshes(node: Node, result: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		result.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, result)


func _has_moving_ancestor(node: Node) -> bool:
	var current := node.get_parent()
	while current != null and current != _map_root:
		if current is AnimatableBody3D:
			return true
		current = current.get_parent()
	return false


func _physics_process(_delta: float) -> void:
	for pair in _moving_proxies:
		var mesh_node := pair["mesh"] as MeshInstance3D
		var proxy := pair["proxy"] as StaticBody3D
		if is_instance_valid(mesh_node) and is_instance_valid(proxy):
			proxy.global_transform = mesh_node.global_transform
