extends SceneTree
## Verifies original v_knife animations, slot 3, slash/stab raycasts and damage.

const PLAYER_SCENE := preload("res://scenes/player.tscn")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var player := PLAYER_SCENE.instantiate() as CharacterBody3D
	if player == null:
		_fail("Could not instantiate the CS16 player for knife testing.")
		return
	root.add_child(player)
	await process_frame
	player.visible = true
	player.set_physics_process(false)
	var camera := player.get_node("Camera3D") as Camera3D
	var controller := player.get_node("WeaponController") as CS16WeaponController
	var viewmodel := player.get_node("Camera3D/ViewModel") as CS16ViewModel
	if camera == null or controller == null or viewmodel == null:
		_fail("Player camera, weapon controller or viewmodel is missing.")
		return
	camera.make_current()
	if not controller.set_starting_weapon("usp"):
		_fail("Could not initialize a firearm before knife selection.")
		return
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	if not controller.switch_to_slot(3) or controller.current_weapon != "knife" or viewmodel.weapon_name != "knife":
		_fail("Slot 3 did not equip the original knife viewmodel.")
		return

	var target := StaticBody3D.new()
	target.name = "KnifeAuditTarget"
	target.collision_layer = 1
	target.collision_mask = 1
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.4, 0.4, 0.4)
	collision.shape = shape
	target.add_child(collision)
	var target_damageable := CS16Damageable.new()
	target_damageable.name = "CS16Damageable"
	target.add_child(target_damageable)
	root.add_child(target)
	target.global_position = camera.global_position + Vector3(0.0, 0.0, -0.55)
	await physics_frame

	var before_slash := target_damageable.health
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	if not controller.try_fire():
		_fail("Primary knife slash was not accepted.")
		return
	await physics_frame
	if target_damageable.health >= before_slash:
		_fail("Primary knife slash did not damage the target in melee range.")
		return

	var before_stab := target_damageable.health
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	if not controller.try_secondary_fire():
		_fail("Secondary knife stab was not accepted.")
		return
	await physics_frame
	if target_damageable.health >= before_stab:
		_fail("Secondary knife stab did not damage the target in melee range.")
		return
	if not viewmodel.animation_player.has_animation("slash1") or not viewmodel.animation_player.has_animation("stab"):
		_fail("Original knife slash/stab animations are missing from the imported MDL.")

	player.queue_free()
	target.queue_free()
	await process_frame
	print("CS16 knife gameplay audit passed: original viewmodel, slot 3, slash/stab animations and melee damage.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
