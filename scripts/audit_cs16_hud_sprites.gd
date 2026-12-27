extends SceneTree
## Verifies the extracted original GoldSrc HUD atlases and the regions used by the CS16 HUD.

const HUD1 := preload("res://sprites/original_hud/640hud1.png")
const HUD2 := preload("res://sprites/original_hud/640hud2.png")
const HUD3 := preload("res://sprites/original_hud/640hud3.png")
const HUD7 := preload("res://sprites/original_hud/640hud7.png")

const HUD7_REGIONS := {
	"cross": Rect2(48, 25, 24, 24),
	"suit_full": Rect2(0, 25, 24, 24),
	"suit_empty": Rect2(24, 25, 24, 24),
	"dollar": Rect2(192, 25, 18, 25),
	"stopwatch": Rect2(144, 72, 24, 24),
	"number_0": Rect2(0, 0, 20, 25),
	"number_1": Rect2(23, 0, 20, 25),
	"number_2": Rect2(47, 0, 20, 25),
	"number_3": Rect2(70, 0, 20, 25),
	"number_4": Rect2(95, 0, 20, 25),
	"number_5": Rect2(119, 0, 20, 25),
	"number_6": Rect2(144, 0, 20, 25),
	"number_7": Rect2(169, 0, 20, 25),
	"number_8": Rect2(192, 0, 20, 25),
	"number_9": Rect2(216, 0, 20, 25),
	"c4": Rect2(0, 148, 32, 32),
	"defuser": Rect2(32, 148, 32, 32),
}

const HUD2_REGIONS := {
	"item_healthkit": Rect2(176, 48, 44, 44),
	"item_battery": Rect2(176, 0, 44, 44),
}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for atlas in [HUD1, HUD2, HUD3, HUD7]:
		if atlas == null or atlas.get_width() != 256 or atlas.get_height() != 256:
			_fail("An original 640 HUD atlas is missing or has incorrect dimensions.")
			return
	if not _validate_region(HUD3, Rect2(0, 180, 170, 45), "selection"):
		return
	var manifest_text := FileAccess.get_file_as_string("res://sprites/original_hud/manifest.json")
	var manifest_value: Variant = JSON.parse_string(manifest_text)
	if not manifest_value is Dictionary:
		_fail("The original CS16 HUD manifest is missing or invalid.")
		return
	var weapon_icons: Dictionary = manifest_value.get("weapon_icons", {})
	if weapon_icons.size() < 25:
		_fail("The original CS16 weapon selection icon definitions are incomplete.")
		return
	for weapon_name in weapon_icons:
		var icon_set: Dictionary = weapon_icons[weapon_name]
		for icon_state in ["active", "inactive"]:
			var icon_data: Dictionary = icon_set.get(icon_state, {})
			var atlas_name := String(icon_data.get("atlas", ""))
			var region_values: Array = icon_data.get("region", [])
			if atlas_name.is_empty() or region_values.size() != 4:
				_fail("Weapon icon metadata is incomplete: %s/%s" % [weapon_name, icon_state])
				return
			var icon_atlas := load("res://sprites/original_hud/%s.png" % atlas_name) as Texture2D
			if icon_atlas == null:
				_fail("Original weapon icon atlas is missing: " + atlas_name)
				return
			var icon_region := Rect2(float(region_values[0]), float(region_values[1]), float(region_values[2]), float(region_values[3]))
			if not _validate_region(icon_atlas, icon_region, "%s/%s" % [weapon_name, icon_state]):
				return

	for region_name in HUD7_REGIONS:
		if not _validate_region(HUD7, HUD7_REGIONS[region_name], region_name):
			return
	for region_name in HUD2_REGIONS:
		if not _validate_region(HUD2, HUD2_REGIONS[region_name], region_name):
			return

	var hud_definition := FileAccess.get_file_as_string("res://sprites/original_hud/hud.txt")
	if hud_definition.is_empty() or not hud_definition.contains("cross") or not hud_definition.contains("stopwatch"):
		_fail("The original CS16 hud.txt definition file is missing or incomplete.")
		return
	var original_buy_menu := FileAccess.get_file_as_string("res://data/cs16_original_ui/resource/UI/MainBuyMenu.res.txt")
	var original_buy_root := FileAccess.get_file_as_string("res://data/cs16_original_ui/resource/UI/BuyMenu.res.txt")
	var original_game_menu := FileAccess.get_file_as_string("res://data/cs16_original_ui/resource/GameMenu.res.txt")
	var original_autobuy := FileAccess.get_file_as_string("res://data/cs16_original_ui/autobuy.txt")
	var original_rebuy := FileAccess.get_file_as_string("res://data/cs16_original_ui/rebuy.txt")
	if original_buy_menu.is_empty() or original_buy_root.is_empty() or original_game_menu.is_empty() or original_autobuy.is_empty() or original_rebuy.is_empty():
		_fail("Original CS16 Buy Menu, Game Menu, Autobuy or Rebuy reference resources are missing.")
		return
	for expected in ["pistols", "shotguns", "submachineguns", "rifles", "machineguns", "primaryammo", "secammo", "equipment", "AutobuyButton", "RebuyButton"]:
		if not original_buy_menu.contains(expected):
			_fail("Original CS16 MainBuyMenu.res is missing " + expected)
			return
	if not original_autobuy.contains("m4a1") or not original_rebuy.contains("PrimaryWeapon"):
		_fail("Original CS16 Autobuy/Rebuy priority resources are incomplete.")
		return
	print("CS16 original HUD and UI resource audit passed")
	quit(0)


func _validate_region(atlas: Texture2D, region: Rect2, region_name: String) -> bool:
	if region.position.x < 0.0 or region.position.y < 0.0 or region.end.x > atlas.get_width() or region.end.y > atlas.get_height():
		_fail("Original HUD sprite region is outside its atlas: " + region_name)
		return false
	var texture := AtlasTexture.new()
	texture.atlas = atlas
	texture.region = region
	if texture.get_width() != int(region.size.x) or texture.get_height() != int(region.size.y):
		_fail("Original HUD AtlasTexture region has incorrect dimensions: " + region_name)
		return false
	return true


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
