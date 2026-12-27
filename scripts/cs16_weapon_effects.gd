extends Node
class_name CS16WeaponEffects
## Lightweight procedural effects that preserve the original game's restrained presentation.

const MAX_LIVE_CASINGS := 12
const MAX_LIVE_DECALS := 64
const PISTOL_SHELL_MODEL_PATH := "res://models/effects/pshell.mdl"
const RIFLE_SHELL_MODEL_PATH := "res://models/effects/rshell.mdl"
const LARGE_RIFLE_SHELL_MODEL_PATH := "res://models/effects/rshell_big.mdl"
const MUZZLE_FLASH_TEXTURES := [
	preload("res://sprites/original_effects/muzzleflash1.tga"),
	preload("res://sprites/original_effects/muzzleflash2.tga"),
	preload("res://sprites/original_effects/muzzleflash3.tga"),
	preload("res://sprites/original_effects/muzzleflash4.tga"),
]
const BULLET_DECAL_TEXTURES := [
	preload("res://textures/decals/shot1.tga"),
	preload("res://textures/decals/shot2.tga"),
	preload("res://textures/decals/shot3.tga"),
	preload("res://textures/decals/shot4.tga"),
	preload("res://textures/decals/shot5.tga"),
]
var _live_casings: Array[RigidBody3D] = []
var _live_decals: Array[Decal] = []


func play_shot(camera: Camera3D, player: CharacterBody3D, weapon_name: String, impacts: Array, viewmodel: CS16ViewModel = null) -> void:
	if not is_instance_valid(camera) or not is_instance_valid(player):
		return
	_spawn_muzzle_flash(camera, weapon_name, viewmodel)
	_spawn_shell_casing(camera, player, weapon_name, viewmodel)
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


func _spawn_muzzle_flash(camera: Camera3D, weapon_name: String, viewmodel: CS16ViewModel = null) -> void:
	var flash := Sprite3D.new()
	flash.name = "CS16MuzzleFlash"
	var texture_index := randi_range(0, MUZZLE_FLASH_TEXTURES.size() - 1)
	if weapon_name in ["usp", "glock18"]:
		texture_index = 0 if randi_range(0, 1) == 0 else 3
	var texture: Texture2D = MUZZLE_FLASH_TEXTURES[texture_index]
	flash.texture = texture
	flash.pixel_size = 0.0035
	flash.centered = true
	flash.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.albedo_texture = texture
	material.albedo_color = Color(1.0, 1.0, 1.0, 0.95)
	material.emission_enabled = true
	material.emission_texture = texture
	material.emission = Color(1.0, 0.72, 0.38)
	material.emission_energy_multiplier = 1.8
	flash.material_override = material
	camera.add_child(flash)
	flash.global_position = viewmodel.get_muzzle_global_position() if viewmodel != null else camera.global_position + camera.global_basis.x * 0.24 - camera.global_basis.y * 0.17 - camera.global_basis.z * 0.72

	var light := OmniLight3D.new()
	light.name = "CS16MuzzleLight"
	camera.add_child(light)
	light.global_position = flash.global_position
	light.light_color = Color(1.0, 0.56, 0.22)
	light.light_energy = 1.5
	light.omni_range = 3.0
	light.shadow_enabled = false
	var tween := create_tween()
	tween.tween_property(flash, "scale", Vector3(1.65, 1.65, 1.0), 0.045)
	tween.parallel().tween_property(flash, "modulate:a", 0.0, 0.045)
	tween.parallel().tween_property(light, "light_energy", 0.0, 0.055)
	tween.tween_callback(flash.queue_free)
	tween.tween_callback(light.queue_free)


