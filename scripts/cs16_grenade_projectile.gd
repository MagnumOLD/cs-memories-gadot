extends RigidBody3D
class_name CS16GrenadeProjectile
## Lightweight CS16-style grenade projectile and detonation effects.

const FUSE_SECONDS := 1.5
const HE_RADIUS := 8.75
const FLASH_RADIUS := 25.0
const SMOKE_LIFETIME := 18.0

var grenade_type := "hegrenade"
var thrower: CharacterBody3D


func configure(value: String, source: CharacterBody3D) -> void:
	grenade_type = value
	thrower = source


func _ready() -> void:
	name = "CS16_" + grenade_type
	mass = 0.4
	gravity_scale = 2.04
	linear_damp = 0.08
	angular_damp = 0.12
	var bounce_material := PhysicsMaterial.new()
	bounce_material.bounce = 0.42
	bounce_material.friction = 0.68
	physics_material_override = bounce_material
	continuous_cd = true
	collision_layer = 0
	collision_mask = 1
	contact_monitor = true
	max_contacts_reported = 4
	var collision := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.045
	collision.shape = sphere
	add_child(collision)
	var visual := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.045
	mesh.height = 0.09
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.16, 0.19, 0.17) if grenade_type == "hegrenade" else Color(0.22, 0.24, 0.2)
	material.roughness = 0.82
	mesh.material = material
	visual.mesh = mesh
	add_child(visual)
	body_entered.connect(_on_body_entered)
	get_tree().create_timer(FUSE_SECONDS).timeout.connect(_detonate)


func _on_body_entered(_body: Node) -> void:
	# RigidBody3D performs the physical bounce; this callback is reserved for
	# future source-accurate bounce sounds without changing collision response.
	pass


func _detonate() -> void:
	if not is_inside_tree():
		return
	match grenade_type:
		"hegrenade":
			_detonate_he()
		"flashbang":
			_detonate_flash()
		"smokegrenade":
			_detonate_smoke()
	queue_free()


func _detonate_he() -> void:
	var world := get_world_3d()
	if world == null:
		return
	for candidate in get_tree().get_nodes_in_group("cs16_players"):
		if not is_instance_valid(candidate) or not (candidate is CharacterBody3D):
			continue
		var target := candidate as CharacterBody3D
		var damageable := target.get_node_or_null("CS16Damageable") as CS16Damageable
		if damageable == null or not damageable.is_alive:
			continue
		var target_position := target.global_position + Vector3.UP * 0.85
		var distance := global_position.distance_to(target_position)
		if distance > HE_RADIUS:
			continue
		if not _has_line_of_sight(target_position, target):
			continue
		var amount := 100.0 * (1.0 - distance / HE_RADIUS)
		if amount > 0.0:
			damageable.apply_damage(amount, target_position, (target_position - global_position).normalized(), thrower, CS16Damageable.HITGROUP_GENERIC)


func _detonate_flash() -> void:
	for candidate in get_tree().get_nodes_in_group("cs16_players"):
		if not is_instance_valid(candidate) or not (candidate is CharacterBody3D):
			continue
		var target := candidate as CharacterBody3D
		var camera := target.get_node_or_null("Camera3D") as Camera3D
		if camera == null:
			continue
		var distance := camera.global_position.distance_to(global_position)
		if distance >= FLASH_RADIUS:
			continue
		if not _has_line_of_sight(camera.global_position, target):
			continue
		var to_flash := (global_position - camera.global_position).normalized()
		var facing := (-camera.global_basis.z).dot(to_flash)
		var strength := clampf(1.0 - distance / FLASH_RADIUS, 0.0, 1.0)
		if facing < 0.0:
			strength *= 0.2
		strength *= clampf(0.35 + facing * 0.65, 0.15, 1.0)
		if strength > 0.04:
			_apply_flash_overlay(target, strength, 0.5 + strength * 3.0)


func _apply_flash_overlay(target: CharacterBody3D, strength: float, duration: float) -> void:
	var layer := CanvasLayer.new()
	layer.name = "CS16FlashOverlay"
	layer.layer = 30
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = Color(1.0, 1.0, 1.0, 0.0)
	layer.add_child(rect)
	target.add_child(layer)
	var tween := get_tree().create_tween()
	tween.tween_property(rect, "color:a", strength * 0.92, 0.08)
	tween.tween_interval(duration)
	tween.tween_property(rect, "color:a", 0.0, 0.75)
	tween.tween_callback(layer.queue_free)


func _detonate_smoke() -> void:
	var world := get_parent()
	if world == null:
		return
	var particles := CPUParticles3D.new()
	particles.name = "CS16SmokeCloud"
	particles.amount = 110
	particles.lifetime = SMOKE_LIFETIME
	particles.one_shot = false
	particles.explosiveness = 0.0
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = 1.65
	particles.direction = Vector3.UP
	particles.spread = 180.0
	particles.initial_velocity_min = 0.08
	particles.initial_velocity_max = 0.42
	particles.gravity = Vector3.ZERO
	particles.scale_amount_min = 1.4
	particles.scale_amount_max = 2.8
	particles.color = Color(0.48, 0.5, 0.51, 0.34)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.albedo_color = Color(0.48, 0.5, 0.51, 0.34)
	quad.material = material
	particles.mesh = quad
	world.add_child(particles)
	particles.global_position = global_position
	particles.emitting = true
	get_tree().create_timer(SMOKE_LIFETIME).timeout.connect(particles.queue_free)


func _has_line_of_sight(target_position: Vector3, target: CharacterBody3D) -> bool:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(global_position, target_position)
	query.collision_mask = 1
	query.exclude = [get_rid(), target.get_rid()]
	var hit := space.intersect_ray(query)
	return hit.is_empty()
