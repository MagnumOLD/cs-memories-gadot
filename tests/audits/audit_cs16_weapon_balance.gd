extends SceneTree
## Verifies weapon constants and timing against the pinned GoldSrc/ReGameDLL reference.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const EXPECTED_WEAPONS := {
	"p228": {"magazine_size":13,"max_reserve":52,"damage":32.0,"range_modifier":0.8,"fire_interval":0.2,"reload_time":2.7,"max_speed":250.0,"penetration_count":1,"bullet_type":"357sig"},
	"deagle": {"magazine_size":7,"max_reserve":35,"damage":54.0,"range_modifier":0.81,"fire_interval":0.3,"reload_time":2.2,"max_speed":250.0,"penetration_count":2,"bullet_type":"50ae"},
	"fiveseven": {"magazine_size":20,"max_reserve":100,"damage":20.0,"range_modifier":0.885,"fire_interval":0.2,"reload_time":2.7,"max_speed":250.0,"penetration_count":1,"bullet_type":"57mm"},
	"elite": {"magazine_size":30,"max_reserve":120,"damage":36.0,"range_modifier":0.75,"fire_interval":0.2,"reload_time":4.5,"max_speed":250.0,"penetration_count":1,"bullet_type":"9mm"},
	"m3": {"magazine_size":8,"max_reserve":32,"damage":20.0,"fire_interval":0.875,"reload_time":4.5,"max_speed":230.0,"pellet_count":9,"pellet_spread":0.0675},
	"xm1014": {"magazine_size":7,"max_reserve":32,"damage":20.0,"fire_interval":0.25,"reload_time":4.5,"max_speed":240.0,"pellet_count":6,"pellet_spread":0.0725},
	"mac10": {"magazine_size":30,"max_reserve":100,"damage":29.0,"range_modifier":0.82,"fire_interval":0.07,"reload_time":3.15,"max_speed":250.0,"penetration_count":1,"bullet_type":"45acp"},
	"tmp": {"magazine_size":30,"max_reserve":120,"damage":20.0,"range_modifier":0.85,"fire_interval":0.07,"reload_time":2.12,"max_speed":250.0,"penetration_count":1,"bullet_type":"9mm"},
	"mp5": {"magazine_size":30,"max_reserve":120,"damage":26.0,"range_modifier":0.84,"fire_interval":0.075,"reload_time":2.63,"max_speed":250.0,"penetration_count":1,"bullet_type":"9mm"},
	"ump45": {"magazine_size":25,"max_reserve":100,"damage":30.0,"range_modifier":0.82,"fire_interval":0.1,"reload_time":3.5,"max_speed":250.0,"penetration_count":1,"bullet_type":"45acp"},
	"p90": {"magazine_size":50,"max_reserve":100,"damage":21.0,"range_modifier":0.885,"fire_interval":0.066,"reload_time":3.4,"max_speed":245.0,"penetration_count":1,"bullet_type":"57mm"},
	"m249": {"magazine_size":100,"max_reserve":200,"damage":32.0,"range_modifier":0.97,"fire_interval":0.1,"reload_time":4.7,"max_speed":220.0,"penetration_count":2,"bullet_type":"556mm"},
	"usp": {"magazine_size": 12, "max_reserve": 100, "damage": 34.0, "silenced_damage": 30.0, "range_modifier": 0.79, "fire_interval": 0.15, "reload_time": 2.7, "max_speed": 250.0, "penetration_count": 1, "bullet_type": "45acp"},
	"glock18": {"magazine_size": 20, "max_reserve": 120, "damage": 25.0, "range_modifier": 0.75, "fire_interval": 0.15, "reload_time": 2.2, "max_speed": 250.0, "penetration_count": 1, "bullet_type": "9mm", "recoil_degrees": 0.0, "burst_cycle_time": 0.5, "burst_shot_interval": 0.1},
	"ak47": {"magazine_size": 30, "max_reserve": 90, "damage": 36.0, "range_modifier": 0.98, "fire_interval": 0.0955, "reload_time": 2.45, "max_speed": 221.0, "penetration_count": 2, "bullet_type": "762mm", "accuracy_divisor": 200.0, "automatic": true},
	"m4a1": {"magazine_size": 30, "max_reserve": 90, "damage": 32.0, "silenced_damage": 33.0, "range_modifier": 0.97, "silenced_range_modifier": 0.95, "fire_interval": 0.0875, "reload_time": 3.05, "max_speed": 230.0, "penetration_count": 2, "bullet_type": "556mm", "accuracy_divisor": 220.0},
	"galil": {"magazine_size": 35, "max_reserve": 90, "damage": 30.0, "range_modifier": 0.98, "fire_interval": 0.0875, "reload_time": 2.45, "max_speed": 240.0, "penetration_count": 2, "bullet_type": "556mm", "accuracy_divisor": 200.0},
	"famas": {"magazine_size": 25, "max_reserve": 90, "damage": 30.0, "burst_damage": 34.0, "range_modifier": 0.96, "fire_interval": 0.0825, "reload_time": 3.3, "max_speed": 240.0, "penetration_count": 2, "bullet_type": "556mm", "accuracy_divisor": 215.0, "burst_cycle_time": 0.55, "burst_shot_interval": 0.1},
	"aug": {"magazine_size": 30, "max_reserve": 90, "damage": 32.0, "range_modifier": 0.96, "fire_interval": 0.0825, "scoped_fire_interval": 0.135, "reload_time": 3.3, "max_speed": 240.0, "penetration_count": 2, "bullet_type": "556mm", "accuracy_divisor": 215.0},
	"sg552": {"magazine_size": 30, "max_reserve": 90, "damage": 33.0, "range_modifier": 0.955, "fire_interval": 0.0825, "scoped_fire_interval": 0.135, "reload_time": 3.0, "max_speed": 235.0, "max_speed_scoped": 200.0, "penetration_count": 2, "bullet_type": "556mm", "accuracy_divisor": 220.0},
	"awp": {"magazine_size": 10, "max_reserve": 30, "damage": 115.0, "range_modifier": 0.99, "fire_interval": 1.45, "reload_time": 2.5, "max_speed": 210.0, "max_speed_scoped": 150.0, "penetration_count": 3, "bullet_type": "338magnum", "recoil_degrees": 0.0},
	"scout": {"magazine_size": 10, "max_reserve": 90, "damage": 75.0, "range_modifier": 0.98, "fire_interval": 1.25, "reload_time": 2.0, "max_speed": 260.0, "max_speed_scoped": 220.0, "penetration_count": 3, "bullet_type": "762mm", "recoil_degrees": 0.0},
	"g3sg1": {"magazine_size": 20, "max_reserve": 90, "damage": 80.0, "range_modifier": 0.98, "fire_interval": 0.25, "reload_time": 3.5, "max_speed": 210.0, "max_speed_scoped": 150.0, "penetration_count": 3, "bullet_type": "762mm", "accuracy_start": 0.2, "accuracy_max": 0.98},
	"sg550": {"magazine_size": 30, "max_reserve": 90, "damage": 70.0, "range_modifier": 0.98, "fire_interval": 0.25, "reload_time": 3.35, "max_speed": 210.0, "max_speed_scoped": 150.0, "penetration_count": 2, "bullet_type": "556mm"},
	"knife": {"magazine_size": 0, "max_reserve": 0, "damage": 20.0, "stab_damage": 65.0, "range": 48.0, "stab_range": 32.0, "fire_interval": 0.4, "stab_interval": 1.1, "reload_time": 0.0, "max_speed": 250.0, "automatic": false, "melee": true},
}


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var player := PLAYER_SCENE.instantiate() as CharacterBody3D
	root.add_child(player)
	player.set_physics_process(false)
	await process_frame
	var controller := player.get_node_or_null("WeaponController") as CS16WeaponController
	if controller == null:
		_fail("Could not instantiate CS16 weapon controller.")
		return
	var movement_state: Variant = player.get("state")
	if movement_state != null:
		movement_state.on_floor = true
		movement_state.is_crouched = false
	player.velocity = Vector3.ZERO

	for weapon_name in EXPECTED_WEAPONS:
		if not CS16WeaponController.WEAPONS.has(weapon_name):
			_fail("Missing weapon configuration: " + weapon_name)
			return
		var actual: Dictionary = CS16WeaponController.WEAPONS[weapon_name]
		var expected: Dictionary = EXPECTED_WEAPONS[weapon_name]
		for field in expected:
			if not actual.has(field):
				_fail("%s is missing reference field %s." % [weapon_name, field])
				return
			var expected_value: Variant = expected[field]
			var actual_value: Variant = actual[field]
			if typeof(expected_value) == TYPE_FLOAT:
				if not _close(float(actual_value), float(expected_value)):
					_fail("%s %s mismatch: expected %s, got %s." % [weapon_name, field, expected_value, actual_value])
					return
			elif actual_value != expected_value:
				_fail("%s %s mismatch: expected %s, got %s." % [weapon_name, field, expected_value, actual_value])
				return

	if movement_state == null:
		_fail("GoldSrc movement state is missing from player.")
		return
	movement_state.on_floor = true
	movement_state.is_crouched = false
	player.velocity = Vector3.ZERO
	controller._scope_enabled = false
	controller.current_weapon = "ak47"
	controller.accuracy = 0.2
	if not _close(controller._calculate_spread(), 0.0055):
		_fail("AK-47 stationary spread does not match the original 0.0275 × 0.2 formula.")
		return
	player.velocity = Vector3(3.5, 0.0, 0.0)
	if not _close(controller._calculate_spread(), 0.0055):
		_fail("AK-47 movement spread threshold must remain inactive at exactly 140 GoldSrc units per second.")
		return
	player.velocity = Vector3(3.525, 0.0, 0.0)
	if not _close(controller._calculate_spread(), 0.054):
		_fail("AK-47 moving spread does not match the original 0.04 + 0.07 × accuracy formula above 140 units per second.")
		return
	player.velocity = Vector3.ZERO
	movement_state.on_floor = false
	if not _close(controller._calculate_spread(), 0.12):
		_fail("AK-47 airborne spread does not match the original 0.04 + 0.4 × accuracy formula.")
		return
	movement_state.on_floor = true
	movement_state.is_crouched = true
	if not _close(controller._calculate_spread(), 0.0055):
		_fail("AK-47 crouched stationary spread does not match the original stationary formula.")
		return
	movement_state.is_crouched = false
	controller.current_weapon = "awp"
	var awp_unscoped_spread := controller._calculate_spread()
	if not _close(awp_unscoped_spread, 0.081):
		_fail("Unscoped AWP standing spread must include the original 0.001 base plus 0.08 unscoped penalty.")
		return
	controller._scope_enabled = true
	if not _close(controller._calculate_spread(), 0.001):
		_fail("Scoped AWP standing spread must retain the original 0.001 base.")
		return
	movement_state.is_crouched = true
	if not _close(controller._calculate_spread(), 0.0):
		_fail("Scoped AWP crouched spread must be zero.")
		return
	controller._scope_enabled = false
	if not _close(controller._calculate_spread(), 0.08):
		_fail("Unscoped AWP crouched spread must contain only the 0.08 unscoped penalty.")
		return
	movement_state.is_crouched = false

	var spread_direction := controller._spread_direction(0.1)
	if spread_direction.length() <= 1.0:
		_fail("FireBullets3 spread direction was normalized instead of preserving the original GoldSrc vector.")
		return
	controller.current_weapon = "scout"
	controller._scope_enabled = false
	if not _close(controller._calculate_spread(), 0.032):
		_fail("Unscoped Scout standing spread does not include the original 0.025 penalty.")
		return
	controller._scope_enabled = true
	if not _close(controller._calculate_spread(), 0.007):
		_fail("Scoped Scout standing spread does not match the original 0.007 base.")
		return
	controller.current_weapon = "g3sg1"
	controller.accuracy = 0.98
	controller._scope_enabled = false
	if not _close(controller._calculate_spread(), 0.0261):
		_fail("Unscoped G3SG1 standing spread does not match the original accuracy/zoom formula.")
		return
	controller._scope_enabled = true
	if not _close(controller._calculate_spread(), 0.0011):
		_fail("Scoped G3SG1 standing spread does not match the original accuracy formula.")
		return
	controller.current_weapon = "sg550"
	controller.accuracy = 0.9
	controller._scope_enabled = false
	if not _close(controller._calculate_spread(), 0.03):
		_fail("Unscoped SG550 standing spread does not match the original accuracy/zoom formula.")
		return
	controller._scope_enabled = true
	if not _close(controller._calculate_spread(), 0.005):
		_fail("Scoped SG550 standing spread does not match the original accuracy formula.")
		return
	player.velocity = Vector3(0.025, 0.0, 0.0)
	if not _close(controller._calculate_spread(), 0.15):
		_fail("Scoped SG550 moving spread must remain 0.15 and must not be multiplied by the accuracy modifier.")
		return
	controller._scope_enabled = false
	if not _close(controller._calculate_spread(), 0.175):
		_fail("Unscoped SG550 moving spread must add only the original 0.025 unscoped penalty.")
		return
	player.velocity = Vector3.ZERO

	controller.current_weapon = "usp"
	controller.accuracy = 0.92
	player.velocity = Vector3(0.000125, 0.0, 0.0)
	if not _close(controller._calculate_spread(), 0.225 * (1.0 - 0.92)):
		_fail("USP must use moving spread for any non-zero horizontal velocity, as GoldSrc does.")
		return
	controller.current_weapon = "glock18"
	controller.accuracy = 0.9
	controller.burst_mode = false
	if not _close(controller._calculate_spread(), 0.165 * (1.0 - 0.9)):
		_fail("Glock-18 must use moving spread for any non-zero horizontal velocity, as GoldSrc does.")
		return
	player.velocity = Vector3.ZERO

	controller.set_starting_weapon("usp")
	controller.accuracy = 0.92
	var usp_fire_time := controller._now()
	controller.last_fire_time = usp_fire_time - 0.1
	controller._last_fire_times["usp"] = controller.last_fire_time
	controller.next_fire_time = usp_fire_time - 1.0
	if not controller.try_fire():
		_fail("USP accuracy-order test could not fire.")
		return
	if not _close(controller._last_shot_spread, 0.008) or not _close(controller.accuracy, 0.865):
		_fail("USP spread must use pre-shot accuracy 0.92, then recover accuracy to approximately 0.865.")
		return

	controller.set_starting_weapon("glock18")
	controller.burst_mode = false
	controller.accuracy = 0.9
	var glock_fire_time := controller._now()
	controller.last_fire_time = glock_fire_time - 0.1
	controller._last_fire_times["glock18"] = controller.last_fire_time
	controller.next_fire_time = glock_fire_time - 1.0
	if not controller.try_fire():
		_fail("Glock-18 accuracy-order test could not fire.")
		return
	if not _close(controller._last_shot_spread, 0.01) or not _close(controller.accuracy, 0.838125):
		_fail("Glock-18 spread must use pre-shot accuracy 0.9, then recover accuracy to approximately 0.838125.")
		return

	controller.set_starting_weapon("sg550")
	controller._scope_enabled = true
	controller.accuracy = 0.9
	var sg550_fire_time := controller._now()
	controller.last_fire_time = sg550_fire_time - 0.1
	controller._last_fire_times["sg550"] = controller.last_fire_time
	controller.next_fire_time = sg550_fire_time - 1.0
	if not controller.try_fire():
		_fail("SG550 accuracy-order test could not fire.")
		return
	if not _close(controller._last_shot_spread, 0.005) or not _close(controller.accuracy, 0.685):
		_fail("SG550 spread must use pre-shot accuracy 0.9, then recover accuracy to approximately 0.685.")
		return

	controller.set_starting_weapon("ak47")
	controller._rifle_shots_fired["ak47"] = 1
	controller._recoil_pitch = 0.0
	controller._recoil_yaw_degrees = 0.0
	controller._rifle_recoil_direction["ak47"] = 1
	player.velocity = Vector3(0.0000125, 0.0, 0.0)
	controller._apply_rifle_kickback()
	if not _close(rad_to_deg(controller._recoil_pitch), 1.5) or not _close(controller._recoil_yaw_degrees, 0.45):
		_fail("GoldSrc KickBack must select moving recoil for any non-zero horizontal velocity, even below the former 0.001-unit threshold.")
		return
	player.velocity = Vector3.ZERO
	controller._recoil_pitch = 0.0
	controller._recoil_yaw_degrees = 0.0

	controller._recoil_pitch = deg_to_rad(4.0)
	controller._recoil_yaw_degrees = 3.0
	controller._decay_recoil(0.1)
	if not _close(rad_to_deg(controller._recoil_pitch), 3.0) or not _close(controller._recoil_yaw_degrees, 2.25):
		_fail("GoldSrc punch decay must reduce vector magnitude by (10 + length × 0.5) × frame time while preserving direction.")
		return
	controller._recoil_pitch = deg_to_rad(1.0)
	controller._recoil_yaw_degrees = 0.0
	controller._decay_recoil(0.2)
	if not _close(controller._recoil_pitch, 0.0):
		_fail("GoldSrc punch decay must clamp the remaining recoil magnitude at zero.")
		return

	controller.set_starting_weapon("ak47")
	controller._rifle_shots_fired["ak47"] = 18
	controller.accuracy = 1.25
	controller._m_b_delay_fire = true
	controller._decrease_rifle_shots(controller._now() + 10.0)
	if int(controller._rifle_shots_fired["ak47"]) != 18:
		_fail("GoldSrc shot count must not decay while primary attack is held.")
		return
	var release_time := controller._now()
	controller.release_primary_attack()
	if controller._m_b_delay_fire or int(controller._rifle_shots_fired["ak47"]) != 15 or controller._shots_decrease_at - release_time < 0.399:
		_fail("Releasing primary attack must cap the shot count at 15 and start the 0.4-second recovery delay.")
		return
	var first_decrease := controller._shots_decrease_at
	controller._decrease_rifle_shots(first_decrease - 0.001)
	if int(controller._rifle_shots_fired["ak47"]) != 15:
		_fail("GoldSrc shot count decreased before the 0.4-second release delay.")
		return
	controller._decrease_rifle_shots(first_decrease + 0.001)
	if int(controller._rifle_shots_fired["ak47"]) != 14 or not _close(controller.accuracy, 1.25):
		_fail("GoldSrc must decrease one shot every 0.0225 seconds without rewriting cached accuracy on each decrement.")
		return
	var second_decrease := controller._shots_decrease_at
	controller._decrease_rifle_shots(second_decrease + 0.001)
	if int(controller._rifle_shots_fired["ak47"]) != 13:
		_fail("GoldSrc shot-count decay interval does not match 0.0225 seconds.")
		return
	controller._rifle_shots_fired["ak47"] = 1
	controller.accuracy = 1.25
	controller._shots_decrease_at = controller._now() - 0.1
	controller._decrease_rifle_shots(controller._now())
	if int(controller._rifle_shots_fired["ak47"]) != 0 or not _close(controller.accuracy, 1.25):
		_fail("Vanilla CS must retain cached m_flAccuracy after m_iShotsFired reaches zero.")
		return
	controller.set_starting_weapon("ak47")
	controller.accuracy = 1.25
	controller.next_fire_time = controller._now() - 1.0
	if not controller.try_fire():
		_fail("Post-idle AK-47 first-shot accuracy test could not fire.")
		return
	if not _close(controller._last_shot_spread, 0.0275 * 1.25) or not _close(controller.accuracy, 0.355):
		_fail("Vanilla AK-47 must use cached accuracy for the first shot after idle, then recalculate m_flAccuracy inside AK47Fire.")

	controller.set_starting_weapon("g3sg1")
	if not _close(controller.accuracy, 0.2):
		_fail("G3SG1 deploy must start with the original 0.2 accuracy value.")
		return
	controller.next_fire_time = controller._now() - 1.0
	if not controller.try_fire():
		_fail("G3SG1 first-shot accuracy-order test could not fire.")
		return
	if not _close(controller._last_shot_spread, 0.055 * (1.0 - 0.2) + 0.025) or not _close(controller.accuracy, 0.98):
		_fail("G3SG1 first shot must use deploy accuracy 0.2, then update m_flAccuracy to 0.98 inside G3SG1Fire.")
		return
	controller.accuracy = 0.98
	var g3_fire_time := controller._now()
	controller.last_fire_time = g3_fire_time - 0.1
	controller._last_fire_times["g3sg1"] = controller.last_fire_time
	controller.next_fire_time = g3_fire_time - 1.0
	if not controller.try_fire():
		_fail("G3SG1 recovered-accuracy test could not fire.")
		return
	if not _close(controller._last_shot_spread, 0.055 * (1.0 - 0.98) + 0.025) or not _close(controller.accuracy, 0.58):
		_fail("G3SG1 must use pre-shot accuracy for spread and apply the 0.55 + elapsed × 0.3 recovery afterward.")
		return

	controller.set_starting_weapon("usp")
	controller.owned_weapons = ["usp", "glock18"]
	var stored_usp_fire_time := controller._now() - 0.1
	controller._last_fire_times["usp"] = stored_usp_fire_time
	if not controller.switch_weapon("glock18"):
		_fail("Per-weapon last-fire test could not switch to Glock-18.")
		return
	controller.action_lock_until = 0.0
	if not controller.switch_weapon("usp") or not _close(controller.last_fire_time, stored_usp_fire_time):
		_fail("Each weapon instance must retain its own last-fire timestamp across holster/deploy.")
		return

	for reload_weapon in ["ak47", "m4a1", "galil", "famas", "aug", "sg552"]:
		controller.set_starting_weapon(reload_weapon)
		controller.magazine[reload_weapon] = 10
		controller.reserve[reload_weapon] = 20
		controller._rifle_shots_fired[reload_weapon] = 4
		controller._m_b_delay_fire = true
		controller.accuracy = 1.25
		var reload_last_fire := controller._now() - 0.2
		controller.last_fire_time = reload_last_fire
		controller._last_fire_times[reload_weapon] = reload_last_fire
		if not controller.try_reload():
			_fail("%s reload source-state test could not start a reload." % reload_weapon)
			return
		var expected_reload_accuracy := 0.0 if reload_weapon in ["famas", "aug"] else 0.2
		if int(controller._rifle_shots_fired[reload_weapon]) != 0 or controller._m_b_delay_fire or not _close(controller.accuracy, expected_reload_accuracy) or not _close(controller.last_fire_time, reload_last_fire):
			_fail("%s reload must reset its source shot counter, delay flag and exact m_flAccuracy while preserving m_flLastFire." % reload_weapon)
			return

	controller.set_starting_weapon("usp")
	controller.magazine["usp"] = 6
	controller.reserve["usp"] = 12
	controller.accuracy = 0.7
	var usp_reload_last_fire := controller._now() - 0.2
	controller.last_fire_time = usp_reload_last_fire
	controller._last_fire_times["usp"] = usp_reload_last_fire
	if not controller.try_reload() or not _close(controller.accuracy, 0.92) or not _close(controller.last_fire_time, usp_reload_last_fire):
		_fail("USP reload must restore base accuracy while preserving its last-fire timestamp.")
		return

	controller.set_starting_weapon("glock18")
	controller.magazine["glock18"] = 10
	controller.reserve["glock18"] = 20
	controller.accuracy = 0.7
	var glock_reload_last_fire := controller._now() - 0.2
	controller.last_fire_time = glock_reload_last_fire
	controller._last_fire_times["glock18"] = glock_reload_last_fire
	if not controller.try_reload() or not _close(controller.accuracy, 0.9) or not _close(controller.last_fire_time, glock_reload_last_fire):
		_fail("Glock-18 reload must restore base accuracy while preserving its last-fire timestamp.")
		return

	controller.set_starting_weapon("g3sg1")
	controller.magazine["g3sg1"] = 10
	controller.reserve["g3sg1"] = 20
	controller.accuracy = 0.8
	var g3_reload_last_fire := controller._now() - 0.2
	controller.last_fire_time = g3_reload_last_fire
	controller._last_fire_times["g3sg1"] = g3_reload_last_fire
	if not controller.try_reload() or not _close(controller.accuracy, 0.2) or not _close(controller.last_fire_time, g3_reload_last_fire):
		_fail("G3SG1 reload must restore 0.2 accuracy while preserving its last-fire timestamp.")
		return

	controller.set_starting_weapon("sg550")
	controller.magazine["sg550"] = 10
	controller.reserve["sg550"] = 20
	controller.accuracy = 0.7
	var sg550_reload_last_fire := controller._now() - 0.2
	controller.last_fire_time = sg550_reload_last_fire
	controller._last_fire_times["sg550"] = sg550_reload_last_fire
	if not controller.try_reload() or not _close(controller.accuracy, 0.7) or not _close(controller.last_fire_time, sg550_reload_last_fire):
		_fail("SG550 reload must preserve its current accuracy and last-fire timestamp.")
		return

	for scope_weapon in ["awp", "scout", "g3sg1", "sg550", "aug", "sg552"]:
		controller.set_starting_weapon(scope_weapon)
		controller.magazine[scope_weapon] = 5
		controller.reserve[scope_weapon] = 20
		controller._scope_level = 1
		controller._scope_enabled = true
		controller._scope_resume_at = controller._now() + 0.1
		controller._scope_resume_fov = 40.0
		controller._camera.fov = 40.0
		controller._player.game_speed_scale = 0.1
		if not controller.try_reload():
			_fail("%s reload scope-cancel test could not start a reload." % scope_weapon)
			return
		var expected_unscoped_speed := float(CS16WeaponController.WEAPONS[scope_weapon].max_speed) / 320.0
		if controller._scope_enabled or controller._scope_level != 0 or controller._scope_resume_at >= 0.0 or controller._scope_resume_fov != 0.0 or not _close(controller._camera.fov, controller._default_camera_fov) or not _close(controller._player.game_speed_scale, expected_unscoped_speed):
			_fail("%s reload must cancel active and pending scope state and restore unscoped movement speed." % scope_weapon)
			return

	controller.set_starting_weapon("glock18")
	controller.burst_mode = true
	var glock_started := controller._now()
	if not controller.try_fire():
		_fail("Glock18 burst test could not fire its first shot.")
		return
	if controller.burst_shots_remaining != 2 or not _close(controller.next_fire_time - controller.last_fire_time, 0.5) or not _close(controller.burst_next_shot_at - controller.last_fire_time, 0.1):
		_fail("Glock18 burst cadence or cycle delay does not match GoldSrc.")
		return
	if not _close(controller._last_shot_spread, 0.03):
		_fail("Glock-18 first burst shot spread does not match the original 0.3 × (1 - accuracy) formula.")
		return
	movement_state.on_floor = false
	controller.burst_next_shot_at = controller._now() - 1.0
	controller._process(0.016)
	if not _close(controller._last_shot_spread, 0.05):
		_fail("Glock-18 burst follow-up shots must use FireRemaining's fixed 0.05 spread.")
		return
	movement_state.on_floor = true

	controller.set_starting_weapon("famas")
	controller.burst_mode = true
	if not controller.try_fire():
		_fail("FAMAS burst test could not fire its first shot.")
		return
	if controller.burst_shots_remaining != 2 or not _close(controller.next_fire_time - controller.last_fire_time, 0.55) or not _close(controller.burst_next_shot_at - controller.last_fire_time, 0.1):
		_fail("FAMAS burst cadence or cycle delay does not match GoldSrc.")
		return
	if not _close(controller._last_shot_spread, 0.004):
		_fail("FAMAS first burst shot spread does not match the original 0.02 × accuracy formula.")
		return
	movement_state.on_floor = false
	controller.burst_next_shot_at = controller._now() - 1.0
	controller._process(0.016)
	if not _close(controller._last_shot_spread, 0.004):
		_fail("FAMAS burst follow-up shots must reuse the first shot's stored spread.")
		return
	movement_state.on_floor = true

	controller.set_starting_weapon("g3sg1")
	if not _close(controller.accuracy, 0.2):
		_fail("G3SG1 deploy accuracy does not match the original 0.2 value.")
		return
	if not controller.try_fire() or not _close(controller.accuracy, 0.98):
		_fail("G3SG1 first shot did not use the original 0.98 accuracy.")
		return

	controller.set_starting_weapon("awp")
	controller._scope_level = 1
	controller._scope_enabled = true
	controller._camera.fov = 40.0
	var scope_start := controller._now()
	controller._begin_scope_resume(scope_start)
	if controller._scope_enabled or not _close(controller._camera.fov, controller._default_camera_fov) or not _close(controller._player.game_speed_scale, float(CS16WeaponController.WEAPONS.awp.max_speed) / 320.0):
		_fail("Scoped AWP did not temporarily return to default FOV/speed after firing.")
		return
	controller._scope_resume_at = controller._now() - 0.01
	controller._process(0.016)
	if not controller._scope_enabled or not _close(controller._camera.fov, 40.0) or not _close(controller._player.game_speed_scale, float(CS16WeaponController.WEAPONS.awp.max_speed_scoped) / 320.0):
		_fail("AWP did not resume its previous zoom level after its original fire delay.")
		return

	var weapon_audio := controller.get_node_or_null("WeaponAudioController") as CS16WeaponAudio
	if weapon_audio == null or weapon_audio._reload_event_schedules.size() != 12:
		_fail("Weapon audio component must load the original MDL reload manifest for all 12 supported weapons.")
		return
	for reload_weapon_name in weapon_audio._reload_event_schedules:
		var weapon_reload_data: Dictionary = weapon_audio._reload_event_schedules[reload_weapon_name]
		var sequence_data: Dictionary = weapon_reload_data.get("sequences", {})
		if sequence_data.is_empty():
			_fail("%s has no original reload sequence events." % reload_weapon_name)
			return
		for sequence_name in sequence_data:
			var sequence: Dictionary = sequence_data[sequence_name]
			var events: Array = sequence.get("events", [])
			if events.is_empty():
				_fail("%s/%s has no original reload sound events." % [reload_weapon_name, sequence_name])
				return
			var previous_event_time := -1.0
			for event in events:
				var event_time := float(event.get("time", -1.0))
				var sound_path := "res://sound/weapons/" + String(event.get("sound", ""))
				if int(event.get("event", 0)) != 5004 or int(event.get("type", -1)) != 0 or event_time <= previous_event_time or event_time > float(sequence.duration) or not ResourceLoader.exists(sound_path):
					_fail("Invalid original reload event %s/%s at %.6f (%s)." % [reload_weapon_name, sequence_name, event_time, sound_path])
					return
				previous_event_time = event_time
	weapon_audio.schedule_reload_audio_events("ak47", "reload", controller._now())
	if weapon_audio._reload_event_schedule.size() != 2 or not _close(float(weapon_audio._reload_event_schedule[0].time), 13.0 / 37.0) or not _close(float(weapon_audio._reload_event_schedule[1].time), 57.0 / 37.0):
		_fail("AK-47 reload audio schedule does not preserve original MDL event frames.")
		return
	weapon_audio.schedule_reload_audio_events("glock18", "reload2", controller._now())
	if weapon_audio._reload_event_schedule.size() != 3 or not _close(float(weapon_audio._reload_event_schedule[0].time), 11.0 / 30.0) or not _close(float(weapon_audio._reload_event_schedule[2].time), 43.0 / 30.0):
		_fail("Glock-18 reload2 audio schedule does not preserve its alternate original MDL sequence.")
		return
	weapon_audio.cancel_reload_audio_events()
	if not _audit_auto_rifle_spread_matrix(controller, player, movement_state):
		return

	player.queue_free()
	await process_frame
	print("CS16 weapon balance audit passed: 12 GoldSrc weapons, recoil/shot decay, per-weapon timing, source reload accuracy/scope behavior, MDL reload event timing and burst spread are verified.")
	quit(0)


