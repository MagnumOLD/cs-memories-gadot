extends RefCounted
class_name CS16BulletPenetration
## GoldSrc/ReGameDLL FireBullets3 penetration and range attenuation.

const UNIT_SCALE := 0.025
const WORLD_AND_HITBOX_MASK := 1 | 4
const BULLET_TYPES := {
	"9mm": {"power": 21, "distance": 8000.0},
	"45acp": {"power": 15, "distance": 500.0},
	"762mm": {"power": 39, "distance": 5000.0},
	"556mm": {"power": 35, "distance": 4000.0},
	"338magnum": {"power": 45, "distance": 8000.0},
}

var surface_query: CS16SurfaceQuery


func fire(space_state: PhysicsDirectSpaceState3D, origin: Vector3, direction: Vector3,
		range_units: float, penetration_count: int, bullet_type: String, base_damage: float,
		range_modifier: float, attacker: Node, exclude_rids: Array[RID]) -> Dictionary:
	var bullet_data: Dictionary = BULLET_TYPES.get(bullet_type, BULLET_TYPES["9mm"])
	var penetration_power := int(bullet_data.power)
	var penetration_distance := float(bullet_data.distance)
	var penetration_left := penetration_count
	var remaining_distance_units := range_units
	var current_damage := int(base_damage)
	var damage_modifier := 0.5
	var current_source := origin
	var any_hit := false
	var previous_hit_was_bsp := false
	var total_health_damage := 0.0
	var registered_hits: Array[Dictionary] = []
	var impacts: Array[Dictionary] = []

	while penetration_left > 0 and remaining_distance_units > 0.0 and current_damage > 0:
		var ray_end := current_source + direction * remaining_distance_units * UNIT_SCALE
		var query := PhysicsRayQueryParameters3D.create(
			current_source, ray_end, WORLD_AND_HITBOX_MASK, exclude_rids
		)
		query.collide_with_areas = true
		# Only the post-BSP trace may begin inside a wall; do not re-hit players from inside hitboxes.
		query.hit_from_inside = previous_hit_was_bsp
		var hit := space_state.intersect_ray(query)
		if hit.is_empty():
			break

		any_hit = true
		var collider: Object = hit.collider
		var hit_position: Vector3 = hit.position
		var segment_distance_units := current_source.distance_to(hit_position) / UNIT_SCALE
		var is_bsp := _is_bsp_hit(collider)
		previous_hit_was_bsp = is_bsp
		var material_type := "C"
		if is_bsp:
			if collider != null and collider.has_meta("cs16_material_type"):
				material_type = String(collider.get_meta("cs16_material_type"))
			elif surface_query != null:
				material_type = surface_query.resolve_material_type(hit, current_source, ray_end)
			penetration_power = _material_penetration_power(material_type, penetration_power)
			damage_modifier = _material_damage_modifier(material_type, damage_modifier)

		current_damage = int(float(current_damage) * pow(range_modifier, segment_distance_units / 500.0))
		var hitgroup := _get_hitgroup(collider)
		var damageable := _find_damageable(collider)
		var health_damage := 0.0
		if damageable != null and damageable.has_method("apply_damage") and current_damage > 0:
			var applied: Variant = damageable.call(
				"apply_damage", float(current_damage), hit_position, direction, attacker, hitgroup
			)
			if applied is float or applied is int:
				health_damage = float(applied)
			total_health_damage += health_damage
			registered_hits.append({
				"target": damageable,
				"hitgroup": hitgroup,
				"health_damage": health_damage,
				"position": hit_position,
			})

		impacts.append({
			"collider": collider.name if collider is Node else str(collider),
			"material": material_type,
			"is_bsp": is_bsp,
			"position": hit_position,
			"normal": hit.normal,
			"distance_units": segment_distance_units,
			"damage_before_attenuation": current_damage,
			"hitgroup": hitgroup,
		})

		if hitgroup == CS16Damageable.HITGROUP_SHIELD:
			break
		if segment_distance_units > penetration_distance:
			break

		penetration_left -= 1
		var distance_modifier := 0.5
		if not is_bsp or penetration_left == 0:
			penetration_power = 42
			damage_modifier = 0.75
			distance_modifier = 0.75

		var exit_trace := _trace_past_bsp(
			space_state, hit_position, direction, remaining_distance_units, collider, exclude_rids
		)
		if exit_trace.is_empty():
			break
		var wall_thickness_units := float(exit_trace.distance_units)
		if is_bsp and wall_thickness_units > float(penetration_power):
			break
		current_source = exit_trace.position
		remaining_distance_units = maxf(
			0.0, (remaining_distance_units - segment_distance_units - wall_thickness_units) * distance_modifier
		)
		current_damage = int(float(current_damage) * damage_modifier)

	return {
		"hit": any_hit,
		"target_hit": not registered_hits.is_empty(),
		"damage": total_health_damage,
		"hits": registered_hits,
		"impacts": impacts,
	}


