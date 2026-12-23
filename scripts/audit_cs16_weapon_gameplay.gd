extends SceneTree
## Headless integration audit for live USP/Glock-18 gameplay, ammo, reload and damage.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const DAMAGEABLE_SCRIPT := preload("res://scripts/cs16_damageable.gd")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var player := PLAYER_SCENE.instantiate() as CharacterBody3D
	if player == null:
		_fail("Could not instantiate the live player scene.")
		return
	player.position = Vector3.ZERO
	player.rotation = Vector3.ZERO
	get_root().add_child(player)

	var target := StaticBody3D.new()
	target.name = "WeaponAuditTarget"
	target.position = Vector3(0.0, 1.325, -10.0)
	target.collision_layer = 2
	target.collision_mask = 0
	var target_shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.4
	target_shape.shape = sphere
	target.add_child(target_shape)
	var damageable := Node.new()
	damageable.name = "CS16Damageable"
	damageable.set_script(DAMAGEABLE_SCRIPT)
	target.add_child(damageable)
	get_root().add_child(target)

	for _frame in range(4):
		await physics_frame
	var movement_state: Variant = player.get("state")
	movement_state.on_floor = true
	player.velocity = Vector3.ZERO

	var controller := player.get_node_or_null("WeaponController") as CS16WeaponController
	var viewmodel := player.get_node_or_null("Camera3D/ViewModel") as CS16ViewModel
	if controller == null or viewmodel == null:
		_fail("Player weapon controller or viewmodel is missing.")
		return
	if controller.current_weapon != "usp" or controller.get_magazine() != 12 or controller.get_reserve() != 24:
		_fail("USP starting weapon state must be 12/24.")
		return
	var audit_ray := PhysicsRayQueryParameters3D.create(
		player.get_node("Camera3D").global_position,
		player.get_node("Camera3D").global_position + Vector3(0.0, 0.0, -20.0),
		3, [player.get_rid()]
	)
	print("Weapon audit target=", target.global_position, " camera=", player.get_node("Camera3D").global_position,
		" direct_ray=", player.get_world_3d().direct_space_state.intersect_ray(audit_ray))

	if not controller.try_fire():
		_fail("USP refused its first valid shot.")
		return
	if controller.get_magazine() != 11:
		_fail("USP shot did not consume exactly one round.")
		return
	if controller.get_recoil_pitch() <= 0.0 or absf(float(player.get("pitch"))) > 0.001:
		_fail("Weapon recoil must affect camera separately from permanent mouse aim.")
		return
	controller.call("_process", 1.0)
	if controller.get_recoil_pitch() > 0.001:
		_fail("Weapon recoil did not recover toward the original aim.")
		return
	if float(damageable.get("health")) >= 100.0:
		_fail("USP hitscan did not damage the test target.")
		return
	if controller.get_magazine() + controller.get_reserve() != 35:
		_fail("USP ammunition accounting changed unexpectedly.")
		return

	# Complete the reload deterministically without sleeping through the full animation time.
	controller.set("next_fire_time", 0.0)
	if not controller.try_reload():
		_fail("USP reload did not start with reserve ammunition.")
		return
	controller.set("reload_finishes_at", 0.0)
	controller.call("_process", 0.0)
	if controller.get_magazine() != 12 or controller.get_reserve() != 23:
		_fail("USP reload did not transfer one round from reserve.")
		return

	if not controller.switch_weapon("glock18"):
		_fail("Could not switch to Glock-18.")
		return
	if controller.get_magazine() != 20 or controller.get_reserve() != 40:
		_fail("Glock-18 starting ammunition must be 20/40.")
		return
	controller.set("action_lock_until", 0.0)
	controller.set("next_fire_time", 0.0)
	if not controller.try_secondary() or not controller.burst_mode:
		_fail("Glock-18 secondary fire did not enable three-round burst mode.")
		return

	# First burst shot is immediate; drive the two queued rounds directly.
	controller.set("action_lock_until", 0.0)
	controller.set("next_fire_time", 0.0)
	if not controller.try_fire():
		_fail("Glock-18 refused a valid burst trigger.")
		return
	controller.set("burst_next_shot_at", 0.0)
	controller.call("_process", 0.0)
	controller.set("burst_next_shot_at", 0.0)
	controller.call("_process", 0.0)
	if controller.get_magazine() != 17:
		_fail("Glock-18 burst did not consume exactly three rounds.")
		return

	if not controller.switch_weapon("usp"):
		_fail("Could not switch back to USP.")
		return
	controller.set("action_lock_until", 0.0)
	controller.set("next_fire_time", 0.0)
	if not controller.try_secondary() or not controller.silenced:
		_fail("USP secondary fire did not toggle the silencer.")
		return

	print("CS16 pistol gameplay audit passed: USP/Glock state, hitscan damage, magazine accounting, reload transfer, weapon switching, Glock burst and USP silencer toggle.")
	player.queue_free()
	target.queue_free()
	await process_frame
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
