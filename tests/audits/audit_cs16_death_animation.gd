extends SceneTree
## Verifies GoldSrc PLAYER_DIE activity selection, death pose persistence and spectator input lock.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const DEBUG_CAMERA_SCRIPT := preload("res://scripts/cs16_debug_camera_controller.gd")
const INPUT_CONTEXT_SCRIPT := preload("res://scripts/cs16_game_input_context.gd")
const INPUT_ROUTER_SCRIPT := preload("res://scripts/cs16_game_input_router.gd")
const INVENTORY_SCRIPT := preload("res://scripts/cs16_weapon_selection_controller.gd")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	var player := PLAYER_SCENE.instantiate() as PmoveCharacter3D
	if player == null:
		_fail("Could not instantiate the player for death animation audit.")
		return
	player.set_physics_process(false)
	get_root().add_child(player)
	for _frame in range(6):
		await physics_frame
	var visual := player.get_node_or_null("CharacterVisual") as CS16PlayerVisual
	if visual == null or not visual.animation_ready:
		_fail("Player visual or imported GoldSrc animation controller was not ready.")
		return
	var expected_by_hitgroup := {
		CS16Damageable.HITGROUP_HEAD: 104,
		CS16Damageable.HITGROUP_CHEST: 101,
		CS16Damageable.HITGROUP_STOMACH: 105,
		CS16Damageable.HITGROUP_LEFT_ARM: 106,
		CS16Damageable.HITGROUP_RIGHT_ARM: 108,
	}
	for hitgroup in expected_by_hitgroup:
		visual.reset_death_animation()
		if not visual.play_death_animation(false, hitgroup):
			_fail("Death sequence could not start for hitgroup %d." % hitgroup)
			return
		if visual.current_sequence_index != int(expected_by_hitgroup[hitgroup]):
			_fail("GoldSrc death sequence mismatch for hitgroup %d: got %d." % [hitgroup, visual.current_sequence_index])
			return
		await create_timer(0.05).timeout
		if visual.current_sequence_index != int(expected_by_hitgroup[hitgroup]):
			_fail("Movement animation overwrote the active hitgroup death sequence.")
			return
	visual.reset_death_animation()
	if not visual.play_death_animation(false, CS16Damageable.HITGROUP_GENERIC):
		_fail("Generic GoldSrc death animation could not be started.")
		return
	if visual.current_sequence_index not in [101, 102, 103, 104, 105, 106, 107, 108, 109]:
		_fail("Generic death did not choose a valid GoldSrc activity-mapped sequence.")
		return
	visual.reset_death_animation()
	if not visual.play_death_animation(true) or visual.current_sequence_index != 110:
		_fail("Crouched death did not select the original crouch_die sequence.")
		return
	await create_timer(0.2).timeout
	if visual.current_sequence_index != 110:
		_fail("Crouch death sequence was overwritten before it finished.")
		return
	for sequence_index in range(101, 111):
		if visual._sequence_metadata(sequence_index).is_empty():
			_fail("Original player death sequence %d is missing from the imported animation manifest." % sequence_index)
			return
	var camera := player.get_node("Camera3D") as Camera3D
	var preview_camera := Camera3D.new()
	preview_camera.name = "DeathSpectatorCamera"
	root.add_child(preview_camera)
	var debug_camera := DEBUG_CAMERA_SCRIPT.new() as CS16DebugCameraController
	root.add_child(debug_camera)
	debug_camera.configure(player, camera, preview_camera, null)
	var input_context := INPUT_CONTEXT_SCRIPT.new() as CS16GameInputContext
	input_context.player = player
	input_context.player_camera = camera
	input_context.debug_camera_controller = debug_camera
	var match_state := CS16MatchState.new()
	match_state.team = CS16MatchState.Team.TERRORISTS
	match_state.round_number = 1
	input_context.match_state = match_state
	var weapon_controller := player.get_node("WeaponController") as CS16WeaponController
	var bomb_controller := CS16BombController.new()
	root.add_child(bomb_controller)
	var inventory_controller := INVENTORY_SCRIPT.new() as CS16WeaponSelectionController
	root.add_child(inventory_controller)
	inventory_controller.configure(weapon_controller, null, bomb_controller, match_state, null, null, player, camera)
	if not weapon_controller.owned_weapons.has("ak47"):
		weapon_controller.owned_weapons.append("ak47")
	var original_weapon := weapon_controller.current_weapon
	if not inventory_controller.select_inventory_item("ak47") or not inventory_controller.select_inventory_item(original_weapon):
		_fail("Could not establish lastinv history for dead-player input test.")
		return
	input_context.weapon_controller = weapon_controller
	input_context.inventory_controller = inventory_controller
	var input_router := INPUT_ROUTER_SCRIPT.new() as CS16GameInputRouter
	input_router.configure(input_context)
	var damageable := player.get_node("CS16Damageable") as CS16Damageable
	damageable.is_alive = false
	var original_rotation := player.rotation
	input_router.process_mouse_motion(Vector2(80.0, 40.0))
	if not player.rotation.is_equal_approx(original_rotation):
		_fail("Mouse look still rotated the dead first-person player.")
		return
	var q_event := InputEventKey.new()
	q_event.physical_keycode = KEY_Q
	q_event.pressed = true
	input_router.handle_unhandled_input(q_event)
	if weapon_controller.current_weapon != original_weapon:
		_fail("Q still switched weapons after the player died.")
		return
	debug_camera.enter_death_spectator()
	if not debug_camera.active or not preview_camera.current or player.is_physics_processing():
		_fail("Death did not transfer the view to the spectator camera while keeping the player frozen.")
		return
	player.queue_free()
	await process_frame
	print("CS16 death animation audit passed: GoldSrc hitgroup activities, generic weighted selection, crouch death, dead-player input lock and spectator transition.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
