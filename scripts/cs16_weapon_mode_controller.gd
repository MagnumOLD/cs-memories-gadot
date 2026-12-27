extends RefCounted
class_name CS16WeaponModeController
## Owns secondary-fire modes, silencers, zoom levels and scope resume behavior.

var weapon_controller: CS16WeaponController
var burst_mode := false
var silenced := false
var scope_enabled := false
var scope_level := 0
var scope_resume_at := -1.0
var scope_resume_fov := 0.0
var default_camera_fov := 90.0


func configure(controller: CS16WeaponController) -> void:
	weapon_controller = controller
	default_camera_fov = controller._camera.fov


func try_secondary() -> bool:
	var weapon := weapon_controller
	var now := weapon._now()
	if not weapon._ready_for_action(now) or now < weapon.next_fire_time or weapon.reload_finishes_at >= 0.0:
		return false
	if weapon.current_weapon == "knife":
		return weapon._try_knife_attack(true)
	if weapon.current_weapon == "usp":
		silenced = not silenced
		weapon._viewmodel.set_silenced(silenced)
		weapon._audio_controller.play_sound("usp_silencer_on.wav" if silenced else "usp_silencer_off.wav")
		weapon.action_lock_until = now + 0.3
		weapon.next_fire_time = weapon.action_lock_until
		return true
	if weapon.current_weapon in ["glock18", "famas"] and bool(weapon.WEAPONS[weapon.current_weapon].get("burst_capable", false)):
		burst_mode = not burst_mode
		weapon.action_lock_until = now + 0.3
		weapon.next_fire_time = weapon.action_lock_until
		return true
	if weapon.current_weapon in weapon.SCOPED_WEAPONS:
		var weapon_data: Dictionary = weapon.WEAPONS[weapon.current_weapon]
		var scope_cycle_length := int(weapon_data.get("scope_level_count", 3))
		scope_level = posmod(scope_level + 1, scope_cycle_length)
		scope_enabled = scope_level > 0
		var fov_by_level: Array[float]
		match weapon.current_weapon:
			"aug", "sg552":
				fov_by_level = [default_camera_fov, 55.0]
			"awp":
				fov_by_level = [default_camera_fov, 40.0, 10.0]
			_:
				fov_by_level = [default_camera_fov, 40.0, 15.0]
		weapon._camera.fov = fov_by_level[scope_level]

		var base_speed := float(weapon_data.get("max_speed", 320.0))
		var scoped_speed := float(weapon_data.get("max_speed_scoped", base_speed))
		weapon._player.game_speed_scale = (scoped_speed if scope_enabled else base_speed) / 320.0
		update_scope_overlay()
		weapon.action_lock_until = now + 0.3
		weapon.next_fire_time = weapon.action_lock_until
		return true
	if weapon.current_weapon == "m4a1":
		silenced = not silenced
		weapon._viewmodel.set_silenced(silenced)
		weapon._audio_controller.play_sound("m4a1_silencer_on.wav" if silenced else "m4a1_silencer_off.wav")
		weapon.action_lock_until = now + 0.3
		weapon.next_fire_time = weapon.action_lock_until
		return true
	return false


func begin_scope_resume(now: float) -> void:
	# GoldSrc temporarily exits the scope only for AWP and Scout.
	if not scope_enabled or weapon_controller.current_weapon not in ["awp", "scout"]:
		return
	var weapon_data: Dictionary = weapon_controller.WEAPONS[weapon_controller.current_weapon]
	scope_resume_at = now + float(weapon_data.get("fire_interval", 1.25))
	scope_resume_fov = weapon_controller._camera.fov
	weapon_controller._camera.fov = default_camera_fov
	update_scope_overlay()


func resume_scope_after_shot() -> void:
	if not scope_enabled:
		return
	weapon_controller._camera.fov = scope_resume_fov
	scope_resume_fov = 0.0
	scope_resume_at = -1.0
	update_scope_overlay()


func update_scope_overlay() -> void:
	if weapon_controller._scope_overlay == null:
		return
	# While AWP/Scout are between the shot and the end of their primary cooldown,
	# the player is temporarily unzoomed and must see the unobstructed viewmodel.
	weapon_controller._scope_overlay.set_scope(scope_enabled and scope_resume_at < 0.0, weapon_controller.current_weapon, scope_level)


func cancel_scope_for_reload() -> void:
	if not scope_enabled:
		return
	scope_enabled = false
	scope_level = 0
	scope_resume_at = -1.0
	scope_resume_fov = 0.0
	weapon_controller._camera.fov = default_camera_fov
	var weapon_data: Dictionary = weapon_controller.WEAPONS[weapon_controller.current_weapon]
	weapon_controller._player.game_speed_scale = float(weapon_data.get("max_speed", 320.0)) / 320.0
	update_scope_overlay()
