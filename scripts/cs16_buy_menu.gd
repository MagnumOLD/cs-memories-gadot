extends CanvasLayer
class_name CS16BuyMenu
## Keyboard/mouse buy and team selection UI for the single-player de_dust2 prototype.

const MATCH_STATE_SCRIPT := preload("res://scripts/cs16_match_state.gd")
const BUY_SYSTEM_SCRIPT := preload("res://scripts/cs16_buy_system.gd")
const HUD_ATLAS_3 := preload("res://sprites/original_hud/640hud3.png")
const HUD_ATLAS_7 := preload("res://sprites/original_hud/640hud7.png")
const WEAPON_SELECTION_REGION := Rect2(0, 180, 170, 45)
const BUCKET_REGIONS := [Rect2(168, 72, 20, 20), Rect2(188, 72, 20, 20), Rect2(208, 72, 20, 20), Rect2(168, 92, 20, 20), Rect2(188, 92, 20, 20)]
const HUD_NUMBER_X: Array[int] = [0, 23, 47, 70, 95, 119, 144, 169, 192, 216]
const HUD_TINT := Color(1.0, 0.82, 0.32, 1.0)
const CATEGORY_KEYS: Array[String] = ["pistols", "shotguns", "smgs", "rifles", "machine_guns", "primary_ammo", "secondary_ammo", "equipment"]
const CATEGORY_LABELS := {
	"pistols": "Пистолеты",
	"shotguns": "Дробовики",
	"smgs": "ПП",
	"rifles": "Винтовки",
	"machine_guns": "Пулемёты",
	"primary_ammo": "Патроны осн.",
	"secondary_ammo": "Патроны пист.",
	"equipment": "Снаряжение",
}

const MODEL_DISPLAY_NAMES := {
	"urban": "SEAL Team 6",
	"gsg9": "GSG-9",
	"sas": "SAS",
	"gign": "GIGN",
	"terror": "Phoenix Connexion",
	"leet": "L337 Krew",
	"arctic": "Arctic Avengers",
	"guerilla": "Guerilla Warfare",
}

signal team_selected(team_value: int)

var match_state: CS16MatchState
var buy_system: CS16BuySystem
var weapon_controller: CS16WeaponController
var damageable: CS16Damageable
var player: CharacterBody3D
var grenade_controller
var bomb_controller
var round_controller
var root_panel: PanelContainer
var title_label: Label
var money_label: Label
var status_label: Label
var category_row: Control
var select_category_label: Label
var autobuy_button: Button
var rebuy_button: Button
var buy_divider: ColorRect
var item_info_panel: PanelContainer
var item_info_title: Label
var item_info_price: Label
var item_info_description: Label
var item_scroll: ScrollContainer
var category_back_button: Button
var footer_label: Label
var category_selection_active := false
var item_list: VBoxContainer
var team_panel: PanelContainer
var model_panel: PanelContainer
var model_list: VBoxContainer
var buy_panel: PanelContainer
var pending_team: int = MATCH_STATE_SCRIPT.Team.NONE
var selected_model := ""
var selected_category := "pistols"
var visible_menu := false
var hud_label: Label # Kept as a machine-readable state string for gameplay audits.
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
var crosshair_root: Control
var crosshair_segments: Array[ColorRect] = []
var crosshair_material: CanvasItemMaterial
var crosshair_color := Color(0.0, 1.0, 0.0)
var crosshair_size_scale := 1.0
var crosshair_translucent := true
var crosshair_dynamic := true
var _crosshair_distance := 0.0
var _crosshair_last_fire_time := -1.0
var _crosshair_weapon_name := ""
var _crosshair_alpha := 255.0
const CROSSHAIR_WEAPON_GAPS := {
	"p228": Vector2i(8, 3), "shield": Vector2i(4, 3), "scout": Vector2i(5, 3),
	"hegrenade": Vector2i(8, 3), "xm1014": Vector2i(9, 4), "c4": Vector2i(6, 3),
	"mac10": Vector2i(9, 3), "aug": Vector2i(3, 3), "smokegrenade": Vector2i(8, 3),
	"elite": Vector2i(4, 3), "fiveseven": Vector2i(8, 3), "ump45": Vector2i(6, 3),
	"sg550": Vector2i(5, 3), "galil": Vector2i(4, 3), "famas": Vector2i(8, 3),
	"usp": Vector2i(8, 3), "glock18": Vector2i(8, 3), "awp": Vector2i(6, 3),
	"mp5": Vector2i(6, 3), "m249": Vector2i(8, 6), "m3": Vector2i(4, 3),
	"m4a1": Vector2i(8, 3), "tmp": Vector2i(8, 3), "g3sg1": Vector2i(5, 3),
	"flashbang": Vector2i(4, 3), "deagle": Vector2i(7, 3), "sg552": Vector2i(6, 4),
	"ak47": Vector2i(8, 3), "knife": Vector2i(8, 3), "p90": Vector2i(5, 3),
}
const WEAPON_ICON_ALIASES := {"mp5": "mp5navy"}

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
var _refresh_elapsed := 0.0
var _item_audio: AudioStreamPlayer


