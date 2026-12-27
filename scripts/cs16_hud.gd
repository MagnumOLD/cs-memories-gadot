extends RefCounted
class_name CS16HUD
## Owns the classic in-game HUD, scoreboard, radar, crosshair and weapon selection overlay.

const MATCH_STATE_SCRIPT := preload("res://scripts/cs16_match_state.gd")
const HUD_ATLAS_3 := preload("res://sprites/original_hud/640hud3.png")
const HUD_ATLAS_7 := preload("res://sprites/original_hud/640hud7.png")
const WEAPON_SELECTION_REGION := Rect2(0, 180, 170, 45)
const CROSSHAIR_SCRIPT := preload("res://scripts/cs16_crosshair.gd")
const BUCKET_REGIONS := [Rect2(168, 72, 20, 20), Rect2(188, 72, 20, 20), Rect2(208, 72, 20, 20), Rect2(168, 92, 20, 20), Rect2(188, 92, 20, 20)]
const HUD_NUMBER_X: Array[int] = [0, 23, 47, 70, 95, 119, 144, 169, 192, 216]
const HUD_TINT := Color(1.0, 0.82, 0.32, 1.0)
const WEAPON_ICON_ALIASES := {"mp5": "mp5navy"}

var match_state: CS16MatchState
var weapon_controller: CS16WeaponController
var damageable: CS16Damageable
var player: CharacterBody3D
var grenade_controller
var bomb_controller
var round_controller
var hud_label: Label
var hud_health_label: Label
var hud_armor_label: Label
var hud_money_label: Label
var hud_weapon_label: Label
var hud_ammo_label: Label
var hud_round_label: Label
var hud_objective_label: Label
var hud_left_panel: Control
var hud_right_panel: Control
var hud_top_panel: Control
var hud_health_digits: HBoxContainer
var hud_armor_digits: HBoxContainer
var hud_money_digits: HBoxContainer
var hud_money_panel: Control
var hud_ammo_magazine_digits: HBoxContainer
var hud_ammo_reserve_digits: HBoxContainer
var hud_timer_digits: HBoxContainer
var fps_label: Label
var scoreboard: CS16Scoreboard
var radar: CS16Radar
var crosshair_controller: CS16Crosshair
var crosshair_root: Control
var crosshair_segments: Array[ColorRect] = []
var crosshair_material: CanvasItemMaterial
var crosshair_color := Color(0.0, 1.0, 0.0)
var crosshair_size_scale := 1.0
var crosshair_translucent := true
var crosshair_dynamic := true
var hud_draw_enabled := true
var weapon_selection_panel: Control
var weapon_selection_rows: VBoxContainer
var weapon_selection_bucket_icons: Array[TextureRect] = []
var weapon_selection_index := 0
var _weapon_icon_manifest: Dictionary = {}
var weapon_selection_slot := 0
var weapon_selection_items: Array[String] = []
var fps_visible := true
var gameplay_overlay_enabled := true
var buy_menu_visible := false
var team_selection_visible := false
var model_selection_visible := false
var fps_timer: Timer


func configure(state: CS16MatchState, controller: CS16WeaponController,
		player_damageable: CS16Damageable, controlled_player: CharacterBody3D,
		grenade_items = null, bomb_items = null, round_items = null) -> void:
	match_state = state
	weapon_controller = controller
	damageable = player_damageable
	player = controlled_player
	grenade_controller = grenade_items
	bomb_controller = bomb_items
	round_controller = round_items
	if damageable != null and not damageable.died.is_connected(_on_local_player_died):
		damageable.died.connect(_on_local_player_died)


