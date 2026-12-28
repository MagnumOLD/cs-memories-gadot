extends Node
class_name CS16BombController

const WORLD_ITEM_SCENE := preload("res://scenes/world_item.tscn")
const MODEL_TEXTURE_BINDER := preload("res://scripts/cs16_model_texture_binder.gd")
const EFFECT_SPRITE_MANIFEST := "res://sprites/original_effects/manifest.json"
## Classic single-carrier C4 planting, fuse and defuse rules for the de_dust2 prototype.

enum BombState {
	NONE,
	CARRIED,
	DROPPED,
	PLANTING,
	PLANTED,
	DEFUSING,
	EXPLODED,
	DEFUSED,
}

const PLANT_SECONDS := 3.0
const BOMB_FUSE_SECONDS := 35.0
const DEFUSE_SECONDS := 10.0
const DEFUSE_WITH_KIT_SECONDS := 5.0
const INTERACTION_RADIUS := 1.6
const PLANT_MOVE_TOLERANCE := 0.18
const EXPLOSION_DAMAGE := 500.0
const EXPLOSION_RADIUS := 31.25
# GoldSrc C4 entity damage is 100; its TE_SPRITE scale byte wraps to 151 (15.1).
const BOMB_EFFECT_SCALE := 15.1
# (100 - 24) * 0.6 GoldSrc units, converted at 0.025 m per unit.
const BOMB_EFFECT_ORIGIN_OFFSET := 1.14

signal bomb_state_changed(state: int)
signal bomb_planted(site: String)
signal bomb_timer_changed(seconds_left: float)
signal round_result(winner: int)

var match_state: CS16MatchState
var buy_system: CS16BuySystem
var player: CharacterBody3D
var world_root: Node
var bomb_state := BombState.NONE
var has_bomb := false
var bomb_selected := false
var current_bomb_site := ""
var planted_position := Vector3.ZERO
var explosion_position := Vector3.ZERO
var _plant_started_at_msec := 0
var _plant_origin := Vector3.ZERO
var _plant_button_held := false
var _plant_speed_scale_before := -1.0
var _planted_at_msec := 0
var _defuse_started_at_msec := 0
var _defuse_duration := DEFUSE_SECONDS
var _planted_device: Node3D
var _last_timer_second := -1
var _effect_sprite_manifest: Dictionary = {}
var _effect_sprite_manifest_loaded := false


func configure(state: CS16MatchState, purchases: CS16BuySystem, controlled_player: CharacterBody3D, world: Node) -> void:
	match_state = state
	buy_system = purchases
	player = controlled_player
	world_root = world


func assign_bomb(carrier: CharacterBody3D) -> bool:
	if match_state == null or match_state.team != CS16MatchState.Team.TERRORISTS:
		return false
	if bomb_state not in [BombState.NONE, BombState.CARRIED, BombState.DROPPED]:
		return false
	player = carrier
	has_bomb = true
	bomb_selected = false
	_set_state(BombState.CARRIED)
	return true


func clear_carried_bomb() -> void:
	if bomb_state == BombState.CARRIED:
		has_bomb = false
		bomb_selected = false
		_set_state(BombState.NONE)


func drop_carried_bomb() -> bool:
	if not has_bomb or bomb_state not in [BombState.CARRIED, BombState.PLANTING] or player == null:
		return false
	var world := world_root
	if world == null:
		return false
	var dropped := WORLD_ITEM_SCENE.instantiate() as CS16WorldItem
	if dropped == null:
		return false
	dropped.configure("c4")
	world.add_child(dropped)
	var forward := -player.global_basis.z
	dropped.global_position = player.global_position + forward * 0.55 + Vector3.UP * 0.2
	dropped.global_rotation.y = player.global_rotation.y
	dropped.apply_central_impulse(forward * 0.06 + Vector3.UP * 0.06)
	has_bomb = false
	bomb_selected = false
	_plant_button_held = false
	_restore_plant_speed()
	_plant_started_at_msec = 0
	_set_state(BombState.DROPPED)
	return true


