extends SceneTree
## Regression audit for CS 1.6 burst modes, weapon-specific zoom and scope resume.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const TEST_WEAPONS := ["glock18", "famas", "aug", "sg552", "awp", "scout", "g3sg1", "sg550"]


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var player := PLAYER_SCENE.instantiate() as CharacterBody3D
	if player == null:
		_fail("Could not instantiate the live player scene.")
		return
	get_root().add_child(player)
	player.set_physics_process(false)
	for _frame in range(4):
		await physics_frame

	var controller := player.get_node_or_null("WeaponController") as CS16WeaponController
	var camera := player.get_node_or_null("Camera3D") as Camera3D
	var viewmodel := player.get_node_or_null("Camera3D/ViewModel") as CS16ViewModel
	if controller == null or camera == null or viewmodel == null:
		_fail("Live weapon controller, camera or first-person viewmodel is missing.")
		return
	controller.set_process(false)
	var player_state: Variant = player.get("state")
	if player_state != null:
		player_state.on_floor = true
	player.velocity = Vector3.ZERO

	controller.owned_weapons.clear()
	for weapon_name in TEST_WEAPONS:
		controller.owned_weapons.append(weapon_name)

	if not _audit_glock(controller, viewmodel):
		return
	if not _audit_famas(controller, viewmodel):
		return
	if not _audit_persistent_scope(controller, camera, "aug", [55.0]):
		return
	if not _audit_persistent_scope(controller, camera, "sg552", [55.0]):
		return
	if not _audit_temporary_scope(controller, camera, "awp", [40.0, 10.0], 10.0, 1.45):
		return
	if not _audit_temporary_scope(controller, camera, "scout", [40.0, 15.0], 15.0, 1.25):
		return
	if not _audit_persistent_scope(controller, camera, "g3sg1", [40.0, 15.0]):
		return
	if not _audit_persistent_scope(controller, camera, "sg550", [40.0, 15.0]):
		return
	var live_frame_cap_audit_passed: bool = await _audit_live_frame_caps(controller, camera, viewmodel)
	if not live_frame_cap_audit_passed:
		return

	print("CS16 weapon mode audit passed: Glock single/burst clips, FAMAS three-round timing and animation, AUG/SG552 55-degree optics, AWP/Scout temporary scope resume, G3SG1/SG550 persistent scope and reload cancellation.")
	player.queue_free()
	await process_frame
	quit(0)


func _audit_glock(controller: CS16WeaponController, viewmodel: CS16ViewModel) -> bool:
	if not _equip(controller, "glock18"):
		_fail("Could not equip Glock-18.")
		return false
	if not controller.try_fire():
		_fail("Glock-18 refused a valid semi-automatic shot.")
		return false
	if viewmodel.get_current_animation_name() != "shoot3":
		_fail("Glock-18 semi-auto must use the single-shot shoot3 sequence, not a three-round burst clip.")
		return false
	if controller.get_magazine() != 19:
		_fail("Glock-18 semi-auto did not consume exactly one round.")
		return false

	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	if not controller.try_secondary() or not controller.burst_mode:
		_fail("Glock-18 secondary attack did not enable burst mode.")
		return false
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	var burst_started_at := controller._now()
	if not controller.try_fire():
		_fail("Glock-18 refused a valid burst trigger.")
		return false
	var burst_animation := viewmodel.get_current_animation_name()
	if burst_animation not in ["shoot", "shoot2"]:
		_fail("Glock-18 burst mode must use one of the original three-shot shoot/shoot2 sequences.")
		return false
	if not _near(controller.burst_next_shot_at - burst_started_at, 0.1, 0.03):
		_fail("Glock-18 first burst continuation must be scheduled 0.1 seconds after the trigger.")
		return false
	controller.burst_next_shot_at = controller._now() - 1.0
	controller._process(0.0)
	if controller.get_magazine() != 16 or controller.burst_shots_remaining != 0:
		_fail("Glock-18 burst did not consume exactly three rounds and finish its queue.")
		return false
	if viewmodel.get_current_animation_name() != burst_animation:
		_fail("Glock-18 burst follow-up rounds interrupted the original three-shot animation.")
		return false
	return true


