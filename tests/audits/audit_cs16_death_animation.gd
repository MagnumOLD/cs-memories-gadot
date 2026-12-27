extends SceneTree
## Verifies that original GoldSrc death sequences override movement animation and crouch deaths use crouch_die.

const PLAYER_SCENE := preload("res://scenes/player.tscn")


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
	if not visual.play_death_animation(false):
		_fail("A standing death animation could not be started.")
		return
	var standing_sequence := visual.current_sequence_index
	if standing_sequence not in [101, 102, 103]:
		_fail("Standing death did not choose death1, death2 or death3.")
		return
	await create_timer(0.2).timeout
	if visual.current_sequence_index != standing_sequence:
		_fail("Movement animation overwrote the active death sequence.")
		return
	visual.reset_death_animation()
	if not visual.play_death_animation(true) or visual.current_sequence_index != 110:
		_fail("Crouched death did not select the original crouch_die sequence.")
		return
	await create_timer(0.2).timeout
	if visual.current_sequence_index != 110:
		_fail("Crouch death sequence was overwritten before it finished.")
		return

	player.queue_free()
	await process_frame
	print("CS16 death animation audit passed: random standing death variants and crouch_die remain active.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
