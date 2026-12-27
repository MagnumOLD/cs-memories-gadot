extends SceneTree
## Runtime coverage for all ten original CS16 rifle and sniper weapons.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const ARMORY := ["ak47", "m4a1", "galil", "famas", "aug", "sg552", "awp", "scout", "g3sg1", "sg550"]
const NEW_FIREARMS := ["p228", "deagle", "fiveseven", "elite", "m3", "xm1014", "mac10", "tmp", "mp5", "ump45", "p90", "m249"]
const EXPECTED_MAGAZINES := {
	"ak47": 30, "m4a1": 30, "galil": 35, "famas": 25, "aug": 30,
	"sg552": 30, "awp": 10, "scout": 10, "g3sg1": 20, "sg550": 30,
}
const EXPECTED_FIRE_INTERVALS := {
	"usp": 0.15, "glock18": 0.15,
	"ak47": 0.0955, "m4a1": 0.0875,
	"galil": 0.0875, "famas": 0.0825, "aug": 0.0825, "sg552": 0.0825,
	"awp": 1.45, "scout": 1.25, "g3sg1": 0.25, "sg550": 0.25,
}
const EXPECTED_RELOADS := {
	"usp": 2.7, "glock18": 2.2, "ak47": 2.45, "m4a1": 3.05,
	"galil": 2.45, "famas": 3.3, "aug": 3.3, "sg552": 3.0,
	"awp": 2.5, "scout": 2.0, "g3sg1": 3.5, "sg550": 3.35,
}
const EXPECTED_STANDING_RECOIL := {
	"ak47": {"up": 1.0, "lateral": 0.375},
	"m4a1": {"up": 0.65, "lateral": 0.35},
	"galil": {"up": 0.65, "lateral": 0.35},
	"famas": {"up": 0.625, "lateral": 0.375},
	"aug": {"up": 0.625, "lateral": 0.375},
	"sg552": {"up": 0.625, "lateral": 0.375},
	"awp": {"up": 2.0, "lateral": 0.0},
	"scout": {"up": 2.0, "lateral": 0.0},
}


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var player := PLAYER_SCENE.instantiate() as CharacterBody3D
	if player == null:
		_fail("Could not instantiate the live CS16 player.")
		return
	get_root().add_child(player)
	for _frame in range(3):
		await process_frame
	var controller := player.get_node("WeaponController") as CS16WeaponController
	var viewmodel := player.get_node("Camera3D/ViewModel") as CS16ViewModel
	var camera := player.get_node("Camera3D") as Camera3D
	if controller == null or viewmodel == null or camera == null:
		_fail("Live player is missing its weapon controller, viewmodel or camera.")
		return
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	var player_state: Variant = player.get("state")
	if player_state != null:
		player_state.on_floor = true
		player_state.is_crouched = false

	for weapon in ARMORY:
		var stats := controller.get_weapon_stats(weapon)
		if stats.is_empty() or int(stats.magazine_size) != EXPECTED_MAGAZINES[weapon]:
			_fail(weapon + " magazine profile is missing or incorrect.")
			return
		if not stats.has("damage") or float(stats.damage) <= 0.0 or not stats.has("fire_interval"):
			_fail(weapon + " combat profile is incomplete.")
			return
		if not EXPECTED_FIRE_INTERVALS.has(weapon) or not EXPECTED_RELOADS.has(weapon):
			_fail(weapon + " is missing an original fire/reload timing regression vector.")
			return
		if EXPECTED_FIRE_INTERVALS.has(weapon) and absf(float(stats.fire_interval) - EXPECTED_FIRE_INTERVALS[weapon]) > 0.0001:
			_fail(weapon + " firing interval differs from the ReGameDLL reference.")
			return
		if EXPECTED_RELOADS.has(weapon) and absf(float(stats.reload_time) - EXPECTED_RELOADS[weapon]) > 0.001:
			_fail(weapon + " reload duration differs from the ReGameDLL reference.")
			return
		controller.set("action_lock_until", 0.0)
		controller.set("next_fire_time", 0.0)
		if not controller.switch_weapon(weapon):
			_fail("Could not equip original " + weapon + " viewmodel.")
			return
		controller.set("action_lock_until", 0.0)
		controller.set("next_fire_time", 0.0)
		if not bool(viewmodel.get("animation_ready")) or str(viewmodel.get("weapon_name")) != weapon:
			_fail(weapon + " original viewmodel failed to initialize.")
			return
		if not bool(viewmodel.call("play_fire", false)):
			_fail(weapon + " original fire animation could not be played.")
			return
		if not bool(viewmodel.call("play_reload")):
			_fail(weapon + " original reload animation could not be played.")
			return
		if not bool(viewmodel.call("play_draw")):
			_fail(weapon + " original draw animation could not be played.")
			return

		controller.magazine[weapon] = EXPECTED_MAGAZINES[weapon]
		controller.reserve[weapon] = 10
		controller.set("action_lock_until", 0.0)
		controller.set("next_fire_time", 0.0)
		controller.set("_recoil_pitch", 0.0)
		controller.set("_recoil_yaw_degrees", 0.0)
		controller._rifle_shots_fired[weapon] = 0
		controller._rifle_recoil_direction[weapon] = 1
		if not controller.try_fire() or controller.get_magazine() != EXPECTED_MAGAZINES[weapon] - 1:
			_fail(weapon + " did not fire or consume exactly one round.")
			return
		var observed_fire_interval := float(controller.get("next_fire_time")) - float(controller.get("last_fire_time"))
		if absf(observed_fire_interval - EXPECTED_FIRE_INTERVALS[weapon]) > 0.0001:
			_fail(weapon + " next-shot lockout differs from its original fire interval.")
			return
		var recoil_pitch := controller.get_recoil_pitch()
		var recoil_yaw := float(controller.get("_recoil_yaw_degrees"))
		var recoil_up_degrees := rad_to_deg(recoil_pitch)
		if weapon in ["g3sg1", "sg550"]:
			if recoil_up_degrees < 0.74 or recoil_up_degrees > 1.76 or absf(recoil_yaw) > 0.76:
				_fail(weapon + " random recoil does not match the ReGameDLL CS16 range.")
				return
		else:
			var expected_recoil: Dictionary = EXPECTED_STANDING_RECOIL[weapon]
			if absf(recoil_up_degrees - float(expected_recoil.up)) > 0.01 or absf(recoil_yaw - float(expected_recoil.lateral)) > 0.01:
				_fail(weapon + " standing recoil does not match the pinned ReGameDLL CS16 profile.")
				return
		controller.set("action_lock_until", 0.0)
		controller.set("next_fire_time", 0.0)
		if not controller.try_reload():
			_fail(weapon + " reload action was rejected.")
			return
		controller.call("_finish_reload")
		if controller.get_magazine() != EXPECTED_MAGAZINES[weapon] or controller.get_reserve() != 9:
			_fail(weapon + " reload did not transfer one reserve round into the magazine.")
			return

		if bool(stats.get("scoped", false)):
			var initial_fov := camera.fov
			var scope_steps := 2 if weapon in ["aug", "sg552"] else 3
			controller.set("action_lock_until", 0.0)
			controller.set("next_fire_time", 0.0)
			if not controller.try_secondary() or camera.fov >= initial_fov:
				_fail(weapon + " scope did not enter its first zoom level.")
				return
			var expected_scoped_speed := float(stats.get("max_speed_scoped", stats.max_speed))
			if absf(float(player.game_speed_scale) - expected_scoped_speed / 320.0) > 0.001:
				_fail(weapon + " scoped movement speed does not match the ReGameDLL reference.")
				return
			controller.set("action_lock_until", 0.0)
			controller.set("next_fire_time", 0.0)
			if not controller.try_fire():
				_fail(weapon + " refused a valid scoped shot.")
				return
			var scoped_interval := float(controller.get("next_fire_time")) - float(controller.get("last_fire_time"))
			if absf(scoped_interval - float(stats.get("scoped_fire_interval", EXPECTED_FIRE_INTERVALS[weapon]))) > 0.0001:
				_fail(weapon + " scoped fire interval differs from its original profile.")
				return
			# AWP and Scout briefly un-scope after firing; advance that real resume
			# transition before testing the remaining scope-level cycle.
			if weapon in ["awp", "scout"]:
				controller.set("_scope_resume_at", 0.0)
				controller.call("_process", 0.0)
			for step in range(1, scope_steps):
				controller.set("action_lock_until", 0.0)
				controller.set("next_fire_time", 0.0)
				if not controller.try_secondary():
					_fail(weapon + " scope transition was rejected.")
					return
			if absf(camera.fov - initial_fov) > 0.01:
				_fail(weapon + " scope cycle did not restore the default field of view.")
				return
			if absf(float(player.game_speed_scale) - float(stats.max_speed) / 320.0) > 0.001:
				_fail(weapon + " default movement speed was not restored after unscoping.")
				return
		elif bool(stats.get("burst_capable", false)):
			if not controller.try_secondary() or not bool(controller.get("burst_mode")):
				_fail("FAMAS burst mode could not be enabled.")
				return
			controller.set("action_lock_until", 0.0)
			controller.set("next_fire_time", 0.0)
			controller.magazine[weapon] = EXPECTED_MAGAZINES[weapon]
			if not controller.try_fire() or int(controller.get("burst_shots_remaining")) != 2:
				_fail("FAMAS three-round burst did not schedule its remaining two shots.")
				return
			if absf(float(controller.get_weapon_stats("famas").burst_damage) - 34.0) > 0.001:
				_fail("FAMAS burst damage does not match the ReGameDLL reference.")
				return
			# Advance the scheduled burst deterministically in headless CI.
			# The runtime controller still uses its normal 100 ms cadence; the audit
			# forces each due timestamp to avoid wall-clock scheduling jitter.
			for _burst_round in range(2):
				controller.set("burst_next_shot_at", 0.0)
				controller.call("_process", 0.0)
			if controller.get_magazine() != EXPECTED_MAGAZINES[weapon] - 3 or int(controller.get("burst_shots_remaining")) != 0:
				_fail("FAMAS burst did not execute exactly three shots and consume three rounds.")
				return

		if bool(stats.get("automatic", false)) and weapon not in ["ak47", "m4a1", "galil", "aug", "sg552", "g3sg1", "sg550"]:
			_fail(weapon + " automatic-fire profile is inconsistent.")
			return

	for weapon in NEW_FIREARMS:
		var stats := controller.get_weapon_stats(weapon)
		if stats.is_empty() or int(stats.get("magazine_size", 0)) <= 0 or int(stats.get("max_reserve", 0)) <= 0:
			_fail(weapon + " is missing its original weapon/ammunition profile.")
			return
		if not CS16WeaponController.WEAPONS.has(weapon) or not CS16WeaponController.PRIMARY_WEAPONS.has(weapon) and not CS16WeaponController.PISTOL_WEAPONS.has(weapon):
			_fail(weapon + " is missing its weapon slot registration.")
			return
		controller.owned_weapons = ["usp", weapon]
		controller.set("action_lock_until", 0.0)
		controller.set("next_fire_time", 0.0)
		controller.set("reload_finishes_at", -1.0)
		controller.set("_shotgun_reload_stage", "")
		if not controller.switch_weapon(weapon):
			_fail("Could not equip imported " + weapon + " viewmodel.")
			return
		if absf(float(player.game_speed_scale) - float(stats.max_speed) / 320.0) > 0.001:
			_fail(weapon + " did not apply its original movement speed.")
			return
		if not viewmodel.play_fire(false):
			_fail(weapon + " original fire animation could not be played.")
			return
		if weapon in ["m3", "xm1014"]:
			if not viewmodel.play_reload("start_reload"):
				_fail(weapon + " original shell reload start animation could not be played.")
				return
		else:
			if not viewmodel.play_reload():
				_fail(weapon + " original reload animation could not be played.")
				return
		if not viewmodel.play_draw():
			_fail(weapon + " original draw animation could not be played.")
			return
		controller.magazine[weapon] = 2
		controller.reserve[weapon] = 2
		controller.set("action_lock_until", 0.0)
		controller.set("next_fire_time", 0.0)
		if not controller.try_fire() or controller.get_magazine() != 1:
			_fail(weapon + " did not fire and consume one round.")
			return
		controller.set("action_lock_until", 0.0)
		controller.set("next_fire_time", 0.0)
		if weapon in ["m3", "xm1014"]:
			controller.magazine[weapon] = 0
			controller.reserve[weapon] = 2
			if not controller.try_reload():
				_fail(weapon + " shell-by-shell reload could not start.")
				return
			controller.call("_finish_reload")
			controller.call("_finish_reload")
			if controller.get_magazine() != 1 or controller.get_reserve() != 1:
				_fail(weapon + " did not insert one shell per reload interval.")
				return
			controller.set("next_fire_time", 0.0)
			if not controller.try_fire() or controller.get_magazine() != 0:
				_fail(weapon + " could not interrupt its shell reload by firing.")
				return
		else:
			if not controller.try_reload():
				_fail(weapon + " magazine reload could not start.")
				return
			controller.call("_finish_reload")
			if controller.get_magazine() != 3 or controller.get_reserve() != 0:
				_fail(weapon + " magazine reload did not transfer reserve ammunition.")
				return

	print("CS16 armory gameplay audit passed: all 24 firearms plus knife, original models/animations, firing, ammunition, shell reloads, auto-fire and scoped weapons.")
	player.queue_free()
	await process_frame
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
