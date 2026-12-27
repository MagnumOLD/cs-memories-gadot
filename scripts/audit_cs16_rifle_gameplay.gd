extends SceneTree
## Live AK-47/M4A1 audit using the real animated CS16 player hitboxes.

const PLAYER_SCENE := preload("res://scenes/player.tscn")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var attacker := PLAYER_SCENE.instantiate() as CharacterBody3D
	var target := PLAYER_SCENE.instantiate() as CharacterBody3D
	if attacker == null or target == null:
		_fail("Could not instantiate rifle audit player scenes.")
		return
	attacker.position = Vector3.ZERO
	target.position = Vector3(0.0, 0.0, -2.5)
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

	var controller := attacker.get_node("WeaponController") as CS16WeaponController
	var viewmodel := attacker.get_node("Camera3D/ViewModel") as CS16ViewModel
	var target_view := target.get_node("CharacterVisual") as CS16PlayerVisual
	var damageable := target.get_node("CS16Damageable") as CS16Damageable
	if controller == null or viewmodel == null or target_view == null or damageable == null:
		_fail("Rifle audit is missing a player weapon, viewmodel, visual or damageable component.")
		return
	if int(target_view.call("set_hitboxes_enabled", true)) != 21:
		_fail("Target player does not expose all 21 original animated hitboxes.")
		return
	target_view.call("update_animation", 1.0 / 60.0)
	target_view.skeleton.force_update_all_bone_transforms()
	await physics_frame
	target_view.skeleton.force_update_all_bone_transforms()

	damageable.max_health = 1000.0
	damageable.health = 1000.0
	damageable.armor = 0.0
	damageable.has_helmet = false
	var head := _find_hitbox_area(target_view, CS16Damageable.HITGROUP_HEAD)
	var penetration_target := _find_hitbox_area(target_view, CS16Damageable.HITGROUP_CHEST)
	if head == null or penetration_target == null:
		_fail("Original animated head or chest hitbox is missing.")
		return

	var ak := controller.get_weapon_stats("ak47")
	if int(ak.magazine_size) != 30 or int(ak.max_reserve) != 90 or not _near(float(ak.damage), 36.0):
		_fail("AK-47 magazine, reserve or original base damage is incorrect.")
		return
	if not _near(float(ak.fire_interval), 0.0955) or int(ak.penetration_count) != 2 or String(ak.bullet_type) != "762mm":
		_fail("AK-47 firing cadence or original 7.62mm penetration parameters are incorrect.")
		return
	if not controller.switch_weapon("ak47"):
		_fail("Could not equip original AK-47 viewmodel.")
		return
	_reset_rifle(controller, "ak47")
	_aim_at_area(attacker, head)
	if not controller.try_fire():
		_fail("AK-47 refused a valid headshot.")
		return
	if damageable.last_hitgroup != CS16Damageable.HITGROUP_HEAD or damageable.last_health_damage < 130.0:
		_fail("AK-47 did not register the original head hitgroup and 4x damage.")
		return
	if controller.get_magazine() != 29 or not _near(controller.accuracy, 0.355):
		_fail("AK-47 ammo decrement or first-shot accuracy curve is incorrect.")
		return
	if controller.get_recoil_pitch() <= 0.0 or not _near(float(attacker.game_speed_scale), 221.0 / 320.0):
		_fail("AK-47 KickBack or max movement speed does not match CS16.")
		return

	# A 4-unit concrete wall is thinner than the AK's material-adjusted 9-unit penetration step.
	damageable.health = 1000.0
	var thin_concrete := _make_wall(-1.5, 0.1)
	await physics_frame
	_reset_rifle(controller, "ak47")
	_aim_at_area(attacker, head)
	if not controller.try_fire():
		_fail("AK-47 refused the thin-wall penetration shot.")
		return
	if damageable.health >= 1000.0 or damageable.last_hitgroup != CS16Damageable.HITGROUP_HEAD:
		_fail("AK-47 failed to penetrate a thin concrete BSP wall.")
		return
	thin_concrete.queue_free()
	await physics_frame

	# A 20-unit concrete wall exceeds the original 9-unit penetration power.
	damageable.health = 1000.0
	var thick_concrete := _make_wall(-1.5, 0.5)
	await physics_frame
	_reset_rifle(controller, "ak47")
	_aim_at_area(attacker, head)
	if not controller.try_fire():
		_fail("AK-47 refused the thick-wall test shot.")
		return
	if not _near(damageable.health, 1000.0):
		_fail("AK-47 incorrectly penetrated concrete thicker than its original penetration power.")
		return
	thick_concrete.queue_free()
	await physics_frame

	# Wood keeps the full 39-unit AK penetration power and uses the original 0.6 damage modifier.
	damageable.health = 1000.0
	var wood_wall := _make_wall(-1.5, 0.5, "W")
	await physics_frame
	_reset_rifle(controller, "ak47")
	_aim_at_area(attacker, head)
	if not controller.try_fire():
		_fail("AK-47 refused the wood-wall test shot.")
		return
	if damageable.health >= 1000.0 or damageable.last_hitgroup != CS16Damageable.HITGROUP_HEAD:
		_fail("AK-47 failed to penetrate original wood material.")
		return
	wood_wall.queue_free()
	await physics_frame

	# Metal reduces AK penetration power to 5 units; a 8-unit panel must stop it.
	damageable.health = 1000.0
	var metal_wall := _make_wall(-1.5, 0.2, "M")
	await physics_frame
	_reset_rifle(controller, "ak47")
	_aim_at_area(attacker, head)
	if not controller.try_fire():
		_fail("AK-47 refused the metal-wall test shot.")
		return
	if not _near(damageable.health, 1000.0):
		_fail("AK-47 incorrectly penetrated a metal panel thicker than its original penetration power.")
		return
	metal_wall.queue_free()
	await physics_frame

	# Two thin walls consume both AK penetration traces; the player behind them is not hit.
	damageable.health = 1000.0
	var first_wall := _make_wall(-1.0, 0.1)
	var second_wall := _make_wall(-1.8, 0.1)
	await physics_frame
	_reset_rifle(controller, "ak47")
	_aim_at_area(attacker, head)
	if not controller.try_fire():
		_fail("AK-47 refused the multiple-wall test shot.")
		return
	if not _near(damageable.health, 1000.0):
		_fail("AK-47 penetrated more BSP surfaces than ReGameDLL permits.")
		return
	first_wall.queue_free()
	second_wall.queue_free()
	await physics_frame

	var m4 := controller.get_weapon_stats("m4a1")
	if int(m4.magazine_size) != 30 or int(m4.max_reserve) != 90 or not _near(float(m4.damage), 32.0):
		_fail("M4A1 magazine, reserve or unsilenced damage is incorrect.")
		return
	if not _near(float(m4.silenced_damage), 33.0) or not _near(float(m4.fire_interval), 0.0875):
		_fail("M4A1 silenced damage or original fire interval is incorrect.")
		return
	if int(m4.penetration_count) != 2 or String(m4.bullet_type) != "556mm":
		_fail("M4A1 original 5.56mm penetration parameters are incorrect.")
		return
	if not controller.switch_weapon("m4a1"):
		_fail("Could not equip original M4A1 viewmodel.")
		return
	_reset_rifle(controller, "m4a1")
	_aim_at_area(attacker, head)
	if not controller.try_fire():
		_fail("M4A1 refused an unsilenced headshot.")
		return
	if damageable.last_hitgroup != CS16Damageable.HITGROUP_HEAD or damageable.last_health_damage < 115.0:
		_fail("M4A1 unsilenced shot did not register its original headshot damage.")
		return
	if not _near(float(attacker.game_speed_scale), 230.0 / 320.0):
		_fail("M4A1 max movement speed does not match CS16.")
		return

	controller.set("action_lock_until", 0.0)
	controller.set("next_fire_time", 0.0)
	if not controller.try_secondary() or not controller.silenced:
		_fail("M4A1 secondary attack did not attach the original silencer.")
		return
	await viewmodel.animation_player.animation_finished
	if not viewmodel.silenced:
		_fail("M4A1 silencer animation did not finish in the silenced state.")
		return
	damageable.health = 1000.0
	_reset_rifle(controller, "m4a1")
	_aim_at_area(attacker, head)
	if not controller.try_fire():
		_fail("M4A1 refused a silenced headshot.")
		return
	if damageable.last_hitgroup != CS16Damageable.HITGROUP_HEAD or damageable.last_health_damage <= 0.0:
		_fail("M4A1 silenced shot failed to register the original head hitgroup.")
		return

	var famas_stats: Dictionary = controller.get_weapon_stats("famas")
	if not bool(famas_stats.get("automatic", false)) or not bool(famas_stats.get("burst_capable", false)):
		_fail("FAMAS must support automatic primary fire and selectable three-round burst.")
		return

	# Exercise real raycasts through thin and thick concrete for every remaining rifle caliber.
	var penetration_cases: Array[Dictionary] = [
		{"weapon": "galil", "bullet_type": "556mm", "power": 35, "count": 2},
		{"weapon": "famas", "bullet_type": "556mm", "power": 35, "count": 2},
		{"weapon": "aug", "bullet_type": "556mm", "power": 35, "count": 2},
		{"weapon": "sg552", "bullet_type": "556mm", "power": 35, "count": 2},
		{"weapon": "awp", "bullet_type": "338magnum", "power": 45, "count": 3},
		{"weapon": "scout", "bullet_type": "762mm", "power": 39, "count": 3},
		{"weapon": "g3sg1", "bullet_type": "762mm", "power": 39, "count": 3},
		{"weapon": "sg550", "bullet_type": "556mm", "power": 35, "count": 2},
	]
	for penetration_case in penetration_cases:
		if not await _audit_penetration_for_weapon(
			attacker, controller, penetration_target, damageable,
			String(penetration_case.weapon), String(penetration_case.bullet_type),
			int(penetration_case.power), int(penetration_case.count)
		):
			return

	# Verify the original ReGameDLL material penetration and damage modifiers.
	var solver := CS16BulletPenetration.new()
	if not _near(float(solver.BULLET_TYPES["9mm"].distance), 800.0):
		_fail("9mm penetration distance must be 800 GoldSrc units, not an extended custom range.")
		return
	if not _near(float(solver.BULLET_TYPES["45acp"].distance), 500.0):
		_fail("45 ACP penetration distance does not match ReGameDLL.")
		return
	if not _near(float(solver.BULLET_TYPES["762mm"].distance), 5000.0) or not _near(float(solver.BULLET_TYPES["556mm"].distance), 4000.0) or not _near(float(solver.BULLET_TYPES["338magnum"].distance), 8000.0):
		_fail("Rifle/sniper penetration distances do not match ReGameDLL.")
		return
	if int(solver.call("_material_penetration_power", "C", 39)) != 9:
		_fail("Concrete penetration power does not match ReGameDLL integer truncation.")
		return
	if int(solver.call("_material_penetration_power", "M", 39)) != 5:
		_fail("Metal penetration power does not match ReGameDLL.")
		return
	if int(solver.call("_material_penetration_power", "G", 39)) != 19:
		_fail("Grate penetration power does not match ReGameDLL.")
		return
	if int(solver.call("_material_penetration_power", "T", 39)) != 25:
		_fail("Tile penetration power does not match ReGameDLL.")
		return
	if int(solver.call("_material_penetration_power", "P", 39)) != 15:
		_fail("Computer material penetration power does not match ReGameDLL.")
		return
	if not _near(float(solver.call("_material_damage_modifier", "W", 0.5)), 0.6):
		_fail("Wood damage modifier does not match ReGameDLL.")
		return
	if not _near(float(solver.call("_material_damage_modifier", "V", 0.5)), 0.45):
		_fail("Vent damage modifier does not match ReGameDLL.")
		return

	# Hold primary fire across several process frames: AK-47 must consume more than one round.
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	if controller.current_weapon != "ak47" and not controller.switch_weapon("ak47"):
		_fail("Could not re-equip AK-47 before held-fire audit.")
		return
	_reset_rifle(controller, "ak47")
	damageable.health = 1000.0
	_aim_at_area(attacker, head)
	var previous_mouse_mode := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	controller.set_primary_attack_held(true)
	if not controller.try_fire():
		controller.set_primary_attack_held(false)
		_fail("AK-47 refused the initial held-fire shot.")
		return
	await create_timer(0.5).timeout
	controller.set_primary_attack_held(false)
	Input.mouse_mode = previous_mouse_mode
	var held_fire_shots := 30 - int(controller.magazine["ak47"])
	if held_fire_shots < 3:
		_fail("AK-47 did not continue firing while primary attack remained held.")
		return
	print("CS16 rifle gameplay audit passed: automatic AK-47 held fire, original AK-47/M4A1 viewmodels, recoil, spread, movement speeds, ammo, silencer, hitgroups and material penetration.")
	attacker.queue_free()
	target.queue_free()
	await process_frame
	quit(0)





