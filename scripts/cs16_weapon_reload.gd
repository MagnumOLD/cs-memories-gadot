extends RefCounted
class_name CS16WeaponReload
## Owns reload initiation and GoldSrc magazine/shotgun reload sequencing.
## CS16WeaponController remains the shared weapon state owner.

var weapon_controller: CS16WeaponController


func configure(controller: CS16WeaponController) -> void:
	weapon_controller = controller


func try_reload() -> bool:
	var weapon := weapon_controller
	var now := weapon._now()
	if not weapon._ready_for_action(now) or now < weapon.next_fire_time:
		return false
	if weapon.current_weapon == "knife":
		return false
	var data: Dictionary = weapon.WEAPONS[weapon.current_weapon]
	var missing := int(data.magazine_size) - int(weapon.magazine[weapon.current_weapon])
	if missing <= 0 or int(weapon.reserve[weapon.current_weapon]) <= 0:
		return false
	weapon._audio_controller.cancel_reload_audio_events()
	if weapon.current_weapon in ["m3", "xm1014"]:
		if not weapon._viewmodel.play_reload("start_reload"):
			return false
		weapon._cancel_scope_for_reload()
		weapon.burst_shots_remaining = 0
		weapon._shotgun_reload_stage = "start"
		weapon._audio_controller.play_sound("generic_shot_reload.wav")
		weapon.reload_finishes_at = now + 0.45
		weapon.action_lock_until = weapon.reload_finishes_at
		return true
	var reload_animation_name := weapon._viewmodel.get_reload_animation_name()
	if weapon.current_weapon == "glock18":
		reload_animation_name = "reload" if weapon._rng.randi_range(0, 1) == 0 else "reload2"
	if not weapon._viewmodel.play_reload(reload_animation_name):
		return false
	weapon._audio_controller.schedule_reload_audio_events(weapon.current_weapon, reload_animation_name, now)
	weapon._cancel_scope_for_reload()
	weapon.burst_shots_remaining = 0
	if weapon.current_weapon in weapon.AUTO_ACCURACY_WEAPONS:
		weapon._rifle_shots_fired[weapon.current_weapon] = 0
		weapon._m_b_delay_fire = false
		weapon._shots_decrease_at = 0.0
		weapon.accuracy = 0.0 if weapon.current_weapon in ["famas", "aug"] else 0.2
	elif weapon.current_weapon in weapon.PISTOL_WEAPONS:
		weapon.accuracy = float(data.accuracy_start)
	elif weapon.current_weapon == "g3sg1":
		weapon.accuracy = 0.2
	weapon.reload_finishes_at = now + float(data.reload_time)
	weapon.action_lock_until = weapon.reload_finishes_at
	return true


func finish_reload() -> void:
	var weapon := weapon_controller
	weapon._ensure_ammo_state()
	var data: Dictionary = weapon.WEAPONS[weapon.current_weapon]
	if weapon.current_weapon in ["m3", "xm1014"]:
		if weapon._shotgun_reload_stage == "start":
			weapon._shotgun_reload_stage = "insert"
			weapon._viewmodel.play_reload("insert")
			weapon._audio_controller.play_sound("m3_insertshell.wav" if weapon.current_weapon == "m3" else "generic_shot_reload.wav")
			weapon.reload_finishes_at = weapon._now() + 0.55
			weapon.action_lock_until = weapon.reload_finishes_at
			return
		if weapon._shotgun_reload_stage == "insert":
			if weapon._ammo_state.insert_shell(weapon.current_weapon, int(data.magazine_size)):
				weapon._emit_ammo()
			if int(weapon.magazine[weapon.current_weapon]) < int(data.magazine_size) and int(weapon.reserve[weapon.current_weapon]) > 0:
				weapon._viewmodel.play_reload("insert")
				weapon._audio_controller.play_sound("m3_insertshell.wav" if weapon.current_weapon == "m3" else "generic_shot_reload.wav")
				weapon.reload_finishes_at = weapon._now() + 0.55
				weapon.action_lock_until = weapon.reload_finishes_at
			else:
				weapon._shotgun_reload_stage = ""
				weapon.reload_finishes_at = -1.0
				weapon.action_lock_until = 0.0
				weapon._viewmodel.play_reload("after_reload")
			if weapon.current_weapon == "m3":
				weapon._audio_controller.play_sound("m3_pump.wav")
			return
		weapon._shotgun_reload_stage = ""
		return
	weapon._ammo_state.transfer_to_magazine(weapon.current_weapon, int(data.magazine_size))
	weapon.reload_finishes_at = -1.0
	weapon.action_lock_until = 0.0
	weapon._emit_ammo()
