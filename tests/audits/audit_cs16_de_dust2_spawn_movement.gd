extends Node3D
## Exercises the imported de_dust2 BSP collision at both original team spawns.

const MAP_SCENE := preload("res://maps/imported/de_dust2.scn")
const PLAYER_SCENE := preload("res://scenes/player.tscn")
const CS16_CONFIG := preload("res://scripts/cs16_movement_config.gd")
const VALID_SURFACE_TYPES := ["M", "V", "D", "S", "T", "G", "W", "Y", "N", "X", "P"]

const PLAYER_HULL_MIN_Z_GOLDSRC := -36.0
const BSP_IMPORTER_YAW_OFFSET_DEGREES := 90.0
const SETTLE_FRAMES := 12
const MAX_SETTLE_FRAMES := 60
const MOVE_FRAMES := 20

var failures := 0
var phase := 0
var phase_frames := 0
var map_instance: Node3D
var surface_query: CS16SurfaceQuery
var ct_player
var t_player
var ct_start := Vector3.ZERO
var t_start := Vector3.ZERO
var ct_direction := Vector3.ZERO
var t_direction := Vector3.ZERO
var extra_spawn_nodes: Array[Node] = []
var extra_spawn_index := 0
var extra_spawn_player
var extra_spawn_start := Vector3.ZERO
var extra_spawn_direction := Vector3.ZERO


func _ready() -> void:
	Engine.physics_ticks_per_second = 60
	map_instance = MAP_SCENE.instantiate()
	map_instance.name = "de_dust2"
	add_child(map_instance)
	surface_query = CS16SurfaceQuery.new()
	surface_query.name = "CS16SurfaceQuery"
	add_child(surface_query)
	var surface_proxy_count := surface_query.build_from_map(map_instance)
	_audit_surface_proxies(surface_proxy_count)
	_disable_buyzone_collision(map_instance)
	_enable_concave_backface_collision(map_instance)

	var ct_spawn := _find_entity_by_class(map_instance, "info_player_start")
	var t_spawn := _find_entity_by_class(map_instance, "info_player_deathmatch")
	var all_ct_spawns: Array[Node] = []
	var all_t_spawns: Array[Node] = []
	_collect_entities_by_class(map_instance, "info_player_start", all_ct_spawns)
	_collect_entities_by_class(map_instance, "info_player_deathmatch", all_t_spawns)
	if ct_spawn == null or t_spawn == null:
		_fail("Imported de_dust2 is missing an original CT or T spawn entity.")
		return

	for spawn in all_ct_spawns:
		if spawn != ct_spawn:
			extra_spawn_nodes.append(spawn)
	for spawn in all_t_spawns:
		if spawn != t_spawn:
			extra_spawn_nodes.append(spawn)
	print("de_dust2 original team spawn entities: CT=", all_ct_spawns.size(), " T=", all_t_spawns.size())
	ct_player = _make_player(ct_spawn, "CTSpawnAuditPlayer")
	t_player = _make_player(t_spawn, "TSpawnAuditPlayer")
	if ct_player == null or t_player == null:
		set_physics_process(false)
		get_tree().quit(1)
		return
	await get_tree().physics_frame
	await get_tree().physics_frame


