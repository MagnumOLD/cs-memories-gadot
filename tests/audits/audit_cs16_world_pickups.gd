extends SceneTree
## Integration audit for CS16 death drops, grenade pickups and C4 transfer.

const PREVIEW_SCENE := preload("res://scenes/de_dust2_preview.tscn")
const PLAYER_SCENE := preload("res://scenes/player.tscn")
const WORLD_ITEM_SCENE := preload("res://scenes/world_item.tscn")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var preview := PREVIEW_SCENE.instantiate()
	root.add_child(preview)
	for _frame in range(5):
		await physics_frame

	var player := preview.get_node("Player") as CharacterBody3D
	var state := preview.get_node("CS16MatchState") as CS16MatchState
	var bomb := preview.get_node("BombController") as CS16BombController
	var weapons := player.get_node("WeaponController") as CS16WeaponController
	var grenades := player.get_node("GrenadeController") as CS16GrenadeController
	var damageable := player.get_node("CS16Damageable") as CS16Damageable
	var menu := preview.get_node("CS16BuyMenu")
	if player == null or state == null or bomb == null or weapons == null or grenades == null or damageable == null:
		_fail("CS16 world pickup audit could not initialize the playable prototype.")
		return

	menu.call("_select_team", CS16MatchState.Team.TERRORISTS)
	menu.call("_select_model", "terror")
	if not bomb.has_bomb or bomb.bomb_state != CS16BombController.BombState.CARRIED:
		_fail("T player did not start with the C4 before the death-drop test.")
		return
	if not weapons.purchase_weapon("ak47"):
		_fail("Could not equip an AK-47 for the death-drop test.")
		return
	weapons.magazine["ak47"] = 17
	weapons.reserve["ak47"] = 23
	if not grenades.add_grenade("hegrenade") or not grenades.add_grenade("flashbang") or not grenades.add_grenade("flashbang") or not grenades.add_grenade("smokegrenade"):
		_fail("Could not prepare the four-grenade death-drop inventory.")
		return

	damageable.apply_damage(200.0, player.global_position, Vector3.UP, null, CS16Damageable.HITGROUP_GENERIC)
	if damageable.is_alive or not player.is_physics_processing() or player.read_input or player.velocity.y <= 0.0:
		_fail("Player death did not preserve physics, lock movement input and apply the GoldSrc death impulse.")
		return
	var dropped_weapons := get_nodes_in_group("cs16_world_weapons")
	if dropped_weapons.size() != 1:
		_fail("Death did not drop exactly one carried primary weapon.")
		return
	var dropped_weapon := dropped_weapons[0] as CS16WorldWeapon
	if dropped_weapon == null or not dropped_weapon.model_ready or dropped_weapon.get_node_or_null("OriginalWorldModel") == null:
		_fail("Death-dropped primary weapon did not load its original CS16 world model.")
		return
	if dropped_weapon.weapon_name != "ak47" or dropped_weapon.magazine_ammo != 17 or dropped_weapon.reserve_ammo != 23:
		_fail("Death-dropped primary weapon did not preserve its original model and ammunition.")
		return
	if weapons.owned_weapons.has("ak47") or weapons.current_weapon != "glock18":
		_fail("Death did not remove the dropped primary and retain the original T pistol.")
		return
	if grenades.get_grenade_count("hegrenade") != 0 or grenades.get_grenade_count("flashbang") != 0 or grenades.get_grenade_count("smokegrenade") != 0:
		_fail("Death did not empty the carried grenade inventory.")
		return
	if bomb.has_bomb or bomb.bomb_state != CS16BombController.BombState.DROPPED:
		_fail("Death did not drop the carried C4 backpack.")
		return

	for _frame in range(3):
		await physics_frame
	var world_items := get_nodes_in_group("cs16_world_items")
	var item_counts := {"hegrenade": 0, "flashbang": 0, "smokegrenade": 0, "c4": 0}
	for item in world_items:
		if item is CS16WorldItem and item_counts.has(item.item_type):
			if not item.model_ready or item.get_node_or_null("OriginalWorldModel") == null:
				_fail("Dropped item did not load its original CS16 world model: " + item.item_type)
				return
			var original_model := item.get_node("OriginalWorldModel")
			var total_surfaces := _count_mesh_surfaces(original_model)
			var textured_surfaces := _count_textured_surfaces(original_model)
			if total_surfaces < 1 or textured_surfaces != total_surfaces:
				_fail("Dropped %s model has missing GoldSrc textures: %d of %d surfaces are textured." % [item.item_type, textured_surfaces, total_surfaces])
				return
			item_counts[item.item_type] += 1
	if item_counts != {"hegrenade": 1, "flashbang": 2, "smokegrenade": 1, "c4": 1}:
		_fail("Death did not spawn the exact original grenade and C4 world pickups: " + str(item_counts))
		return

	var c4_item: CS16WorldItem
	for item in world_items:
		if item is CS16WorldItem and item.item_type == "c4":
			c4_item = item
	if c4_item == null or c4_item.try_pickup(player):
		_fail("Dead player was allowed to pick up a dropped C4.")
		return

	var ct := PLAYER_SCENE.instantiate() as CharacterBody3D
	ct.name = "PickupAuditCT"
	ct.add_to_group("cs16_players")
	ct.add_to_group("cs16_team_ct")
	ct.set_physics_process(false)
	preview.add_child(ct)
	ct.global_position = c4_item.global_position
	await process_frame
	if c4_item.try_pickup(ct):
		_fail("Counter-Terrorist was allowed to pick up the dropped C4.")
		return

	var teammate := PLAYER_SCENE.instantiate() as CharacterBody3D
	teammate.name = "PickupAuditT"
	teammate.add_to_group("cs16_players")
	teammate.add_to_group("cs16_team_t")
	teammate.set_physics_process(false)
	var teammate_grenades := CS16GrenadeController.new()
	teammate_grenades.name = "GrenadeController"
	teammate.add_child(teammate_grenades)
	preview.add_child(teammate)
	teammate_grenades.configure_world(preview)
	teammate.global_position = player.global_position
	for _frame in range(4):
		await physics_frame

	if not c4_item.try_pickup(teammate) or not bomb.has_bomb or bomb.player != teammate:
		_fail("A living T teammate could not recover the dropped C4 backpack.")
		return
	for item in get_nodes_in_group("cs16_world_items"):
		if not (item is CS16WorldItem) or item.item_type == "c4":
			continue
		if not item.try_pickup(teammate):
			_fail("A living teammate could not pick up a dropped grenade: " + item.item_type)
			return
	await process_frame
	if teammate_grenades.get_grenade_count("hegrenade") != 1 or teammate_grenades.get_grenade_count("flashbang") != 2 or teammate_grenades.get_grenade_count("smokegrenade") != 1:
		_fail("Grenade pickup did not restore the exact dropped inventory counts.")
		return
	if not get_nodes_in_group("cs16_world_items").is_empty():
		_fail("Successfully collected grenade/C4 pickups remained in the world.")
		return

	var extra_item := WORLD_ITEM_SCENE.instantiate() as CS16WorldItem
	extra_item.configure("hegrenade")
	preview.add_child(extra_item)
	await process_frame
	preview.call("_clear_round_drops")
	await process_frame
	if not get_nodes_in_group("cs16_world_items").is_empty() or not get_nodes_in_group("cs16_world_weapons").is_empty():
		_fail("Dropped weapons or equipment persisted after the round cleanup.")
		return

	preview.queue_free()
	await process_frame
	print("CS16 world pickup audit passed: primary weapon, all carried grenades and C4 drop on death; only a living T can recover C4; grenade pickup limits and between-round cleanup are enforced.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)



func _count_mesh_surfaces(node: Node) -> int:
	var count := 0
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		count += (node as MeshInstance3D).mesh.get_surface_count()
	for child in node.get_children():
		count += _count_mesh_surfaces(child)
	return count


func _count_textured_surfaces(node: Node) -> int:
	var count := 0
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mesh_node := node as MeshInstance3D
		for surface_index in range(mesh_node.mesh.get_surface_count()):
			var material := mesh_node.get_active_material(surface_index)
			if material is BaseMaterial3D and (material as BaseMaterial3D).albedo_texture != null:
				count += 1
	for child in node.get_children():
		count += _count_textured_surfaces(child)
	return count
