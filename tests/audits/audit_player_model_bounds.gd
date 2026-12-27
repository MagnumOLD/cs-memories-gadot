extends SceneTree
## Measures static mesh bounds of the imported classic player models.
## These are visual mesh bounds, not player hulls or animation envelopes.
## The 0.025 conversion is measured for BSP geometry; visual model scale still needs independent verification.

const MODEL_NAMES := [
	"arctic", "gign", "gsg9", "guerilla", "leet",
	"sas", "terror", "urban", "vip",
]
const MAP_GOLDSRC_TO_GODOT_SCALE := 0.025


func _initialize() -> void:
	var results: Array[Dictionary] = []
	for model_name in MODEL_NAMES:
		var path := "res://models/player/%s/%s.scn" % [model_name, model_name]
		var packed := load(path) as PackedScene
		if packed == null:
			push_error("Could not load player model scene: " + path)
			quit(1)
			return

		var model_root := packed.instantiate()
		if not (model_root is Node3D):
			push_error("Player model scene root is not Node3D: " + path)
			model_root.free()
			quit(1)
			return
		var bounds := _measure_bounds(model_root)
		var hitbox_bounds := _measure_hitbox_bounds(model_root)
		var animation_data := _measure_animation_data(model_root)
		model_root.free()
		if bounds.is_empty():
			push_error("No MeshInstance3D geometry found in: " + path)
			quit(1)
			return

		var size: Vector3 = bounds["max"] - bounds["min"]
		results.append({
			"name": model_name,
			"mesh_instance_count": bounds["mesh_count"],
			"min_godot": _vector_to_array(bounds["min"]),
			"max_godot": _vector_to_array(bounds["max"]),
			"size_godot": _vector_to_array(size),
			"size_per_axis_goldsrc_units_at_map_scale_0_025": _vector_to_array(size / MAP_GOLDSRC_TO_GODOT_SCALE),
			"mesh_bounds": bounds["mesh_details"],
			"skeleton_rest_bounds": bounds["skeletons"],
			"hitbox_bounds": hitbox_bounds,
			"animation_data": animation_data,
		})

	var report := {
		"models": results,
		"provisional_scale_goldsrc_to_godot": MAP_GOLDSRC_TO_GODOT_SCALE,
		"method": "Static MeshInstance3D AABBs, skeleton rest-bone positions and names, AnimationPlayer clip metadata, and imported MDL hitbox boxes transformed through local node and bone-rest transforms. This metadata audit does not calculate animated mesh pose envelopes.",
		"axis_caution": "The report lists extents on all three Godot axes and does not assume which axis is the player's vertical axis. Confirm the MDL-to-Godot axis mapping before using any one extent as player height.",
	}
	var file := FileAccess.open("res://player-model-bounds-audit.json", FileAccess.WRITE)
	if file == null:
		push_error("Could not write player-model-bounds-audit.json")
		quit(1)
		return
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.close()

	for item in results:
		print(item["name"], ": axis extents ",
			item["size_per_axis_goldsrc_units_at_map_scale_0_025"],
			" GoldSrc Units at provisional scale.")
	print("Player model bounds audit saved. These static mesh bounds are not final scale approval.")
	quit(0)


func _measure_bounds(model_root: Node3D) -> Dictionary:
	var state := {
		"has_bounds": false,
		"min": Vector3(INF, INF, INF),
		"max": Vector3(-INF, -INF, -INF),
		"mesh_count": 0,
		"mesh_details": [],
		"skeletons": [],
	}
	_collect_mesh_bounds(model_root, Transform3D.IDENTITY, state)
	if not state["has_bounds"]:
		return {}
	return {
		"min": state["min"],
		"max": state["max"],
		"mesh_count": state["mesh_count"],
		"mesh_details": state["mesh_details"],
		"skeletons": state["skeletons"],
	}