func build(parent: Control) -> void:
	hud_label = Label.new()
	hud_label.name = "HUDStateText"
	hud_label.visible = false
	parent.add_child(hud_label)
	build_classic_hud(parent)
	radar = CS16Radar.new()
	radar.name = "ClassicRadar"
	parent.add_child(radar)
	var map_root := parent.get_tree().root.find_child("de_dust2", true, false) as Node3D
	radar.configure(map_root, player, bomb_controller)
	scoreboard = CS16Scoreboard.new()
	scoreboard.name = "ClassicScoreboard"
	parent.add_child(scoreboard)
	scoreboard.configure(match_state, damageable, round_controller, bomb_controller)
	fps_label = Label.new()
	fps_label.name = "FPSCounter"
	fps_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	fps_label.offset_left = -118.0
	fps_label.offset_top = 16.0
	fps_label.offset_right = -18.0
	fps_label.offset_bottom = 42.0
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps_label.add_theme_font_size_override("font_size", 16)
	fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_label.text = "FPS: --"
	parent.add_child(fps_label)
	crosshair_controller = CROSSHAIR_SCRIPT.new() as CS16Crosshair
	crosshair_controller.name = "CS16Crosshair"
	crosshair_controller.configure(match_state, player, weapon_controller, grenade_controller, bomb_controller)
	parent.add_child(crosshair_controller)
	crosshair_root = crosshair_controller
	crosshair_segments = crosshair_controller.segments
	crosshair_material = crosshair_controller.crosshair_material
	var manifest_value: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://sprites/original_hud/manifest.json"))
	if manifest_value is Dictionary:
		_weapon_icon_manifest = (manifest_value as Dictionary).get("weapon_icons", {})
	weapon_selection_panel = Control.new()
	weapon_selection_panel.name = "WeaponSelectionPanel"
	weapon_selection_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	weapon_selection_panel.offset_left = 264.0
	weapon_selection_panel.offset_top = 10.0
	weapon_selection_panel.offset_right = 444.0
	weapon_selection_panel.offset_bottom = 270.0
	weapon_selection_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(weapon_selection_panel)
	var bucket_row := HBoxContainer.new()
	bucket_row.name = "WeaponSelectionBuckets"
	bucket_row.add_theme_constant_override("separation", 5)
	bucket_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_selection_panel.add_child(bucket_row)
	for bucket_region in BUCKET_REGIONS:
		var bucket_texture := AtlasTexture.new()
		bucket_texture.atlas = HUD_ATLAS_7
		bucket_texture.region = bucket_region
		var bucket_icon := TextureRect.new()
		bucket_icon.texture = bucket_texture
		bucket_icon.custom_minimum_size = Vector2(20.0, 20.0)
		bucket_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bucket_icon.stretch_mode = TextureRect.STRETCH_SCALE
		bucket_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bucket_row.add_child(bucket_icon)
		weapon_selection_bucket_icons.append(bucket_icon)
	weapon_selection_rows = VBoxContainer.new()
	weapon_selection_rows.name = "WeaponSelectionRows"
	weapon_selection_rows.position = Vector2(0.0, 25.0)
	weapon_selection_rows.add_theme_constant_override("separation", 2)
	weapon_selection_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_selection_panel.add_child(weapon_selection_rows)
	weapon_selection_panel.visible = false
	fps_timer = Timer.new()
	fps_timer.name = "FPSUpdateTimer"
	fps_timer.wait_time = 0.25
	fps_timer.one_shot = false
	fps_timer.autostart = true
	fps_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	fps_timer.timeout.connect(_update_fps_label)
	parent.add_child(fps_timer)


func set_scoreboard_visible(enabled: bool, is_buy_menu_visible: bool, is_team_selection_visible: bool, is_model_selection_visible: bool) -> void:
	buy_menu_visible = is_buy_menu_visible
	team_selection_visible = is_team_selection_visible
	model_selection_visible = is_model_selection_visible
	if scoreboard == null:
		return
	var can_show := enabled and hud_draw_enabled and gameplay_overlay_enabled and match_state != null and match_state.team != MATCH_STATE_SCRIPT.Team.NONE and not buy_menu_visible and not team_selection_visible and not model_selection_visible
	scoreboard.set_held(can_show)
	if radar != null:
		var playable_team := match_state != null and match_state.team in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS]
		radar.visible = hud_draw_enabled and gameplay_overlay_enabled and playable_team and not scoreboard.visible
	_update_crosshair()


func set_gameplay_overlay_visible(enabled: bool, is_buy_menu_visible: bool, is_team_selection_visible: bool, is_model_selection_visible: bool) -> void:
	buy_menu_visible = is_buy_menu_visible
	team_selection_visible = is_team_selection_visible
	model_selection_visible = is_model_selection_visible
	gameplay_overlay_enabled = enabled
	if not enabled and scoreboard != null:
		scoreboard.set_held(false)
	var playable_team := match_state != null and match_state.team in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS]
	var draw_hud := enabled and hud_draw_enabled
	if radar != null:
		radar.visible = draw_hud and playable_team and (scoreboard == null or not scoreboard.visible)
	if hud_left_panel != null:
		hud_left_panel.visible = draw_hud and playable_team
	if hud_money_panel != null:
		hud_money_panel.visible = draw_hud and playable_team
	if hud_right_panel != null:
		hud_right_panel.visible = draw_hud and playable_team
	if hud_top_panel != null:
		hud_top_panel.visible = draw_hud and match_state != null and match_state.round_active
	if hud_round_label != null:
		hud_round_label.visible = draw_hud and match_state != null and match_state.team == MATCH_STATE_SCRIPT.Team.SPECTATOR
	if hud_objective_label != null:
		hud_objective_label.visible = false
	_update_crosshair()


