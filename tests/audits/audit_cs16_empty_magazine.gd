extends SceneTree
## Verifies last-round firing and empty-magazine behavior against the original CS16 viewmodel sequences.

const PLAYER_SCENE := preload("res://scenes/player.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var player := PLAYER_SCENE.instantiate() as CharacterBody3D
	if player == null:
		_fail("Could not instantiate the live player for the empty-magazine audit.")
		return
	root.add_child(player)
	for _frame in range(3):
		await process_frame

	var controller := player.get_node_or_null("WeaponController") as CS16WeaponController
	var viewmodel := player.get_node_or_null("Camera3D/ViewModel") as CS16ViewModel
	if controller == null or viewmodel == null or not viewmodel.animation_ready:
		_fail("Live weapon controller or original viewmodel did not initialize.")
		return

	if not controller.set_starting_weapon("usp"):
		_fail("Could not prepare the original USP empty-magazine test.")
		return
	controller.magazine["usp"] = 1
	controller.set("next_fire_time", 0.0)
	controller.set("action_lock_until", 0.0)
	if not controller.try_fire():
		_fail("USP refused its final loaded round.")
		return
	if controller.get_magazine() != 0 or viewmodel.get_current_animation_name() not in ["shoot1_unsil", "shoot2_unsil", "shoot3_unsil"]:
		_fail("USP's final loaded round incorrectly played an empty-fire animation.")

		return
	viewmodel.call("_play_idle")
	controller.set("next_fire_time", 0.0)
	controller.set("action_lock_until", 0.0)
	var usp_idle := viewmodel.get_current_animation_name()
	if not controller.try_fire() or controller.get_magazine() != 0:
		_fail("USP empty click did not preserve the empty magazine state.")
		return
	if viewmodel.get_current_animation_name() != usp_idle:
		_fail("USP empty click incorrectly replayed a shot animation.")
		return

	if not controller.set_starting_weapon("glock18"):
		_fail("Could not prepare the original Glock-18 empty-magazine test.")
		return
	controller.magazine["glock18"] = 1
	controller.set("next_fire_time", 0.0)
	controller.set("action_lock_until", 0.0)
	if not controller.try_fire() or controller.get_magazine() != 0 or viewmodel.get_current_animation_name() != "shoot3":
		_fail("Glock-18 final loaded round did not play the normal shot animation.")
		return
	viewmodel.call("_play_idle")
	controller.set("next_fire_time", 0.0)
	controller.set("action_lock_until", 0.0)
	var glock_idle := viewmodel.get_current_animation_name()
	if not controller.try_fire() or viewmodel.get_current_animation_name() != glock_idle:
		_fail("Glock-18 empty click incorrectly replayed a shot animation.")
		return

	if not controller.set_starting_weapon("ak47"):
		_fail("Could not prepare the original AK-47 empty-magazine test.")
		return
	controller.magazine["ak47"] = 1
	controller.set("next_fire_time", 0.0)
	controller.set("action_lock_until", 0.0)
	if not controller.try_fire() or controller.get_magazine() != 0 or viewmodel.get_current_animation_name() not in ["shoot1", "shoot2", "shoot3"]:
		_fail("AK-47 final loaded round did not play a normal firing animation.")
		return
	viewmodel.call("_play_idle")
	var idle_animation := viewmodel.get_current_animation_name()
	controller.set("next_fire_time", 0.0)
	controller.set("action_lock_until", 0.0)
	if not controller.try_fire() or controller.get_magazine() != 0:
		_fail("AK-47 empty click did not preserve the empty magazine state.")
		return
	if viewmodel.get_current_animation_name() != idle_animation:
		_fail("AK-47 empty click incorrectly replayed a firing animation instead of remaining idle.")
		return

	print("CS16 empty-magazine audit passed: last rounds use normal shot animations; empty triggers do not invent a viewmodel animation; AK-47 does not animate an empty shot.")
	player.queue_free()
	await process_frame
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