func _audit_famas(controller: CS16WeaponController, viewmodel: CS16ViewModel) -> bool:
	if not _equip(controller, "famas"):
		_fail("Could not equip FAMAS.")
		return false
	if not controller.try_secondary() or not controller.burst_mode:
		_fail("FAMAS secondary attack did not enable three-round burst mode.")
		return false
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	var burst_started_at := controller._now()
	if not controller.try_fire():
		_fail("FAMAS refused a valid burst trigger.")
		return false
	if controller.burst_shots_remaining != 2:
		_fail("FAMAS burst did not queue exactly two continuation shots after the first round.")
		return false
	if not _near(controller.burst_next_shot_at - burst_started_at, 0.05, 0.03):
		_fail("FAMAS first continuation shot must be scheduled 0.05 seconds after the trigger.")
		return false
	if not _near(controller.next_fire_time - burst_started_at, 0.55, 0.03):
		_fail("FAMAS burst cycle cooldown must be 0.55 seconds.")
		return false
	if viewmodel.get_current_animation_name() not in ["shoot1", "shoot2", "shoot3"]:
		_fail("FAMAS burst did not play an original firing sequence.")
		return false
	var animation_variant_count := viewmodel._shot_variant_index
	controller.burst_next_shot_at = controller._now() - 1.0
	controller._process(0.0)
	if controller.get_magazine() != 22 or controller.burst_shots_remaining != 0:
		_fail("FAMAS burst did not consume exactly three rounds and finish its queue.")
		return false
	if viewmodel._shot_variant_index != animation_variant_count + 2:
		_fail("FAMAS follow-up rounds did not each trigger their own original firing animation.")
		return false

	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	if not controller.try_secondary() or controller.burst_mode:
		_fail("FAMAS secondary attack did not return to full-auto mode.")
		return false
	controller.magazine["famas"] = 25
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	controller.set_primary_attack_held(true)
	controller._process(0.0)
	controller.set_primary_attack_held(false)
	if controller.get_magazine() != 24 or controller.burst_shots_remaining != 0:
		_fail("FAMAS full-auto mode did not fire one round per automatic trigger interval.")
		return false
	return true


func _audit_persistent_scope(
	controller: CS16WeaponController,
	camera: Camera3D,
	weapon_name: String,
	zoom_levels: Array
) -> bool:
	if not _equip(controller, weapon_name):
		_fail("Could not equip " + weapon_name + ".")
		return false
	for expected_fov in zoom_levels:
		controller.action_lock_until = 0.0
		controller.next_fire_time = 0.0
		if not controller.try_secondary() or not _near(camera.fov, float(expected_fov), 0.01):
			_fail(weapon_name + " did not enter its original zoom level " + str(expected_fov) + ".")
			return false
	var weapon_stats := controller.get_weapon_stats(weapon_name)
	var expected_fire_interval := float(weapon_stats.get("scoped_fire_interval", weapon_stats.fire_interval))
	var shot_started_at := controller._now()
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	if not controller.try_fire():
		_fail(weapon_name + " refused a valid scoped shot.")
		return false
	if not _near(controller.next_fire_time - shot_started_at, expected_fire_interval, 0.03):
		_fail(weapon_name + " scoped fire interval does not match its original weapon timing.")
		return false
	if not _near(camera.fov, float(zoom_levels[-1]), 0.01):
		_fail(weapon_name + " incorrectly exited its scope after firing.")
		return false
	if controller._scope_resume_at >= 0.0 or not controller._scope_overlay.visible:
		_fail(weapon_name + " must keep its scope overlay active while firing.")
		return false

	controller.magazine[weapon_name] = int(weapon_stats.magazine_size) - 1
	controller.reserve[weapon_name] = int(weapon_stats.starting_reserve)
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	if not controller.try_reload():
		_fail(weapon_name + " refused a valid manual reload.")
		return false
	if controller._scope_enabled or not _near(camera.fov, controller._default_camera_fov, 0.01) or controller._scope_overlay.visible:
		_fail(weapon_name + " manual reload did not cancel its scope.")
		return false
	controller.reload_finishes_at = -1.0
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	return true