func try_pickup_bomb(carrier: CharacterBody3D) -> bool:
	if bomb_state != BombState.DROPPED or carrier == null or match_state == null:
		return false
	if match_state.team != CS16MatchState.Team.TERRORISTS or not carrier.is_in_group("cs16_team_t"):
		return false
	var damageable := carrier.get_node_or_null("CS16Damageable") as CS16Damageable
	if damageable == null or not damageable.is_alive:
		return false
	return assign_bomb(carrier)


func select_bomb() -> bool:
	if not has_bomb or bomb_state != BombState.CARRIED:
		return false
	bomb_selected = true
	return true


func clear_selection() -> void:
	bomb_selected = false


func toggle_selection() -> bool:
	if not has_bomb or bomb_state != BombState.CARRIED:
		return false
	bomb_selected = not bomb_selected
	return true


func has_selected_bomb() -> bool:
	return has_bomb and bomb_selected and bomb_state == BombState.CARRIED


func set_bomb_zone(site: String, inside: bool) -> void:
	if inside:
		current_bomb_site = site
	elif current_bomb_site == site:
		current_bomb_site = ""


func begin_plant() -> bool:
	if not has_selected_bomb() or not in_bomb_zone() or match_state == null or player == null:
		return false
	if not match_state.round_active or match_state.team != CS16MatchState.Team.TERRORISTS:
		return false
	if not _is_player_on_ground():
		return false
	_plant_started_at_msec = Time.get_ticks_msec()
	_plant_button_held = true
	_plant_speed_scale_before = float(player.get("game_speed_scale"))
	player.set("game_speed_scale", 1.0 / 320.0)
	player.velocity = Vector3.ZERO
	_play_world_sound("c4_click.wav")
	_plant_origin = player.global_position
	_set_state(BombState.PLANTING)
	return true


func release_plant_input() -> void:
	if bomb_state == BombState.PLANTING:
		_plant_button_held = false
		_cancel_plant()


func _is_player_on_ground() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var movement_state: Variant = player.get("state")
	return movement_state != null and bool(movement_state.on_floor)


func _restore_plant_speed() -> void:
	if _plant_speed_scale_before < 0.0:
		return
	if player != null and is_instance_valid(player):
		player.set("game_speed_scale", _plant_speed_scale_before)
	_plant_speed_scale_before = -1.0


func in_bomb_zone() -> bool:
	return not current_bomb_site.is_empty()


func try_interact() -> bool:
	if bomb_state not in [BombState.PLANTED, BombState.DEFUSING] or player == null or match_state == null:
		return false
	if match_state.team != CS16MatchState.Team.COUNTER_TERRORISTS:
		return false
	if player.global_position.distance_to(planted_position) > INTERACTION_RADIUS:
		return false
	if bomb_state == BombState.DEFUSING:
		return true
	_defuse_started_at_msec = Time.get_ticks_msec()
	_defuse_duration = DEFUSE_WITH_KIT_SECONDS if buy_system != null and buy_system.defuse_kit_owned else DEFUSE_SECONDS
	_set_state(BombState.DEFUSING)
	_play_world_sound("c4_disarm.wav")
	return true


