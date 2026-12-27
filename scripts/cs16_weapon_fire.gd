extends RefCounted
class_name CS16WeaponFire
## Owns weapon attack timing, knife traces, bullet penetration and hit registration.
## CS16WeaponController remains the shared weapon state owner.

var weapon_controller: CS16WeaponController


func configure(controller: CS16WeaponController) -> void:
	weapon_controller = controller


func try_fire() -> bool:
	var now := weapon_controller._now()
	if weapon_controller.current_weapon in ["m3", "xm1014"] and weapon_controller.reload_finishes_at >= 0.0:
		if int(weapon_controller.magazine[weapon_controller.current_weapon]) <= 0:
			return false
		weapon_controller.reload_finishes_at = -1.0
		weapon_controller.action_lock_until = 0.0
		weapon_controller._shotgun_reload_stage = ""
	if not weapon_controller._ready_for_action(now):
		return false
	if now < weapon_controller.next_fire_time:
		return false
	weapon_controller._audio_controller.cancel_reload_audio_events()
	if weapon_controller.current_weapon == "knife":
		return try_knife_attack(false)
	if int(weapon_controller.magazine[weapon_controller.current_weapon]) <= 0:
		# GoldSrc empty clicks play the dry-fire sound without replaying a shot animation.
		weapon_controller._audio_controller.play_sound("dryfire_pistol.wav" if weapon_controller.current_weapon in weapon_controller.PISTOL_WEAPONS else "dryfire_rifle.wav")
		weapon_controller.next_fire_time = now + float(weapon_controller.WEAPONS[weapon_controller.current_weapon].empty_interval)
		return true

	fire_one(now, false)
	if (weapon_controller.current_weapon == "glock18" or bool(weapon_controller.WEAPONS[weapon_controller.current_weapon].get("burst_capable", false))) and weapon_controller.burst_mode:
		weapon_controller._burst_spread = weapon_controller._last_shot_spread
		weapon_controller.burst_shots_remaining = mini(2, int(weapon_controller.magazine[weapon_controller.current_weapon]))
		var burst_initial_delay := float(weapon_controller.WEAPONS[weapon_controller.current_weapon].get(
			"burst_initial_shot_delay",
			weapon_controller.WEAPONS[weapon_controller.current_weapon].get("burst_shot_interval", 0.1)
		))
		weapon_controller.burst_next_shot_at = now + burst_initial_delay
		weapon_controller.next_fire_time = now + float(weapon_controller.WEAPONS[weapon_controller.current_weapon].get("burst_cycle_time", 0.5))
	else:
		var fire_interval := float(weapon_controller.WEAPONS[weapon_controller.current_weapon].fire_interval)
		if weapon_controller._scope_enabled:
			fire_interval = float(weapon_controller.WEAPONS[weapon_controller.current_weapon].get("scoped_fire_interval", fire_interval))
		weapon_controller.next_fire_time = now + fire_interval
	return true


func try_knife_attack(stab: bool) -> bool:
	var now := weapon_controller._now()
	if not weapon_controller._ready_for_action(now) or now < weapon_controller.next_fire_time:
		return false
	var direction := -weapon_controller._camera.global_basis.z
	var reach_units := float(weapon_controller.WEAPONS.knife.stab_range if stab else weapon_controller.WEAPONS.knife.range)
	var origin := weapon_controller._camera.global_position
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * reach_units * weapon_controller.UNIT_SCALE)
	query.collision_mask = weapon_controller.WORLD_AND_HITBOX_MASK
	var exclude_rids: Array[RID] = [weapon_controller._player.get_rid()]
	var shooter_visual := weapon_controller._player.get_node_or_null("CharacterVisual") as CS16PlayerVisual
	if shooter_visual != null:
		for own_hitbox in shooter_visual.hitbox_areas:
			if is_instance_valid(own_hitbox):
				exclude_rids.append(own_hitbox.get_rid())
	query.exclude = exclude_rids
	var hit := weapon_controller._player.get_world_3d().direct_space_state.intersect_ray(query)
	var collider: Object = hit.get("collider")
	var damageable := find_damageable(collider)
	var did_hit := damageable != null
	if not weapon_controller._viewmodel.play_knife_attack(stab, did_hit):
		return false
	var hit_position: Vector3 = hit.get("position", origin + direction * reach_units * weapon_controller.UNIT_SCALE)
	var hit_normal: Vector3 = hit.get("normal", -direction)
	var health_damage := 0.0
	if did_hit:
		var base_damage := float(weapon_controller.WEAPONS.knife.stab_damage if stab else weapon_controller.WEAPONS.knife.damage)
		var hitgroup := get_hitgroup(collider)
		health_damage = float(damageable.apply_damage(base_damage, hit_position, direction, weapon_controller._player, hitgroup))
		weapon_controller.target_damaged.emit(damageable, health_damage)
		weapon_controller.hit_registered.emit(damageable, hitgroup, health_damage, hit_position)
		if weapon_controller._effects != null:
			weapon_controller._effects.play_knife_hit(weapon_controller._player.get_parent(), hit_position, hit_normal)
		if stab:
			weapon_controller._audio_controller.play_sound("knife_stab.wav")
		else:
			weapon_controller._audio_controller.play_sound("knife_hit%d.wav" % weapon_controller._rng.randi_range(1, 4))
	elif not hit.is_empty():
		weapon_controller._audio_controller.play_sound("knife_hitwall1.wav")
	else:
		weapon_controller._audio_controller.play_sound("knife_slash%d.wav" % weapon_controller._rng.randi_range(1, 2))
	# GoldSrc CKnife timing differs by attack result: a swing can repeat after
	# 0.35 s on a miss or 0.40 s on a hit; a stab uses 1.0/1.1 s respectively.
	var attack_delay := (1.1 if did_hit else 1.0) if stab else (0.4 if did_hit else 0.35)
	weapon_controller.action_lock_until = now + attack_delay
	weapon_controller.next_fire_time = now + attack_delay
	weapon_controller.shot_fired.emit("knife", did_hit, health_damage)
	return true