func configure(state: CS16MatchState, purchases: CS16BuySystem,
		controller: CS16WeaponController, player_damageable: CS16Damageable,
		controlled_player: CharacterBody3D, grenade_items = null, bomb_items = null, round_items = null) -> void:
	match_state = state
	buy_system = purchases
	weapon_controller = controller
	damageable = player_damageable
	player = controlled_player
	if damageable != null and not damageable.died.is_connected(_on_local_player_died):
		damageable.died.connect(_on_local_player_died)
	grenade_controller = grenade_items
	bomb_controller = bomb_items
	round_controller = round_items
	_build_ui()
	show_team_selection()


func show_team_selection() -> void:
	set_gameplay_overlay_visible(false)
	pending_team = MATCH_STATE_SCRIPT.Team.NONE
	visible_menu = false
	buy_panel.visible = false
	team_panel.visible = true
	model_panel.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var first_team_button := team_panel.get_child(0).get_child(2) as Button
	first_team_button.grab_focus()


func handle_selection_key(keycode: int) -> bool:
	if model_panel != null and model_panel.visible:
		if keycode >= KEY_1 and keycode <= KEY_4:
			var model_index := keycode - KEY_1
			if model_index < model_list.get_child_count():
				(model_list.get_child(model_index) as Button).pressed.emit()
			return true
		return false
	if team_panel != null and team_panel.visible:
		match keycode:
			KEY_1:
				_select_team(MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS)
				return true
			KEY_2:
				_select_team(MATCH_STATE_SCRIPT.Team.TERRORISTS)
				return true
			KEY_5:
				_select_auto_team()
				return true
			KEY_6:
				_select_spectator()
				return true
	if buy_panel != null and buy_panel.visible:
		if keycode == KEY_ESCAPE or keycode == KEY_0:
			if category_selection_active:
				hide_menu()
			else:
				_show_category_selection()
			return true
		if category_selection_active:
			if keycode >= KEY_1 and keycode <= KEY_8:
				_select_category(CATEGORY_KEYS[keycode - KEY_1])
			return true
		if keycode >= KEY_1 and keycode <= KEY_9:
			var item_index := keycode - KEY_1
			if item_index < item_list.get_child_count():
				var purchase_button := item_list.get_child(item_index) as Button
				if purchase_button != null and purchase_button.has_meta("cs16_buy_item_id"):
					if purchase_button.disabled:
						status_label.text = "Покупка недоступна: проверьте деньги, команду, зону и время."
					else:
						_purchase(String(purchase_button.get_meta("cs16_buy_item_id")))
			return true
	return false


func show_buy_menu() -> void:
	if match_state == null or match_state.team not in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS]:
		return
	set_gameplay_overlay_visible(false)
	visible_menu = true
	team_panel.visible = false
	buy_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_update_buy_status()
	_show_category_selection()