func _spawn_shell_casing(camera: Camera3D, player: CharacterBody3D, weapon_name: String, viewmodel: CS16ViewModel = null) -> void:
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
	var shell_radius := 0.0075
	var shell_height := 0.042
	if weapon_name in ["usp", "glock18", "p228", "deagle", "fiveseven", "elite"]:
		shell_radius = 0.006
		shell_height = 0.030
	elif weapon_name == "m249":
		shell_radius = 0.009
		shell_height = 0.050
	elif weapon_name in ["m3", "xm1014"]:
		shell_radius = 0.012
		shell_height = 0.045
	var shape := CollisionShape3D.new()
	var cylinder_shape := CylinderShape3D.new()
	cylinder_shape.radius = shell_radius
	cylinder_shape.height = shell_height
	shape.shape = cylinder_shape
	shape.rotation.z = PI * 0.5
	casing.add_child(shape)
	var shell_scene := _shell_scene_for_weapon(weapon_name)
	var shell_model: Node = shell_scene.instantiate() if shell_scene != null else null
	if shell_model is Node3D:
		shell_model.name = "GoldSrcShellModel"
		casing.add_child(shell_model)
	else:
		if shell_model != null:
			shell_model.free()
		_create_procedural_shotgun_shell(casing, shell_radius, shell_height)
	world.add_child(casing)
	casing.global_position = viewmodel.get_ejection_global_position() if viewmodel != null else camera.global_position + camera.global_basis.x * 0.24 - camera.global_basis.y * 0.12 - camera.global_basis.z * 0.28
	casing.apply_central_impulse(camera.global_basis.x * 0.72 + camera.global_basis.y * 0.42 - camera.global_basis.z * 0.12)
	casing.apply_torque_impulse(Vector3(randf_range(-0.08, 0.08), randf_range(-0.08, 0.08), randf_range(-0.08, 0.08)))
	_live_casings.append(casing)
	get_tree().create_timer(2.5).timeout.connect(casing.queue_free)


func _shell_scene_for_weapon(weapon_name: String) -> PackedScene:
	if weapon_name in ["usp", "glock18", "p228", "deagle", "fiveseven", "elite"]:
		return ResourceLoader.load(PISTOL_SHELL_MODEL_PATH) as PackedScene
	if weapon_name == "m249":
		return ResourceLoader.load(LARGE_RIFLE_SHELL_MODEL_PATH) as PackedScene
	if weapon_name in ["m3", "xm1014"]:
		# The original shotgunshell.mdl is not present in the repository yet.
		return null
	return ResourceLoader.load(RIFLE_SHELL_MODEL_PATH) as PackedScene


func _create_procedural_shotgun_shell(casing: RigidBody3D, radius: float, height: float) -> void:
	var visual := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius * 0.78
	cylinder.bottom_radius = radius
	cylinder.height = height
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.72, 0.48, 0.16)
	brass.metallic = 0.82
	brass.roughness = 0.28
	cylinder.material = brass
	visual.mesh = cylinder
	visual.rotation.z = PI * 0.5
	casing.add_child(visual)


func play_knife_hit(world: Node, position: Vector3, normal: Vector3) -> void:
	_spawn_player_hit_effect(world, position, normal)


func _spawn_bullet_decal(world: Node, position: Vector3, normal: Vector3) -> void:
	if world == null:
		return
	var valid_decals: Array[Decal] = []
	for decal_ref in _live_decals:
		if is_instance_valid(decal_ref):
			valid_decals.append(decal_ref)
	_live_decals = valid_decals
	while _live_decals.size() >= MAX_LIVE_DECALS:
		var oldest: Decal = _live_decals.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()
	var decal := Decal.new()
	decal.name = "CS16BulletDecal"
	decal.texture_albedo = BULLET_DECAL_TEXTURES[randi_range(0, BULLET_DECAL_TEXTURES.size() - 1)]
	decal.size = Vector3(0.16, 0.06, 0.16)
	decal.upper_fade = 0.0
	decal.lower_fade = 0.0
	decal.normal_fade = 0.0
	decal.cull_mask = 0xFFFFFFFF
	decal.albedo_mix = 1.0
	world.add_child(decal)
	var surface_normal := normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
	var tangent := surface_normal.cross(Vector3.UP)
	if tangent.length_squared() < 0.001:
		tangent = surface_normal.cross(Vector3.RIGHT)
	tangent = tangent.normalized()
	var bitangent := tangent.cross(surface_normal).normalized()
	decal.global_transform = Transform3D(
		Basis(tangent, surface_normal, bitangent),
		position + surface_normal * 0.012
	)
	_live_decals.append(decal)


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
	_spawn_bullet_decal(world, position, normal)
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