func set_hud_enabled(enabled: bool, is_buy_menu_visible: bool, is_team_selection_visible: bool, is_model_selection_visible: bool) -> void:
	hud_draw_enabled = enabled
	set_gameplay_overlay_visible(gameplay_overlay_enabled, is_buy_menu_visible, is_team_selection_visible, is_model_selection_visible)
	if not enabled and scoreboard != null:
		scoreboard.set_held(false)
	if weapon_selection_panel != null and not enabled:
		hide_weapon_selection()


func update_crosshair(delta: float = 0.0) -> void:
	_update_crosshair(delta)


func _update_crosshair(delta: float = 0.0) -> void:
	if crosshair_controller == null:
		return
	crosshair_controller.update_crosshair(
		delta,
		hud_draw_enabled,
		gameplay_overlay_enabled,
		buy_menu_visible,
		team_selection_visible,
		model_selection_visible,
		scoreboard != null and scoreboard.visible,
		weapon_selection_panel != null and weapon_selection_panel.visible
	)


func build_classic_hud(parent: Control) -> void:
	# Original CS 1.6 HUD is sprite-based and has no framed panels.
	hud_left_panel = HBoxContainer.new()
	hud_left_panel.name = "ClassicHUDLeft"
	hud_left_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hud_left_panel.offset_left = 14.0
	hud_left_panel.offset_top = -36.0
	hud_left_panel.offset_right = 410.0
	hud_left_panel.offset_bottom = -8.0
	hud_left_panel.add_theme_constant_override("separation", 14)
	hud_left_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(hud_left_panel)

	var health_group := HBoxContainer.new()
	health_group.name = "HUDHealthGroup"
	health_group.add_theme_constant_override("separation", 2)
	health_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_left_panel.add_child(health_group)
	health_group.add_child(_make_hud_sprite("HUDHealthIcon", Rect2(48, 25, 24, 24)))
	hud_health_digits = _make_hud_digits("HUDHealthDigits")
	health_group.add_child(hud_health_digits)

	var armor_group := HBoxContainer.new()
	armor_group.name = "HUDArmorGroup"
	armor_group.add_theme_constant_override("separation", 2)
	armor_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_left_panel.add_child(armor_group)
	armor_group.add_child(_make_hud_sprite("HUDArmorIcon", Rect2(0, 25, 24, 24)))
	hud_armor_digits = _make_hud_digits("HUDArmorDigits")
	armor_group.add_child(hud_armor_digits)

	# In the original CS 1.6 HUD, money is shown at the bottom-right,
	# directly above the ammunition counter.
	var money_group := HBoxContainer.new()
	money_group.name = "HUDMoneyGroup"
	money_group.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	money_group.offset_left = -170.0
	money_group.offset_top = -64.0
	money_group.offset_right = -14.0
	money_group.offset_bottom = -38.0
	money_group.alignment = BoxContainer.ALIGNMENT_END
	money_group.add_theme_constant_override("separation", 1)
	money_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(money_group)
	hud_money_panel = money_group
	money_group.add_child(_make_hud_sprite("HUDMoneyIcon", Rect2(192, 25, 18, 25)))
	hud_money_digits = _make_hud_digits("HUDMoneyDigits")
	money_group.add_child(hud_money_digits)

	hud_right_panel = HBoxContainer.new()
	hud_right_panel.name = "ClassicHUDRight"
	hud_right_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hud_right_panel.offset_left = -170.0
	hud_right_panel.offset_top = -36.0
	hud_right_panel.offset_right = -14.0
	hud_right_panel.offset_bottom = -8.0
	hud_right_panel.add_theme_constant_override("separation", 5)
	hud_right_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(hud_right_panel)
	hud_ammo_magazine_digits = _make_hud_digits("HUDAmmoMagazineDigits")
	hud_right_panel.add_child(hud_ammo_magazine_digits)
	var ammo_separator := _make_hud_label("|", HUD_TINT, 17)
	ammo_separator.name = "HUDAmmoSeparator"
	ammo_separator.custom_minimum_size = Vector2(8, 25)
	ammo_separator.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hud_right_panel.add_child(ammo_separator)
	hud_ammo_reserve_digits = _make_hud_digits("HUDAmmoReserveDigits")
	hud_right_panel.add_child(hud_ammo_reserve_digits)

	hud_top_panel = VBoxContainer.new()
	hud_top_panel.name = "ClassicHUDTimer"
	hud_top_panel.anchor_left = 0.5
	hud_top_panel.anchor_right = 0.5
	hud_top_panel.anchor_top = 1.0
	hud_top_panel.anchor_bottom = 1.0
	hud_top_panel.offset_left = -100.0
	hud_top_panel.offset_top = -38.0
	hud_top_panel.offset_right = 100.0
	hud_top_panel.offset_bottom = -8.0
	hud_top_panel.add_theme_constant_override("separation", 0)
	hud_top_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(hud_top_panel)
	var timer_row := HBoxContainer.new()
	timer_row.name = "HUDTimerRow"
	timer_row.alignment = BoxContainer.ALIGNMENT_CENTER
	timer_row.add_theme_constant_override("separation", 2)
	timer_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_top_panel.add_child(timer_row)
	timer_row.add_child(_make_hud_sprite("HUDTimerIcon", Rect2(144, 72, 24, 24)))
	hud_timer_digits = _make_hud_digits("HUDTimerDigits")
	timer_row.add_child(hud_timer_digits)

	hud_round_label = _make_hud_label("", HUD_TINT, 12)
	hud_round_label.name = "HUDRound"
	hud_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_round_label.visible = false
	hud_top_panel.add_child(hud_round_label)
	hud_objective_label = _make_hud_label("", HUD_TINT, 11)
	hud_objective_label.name = "HUDObjective"
	hud_objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_objective_label.visible = false
	hud_top_panel.add_child(hud_objective_label)

	# Keep machine-readable values for gameplay diagnostics without drawing text labels.
	hud_health_label = _make_hud_label("HEALTH 100", HUD_TINT, 1)
	hud_health_label.name = "HUDHealthState"
	hud_armor_label = _make_hud_label("ARMOR 0", HUD_TINT, 1)
	hud_armor_label.name = "HUDArmorState"
	hud_money_label = _make_hud_label("$16000", HUD_TINT, 1)
	hud_money_label.name = "HUDMoneyState"
	hud_weapon_label = _make_hud_label("USP", HUD_TINT, 1)
	hud_weapon_label.name = "HUDWeaponState"
	hud_ammo_label = _make_hud_label("12/24", HUD_TINT, 1)
	hud_ammo_label.name = "HUDAmmoState"
	for state_label in [hud_health_label, hud_armor_label, hud_money_label, hud_weapon_label, hud_ammo_label]:
		state_label.visible = false
		parent.add_child(state_label)