func hide_menu() -> void:
	visible_menu = false
	if buy_panel != null:
		buy_panel.visible = false
	if team_panel != null:
		team_panel.visible = false
	if model_panel != null:
		model_panel.visible = false
	set_gameplay_overlay_visible(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func toggle_buy_menu() -> void:
	if visible_menu:
		hide_menu()
	else:
		show_buy_menu()


func _build_ui() -> void:
	var full_rect := Control.new()
	full_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	full_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(full_rect)
	_item_audio = AudioStreamPlayer.new()
	_item_audio.name = "EquipmentPurchaseAudio"
	_item_audio.volume_db = -3.0
	add_child(_item_audio)
	hud_label = Label.new()
	hud_label.name = "HUDStateText"
	hud_label.visible = false
	full_rect.add_child(hud_label)
	_build_classic_hud(full_rect)
	radar = CS16Radar.new()
	radar.name = "ClassicRadar"
	full_rect.add_child(radar)
	var map_root := get_tree().root.find_child("de_dust2", true, false) as Node3D
	radar.configure(map_root, player, bomb_controller)
	scoreboard = CS16Scoreboard.new()
	scoreboard.name = "ClassicScoreboard"
	full_rect.add_child(scoreboard)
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
	full_rect.add_child(fps_label)

	crosshair_root = Control.new()
	crosshair_root.name = "CS16Crosshair"
	crosshair_root.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	crosshair_root.offset_left = -16.0
	crosshair_root.offset_top = -16.0
	crosshair_root.offset_right = 16.0
	crosshair_root.offset_bottom = 16.0
	crosshair_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair_root.visible = false
	full_rect.add_child(crosshair_root)
	crosshair_material = CanvasItemMaterial.new()
	crosshair_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	for _index in range(4):
		var segment := ColorRect.new()
		segment.color = Color(50.0 / 255.0, 250.0 / 255.0, 50.0 / 255.0, 1.0)
		segment.material = crosshair_material
		segment.mouse_filter = Control.MOUSE_FILTER_IGNORE
		crosshair_root.add_child(segment)
		crosshair_segments.append(segment)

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
	full_rect.add_child(weapon_selection_panel)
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

	var fps_timer := Timer.new()
	fps_timer.name = "FPSUpdateTimer"
	fps_timer.wait_time = 0.25
	fps_timer.one_shot = false
	fps_timer.autostart = true
	fps_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	fps_timer.timeout.connect(_update_fps_label)
	add_child(fps_timer)

	team_panel = PanelContainer.new()
	team_panel.custom_minimum_size = Vector2(380, 250)
	team_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	team_panel.position = Vector2(-190, -125)
	full_rect.add_child(team_panel)
	var team_box := VBoxContainer.new()
	team_box.add_theme_constant_override("separation", 12)
	team_panel.add_child(team_box)
	var team_title := Label.new()
	team_title.text = "COUNTER-STRIKE: MEMORIES"
	team_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	team_box.add_child(team_title)
	var team_hint := Label.new()
	team_hint.text = "Выберите команду"
	team_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	team_box.add_child(team_hint)
	var ct_button := Button.new()
	ct_button.text = "1 — Counter-Terrorists"
	ct_button.pressed.connect(_select_team.bind(MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS))
	team_box.add_child(ct_button)
	var t_button := Button.new()
	t_button.text = "2 — Terrorists"
	t_button.pressed.connect(_select_team.bind(MATCH_STATE_SCRIPT.Team.TERRORISTS))
	team_box.add_child(t_button)
	var auto_team_button := Button.new()
	auto_team_button.name = "AutoSelectTeamButton"
	auto_team_button.text = "5 — Auto Select"
	auto_team_button.pressed.connect(_select_auto_team)
	team_box.add_child(auto_team_button)
	var spectator_button := Button.new()
	spectator_button.text = "6 — Spectate"
	spectator_button.pressed.connect(_select_spectator)
	team_box.add_child(spectator_button)

	model_panel = PanelContainer.new()
	model_panel.name = "ModelSelectionPanel"
	model_panel.custom_minimum_size = Vector2(380, 300)
	model_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	model_panel.position = Vector2(-190, -150)
	full_rect.add_child(model_panel)
	var model_box := VBoxContainer.new()
	model_box.add_theme_constant_override("separation", 10)
	model_panel.add_child(model_box)
	var model_title := Label.new()
	model_title.name = "ModelSelectionTitle"
	model_title.text = "CHOOSE PLAYER MODEL"
	model_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	model_box.add_child(model_title)
	var model_hint := Label.new()
	model_hint.text = "Выберите одну из оригинальных моделей"
	model_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	model_box.add_child(model_hint)
	model_list = VBoxContainer.new()
	model_box.add_child(model_list)
	var model_cancel := Button.new()
	model_cancel.text = "Назад"
	model_cancel.pressed.connect(show_team_selection)
	model_box.add_child(model_cancel)
	model_panel.visible = false

	buy_panel = PanelContainer.new()
	buy_panel.name = "CS16BuyMenuPanel"
	buy_panel.custom_minimum_size = Vector2(552, 448)
	buy_panel.size = Vector2(552, 448)
	buy_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	buy_panel.position = Vector2(50, 10)
	var buy_panel_style := StyleBoxFlat.new()
	buy_panel_style.bg_color = Color(0.012, 0.017, 0.024, 0.96)
	buy_panel_style.border_color = Color(0.52, 0.45, 0.33, 0.85)
	buy_panel_style.set_border_width_all(1)
	buy_panel_style.set_corner_radius_all(0)
	buy_panel_style.content_margin_left = 0.0
	buy_panel_style.content_margin_right = 0.0
	buy_panel_style.content_margin_top = 0.0
	buy_panel_style.content_margin_bottom = 0.0
	buy_panel.add_theme_stylebox_override("panel", buy_panel_style)
	full_rect.add_child(buy_panel)

	var buy_content := Control.new()
	buy_content.name = "BuyMenuContent"
	buy_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	buy_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buy_panel.add_child(buy_content)

	title_label = Label.new()
	title_label.name = "BuyMenuTitle"
	title_label.text = "BUY MENU"
	title_label.position = Vector2(76, 22)
	title_label.size = Vector2(340, 34)
	title_label.add_theme_font_size_override("font_size", 24)
	buy_content.add_child(title_label)

	money_label = Label.new()
	money_label.name = "BuyMenuMoney"
	money_label.position = Vector2(430, 22)
	money_label.size = Vector2(100, 26)
	money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	money_label.add_theme_font_size_override("font_size", 18)
	buy_content.add_child(money_label)

	status_label = Label.new()
	status_label.name = "BuyMenuStatus"
	status_label.position = Vector2(76, 58)
	status_label.size = Vector2(420, 20)
	status_label.add_theme_font_size_override("font_size", 12)
	status_label.add_theme_color_override("font_color", Color(0.72, 0.72, 0.68))
	buy_content.add_child(status_label)

	select_category_label = Label.new()
	select_category_label.name = "BuySelectCategory"
	select_category_label.text = "Выберите категорию"
	select_category_label.position = Vector2(84, 87)
	select_category_label.size = Vector2(160, 24)
	select_category_label.add_theme_font_size_override("font_size", 14)
	buy_content.add_child(select_category_label)

	category_row = Control.new()
	category_row.name = "BuyCategoryGrid"
	category_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	category_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buy_content.add_child(category_row)
	for category_index in range(CATEGORY_KEYS.size()):
		var category_key := CATEGORY_KEYS[category_index]
		var button := Button.new()
		button.name = "BuyCategory_%s" % category_key
		button.text = "%d. %s" % [category_index + 1, str(CATEGORY_LABELS[category_key])]
		button.position = Vector2(76, 116 + category_index * 32)
		button.custom_minimum_size = Vector2(148, 20)
		button.size = Vector2(148, 20)
		button.add_theme_font_size_override("font_size", 13)
		button.pressed.connect(_select_category.bind(category_key))
		category_row.add_child(button)

	buy_divider = ColorRect.new()
	buy_divider.name = "BuyMenuDivider"
	buy_divider.position = Vector2(236, 116)
	buy_divider.size = Vector2(2, 284)
	buy_divider.color = Color(0.42, 0.39, 0.33, 0.8)
	buy_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buy_content.add_child(buy_divider)

	autobuy_button = Button.new()
	autobuy_button.name = "AutobuyButton"
	autobuy_button.text = "Автозакупка"
	autobuy_button.position = Vector2(249, 116)
	autobuy_button.custom_minimum_size = Vector2(160, 20)
	autobuy_button.size = Vector2(160, 20)
	autobuy_button.add_theme_font_size_override("font_size", 13)
	autobuy_button.pressed.connect(_run_autobuy)
	buy_content.add_child(autobuy_button)

	rebuy_button = Button.new()
	rebuy_button.name = "RebuyButton"
	rebuy_button.text = "Повторить закупку"
	rebuy_button.position = Vector2(249, 148)
	rebuy_button.custom_minimum_size = Vector2(160, 20)
	rebuy_button.size = Vector2(160, 20)
	rebuy_button.add_theme_font_size_override("font_size", 13)
	rebuy_button.pressed.connect(_run_rebuy)
	buy_content.add_child(rebuy_button)

	item_scroll = ScrollContainer.new()
	item_scroll.name = "BuyItemScroll"
	item_scroll.position = Vector2(76, 116)
	item_scroll.size = Vector2(148, 264)
	item_scroll.custom_minimum_size = Vector2(148, 264)
	item_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	buy_content.add_child(item_scroll)
	item_list = VBoxContainer.new()
	item_list.name = "BuyItemList"
	item_list.custom_minimum_size = Vector2(148, 0)
	item_list.add_theme_constant_override("separation", 12)
	item_scroll.add_child(item_list)

	item_info_panel = PanelContainer.new()
	item_info_panel.name = "BuyItemInfoPanel"
	item_info_panel.position = Vector2(244, 116)
	item_info_panel.size = Vector2(280, 264)
	item_info_panel.custom_minimum_size = Vector2(280, 264)
	var item_info_style := StyleBoxFlat.new()
	item_info_style.bg_color = Color(0.02, 0.026, 0.034, 0.9)
	item_info_style.border_color = Color(0.28, 0.3, 0.31, 0.7)
	item_info_style.set_border_width_all(1)
	item_info_style.set_corner_radius_all(0)
	item_info_style.content_margin_left = 12.0
	item_info_style.content_margin_right = 12.0
	item_info_style.content_margin_top = 12.0
	item_info_style.content_margin_bottom = 12.0
	item_info_panel.add_theme_stylebox_override("panel", item_info_style)
	buy_content.add_child(item_info_panel)
	var item_info_box := VBoxContainer.new()
	item_info_box.add_theme_constant_override("separation", 8)
	item_info_panel.add_child(item_info_box)
	item_info_title = Label.new()
	item_info_title.name = "BuyItemInfoTitle"
	item_info_title.add_theme_font_size_override("font_size", 20)
	item_info_box.add_child(item_info_title)
	item_info_price = Label.new()
	item_info_price.name = "BuyItemInfoPrice"
	item_info_price.add_theme_font_size_override("font_size", 17)
	item_info_price.add_theme_color_override("font_color", Color(0.92, 0.78, 0.38))
	item_info_box.add_child(item_info_price)
	item_info_description = Label.new()
	item_info_description.name = "BuyItemInfoDescription"
	item_info_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item_info_description.add_theme_font_size_override("font_size", 13)
	item_info_description.add_theme_color_override("font_color", Color(0.72, 0.74, 0.74))
	item_info_box.add_child(item_info_description)

	category_back_button = Button.new()
	category_back_button.name = "BuyCategoryBackButton"
	category_back_button.text = "Отмена"
	category_back_button.position = Vector2(76, 380)
	category_back_button.custom_minimum_size = Vector2(148, 20)
	category_back_button.size = Vector2(148, 20)
	category_back_button.add_theme_font_size_override("font_size", 13)
	category_back_button.pressed.connect(_on_buy_cancel_pressed)
	buy_content.add_child(category_back_button)

	footer_label = Label.new()
	footer_label.name = "BuyMenuFooter"
	footer_label.text = "Esc — закрыть"
	footer_label.position = Vector2(249, 380)
	footer_label.size = Vector2(260, 20)
	footer_label.add_theme_font_size_override("font_size", 11)
	footer_label.add_theme_color_override("font_color", Color(0.62, 0.64, 0.65))
	buy_content.add_child(footer_label)

	item_scroll.visible = false
	item_info_panel.visible = false
	buy_panel.visible = false
	_update_fps_label()


func _build_classic_hud(parent: Control) -> void:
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


func set_scoreboard_visible(enabled: bool) -> void:
	if scoreboard == null:
		return
	var can_show := enabled and hud_draw_enabled and gameplay_overlay_enabled and match_state != null and match_state.team != MATCH_STATE_SCRIPT.Team.NONE and not visible_menu and not team_panel.visible and not model_panel.visible
	scoreboard.set_held(can_show)
	if radar != null:
		var playable_team := match_state != null and match_state.team in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS]
		radar.visible = hud_draw_enabled and gameplay_overlay_enabled and playable_team and not scoreboard.visible
	_update_crosshair()