func _collect_mesh_bounds(node: Node, parent_transform: Transform3D, state: Dictionary) -> void:
	var current_transform := parent_transform
	if node is Node3D:
		current_transform = parent_transform * (node as Node3D).transform

	if node is Skeleton3D:
		var skeleton := node as Skeleton3D
		var bone_min := Vector3(INF, INF, INF)
		var bone_max := Vector3(-INF, -INF, -INF)
		for bone_index in range(skeleton.get_bone_count()):
			var bone_position := current_transform * skeleton.get_bone_global_rest(bone_index).origin
			bone_min = bone_min.min(bone_position)
			bone_max = bone_max.max(bone_position)
		if skeleton.get_bone_count() > 0:
			state["skeletons"].append({
				"name": skeleton.name,
				"bone_count": skeleton.get_bone_count(),
				"bone_names": _get_bone_names(skeleton),
				"rest_min_godot": _vector_to_array(bone_min),
				"rest_max_godot": _vector_to_array(bone_max),
				"rest_size_godot": _vector_to_array(bone_max - bone_min),
				"rest_size_goldsrc_units_at_map_scale_0_025": _vector_to_array((bone_max - bone_min) / MAP_GOLDSRC_TO_GODOT_SCALE),
			})

	if node is MeshInstance3D and node.mesh != null:
		var mesh_node := node as MeshInstance3D
		var local_aabb := mesh_node.get_aabb()
		for x in [local_aabb.position.x, local_aabb.end.x]:
			for y in [local_aabb.position.y, local_aabb.end.y]:
				for z in [local_aabb.position.z, local_aabb.end.z]:
					var point := current_transform * Vector3(x, y, z)
					var current_min: Vector3 = state["min"]
					var current_max: Vector3 = state["max"]
					state["min"] = current_min.min(point)
					state["max"] = current_max.max(point)
		state["mesh_details"].append({
			"name": mesh_node.name,
			"local_min_godot": _vector_to_array(local_aabb.position),
			"local_max_godot": _vector_to_array(local_aabb.end),
			"local_size_godot": _vector_to_array(local_aabb.size),
			"accumulated_basis_x": _vector_to_array(current_transform.basis.x),
			"accumulated_basis_y": _vector_to_array(current_transform.basis.y),
			"accumulated_basis_z": _vector_to_array(current_transform.basis.z),
			"accumulated_origin": _vector_to_array(current_transform.origin),
		})
		state["mesh_count"] += 1
		state["has_bounds"] = true

	for child in node.get_children():
		_collect_mesh_bounds(child, current_transform, state)


func _measure_animation_data(model_root: Node3D) -> Dictionary:
	var players: Array[Dictionary] = []
	_collect_animation_players(model_root, players)
	var animation_count := 0
	for player_data in players:
		animation_count += (player_data["animations"] as Array).size()
	return {
		"animation_player_count": players.size(),
		"animation_count": animation_count,
		"players": players,
	}


func _collect_animation_players(node: Node, result: Array[Dictionary]) -> void:
	if node is AnimationPlayer:
		var animation_player := node as AnimationPlayer
		var animations: Array[Dictionary] = []
		for animation_name in animation_player.get_animation_list():
			var animation := animation_player.get_animation(animation_name)
			if animation == null:
				continue
			var track_types: Dictionary = {}
			for track_index in range(animation.get_track_count()):
				var track_type := animation.track_get_type(track_index)
				var type_name := str(track_type)
				track_types[type_name] = int(track_types.get(type_name, 0)) + 1
			animations.append({
					"name": String(animation_name),
					"length_seconds": animation.length,
					"loop_mode": animation.loop_mode,
					"track_count": animation.get_track_count(),
					"track_types": track_types,
				})
		result.append({
			"name": String(animation_player.name),
			"animation_count": animations.size(),
			"animations": animations,
		})
	for child in node.get_children():
		_collect_animation_players(child, result)


func _get_bone_names(skeleton: Skeleton3D) -> Array[String]:
	var names: Array[String] = []
	for bone_index in range(skeleton.get_bone_count()):
		names.append(String(skeleton.get_bone_name(bone_index)))
	return names