func _physics_process(_delta: float) -> void:
	phase_frames += 1
	match phase:
		0:
			if phase_frames >= SETTLE_FRAMES:
				_check(ct_player.on_floor, "CT player settles on the imported de_dust2 spawn floor")
				_check(t_player.on_floor, "T player settles on the imported de_dust2 spawn floor")
				ct_direction = _find_walk_direction(ct_player)
				t_direction = _find_walk_direction(t_player)
				_check(ct_direction != Vector3.ZERO, "CT spawn has a clear walkable direction with floor support")
				_check(t_direction != Vector3.ZERO, "T spawn has a clear walkable direction with floor support")
				if failures > 0:
					_finish()
					return
				ct_start = ct_player.global_position
				_set_forward_direction(ct_player, ct_direction)
				phase = 1
				phase_frames = 0
		1:
			if phase_frames >= MOVE_FRAMES:
				ct_player.move_input = Vector2.ZERO
				_check(ct_player.on_floor, "CT player remains grounded while walking on imported BSP")
				_check(Vector2(ct_player.global_position.x - ct_start.x, ct_player.global_position.z - ct_start.z).length() > 0.2,
					"CT player advances across imported de_dust2 collision")
				t_start = t_player.global_position
				_set_forward_direction(t_player, t_direction)
				phase = 2
				phase_frames = 0
		2:
			if phase_frames >= MOVE_FRAMES:
				t_player.move_input = Vector2.ZERO
				_check(t_player.on_floor, "T player remains grounded while walking on imported BSP")
				_check(Vector2(t_player.global_position.x - t_start.x, t_player.global_position.z - t_start.z).length() > 0.2,
					"T player advances across imported de_dust2 collision")
				_start_next_extra_spawn()
		3:
			if extra_spawn_player.on_floor or phase_frames >= MAX_SETTLE_FRAMES:
				print("de_dust2 spawn probe: ", extra_spawn_player.name, " class=", extra_spawn_player.get_meta("audit_spawn_class", ""), " origin=", extra_spawn_player.get_meta("audit_spawn_origin", ""), " position=", extra_spawn_player.global_position, " floor=", extra_spawn_player.on_floor)
				_check(extra_spawn_player.on_floor, "additional original team spawn settles on imported de_dust2 floor: %s %s" % [extra_spawn_player.get_meta("audit_spawn_class", ""), extra_spawn_player.get_meta("audit_spawn_origin", "")])
				extra_spawn_direction = _find_walk_direction(extra_spawn_player)
				_check(extra_spawn_direction != Vector3.ZERO, "additional original team spawn has a clear walkable direction")
				if extra_spawn_direction == Vector3.ZERO:
					_finish()
					return
				extra_spawn_start = extra_spawn_player.global_position
				_set_forward_direction(extra_spawn_player, extra_spawn_direction)
				phase = 4
				phase_frames = 0
		4:
			if phase_frames >= MOVE_FRAMES:
				extra_spawn_player.move_input = Vector2.ZERO
				_check(extra_spawn_player.on_floor, "additional team spawn remains grounded while walking on imported BSP")
				_check(Vector2(extra_spawn_player.global_position.x - extra_spawn_start.x, extra_spawn_player.global_position.z - extra_spawn_start.z).length() > 0.2,
					"additional team spawn advances across imported de_dust2 collision")
				extra_spawn_player.queue_free()
				_start_next_extra_spawn()


func _make_player(spawn: Node, node_name: String):
	var entity: Dictionary = spawn.get_meta("entity", {})
	var origin_values := str(entity.get("origin", "")).split(" ", false)
	if origin_values.size() < 3:
		_fail(node_name + " has no valid GoldSrc origin.")
		return null
	var origin := Vector3(float(origin_values[0]), float(origin_values[1]), float(origin_values[2]))
	var instance = PLAYER_SCENE.instantiate()
	instance.name = node_name
	instance.set_meta("audit_spawn_class", str(entity.get("classname", "")))
	instance.set_meta("audit_spawn_origin", str(entity.get("origin", "")))
	instance.config = CS16_CONFIG.create()
	# This audit exercises movement only; omit presentation/gameplay children to keep
	# one-at-a-time spawn checks lightweight and independent of model import state.
	for child in instance.get_children():
		if not (child is CollisionShape3D):
			instance.remove_child(child)
			child.free()
	instance.read_input = false
	instance.move_input = Vector2.ZERO
	instance.jump = false
	instance.crouch = false
	instance.walk = false
	instance.position = Vector3(-origin.x, origin.z + PLAYER_HULL_MIN_Z_GOLDSRC, origin.y) * CS16_CONFIG.UNIT_SCALE
	var angles := str(entity.get("angles", "0 0 0")).split(" ", false)
	if angles.size() >= 2:
		instance.rotation.y = deg_to_rad(float(angles[1]) + BSP_IMPORTER_YAW_OFFSET_DEGREES)
	add_child(instance)
	instance.contacts.unit = CS16_CONFIG.UNIT_SCALE
	return instance


func _start_next_extra_spawn() -> void:
	if extra_spawn_index >= extra_spawn_nodes.size():
		_finish()
		return
	var spawn := extra_spawn_nodes[extra_spawn_index]
	extra_spawn_index += 1
	extra_spawn_player = _make_player(spawn, "ExtraSpawnAuditPlayer%d" % extra_spawn_index)
	if extra_spawn_player == null:
		_finish()
		return
	phase = 3
	phase_frames = 0


