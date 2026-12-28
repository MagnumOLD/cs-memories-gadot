extends RefCounted
class_name CS16WeaponInventoryController
## Owns weapon ownership, switching, purchases, dropping and world pickups.
## CS16WeaponController remains the shared weapon state owner.

var weapon_controller: CS16WeaponController


func configure(controller: CS16WeaponController) -> void:
	weapon_controller = controller


func switch_weapon(value: String) -> bool:
	if not weapon_controller.WEAPONS.has(value) or (not weapon_controller.owned_weapons.has(value) and value != "knife") or value == weapon_controller.current_weapon:
		return false
	weapon_controller._primary_attack_held = false
	var now := weapon_controller._now()
	if weapon_controller.reload_finishes_at >= 0.0:
		# GoldSrc lets the player leave a reload by selecting another item.
		# The unfinished magazine transfer is cancelled when the weapon is holstered.
		weapon_controller.reload_finishes_at = -1.0
		weapon_controller.action_lock_until = 0.0
		weapon_controller._shotgun_reload_stage = ""
	# Weapon selection remains responsive during the short draw/deploy lock.
	# The lock still prevents firing through weapon_controller._ready_for_action().
	weapon_controller._audio_controller.cancel_reload_audio_events()
	weapon_controller._primary_attack_held = false
	weapon_controller._m_b_delay_fire = false
	weapon_controller.burst_shots_remaining = 0
	var old_weapon := weapon_controller.current_weapon
	if old_weapon in weapon_controller.AUTO_ACCURACY_WEAPONS:
		weapon_controller._rifle_shots_fired[old_weapon] = 0
	weapon_controller._m_b_delay_fire = false
	weapon_controller._shots_decrease_at = 0.0
	weapon_controller._scope_enabled = false
	weapon_controller._scope_level = 0
	weapon_controller._scope_resume_at = -1.0
	weapon_controller._scope_resume_fov = 0.0
	weapon_controller._camera.fov = weapon_controller._default_camera_fov
	weapon_controller._update_scope_overlay()
	if old_weapon == "glock18":
		weapon_controller._viewmodel.play_holster()
	weapon_controller.current_weapon = value
	weapon_controller.burst_mode = false
	weapon_controller.accuracy = float(weapon_controller.WEAPONS[weapon_controller.current_weapon].accuracy_start)
	weapon_controller.last_fire_time = float(weapon_controller._last_fire_times.get(weapon_controller.current_weapon, -1.0))
	weapon_controller._m_b_delay_fire = false
	weapon_controller._shots_decrease_at = 0.0
	if weapon_controller._rifle_shots_fired.has(weapon_controller.current_weapon):
		weapon_controller._rifle_shots_fired[weapon_controller.current_weapon] = 0
	if not weapon_controller._viewmodel.set_weapon(weapon_controller.current_weapon):
		weapon_controller.current_weapon = old_weapon
		weapon_controller.last_fire_time = float(weapon_controller._last_fire_times.get(old_weapon, -1.0))
		weapon_controller._viewmodel.set_weapon(old_weapon)
		return false
	weapon_controller.last_weapon = old_weapon
	weapon_controller.silenced = weapon_controller._viewmodel.silenced
	weapon_controller._player.game_speed_scale = float(weapon_controller.WEAPONS[weapon_controller.current_weapon].get("max_speed", 240.0)) / 320.0
	weapon_controller._viewmodel.play_draw()
	weapon_controller._audio_controller.play_deploy(weapon_controller.current_weapon)
	weapon_controller.action_lock_until = now + 0.45
	weapon_controller.next_fire_time = weapon_controller.action_lock_until
	weapon_controller.weapon_changed.emit(weapon_controller.current_weapon)
	weapon_controller._emit_ammo()
	return true


func switch_to_slot(slot: int) -> bool:
	var candidates: Array[String] = []
	if slot == 1:
		for owned in weapon_controller.owned_weapons:
			if owned in weapon_controller.PRIMARY_WEAPONS:
				candidates.append(owned)
	elif slot == 2:
		for owned in weapon_controller.owned_weapons:
			if owned in weapon_controller.PISTOL_WEAPONS:
				candidates.append(owned)
	elif slot == 3:
		return switch_weapon("knife")
	else:
		return false
	if candidates.is_empty():
		return false
	for candidate_index in range(candidates.size() - 1, -1, -1):
		var candidate: String = candidates[candidate_index]
		if candidate != weapon_controller.current_weapon:
			return switch_weapon(candidate)
	return true