func _on_local_player_died(_source: Node) -> void:
	if match_state == null:
		return
	match_state.player_deaths += 1
	if scoreboard != null and scoreboard.visible:
		scoreboard.refresh()


func set_gameplay_overlay_visible(enabled: bool) -> void:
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


func _process(delta: float) -> void:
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
	if visible_menu:
		money_label.text = "$%d" % match_state.money
		var time_left := match_state.get_buy_time_remaining()
		if not buy_system.in_buy_zone:
			status_label.text = "Покупка доступна только в зоне закупки."
		elif buy_system.buy_zone_team != match_state.team:
			status_label.text = "Это зона закупки другой команды."
		elif time_left <= 0.0:
			status_label.text = "Время закупки закончилось."
		else:
			status_label.text = "Время закупки: %.1f сек." % time_left
	_update_crosshair(delta)


func set_crosshair_settings(color: Color, size_scale: float, translucent: bool, dynamic: bool) -> void:
	crosshair_color = color
	crosshair_size_scale = clampf(size_scale, 0.5, 8.0)
	crosshair_translucent = translucent
	crosshair_dynamic = dynamic
	_crosshair_alpha = 255.0
	if crosshair_material != null:
		crosshair_material.blend_mode = CanvasItemMaterial.BLEND_MODE_MIX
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