func _measure_hitbox_bounds(model_root: Node3D) -> Dictionary:
	var skeleton := model_root.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		return {"hitbox_count": 0, "available": false}

	var root_to_skeleton := model_root.transform * skeleton.transform
	var has_bounds := false
	var bounds_min := Vector3(INF, INF, INF)
	var bounds_max := Vector3(-INF, -INF, -INF)
	var hitbox_count := 0
	var group_bounds: Dictionary = {}
	var hitbox_shape_dimensions_godot: Array = []
	var hitbox_details: Array[Dictionary] = []

	for attachment_node in skeleton.get_children():
		if not (attachment_node is BoneAttachment3D):
			continue
		var attachment := attachment_node as BoneAttachment3D
		var bone_index := attachment.bone_idx
		if bone_index < 0 or bone_index >= skeleton.get_bone_count():
			continue
		var attachment_transform := root_to_skeleton * skeleton.get_bone_global_rest(bone_index) * attachment.transform
		for area_node in attachment.get_children():
			if not (area_node is Area3D):
				continue
			var area := area_node as Area3D
			var area_transform := attachment_transform * area.transform
			for shape_node in area.get_children():
				if not (shape_node is CollisionShape3D):
					continue
				var collision := shape_node as CollisionShape3D
				var box := collision.shape as BoxShape3D
				if box == null:
					continue
				var bone_local_shape_transform := area.transform * collision.transform
				var bone_local_shape_scale := Vector3(
					bone_local_shape_transform.basis.x.length(),
					bone_local_shape_transform.basis.y.length(),
					bone_local_shape_transform.basis.z.length()
				)
				var hitbox_index := int(String(attachment.name).get_slice("_", 1))
				hitbox_details.append({
					"index": hitbox_index,
					"bone_index": bone_index,
					"bone_name": String(skeleton.get_bone_name(bone_index)),
					"group": int(area.get_meta("hitbox_group", 0)),
					"local_center_godot": _vector_to_array(bone_local_shape_transform.origin),
					"local_size_godot": _vector_to_array(box.size * bone_local_shape_scale),
				})
				var shape_transform := area_transform * collision.transform
				var shape_scale := Vector3(
					shape_transform.basis.x.length(),
					shape_transform.basis.y.length(),
					shape_transform.basis.z.length()
				)
				var scaled_dimensions := box.size * shape_scale
				var sorted_dimensions: Array[float] = [
					scaled_dimensions.x, scaled_dimensions.y, scaled_dimensions.z,
				]
				sorted_dimensions.sort()
				hitbox_shape_dimensions_godot.append(sorted_dimensions)
				var half_size := box.size * 0.5
				for x in [-half_size.x, half_size.x]:
					for y in [-half_size.y, half_size.y]:
						for z in [-half_size.z, half_size.z]:
							var point := shape_transform * Vector3(x, y, z)
							bounds_min = bounds_min.min(point)
							bounds_max = bounds_max.max(point)
							var group_id := int(area.get_meta("hitbox_group", 0))
							if not group_bounds.has(group_id):
								group_bounds[group_id] = {
									"min": Vector3(INF, INF, INF),
									"max": Vector3(-INF, -INF, -INF),
									"count": 0,
								}
							var group_state: Dictionary = group_bounds[group_id]
							group_state["min"] = (group_state["min"] as Vector3).min(point)
							group_state["max"] = (group_state["max"] as Vector3).max(point)
							group_state["count"] = int(group_state["count"]) + 1
							group_bounds[group_id] = group_state
				hitbox_count += 1
				has_bounds = true

	if not has_bounds:
		return {"hitbox_count": hitbox_count, "available": false}
	var size := bounds_max - bounds_min
	var group_results: Array[Dictionary] = []
	var group_ids: Array = group_bounds.keys()
	group_ids.sort()
	for group_id in group_ids:
		var group_state: Dictionary = group_bounds[group_id]
		var group_min: Vector3 = group_state["min"]
		var group_max: Vector3 = group_state["max"]
		var group_size := group_max - group_min
		group_results.append({
			"group": group_id,
			"box_count": group_state["count"],
			"min_godot": _vector_to_array(group_min),
			"max_godot": _vector_to_array(group_max),
			"size_godot": _vector_to_array(group_size),
			"size_per_axis_goldsrc_units_at_map_scale_0_025": _vector_to_array(group_size / MAP_GOLDSRC_TO_GODOT_SCALE),
		})
	return {
		"available": true,
		"hitbox_count": hitbox_count,
		"hitbox_shape_dimensions_godot": hitbox_shape_dimensions_godot,
		"hitbox_details": hitbox_details,
		"min_godot": _vector_to_array(bounds_min),
		"max_godot": _vector_to_array(bounds_max),
		"size_godot": _vector_to_array(size),
		"size_per_axis_goldsrc_units_at_map_scale_0_025": _vector_to_array(size / MAP_GOLDSRC_TO_GODOT_SCALE),
		"hitbox_groups": group_results,
	}


func _vector_to_array(value: Vector3) -> Array[float]:
	return [
		snappedf(value.x, 0.001),
		snappedf(value.y, 0.001),
		snappedf(value.z, 0.001),
	]