func _find_walk_direction(player) -> Vector3:
	var directions := [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	for direction in directions:
		var ray_origin: Vector3 = player.global_position + Vector3.UP * 0.9
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + direction * 1.0)
		query.collision_mask = 1
		query.exclude = [player.get_rid()]
		if space.intersect_ray(query).is_empty() and player._body.has_ground_ahead(
				direction, 16.0 * CS16_CONFIG.UNIT_SCALE, 34.0 * CS16_CONFIG.UNIT_SCALE):
			return direction
	return Vector3.ZERO


func _set_forward_direction(player, direction: Vector3) -> void:
	player.rotation.y = atan2(-direction.x, -direction.z)
	player.move_input = Vector2(0.0, -1.0)


func _find_entity_by_class(node: Node, entity_class: String) -> Node:
	var entity: Dictionary = node.get_meta("entity", {})
	if str(entity.get("classname", "")) == entity_class:
		return node
	for child in node.get_children():
		var found := _find_entity_by_class(child, entity_class)
		if found != null:
			return found
	return null


func _audit_surface_proxies(proxy_count: int) -> void:
	var counts: Dictionary = {}
	_collect_surface_proxy_types(map_instance, counts)
	_check(proxy_count > 0, "original de_dust2 exposes non-concrete material collision proxies")
	_check(not counts.is_empty(), "surface proxy metadata contains resolved GoldSrc material types")
	for material_type in counts:
		_check(String(material_type) in VALID_SURFACE_TYPES, "surface proxy uses a recognized original GoldSrc material code")
	print("de_dust2 GoldSrc surface proxies: ", proxy_count, " ", JSON.stringify(counts))


func _collect_surface_proxy_types(node: Node, counts: Dictionary) -> void:
	if node.has_meta("cs16_material_type"):
		var material_type := String(node.get_meta("cs16_material_type"))
		counts[material_type] = int(counts.get(material_type, 0)) + 1
	for child in node.get_children():
		_collect_surface_proxy_types(child, counts)


func _collect_entities_by_class(node: Node, entity_class: String, result: Array[Node]) -> void:
	var entity: Dictionary = node.get_meta("entity", {})
	if str(entity.get("classname", "")) == entity_class:
		result.append(node)
	for child in node.get_children():
		_collect_entities_by_class(child, entity_class, result)


func _disable_buyzone_collision(node: Node) -> void:
	if node is CollisionObject3D and node.name.begins_with("func_buyzone"):
		node.collision_layer = 0
		node.collision_mask = 0
	for child in node.get_children():
		_disable_buyzone_collision(child)


func _enable_concave_backface_collision(node: Node) -> void:
	if node is CollisionShape3D and node.shape is ConcavePolygonShape3D:
		var original_shape := node.shape as ConcavePolygonShape3D
		var two_sided_shape := ConcavePolygonShape3D.new()
		two_sided_shape.margin = original_shape.margin
		two_sided_shape.set_faces(original_shape.get_faces())
		two_sided_shape.backface_collision = true
		node.shape = two_sided_shape
	for child in node.get_children():
		_enable_concave_backface_collision(child)


func _check(condition: bool, label: String) -> void:
	if not condition:
		_fail(label)


func _fail(message: String) -> void:
	failures += 1
	push_error(message)


func _finish() -> void:
	if is_instance_valid(ct_player):
		ct_player.set_physics_process(false)
		ct_player.queue_free()
	if is_instance_valid(t_player):
		t_player.set_physics_process(false)
		t_player.queue_free()
	if is_instance_valid(extra_spawn_player):
		extra_spawn_player.set_physics_process(false)
		extra_spawn_player.queue_free()
	if is_instance_valid(map_instance):
		map_instance.queue_free()
	if is_instance_valid(surface_query):
		surface_query.queue_free()
	var exit_code := 1 if failures > 0 else 0
	if failures > 0:
		push_error("de_dust2 movement and surface audit failed with %d error(s)." % failures)
	else:
		print("de_dust2 movement and surface audit passed: CT/T spawn collision, ground contact, walking and original material proxies.")
	await get_tree().process_frame
	get_tree().quit(exit_code)