func set_hud_enabled(enabled: bool) -> void:
	hud_draw_enabled = enabled
	set_gameplay_overlay_visible(gameplay_overlay_enabled)
	if not enabled and scoreboard != null:
		scoreboard.set_held(false)
	if weapon_selection_panel != null and not enabled:
		hide_weapon_selection()


func _update_crosshair(delta: float = 0.0) -> void:
	if crosshair_root == null or crosshair_segments.size() != 4:
		return
	var playable_team := match_state != null and match_state.team in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS]
	var selected_weapon := _get_crosshair_weapon_name()
	var sniper_weapon := selected_weapon in ["awp", "scout", "sg550", "g3sg1"]
	crosshair_root.visible = hud_draw_enabled and playable_team and gameplay_overlay_enabled and not visible_menu and not team_panel.visible and not model_panel.visible and (scoreboard == null or not scoreboard.visible) and not sniper_weapon and (weapon_selection_panel == null or not weapon_selection_panel.visible) and (weapon_controller == null or not weapon_controller.is_scope_enabled())
	if not crosshair_root.visible:
		return
	var weapon_gap: Vector2i = CROSSHAIR_WEAPON_GAPS.get(selected_weapon, Vector2i(4, 3))
	var base_distance := float(weapon_gap.x)
	var min_distance := base_distance
	var delta_distance := float(weapon_gap.y)
	var accuracy_flags := _get_crosshair_accuracy_flags(selected_weapon)
	if crosshair_dynamic and accuracy_flags != 0 and player != null:
		var movement_state: Variant = player.get("state")
		var crouched := movement_state != null and bool(movement_state.is_crouched)
		# Pmove owns the authoritative floor state; CharacterBody3D's floor flag can
		# be stale after the custom GoldSrc step/down movement paths.
		var on_ground := bool(movement_state.on_floor) if movement_state != null else player.is_on_floor()
		var speed := Vector2(player.velocity.x, player.velocity.z).length() / 0.025
		if not on_ground and (accuracy_flags & 1) != 0:
			min_distance *= 2.0
		elif crouched and (accuracy_flags & 4) != 0:
			min_distance *= 0.5
		else:
			var run_limit := _get_crosshair_run_limit(selected_weapon)
			var moving_fast := speed > 0.0 if run_limit <= 0.0 else speed >= run_limit
			if moving_fast and (accuracy_flags & 2) != 0:
				min_distance *= 1.5
		if (accuracy_flags & 8) != 0:
			min_distance *= 1.4
		if (accuracy_flags & 16) != 0:
			min_distance *= 1.4
		min_distance = maxf(min_distance, base_distance * 0.5)
	if selected_weapon != _crosshair_weapon_name:
		_crosshair_weapon_name = selected_weapon
		_crosshair_distance = min_distance
		_crosshair_alpha = 255.0
		_crosshair_last_fire_time = float(weapon_controller.last_fire_time) if weapon_controller != null else -1.0
	var current_fire_time := float(weapon_controller.last_fire_time) if weapon_controller != null else -1.0
	if current_fire_time < _crosshair_last_fire_time:
		_crosshair_last_fire_time = current_fire_time
		_crosshair_distance = min_distance
		_crosshair_alpha = 255.0
	if current_fire_time > _crosshair_last_fire_time + 0.0001:
		_crosshair_distance = minf(_crosshair_distance + delta_distance, 15.0)
		_crosshair_alpha = maxf(_crosshair_alpha - 40.0, 120.0)
		_crosshair_last_fire_time = current_fire_time
	elif delta > 0.0:
		_crosshair_distance -= (100.0 * delta) * (0.013 * _crosshair_distance + 0.1)
		_crosshair_alpha = minf(_crosshair_alpha + 200.0 * delta, 255.0)
	_crosshair_distance = maxf(_crosshair_distance, min_distance)
	var scale := crosshair_size_scale
	var gap := _crosshair_distance * scale
	var length := ((_crosshair_distance - min_distance) * 0.5 + 5.0) * scale
	var thickness := 1.0
	var center := Vector2(16.0, 16.0) * scale
	crosshair_root.offset_left = -16.0 * scale
	crosshair_root.offset_top = -16.0 * scale
	crosshair_root.offset_right = 16.0 * scale
	crosshair_root.offset_bottom = 16.0 * scale
	crosshair_segments[0].position = Vector2(center.x - thickness * 0.5, center.y - gap - length)
	crosshair_segments[0].size = Vector2(thickness, length)
	crosshair_segments[1].position = Vector2(center.x - thickness * 0.5, center.y + gap)
	crosshair_segments[1].size = Vector2(thickness, length)
	crosshair_segments[2].position = Vector2(center.x - gap - length, center.y - thickness * 0.5)
	crosshair_segments[2].size = Vector2(length, thickness)
	crosshair_segments[3].position = Vector2(center.x + gap, center.y - thickness * 0.5)
	crosshair_segments[3].size = Vector2(length, thickness)
	var display_color := crosshair_color
	display_color.a = (0.55 if crosshair_translucent else 1.0) * (_crosshair_alpha / 255.0)
	for segment in crosshair_segments:
		segment.color = display_color