func get_hud_text() -> String:
	match bomb_state:
		BombState.CARRIED:
			return "C4 — нажми 5, чтобы выбрать" if not bomb_selected else ("C4 — зона " + current_bomb_site if in_bomb_zone() else "C4 — иди на точку A/B")
		BombState.DROPPED:
			return "C4 — бомба на земле"
		BombState.PLANTING:
			var elapsed := float(Time.get_ticks_msec() - _plant_started_at_msec) / 1000.0
			return "УСТАНОВКА C4: %.1f сек." % maxf(0.0, PLANT_SECONDS - elapsed)
		BombState.PLANTED, BombState.DEFUSING:
			var elapsed_bomb := float(Time.get_ticks_msec() - _planted_at_msec) / 1000.0
			var remaining := maxf(0.0, BOMB_FUSE_SECONDS - elapsed_bomb)
			return ("РАЗМИНИРОВАНИЕ — " if bomb_state == BombState.DEFUSING else "БОМБА — ") + "%.1f сек." % remaining
		BombState.EXPLODED:
			return "C4 ВЗОРВАНА"
		BombState.DEFUSED:
			return "C4 ОБЕЗВРЕЖЕНА"
		_:
			return ""


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if bomb_state == BombState.PLANTING:
		if player == null or not _plant_button_held or not in_bomb_zone() or not _is_player_on_ground() or player.global_position.distance_to(_plant_origin) > PLANT_MOVE_TOLERANCE:
			_cancel_plant()
			return
		var plant_elapsed := float(now - _plant_started_at_msec) / 1000.0
		if plant_elapsed >= PLANT_SECONDS:
			_complete_plant()
	elif bomb_state in [BombState.PLANTED, BombState.DEFUSING]:
		var elapsed := float(now - _planted_at_msec) / 1000.0
		var remaining := maxf(0.0, BOMB_FUSE_SECONDS - elapsed)
		var second := int(ceil(remaining))
		if second != _last_timer_second:
			_last_timer_second = second
			bomb_timer_changed.emit(remaining)
			_play_world_sound(_get_bomb_beep_file(remaining), -8.0)
		if remaining <= 0.0:
			_explode_bomb()
			return
		if bomb_state == BombState.DEFUSING:
			if player == null or player.global_position.distance_to(planted_position) > INTERACTION_RADIUS:
				_set_state(BombState.PLANTED)
				return
			var defuse_elapsed := float(now - _defuse_started_at_msec) / 1000.0
			if defuse_elapsed >= _defuse_duration:
				_complete_defuse()


func _cancel_plant() -> void:
	_plant_started_at_msec = 0
	_plant_button_held = false
	_restore_plant_speed()
	_set_state(BombState.CARRIED)


func _complete_plant() -> void:
	if bomb_state != BombState.PLANTING or player == null:
		return
	_restore_plant_speed()
	_plant_button_held = false
	planted_position = player.global_position + Vector3.UP * 0.08
	has_bomb = false
	bomb_selected = false
	_planted_at_msec = Time.get_ticks_msec()
	_last_timer_second = -1
	_spawn_planted_device()
	_play_world_sound("c4_plant.wav")
	_set_state(BombState.PLANTED)
	bomb_planted.emit(current_bomb_site)


func _spawn_planted_device() -> void:
	var world := world_root
	if world == null:
		return
	_planted_device = Node3D.new()
	_planted_device.name = "CS16PlantedC4"
	var planted_scene := load("res://models/items/c4_planted/worldmodel.scn") as PackedScene
	if planted_scene == null:
		push_error("Could not load the original CS16 planted C4 world model.")
		return
	var original_model := planted_scene.instantiate() as Node3D
	if original_model == null:
		push_error("Could not instantiate the original CS16 planted C4 world model.")
		return
	original_model.name = "OriginalPlantedC4Model"
	var textured_surfaces := MODEL_TEXTURE_BINDER.apply_equipment_world(original_model, "c4_planted")
	if textured_surfaces <= 0:
		original_model.free()
		push_error("Original CS16 planted C4 world model has no bound GoldSrc textures.")
		return
	_planted_device.add_child(original_model)
	var led := OmniLight3D.new()
	led.name = "C4StatusLight"
	led.position = Vector3(0.0, 0.08, 0.0)
	led.light_color = Color(1.0, 0.04, 0.025)
	led.light_energy = 0.65
	led.omni_range = 1.1
	led.shadow_enabled = false
	_planted_device.add_child(led)
	world.add_child(_planted_device)
	_planted_device.global_position = planted_position


func _complete_defuse() -> void:
	_set_state(BombState.DEFUSED)
	_play_world_sound("c4_disarmed.wav")
	_remove_planted_device()
	if match_state != null:
		match_state.finish_round(CS16MatchState.Team.COUNTER_TERRORISTS)
	round_result.emit(CS16MatchState.Team.COUNTER_TERRORISTS)


