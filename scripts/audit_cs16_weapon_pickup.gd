extends SceneTree
## Headless integration audit for original CS16 world weapon scenes and ammo-preserving pickup/drop.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const WORLD_WEAPON_SCENE := preload("res://scenes/world_weapon.tscn")
const WEAPON_NAMES := ["glock18", "usp", "ak47", "m4a1", "galil", "famas", "aug", "sg552", "awp", "scout", "g3sg1", "sg550"]


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	for index in range(WEAPON_NAMES.size()):
		var world_weapon := WORLD_WEAPON_SCENE.instantiate() as CS16WorldWeapon
		if world_weapon == null:
			_fail("Could not instantiate the CS16 world weapon wrapper.")
			return
		world_weapon.configure(WEAPON_NAMES[index], 5, 17)
		get_root().add_child(world_weapon)
		world_weapon.position = Vector3(30.0 + float(index) * 3.0, 0.0, 0.0)
		await process_frame
		if not world_weapon.model_ready or world_weapon.get_node_or_null("OriginalWorldModel") == null:
			_fail("Original world model failed to instantiate: " + WEAPON_NAMES[index])
			return
		if world_weapon.get_node_or_null("PickupArea") == null:
			_fail("Pickup area is missing for: " + WEAPON_NAMES[index])
			return
		world_weapon.queue_free()
		await process_frame

	var floor_body := StaticBody3D.new()
	floor_body.name = "PickupAuditFloor"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(20.0, 0.2, 20.0)
	floor_shape.shape = floor_box
	floor_shape.position.y = -0.1
	floor_body.add_child(floor_shape)
	get_root().add_child(floor_body)
	await physics_frame

	var player := PLAYER_SCENE.instantiate() as CharacterBody3D
	if player == null:
		_fail("Could not instantiate player for pickup/drop round-trip.")
		return
	player.add_to_group("cs16_players")
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	player.position = Vector3.ZERO
	get_root().add_child(player)
	await process_frame
	await physics_frame
	var controller := player.get_node_or_null("WeaponController") as CS16WeaponController
	if controller == null:
		_fail("Player weapon controller is missing.")
		return
	controller.magazine["usp"] = 7
	controller.reserve["usp"] = 13
	if not controller.drop_current_weapon():
		_fail("Could not drop the currently equipped USP.")
		return
	if controller.current_weapon == "usp" or controller.owned_weapons.has("usp"):
		_fail("Dropped weapon remained in the player's inventory.")
		return
	var dropped_items := get_nodes_in_group("cs16_world_weapons")
	if dropped_items.size() != 1:
		_fail("Dropping USP did not create exactly one world pickup.")
		return
	var dropped := dropped_items[0] as CS16WorldWeapon
	if dropped == null or dropped.weapon_name != "usp" or dropped.magazine_ammo != 7 or dropped.reserve_ammo != 13:
		_fail("Dropped world weapon did not preserve its exact magazine and reserve ammo.")
		return
	await physics_frame
	await create_timer(0.5).timeout
	var pickup_area := dropped.get_node("PickupArea") as Area3D
	print("CS16_PICKUP_DEBUG ", JSON.stringify({
		"player_position": [player.global_position.x, player.global_position.y, player.global_position.z],
		"weapon_position": [dropped.global_position.x, dropped.global_position.y, dropped.global_position.z],
		"distance": player.global_position.distance_to(dropped.global_position),
		"model_ready": dropped.model_ready,
		"nearby_count": dropped.get("_nearby_players").size(),
		"area_overlap": pickup_area.overlaps_body(player),
		"can_act": controller.call("_ready_for_action", controller.call("_now")),
		"action_lock": controller.get("action_lock_until"),
		"current_weapon": controller.current_weapon,
		"owns_usp": controller.owned_weapons.has("usp"),
	}))
	if not controller.try_pickup_nearby():
		_fail("Player could not pick up the dropped USP.")
		return
	if controller.current_weapon != "usp" or not controller.owned_weapons.has("usp"):
		_fail("Picked-up USP was not restored to the player's inventory and equipped.")
		return
	if controller.get_magazine() != 7 or controller.get_reserve() != 13:
		_fail("USP pickup did not restore the exact dropped ammunition.")
		return
	if get_nodes_in_group("cs16_world_weapons").size() != 0:
		_fail("Picked-up world weapon was not removed from the scene.")
		return

	print("CS16 world weapon pickup/drop audit passed: all 12 original world models instantiate; pickup areas, inventory changes and exact ammo round-trip are valid.")
	player.queue_free()
	await process_frame
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