func _get_crosshair_weapon_name() -> String:
	if bomb_controller != null and bomb_controller.has_selected_bomb():
		return "c4"
	if grenade_controller != null and grenade_controller.has_selected_grenade():
		return grenade_controller.selected_grenade
	return weapon_controller.current_weapon if weapon_controller != null else "ak47"


func _get_crosshair_accuracy_flags(weapon_name: String) -> int:
	const DUCK := 4
	const RUN := 2
	const JUMP := 1
	const INACCURATE := 8
	const VERY_INACCURATE := 16
	var flags := 0
	if weapon_name in ["p228", "fiveseven", "deagle", "usp", "glock18"]:
		flags |= DUCK | RUN | JUMP
	elif weapon_name in ["mac10", "ump45", "mp5", "tmp"]:
		flags |= JUMP
	elif weapon_name in ["aug", "galil", "m249", "sg552", "ak47", "p90", "famas", "m4a1"]:
		flags |= RUN | JUMP
	if weapon_name == "usp" and weapon_controller != null and weapon_controller.silenced:
		flags |= INACCURATE
	elif weapon_name == "glock18" and weapon_controller != null and weapon_controller.burst_mode:
		flags |= VERY_INACCURATE
	elif weapon_name == "m4a1" and weapon_controller != null and weapon_controller.silenced:
		flags |= INACCURATE
	elif weapon_name == "famas" and weapon_controller != null and weapon_controller.burst_mode:
		flags |= VERY_INACCURATE
	return flags


func _get_crosshair_run_limit(weapon_name: String) -> float:
	if weapon_name == "p90":
		return 170.0
	if weapon_name in ["aug", "galil", "famas", "m249", "m4a1", "sg552", "ak47"]:
		return 140.0
	return 0.0

func select_team(team_value: int) -> void:
	_select_team(team_value)


