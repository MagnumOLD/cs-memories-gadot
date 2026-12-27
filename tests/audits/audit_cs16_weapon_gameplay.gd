extends SceneTree
## Headless integration audit for real animated player hitboxes and CS16 pistol damage.

const PLAYER_SCENE := preload("res://scenes/player.tscn")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var attacker := PLAYER_SCENE.instantiate() as CharacterBody3D
	var target := PLAYER_SCENE.instantiate() as CharacterBody3D
	if attacker == null or target == null:
		_fail("Could not instantiate attacker and target player scenes.")
		return
	attacker.position = Vector3.ZERO
	attacker.rotation = Vector3.ZERO
	target.position = Vector3(0.0, 0.0, -2.5)
	target.rotation = Vector3.ZERO
	get_root().add_child(attacker)
	get_root().add_child(target)
	attacker.set_physics_process(false)
	target.set_physics_process(false)
	for _frame in range(4):
		await physics_frame

	var attacker_state: Variant = attacker.get("state")
	attacker_state.on_floor = true
	attacker.velocity = Vector3.ZERO
	var target_state: Variant = target.get("state")
	target_state.on_floor = true
	target.velocity = Vector3.ZERO

	var controller := attacker.get_node_or_null("WeaponController") as CS16WeaponController
	var attacker_view := attacker.get_node_or_null("CharacterVisual") as CS16PlayerVisual
	var target_view := target.get_node_or_null("CharacterVisual") as CS16PlayerVisual
	var damageable := target.get_node_or_null("CS16Damageable") as CS16Damageable
	var viewmodel := attacker.get_node_or_null("Camera3D/ViewModel") as CS16ViewModel
	if controller == null or viewmodel == null or attacker_view == null or target_view == null or damageable == null:
		_fail("Live player weapon, viewmodel, visual or damageable component is missing.")
		return
	if controller.current_weapon != "usp" or controller.get_magazine() != 12 or controller.get_reserve() != 24:
		_fail("USP starting weapon state must be 12/24.")
		return
	if attacker_view.get_hitbox_count() != 21:
		_fail("Attacker player must retain all 21 imported hitboxes.")
		return
	if not attacker_view.hitboxes_enabled:
		_fail("Every player, including the local shooter, must expose live hitboxes.")
		return
	for own_hitbox in attacker_view.hitbox_areas:
		if own_hitbox.collision_layer != 4:
			_fail("Local player hitbox is not active on the dedicated collision layer.")
			return
	if int(target_view.call("set_hitboxes_enabled", true)) != 21:
		_fail("Target player did not enable all 21 original animated hitboxes.")
		return
	target_view.call("update_animation", 1.0 / 60.0)
	target_view.skeleton.force_update_all_bone_transforms()
	await process_frame
	target_view.skeleton.force_update_all_bone_transforms()
	await physics_frame

	damageable.max_health = 1000.0
	damageable.health = 1000.0
	damageable.armor = 100.0
	damageable.has_helmet = false
	var head_area := _find_hitbox_area(target_view, CS16Damageable.HITGROUP_HEAD)
	if head_area == null:
		_fail("Original player model has no head hitbox area.")
		return
	if not _aim_at_area(attacker, head_area):
		_fail("Could not aim at the original animated head hitbox.")
		return
	var head_shape: CollisionShape3D
	for child in head_area.get_children():
		if child is CollisionShape3D:
			head_shape = child as CollisionShape3D
			break
	var head_attachment := head_area.get_parent() as BoneAttachment3D
	var camera := attacker.get_node("Camera3D") as Camera3D
	var debug_query := PhysicsRayQueryParameters3D.create(
		camera.global_position, camera.global_position - camera.global_basis.z * 100.0,
		1 | 4, [attacker.get_rid()]
	)
	debug_query.collide_with_areas = true
	var direct_hit := attacker.get_world_3d().direct_space_state.intersect_ray(debug_query)
	var direct_hit_data := {}
	if not direct_hit.is_empty():
		var direct_collider: Object = direct_hit.collider
		direct_hit_data = {
			"name": direct_collider.name if direct_collider is Node else str(direct_collider),
			"type": direct_collider.get_class(),
			"group": direct_collider.get_meta("hitbox_group", -1) if direct_collider is Area3D else -1,
			"position": [direct_hit.position.x, direct_hit.position.y, direct_hit.position.z],
		}
	print("CS16_HEAD_HITBOX_DEBUG ", JSON.stringify({
		"target_root": [target.global_position.x, target.global_position.y, target.global_position.z],
		"head_shape": [head_shape.global_position.x, head_shape.global_position.y, head_shape.global_position.z] if head_shape != null else [],
		"head_area": [head_area.global_position.x, head_area.global_position.y, head_area.global_position.z],
		"attachment": [head_attachment.global_position.x, head_attachment.global_position.y, head_attachment.global_position.z],
		"bone_pose": [target_view.skeleton.get_bone_global_pose(head_attachment.bone_idx).origin.x, target_view.skeleton.get_bone_global_pose(head_attachment.bone_idx).origin.y, target_view.skeleton.get_bone_global_pose(head_attachment.bone_idx).origin.z],
		"bone_rest": [target_view.skeleton.get_bone_global_rest(head_attachment.bone_idx).origin.x, target_view.skeleton.get_bone_global_rest(head_attachment.bone_idx).origin.y, target_view.skeleton.get_bone_global_rest(head_attachment.bone_idx).origin.z],
		"camera": [camera.global_position.x, camera.global_position.y, camera.global_position.z],
		"direct_hit": direct_hit_data,
	}))
	if not controller.try_fire():
		_fail("USP refused its first valid shot.")
		return
	if controller.get_magazine() != 11:
		_fail("USP shot did not consume exactly one round.")
		return
	if controller.get_recoil_pitch() <= 0.0 or absf(float(attacker.get("pitch"))) > 0.001:
		_fail("Weapon recoil must affect camera separately from permanent mouse aim.")
		return
	if damageable.last_hitgroup != CS16Damageable.HITGROUP_HEAD:
		print("CS16_HITGROUP_AFTER_SHOT ", damageable.last_hitgroup, " damage=", damageable.last_health_damage)
		_fail("USP hitscan did not register the original head hitgroup.")
		return
	if damageable.last_armor_damage != 0.0 or damageable.last_health_damage <= 100.0:
		_fail("Unhelmeted headshot must bypass kevlar and apply the 4x head multiplier.")
		return
	controller.call("_process", 1.0)
	if controller.get_recoil_pitch() > 0.001:
		_fail("Weapon recoil did not recover toward the original aim.")
		return

	var stomach_area := _find_hitbox_area(target_view, CS16Damageable.HITGROUP_STOMACH)
	if stomach_area == null or not _aim_at_area(attacker, stomach_area):
		_fail("Could not aim at the original animated stomach hitbox.")
		return
	controller.set("next_fire_time", 0.0)
	controller.accuracy = float(controller.get_weapon_stats("usp").accuracy_start)
	if not controller.try_fire():
		_fail("USP refused a valid stomach shot.")
		return
	if damageable.last_hitgroup != CS16Damageable.HITGROUP_STOMACH or damageable.last_armor_damage <= 0.0:
		_fail("Stomach hit did not apply the original hitgroup and kevlar rules.")
		return

	var armor_before_leg := damageable.armor
	var leg_area := _find_hitbox_area(target_view, CS16Damageable.HITGROUP_LEFT_LEG)
	if leg_area == null or not _aim_at_area(attacker, leg_area, Vector3.DOWN * 0.12):
		_fail("Could not aim at the original animated leg hitbox.")
		return
	var leg_shape: CollisionShape3D
	for child in leg_area.get_children():
		if child is CollisionShape3D:
			leg_shape = child as CollisionShape3D
			break
	var leg_camera := attacker.get_node("Camera3D") as Camera3D
	var leg_query := PhysicsRayQueryParameters3D.create(
		leg_camera.global_position, leg_camera.global_position - leg_camera.global_basis.z * 100.0,
		1 | 4, [attacker.get_rid()]
	)
	leg_query.collide_with_areas = true
	var leg_direct_hit := attacker.get_world_3d().direct_space_state.intersect_ray(leg_query)
	var leg_direct_data := {}
	if not leg_direct_hit.is_empty():
		var leg_collider: Object = leg_direct_hit.collider
		leg_direct_data = {
			"name": leg_collider.name if leg_collider is Node else str(leg_collider),
			"group": leg_collider.get_meta("hitbox_group", -1) if leg_collider is Area3D else -1,
			"position": [leg_direct_hit.position.x, leg_direct_hit.position.y, leg_direct_hit.position.z],
		}
	print("CS16_LEG_HITBOX_DEBUG ", JSON.stringify({
		"leg_center": [leg_shape.global_position.x, leg_shape.global_position.y, leg_shape.global_position.z] if leg_shape != null else [],
		"direct_hit": leg_direct_data,
		"armor_before": damageable.armor,
	}))
	var live_leg_group := int(controller.call("_get_hitgroup", leg_direct_hit.collider))
	if live_leg_group != CS16Damageable.HITGROUP_LEFT_LEG:
		_fail("Live raycast did not preserve the original left-leg hitgroup metadata.")
		return
	var leg_health_damage := float(damageable.call("apply_damage", 34.0, leg_direct_hit.position,
			Vector3.FORWARD, attacker, live_leg_group))
	if damageable.last_hitgroup != CS16Damageable.HITGROUP_LEFT_LEG or not is_equal_approx(damageable.armor, armor_before_leg) or not _near(leg_health_damage, 25.0):
		_fail("Leg hit must use the 0.75 multiplier and bypass kevlar.")
		return

	if controller.get_magazine() + controller.get_reserve() != 34:
		_fail("USP ammunition accounting changed unexpectedly.")
		return
	controller.set("next_fire_time", 0.0)
	if not controller.try_reload():
		_fail("USP reload did not start with reserve ammunition.")
		return
	controller.set("reload_finishes_at", 0.0)
	controller.call("_process", 0.0)
	if controller.get_magazine() != 12 or controller.get_reserve() != 22:
		_fail("USP reload did not transfer rounds from reserve.")
		return

	if not controller.switch_weapon("glock18"):
		_fail("Could not switch to Glock-18.")
		return
	if controller.get_magazine() != 20 or controller.get_reserve() != 40:
		_fail("Glock-18 starting ammunition must be 20/40.")
		return
	# Single-shot mode must play one of the original Glock slide-recoil clips.
	controller.set("action_lock_until", 0.0)
	controller.set("next_fire_time", 0.0)
	if controller.burst_mode or not controller.try_fire():
		_fail("Glock-18 single-shot mode refused a valid trigger.")
		return
	if viewmodel.get_current_animation_name() not in ["shoot", "shoot2", "shoot3"]:
		_fail("Glock-18 single-shot fire did not play an original shoot animation.")
		return
	controller.set("action_lock_until", 0.0)
	controller.set("next_fire_time", 0.0)
	if not controller.try_secondary() or not controller.burst_mode:
		_fail("Glock-18 secondary fire did not enable three-round burst mode.")
		return
	controller.set("action_lock_until", 0.0)
	controller.set("next_fire_time", 0.0)
	if not controller.try_fire():
		_fail("Glock-18 refused a valid burst trigger.")
		return
	var glock_burst_animation := viewmodel.get_current_animation_name()
	if glock_burst_animation not in ["shoot", "shoot2", "shoot3"]:
		_fail("Glock-18 burst trigger did not start an original firing animation.")
		return
	controller.set("burst_next_shot_at", 0.0)
	controller.call("_process", 0.0)
	controller.set("burst_next_shot_at", 0.0)
	controller.call("_process", 0.0)
	if controller.get_magazine() != 16:
		_fail("Glock-18 single shot plus three-round burst did not consume exactly four rounds.")
		return
	if viewmodel.get_current_animation_name() != glock_burst_animation:
		_fail("Glock-18 burst follow-up rounds interrupted the original firing sequence.")
		return

	# GoldSrc knife primary attacks alternate the two mid-swing sequences;
	# the short slash1/slash2 clips are not the normal CKnife::Swing animations.
	if not controller.switch_weapon("knife"):
		_fail("Could not switch to the knife for its animation/timing audit.")
		return
	controller.set("action_lock_until", 0.0)
	controller.set("next_fire_time", 0.0)
	if not controller.try_fire() or viewmodel.get_current_animation_name() not in ["midslash1", "midslash2"]:
		_fail("Knife primary attack did not play one of the original GoldSrc mid-swing sequences.")
		return
	var knife_now := float(controller.call("_now"))
	if float(controller.get("next_fire_time")) - knife_now < 0.30 or float(controller.get("next_fire_time")) - knife_now > 0.40:
		_fail("Knife missed-swing cooldown does not match the original 0.35-second GoldSrc timing.")
		return
	controller.set("action_lock_until", 0.0)
	controller.set("next_fire_time", 0.0)
	if not controller.try_secondary() or viewmodel.get_current_animation_name() != "stab_miss":
		_fail("Knife secondary attack did not play the original stab_miss sequence.")
		return
	knife_now = float(controller.call("_now"))
	if float(controller.get("next_fire_time")) - knife_now < 0.90 or float(controller.get("next_fire_time")) - knife_now > 1.05:
		_fail("Knife missed-stab cooldown does not match the original 1.0-second GoldSrc timing.")
		return

	if not controller.switch_weapon("usp"):
		_fail("Could not switch back to USP.")
		return
	controller.set("action_lock_until", 0.0)
	controller.set("next_fire_time", 0.0)
	if not controller.try_secondary() or not controller.silenced or viewmodel.get_current_animation_name() != "add_silencer":
		_fail("USP secondary fire did not toggle gameplay state and start the original silencer animation.")
		return

	# A new round must reset the actual viewmodel, ammo, accuracy and movement speed,
	# even when the starting weapon is the same USP model used in the previous round.
	if not controller.set_starting_weapon("usp"):
		_fail("Could not restore the CT starting USP for a new round.")
		return
	if controller.silenced or viewmodel.silenced or controller.get_magazine() != 12 or controller.get_reserve() != 24:
		_fail("New-round USP reset did not restore its unsilenced 12/24 starting state.")
		return
	if viewmodel.get_current_animation_name() != "idle_unsil":
		_fail("New-round USP reset did not restore the original unsilenced idle animation.")
		return
	if not is_equal_approx(controller.accuracy, float(controller.get_weapon_stats("usp").accuracy_start)):
		_fail("New-round USP reset did not restore the weapon's configured starting accuracy.")
		return
	if not controller.set_starting_weapon("ak47"):
		_fail("Could not set a slower rifle before testing the T starting movement speed.")
		return
	if not is_equal_approx(float(attacker.get("game_speed_scale")), float(controller.get_weapon_stats("ak47").max_speed) / 320.0):
		_fail("Starting AK-47 did not apply its original movement speed.")
		return
	if not controller.set_starting_weapon("glock18"):
		_fail("Could not restore the T starting Glock-18 for the movement-speed reset test.")
		return
	if not is_equal_approx(float(attacker.get("game_speed_scale")), float(controller.get_weapon_stats("glock18").max_speed) / 320.0):
		_fail("New-round Glock-18 reset did not restore its original movement speed.")
		return
	if not controller.set_starting_weapon("usp"):
		_fail("Could not restore USP after the new-round movement-speed test.")
		return

	# ReGameDLL gives USP and Glock iPenetration=1: their first BSP wall stops the shot.
	var wall_head_area := _find_hitbox_area(target_view, CS16Damageable.HITGROUP_HEAD)
	if wall_head_area == null or not _aim_at_area(attacker, wall_head_area):
		_fail("Could not aim at target for the pistol wall-block test.")
		return
	var wall_camera := attacker.get_node("Camera3D") as Camera3D
	var wall_direction := -wall_camera.global_basis.z
	var test_wall := StaticBody3D.new()
	test_wall.name = "PistolWallBlockTest"
	test_wall.collision_layer = 1
	test_wall.collision_mask = 0
	test_wall.position = wall_camera.global_position + wall_direction * 1.5
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(5.0, 5.0, 0.2)
	wall_shape.shape = wall_box
	test_wall.add_child(wall_shape)
	get_root().add_child(test_wall)
	await physics_frame
	var own_exclusions: Array[RID] = [attacker.get_rid()]
	for own_hitbox in attacker_view.hitbox_areas:
		own_exclusions.append(own_hitbox.get_rid())
	var wall_query := PhysicsRayQueryParameters3D.create(
		wall_camera.global_position, wall_camera.global_position + wall_direction * 100.0,
		1 | 4, own_exclusions
	)
	wall_query.collide_with_areas = true
	var wall_result := attacker.get_world_3d().direct_space_state.intersect_ray(wall_query)
	if wall_result.is_empty() or wall_result.collider != test_wall:
		_fail("Pistol wall-block test ray did not hit the BSP-equivalent wall first.")
		return
	var health_before_wall := damageable.health
	controller.set("action_lock_until", 0.0)
	controller.set("next_fire_time", 0.0)
	if not controller.try_fire():
		_fail("USP refused the wall-block test shot.")
		return
	if not is_equal_approx(damageable.health, health_before_wall):
		_fail("USP incorrectly penetrated a wall despite ReGameDLL iPenetration=1.")
		return
	test_wall.queue_free()
	await physics_frame

	print("CS16 pistol gameplay audit passed: animated head/stomach/leg hitgroups, armor, hitscan, wall blocking, ammo, reload, weapon switching, Glock burst and USP silencer.")
	attacker.queue_free()
	target.queue_free()
	await process_frame
	quit(0)


func _find_hitbox_area(visual: CS16PlayerVisual, hitgroup: int) -> Area3D:
	for attachment in visual.skeleton.get_children():
		if not (attachment is BoneAttachment3D):
			continue
		for child in attachment.get_children():
			if child is Area3D and int(child.get_meta("hitbox_group", -1)) == hitgroup:
				return child as Area3D
	return null


func _aim_at_area(attacker: CharacterBody3D, area: Area3D, aim_offset: Vector3 = Vector3.ZERO) -> bool:
	var collision: CollisionShape3D
	for child in area.get_children():
		if child is CollisionShape3D:
			collision = child as CollisionShape3D
			break
	if collision == null:
		return false
	var camera := attacker.get_node("Camera3D") as Camera3D
	camera.look_at(collision.global_position + aim_offset, Vector3.UP)
	return true


func _near(actual: float, expected: float) -> bool:
	return absf(actual - expected) <= 0.001


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