func cycle_owned_weapon(direction: int) -> bool:
	if direction == 0:
		return false
	var cycle_candidates := weapon_controller.owned_weapons.duplicate()
	if not cycle_candidates.has("knife"):
		cycle_candidates.append("knife")
	if cycle_candidates.size() < 2:
		return false
	var current_index := cycle_candidates.find(weapon_controller.current_weapon)
	if current_index < 0:
		return false
	var next_index := posmod(current_index + signi(direction), cycle_candidates.size())
	return switch_weapon(cycle_candidates[next_index])


func switch_to_last_weapon() -> bool:
	if weapon_controller.last_weapon.is_empty() or weapon_controller.last_weapon == weapon_controller.current_weapon:
		return false
	if weapon_controller.last_weapon != "knife" and not weapon_controller.owned_weapons.has(weapon_controller.last_weapon):
		return false
	return switch_weapon(weapon_controller.last_weapon)


func set_starting_weapon(weapon_name: String) -> bool:
	if not weapon_controller.WEAPONS.has(weapon_name) or weapon_controller._viewmodel == null:
		return false
	var stats: Dictionary = weapon_controller.WEAPONS[weapon_name]
	var previous_weapon := weapon_controller.current_weapon
	weapon_controller.last_weapon = ""
	weapon_controller._primary_attack_held = false
	weapon_controller._audio_controller.cancel_reload_audio_events()
	# A new round must restore the source model as well as gameplay flags. Reloading
	# the same viewmodel also clears an attached USP/M4A1 silencer left by the last round.
	if not weapon_controller._viewmodel.set_weapon(weapon_name, true):
		return false
	weapon_controller.current_weapon = weapon_name
	weapon_controller.owned_weapons = [weapon_name]
	for weapon in weapon_controller.WEAPONS:
		weapon_controller.magazine[weapon] = 0
		weapon_controller.reserve[weapon] = 0
	weapon_controller.magazine[weapon_name] = int(stats.magazine_size)
	weapon_controller.reserve[weapon_name] = int(stats.starting_reserve)
	weapon_controller.burst_mode = false
	weapon_controller.silenced = weapon_controller._viewmodel.silenced
	weapon_controller.accuracy = float(stats.accuracy_start)
	for weapon_name_to_reset in weapon_controller._last_fire_times:
		weapon_controller._last_fire_times[weapon_name_to_reset] = -1.0
	weapon_controller.last_fire_time = -1.0
	weapon_controller._m_b_delay_fire = false
	weapon_controller._shots_decrease_at = 0.0
	weapon_controller.next_fire_time = 0.0
	weapon_controller.action_lock_until = 0.0
	weapon_controller.reload_finishes_at = -1.0
	weapon_controller.burst_shots_remaining = 0
	weapon_controller.burst_next_shot_at = 0.0
	weapon_controller._burst_spread = 0.0
	weapon_controller._recoil_pitch = 0.0
	weapon_controller._recoil_yaw_degrees = 0.0
	if weapon_controller._recoil_state != null:
		weapon_controller._recoil_state.reset()
	for rifle in weapon_controller._rifle_shots_fired:
		weapon_controller._rifle_shots_fired[rifle] = 0
		weapon_controller._rifle_recoil_direction[rifle] = 1
	weapon_controller._scope_enabled = false
	weapon_controller._scope_level = 0
	weapon_controller._scope_resume_at = -1.0
	weapon_controller._scope_resume_fov = 0.0
	if weapon_controller._camera != null:
		weapon_controller._camera.fov = weapon_controller._default_camera_fov
	if weapon_controller._player != null:
		weapon_controller._player.game_speed_scale = float(stats.get("max_speed", 240.0)) / 320.0
	weapon_controller._update_scope_overlay()
	if previous_weapon != weapon_controller.current_weapon:
		weapon_controller.weapon_changed.emit(weapon_controller.current_weapon)
	weapon_controller.inventory_changed.emit()
	weapon_controller._emit_ammo()
	return true


func purchase_weapon(weapon_name: String) -> bool:
	if not weapon_controller.WEAPONS.has(weapon_name):
		return false
	var is_primary := weapon_name in weapon_controller.PRIMARY_WEAPONS
	var slot_weapons: Array[String] = weapon_controller.PRIMARY_WEAPONS if is_primary else weapon_controller.PISTOL_WEAPONS
	var replaced: Array[String] = []
	for owned in weapon_controller.owned_weapons:
		if owned in slot_weapons:
			replaced.append(owned)
	for old_weapon in replaced:
		weapon_controller.owned_weapons.erase(old_weapon)
	if not weapon_controller.owned_weapons.has(weapon_name):
		weapon_controller.owned_weapons.append(weapon_name)
	var stats: Dictionary = weapon_controller.WEAPONS[weapon_name]
	weapon_controller.magazine[weapon_name] = int(stats.magazine_size)
	weapon_controller.reserve[weapon_name] = int(stats.starting_reserve)
	if weapon_controller.current_weapon == weapon_name:
		weapon_controller.inventory_changed.emit()
		weapon_controller._emit_ammo()
		return true
	var previous_action_lock := weapon_controller.action_lock_until
	var previous_next_fire := weapon_controller.next_fire_time
	weapon_controller.action_lock_until = 0.0
	weapon_controller.next_fire_time = 0.0
	if not switch_weapon(weapon_name):
		weapon_controller.action_lock_until = previous_action_lock
		weapon_controller.next_fire_time = previous_next_fire
		for old_weapon in replaced:
			if not weapon_controller.owned_weapons.has(old_weapon):
				weapon_controller.owned_weapons.append(old_weapon)
		return false
	weapon_controller.inventory_changed.emit()
	return true