func _audit_penetration_for_weapon(
		attacker: CharacterBody3D, controller: CS16WeaponController, head: Area3D,
		damageable: CS16Damageable, weapon: String, bullet_type: String,
		bullet_power: int, penetration_count: int) -> bool:
	var stats := controller.get_weapon_stats(weapon)
	controller.set("action_lock_until", 0.0)
	controller.set("next_fire_time", 0.0)
	if not controller.switch_weapon(weapon):
		_fail("Could not equip " + weapon + " for its penetration audit.")
		return false
	_reset_rifle(controller, weapon)
	if String(stats.get("bullet_type", "")) != bullet_type or int(stats.get("penetration_power", 0)) != bullet_power:
		_fail(weapon + " bullet caliber or penetration power differs from ReGameDLL.")
		return false
	if int(stats.get("penetration_count", 0)) != penetration_count:
		_fail(weapon + " penetration count differs from ReGameDLL.")
		return false

	damageable.health = 1000.0
	var thin_concrete := _make_wall(-1.5, 0.1)
	await physics_frame
	_reset_rifle(controller, weapon)
	_aim_at_area(attacker, head)
	if not controller.try_fire():
		_fail(weapon + " refused its thin-concrete penetration shot.")
		return false
	if damageable.health >= 1000.0:
		_fail(weapon + " failed to penetrate a thin concrete wall.")
		return false
	thin_concrete.queue_free()
	await physics_frame

	damageable.health = 1000.0
	var thick_concrete := _make_wall(-1.5, 0.8)
	await physics_frame
	_reset_rifle(controller, weapon)
	_aim_at_area(attacker, head)
	if not controller.try_fire():
		_fail(weapon + " refused its thick-concrete penetration shot.")
		return false
	if not _near(damageable.health, 1000.0):
		_fail(weapon + " penetrated concrete thicker than its available penetration steps.")
		return false
	thick_concrete.queue_free()
	await physics_frame

	# Exercise the ReGameDLL material penetration matrix for every remaining rifle.
	var solver := CS16BulletPenetration.new()
	for material_type in ["W", "M", "G", "V", "T", "P"]:
		var material_power := int(solver.call("_material_penetration_power", material_type, bullet_power))
		var thin_units := maxi(2, material_power - 8)
		damageable.health = 1000.0
		var thin_material_wall := _make_wall(-1.5, float(thin_units) * CS16BulletPenetration.UNIT_SCALE, material_type)
		await physics_frame
		_reset_rifle(controller, weapon)
		_aim_at_area(attacker, head)
		if not controller.try_fire() or damageable.health >= 1000.0:
			_fail(weapon + " failed to penetrate thin material " + material_type + ".")
			return false
		thin_material_wall.queue_free()
		await physics_frame

		# A BSP surface can consume more than one trace when the fixed step
		# leaves the next trace origin inside the same wall. The available depth
		# is the sum of the first penetration_count - 1 material-adjusted steps.
		var remaining_power := bullet_power
		var cumulative_penetration_depth := 0
		for _step in range(maxi(0, penetration_count - 1)):
			remaining_power = int(solver.call("_material_penetration_power", material_type, remaining_power))
			cumulative_penetration_depth += remaining_power
		var thick_units := cumulative_penetration_depth + 8
		damageable.health = 1000.0
		var thick_material_wall := _make_wall(-1.5, float(thick_units) * CS16BulletPenetration.UNIT_SCALE, material_type)
		await physics_frame
		_reset_rifle(controller, weapon)
		_aim_at_area(attacker, head)
		if not controller.try_fire() or not _near(damageable.health, 1000.0):
			_fail(weapon + " penetrated material " + material_type + " beyond its cumulative ReGameDLL penetration steps.")
			return false
		thick_material_wall.queue_free()
		await physics_frame
	return true