func _audit_temporary_scope(
	controller: CS16WeaponController,
	camera: Camera3D,
	weapon_name: String,
	zoom_levels: Array,
	resume_fov: float,
	resume_delay: float
) -> bool:
	if not _equip(controller, weapon_name):
		_fail("Could not equip " + weapon_name + ".")
		return false
	for expected_fov in zoom_levels:
		controller.action_lock_until = 0.0
		controller.next_fire_time = 0.0
		if not controller.try_secondary() or not _near(camera.fov, float(expected_fov), 0.01):
			_fail(weapon_name + " did not enter its original zoom level " + str(expected_fov) + ".")
			return false
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	if not controller.try_fire():
		_fail(weapon_name + " refused a valid scoped shot.")
		return false
	if not _near(camera.fov, controller._default_camera_fov, 0.01):
		_fail(weapon_name + " did not temporarily exit its scope after firing.")
		return false
	if controller._scope_overlay.visible:
		_fail(weapon_name + " kept its scope overlay visible while temporarily unzoomed.")
		return false
	if not _near(controller._scope_resume_at - controller._now(), resume_delay, 0.05):
		_fail(weapon_name + " scope did not resume at the end of its original primary cooldown.")
		return false

	controller._scope_resume_at = 0.0
	controller._process(0.0)
	if not _near(camera.fov, resume_fov, 0.01) or not controller._scope_overlay.visible:
		_fail(weapon_name + " did not restore its previous zoom level and scope overlay.")
		return false
	if controller._scope_resume_at >= 0.0:
		_fail(weapon_name + " retained a stale scope-resume timer.")
		return false

	var stats := controller.get_weapon_stats(weapon_name)
	controller.magazine[weapon_name] = int(stats.magazine_size) - 1
	controller.reserve[weapon_name] = int(stats.starting_reserve)
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	if not controller.try_reload():
		_fail(weapon_name + " refused a valid manual reload after scope resume.")
		return false
	if controller._scope_enabled or not _near(camera.fov, controller._default_camera_fov, 0.01) or controller._scope_overlay.visible:
		_fail(weapon_name + " manual reload did not cancel the resumed scope.")
		return false
	controller.reload_finishes_at = -1.0
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	return true


