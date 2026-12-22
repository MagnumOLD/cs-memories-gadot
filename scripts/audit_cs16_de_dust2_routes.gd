extends Node3D
## Drives the existing CS16 pmove controller over representative NAV portal routes
## against the imported de_dust2 collision scene. This is a headless physics test,
## not a substitute for visual or human playtesting.

const MAP_PATH := "res://maps/imported/de_dust2.scn"
const ROUTE_REPORT_PATH := "res://cs16-nav-route-audit.json"
const OUTPUT_PATH := "res://de-dust2-physical-route-audit.json"
const PLAYER_SCENE := preload("res://scenes/player.tscn")
const CONFIG := preload("res://scripts/cs16_movement_config.gd")

var world: Node3D
var failures: Array[String] = []
var route_results: Array[Dictionary] = []


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	Engine.physics_ticks_per_second = 60
	world = self

	var map_resource := load(MAP_PATH) as PackedScene
	if map_resource == null:
		_finish_failure("Could not load imported de_dust2 scene.")
		return
	var map_instance := map_resource.instantiate()
	world.add_child(map_instance)
	var collision_summary := {"collision_objects": 0, "enabled_shapes": 0, "layers": {}}
	_audit_map_collision_nodes(map_instance, collision_summary)
	print("Imported map collision inventory: ", collision_summary)

	var report_file := FileAccess.open(ROUTE_REPORT_PATH, FileAccess.READ)
	if report_file == null:
		_finish_failure("Could not open generated NAV route report.")
		return
	var report = JSON.parse_string(report_file.get_as_text())
	if not report is Dictionary or not report.has("spawn_routes"):
		_finish_failure("NAV route report has an invalid structure.")
		return

	var selected_routes: Array[Dictionary] = []
	for team in ["CT", "T"]:
		for spawn in report["spawn_routes"]:
			if spawn["team"] != team or int(spawn["spawn_index"]) != 1:
				continue
			for site in ["BombsiteA", "BombsiteB"]:
				var route: Dictionary = spawn["routes"][site]
				selected_routes.append({
					"team": team,
					"site": site,
					"spawn_feet": spawn["feet_origin_goldsrc_units"],
					"waypoints": route["portal_path_goldsrc_units"],
					"area_path": route["area_path"],
				})
			break

	if selected_routes.size() != 4:
		_finish_failure("Expected four representative CT/T to A/B routes, found %d." % selected_routes.size())
		return

	for route in selected_routes:
		var result := await _run_route(route)
		route_results.append(result)
		if not bool(result.get("passed", false)):
			failures.append("%s spawn 1 -> %s: %s" % [route["team"], route["site"], result.get("reason", "unknown failure")])
			break

	var output := {
		"status": "passed" if failures.is_empty() else "failed",
		"engine": "Godot 4.8",
		"movement": "existing CS16 pmove CharacterBody3D controller",
		"map": MAP_PATH,
		"tested_route_count": route_results.size(),
		"routes": route_results,
		"failures": failures,
		"limitations": [
			"Only the first CT and first T spawn routes to both bombsites are driven in this runtime pass.",
			"Headless physics results do not replace visual inspection or human playtesting.",
			"NAV portal waypoints are derived from the original NAV graph and are not authored gameplay navigation."
		]
	}
	var output_file := FileAccess.open(OUTPUT_PATH, FileAccess.WRITE)
	if output_file == null:
		_finish_failure("Could not write physical route audit report.")
		return
	output_file.store_string(JSON.stringify(output, "\t") + "\n")

	if failures.is_empty() and route_results.size() == 4:
		print("CS16 de_dust2 physical route audit passed: four representative spawn-to-bombsite routes.")
		get_tree().quit(0)
	else:
		push_error("CS16 de_dust2 physical route audit failed: " + "; ".join(failures))
		get_tree().quit(1)