func _explode_bomb() -> void:
	if bomb_state not in [BombState.PLANTED, BombState.DEFUSING]:
		return
	_set_state(BombState.EXPLODED)
	explosion_position = planted_position + Vector3.UP * BOMB_EFFECT_ORIGIN_OFFSET
	_play_world_sound("c4_explode1.wav", 0.0)
	var debris_sounds: Array[String] = []
	for sound_index in range(1, 4):
		var debris_name := "debris%d.wav" % sound_index
		if ResourceLoader.exists("res://sound/weapons/" + debris_name):
			debris_sounds.append(debris_name)
	if not debris_sounds.is_empty():
		_play_world_sound(debris_sounds[randi_range(0, debris_sounds.size() - 1)], -5.0)
	_apply_bomb_damage()
	_spawn_bomb_blast()
	_remove_planted_device()
	if match_state != null:
		match_state.finish_round(CS16MatchState.Team.TERRORISTS)
	round_result.emit(CS16MatchState.Team.TERRORISTS)


func _apply_bomb_damage() -> void:
	if player == null:
		return
	for candidate in get_tree().get_nodes_in_group("cs16_players"):
		if not is_instance_valid(candidate) or not (candidate is CharacterBody3D):
			continue
		var target := candidate as CharacterBody3D
		var damageable := target.get_node_or_null("CS16Damageable") as CS16Damageable
		if damageable == null or not damageable.is_alive:
			continue
		var target_position := target.global_position + Vector3.UP * 0.85
		var distance := explosion_position.distance_to(target_position)
		if distance > EXPLOSION_RADIUS:
			continue
		# GoldSrc RadiusDamage traces to the target; solid map geometry blocks C4 damage.
		var ray_from := explosion_position + Vector3.UP * 0.025
		var query := PhysicsRayQueryParameters3D.create(ray_from, target_position, 1)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		# GoldSrc RadiusDamage traces with ignore_monsters: players do not shield one another from C4.
		var excluded_players: Array[RID] = []
		for other_player in get_tree().get_nodes_in_group("cs16_players"):
			if other_player is CharacterBody3D:
				excluded_players.append((other_player as CharacterBody3D).get_rid())
		query.exclude = excluded_players
		var world: World3D = player.get_world_3d()
		if world != null:
			var obstruction: Dictionary = world.direct_space_state.intersect_ray(query)
			if not obstruction.is_empty():
				continue
		var amount := EXPLOSION_DAMAGE * (1.0 - distance / EXPLOSION_RADIUS)
		if amount > 0.0:
			damageable.apply_damage(amount, target_position, (target_position - explosion_position).normalized(), player, CS16Damageable.HITGROUP_GENERIC)


func _spawn_bomb_blast() -> void:
	var world := world_root
	if world == null:
		return
	var blast := Node3D.new()
	blast.name = "CS16BombBlast"
	world.add_child(blast)
	blast.global_position = explosion_position

	# ReGameDLL_CS CGrenade::Explode2 sends fexplo, eexplo, fexplo and zerogxplode.
	var wide_offset_a := Vector3(randf_range(-12.8, 12.8), randf_range(-0.25, 0.25), randf_range(-12.8, 12.8))
	var wide_offset_b := Vector3(randf_range(-12.8, 12.8), randf_range(-0.25, 0.25), randf_range(-12.8, 12.8))
	var wide_offset_c := Vector3(randf_range(-12.8, 12.8), randf_range(-0.25, 0.25), randf_range(-12.8, 12.8))
	var sprite_count := 0
	if _spawn_original_bomb_sprite(blast, "fexplo", Vector3(0.0, -0.25, 0.0), BOMB_EFFECT_SCALE, 150.0):
		sprite_count += 1
	if _spawn_original_bomb_sprite(blast, "eexplo", wide_offset_a, BOMB_EFFECT_SCALE, 150.0):
		sprite_count += 1
	if _spawn_original_bomb_sprite(blast, "fexplo", wide_offset_b, BOMB_EFFECT_SCALE, 150.0):
		sprite_count += 1
	if _spawn_original_bomb_sprite(blast, "zerogxplode", wide_offset_c, BOMB_EFFECT_SCALE, 17.0):
		sprite_count += 1
	if sprite_count == 0:
		_spawn_bomb_fireball_fallback(blast)
	_spawn_bomb_scorch(world)
	_spawn_bomb_sparks(blast)
	_apply_bomb_screen_shake()
	get_tree().create_timer(0.85).timeout.connect(_spawn_bomb_smoke)
	get_tree().create_timer(3.2).timeout.connect(blast.queue_free)