func _audit_live_frame_caps(
	controller: CS16WeaponController,
	camera: Camera3D,
	viewmodel: CS16ViewModel
) -> bool:
	# Freeze the viewmodel animation player so weapon logic is proven independent
	# of animation completion while the real Godot process loop runs at both caps.
	var animation_player := viewmodel.animation_player
	if animation_player == null:
		_fail("Live FPS audit could not access the viewmodel AnimationPlayer.")
		return false
	var original_max_fps := Engine.max_fps
	var original_animation_speed := animation_player.speed_scale
	animation_player.speed_scale = 0.0
	var failure_message := ""

	for fps_cap in [165, 0]:
		Engine.max_fps = fps_cap
		for weapon_name in ["glock18", "famas"]:
			if not _equip(controller, weapon_name):
				failure_message = "Could not equip " + weapon_name + " for the live FPS-cap burst test."
				break
			if not controller.try_secondary() or not controller.burst_mode:
				failure_message = weapon_name + " could not enter burst mode for the live FPS-cap test."
				break
			controller.action_lock_until = 0.0
			controller.next_fire_time = 0.0
			var magazine_before := controller.get_magazine()
			controller.set_process(true)
			var started_at_usec := Time.get_ticks_usec()
			if not controller.try_fire():
				controller.set_process(false)
				failure_message = weapon_name + " refused a burst trigger at max_fps=" + str(fps_cap) + "."
				break
			var frame_count := 0
			while controller.burst_shots_remaining > 0 and Time.get_ticks_usec() - started_at_usec < 1_000_000:
				await process_frame
				frame_count += 1
			controller.set_process(false)
			var elapsed_usec := maxi(Time.get_ticks_usec() - started_at_usec, 1)
			var observed_fps := float(frame_count) * 1_000_000.0 / float(elapsed_usec)
			print("CS16 live burst FPS audit: weapon=", weapon_name, " max_fps=", fps_cap, " observed_process_fps=", snappedf(observed_fps, 1.0))
			if controller.get_magazine() != magazine_before - 3 or controller.burst_shots_remaining != 0:
				failure_message = weapon_name + " did not complete exactly three rounds with its viewmodel animation frozen at max_fps=" + str(fps_cap) + "."
				break
		if not failure_message.is_empty():
			break

		for weapon_name in ["awp", "scout"]:
			if not _equip(controller, weapon_name):
				failure_message = "Could not equip " + weapon_name + " for the live scope-resume test."
				break
			var zoom_levels: Array
			var expected_resume_fov: float
			if weapon_name == "awp":
				zoom_levels = [40.0, 10.0]
				expected_resume_fov = 10.0
			else:
				zoom_levels = [40.0, 15.0]
				expected_resume_fov = 15.0
			for expected_fov in zoom_levels:
				controller.action_lock_until = 0.0
				controller.next_fire_time = 0.0
				if not controller.try_secondary() or not _near(camera.fov, float(expected_fov), 0.01):
					failure_message = weapon_name + " failed to enter its original zoom level in the live FPS-cap test."
					break
			if not failure_message.is_empty():
				break
			controller.action_lock_until = 0.0
			controller.next_fire_time = 0.0
			controller.set_process(true)
			var scope_started_at_usec := Time.get_ticks_usec()
			if not controller.try_fire():
				controller.set_process(false)
				failure_message = weapon_name + " refused a scoped shot in the live FPS-cap test."
				break
			var scope_frame_count := 0
			while controller._scope_resume_at >= 0.0 and Time.get_ticks_usec() - scope_started_at_usec < 2_500_000:
				await process_frame
				scope_frame_count += 1
			controller.set_process(false)
			var scope_elapsed_usec := maxi(Time.get_ticks_usec() - scope_started_at_usec, 1)
			var scope_observed_fps := float(scope_frame_count) * 1_000_000.0 / float(scope_elapsed_usec)
			print("CS16 live scope FPS audit: weapon=", weapon_name, " max_fps=", fps_cap, " observed_process_fps=", snappedf(scope_observed_fps, 1.0))
			if controller._scope_resume_at >= 0.0 or not _near(camera.fov, expected_resume_fov, 0.01) or not controller._scope_overlay.visible:
				failure_message = weapon_name + " did not restore its previous scope level while its animation was frozen at max_fps=" + str(fps_cap) + "."
				break
		if not failure_message.is_empty():
			break

	Engine.max_fps = original_max_fps
	animation_player.speed_scale = original_animation_speed
	controller.set_process(false)
	if not failure_message.is_empty():
		_fail(failure_message)
		return false
	return true


func _equip(controller: CS16WeaponController, weapon_name: String) -> bool:
	controller.set_primary_attack_held(false)
	controller.burst_shots_remaining = 0
	controller.burst_next_shot_at = 0.0
	controller.reload_finishes_at = -1.0
	controller._shotgun_reload_stage = ""
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	if controller.current_weapon != weapon_name and not controller.switch_weapon(weapon_name):
		return false
	controller.set_primary_attack_held(false)
	controller.burst_mode = false
	controller._scope_enabled = false
	controller._scope_level = 0
	controller._scope_resume_at = -1.0
	controller._scope_resume_fov = 0.0
	controller._camera.fov = controller._default_camera_fov
	controller._update_scope_overlay()
	var stats := controller.get_weapon_stats(weapon_name)
	controller.magazine[weapon_name] = int(stats.magazine_size)
	controller.reserve[weapon_name] = int(stats.starting_reserve)
	controller.accuracy = float(stats.accuracy_start)
	controller._last_fire_times[weapon_name] = -1.0
	if controller._rifle_shots_fired.has(weapon_name):
		controller._rifle_shots_fired[weapon_name] = 0
	controller._m_b_delay_fire = false
	controller._shots_decrease_at = 0.0
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	return true


func _near(a: float, b: float, tolerance: float = 0.001) -> bool:
	return absf(a - b) <= tolerance


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