func get_ammo_weapon_for_slot(slot: String) -> String:
	var slot_weapons: Array[String] = weapon_controller.PRIMARY_WEAPONS if slot == "primary" else weapon_controller.PISTOL_WEAPONS if slot == "secondary" else []
	if slot_weapons.is_empty():
		return ""
	if weapon_controller.current_weapon in slot_weapons:
		return weapon_controller.current_weapon
	for weapon_name in weapon_controller.owned_weapons:
		if weapon_name in slot_weapons:
			return weapon_name
	return ""


func can_buy_ammo_for_slot(slot: String) -> bool:
	var weapon_name := get_ammo_weapon_for_slot(slot)
	if weapon_name.is_empty():
		return false
	var stats: Dictionary = weapon_controller.WEAPONS[weapon_name]
	return int(weapon_controller.reserve[weapon_name]) < int(stats.max_reserve)


func buy_ammo_for_slot(slot: String) -> int:
	var weapon_name := get_ammo_weapon_for_slot(slot)
	if weapon_name.is_empty():
		return 0
	var stats: Dictionary = weapon_controller.WEAPONS[weapon_name]
	weapon_controller._ensure_ammo_state()
	var added: int = weapon_controller._ammo_state.fill_reserve(weapon_name, int(stats.max_reserve))
	if added > 0 and weapon_controller.current_weapon == weapon_name:
		weapon_controller._emit_ammo()
	return added


func buy_ammo() -> int:
	var slot := "secondary" if weapon_controller.current_weapon in weapon_controller.PISTOL_WEAPONS else "primary"
	return buy_ammo_for_slot(slot)


func drop_current_weapon() -> bool:
	var now := weapon_controller._now()
	if not weapon_controller._ready_for_action(now):
		return false
	var dropped_name := weapon_controller.current_weapon
	# GoldSrc drops firearms, never the knife.
	if dropped_name not in weapon_controller.PRIMARY_WEAPONS and dropped_name not in weapon_controller.PISTOL_WEAPONS:
		return false
	var fallback := ""
	if dropped_name != "usp" and weapon_controller.owned_weapons.has("usp"):
		fallback = "usp"
	else:
		for candidate in weapon_controller.owned_weapons:
			if candidate != dropped_name:
				fallback = candidate
				break
	if fallback.is_empty():
		fallback = "knife"

	var dropped := _spawn_world_weapon_drop(dropped_name)
	if dropped == null:
		return false
	var dropped_index := weapon_controller.owned_weapons.find(dropped_name)
	var previous_last_weapon := weapon_controller.last_weapon
	weapon_controller.owned_weapons.erase(dropped_name)
	if weapon_controller.last_weapon == dropped_name:
		weapon_controller.last_weapon = ""
	# Remove ownership before the fallback emits weapon_changed. The selection
	# controller must never record the dropped item as a valid lastinv target.
	if not switch_weapon(fallback):
		weapon_controller.owned_weapons.insert(dropped_index, dropped_name)
		weapon_controller.last_weapon = previous_last_weapon
		dropped.queue_free()
		return false
	if weapon_controller.last_weapon == dropped_name:
		weapon_controller.last_weapon = ""
	weapon_controller.inventory_changed.emit()
	return true