func _select_team(team_value: int) -> void:
	if team_value not in [MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS, MATCH_STATE_SCRIPT.Team.TERRORISTS]:
		return
	pending_team = team_value
	team_panel.visible = false
	buy_panel.visible = false
	visible_menu = false
	model_panel.visible = true
	for child in model_list.get_children():
		model_list.remove_child(child)
		child.queue_free()
	var model_names := PackedStringArray()
	if team_value == MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS:
		model_names = PackedStringArray(["urban", "gsg9", "sas", "gign"])
	else:
		model_names = PackedStringArray(["terror", "leet", "arctic", "guerilla"])
	for index in range(model_names.size()):
		var model_name := model_names[index]
		var model_button := Button.new()
		var display_name := String(MODEL_DISPLAY_NAMES.get(model_name, model_name.capitalize()))
		model_button.text = "%d — %s" % [index + 1, display_name]
		model_button.pressed.connect(_select_model.bind(model_name))
		model_list.add_child(model_button)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if model_list.get_child_count() > 0:
		(model_list.get_child(0) as Button).grab_focus()


func _select_model(model_name: String) -> void:
	if pending_team not in [MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS, MATCH_STATE_SCRIPT.Team.TERRORISTS]:
		return
	if not match_state.select_team(pending_team):
		return
	var starting_weapon := "usp" if pending_team == MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS else "glock18"
	if weapon_controller == null or not weapon_controller.set_starting_weapon(starting_weapon):
		push_error("Could not initialize the selected team's starting weapon.")
		return
	if not match_state.start_round():
		return
	selected_model = model_name
	var chosen_team := pending_team
	pending_team = MATCH_STATE_SCRIPT.Team.NONE
	model_panel.visible = false
	set_gameplay_overlay_visible(true)
	team_selected.emit(chosen_team)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	status_label.text = "Раунд начался. Время закупки: %d сек. в своей зоне." % int(match_state.buy_time_seconds)


func _select_auto_team() -> void:
	if match_state == null:
		return
	var terrorist_count := get_tree().get_nodes_in_group("cs16_team_t").size()
	var counter_terrorist_count := get_tree().get_nodes_in_group("cs16_team_ct").size()
	var selected_team := MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS
	if terrorist_count < counter_terrorist_count:
		selected_team = MATCH_STATE_SCRIPT.Team.TERRORISTS
	elif counter_terrorist_count < terrorist_count:
		selected_team = MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS
	else:
		selected_team = MATCH_STATE_SCRIPT.Team.TERRORISTS if randi_range(0, 1) == 0 else MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS
	_select_team(selected_team)