func _make_hud_sprite(sprite_name: String, region: Rect2) -> TextureRect:
	var atlas_texture := AtlasTexture.new()
	atlas_texture.atlas = HUD_ATLAS_7
	atlas_texture.region = region
	var sprite := TextureRect.new()
	sprite.name = sprite_name
	sprite.texture = atlas_texture
	sprite.custom_minimum_size = region.size
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.modulate = HUD_TINT
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return sprite

func _make_hud_digits(container_name: String) -> HBoxContainer:
	var digits := HBoxContainer.new()
	digits.name = container_name
	digits.add_theme_constant_override("separation", 0)
	digits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return digits

func _set_hud_digits(container: HBoxContainer, value: String, tint: Color = HUD_TINT) -> void:
	if container == null or str(container.get_meta("last_value", "")) == value:
		return
	container.set_meta("last_value", value)
	for child in container.get_children():
		child.queue_free()
	for character in value:
		if character >= "0" and character <= "9":
			var digit_index := int(character)
			var atlas_texture := AtlasTexture.new()
			atlas_texture.atlas = HUD_ATLAS_7
			atlas_texture.region = Rect2(HUD_NUMBER_X[digit_index], 0, 20, 25)
			var digit := TextureRect.new()
			digit.texture = atlas_texture
			digit.custom_minimum_size = Vector2(20, 25)
			digit.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			digit.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			digit.modulate = tint
			digit.mouse_filter = Control.MOUSE_FILTER_IGNORE
			container.add_child(digit)
		else:
			var separator := Label.new()
			separator.text = character
			separator.custom_minimum_size = Vector2(9, 25)
			separator.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			separator.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			separator.add_theme_font_size_override("font_size", 17)
			separator.add_theme_color_override("font_color", tint)
			separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
			container.add_child(separator)

