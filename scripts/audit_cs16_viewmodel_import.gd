extends SceneTree
## Verifies native Godot PackedScenes generated from the original Glock-18 and USP MDLs.

const WEAPONS := {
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


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var report := {"weapons": {}}
	for weapon_name in WEAPONS:
		var weapon_report := {}
		for role in WEAPONS[weapon_name]:
			var spec: Dictionary = WEAPONS[weapon_name][role]
			var packed := load(spec["path"]) as PackedScene
			if packed == null:
				_fail("Could not load imported model scene: " + spec["path"])
				return
			var instance := packed.instantiate() as Node3D
			if instance == null:
				_fail("Imported model root is not Node3D: " + spec["path"])
				return
			get_root().add_child(instance)
			await process_frame

			var skeleton := _find_skeleton(instance)
			var animation_player := _find_animation_player(instance)
			var mesh_count := _count_meshes(instance)
			if skeleton == null or animation_player == null:
				_fail("Imported model has no Skeleton3D or AnimationPlayer: " + spec["path"])
				return
			var animation_names := animation_player.get_animation_list()
			if skeleton.get_bone_count() != int(spec["bones"]):
				_fail("%s %s bone count mismatch: expected %d, got %d" % [
					weapon_name, role, int(spec["bones"]), skeleton.get_bone_count()
				])
				return
			if animation_names.size() < int(spec["animations"]):
				_fail("%s %s animation count mismatch: expected at least %d, got %d" % [
					weapon_name, role, int(spec["animations"]), animation_names.size()
				])
				return
			if mesh_count < 1:
				_fail("Imported model has no mesh geometry: " + spec["path"])
				return

			weapon_report[role] = {
				"path": spec["path"],
				"bone_count": skeleton.get_bone_count(),
				"animation_count": animation_names.size(),
				"animation_names": animation_names,
				"mesh_count": mesh_count,
				"root_transform": _transform_to_dictionary(instance.transform),
				"skeleton_transform": _transform_to_dictionary(skeleton.transform),
				"mesh_details": _collect_mesh_details(instance, instance.global_transform.affine_inverse()),
				"bounds": _measure_bounds(instance),
			}
			instance.free()
		report["weapons"][weapon_name] = weapon_report

	var file := FileAccess.open("res://cs16-viewmodel-import-audit.json", FileAccess.WRITE)
	if file == null:
		_fail("Could not write cs16-viewmodel-import-audit.json.")
		return
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.close()
	print("CS16 weapon import audit passed: Glock-18 and USP viewmodels, hands, playermodels and worldmodels.")
	quit(0)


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
		details.append({
			"name": String(mesh_node.name),
			"transform": _transform_to_dictionary(root_inverse * mesh_node.global_transform),
			"local_aabb_min": _vector_to_array(mesh_node.get_aabb().position),
			"local_aabb_max": _vector_to_array(mesh_node.get_aabb().end),
		})
	for child in node.get_children():
		_collect_mesh_details_recursive(child, root_inverse, details)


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