func fire_one(now: float, is_burst_round: bool) -> void:
	weapon_controller._ensure_ammo_state()
	var data: Dictionary = weapon_controller.WEAPONS[weapon_controller.current_weapon]
	if int(weapon_controller.magazine[weapon_controller.current_weapon]) <= 0:
		return
	var is_rifle := weapon_controller._rifle_shots_fired.has(weapon_controller.current_weapon)
	var weapon_last_fire_time := float(weapon_controller._last_fire_times.get(weapon_controller.current_weapon, -1.0))
	var accuracy_after_spread := -1.0
	if not is_burst_round:
		if not is_rifle and weapon_last_fire_time >= 0.0:
			var recovered_accuracy := weapon_controller.accuracy - (float(data.accuracy_recovery_interval) - (now - weapon_last_fire_time)) * float(data.accuracy_recovery_rate)
			if weapon_controller.current_weapon in weapon_controller.PISTOL_WEAPONS:
				# GoldSrc calculates pistol spread before each pistol updates accuracy.
				accuracy_after_spread = clampf(recovered_accuracy, float(data.accuracy_min), float(data.accuracy_start))
			else:
				weapon_controller.accuracy = recovered_accuracy
		elif weapon_controller.current_weapon == "g3sg1":
			# PrimaryAttack supplies spread from the old accuracy; G3SG1Fire updates m_flAccuracy afterward.
			accuracy_after_spread = clampf(minf((now - weapon_last_fire_time) * 0.3 + 0.55, 0.98) if weapon_last_fire_time >= 0.0 else 0.98, float(data.accuracy_min), float(data.accuracy_max))
		elif weapon_controller.current_weapon == "sg550" and weapon_last_fire_time >= 0.0:
			# SG550 receives a spread already scaled by the previous accuracy; it updates accuracy afterward.
			accuracy_after_spread = clampf(minf((now - weapon_last_fire_time) * 0.35 + 0.65, 0.98), float(data.accuracy_min), float(data.accuracy_max))
		if accuracy_after_spread < 0.0:
			if is_rifle:
				weapon_controller.accuracy = clampf(weapon_controller.accuracy, float(data.accuracy_min), float(data.accuracy_max))
			else:
				weapon_controller.accuracy = clampf(weapon_controller.accuracy, float(data.accuracy_min), float(data.accuracy_start))
		weapon_controller._last_fire_times[weapon_controller.current_weapon] = now
		weapon_controller.last_fire_time = now

	var spread := weapon_controller._calculate_spread()
	if is_burst_round:
		if weapon_controller.current_weapon == "glock18":
			# GoldSrc FireRemaining uses a fixed 0.05 spread for Glock burst follow-up shots.
			spread = 0.05
		elif weapon_controller.current_weapon == "famas":
			# GoldSrc stores the first FAMAS burst spread and reuses it for both remaining rounds.
			spread = weapon_controller._burst_spread
	weapon_controller._last_shot_spread = spread
	if accuracy_after_spread >= 0.0:
		weapon_controller.accuracy = accuracy_after_spread
	var direction := weapon_controller._spread_direction(spread)
	var exclude_rids: Array[RID] = [weapon_controller._player.get_rid()]
	var shooter_visual := weapon_controller._player.get_node_or_null("CharacterVisual") as CS16PlayerVisual
	if shooter_visual != null:
		for own_hitbox in shooter_visual.hitbox_areas:
			if is_instance_valid(own_hitbox):
				exclude_rids.append(own_hitbox.get_rid())

	var base_damage := float(data.damage)
	if weapon_controller.current_weapon == "famas" and weapon_controller.burst_mode:
		base_damage = float(data.burst_damage)
	var range_modifier := float(data.range_modifier)
	if weapon_controller.current_weapon in ["usp", "m4a1"] and weapon_controller.silenced:
		base_damage = float(data.silenced_damage)
		if weapon_controller.current_weapon == "m4a1":
			range_modifier = float(data.silenced_range_modifier)
	weapon_controller._bullet_solver.surface_query = weapon_controller.surface_query
	var trace_result := {"hit": false, "damage": 0.0, "hits": [], "impacts": []}
	var pellet_count := int(data.get("pellet_count", 1))
	for pellet_index in range(pellet_count):
		var pellet_direction := direction
		if pellet_count > 1:
			pellet_direction = weapon_controller._spread_direction(float(data.get("pellet_spread", spread)))
		var pellet_result := weapon_controller._bullet_solver.fire(
			weapon_controller._player.get_world_3d().direct_space_state,
			weapon_controller._camera.global_position,
			pellet_direction,
			float(data.range),
			int(data.get("penetration_count", 1)),
			String(data.get("bullet_type", "9mm")),
			base_damage,
			range_modifier,
			weapon_controller._player,
			exclude_rids
		)
		trace_result["hit"] = bool(trace_result["hit"]) or bool(pellet_result.get("hit", false))
		trace_result["damage"] = float(trace_result["damage"]) + float(pellet_result.get("damage", 0.0))
		for pellet_hit in pellet_result.get("hits", []):
			trace_result["hits"].append(pellet_hit)
		for pellet_impact in pellet_result.get("impacts", []):
			trace_result["impacts"].append(pellet_impact)
	if weapon_controller._effects != null:
		weapon_controller._effects.play_shot(weapon_controller._camera, weapon_controller._player, weapon_controller.current_weapon, trace_result.impacts, weapon_controller._viewmodel)
	var dealt := float(trace_result.damage)
	for registered_hit in trace_result.hits:
		var target: Node = registered_hit["target"]
		var hitgroup := int(registered_hit["hitgroup"])
		var health_damage := float(registered_hit["health_damage"])
		var hit_position: Vector3 = registered_hit["position"]
		weapon_controller.target_damaged.emit(target, health_damage)
		weapon_controller.hit_registered.emit(target, hitgroup, health_damage, hit_position)

	weapon_controller._ammo_state.consume_round(weapon_controller.current_weapon)
	if weapon_controller.current_weapon in weapon_controller.AUTO_ACCURACY_WEAPONS and not (weapon_controller.current_weapon == "famas" and is_burst_round):
		weapon_controller._m_b_delay_fire = true
		var shots := int(weapon_controller._rifle_shots_fired[weapon_controller.current_weapon]) + 1
		weapon_controller._rifle_shots_fired[weapon_controller.current_weapon] = shots
		weapon_controller.accuracy = minf(
			pow(float(shots), float(data.get("accuracy_power", 3))) / float(data.accuracy_divisor) + float(data.accuracy_base),
			float(data.accuracy_max)
		)
	# GoldSrc Glock burst clips already contain all three shot events; FAMAS
	# emits a separate firing event for each of its scheduled continuation rounds.
	if not is_burst_round or weapon_controller.current_weapon == "famas":
		weapon_controller._viewmodel.play_fire(
			false,
			weapon_controller.current_weapon == "glock18" and weapon_controller.burst_mode
		)
	weapon_controller._begin_scope_resume(now)
	weapon_controller._apply_recoil(float(data.recoil_degrees), is_burst_round)
	weapon_controller._audio_controller.play_fire(weapon_controller.current_weapon, weapon_controller.silenced, weapon_controller.burst_mode, weapon_controller._rng)
	weapon_controller._emit_ammo()
	weapon_controller.shot_fired.emit(weapon_controller.current_weapon, bool(trace_result.hit), dealt)


func find_damageable(collider: Object) -> Node:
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


func get_hitgroup(collider: Object) -> int:
	if collider is Area3D and (collider as Area3D).has_meta("hitbox_group"):
		return int((collider as Area3D).get_meta("hitbox_group"))
	return CS16Damageable.HITGROUP_GENERIC