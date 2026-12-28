extends SceneTree
## Headless integration audit for original de_dust2 bombsites and C4 round outcomes.

const PREVIEW_SCENE := preload("res://scenes/de_dust2_preview.tscn")
const MATCH_STATE := preload("res://scripts/cs16_match_state.gd")
const MAIN_MENU_SCRIPT := preload("res://scripts/cs16_main_menu.gd")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var preview := PREVIEW_SCENE.instantiate()
	get_root().add_child(preview)
	for _frame in range(5):
		await physics_frame
	var player := preview.get_node("Player") as CharacterBody3D
	var movement_state: Variant = player.get("state") if player != null else null
	var match_state := preview.get_node("CS16MatchState") as CS16MatchState
	var buy_system := preview.get_node("CS16BuySystem") as CS16BuySystem
	var bomb := preview.get_node("BombController") as CS16BombController
	if player == null or movement_state == null or match_state == null or buy_system == null or bomb == null:
		_fail("C4 prototype nodes were not initialized.")
		return
	movement_state.on_floor = true
	var original_speed_scale := float(player.get("game_speed_scale"))

	var site_a_brush := preview.get_node_or_null("de_dust2/func_bomb_target_42") as CollisionObject3D
	var site_b_brush := preview.get_node_or_null("de_dust2/func_bomb_target_16") as CollisionObject3D
	var site_a := preview.get_node_or_null("de_dust2/func_bomb_target_42/Volume") as Area3D
	var site_b := preview.get_node_or_null("de_dust2/func_bomb_target_16/Volume") as Area3D
	if site_a_brush == null or site_b_brush == null or site_a == null or site_b == null:
		_fail("Original A/B bombsite brush and trigger nodes were not found.")
		return
	if site_a_brush.collision_layer != 0 or site_b_brush.collision_layer != 0:
		_fail("Original func_bomb_target brushes must be non-solid so players can enter the bombsites.")
		return
	var illusionary_count := 0
	for body in preview.find_children("*", "AnimatableBody3D", true, false):
		var entity: Dictionary = body.get_meta("entity", {})
		if String(entity.get("classname", "")) != "func_illusionary":
			continue
		illusionary_count += 1
		if body.collision_layer != 0 or body.collision_mask != 0:
			_fail("GoldSrc func_illusionary brush %s still blocks player movement." % body.name)
			return
	if illusionary_count == 0:
		_fail("The imported de_dust2 map did not expose any func_illusionary brushes for collision validation.")
		return
	if not site_a.monitoring or not site_b.monitoring:
		_fail("Original A/B bombsite trigger volumes were not enabled.")
		return
	if match_state.select_team(MATCH_STATE.Team.TERRORISTS):
		pass
	else:
		_fail("Could not select Terrorists for C4 audit.")
		return
	if not match_state.start_round():
		_fail("Could not start T round for C4 audit.")
		return
	preview.call("_on_team_selected", MATCH_STATE.Team.TERRORISTS)
	if not bomb.has_bomb or bomb.bomb_state != CS16BombController.BombState.CARRIED:
		_fail("Terrorist player did not receive the C4.")
		return
	if bomb.begin_plant():
		_fail("C4 was allowed to start planting outside a bombsite.")
		return
	# Verify the dedicated CS16 slot key and the same inventory-cycle path used by the mouse wheel.
	var c4_slot_event := InputEventKey.new()
	c4_slot_event.physical_keycode = KEY_5
	c4_slot_event.pressed = true
	preview.call("_unhandled_input", c4_slot_event)
	var c4_slot_candidates: Array = preview.get("weapon_selection_candidates")
	if bomb.has_selected_bomb() or c4_slot_candidates != ["c4"]:
		_fail("Default hud_fastswitch=0 did not open the single-item C4 selection menu.")
		return
	preview.call("_unhandled_input", c4_slot_event)
	if bomb.has_selected_bomb() or (preview.get("weapon_selection_candidates") as Array) != ["c4"]:
		_fail("Repeating the same GoldSrc slot key must advance within the slot, not confirm the item.")
		return
	preview.call("_confirm_weapon_selection")
	if not bomb.has_selected_bomb():
		_fail("Confirming the C4 slot selection did not select the carried bomb.")
		return
	var viewmodel := player.get_node("Camera3D/ViewModel") as CS16ViewModel
	if viewmodel == null or viewmodel.equipment_name != "c4" or viewmodel.animation_player == null:
		_fail("Selecting C4 did not load the original first-person C4 model.")
		return
	if not viewmodel.animation_player.has_animation("pressbutton") or not viewmodel.play_equipment_plant() or String(viewmodel.animation_player.current_animation) != "pressbutton":
		_fail("Original C4 viewmodel did not play its pressbutton planting animation.")
		return
	if viewmodel.can_holster():
		_fail("C4 viewmodel could be holstered while its planting animation was active.")
		return
	if not viewmodel.cancel_equipment_plant():
		_fail("C4 planting animation could not be canceled before changing equipment.")
		return
	bomb.clear_selection()
	var grenade_controller := preview.get("grenade_controller") as CS16GrenadeController
	if grenade_controller == null or not grenade_controller.add_grenade("hegrenade") or not grenade_controller.add_grenade("flashbang") or not grenade_controller.add_grenade("smokegrenade"):
		_fail("Could not prepare multiple owned grenades for repeated slot-key cycling.")
		return
	var grenade_slot_event := InputEventKey.new()
	grenade_slot_event.physical_keycode = KEY_4
	grenade_slot_event.pressed = true
	preview.call("_unhandled_input", grenade_slot_event)
	var grenade_candidates: Array = preview.get("weapon_selection_candidates")
	if grenade_candidates != ["grenade:hegrenade", "grenade:flashbang", "grenade:smokegrenade"] or int(preview.get("weapon_selection_index")) != 0:
		_fail("Slot 4 did not list owned grenades in original GoldSrc order.")
		return
	preview.call("_unhandled_input", grenade_slot_event)
	if int(preview.get("weapon_selection_index")) != 1 or grenade_controller.has_selected_grenade():
		_fail("Second press of slot 4 did not advance to the next grenade without confirming it.")
		return
	preview.call("_unhandled_input", grenade_slot_event)
	if int(preview.get("weapon_selection_index")) != 2:
		_fail("Third press of slot 4 did not advance to the smoke grenade.")
		return
	preview.call("_unhandled_input", grenade_slot_event)
	if int(preview.get("weapon_selection_index")) != 0:
		_fail("Repeated slot 4 presses did not cycle back to the first owned grenade.")
		return
	preview.call("_confirm_weapon_selection")
	if grenade_controller.selected_grenade != "hegrenade" or viewmodel.equipment_name != "hegrenade":
		_fail("Confirming the cycled grenade selection did not equip its original viewmodel.")
		return
	grenade_controller.reset_inventory()
	var weapon_controller := player.get_node("WeaponController") as CS16WeaponController
	for required_weapon in ["ak47", "m4a1", "usp", "glock18"]:
		if not weapon_controller.owned_weapons.has(required_weapon):
			weapon_controller.owned_weapons.append(required_weapon)
	var primary_slot_event := InputEventKey.new()
	primary_slot_event.physical_keycode = KEY_1
	primary_slot_event.pressed = true
	var weapon_before_slot_cycle := weapon_controller.current_weapon
	preview.call("_unhandled_input", primary_slot_event)
	var primary_candidates: Array = (preview.get("weapon_selection_candidates") as Array).duplicate()
	var primary_start_index := primary_candidates.find(weapon_before_slot_cycle)
	if primary_start_index < 0:
		primary_start_index = 0
	if primary_candidates.size() < 2 or int(preview.get("weapon_selection_index")) != primary_start_index:
		_fail("Slot 1 did not open the owned primary weapons at the current GoldSrc slot position.")
		return
	preview.call("_unhandled_input", primary_slot_event)
	var primary_next_index := posmod(primary_start_index + 1, primary_candidates.size())
	if int(preview.get("weapon_selection_index")) != primary_next_index or weapon_controller.current_weapon != weapon_before_slot_cycle:
		_fail("Repeated slot 1 did not advance selection without equipping the next primary.")
		return
	for _step in range(primary_candidates.size() - 1):
		preview.call("_unhandled_input", primary_slot_event)
	if int(preview.get("weapon_selection_index")) != primary_start_index:
		_fail("Repeated slot 1 presses did not cycle back to the original primary selection.")
		return
	preview.call("_unhandled_input", primary_slot_event)
	primary_next_index = posmod(primary_start_index + 1, primary_candidates.size())
	weapon_controller.action_lock_until = 0.0
	weapon_controller.next_fire_time = 0.0
	preview.call("_confirm_weapon_selection")
	if weapon_controller.current_weapon != String(primary_candidates[primary_next_index]):
		_fail("Confirming the cycled primary selection did not equip the highlighted weapon.")
		return
	var pistol_slot_event := InputEventKey.new()
	pistol_slot_event.physical_keycode = KEY_2
	pistol_slot_event.pressed = true
	preview.call("_unhandled_input", pistol_slot_event)
	var pistol_candidates: Array = (preview.get("weapon_selection_candidates") as Array).duplicate()
	if pistol_candidates.size() < 2 or int(preview.get("weapon_selection_index")) != 0:
		_fail("Slot 2 did not open the owned pistol choices.")
		return
	var primary_before_pistol_cycle := weapon_controller.current_weapon
	preview.call("_unhandled_input", pistol_slot_event)
	if int(preview.get("weapon_selection_index")) != 1 or weapon_controller.current_weapon != primary_before_pistol_cycle:
		_fail("Repeated slot 2 did not advance pistol selection without equipping it.")
		return
	preview.call("_unhandled_input", pistol_slot_event)
	if int(preview.get("weapon_selection_index")) != 0:
		_fail("Repeated slot 2 did not cycle back to the first owned pistol.")
		return
	preview.call("_unhandled_input", pistol_slot_event)
	weapon_controller.action_lock_until = 0.0
	weapon_controller.next_fire_time = 0.0
	preview.call("_confirm_weapon_selection")
	if weapon_controller.current_weapon != String(pistol_candidates[1]):
		_fail("Confirming the cycled pistol selection did not equip the highlighted pistol.")
		return
	weapon_controller.action_lock_until = 0.0
	weapon_controller.next_fire_time = 0.0
	if not weapon_controller.switch_weapon("usp"):
		_fail("Could not restore the USP after numeric-slot cycling tests.")
		return
	viewmodel.set_weapon(weapon_controller.current_weapon)
	weapon_controller.action_lock_until = 0.0
	if not weapon_controller.switch_weapon("knife"):
		_fail("Could not prepare the knife slot for the C4 wheel-selection audit.")
		return
	# The next inventory item after the knife is the carried C4 when no grenades are owned.
	weapon_controller.action_lock_until = 0.0
	var wheel_cycle_result: bool = bool(preview.call("_cycle_weapon_selection", 1))
	var wheel_candidates: Array = preview.get("weapon_selection_candidates")
	var wheel_selected_index := int(preview.get("weapon_selection_index"))
	var wheel_opened_c4: bool = wheel_cycle_result and wheel_candidates.size() >= 3 and wheel_selected_index >= 0 and wheel_selected_index < wheel_candidates.size() and wheel_candidates[wheel_selected_index] == "c4"
	if not wheel_opened_c4 or bomb.has_selected_bomb():
		_fail("Mouse-wheel selection did not open the C4 inventory item for confirmation.")
		return
	var buy_menu := preview.get("buy_menu") as CS16BuyMenu
	if buy_menu == null:
		_fail("Original weapon selection HUD was not initialized.")
		return
	var mp5_items: Array[String] = ["mp5"]
	buy_menu.show_weapon_selection(2, mp5_items, 0)
	if not buy_menu.weapon_selection_panel.visible or buy_menu.weapon_selection_bucket_icons.size() != 5 or buy_menu.weapon_selection_rows.get_child_count() != 1:
		_fail("Original GoldSrc weapon selection bucket and MP5 row were not rendered.")
		return
	var mp5_row := buy_menu.weapon_selection_rows.get_child(0) as Control
	if mp5_row.get_child_count() != 2:
		_fail("Original MP5 weapon icon and GoldSrc selection frame were not both drawn.")
		return
	var mp5_icon := mp5_row.get_child(0) as TextureRect
	var selection_frame := mp5_row.get_child(1) as TextureRect
	var mp5_atlas := (mp5_icon.texture as AtlasTexture).atlas if mp5_icon.texture is AtlasTexture else null
	var selection_atlas := (selection_frame.texture as AtlasTexture).atlas if selection_frame.texture is AtlasTexture else null
	if mp5_atlas == null or not mp5_atlas.resource_path.ends_with("640hud1.png") or selection_atlas == null or not selection_atlas.resource_path.ends_with("640hud3.png"):
		_fail("Weapon selection must use the original MP5 Navy icon atlas and GoldSrc selection sprite.")
		return
	for bucket_icon in buy_menu.weapon_selection_bucket_icons:
		if not (bucket_icon.texture is AtlasTexture):
			_fail("Original GoldSrc weapon bucket sprite is missing.")
			return
	buy_menu.hide_weapon_selection()
	preview.call("_confirm_weapon_selection")
	if not bomb.has_selected_bomb():
		_fail("Confirming the mouse-wheel C4 selection did not select the carried bomb.")
		return
	if not bomb.select_bomb() or not bomb.has_selected_bomb():
		_fail("Dedicated C4 slot selection was not idempotent.")
		return
	# G must drop the selected C4 as a world item, not try to drop a firearm.
	if not bomb.drop_carried_bomb() or bomb.has_bomb or bomb.bomb_state != CS16BombController.BombState.DROPPED:
		_fail("Dropping selected C4 did not create the dropped-bomb state.")
		return
	var dropped_c4_items: Array[Node] = get_root().get_tree().get_nodes_in_group("cs16_world_items")
	if dropped_c4_items.is_empty():
		_fail("Dropping selected C4 did not create a pickup in the world.")
		return
	var found_dropped_c4 := false
	for dropped_item in dropped_c4_items:
		if is_instance_valid(dropped_item) and String(dropped_item.get("item_type")) == "c4":
			found_dropped_c4 = true
			dropped_item.queue_free()
	if not found_dropped_c4:
		_fail("Dropped world item was not the original C4 backpack item.")
		return
	if not bomb.assign_bomb(player):
		_fail("Could not restore the carried C4 after the drop audit.")
		return
	bomb.clear_selection()
	weapon_controller.action_lock_until = 0.0
	weapon_controller.next_fire_time = 0.0
	if not weapon_controller.switch_weapon("glock18"):
		_fail("Could not prepare the starting pistol for the fast-switch audit.")
		return
	var fast_switch_menu := MAIN_MENU_SCRIPT.new() as CS16MainMenu
	fast_switch_menu.weapon_switch_mode = 1
	fast_switch_menu.fast_weapon_switch = true
	preview.set("main_menu", fast_switch_menu)
	var knife_slot_event := InputEventKey.new()
	knife_slot_event.keycode = KEY_3
	knife_slot_event.physical_keycode = KEY_3
	knife_slot_event.pressed = true
	preview.call("_unhandled_input", knife_slot_event)
	if weapon_controller.current_weapon != "knife" or not (preview.get("weapon_selection_candidates") as Array).is_empty():
		_fail("hud_fastswitch=1 did not equip the knife immediately from slot 3.")
		return
	var last_weapon_event := InputEventKey.new()
	last_weapon_event.keycode = KEY_Q
	last_weapon_event.physical_keycode = KEY_Q
	last_weapon_event.pressed = true
	preview.call("_unhandled_input", last_weapon_event)
	if weapon_controller.current_weapon != "glock18":
		_fail("Q did not restore the last selected firearm.")
		return
	preview.call("_unhandled_input", c4_slot_event)
	if not bomb.has_selected_bomb() or not (preview.get("weapon_selection_candidates") as Array).is_empty():
		_fail("hud_fastswitch=1 did not select C4 immediately from slot 5.")
		return
	preview.set("main_menu", null)

	var site_b_shape := site_b.get_node("ConvexShape_0") as CollisionShape3D
	var site_b_local_bounds := site_b_shape.shape.get_debug_mesh().get_aabb()
	var site_b_trigger_center := site_b_local_bounds.get_center()
	var site_b_floor_position := site_b_shape.global_transform * Vector3(site_b_trigger_center.x, site_b_local_bounds.position.y + 0.9, site_b_trigger_center.z)
	player.global_position = site_b_floor_position
	# Let Godot's physics server detect the real overlap; do not fake body_entered.
	for _frame in range(3):
		await physics_frame
	if not site_b.get_overlapping_bodies().has(player):
		_fail("Player did not physically overlap the original B bombsite trigger volume.")
		return
	if bomb.current_bomb_site != "B":
		_fail("Original B bombsite trigger did not identify site B through real physics overlap.")
		return
	movement_state.on_floor = false
	if bomb.begin_plant():
		_fail("C4 was allowed to start planting while airborne.")
		return
	movement_state.on_floor = true
	if not bomb.begin_plant():
		_fail("C4 planting did not start inside bombsite B while grounded.")
		return
	if not is_equal_approx(float(player.get("game_speed_scale")), 1.0 / 320.0):
		_fail("C4 planting did not lock player movement to the original 1-unit-per-second speed.")
		return
	bomb.release_plant_input()
	if bomb.bomb_state != CS16BombController.BombState.CARRIED or not is_equal_approx(float(player.get("game_speed_scale")), original_speed_scale):
		_fail("Releasing primary attack did not cancel C4 planting and restore movement speed.")
		return
	if not bomb.begin_plant():
		_fail("C4 planting could not restart after releasing the attack button.")
		return
	player.global_position += Vector3(0.35, 0.0, 0.0)
	bomb._process(0.0)
	if bomb.bomb_state != CS16BombController.BombState.CARRIED or not is_equal_approx(float(player.get("game_speed_scale")), original_speed_scale):
		_fail("C4 planting did not cancel after the player moved and restore movement speed.")
		return
	player.global_position = site_b.global_position
	if not bomb.begin_plant():
		_fail("C4 could not restart planting after returning to the site.")
		return
	bomb._complete_plant()
	if not is_equal_approx(float(player.get("game_speed_scale")), original_speed_scale):
		_fail("Completing C4 planting did not restore the player's movement speed.")
	var planted_device := preview.get_node_or_null("CS16PlantedC4")
	if bomb.bomb_state != CS16BombController.BombState.PLANTED or not is_instance_valid(planted_device):
		_fail("C4 did not become a planted world object.")
		return
	var planted_model := planted_device.get_node_or_null("OriginalPlantedC4Model") as Node3D
	if planted_model == null:
		_fail("Planted C4 did not use the original CS16 w_c4 world model.")
		return
	var planted_surfaces := _count_mesh_surfaces(planted_model)
	var planted_textured_surfaces := _count_textured_surfaces(planted_model)
	if planted_surfaces < 1 or planted_textured_surfaces != planted_surfaces:
		_fail("Planted C4 original world model has %d textured surfaces out of %d." % [planted_textured_surfaces, planted_surfaces])
		return
	if match_state.finish_round(MATCH_STATE.Team.TERRORISTS) <= 0:
		_fail("Could not close the planting test round.")
		return
	if not match_state.select_team(MATCH_STATE.Team.COUNTER_TERRORISTS) or not match_state.start_round():
		_fail("Could not start CT defuse test round.")
		return
	buy_system.defuse_kit_owned = false
	if not bomb.try_interact() or bomb._defuse_duration != CS16BombController.DEFUSE_SECONDS:
		_fail("Defuse without a kit did not use the 10-second duration.")
		return
	bomb._set_state(CS16BombController.BombState.PLANTED)
	buy_system.defuse_kit_owned = true
	if not bomb.try_interact() or bomb._defuse_duration != CS16BombController.DEFUSE_WITH_KIT_SECONDS:
		_fail("Defuse kit did not reduce defuse time to 5 seconds.")
		return
	bomb._defuse_started_at_msec = Time.get_ticks_msec() - 5000
	bomb._process(0.0)
	if bomb.bomb_state != CS16BombController.BombState.DEFUSED or match_state.round_active:
		_fail("Successful defuse did not end the round for CT.")
		return

	var explosion_state := MATCH_STATE.new()
	explosion_state.select_team(MATCH_STATE.Team.TERRORISTS)
	explosion_state.start_round()
	var explosion_bomb := CS16BombController.new()
	preview.add_child(explosion_bomb)
	explosion_bomb.configure(explosion_state, buy_system, player, preview)
	if not explosion_bomb.assign_bomb(player):
		_fail("Could not assign C4 for explosion test.")
		return
	explosion_bomb.set_bomb_zone("A", true)
	explosion_bomb.toggle_selection()
	if not explosion_bomb.begin_plant():
		_fail("Could not start explosion test planting.")
		return
	explosion_bomb._complete_plant()
	var explosion_damageable := player.get_node("CS16Damageable") as CS16Damageable
	var health_before_explosion := explosion_damageable.health
	explosion_bomb._planted_at_msec = Time.get_ticks_msec() - 35000
	explosion_bomb._process(0.0)
	if explosion_damageable.health >= health_before_explosion or explosion_damageable.is_alive:
		_fail("C4 RadiusDamage did not kill a nearby player after excluding player bodies from the world-occlusion trace.")
		return
	if explosion_bomb.bomb_state != CS16BombController.BombState.EXPLODED or explosion_state.round_active:
		_fail("C4 fuse did not explode and award the round to T.")
		return
	var blast := preview.get_node_or_null("CS16BombBlast") as Node3D
	if blast == null:
		_fail("C4 explosion did not create its visible blast effect.")
		return
	var expected_blast_origin := explosion_bomb.planted_position + Vector3.UP * 1.14
	if blast.global_position.distance_to(expected_blast_origin) > 0.02:
		_fail("C4 blast origin does not match the GoldSrc pev->dmg origin offset.")
		return
	var original_sprite_count := blast.find_children("*", "AnimatedSprite3D", true, false).size()
	var spark_count := blast.find_children("*", "CPUParticles3D", true, false).size()
	if original_sprite_count == 0 and spark_count == 0:
		_fail("C4 blast did not create original sprites or fallback spark particles.")
		return
	if FileAccess.file_exists("res://sprites/original_effects/manifest.json") and original_sprite_count < 4:
		_fail("Original C4 blast did not instantiate all four GoldSrc explosion sprites.")
		return
	if FileAccess.file_exists("res://sprites/original_effects/manifest.json"):
		var sprite_debug: Array[String] = []
		var fexplo_count := 0
		for child in blast.get_children():
			if child is AnimatedSprite3D:
				var sprite_name := String(child.name)
				sprite_debug.append("%s@%s" % [sprite_name, str((child as AnimatedSprite3D).position)])
				if sprite_name.contains("fexplo"):
					fexplo_count += 1
		print("CS16_C4_SPRITE_NODES ", sprite_debug)
		var eexplo := blast.get_node_or_null("Original_eexplo") as AnimatedSprite3D
		var zero_explosion := blast.get_node_or_null("Original_zerogxplode") as AnimatedSprite3D
		if fexplo_count != 2 or eexplo == null or zero_explosion == null:
			_fail("C4 blast sprite composition does not match GoldSrc: expected two fexplo sprites, one eexplo and one zerogxplode.")
			return
		if eexplo.position.length() > 18.2 or zero_explosion.position.length() > 18.2:
			_fail("GoldSrc C4 secondary sprites exceeded the original 512-unit spread.")
			return
	var scorch := preview.get_node_or_null("CS16BombScorch") as Decal
	if scorch == null or scorch.texture_albedo == null:
		_fail("C4 explosion did not create its scorch decal.")
		return
	await create_timer(0.95).timeout
	var smoke := preview.get_node_or_null("CS16BombSmoke") as Node3D
	if smoke == null or smoke.get_child_count() == 0:
		_fail("C4 explosion did not create the delayed GoldSrc smoke effect.")
		return
	if smoke.global_position.distance_to(expected_blast_origin) > 0.02:
		_fail("C4 smoke was not placed at the original GoldSrc explosion origin.")

	preview.queue_free()
	await process_frame
	print("CS16 C4 audit passed: original A/B zones, plant/defuse timing, fuse, round result, GoldSrc sprite composition, scorch decal, spark showers and delayed smoke.")
	quit(0)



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

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