func _spawn_original_bomb_sprite(parent: Node3D, sprite_name: String, local_position: Vector3, sprite_scale: float, fps_override: float = 0.0) -> bool:
	_load_effect_sprite_manifest()
	var sprite_info: Dictionary = (_effect_sprite_manifest.get("sprites", {}) as Dictionary).get(sprite_name, {})
	var frame_info: Array = sprite_info.get("frames", [])
	if frame_info.is_empty():
		return false
	var sprite_frames := SpriteFrames.new()
	sprite_frames.set_animation_loop("default", false)
	var animation_fps := float(sprite_info.get("fps", 15.0))
	if fps_override > 0.0:
		animation_fps = fps_override
	sprite_frames.set_animation_speed("default", maxf(animation_fps, 1.0))
	for frame_data in frame_info:
		if not (frame_data is Dictionary):
			continue
		var texture_path := "res://" + String(frame_data.get("file", "")).trim_prefix("res://")
		var texture := load(texture_path) as Texture2D
		if texture != null:
			sprite_frames.add_frame("default", texture)
	if sprite_frames.get_frame_count("default") <= 0:
		return false
	var sprite := AnimatedSprite3D.new()
	var sprite_node_name := "Original_" + sprite_name
	var sprite_name_suffix := 2
	while parent.has_node(NodePath(sprite_node_name)):
		sprite_node_name = "Original_%s_%d" % [sprite_name, sprite_name_suffix]
		sprite_name_suffix += 1
	sprite.name = sprite_node_name
	sprite.sprite_frames = sprite_frames
	sprite.animation = "default"
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.shaded = false
	sprite.pixel_size = 0.025
	sprite.scale = Vector3.ONE * sprite_scale
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if int(sprite_info.get("texture_format", 0)) == 1:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sprite.material_override = material
	parent.add_child(sprite)
	sprite.position = local_position
	sprite.animation_finished.connect(sprite.queue_free)
	sprite.play("default")
	return true


func _load_effect_sprite_manifest() -> void:
	if _effect_sprite_manifest_loaded:
		return
	_effect_sprite_manifest_loaded = true
	if not FileAccess.file_exists(EFFECT_SPRITE_MANIFEST):
		return
	var file := FileAccess.open(EFFECT_SPRITE_MANIFEST, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		_effect_sprite_manifest = parsed


func _spawn_bomb_fireball_fallback(parent: Node3D) -> void:
	var core := MeshInstance3D.new()
	core.name = "FallbackFireball"
	var sphere := SphereMesh.new()
	sphere.radius = 0.55
	sphere.height = 1.1
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.42, 0.08, 0.92)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.24, 0.025)
	material.emission_energy_multiplier = 3.0
	sphere.material = material
	core.mesh = sphere
	parent.add_child(core)
	var tween := get_tree().create_tween()
	tween.tween_property(core, "scale", Vector3.ONE * 8.0, 0.42)
	tween.parallel().tween_property(material, "albedo_color", Color(1.0, 0.12, 0.015, 0.0), 0.42)
	tween.tween_callback(core.queue_free)