func drop_primary_on_death() -> bool:
	var dropped_name := ""
	if weapon_controller.current_weapon in weapon_controller.PRIMARY_WEAPONS:
		dropped_name = weapon_controller.current_weapon
	else:
		for owned in weapon_controller.owned_weapons:
			if owned in weapon_controller.PRIMARY_WEAPONS:
				dropped_name = owned
				break
	if dropped_name.is_empty() or weapon_controller._player == null:
		return false
	var dropped := _spawn_world_weapon_drop(dropped_name, int(weapon_controller.magazine[dropped_name]), int(weapon_controller.reserve[dropped_name]))
	if dropped == null:
		return false
	weapon_controller.owned_weapons.erase(dropped_name)
	if weapon_controller.last_weapon == dropped_name:
		weapon_controller.last_weapon = ""
	if weapon_controller.current_weapon == dropped_name:
		var fallback := "knife"
		for owned in weapon_controller.owned_weapons:
			if owned in weapon_controller.PISTOL_WEAPONS:
				fallback = owned
				break
		if weapon_controller._viewmodel != null:
			weapon_controller._viewmodel.set_weapon(fallback, true)
		weapon_controller.current_weapon = fallback
		weapon_controller.silenced = weapon_controller._viewmodel.silenced if weapon_controller._viewmodel != null else false
		weapon_controller.accuracy = float(weapon_controller.WEAPONS[fallback].accuracy_start)
		weapon_controller._scope_enabled = false
		weapon_controller._scope_level = 0
		weapon_controller._scope_resume_at = -1.0
		weapon_controller._scope_resume_fov = 0.0
		if weapon_controller._camera != null:
			weapon_controller._camera.fov = weapon_controller._default_camera_fov
		weapon_controller._update_scope_overlay()
		weapon_controller.weapon_changed.emit(weapon_controller.current_weapon)
		weapon_controller._emit_ammo()
	weapon_controller.inventory_changed.emit()
	return true


func _spawn_world_weapon_drop(dropped_name: String, magazine_ammo: int = -1, reserve_ammo: int = -1) -> CS16WorldWeapon:
	if weapon_controller._player == null or weapon_controller._player.get_parent() == null:
		return null
	var dropped := weapon_controller.WORLD_WEAPON_SCENE.instantiate() as CS16WorldWeapon
	if dropped == null:
		return null
	var ammo_in_magazine := weapon_controller.get_magazine() if magazine_ammo < 0 else magazine_ammo
	var ammo_in_reserve := weapon_controller.get_reserve() if reserve_ammo < 0 else reserve_ammo
	dropped.configure(dropped_name, ammo_in_magazine, ammo_in_reserve)
	var world := weapon_controller._player.get_parent()
	world.add_child(dropped)
	if not dropped.model_ready:
		dropped.queue_free()
		return null
	var forward := -weapon_controller._player.global_basis.z
	dropped.global_position = weapon_controller._player.global_position + forward * 0.55 + Vector3.UP * 0.4
	dropped.global_rotation = Vector3(0.0, weapon_controller._player.global_rotation.y, 0.0)
	# Preserve player movement and toss the item clear of the character.
	dropped.linear_velocity = weapon_controller._player.velocity + forward * 5.0 + Vector3.UP * 2.5
	dropped.angular_velocity = Vector3(2.0, 5.0, 1.5)
	return dropped


func pickup_weapon(value: String, magazine_ammo: int, reserve_ammo: int, auto_switch: bool = true) -> bool:
	if not weapon_controller.WEAPONS.has(value) or weapon_controller.owned_weapons.has(value):
		return false
	# CS 1.6 permits one primary and one pistol. A pickup never silently
	# replaces an occupied weapon slot.
	var slot_weapons: Array[String] = weapon_controller.PRIMARY_WEAPONS if value in weapon_controller.PRIMARY_WEAPONS else weapon_controller.PISTOL_WEAPONS
	for owned in weapon_controller.owned_weapons:
		if owned in slot_weapons:
			return false
	weapon_controller.owned_weapons.append(value)
	var stats: Dictionary = weapon_controller.WEAPONS[value]
	weapon_controller.magazine[value] = clampi(magazine_ammo, 0, int(stats.magazine_size))
	weapon_controller.reserve[value] = clampi(reserve_ammo, 0, int(stats.max_reserve))
	var should_switch := auto_switch and (
		(value in weapon_controller.PRIMARY_WEAPONS and weapon_controller.current_weapon not in weapon_controller.PRIMARY_WEAPONS)
		or (value in weapon_controller.PISTOL_WEAPONS and weapon_controller.current_weapon == "knife"))
	# Picking up a more useful slot must not be lost just because the previous
	# draw animation is still inside its short action lock.
	if should_switch and weapon_controller.reload_finishes_at < 0.0:
		var previous_action_lock := weapon_controller.action_lock_until
		var previous_next_fire := weapon_controller.next_fire_time
		weapon_controller.action_lock_until = 0.0
		weapon_controller.next_fire_time = 0.0
		if not switch_weapon(value):
			weapon_controller.action_lock_until = previous_action_lock
			weapon_controller.next_fire_time = previous_next_fire
			weapon_controller.owned_weapons.erase(value)
			return false
	weapon_controller.inventory_changed.emit()
	return true


func try_pickup_nearby() -> bool:
	if weapon_controller._player == null:
		return false
	for candidate in weapon_controller.get_tree().get_nodes_in_group("cs16_world_weapons"):
		if is_instance_valid(candidate) and candidate.has_method("try_pickup"):
			if bool(candidate.call("try_pickup", weapon_controller._player)):
				return true
	return false