func _run_route(route: Dictionary) -> Dictionary:
	# Isolate imported-map collision from the CS16 movement wrapper: a plain Godot
	# CharacterBody3D with the identical hull must also settle on this exact floor.
	var plain_probe := CharacterBody3D.new()
	plain_probe.name = "PlainCollisionProbe"
	plain_probe.collision_layer = 2
	plain_probe.collision_mask = 1
	var plain_shape := CollisionShape3D.new()
	var plain_box := BoxShape3D.new()
	plain_box.size = Vector3(0.8, 1.8, 0.8)
	plain_shape.shape = plain_box
	plain_shape.position = Vector3(0.0, 0.9, 0.0)
	plain_probe.add_child(plain_shape)
	plain_probe.position = _goldsrc_to_godot(route["spawn_feet"])
	world.add_child(plain_probe)
	for _plain_frame in range(12):
		plain_probe.velocity = Vector3.DOWN * 3.666666
		plain_probe.move_and_slide()
		await get_tree().physics_frame
	print("Plain CharacterBody3D collision probe: position=", plain_probe.global_position,
		" on_floor=", plain_probe.is_on_floor(),
		" collision_mask=", plain_probe.collision_mask,
		" collision_layer=", plain_probe.collision_layer)
	plain_probe.queue_free()
	await get_tree().process_frame

	# Control probe: the same body/hull must land on a simple Godot box floor at the same feet origin.
	var spawn_feet := _goldsrc_to_godot(route["spawn_feet"])
	var test_floor := StaticBody3D.new()
	test_floor.name = "SyntheticBoxFloorControl"
	test_floor.collision_layer = 1
	test_floor.collision_mask = 1
	test_floor.position = spawn_feet
	var test_floor_shape := CollisionShape3D.new()
	var test_floor_box := BoxShape3D.new()
	test_floor_box.size = Vector3(8.0, 0.2, 8.0)
	test_floor_shape.shape = test_floor_box
	test_floor_shape.position = Vector3(0.0, -0.1, 0.0)
	test_floor.add_child(test_floor_shape)
	world.add_child(test_floor)
	var box_control_probe := CharacterBody3D.new()
	box_control_probe.name = "SyntheticBoxFloorProbe"
	box_control_probe.collision_layer = 2
	box_control_probe.collision_mask = 1
	var box_control_shape := CollisionShape3D.new()
	var box_control_hull := BoxShape3D.new()
	box_control_hull.size = Vector3(0.8, 1.8, 0.8)
	box_control_shape.shape = box_control_hull
	box_control_shape.position = Vector3(0.0, 0.9, 0.0)
	box_control_probe.add_child(box_control_shape)
	box_control_probe.position = spawn_feet
	world.add_child(box_control_probe)
	for _box_frame in range(12):
		box_control_probe.velocity = Vector3.DOWN * 3.666666
		box_control_probe.move_and_slide()
		await get_tree().physics_frame
	print("Synthetic box floor control: position=", box_control_probe.global_position,
		" on_floor=", box_control_probe.is_on_floor())
	box_control_probe.queue_free()
	test_floor.queue_free()
	await get_tree().process_frame

	var player = PLAYER_SCENE.instantiate()
	player.config = CONFIG.create()
	player.game_speed_scale = 240.0 / 320.0
	player.read_input = false
	player.move_input = Vector2.ZERO
	player.jump = false
	player.crouch = false
	player.walk = false
	player.position = _goldsrc_to_godot(route["spawn_feet"])
	world.add_child(player)
	player.contacts.unit = CONFIG.UNIT_SCALE
	var spawn_ray := PhysicsRayQueryParameters3D.create(
		player.position + Vector3.UP * 2.0,
		player.position + Vector3.DOWN * 2.0
	)
	spawn_ray.collision_mask = 1
	var initial_floor_hit := world.get_world_3d().direct_space_state.intersect_ray(spawn_ray)
	var player_shape := player.get_node("CollisionShape3D") as CollisionShape3D
	var motion_params := PhysicsTestMotionParameters3D.new()
	var motion_result := PhysicsTestMotionResult3D.new()
	motion_params.from = player.global_transform
	motion_params.motion = Vector3.DOWN * 0.5
	motion_params.margin = player.safe_margin
	var test_motion_blocked := PhysicsServer3D.body_test_motion(player.get_rid(), motion_params, motion_result)
	var floor_collider: Object = initial_floor_hit.get("collider")
	# Controlled A/B test: enable backface collision only temporarily on the hit concave shape.
	var saved_backface: Array[Dictionary] = []
	if floor_collider is Node:
		for child in floor_collider.get_children():
			if child is CollisionShape3D and child.shape is ConcavePolygonShape3D:
				saved_backface.append({"shape": child.shape, "enabled": child.shape.backface_collision})
				child.shape.backface_collision = true
	var double_sided_probe := CharacterBody3D.new()
	double_sided_probe.name = "DoubleSidedCollisionProbe"
	double_sided_probe.collision_layer = 2
	double_sided_probe.collision_mask = 1
	var double_sided_shape := CollisionShape3D.new()
	var double_sided_box := BoxShape3D.new()
	double_sided_box.size = Vector3(0.8, 1.8, 0.8)
	double_sided_shape.shape = double_sided_box
	double_sided_shape.position = Vector3(0.0, 0.9, 0.0)
	double_sided_probe.add_child(double_sided_shape)
	double_sided_probe.position = _goldsrc_to_godot(route["spawn_feet"])
	world.add_child(double_sided_probe)
	for _double_sided_frame in range(12):
		double_sided_probe.velocity = Vector3.DOWN * 3.666666
		double_sided_probe.move_and_slide()
		await get_tree().physics_frame
	print("Double-sided BSP collision probe: position=", double_sided_probe.global_position,
		" on_floor=", double_sided_probe.is_on_floor())
	double_sided_probe.queue_free()
	await get_tree().process_frame
	for saved in saved_backface:
		saved["shape"].backface_collision = saved["enabled"]

	# A/B test a corrected triangle winding on the exact imported concave collider.
	# GoldSrc BSP face winding and the generated Godot collision winding are compared
	# against the source plane normals; reversing each triangle should restore front faces.
	var saved_shapes: Array[Dictionary] = []
	if floor_collider is Node:
		for child in floor_collider.get_children():
			if child is CollisionShape3D and child.shape is ConcavePolygonShape3D:
				var original_shape: ConcavePolygonShape3D = child.shape
				var source_faces: PackedVector3Array = original_shape.get_faces()
				var reversed_faces := PackedVector3Array()
				for face_index in range(0, source_faces.size(), 3):
					reversed_faces.append(source_faces[face_index])
					reversed_faces.append(source_faces[face_index + 2])
					reversed_faces.append(source_faces[face_index + 1])
				var corrected_shape := ConcavePolygonShape3D.new()
				corrected_shape.set_faces(reversed_faces)
				child.shape = corrected_shape
				saved_shapes.append({"node": child, "shape": original_shape})
	var reversed_winding_probe := CharacterBody3D.new()
	reversed_winding_probe.name = "ReversedWindingCollisionProbe"
	reversed_winding_probe.collision_layer = 2
	reversed_winding_probe.collision_mask = 1
	var reversed_winding_shape := CollisionShape3D.new()
	var reversed_winding_box := BoxShape3D.new()
	reversed_winding_box.size = Vector3(0.8, 1.8, 0.8)
	reversed_winding_shape.shape = reversed_winding_box
	reversed_winding_shape.position = Vector3(0.0, 0.9, 0.0)
	reversed_winding_probe.add_child(reversed_winding_shape)
	reversed_winding_probe.position = _goldsrc_to_godot(route["spawn_feet"])
	world.add_child(reversed_winding_probe)
	for _reversed_frame in range(12):
		reversed_winding_probe.velocity = Vector3.DOWN * 3.666666
		reversed_winding_probe.move_and_slide()
		await get_tree().physics_frame
	print("Reversed-winding BSP collision probe: position=", reversed_winding_probe.global_position,
		" on_floor=", reversed_winding_probe.is_on_floor())
	reversed_winding_probe.queue_free()
	await get_tree().process_frame
	for saved in saved_shapes:
		saved["node"].shape = saved["shape"]

	var floor_layer := int(floor_collider.collision_layer) if floor_collider is CollisionObject3D else -1
	var floor_mask := int(floor_collider.collision_mask) if floor_collider is CollisionObject3D else -1
	var collider_shapes: Array[Dictionary] = []
	var hit_face_geometry: Dictionary = {}
	if floor_collider is Node:
		for child in floor_collider.get_children():
			if child is CollisionShape3D:
				var shape_info := {
					"name": child.name,
					"type": child.shape.get_class() if child.shape != null else "null",
					"disabled": child.disabled,
					"global_transform": child.global_transform,
					"concave_faces": child.shape.get_faces().size() / 3 if child.shape is ConcavePolygonShape3D else -1,
				}
				if child.shape is ConcavePolygonShape3D:
					shape_info["backface_collision"] = child.shape.backface_collision
					var face_vertices: PackedVector3Array = child.shape.get_faces()
					var hit_face_index := int(initial_floor_hit.get("face_index", -1))
					var face_offset := hit_face_index * 3
					if face_offset >= 0 and face_offset + 2 < face_vertices.size():
						var face_a: Vector3 = face_vertices[face_offset]
						var face_b: Vector3 = face_vertices[face_offset + 1]
						var face_c: Vector3 = face_vertices[face_offset + 2]
						hit_face_geometry = {
							"face_index": hit_face_index,
							"vertices": [face_a, face_b, face_c],
							"winding_normal": (face_b - face_a).cross(face_c - face_a).normalized(),
						}
				collider_shapes.append(shape_info)
	var overlap_query := PhysicsShapeQueryParameters3D.new()
	overlap_query.shape = player_shape.shape
	overlap_query.transform = player_shape.global_transform.translated(Vector3.DOWN * 0.15)
	overlap_query.collision_mask = player.collision_mask
	overlap_query.exclude = [player.get_rid()]
	var forced_overlap_hits := world.get_world_3d().direct_space_state.intersect_shape(overlap_query, 8)
	print("Original spawn floor probe: ", initial_floor_hit,
		" floor_collider_layer=", floor_layer, " floor_collider_mask=", floor_mask,
		" floor_collider_transform=", floor_collider.global_transform if floor_collider is Node3D else Transform3D.IDENTITY,
		" floor_collider_shapes=", collider_shapes,
		" hit_face_geometry=", hit_face_geometry,
		" forced_hull_overlap_hits=", forced_overlap_hits,
		" player_transform=", player.global_transform,
		" player_shape_global_transform=", player_shape.global_transform,
		" player_mask=", player.collision_mask, " player_layer=", player.collision_layer,
		" hull_shape=", player_shape.shape, " hull_position=", player_shape.position,
		" hull_size=", player_shape.shape.size if player_shape.shape is BoxShape3D else Vector3.ZERO,
		" test_motion_blocked=", test_motion_blocked, " test_travel=", motion_result.get_travel())

	await get_tree().physics_frame
	motion_params.from = player.global_transform
	var post_tick_motion_blocked := PhysicsServer3D.body_test_motion(player.get_rid(), motion_params, motion_result)
	print("Post-first-tick collision probe: position=", player.global_position,
		" on_floor=", player.on_floor, " godot_floor=", player.is_on_floor(),
		" body_test_motion_blocked=", post_tick_motion_blocked,
		" body_test_motion_travel=", motion_result.get_travel(),
		" body_test_motion_remainder=", motion_result.get_remainder())
	for _frame in range(11):
		await get_tree().physics_frame
	if not player.on_floor:
		var spawn_position: Vector3 = player.position
		var spawn_velocity: Vector3 = player.velocity
		var ray := PhysicsRayQueryParameters3D.create(
			spawn_position + Vector3.UP * 0.5,
			spawn_position + Vector3.DOWN * 2.0
		)
		ray.collision_mask = 1
		var floor_hit := world.get_world_3d().direct_space_state.intersect_ray(ray)
		print("Route spawn diagnostic: team=", route["team"], " site=", route["site"],
			" position=", spawn_position, " velocity=", spawn_velocity,
			" pmove_floor=", player.on_floor, " godot_floor=", player.is_on_floor(),
			" ray_hit=", floor_hit)
		player.queue_free()
		await get_tree().process_frame
		return {
			"team": route["team"], "site": route["site"], "passed": false,
			"reason": "player did not settle on the floor at the original spawn",
			"spawn_position_godot": _vector_to_array(spawn_position),
			"spawn_velocity_godot": _vector_to_array(spawn_velocity),
			"floor_ray_hit": not floor_hit.is_empty(),
		}

	var total_frames := 0
	var waypoints: Array = route["waypoints"]
	for waypoint_index in range(waypoints.size()):
		var target := _goldsrc_to_godot(waypoints[waypoint_index])
		var segment_frames := 0
		var stuck_frames := 0
		var jump_attempted := false
		var jump_release := false
		var last_distance := INF
		var start_position: Vector3 = player.position
		var initial_distance := Vector2(target.x - start_position.x, target.z - start_position.z).length()
		var timeout_frames := mini(6000, int(ceil(initial_distance / 6.0 * 60.0 * 3.0)) + 300)

		while segment_frames < timeout_frames:
			var delta_to_target: Vector3 = target - player.position
			var horizontal := Vector3(delta_to_target.x, 0.0, delta_to_target.z)
			var distance: float = delta_to_target.length()
			if distance <= 0.30:
				break

			if distance >= last_distance - 0.002:
				stuck_frames += 1
			else:
				stuck_frames = 0
			last_distance = distance

			if stuck_frames >= 180:
				break

			if horizontal.length_squared() > 0.0001:
				player.rotation.y = atan2(-horizontal.x, -horizontal.z)
				player.move_input = Vector2(0.0, -1.0)
			else:
				player.move_input = Vector2.ZERO

			if not jump_attempted and delta_to_target.y > CONFIG.UNIT_SCALE * 20.0 and horizontal.length() < 1.5:
				player.jump = true
				jump_attempted = true
				jump_release = true
			elif jump_release:
				player.jump = false
				jump_release = false

			await get_tree().physics_frame
			segment_frames += 1
			total_frames += 1
			if player.position.y < -20.0:
				break

		player.move_input = Vector2.ZERO
		player.jump = false
		if (target - player.position).length() > 0.45:
			var final_position: Vector3 = player.position
			player.queue_free()
			await get_tree().process_frame
			return {
				"team": route["team"], "site": route["site"], "passed": false,
				"failed_waypoint": waypoint_index,
				"area_path": route["area_path"],
				"distance_to_waypoint_m": snappedf((target - final_position).length(), 0.001),
				"segment_frames": segment_frames,
				"stuck_frames": stuck_frames,
				"final_position_godot": _vector_to_array(final_position),
				"reason": "player could not physically reach the next NAV portal waypoint",
			}

	player.queue_free()
	await get_tree().process_frame
	return {
		"team": route["team"], "site": route["site"], "passed": true,
		"waypoint_count": waypoints.size(),
		"area_path": route["area_path"],
		"simulation_frames": total_frames,
	}


func _goldsrc_to_godot(point: Array) -> Vector3:
	return Vector3(-float(point[0]), float(point[2]), float(point[1])) * CONFIG.UNIT_SCALE


func _vector_to_array(value: Vector3) -> Array:
	return [snappedf(value.x, 0.001), snappedf(value.y, 0.001), snappedf(value.z, 0.001)]


func _finish_failure(reason: String) -> void:
	push_error(reason)
	get_tree().quit(1)


func _audit_map_collision_nodes(node: Node, summary: Dictionary) -> void:
	if node is CollisionObject3D:
		summary["collision_objects"] += 1
		var layer_key := str(node.collision_layer)
		summary["layers"][layer_key] = int(summary["layers"].get(layer_key, 0)) + 1
	if node is CollisionShape3D and node.disabled == false and node.shape != null:
		summary["enabled_shapes"] += 1
	for child in node.get_children():
		_audit_map_collision_nodes(child, summary)

# CT spawn collision diagnostics are intentionally isolated from gameplay configuration.