func _make_hud_panel(panel_name: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = panel_name
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.035, 0.045, 0.82)
	style.border_color = Color(0.48, 0.40, 0.27, 0.72)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	panel.add_theme_stylebox_override("panel", style)
	return panel

func _make_hud_label(value: String, tint: Color, font_size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _on_local_player_died(_source: Node) -> void:
	if match_state == null:
		return
	match_state.player_deaths += 1
	if scoreboard != null and scoreboard.visible:
		scoreboard.refresh()

func set_fps_visible(enabled: bool) -> void:
	fps_visible = enabled
	if fps_label != null:
		fps_label.visible = enabled
	if enabled:
		_update_fps_label()

func _update_fps_label() -> void:
	if fps_label == null:
		return
	fps_label.visible = fps_visible
	if fps_visible:
		fps_label.text = "FPS: %d" % Engine.get_frames_per_second()

func set_crosshair_settings(color: Color, size_scale: float, translucent: bool, dynamic: bool) -> void:
	crosshair_color = color
	crosshair_size_scale = clampf(size_scale, 0.5, 8.0)
	crosshair_translucent = translucent
	crosshair_dynamic = dynamic
	if crosshair_controller != null:
		crosshair_controller.set_settings(color, size_scale, translucent, dynamic)
	_update_crosshair()

func show_weapon_selection(slot: int, items: Array[String], selected_index: int) -> void:
	weapon_selection_slot = slot
	weapon_selection_items = items.duplicate()
	weapon_selection_index = clampi(selected_index, 0, maxi(items.size() - 1, 0))
	if weapon_selection_panel == null or weapon_selection_rows == null:
		return
	for index in range(weapon_selection_bucket_icons.size()):
		weapon_selection_bucket_icons[index].modulate = Color(1.0, 0.82, 0.32, 1.0) if index + 1 == slot else Color(1.0, 1.0, 1.0, 0.75)
	for child in weapon_selection_rows.get_children():
		weapon_selection_rows.remove_child(child)
		child.queue_free()
	for index in range(weapon_selection_items.size()):
		var item_name := weapon_selection_items[index].trim_prefix("grenade:")
		var icon_name := String(WEAPON_ICON_ALIASES.get(item_name, item_name))
		var icon_key := icon_name
		var icon_set: Dictionary = _weapon_icon_manifest.get(icon_key, {})
		var icon_state := "active" if index == weapon_selection_index else "inactive"
		var icon_data: Dictionary = icon_set.get(icon_state, {})
		var row := Control.new()
		row.name = "WeaponSelectionRow_%d" % index
		row.custom_minimum_size = Vector2(170.0, 45.0)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var atlas_name := String(icon_data.get("atlas", ""))
		var region_values: Array = icon_data.get("region", [])
		if not atlas_name.is_empty() and region_values.size() == 4:
			var atlas := load("res://sprites/original_hud/%s.png" % atlas_name) as Texture2D
			if atlas != null:
				var weapon_texture := AtlasTexture.new()
				weapon_texture.atlas = atlas
				weapon_texture.region = Rect2(float(region_values[0]), float(region_values[1]), float(region_values[2]), float(region_values[3]))
				var weapon_icon := TextureRect.new()
				weapon_icon.texture = weapon_texture
				weapon_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				weapon_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				weapon_icon.stretch_mode = TextureRect.STRETCH_SCALE
				weapon_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
				row.add_child(weapon_icon)
		if index == weapon_selection_index:
			var selection_texture := AtlasTexture.new()
			selection_texture.atlas = HUD_ATLAS_3
			selection_texture.region = WEAPON_SELECTION_REGION
			var selection_frame := TextureRect.new()
			selection_frame.texture = selection_texture
			selection_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			selection_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			selection_frame.stretch_mode = TextureRect.STRETCH_SCALE
			selection_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
			selection_frame.z_index = 1
			row.add_child(selection_frame)
		weapon_selection_rows.add_child(row)
	weapon_selection_panel.visible = true

func hide_weapon_selection() -> void:
	weapon_selection_slot = 0
	weapon_selection_items.clear()
	if weapon_selection_panel != null:
		weapon_selection_panel.visible = false

func set_radar_solid(enabled: bool) -> void:
	if radar != null:
		radar.set_solid_background(enabled)

func _get_crosshair_weapon_name() -> String:
	return crosshair_controller.get_weapon_name() if crosshair_controller != null else "ak47"

func _get_crosshair_accuracy_flags(weapon_name: String) -> int:
	return crosshair_controller.get_accuracy_flags(weapon_name) if crosshair_controller != null else 0

func _get_crosshair_run_limit(weapon_name: String) -> float:
	return crosshair_controller.get_run_limit(weapon_name) if crosshair_controller != null else 0.0

func update(delta: float, is_buy_menu_visible: bool, is_team_selection_visible: bool, is_model_selection_visible: bool) -> void:
	buy_menu_visible = is_buy_menu_visible
	team_selection_visible = is_team_selection_visible
	model_selection_visible = is_model_selection_visible
	if match_state == null or hud_label == null:
		return
	if match_state.team in [MATCH_STATE_SCRIPT.Team.NONE, MATCH_STATE_SCRIPT.Team.SPECTATOR]:
		hud_label.text = "SPECTATING" if match_state.team == MATCH_STATE_SCRIPT.Team.SPECTATOR else ""
		hud_left_panel.visible = false
		hud_money_panel.visible = false
		hud_right_panel.visible = false
		hud_top_panel.visible = false
		hud_round_label.text = ""
		hud_round_label.visible = false
		hud_objective_label.visible = false
	else:
		hud_money_panel.visible = hud_draw_enabled and gameplay_overlay_enabled and match_state.team in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS]
		var team_name := "CT" if match_state.team == MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS else "T"
		var health := int(round(damageable.health)) if damageable != null else 0
		var armor := int(round(damageable.armor)) if damageable != null else 0
		var weapon_name := weapon_controller.current_weapon.to_upper() if weapon_controller != null else "--"
		var magazine := weapon_controller.get_magazine() if weapon_controller != null else 0
		var reserve := weapon_controller.get_reserve() if weapon_controller != null else 0
		hud_label.text = "%s   HP %d   AP %d   $%d\\n%s   %d/%d" % [team_name, health, armor, match_state.money, weapon_name, magazine, reserve]
		if grenade_controller != null and grenade_controller.has_selected_grenade():
			var selected: String = grenade_controller.selected_grenade
			hud_label.text += "\\n%s x%d" % [selected.to_upper(), grenade_controller.get_grenade_count(selected)]
		if bomb_controller != null and not bomb_controller.get_hud_text().is_empty():
			hud_label.text += "\\n" + bomb_controller.get_hud_text()
		if round_controller != null:
			hud_label.text += "\\n" + round_controller.get_hud_text()

		hud_left_panel.visible = hud_draw_enabled and gameplay_overlay_enabled
		hud_right_panel.visible = hud_draw_enabled and gameplay_overlay_enabled
		hud_top_panel.visible = hud_draw_enabled and gameplay_overlay_enabled and match_state.round_active
		hud_health_label.text = "HEALTH %d" % health
		hud_armor_label.text = "ARMOR %d" % armor
		hud_money_label.text = "$%d" % match_state.money
		hud_weapon_label.text = weapon_name
		hud_ammo_label.text = "%d/%d" % [magazine, reserve]

		_set_hud_digits(hud_health_digits, str(health))
		_set_hud_digits(hud_armor_digits, str(armor))
		_set_hud_digits(hud_money_digits, str(match_state.money))
		_set_hud_digits(hud_ammo_magazine_digits, str(magazine))
		_set_hud_digits(hud_ammo_reserve_digits, str(reserve))

		if match_state.round_active:
			var seconds_left := maxi(0, int(ceil(match_state.get_round_time_remaining())))
			_set_hud_digits(hud_timer_digits, "%d:%02d" % [int(seconds_left / 60), seconds_left % 60])
		else:
			_set_hud_digits(hud_timer_digits, "")
		hud_round_label.text = ""
		hud_round_label.visible = false
		var selected_item_text := ""
		if bomb_controller != null and bomb_controller.has_selected_bomb():
			selected_item_text = bomb_controller.get_hud_text()
		elif grenade_controller != null and grenade_controller.has_selected_grenade():
			selected_item_text = grenade_controller.selected_grenade.to_upper()
		hud_objective_label.text = selected_item_text
		hud_objective_label.visible = hud_draw_enabled and gameplay_overlay_enabled and not selected_item_text.is_empty()
	_update_crosshair(delta)
