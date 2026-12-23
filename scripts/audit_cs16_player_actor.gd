extends SceneTree
## Headless integration audit for the live player scene, classic model loading and movement animation states.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const MODEL_NAMES := ["arctic", "gign", "gsg9", "guerilla", "leet", "sas", "terror", "urban"]
const WEAPON_NAMES := ["glock18", "usp", "ak47", "m4a1", "galil", "famas", "aug", "sg552", "awp", "scout", "g3sg1", "sg550"]
const VISUAL_LAYER := 2


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var player: Variant = PLAYER_SCENE.instantiate()
	if player == null or not (player is CharacterBody3D):
		_fail("Player scene could not be instantiated.")
		return
	get_root().add_child(player)
	await process_frame
	await process_frame

	var visual: Node = player.get_node_or_null("CharacterVisual")
	if visual == null or not bool(visual.get("animation_ready")):
		_fail("Live player scene did not initialize its classic model and animation controller.")
		return
	if str(visual.get("model_name")) != "urban":
		_fail("The de_dust2 CT player must default to the classic Urban model.")
		return
	if not _visual_layers_match(visual):
		_fail("Classic player meshes are not isolated on visual layer 2.")
		return
	if int(visual.call("get_third_person_weapon_bone_count")) < 11:
		_fail("Default third-person weapon is not synchronized to the player's full upper-body/arm skeleton.")
		return

	var movement_state = player.get("state")
	movement_state.on_floor = true
	player.velocity = Vector3.ZERO
	if not bool(visual.call("update_animation", 1.0 / 60.0)) or int(visual.get("current_sequence_index")) != 1:
		_fail("Standing idle animation did not apply.")
		return

	player.velocity = Vector3(0.0, 0.0, -2.0)
	player.walk = false
	if not bool(visual.call("update_animation", 1.0 / 60.0)) or int(visual.get("current_gait_sequence_index")) != 4:
		_fail("Standing run gait did not apply.")
		return
	player.walk = true
	if not bool(visual.call("update_animation", 1.0 / 60.0)) or int(visual.get("current_gait_sequence_index")) != 3:
		_fail("Standing walk gait did not apply.")
		return

	movement_state.is_crouched = true
	player.walk = false
	if not bool(visual.call("update_animation", 1.0 / 60.0)) or int(visual.get("current_sequence_index")) != 2 or int(visual.get("current_gait_sequence_index")) != 5:
		_fail("Crouched movement animation did not apply.")
		return

	movement_state.is_crouched = false
	movement_state.on_floor = false
	player.velocity = Vector3(0.0, 3.0, -2.0)
	if not bool(visual.call("update_animation", 1.0 / 60.0)) or int(visual.get("current_sequence_index")) != 6:
		_fail("Jump animation did not apply.")
		return

	player.in_water = true
	if not bool(visual.call("update_animation", 1.0 / 60.0)) or int(visual.get("current_sequence_index")) != 8:
		_fail("Swimming animation did not apply.")
		return
	player.velocity = Vector3.ZERO
	if not bool(visual.call("update_animation", 1.0 / 60.0)) or int(visual.get("current_sequence_index")) != 9:
		_fail("Treading-water animation did not apply.")
		return

	for model_name in MODEL_NAMES:
		if not bool(visual.call("set_model", model_name)):
			_fail("Could not load classic player model: " + model_name)
			return
		await process_frame
		if not bool(visual.get("animation_ready")) or str(visual.get("model_name")) != model_name:
			_fail("Classic player model did not finish initialization: " + model_name)
			return
		for weapon_name in WEAPON_NAMES:
			if not bool(visual.call("set_third_person_weapon", weapon_name)):
				_fail("Could not attach original third-person weapon %s to player model %s." % [weapon_name, model_name])
				return
			if int(visual.call("get_third_person_weapon_bone_count")) < 11:
				_fail("Third-person weapon %s does not share the complete arm skeleton with player model %s." % [weapon_name, model_name])
				return
			await process_frame
			if not _visual_layers_match(visual):
				_fail("Third-person weapon %s is not rendered on player visual layer 2." % weapon_name)
				return

	print("CS16 player actor audit passed: all 8 playable classic player models × 12 original third-person weapons, synchronized upper-body/arm bones, visual layers and movement states.")
	player.queue_free()
	await process_frame
	quit(0)


func _visual_layers_match(node: Node) -> bool:
	if node is VisualInstance3D and (node as VisualInstance3D).layers != VISUAL_LAYER:
		return false
	for child in node.get_children():
		if not _visual_layers_match(child):
			return false
	return true


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