func _audit_auto_rifle_spread_matrix(controller: CS16WeaponController, player: CharacterBody3D, movement_state: Variant) -> bool:
	# Regress every automatic rifle's standing, moving, airborne and crouched spread.
	# Expected values are evaluated from the pinned ReGameDLL weapon formulas.
	var expected := {
		"ak47": [0.022, 0.096, 0.36, 0.022],
		"m4a1": [0.016, 0.091, 0.355, 0.016],
		"galil": [0.03, 0.096, 0.28, 0.03],
		"famas": [0.026, 0.096, 0.28, 0.026],
		"aug": [0.016, 0.091, 0.355, 0.016],
		"sg552": [0.016, 0.095, 0.395, 0.016],
	}
	controller.accuracy = 0.8
	controller.silenced = false
	controller.burst_mode = false
	controller._scope_enabled = false
	movement_state.on_floor = true
	movement_state.is_crouched = false
	player.velocity = Vector3.ZERO
	for weapon_name in expected:
		controller.current_weapon = weapon_name
		var values: Array = expected[weapon_name]
		if not _close(controller._calculate_spread(), float(values[0])):
			_fail("%s standing spread differs from the GoldSrc reference." % weapon_name)
			return false
		player.velocity = Vector3(3.6, 0.0, 0.0)
		if not _close(controller._calculate_spread(), float(values[1])):
			_fail("%s moving spread differs from the GoldSrc reference above 140 Units/s." % weapon_name)
			return false
		player.velocity = Vector3.ZERO
		movement_state.on_floor = false
		if not _close(controller._calculate_spread(), float(values[2])):
			_fail("%s airborne spread differs from the GoldSrc reference." % weapon_name)
			return false
		movement_state.on_floor = true
		movement_state.is_crouched = true
		if not _close(controller._calculate_spread(), float(values[3])):
			_fail("%s crouched spread differs from the GoldSrc reference." % weapon_name)
			return false
		movement_state.is_crouched = false
	movement_state.on_floor = true
	player.velocity = Vector3.ZERO
	return true


func _close(actual: float, expected: float) -> bool:
	return absf(actual - expected) <= 0.0001


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