func _spawn_bomb_sparks(parent: Node3D) -> void:
	var shower_count := randi_range(0, 3)
	for shower_index in range(shower_count):
		var particles := CPUParticles3D.new()
		particles.name = "BombSparkShower_%d" % shower_index
		particles.amount = 16
		particles.lifetime = 1.0
		particles.one_shot = true
		particles.explosiveness = 1.0
		particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		particles.emission_sphere_radius = 0.035
		particles.direction = Vector3.UP
		particles.spread = 55.0
		particles.initial_velocity_min = 3.0
		particles.initial_velocity_max = 9.0
		particles.gravity = Vector3(0.0, -10.0, 0.0)
		particles.scale_amount_min = 0.025
		particles.scale_amount_max = 0.065
		particles.color = Color(1.0, 0.64, 0.18, 1.0)
		var spark_mesh := SphereMesh.new()
		spark_mesh.radius = 0.035
		spark_mesh.height = 0.07
		var spark_material := StandardMaterial3D.new()
		spark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		spark_material.albedo_color = Color(1.0, 0.58, 0.12)
		spark_material.emission_enabled = true
		spark_material.emission = Color(1.0, 0.36, 0.05)
		spark_material.emission_energy_multiplier = 2.0
		spark_mesh.material = spark_material
		particles.mesh = spark_mesh
		parent.add_child(particles)
		particles.position = Vector3(randf_range(-0.4, 0.4), 0.04, randf_range(-0.4, 0.4))
		particles.emitting = true
		get_tree().create_timer(particles.lifetime + 0.1).timeout.connect(particles.queue_free)


func _spawn_bomb_scorch(world: Node3D) -> void:
	var scorch_name := "scorch1" if randi_range(0, 1) == 0 else "scorch2"
	var texture_path := "res://textures/decals/%s.png" % scorch_name
	var scorch_texture: Texture2D = null
	if ResourceLoader.exists(texture_path):
		scorch_texture = load(texture_path) as Texture2D
	if scorch_texture == null:
		scorch_texture = _create_procedural_scorch_texture()

	var hit_position := planted_position
	var hit_normal := Vector3.UP
	if player != null:
		var world_3d: World3D = player.get_world_3d()
		if world_3d != null:
			var query := PhysicsRayQueryParameters3D.create(planted_position + Vector3.UP * 0.5, planted_position - Vector3.UP * 2.0, 1)
			query.collide_with_areas = false
			var hit := world_3d.direct_space_state.intersect_ray(query)
			if not hit.is_empty():
				hit_position = hit.position
				hit_normal = hit.normal

	var decal := Decal.new()
	decal.name = "CS16BombScorch"
	decal.texture_albedo = scorch_texture
	decal.size = Vector3(3.4, 3.4, 0.65)
	decal.modulate = Color(1.0, 1.0, 1.0, 0.92)
	decal.cull_mask = 1
	world.add_child(decal)
	decal.global_position = hit_position + hit_normal * 0.035
	var up_vector := Vector3.UP
	if absf(hit_normal.dot(up_vector)) > 0.95:
		up_vector = Vector3.FORWARD
	decal.look_at(hit_position - hit_normal, up_vector)
	decal.add_to_group("cs16_round_temporary_effects")


func _create_procedural_scorch_texture() -> Texture2D:
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(64):
			var radius := Vector2(float(x) - 31.5, float(y) - 31.5).length() / 31.5
			var alpha := pow(clampf(1.0 - radius, 0.0, 1.0), 1.8) * randf_range(0.68, 0.9)
			image.set_pixel(x, y, Color(0.045, 0.035, 0.028, alpha))
	return ImageTexture.create_from_image(image)

