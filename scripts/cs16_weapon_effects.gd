extends Node
class_name CS16WeaponEffects
## Lightweight procedural effects that preserve the original game's restrained presentation.

const MAX_LIVE_CASINGS := 12
var _live_casings: Array[RigidBody3D] = []


func play_shot(camera: Camera3D, player: CharacterBody3D, weapon_name: String, impacts: Array) -> void:
	if not is_instance_valid(camera) or not is_instance_valid(player):
		return
	_spawn_muzzle_flash(camera)
	_spawn_shell_casing(camera, player)
	for impact in impacts:
		var impact_position: Vector3 = impact.get("position", Vector3.ZERO)
		var impact_normal: Vector3 = impact.get("normal", Vector3.UP)
		if bool(impact.get("is_bsp", false)):
			_spawn_surface_impact(
				player.get_parent(), impact_position, impact_normal,
				String(impact.get("material", "C"))
			)
		elif int(impact.get("hitgroup", 0)) > 0:
			_spawn_player_hit_effect(player.get_parent(), impact_position, impact_normal)


func _spawn_muzzle_flash(camera: Camera3D) -> void:
	var flash := MeshInstance3D.new()
	flash.name = "CS16MuzzleFlash"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.22, 0.16)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.albedo_color = Color(1.0, 0.66, 0.24, 0.92)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.38, 0.08)
	material.emission_energy_multiplier = 3.0
	quad.material = material
	flash.mesh = quad
	flash.position = Vector3(0.24, -0.17, -0.72)
	camera.add_child(flash)

	var light := OmniLight3D.new()
	light.name = "CS16MuzzleLight"
	light.position = flash.position
	light.light_color = Color(1.0, 0.56, 0.22)
	light.light_energy = 1.5
	light.omni_range = 3.0
	light.shadow_enabled = false
	camera.add_child(light)
	var tween := create_tween()
	tween.tween_property(flash, "scale", Vector3(1.65, 1.65, 1.0), 0.045)
	tween.parallel().tween_property(material, "albedo_color:a", 0.0, 0.045)
	tween.parallel().tween_property(light, "light_energy", 0.0, 0.055)
	tween.tween_callback(flash.queue_free)
	tween.tween_callback(light.queue_free)


func _spawn_shell_casing(camera: Camera3D, player: CharacterBody3D) -> void:
	var world := player.get_parent()
	if world == null:
		return

	# Timed-out casings may already be freed while their references remain in the array.
	# Prune them before reading a typed element from the array.
	var valid_casings: Array[RigidBody3D] = []
	for casing_ref in _live_casings:
		if is_instance_valid(casing_ref):
			valid_casings.append(casing_ref)
	_live_casings = valid_casings

	while _live_casings.size() >= MAX_LIVE_CASINGS:
		var oldest = _live_casings.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()

	var casing := RigidBody3D.new()
	casing.name = "CS16ShellCasing"
	casing.mass = 0.012
	casing.collision_layer = 0
	casing.collision_mask = 1
	casing.linear_damp = 0.25
	casing.angular_damp = 0.2
	var shape := CollisionShape3D.new()
	var cylinder_shape := CylinderShape3D.new()
	cylinder_shape.radius = 0.012
	cylinder_shape.height = 0.045
	shape.shape = cylinder_shape
	shape.rotation.z = PI * 0.5
	casing.add_child(shape)
	var visual := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.009
	cylinder.bottom_radius = 0.009
	cylinder.height = 0.045
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.72, 0.48, 0.16)
	brass.metallic = 0.82
	brass.roughness = 0.28
	cylinder.material = brass
	visual.mesh = cylinder
	visual.rotation.z = PI * 0.5
	casing.add_child(visual)
	world.add_child(casing)
	casing.global_position = camera.global_position + camera.global_basis.x * 0.24 - camera.global_basis.y * 0.12 - camera.global_basis.z * 0.28
	casing.apply_central_impulse(camera.global_basis.x * 0.72 + camera.global_basis.y * 0.42 - camera.global_basis.z * 0.12)
	casing.apply_torque_impulse(Vector3(randf_range(-0.08, 0.08), randf_range(-0.08, 0.08), randf_range(-0.08, 0.08)))
	_live_casings.append(casing)
	get_tree().create_timer(2.5).timeout.connect(casing.queue_free)


func _spawn_player_hit_effect(world: Node, position: Vector3, normal: Vector3) -> void:
	if world == null:
		return
	var particles := CPUParticles3D.new()
	particles.name = "CS16BloodImpact"
	particles.set_meta("cs16_effect_type", "player_hit")
	particles.amount = 5
	particles.lifetime = 0.24
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.emitting = true
	particles.direction = normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
	particles.spread = 38.0
	particles.initial_velocity_min = 0.45
	particles.initial_velocity_max = 1.15
	particles.gravity = Vector3(0.0, -2.5, 0.0)
	var blood_mesh := SphereMesh.new()
	blood_mesh.radius = 0.009
	blood_mesh.height = 0.018
	var blood_material := StandardMaterial3D.new()
	blood_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blood_material.albedo_color = Color(0.42, 0.012, 0.018)
	blood_mesh.material = blood_material
	particles.mesh = blood_mesh
	world.add_child(particles)
	particles.global_position = position
	get_tree().create_timer(particles.lifetime + 0.1).timeout.connect(particles.queue_free)


func _spawn_surface_impact(world: Node, position: Vector3, normal: Vector3, material_type: String) -> void:
	if world == null:
		return
	var colors := {
		"C": Color(0.62, 0.62, 0.58),
		"M": Color(1.0, 0.58, 0.18),
		"G": Color(1.0, 0.72, 0.32),
		"V": Color(0.78, 0.82, 0.72),
		"T": Color(0.78, 0.64, 0.42),
		"P": Color(0.72, 0.78, 0.82),
		"W": Color(0.58, 0.38, 0.22),
	}
	var impact_color: Color = colors.get(material_type, colors.C)
	var particles := CPUParticles3D.new()
	particles.name = "CS16SurfaceImpact"
	particles.set_meta("cs16_effect_type", "surface_impact")
	particles.set_meta("cs16_material_type", material_type)
	particles.amount = 10 if material_type == "M" else 7
	particles.lifetime = 0.28 if material_type == "M" else 0.38
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.emitting = true
	particles.direction = normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
	particles.spread = 48.0
	particles.initial_velocity_min = 0.8 if material_type != "M" else 1.8
	particles.initial_velocity_max = 1.8 if material_type != "M" else 3.2
	particles.gravity = Vector3(0.0, -9.8, 0.0)
	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.012
	particle_mesh.height = 0.024
	var particle_material := StandardMaterial3D.new()
	particle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle_material.albedo_color = impact_color
	if material_type == "M" or material_type == "G":
		particle_material.emission_enabled = true
		particle_material.emission = impact_color
		particle_material.emission_energy_multiplier = 1.5
	particle_mesh.material = particle_material
	particles.mesh = particle_mesh
	world.add_child(particles)
	particles.global_position = position + particles.direction * 0.015
	get_tree().create_timer(particles.lifetime + 0.15).timeout.connect(particles.queue_free)
