extends SceneTree
## Headless integration audit for original CS16 world weapon models, slot limits and ammo-preserving pickup/drop.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const WORLD_WEAPON_SCENE := preload("res://scenes/world_weapon.tscn")
const WEAPON_NAMES := ["glock18", "usp", "p228", "deagle", "fiveseven", "elite", "m3", "xm1014", "mac10", "tmp", "mp5", "ump45", "p90", "m249", "ak47", "m4a1", "galil", "famas", "aug", "sg552", "awp", "scout", "g3sg1", "sg550"]


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var first_collision_size := Vector3.ZERO
	var has_distinct_collision_sizes := false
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
		var collision := world_weapon.get_node_or_null("WorldCollision") as CollisionShape3D
		var collision_box := collision.shape as BoxShape3D if collision != null else null
		if collision_box == null or collision_box.size.x <= 0.0 or collision_box.size.y <= 0.0 or collision_box.size.z <= 0.0:
			_fail("World collision was not fitted to the model: " + WEAPON_NAMES[index])
			return
		if index == 0:
			first_collision_size = collision_box.size
		elif collision_box.size.distance_to(first_collision_size) > 0.02:
			has_distinct_collision_sizes = true
		world_weapon.queue_free()
		await process_frame

	if not has_distinct_collision_sizes:
		_fail("World weapon collision still uses one generic size for every model.")
		return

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
	for _frame in range(4):
		await process_frame
		await physics_frame
	var controller := player.get_node_or_null("WeaponController") as CS16WeaponController
	if controller == null:
		_fail("Player weapon controller is missing.")
		return
	if not controller.set_starting_weapon("usp"):
		_fail("Could not initialize the original USP as the starting pistol.")
		return
	if not controller.purchase_weapon("ak47"):
		_fail("Could not add an AK-47 primary weapon to the test inventory.")
		return

	# Verify the in-match number keys and mouse wheel operate on owned weapons only.
	_clear_action_lock(controller)
	if not controller.switch_to_slot(2) or controller.current_weapon != "usp":
		_fail("Weapon slot 2 did not select the owned USP pistol.")
		return
	_clear_action_lock(controller)
	if not controller.switch_to_slot(1) or controller.current_weapon != "ak47":
		_fail("Weapon slot 1 did not select the owned AK-47 primary.")
		return
	_clear_action_lock(controller)
	if not controller.switch_to_slot(3) or controller.current_weapon != "knife":
		_fail("Weapon slot 3 did not select the knife.")
		return
	_clear_action_lock(controller)
	if not controller.cycle_owned_weapon(1) or controller.current_weapon != "usp":
		_fail("Mouse-wheel cycling did not move from knife to the next owned weapon.")
		return
	_clear_action_lock(controller)
	if not controller.cycle_owned_weapon(-1) or controller.current_weapon != "knife":
		_fail("Reverse mouse-wheel cycling did not restore the previous owned weapon.")
		return
	_clear_action_lock(controller)
	if not controller.switch_weapon("usp"):
		_fail("Could not equip the USP before testing its drop.")
		return
	controller.magazine["usp"] = 7
	controller.reserve["usp"] = 13
	_clear_action_lock(controller)
	if not controller.drop_current_weapon():
		_fail("Could not drop the currently equipped USP.")
		return
	if controller.current_weapon != "ak47" or controller.owned_weapons.has("usp"):
		_fail("Dropped pistol remained in the player's inventory or did not switch to the primary.")
		return
	var dropped_items := get_nodes_in_group("cs16_world_weapons")
	if dropped_items.size() != 1:
		_fail("Dropping USP did not create exactly one world pickup.")
		return
	var dropped := dropped_items[0] as CS16WorldWeapon
	if dropped == null or dropped.weapon_name != "usp" or dropped.magazine_ammo != 7 or dropped.reserve_ammo != 13:
		_fail("Dropped USP did not preserve its exact magazine and reserve ammo.")
		return
	if dropped.linear_velocity.length() < 4.0:
		_fail("Dropped weapon did not inherit a GoldSrc-style toss velocity.")
		return
	dropped.global_position = player.global_position
	dropped.linear_velocity = Vector3.ZERO
	await physics_frame
	if not controller.try_pickup_nearby():
		_fail("Player could not pick up the dropped USP.")
		return
	await process_frame
	if not controller.owned_weapons.has("usp"):
		_fail("Picked-up USP was not restored to the player's inventory.")
		return
	if controller.current_weapon != "ak47":
		_fail("Picking up a sidearm unexpectedly switched away from the equipped primary weapon.")
		return
	if not controller.switch_weapon("usp"):
		_fail("Could not manually equip the recovered USP after pickup.")
		return
	if controller.get_magazine() != 7 or controller.get_reserve() != 13:
		_fail("USP pickup did not restore the exact dropped ammunition.")
		return

	# A second pistol or primary must not bypass the two-slot CS16 inventory.
	var extra_pistol := WORLD_WEAPON_SCENE.instantiate() as CS16WorldWeapon
	extra_pistol.configure("glock18", 20, 40)
	get_root().add_child(extra_pistol)
	extra_pistol.global_position = player.global_position
	await process_frame
	if extra_pistol.try_pickup(player):
		_fail("Player picked up a second pistol while the USP slot was occupied.")
		return
	if not is_instance_valid(extra_pistol) or not get_nodes_in_group("cs16_world_weapons").has(extra_pistol):
		_fail("Rejected second-pistol pickup incorrectly removed the world weapon.")
		return
	if controller.pickup_weapon("m4a1", 30, 90) or controller.pickup_weapon("glock18", 20, 120):
		_fail("Direct pickup bypassed an occupied weapon slot.")
		return

	# Dropping the primary frees that slot; the replacement pickup then succeeds.
	_clear_action_lock(controller)
	if not controller.switch_weapon("ak47"):
		_fail("Could not switch to the primary before dropping it.")
		return
	controller.magazine["ak47"] = 5
	controller.reserve["ak47"] = 17
	_clear_action_lock(controller)
	if not controller.drop_current_weapon():
		_fail("Could not drop the primary weapon.")
		return
	var primary_drops := get_nodes_in_group("cs16_world_weapons")
	if primary_drops.size() != 2:
		_fail("Dropping the primary did not preserve both world pickups.")
		return
	var dropped_ak: CS16WorldWeapon
	for item in primary_drops:
		if item is CS16WorldWeapon and item.weapon_name == "ak47":
			dropped_ak = item
	if dropped_ak == null or dropped_ak.magazine_ammo != 5 or dropped_ak.reserve_ammo != 17:
		_fail("Dropped AK-47 did not preserve its exact ammunition.")
		return

	var replacement := WORLD_WEAPON_SCENE.instantiate() as CS16WorldWeapon
	replacement.configure("m4a1", 11, 22)
	get_root().add_child(replacement)
	replacement.global_position = player.global_position
	await process_frame
	if not replacement.try_pickup(player):
		_fail("Player could not pick up a primary after dropping the previous primary.")
		return
	await process_frame
	if controller.current_weapon != "m4a1" or controller.get_magazine() != 11 or controller.get_reserve() != 22:
		_fail("Replacement primary pickup did not restore its weapon and exact ammunition.")
		return
	if dropped_ak.try_pickup(player):
		_fail("Player picked up a second primary while the M4A1 slot was occupied.")
		return
	if not is_instance_valid(dropped_ak) or not get_nodes_in_group("cs16_world_weapons").has(dropped_ak):
		_fail("Rejected second-primary pickup incorrectly removed the dropped AK-47.")
		return

	# The only remaining firearm must still be droppable; the player falls back to the knife.
	_clear_action_lock(controller)
	if not controller.drop_current_weapon() or controller.current_weapon != "usp" or controller.owned_weapons.has("m4a1"):
		_fail("Dropping the only primary did not fall back to the owned USP.")
		return
	_clear_action_lock(controller)
	if not controller.drop_current_weapon() or controller.current_weapon != "knife" or not controller.owned_weapons.is_empty():
		_fail("Dropping the only remaining pistol did not fall back to the non-droppable knife.")
		return
	var world_count_before_knife_drop := get_nodes_in_group("cs16_world_weapons").size()
	_clear_action_lock(controller)
	if controller.drop_current_weapon() or get_nodes_in_group("cs16_world_weapons").size() != world_count_before_knife_drop:
		_fail("The knife was incorrectly dropped as a world weapon.")
		return

	print("CS16 world weapon pickup/drop audit passed: original world models, per-model collision, GoldSrc toss, firearm-only drops, fallback to knife, slot limits and exact ammo round-trips are valid.")
	player.queue_free()
	await process_frame
	quit(0)


func _clear_action_lock(controller: CS16WeaponController) -> void:
	controller.set("action_lock_until", 0.0)
	controller.set("next_fire_time", 0.0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