func _reset_rifle(controller: CS16WeaponController, weapon: String) -> void:
	controller.magazine[weapon] = 30
	controller.reserve[weapon] = 90
	controller.accuracy = float(controller.get_weapon_stats(weapon).accuracy_start)
	controller.last_fire_time = -1.0
	controller._last_fire_times[weapon] = -1.0
	controller.set("next_fire_time", 0.0)
	controller.set("action_lock_until", 0.0)
	controller.set("_m_b_delay_fire", false)
	controller.set("_shots_decrease_at", 0.0)
	controller.set("_scope_enabled", weapon in ["awp", "scout", "g3sg1", "sg550"])
	controller.burst_shots_remaining = 0
	controller.set("_recoil_pitch", 0.0)
	controller.set("_recoil_yaw_degrees", 0.0)
	controller._rifle_shots_fired[weapon] = 0


func _make_wall(z_center: float, thickness: float, material_type: String = "") -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.name = "CS16BulletWallTest"
	wall.collision_layer = 1
	wall.collision_mask = 0
	if not material_type.is_empty():
		wall.set_meta("cs16_material_type", material_type)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(5.0, 5.0, thickness)
	collision.shape = shape
	wall.add_child(collision)
	get_root().add_child(wall)
	wall.global_position = Vector3(0.0, 1.3, z_center)
	return wall


func _find_hitbox_area(visual: CS16PlayerVisual, hitgroup: int) -> Area3D:
	for attachment in visual.skeleton.get_children():
		if not (attachment is BoneAttachment3D):
			continue
		for child in attachment.get_children():
			if child is Area3D and int(child.get_meta("hitbox_group", -1)) == hitgroup:
				return child as Area3D
	return null


func _aim_at_area(attacker: CharacterBody3D, area: Area3D) -> void:
	for child in area.get_children():
		if child is CollisionShape3D:
			var camera := attacker.get_node("Camera3D") as Camera3D
			camera.look_at((child as CollisionShape3D).global_position, Vector3.UP)
			return


func _near(actual: float, expected: float, tolerance: float = 0.01) -> bool:
	return absf(actual - expected) <= tolerance


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
