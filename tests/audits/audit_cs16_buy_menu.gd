extends SceneTree
## Integration audit for CT/T selection, original spawns, buyzone signals and B menu.

const PREVIEW_SCENE := preload("res://scenes/de_dust2_preview.tscn")
const CT := 2


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var preview := PREVIEW_SCENE.instantiate() as Node3D
	if preview == null:
		_fail("Could not instantiate de_dust2 preview.")
		return
	get_root().add_child(preview)
	for _frame in range(3):
		await process_frame
	var sun := preview.get_node_or_null("SunLight") as DirectionalLight3D
	if sun == null:
		_fail("de_dust2 directional sunlight is missing.")
		return
	var expected_sun_direction := Vector3(-0.365998, -0.866025, 0.341008)
	var actual_sun_direction := sun.global_basis * Vector3.FORWARD
	if actual_sun_direction.distance_to(expected_sun_direction) > 0.002:
		_fail("de_dust2 sun direction does not match the original GoldSrc light_environment vector.")
		return
	var state := preview.get("match_state") as CS16MatchState
	var purchases := preview.get("buy_system") as CS16BuySystem
	var menu := preview.get("buy_menu") as CS16BuyMenu
	if purchases.get_items_for_category("pistols", CS16MatchState.Team.COUNTER_TERRORISTS) != ["usp", "p228", "deagle", "fiveseven"]:
		_fail("CT pistol order does not match the classic CS 1.6 buy menu.")
		return
	if purchases.get_items_for_category("pistols", CS16MatchState.Team.TERRORISTS) != ["glock18", "p228", "deagle", "elite"]:
		_fail("T pistol order does not match the classic CS 1.6 buy menu.")
		return
	if purchases.get_items_for_category("rifles", CS16MatchState.Team.COUNTER_TERRORISTS) != ["famas", "scout", "m4a1", "aug", "sg550", "awp"]:
		_fail("CT rifle order does not match the original CS 1.6 BuyRifles_CT.res order.")
		return
	if purchases.get_items_for_category("rifles", CS16MatchState.Team.TERRORISTS) != ["galil", "ak47", "scout", "sg552", "awp", "g3sg1"]:
		_fail("T rifle order does not match the original CS 1.6 BuyRifles_TER.res order.")
		return
	var round_controller := preview.get("round_controller") as CS16RoundController
	var player := preview.get("player") as CharacterBody3D
	var controller := player.get_node("WeaponController") as CS16WeaponController
	var viewmodel := player.get_node("Camera3D/ViewModel") as CS16ViewModel
	if state == null or purchases == null or menu == null or player == null:
		_fail("Preview did not create its team, purchase, menu and player nodes.")
		return
	if state.team != CS16MatchState.Team.NONE or player.is_physics_processing() or player.visible:
		_fail("Player body and viewmodel must stay hidden until team and model selection finish.")
		return
	var crosshair := menu.get("crosshair_root") as Control
	if crosshair == null or crosshair.visible:
		_fail("Classic crosshair must remain hidden while choosing the initial team.")
		return
	var preview_camera := preview.get("preview_camera") as Camera3D
	if preview_camera == null or not preview_camera.current:
		_fail("The neutral map camera must remain active behind initial team selection.")
		return
	var initial_escape := InputEventKey.new()
	initial_escape.keycode = KEY_ESCAPE
	initial_escape.physical_keycode = KEY_ESCAPE
	initial_escape.pressed = true
	preview.call("_unhandled_input", initial_escape)
	if (menu.get("team_panel") as Control).visible or (menu.get("model_panel") as Control).visible or state.team != CS16MatchState.Team.NONE:
		_fail("Escape must close the initial team menu without forcing a team selection.")
		return
	var reopen_team_menu := InputEventKey.new()
	reopen_team_menu.keycode = KEY_M
	reopen_team_menu.physical_keycode = KEY_M
	reopen_team_menu.pressed = true
	preview.call("_unhandled_input", reopen_team_menu)
	if not (menu.get("team_panel") as Control).visible:
		_fail("The unassigned player could not reopen team selection with M after cancelling.")
		return
	var auto_select_button := menu.find_child("AutoSelectTeamButton", true, false) as Button
	if auto_select_button == null or auto_select_button.text != "5 — Auto Select":
		_fail("Team selection is missing the Auto Select option.")
		return
	var audit_t1 := Node.new()
	var audit_t2 := Node.new()
	var audit_ct := Node.new()
	audit_t1.add_to_group("cs16_team_t")
	audit_t2.add_to_group("cs16_team_t")
	audit_ct.add_to_group("cs16_team_ct")
	preview.add_child(audit_t1)
	preview.add_child(audit_t2)
	preview.add_child(audit_ct)
	if not bool(menu.call("handle_selection_key", KEY_5)):
		_fail("The 5 key did not activate Auto Select from the team menu.")
		return
	if int(menu.get("pending_team")) != CS16MatchState.Team.COUNTER_TERRORISTS or not (menu.get("model_panel") as Control).visible:
		_fail("Auto Select did not choose the smaller team and open its model selection.")
		return
	audit_t1.queue_free()
	audit_t2.queue_free()
	audit_ct.queue_free()
	menu.call("hide_team_selection_without_choice")
	await process_frame
	if state.team != CS16MatchState.Team.NONE or (menu.get("team_panel") as Control).visible or (menu.get("model_panel") as Control).visible:
		_fail("Cancelling Auto Select changed the team or left a selection panel open.")
		return
	menu.call("show_team_selection")
	var fps_label := menu.get("fps_label") as Label
	if fps_label == null or not fps_label.visible:
		_fail("In-game FPS counter is missing or hidden by default.")
		return
	menu.call("set_fps_visible", false)
	if fps_label.visible:
		_fail("FPS counter did not hide when disabled.")
		return
	menu.call("set_fps_visible", true)
	if not fps_label.visible:
		_fail("FPS counter did not return when enabled.")
		return
	menu.call("_select_team", CS16MatchState.Team.COUNTER_TERRORISTS)
	var ct_model_list := menu.get("model_list") as VBoxContainer
	if not (menu.get("model_panel") as Control).visible or ct_model_list.get_child_count() != 4:
		_fail("CT model selection must offer exactly four original models.")
		return
	var expected_ct_models := ["SEAL Team 6", "GSG-9", "SAS", "GIGN"]
	for index in range(expected_ct_models.size()):
		var actual_ct_label := (ct_model_list.get_child(index) as Button).text.to_lower()
		if not actual_ct_label.ends_with(expected_ct_models[index].to_lower()):
			_fail("CT model selection order does not match the original four CT models: " + actual_ct_label)
			return
	if not menu.handle_selection_key(KEY_1):
		_fail("Keyboard model selection 1 did not select the first CT model.")
		return
	if state.team != CS16MatchState.Team.COUNTER_TERRORISTS or not state.round_active:
		_fail("CT selection did not start the round.")
		return
	if controller.current_weapon != "usp" or controller.owned_weapons != ["usp"]:
		_fail("CT did not receive only the original USP starting pistol.")
		return
	if not player.is_physics_processing() or not player.visible:
		_fail("Player body and physics did not activate after model selection.")
		return
	await process_frame
	if not crosshair.visible:
		_fail("Classic crosshair did not appear after spawning as CT.")
		return
	menu.call("show_team_selection")
	if not (menu.get("team_panel") as Control).visible:
		_fail("In-match team selection did not open.")
		return
	var escape_team_menu := InputEventKey.new()
	escape_team_menu.keycode = KEY_ESCAPE
	escape_team_menu.pressed = true
	preview.call("_unhandled_input", escape_team_menu)
	if (menu.get("team_panel") as Control).visible or state.team != CS16MatchState.Team.COUNTER_TERRORISTS or not crosshair.visible:
		_fail("Escape must close in-match team selection without changing the current team.")
		return
	menu.call("show_buy_menu")
	var hud_left := menu.get("hud_left_panel") as Control
	var hud_money := menu.get("hud_money_panel") as Control
	var hud_right := menu.get("hud_right_panel") as Control
	if crosshair.visible or hud_left.visible or hud_money.visible or hud_right.visible:
		_fail("Crosshair and all HUD panels, including the money counter, must be hidden while the buy menu is open.")
		return
	menu.call("hide_menu")
	if not crosshair.visible or not hud_left.visible or not hud_money.visible or not hud_right.visible:
		_fail("Crosshair and all HUD panels must return after closing the buy menu.")
		return
	var crosshair_controller := menu.get("crosshair_controller") as CS16Crosshair
	if crosshair_controller == null:
		_fail("Dedicated CS16 crosshair controller is missing.")
		return
	# Dynamic crosshair uses the GoldSrc movement state, not the potentially stale
	# CharacterBody3D floor flag. A stationary pistol crosshair is 8 px, crouched 4 px.
	var movement_state: Variant = player.get("state")
	movement_state.on_floor = true
	movement_state.is_crouched = true
	player.velocity = Vector3.ZERO
	crosshair_controller.set("_weapon_name", "usp")
	crosshair_controller.set("_last_fire_time", float(controller.last_fire_time))
	crosshair_controller.set("_distance", 0.0)
	menu.call("_update_crosshair", 0.0)
	if not is_equal_approx(float(crosshair_controller.get("_distance")), 4.0):
		_fail("Crouching did not shrink the original CS16 pistol crosshair to its crouched gap.")
		return
	movement_state.is_crouched = false
	crosshair_controller.set("_distance", 0.0)
	menu.call("_update_crosshair", 0.0)
	if not is_equal_approx(float(crosshair_controller.get("_distance")), 8.0):
		_fail("A stationary standing player incorrectly receives the moving crosshair expansion.")
		return
	# The live frame loop must pass delta so recoil gap and alpha recover after firing.
	crosshair_controller.set("_distance", 15.0)
	crosshair_controller.set("_alpha", 120.0)
	crosshair_controller.set("_last_fire_time", float(controller.last_fire_time))
	menu.call("_update_crosshair", 1.0 / 60.0)
	if float(crosshair_controller.get("_distance")) >= 15.0 or float(crosshair_controller.get("_alpha")) <= 120.0:
		_fail("Dynamic crosshair recoil gap and alpha did not recover when supplied with frame delta.")
		return
	await physics_frame
	var buyzone := preview.get_node_or_null("de_dust2/func_buyzone_29/Volume") as Area3D
	if buyzone == null or not buyzone.monitoring or (buyzone.collision_mask & player.collision_layer) == 0:
		_fail("Original CT buyzone Area3D is not configured to detect the player's collision layer.")
		return
	if not buyzone.get_overlapping_bodies().has(player):
		_fail("Player did not physically overlap the original CT buyzone after spawning.")
		return
	if not purchases.in_buy_zone or purchases.buy_zone_team != CT:
		_fail("Entering the original CT buyzone did not enable purchases.")
		return
	var buy_key := InputEventKey.new()
	buy_key.keycode = KEY_B
	buy_key.physical_keycode = KEY_B
	buy_key.pressed = true
	preview.call("_unhandled_input", buy_key)
	if not menu.visible_menu:
		_fail("B did not open the buy menu.")
		return
	# Use a controlled balance to verify the exact $3100 purchase deduction.
	state.money = 800
	state.add_money(4000)
	if not (menu.get("category_row") as Control).visible or (menu.get("item_scroll") as ScrollContainer).visible or (menu.get("category_row") as Control).get_child_count() != 8:
		_fail("Buy menu must open on the eight-category selection screen.")
		return
	var buy_category_grid := menu.get("category_row") as Control
	var buy_panel := menu.get("buy_panel") as PanelContainer
	var buy_panel_style := buy_panel.get_theme_stylebox("panel") as StyleBoxFlat if buy_panel != null else null
	if buy_panel == null or buy_panel.custom_minimum_size != Vector2(552.0, 448.0) or buy_panel_style == null or buy_panel_style.bg_color.a < 0.9:
		_fail("Buy menu must use the original 552x448 square-corner panel.")
		return
	if buy_panel.position.distance_to(Vector2(50.0, 10.0)) > 1.0:
		_fail("Buy menu root must match the original VGUI panel position.")
		return
	var first_category_button := buy_category_grid.get_child(0) as Button
	var autobuy_button := menu.get("autobuy_button") as Button
	var rebuy_button := menu.get("rebuy_button") as Button
	var category_cancel := menu.get("category_back_button") as Button
	if first_category_button == null or first_category_button.position.distance_to(Vector2(76.0, 116.0)) > 1.0 or first_category_button.custom_minimum_size != Vector2(148.0, 20.0):
		_fail("Buy category buttons do not match the original MainBuyMenu.res coordinates and dimensions.")
		return
	if autobuy_button == null or rebuy_button == null or autobuy_button.position.distance_to(Vector2(249.0, 116.0)) > 1.0 or rebuy_button.position.distance_to(Vector2(249.0, 148.0)) > 1.0 or category_cancel == null or category_cancel.position.distance_to(Vector2(76.0, 380.0)) > 1.0:
		_fail("Autobuy, Rebuy or Cancel buttons do not match the original MainBuyMenu.res layout.")
		return
	if not autobuy_button.visible or not rebuy_button.visible or not rebuy_button.disabled:
		_fail("Autobuy must be available and Rebuy disabled before the first purchase.")
		return
	if not menu.handle_selection_key(KEY_4) or menu.get("selected_category") != "rifles":
		_fail("Numeric category shortcut 4 did not open the rifle submenu.")
		return
	if (menu.get("category_row") as Control).visible or not (menu.get("item_scroll") as ScrollContainer).visible or not (menu.get("item_info_panel") as PanelContainer).visible:
		_fail("Selecting a buy category did not switch to the original item list and item information panel.")
		return
	if menu.item_list.get_child_count() == 0:
		_fail("The rifle category did not populate purchase buttons.")
		return
	var famas_button := menu.item_list.get_child(0) as Button
	if famas_button == null or famas_button.disabled or not famas_button.text.contains("FAMAS"):
		_fail("The first CT rifle must be FAMAS, matching BuyRifles_CT.res.")
		return
	if not menu.handle_selection_key(KEY_1):
		_fail("Buy menu numeric shortcut 1 did not purchase the first rifle.")
		return
	if controller.current_weapon != "famas" or state.money != 2550:
		_fail("Buy menu did not purchase and equip the first CT rifle FAMAS for $2250.")
		return
	if controller.owned_weapons != ["usp", "famas"]:
		_fail("Buy menu did not preserve the pistol while adding one primary weapon.")
		return
	controller.reserve["famas"] = 20
	menu.call("_select_category", "primary_ammo")
	if menu.item_list.get_child_count() != 1 or (menu.item_list.get_child(0) as Button).disabled:
		_fail("Primary ammo purchase is unavailable while owning a primary weapon with reserve capacity.")
		return
	if not menu.handle_selection_key(KEY_1) or controller.reserve["famas"] != 90 or state.money != 2490:
		_fail("Primary ammo purchase did not refill the owned FAMAS for $60.")
		return
	controller.reserve["usp"] = 10
	menu.call("_select_category", "secondary_ammo")
	if menu.item_list.get_child_count() != 1 or (menu.item_list.get_child(0) as Button).disabled:
		_fail("Secondary ammo purchase is unavailable while owning a pistol with reserve capacity.")
		return
	if not menu.handle_selection_key(KEY_1) or controller.reserve["usp"] != 100 or state.money != 2470:
		_fail("Secondary ammo purchase did not refill the owned USP for $20.")
		return
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	if not controller.switch_to_slot(2) or controller.current_weapon != "usp":
		_fail("Classic weapon slot 2 did not select the owned pistol.")
		return
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	if not controller.switch_to_slot(1) or controller.current_weapon != "famas":
		_fail("Classic weapon slot 1 did not select the owned primary weapon.")
		return
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	if not controller.switch_to_slot(3) or controller.current_weapon != "knife" or viewmodel.weapon_name != "knife":
		_fail("Classic weapon slot 3 did not equip the original knife viewmodel.")
		return
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	if not controller.cycle_owned_weapon(1) or controller.current_weapon != "usp":
		_fail("Mouse-wheel weapon cycling did not wrap from knife to the next owned firearm.")
		return
	controller.action_lock_until = 0.0
	controller.next_fire_time = 0.0
	if not controller.switch_to_slot(1) or controller.current_weapon != "famas":
		_fail("Primary weapon slot could not be restored after wheel cycling.")
		return
	if menu.get_item_purchase_sound_path("kevlar", CS16MatchState.Team.COUNTER_TERRORISTS) != "res://sound/items/kevlar.wav":
		_fail("CT armor purchase did not resolve to the original CT Kevlar voice.")
		return
	if menu.get_item_purchase_sound_path("vesthelm", CS16MatchState.Team.TERRORISTS) != "res://sound/items/tr_kevlar.wav":
		_fail("T armor purchase did not resolve to the original T Kevlar voice.")
		return
	menu.call("_purchase", "kevlar")
	var damageable := player.get_node("CS16Damageable") as CS16Damageable
	var item_audio := menu.get("_item_audio") as AudioStreamPlayer
	if damageable == null or damageable.armor != 100.0 or item_audio == null or item_audio.stream == null or item_audio.stream.resource_path != "res://sound/items/kevlar.wav":
		_fail("Kevlar purchase did not apply armor and load the original equipment purchase sound.")
		return
	damageable.health = 87.0
	await process_frame
	await process_frame
	var hud_text := (menu.get("hud_label") as Label).text
	if not hud_text.contains("HP 87") or not hud_text.contains("AP 100") or not hud_text.contains("$1820") or not hud_text.contains("FAMAS") or not hud_text.contains("25/90") or not hud_text.contains(state.get_score_text()):
		_fail("CS16 HUD is missing health, armor, money, weapon ammo or team score.")
		return
	if round_controller == null or not hud_text.contains(round_controller.get_hud_text()):
		_fail("CS16 HUD is missing the active round timer.")
		return
	if not menu.handle_selection_key(KEY_ESCAPE) or not (menu.get("category_row") as Control).visible:
		_fail("Escape from an item submenu did not return to category selection.")
		return
	if rebuy_button.disabled:
		_fail("Rebuy should become available after a successful purchase.")
		return
	if not menu.handle_selection_key(KEY_ESCAPE) or menu.visible_menu:
		_fail("Escape from category selection did not close the buy menu.")
		return
	var radar := menu.get("radar") as CS16Radar
	if radar == null or radar.map_root == null or radar.map_bounds.size.x <= 0.0 or radar.map_bounds.size.z <= 0.0:
		_fail("The HUD radar did not capture the de_dust2 map bounds.")
		return
	if not radar.visible:
		_fail("The HUD radar is not visible during an active round.")
		return
	var radar_texture_mode := radar.find_child("RadarMapTexture", true, false) as TextureRect
	var radar_panel_style := radar.get("_radar_panel_style") as StyleBoxFlat
	menu.call("set_radar_solid", true)
	if radar_panel_style == null or radar_panel_style.bg_color.a < 0.9 or radar_texture_mode == null or radar_texture_mode.modulate.a < 0.99:
		_fail("Solid radar mode did not apply an opaque map and background.")
		return
	menu.call("set_radar_solid", false)
	if radar_panel_style.bg_color.a > 0.5 or radar_texture_mode.modulate.a > 0.8:
		_fail("Translucent radar mode did not restore the transparent map presentation.")
		return
	menu.call("set_hud_enabled", false)
	if radar.visible or crosshair.visible or hud_left.visible or hud_money.visible or hud_right.visible:
		_fail("The advanced HUD visibility setting did not hide the live HUD and radar.")
		return
	menu.call("set_hud_enabled", true)
	if not radar.visible or not crosshair.visible or not hud_left.visible or not hud_money.visible or not hud_right.visible:
		_fail("The advanced HUD visibility setting did not restore the live HUD and radar.")
		return
	menu.call("set_crosshair_settings", Color(1.0, 0.18, 0.12), 1.25, false, false)
	menu.call("_update_crosshair")
	var crosshair_segments: Array = menu.get("crosshair_segments")
	if crosshair_segments.size() != 4 or (crosshair_segments[0] as ColorRect).color != Color(1.0, 0.18, 0.12, 1.0) or absf((crosshair_segments[0] as ColorRect).size.x - 1.0) > 0.01:
		_fail("The gameplay HUD did not apply the selected crosshair color, opacity and size.")
		return
	menu.call("set_crosshair_settings", Color(50.0 / 255.0, 250.0 / 255.0, 50.0 / 255.0), 1.0, true, true)
	var hud_health_icon := menu.find_child("HUDHealthIcon", true, false) as TextureRect
	var hud_health_digits := menu.find_child("HUDHealthDigits", true, false) as HBoxContainer
	var hud_timer_icon := menu.find_child("HUDTimerIcon", true, false) as TextureRect
	var hud_timer_digits := menu.find_child("HUDTimerDigits", true, false) as HBoxContainer
	var hud_timer_panel := menu.get("hud_top_panel") as Control
	var expected_health_digit_count := str(int(round(damageable.health))).length()
	if hud_health_icon == null or hud_health_digits == null or hud_timer_icon == null or hud_timer_digits == null or hud_timer_panel == null or hud_health_digits.get_child_count() != expected_health_digit_count or hud_timer_digits.get_child_count() == 0:
		_fail("Original CS16 sprite-based health and timer HUD elements were not created.")
		return
	var viewport_height := menu.get_viewport().get_visible_rect().size.y
	if state.round_active and (not hud_timer_panel.visible or not hud_timer_icon.visible or absf(hud_timer_icon.get_global_rect().position.y - (viewport_height - 38.0)) > 2.0):
		_fail("Original CS16 round timer is not aligned to the bottom-center HUD baseline.")
		return
	var radar_viewport := radar.get("_subviewport") as SubViewport
	var radar_camera := radar.get("_camera") as Camera3D
	var radar_content := radar.get("_radar_content") as Control
	if radar.size != Vector2(240.0, 240.0) or radar_content == null or radar_content.size != Vector2(240.0, 240.0):
		_fail("The CS16 radar must use the enlarged 240px outer footprint and matching 240px map texture.")
		return
	var money_digits := menu.find_child("HUDMoneyDigits", true, false) as HBoxContainer
	var money_group := money_digits.get_parent() as Control if money_digits != null else null
	var ammo_group := menu.get("hud_right_panel") as Control
	if money_group == null or ammo_group == null or money_group.anchor_right != 1.0 or money_group.anchor_bottom != 1.0:
		_fail("The money counter must use the bottom-right HUD anchor.")
		return
	if absf(money_group.offset_right - ammo_group.offset_right) > 0.01 or money_group.offset_bottom >= ammo_group.offset_top:
		_fail("The money counter must align to the right edge and sit directly above the ammo counter.")
		return
	var radar_texture := radar.find_child("RadarMapTexture", true, false) as TextureRect
	var radar_filter := radar.get("_radar_filter_material") as ShaderMaterial
	if radar_texture == null or radar_filter == null or radar_filter.shader == null:
		_fail("The CS16 radar map is missing its monochrome presentation filter resource.")
		return
	if RenderingServer.get_current_rendering_method() != &"dummy" and radar_texture.material != radar_filter:
		_fail("The CS16 radar map did not apply its monochrome filter in a rendered session.")
		return
	if radar_viewport == null or radar_viewport.own_world_3d:
		_fail("The radar SubViewport must inherit the active map World3D.")
		return
	if radar_camera == null or not radar_camera.current or (radar_camera.cull_mask & 3) != 3:
		_fail("The radar top-down camera is not active or does not include the map visual layers.")
		return
	var radar_top_left := radar.call("_world_to_radar", Vector3(radar.map_bounds.position.x, 0.0, radar.map_bounds.position.z)) as Vector2
	var radar_bottom_right := radar.call("_world_to_radar", Vector3(radar.map_bounds.position.x + radar.map_bounds.size.x, 0.0, radar.map_bounds.position.z + radar.map_bounds.size.z)) as Vector2
	var radar_center := radar.map_bounds.position + radar.map_bounds.size * 0.5
	var projection_scale := float(CS16Radar.RADAR_PIXELS) / radar_camera.size
	var expected_top_left := Vector2(
		CS16Radar.RADAR_PIXELS * 0.5 + (radar.map_bounds.position.x - radar_center.x) * projection_scale,
		CS16Radar.RADAR_PIXELS * 0.5 + (radar.map_bounds.position.z - radar_center.z) * projection_scale
	)
	var expected_bottom_right := Vector2(
		CS16Radar.RADAR_PIXELS * 0.5 + (radar.map_bounds.position.x + radar.map_bounds.size.x - radar_center.x) * projection_scale,
		CS16Radar.RADAR_PIXELS * 0.5 + (radar.map_bounds.position.z + radar.map_bounds.size.z - radar_center.z) * projection_scale
	)
	if radar_top_left.distance_to(expected_top_left) > 0.01 or radar_bottom_right.distance_to(expected_bottom_right) > 0.01 or radar_top_left.x >= radar_bottom_right.x or radar_top_left.y >= radar_bottom_right.y:
		_fail("Radar player/C4 marker coordinates do not match the square top-down camera projection.")
		return
	var scoreboard := menu.get("scoreboard") as CS16Scoreboard
	var tab_down := InputEventKey.new()
	tab_down.keycode = KEY_TAB
	tab_down.physical_keycode = KEY_TAB
	tab_down.pressed = true
	preview.call("_unhandled_input", tab_down)
	if scoreboard == null or not scoreboard.visible:
		_fail("Holding Tab did not display the classic scoreboard.")
		return
	var scoreboard_name := scoreboard.find_child("ScoreboardPlayerName_2", true, false) as Label
	if scoreboard_name == null or scoreboard_name.text != "Player":
		_fail("Scoreboard did not display the local player's configured name.")
		return
	var empty_team_grid := scoreboard.find_child("ScoreboardTeamGrid_1", true, false) as GridContainer
	var local_team_grid := scoreboard.find_child("ScoreboardTeamGrid_2", true, false) as GridContainer
	if empty_team_grid == null or empty_team_grid.visible or local_team_grid == null or not local_team_grid.visible or scoreboard.find_child("ScoreboardHint", true, false) != null or scoreboard.find_child("ScoreboardRoundStatus", true, false) != null:
		_fail("Scoreboard must hide empty team rows and omit the non-original hold hint.")
		return
	var deaths_before := state.player_deaths
	menu.call("_on_local_player_died", player)
	if state.player_deaths != deaths_before + 1:
		_fail("Local player death was not recorded in scoreboard statistics.")
		return
	var scoreboard_deaths := scoreboard.find_child("ScoreboardDeaths_2", true, false) as Label
	if scoreboard_deaths == null or scoreboard_deaths.text != str(state.player_deaths):
		_fail("Scoreboard did not refresh the local death count.")
		return
	tab_down.pressed = false
	preview.call("_unhandled_input", tab_down)
	if scoreboard.visible:
		_fail("Releasing Tab did not close the classic scoreboard.")
		return

	var radio := preview.get("radio_controller") as CS16RadioController
	if radio == null:
		_fail("The integrated match is missing its radio controller.")
		return
	var radio_messages: Array[String] = []
	radio.command_sent.connect(func(message: String, _audio_path: String) -> void:
		radio_messages.append(message)
	)
	var radio_menu_data: Dictionary = CS16RadioController.RADIO_MENUS
	for menu_index in [1, 2, 3]:
		var menu_data: Dictionary = radio_menu_data[menu_index]
		var commands: Array = menu_data["commands"]
		for command_index in range(commands.size()):
			var command: Dictionary = commands[command_index]
			var audio_path := radio.get_command_audio_path(menu_index, command_index + 1, state.team)
			if audio_path.is_empty() or not ResourceLoader.exists(audio_path):
				_fail("Radio command audio is missing for menu %d, option %d: %s" % [menu_index, command_index + 1, audio_path])
				return
		radio.open_menu(menu_index)
		if not radio.is_menu_open():
			_fail("Radio menu %d did not open for an active CT player." % menu_index)
			return
		if menu_index == 1:
			var physical_choice := InputEventKey.new()
			physical_choice.keycode = KEY_9
			physical_choice.physical_keycode = KEY_1
			physical_choice.pressed = true
			preview.call("_unhandled_input", physical_choice)
		else:
			if not radio.handle_menu_key(KEY_1):
				_fail("Radio menu %d did not accept its first command." % menu_index)
				return
		if radio.is_menu_open() or radio_messages.size() != menu_index:
			_fail("Radio menu %d did not send its command and close." % menu_index)
			return
	if radio_messages.size() != 3 or not radio_messages[0].contains("Player:"):
		_fail("Radio commands did not publish player-labelled messages.")
		return
	var team_menu_key := InputEventKey.new()
	team_menu_key.keycode = KEY_M
	team_menu_key.physical_keycode = KEY_M
	team_menu_key.pressed = true
	preview.call("_unhandled_input", team_menu_key)
	if not (menu.get("team_panel") as Control).visible:
		_fail("M did not reopen the in-match team selection menu.")
		return
	if not menu.handle_selection_key(KEY_6) or state.team != CS16MatchState.Team.SPECTATOR:
		_fail("Team menu option 6 did not enter spectator mode.")
		return
	await process_frame
	if player.visible or player.is_physics_processing() or crosshair.visible or not preview_camera.current:
		_fail("Spectator mode did not hide the player, hide the crosshair and activate the free camera.")
		return
	var spectator_camera_start := preview_camera.global_position
	Input.action_press("cs_move_forward")
	preview.call("_process", 0.1)
	Input.action_release("cs_move_forward")
	if preview_camera.global_position.distance_to(spectator_camera_start) < 0.1:
		_fail("Spectator free camera did not move with the forward control.")
		return
	var spectator_rotation_start := preview_camera.rotation.y
	preview.call("_rotate_debug_camera", Vector2(30.0, 0.0), 1.0)
	if absf(wrapf(preview_camera.rotation.y - spectator_rotation_start, -PI, PI)) < 0.01:
		_fail("Spectator free camera rotation did not respond to mouse movement.")
		return
	preview.call("_unhandled_input", team_menu_key)
	if not (menu.get("team_panel") as Control).visible:
		_fail("Spectator could not reopen the team menu to rejoin.")
		return
	if not menu.handle_selection_key(KEY_2) or not menu.handle_selection_key(KEY_4):
		_fail("Spectator could not choose T and the fourth T model.")
		return
	await process_frame
	if state.team != CS16MatchState.Team.TERRORISTS or menu.selected_model != "guerilla" or not player.visible or not crosshair.visible:
		_fail("Spectator could not rejoin T as Guerilla with the classic crosshair restored.")
		return
	menu.hide_menu()
	var grenade_controller = preview.get("grenade_controller")

	# Return to CT and start a fresh buy timer before testing autobuy/rebuy.
	menu.call("_select_team", CS16MatchState.Team.COUNTER_TERRORISTS)
	var autobuy_ct_model_list := menu.get("model_list") as VBoxContainer
	if autobuy_ct_model_list == null or autobuy_ct_model_list.get_child_count() == 0:
		_fail("CT model selection was not available for the Autobuy audit.")
		return
	(autobuy_ct_model_list.get_child(0) as Button).pressed.emit()
	await process_frame

	# Verify the original autobuy.txt priority and rebuy.txt loadout restoration.
	controller.set_starting_weapon("usp")
	damageable.armor = 0.0
	damageable.has_helmet = false
	purchases.defuse_kit_owned = false
	state.money = 16000
	purchases.set_buy_zone(CS16MatchState.Team.COUNTER_TERRORISTS, true)
	menu.show_buy_menu()
	if autobuy_button.disabled:
		_fail("Autobuy should be enabled in the CT buyzone during buy time.")
		return
	print("CS16 buy-menu audit: starting Autobuy")
	autobuy_button.pressed.emit()
	print("CS16 buy-menu audit: Autobuy returned")
	if controller.current_weapon != "m4a1" or not purchases.defuse_kit_owned or not damageable.has_helmet or damageable.armor != 100.0 or controller.reserve["usp"] != 100 or state.money != 11680 or rebuy_button.disabled:
		_fail("Autobuy did not follow the original priority file and purchase the CT loadout.")
		return
	controller.set_starting_weapon("usp")
	damageable.armor = 0.0
	damageable.has_helmet = false
	purchases.defuse_kit_owned = false
	state.money = 16000
	print("CS16 buy-menu audit: starting Rebuy")
	rebuy_button.pressed.emit()
	print("CS16 buy-menu audit: Rebuy returned")
	if controller.current_weapon != "m4a1" or not purchases.defuse_kit_owned or not damageable.has_helmet or damageable.armor != 100.0 or controller.reserve["usp"] != 100 or state.money != 11680:
		_fail("Rebuy did not restore the previously purchased loadout from the original rebuy order.")
		return
	menu.hide_menu()
	preview.queue_free()
	await process_frame

	var t_preview := PREVIEW_SCENE.instantiate() as Node3D
	if t_preview == null:
		_fail("Could not instantiate de_dust2 for the T buyzone audit.")
		return
	get_root().add_child(t_preview)
	for _frame in range(3):
		await process_frame
	var t_state := t_preview.get("match_state") as CS16MatchState
	var t_purchases := t_preview.get("buy_system") as CS16BuySystem
	var t_menu := t_preview.get("buy_menu") as CS16BuyMenu
	var t_player := t_preview.get("player") as CharacterBody3D
	var t_controller := t_player.get_node("WeaponController") as CS16WeaponController
	if t_state == null or t_purchases == null or t_menu == null or t_player == null:
		_fail("T preview did not create its match and purchase systems.")
		return
	t_menu.call("_select_team", CS16MatchState.Team.TERRORISTS)
	var t_model_list := t_menu.get("model_list") as VBoxContainer
	if not (t_menu.get("model_panel") as Control).visible or t_model_list.get_child_count() != 4:
		_fail("T model selection must offer exactly four original models.")
		return
	var expected_t_models := ["Phoenix Connexion", "L337 Krew", "Arctic Avengers", "Guerilla Warfare"]
	for index in range(expected_t_models.size()):
		var actual_t_label := (t_model_list.get_child(index) as Button).text.to_lower()
		if not actual_t_label.ends_with(expected_t_models[index].to_lower()):
			_fail("T model selection order does not match the original four T models: " + actual_t_label)
			return
	if not t_menu.handle_selection_key(KEY_2):
		_fail("Keyboard model selection 2 did not select Leet.")
		return
	for _frame in range(3):
		await physics_frame
	var t_buyzone := t_preview.get_node_or_null("de_dust2/func_buyzone_30/Volume") as Area3D
	if t_buyzone == null or not t_buyzone.get_overlapping_bodies().has(t_player):
		var zone_position := t_buyzone.global_position if t_buyzone != null else Vector3.ZERO
		var overlap_count := t_buyzone.get_overlapping_bodies().size() if t_buyzone != null else -1
		print("T buyzone diagnostic: player=", t_player.global_position, " player_layer=", t_player.collision_layer, " zone_position=", zone_position, " zone_mask=", t_buyzone.collision_mask if t_buyzone != null else -1, " overlaps=", overlap_count)
		_fail("T player did not physically overlap the original T buyzone after spawning.")
		return
	if not t_purchases.in_buy_zone or t_purchases.buy_zone_team != CS16MatchState.Team.TERRORISTS:
		_fail("Original T buyzone did not enable T purchases.")
		return
	var t_buy_key := InputEventKey.new()
	t_buy_key.keycode = KEY_B
	t_buy_key.physical_keycode = KEY_B
	t_buy_key.pressed = true
	t_preview.call("_unhandled_input", t_buy_key)
	t_menu.call("_select_category", "rifles")
	var galil_button := t_menu.item_list.get_child(0) as Button
	if galil_button == null or galil_button.disabled or not galil_button.text.contains("Galil"):
		_fail("The first T rifle must be Galil, matching BuyRifles_TER.res.")
		return
	galil_button.pressed.emit()
	if t_controller.current_weapon != "galil" or t_state.money != 14000:
		_fail("T buy menu did not purchase and equip Galil for $2000.")
		return
	t_menu.hide_menu()
	t_purchases.nightvision_owned = true
	var nightvision_key := InputEventKey.new()
	nightvision_key.keycode = KEY_N
	nightvision_key.physical_keycode = KEY_N
	nightvision_key.pressed = true
	t_preview.call("_unhandled_input", nightvision_key)
	var gamma_material := t_preview.get("_gamma_material") as ShaderMaterial
	if not t_purchases.nightvision_active or gamma_material == null or not bool(gamma_material.get_shader_parameter("nightvision_enabled")):
		_fail("N did not enable the owned CS16 Night Vision screen effect.")
		return
	t_preview.call("_unhandled_input", nightvision_key)
	if t_purchases.nightvision_active or bool(gamma_material.get_shader_parameter("nightvision_enabled")):
		_fail("N did not disable the CS16 Night Vision screen effect.")
		return
	t_preview.queue_free()
	await process_frame
	print("CS16 buy-menu integration audit passed: original category/item order, VGUI positions, Autobuy/Rebuy priorities, CT/T purchases and HUD state.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