func _trace_past_bsp(
		space_state: PhysicsDirectSpaceState3D, hit_position: Vector3, direction: Vector3,
		remaining_distance_units: float, hit_collider: Object, exclude_rids: Array[RID]) -> Dictionary:
	# Probe through the actual collision volume instead of jumping by the full
	# penetration-power value. Large fixed offsets can skip a nearby target.
	const EXIT_PROBE_METERS := 0.025
	var probe := hit_position + direction * EXIT_PROBE_METERS
	var travelled_meters := EXIT_PROBE_METERS
	var ray_end := hit_position + direction * remaining_distance_units * UNIT_SCALE
	var max_probe_distance := remaining_distance_units * UNIT_SCALE
	for _step in range(256):
		if travelled_meters > max_probe_distance:
			return {}
		var query := PhysicsRayQueryParameters3D.create(
			probe, ray_end, WORLD_AND_HITBOX_MASK, exclude_rids
		)
		query.collide_with_areas = true
		query.hit_from_inside = true
		var next_hit := space_state.intersect_ray(query)
		if next_hit.is_empty():
			return {"position": probe, "distance_units": travelled_meters / UNIT_SCALE}
		var next_collider: Object = next_hit.collider
		var starts_inside_same_wall := next_collider == hit_collider and probe.distance_to(next_hit.position) <= 0.01
		if not starts_inside_same_wall:
			return {"position": probe, "distance_units": travelled_meters / UNIT_SCALE}
		probe += direction * EXIT_PROBE_METERS
		travelled_meters += EXIT_PROBE_METERS
	return {}


func _material_penetration_power(material_type: String, power: int) -> int:
	match material_type:
		"M":
			return int(float(power) * 0.15)
		"C":
			return int(float(power) * 0.25)
		"G", "V":
			return int(float(power) * 0.5)
		"T":
			return int(float(power) * 0.65)
		"P":
			return int(float(power) * 0.4)
		_:
			return power


func _material_damage_modifier(material_type: String, previous: float) -> float:
	match material_type:
		"M":
			return 0.2
		"G":
			return 0.4
		"V", "P":
			return 0.45
		"T":
			return 0.3
		"W":
			return 0.6
		_:
			return previous


func _is_bsp_hit(collider: Object) -> bool:
	if collider is StaticBody3D or collider is AnimatableBody3D:
		return not collider.has_meta("cs16_non_bsp")
	return false


func _get_hitgroup(collider: Object) -> int:
	if collider is Area3D and (collider as Area3D).has_meta("hitbox_group"):
		return int((collider as Area3D).get_meta("hitbox_group"))
	return CS16Damageable.HITGROUP_GENERIC


func _find_damageable(collider: Object) -> Node:
	if not (collider is Node):
		return null
	var current := collider as Node
	while current != null:
		if current.has_method("apply_damage"):
			return current
		var damageable := current.get_node_or_null("CS16Damageable")
		if damageable != null and damageable.has_method("apply_damage"):
			return damageable
		current = current.get_parent()
	return null