func _spawn_bomb_smoke() -> void:
	var world := world_root
	if world == null or not is_instance_valid(world):
		return
	var smoke_root := Node3D.new()
	smoke_root.name = "CS16BombSmoke"
	world.add_child(smoke_root)
	smoke_root.global_position = explosion_position
	if _spawn_original_bomb_sprite(smoke_root, "steam1", Vector3.ZERO, 15.0, 8.0):
		get_tree().create_timer(4.0).timeout.connect(smoke_root.queue_free)
		return
	var particles := CPUParticles3D.new()
	particles.name = "FallbackBombSmoke"
	particles.amount = 48
	particles.lifetime = 3.0
	particles.one_shot = true
	particles.explosiveness = 0.12
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = 0.7
	particles.direction = Vector3.UP
	particles.spread = 180.0
	particles.initial_velocity_min = 0.2
	particles.initial_velocity_max = 1.1
	particles.gravity = Vector3(0.0, 0.35, 0.0)
	particles.scale_amount_min = 1.1
	particles.scale_amount_max = 2.8
	particles.color = Color(0.38, 0.39, 0.4, 0.42)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var smoke_material := StandardMaterial3D.new()
	smoke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	smoke_material.albedo_color = Color(0.38, 0.39, 0.4, 0.42)
	quad.material = smoke_material
	particles.mesh = quad
	smoke_root.add_child(particles)
	particles.emitting = true
	get_tree().create_timer(particles.lifetime + 0.2).timeout.connect(smoke_root.queue_free)


func _apply_bomb_screen_shake() -> void:
	var cameras: Array[Camera3D] = []
	var active_camera := get_viewport().get_camera_3d()
	if active_camera != null:
		cameras.append(active_camera)
	for candidate in get_tree().get_nodes_in_group("cs16_players"):
		if not is_instance_valid(candidate):
			continue
		var candidate_camera := candidate.get_node_or_null("Camera3D") as Camera3D
		if candidate_camera != null and not cameras.has(candidate_camera):
			cameras.append(candidate_camera)
	for camera in cameras:
		if camera.global_position.distance_to(planted_position) > 75.0:
			continue
		var base_position := camera.position
		var tween := get_tree().create_tween()
		for _step in range(25):
			var offset := Vector3(randf_range(-0.55, 0.55), randf_range(-0.45, 0.45), 0.0)
			tween.tween_property(camera, "position", base_position + offset, 0.04)
		tween.tween_property(camera, "position", base_position, 0.08)

func _get_bomb_beep_file(seconds_left: float) -> String:
	if seconds_left > 28.0:
		return "c4_beep1.wav"
	if seconds_left > 21.0:
		return "c4_beep2.wav"
	if seconds_left > 14.0:
		return "c4_beep3.wav"
	if seconds_left > 7.0:
		return "c4_beep4.wav"
	return "c4_beep5.wav"


func _play_world_sound(file_name: String, volume_db: float = -3.0) -> void:
	var world := world_root
	if world == null:
		return
	var sound_path := "res://sound/weapons/" + file_name
	var stream := load(sound_path) as AudioStream
	if stream == null:
		push_warning("Original CS16 C4 sound is unavailable: " + file_name)
		return
	var audio := AudioStreamPlayer3D.new()
	audio.name = "CS16C4Audio"
	audio.stream = stream
	audio.volume_db = volume_db
	audio.unit_size = 1.0
	audio.max_distance = 45.0
	world.add_child(audio)
	audio.global_position = explosion_position if bomb_state == BombState.EXPLODED else (planted_position if bomb_state in [BombState.PLANTED, BombState.DEFUSING, BombState.DEFUSED] else (player.global_position if player != null else Vector3.ZERO))
	audio.finished.connect(audio.queue_free)
	audio.play()


func _remove_planted_device() -> void:
	if is_instance_valid(_planted_device):
		_planted_device.queue_free()
	_planted_device = null


func reset_for_new_round() -> void:
	_restore_plant_speed()
	_plant_button_held = false
	_remove_planted_device()
	has_bomb = false
	bomb_selected = false
	current_bomb_site = ""
	planted_position = Vector3.ZERO
	explosion_position = Vector3.ZERO
	_plant_started_at_msec = 0
	_planted_at_msec = 0
	_defuse_started_at_msec = 0
	_last_timer_second = -1
	_set_state(BombState.NONE)


func _set_state(value: BombState) -> void:
	if bomb_state == value:
		return
	bomb_state = value
	bomb_state_changed.emit(bomb_state)