func hide_team_selection_without_choice() -> void:
	pending_team = MATCH_STATE_SCRIPT.Team.NONE
	team_panel.visible = false
	model_panel.visible = false
	buy_panel.visible = false
	visible_menu = false
	set_gameplay_overlay_visible(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _select_spectator() -> void:
	if not match_state.select_spectator():
		return
	pending_team = MATCH_STATE_SCRIPT.Team.NONE
	selected_model = ""
	team_panel.visible = false
	model_panel.visible = false
	buy_panel.visible = false
	visible_menu = false
	set_gameplay_overlay_visible(true)
	team_selected.emit(MATCH_STATE_SCRIPT.Team.SPECTATOR)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	status_label.text = "Режим наблюдателя"


func _select_category(category: String) -> void:
	if not CATEGORY_KEYS.has(category):
		return
	selected_category = category
	category_selection_active = false
	category_row.visible = false
	select_category_label.visible = false
	buy_divider.visible = false
	autobuy_button.visible = false
	rebuy_button.visible = false
	item_scroll.visible = true
	item_info_panel.visible = true
	category_back_button.visible = true
	category_back_button.text = "Отмена"
	footer_label.text = "Esc / 0 — категории"
	title_label.text = String(CATEGORY_LABELS.get(category, category)).to_upper()
	_refresh_items()


func _show_category_selection() -> void:
	category_selection_active = true
	selected_category = ""
	category_row.visible = true
	select_category_label.visible = true
	buy_divider.visible = true
	autobuy_button.visible = true
	rebuy_button.visible = true
	item_scroll.visible = false
	item_info_panel.visible = false
	category_back_button.visible = true
	category_back_button.text = "Отмена"
	title_label.text = "BUY MENU"
	footer_label.text = "Esc — закрыть"
	_update_buy_status()


func _on_buy_cancel_pressed() -> void:
	if category_selection_active:
		hide_menu()
	else:
		_show_category_selection()


func _update_buy_status() -> void:
	if match_state == null or buy_system == null:
		return
	money_label.text = "$%d" % match_state.money
	var time_left := match_state.get_buy_time_remaining()
	var can_buy_now := buy_system.in_buy_zone and buy_system.buy_zone_team == match_state.team and time_left > 0.0 and match_state.can_buy()
	if not buy_system.in_buy_zone:
		status_label.text = "Покупка доступна только в зоне закупки."
	elif buy_system.buy_zone_team != match_state.team:
		status_label.text = "Это зона закупки другой команды."
	elif time_left <= 0.0:
		status_label.text = "Время закупки закончилось."
	else:
		status_label.text = "Время закупки: %.1f сек." % time_left
	if autobuy_button != null:
		autobuy_button.disabled = not can_buy_now
	if rebuy_button != null:
		rebuy_button.disabled = not can_buy_now or not buy_system.has_rebuy_snapshot()


func refresh_items() -> void:
	_refresh_items()


func _refresh_items() -> void:
	if item_list == null:
		return
	for child in item_list.get_children():
		item_list.remove_child(child)
		child.queue_free()
	_update_buy_status()
	var ids := buy_system.get_items_for_category(selected_category, match_state.team)
	if ids.is_empty():
		var unavailable := Label.new()
		unavailable.text = "В этой категории пока нет доступных предметов."
		item_list.add_child(unavailable)
		return
	for item_index in range(ids.size()):
		var item_id: String = ids[item_index]
		var item := buy_system.get_item(item_id)
		var buy_button := Button.new()
		buy_button.name = "BuyItem_%s" % item_id
		buy_button.text = "%d. %s" % [item_index + 1, str(item.name)]
		buy_button.custom_minimum_size = Vector2(148, 20)
		buy_button.size = Vector2(148, 20)
		buy_button.add_theme_font_size_override("font_size", 12)
		buy_button.set_meta("cs16_buy_item_id", item_id)
		buy_button.disabled = not buy_system.can_purchase(item_id, match_state.team, match_state, weapon_controller, damageable, grenade_controller)
		buy_button.pressed.connect(_purchase.bind(item_id))
		buy_button.focus_entered.connect(_show_item_info.bind(item_id))
		buy_button.mouse_entered.connect(_show_item_info.bind(item_id))
		item_list.add_child(buy_button)
	if not ids.is_empty():
		_show_item_info(ids[0])
		call_deferred("_focus_first_purchase_button")


func _focus_first_purchase_button() -> void:
	if item_list == null or not item_list.is_inside_tree():
		return
	for child in item_list.get_children():
		if child is Button and not (child as Button).disabled:
			(child as Button).grab_focus()
			return


func _show_item_info(item_id: String) -> void:
	if item_info_title == null or buy_system == null:
		return
	var item := buy_system.get_item(item_id)
	if item.is_empty():
		return
	item_info_title.text = str(item.get("name", item_id))
	item_info_price.text = "$%d" % buy_system.get_price(item_id, weapon_controller, damageable)
	var team_name := "CT" if match_state.team == MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS else "T"
	var team_allowed: bool = match_state.team in item.get("teams", [])
	var can_buy := buy_system.can_purchase(item_id, match_state.team, match_state, weapon_controller, damageable, grenade_controller)
	var state_text := "Доступно для покупки" if can_buy else "Сейчас купить нельзя"
	if not team_allowed:
		state_text = "Недоступно для команды " + team_name
	elif not buy_system.in_buy_zone:
		state_text = "Требуется зона закупки"
	elif match_state.get_buy_time_remaining() <= 0.0:
		state_text = "Время закупки закончилось"
	elif not match_state.can_afford(buy_system.get_price(item_id, weapon_controller, damageable)):
		state_text = "Недостаточно денег"
	item_info_description.text = state_text


func _purchase(item_id: String) -> void:
	if buy_system.purchase(item_id, match_state.team, match_state, weapon_controller, damageable, grenade_controller):
		status_label.text = "Куплено: %s" % str(buy_system.get_item(item_id).name)
		_play_item_purchase_sound(item_id)
	else:
		status_label.text = "Покупка недоступна: проверьте деньги, команду, зону и время."
	_refresh_items()


func _run_autobuy() -> void:
	var purchased := buy_system.autobuy(match_state.team, match_state, weapon_controller, damageable, grenade_controller)
	if purchased.is_empty():
		status_label.text = "Автозакупка не выполнена: нет доступных покупок."
	else:
		status_label.text = "Автозакупка: " + ", ".join(PackedStringArray(purchased))
		_play_item_purchase_sound(purchased[purchased.size() - 1])
	_update_buy_status()


func _run_rebuy() -> void:
	var purchased := buy_system.rebuy(match_state.team, match_state, weapon_controller, damageable, grenade_controller)
	if purchased.is_empty():
		status_label.text = "Повторная закупка недоступна."
	else:
		status_label.text = "Повторная закупка: " + ", ".join(purchased)
		_play_item_purchase_sound(purchased[purchased.size() - 1])
	_update_buy_status()


func get_item_purchase_sound_path(item_id: String, team_value: int) -> String:
	if item_id not in ["kevlar", "vesthelm"]:
		return ""
	if team_value == MATCH_STATE_SCRIPT.Team.TERRORISTS:
		return "res://sound/items/tr_kevlar.wav"
	return "res://sound/items/kevlar.wav"


func _play_item_purchase_sound(item_id: String) -> void:
	if _item_audio == null:
		return
	var path := get_item_purchase_sound_path(item_id, match_state.team)
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	var stream := load(path) as AudioStream
	if stream == null:
		return
	_item_audio.stream = stream
	_item_audio.play()
