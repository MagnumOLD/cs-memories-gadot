extends Control
class_name CS16Crosshair
## Owns the classic four-segment crosshair and its movement/fire response.

const WEAPON_GAPS := {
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

var match_state: CS16MatchState
var player: CharacterBody3D
var weapon_controller: CS16WeaponController
var grenade_controller: CS16GrenadeController
var bomb_controller: CS16BombController
var segments: Array[ColorRect] = []
var crosshair_material: CanvasItemMaterial
var crosshair_color := Color(0.0, 1.0, 0.0)
var crosshair_size_scale := 1.0
var crosshair_translucent := true
var crosshair_dynamic := true
var _distance := 0.0
var _last_fire_time := -1.0
var _weapon_name := ""
var _alpha := 255.0


func configure(state: CS16MatchState, controlled_player: CharacterBody3D,
		weapons: CS16WeaponController, grenades: CS16GrenadeController,
		bomb: CS16BombController) -> void:
	match_state = state
	player = controlled_player
	weapon_controller = weapons
	grenade_controller = grenades
	bomb_controller = bomb


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left = -16.0
	offset_top = -16.0
	offset_right = 16.0
	offset_bottom = 16.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	crosshair_material = CanvasItemMaterial.new()
	crosshair_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	for _index in range(4):
		var segment := ColorRect.new()
		segment.color = Color(50.0 / 255.0, 250.0 / 255.0, 50.0 / 255.0, 1.0)
		segment.material = crosshair_material
		segment.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(segment)
		segments.append(segment)


func set_settings(color: Color, size_scale: float, translucent: bool, dynamic: bool) -> void:
	crosshair_color = color
	crosshair_size_scale = clampf(size_scale, 0.5, 8.0)
	crosshair_translucent = translucent
	crosshair_dynamic = dynamic
	_alpha = 255.0
	if crosshair_material != null:
		crosshair_material.blend_mode = CanvasItemMaterial.BLEND_MODE_MIX


func update_crosshair(delta: float, hud_enabled: bool, overlay_enabled: bool,
		menu_open: bool, team_selection_visible: bool, model_selection_visible: bool,
		scoreboard_visible: bool, weapon_selection_visible: bool) -> void:
	if segments.size() != 4:
		return
	var playable_team := match_state != null and match_state.team in [CS16MatchState.Team.TERRORISTS, CS16MatchState.Team.COUNTER_TERRORISTS]
	var selected_weapon := get_weapon_name()
	var sniper_weapon := selected_weapon in ["awp", "scout", "sg550", "g3sg1"]
	visible = hud_enabled and playable_team and overlay_enabled and not menu_open and not team_selection_visible and not model_selection_visible and not scoreboard_visible and not sniper_weapon and not weapon_selection_visible and (weapon_controller == null or not weapon_controller.is_scope_enabled())
	if not visible:
		return
	var weapon_gap: Vector2i = WEAPON_GAPS.get(selected_weapon, Vector2i(4, 3))
	var base_distance := float(weapon_gap.x)
	var min_distance := base_distance
	var delta_distance := float(weapon_gap.y)
	var accuracy_flags := get_accuracy_flags(selected_weapon)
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
			var run_limit := get_run_limit(selected_weapon)
			var moving_fast := speed > 0.0 if run_limit <= 0.0 else speed >= run_limit
			if moving_fast and (accuracy_flags & 2) != 0:
				min_distance *= 1.5
		if (accuracy_flags & 8) != 0:
			min_distance *= 1.4
		if (accuracy_flags & 16) != 0:
			min_distance *= 1.4
		min_distance = maxf(min_distance, base_distance * 0.5)
	if selected_weapon != _weapon_name:
		_weapon_name = selected_weapon
		_distance = min_distance
		_alpha = 255.0
		_last_fire_time = float(weapon_controller.last_fire_time) if weapon_controller != null else -1.0
	var current_fire_time := float(weapon_controller.last_fire_time) if weapon_controller != null else -1.0
	if current_fire_time < _last_fire_time:
		_last_fire_time = current_fire_time
		_distance = min_distance
		_alpha = 255.0
	if current_fire_time > _last_fire_time + 0.0001:
		_distance = minf(_distance + delta_distance, 15.0)
		_alpha = maxf(_alpha - 40.0, 120.0)
		_last_fire_time = current_fire_time
	elif delta > 0.0:
		_distance -= (100.0 * delta) * (0.013 * _distance + 0.1)
		_alpha = minf(_alpha + 200.0 * delta, 255.0)
	_distance = maxf(_distance, min_distance)
	var scale := crosshair_size_scale
	var gap := _distance * scale
	var length := ((_distance - min_distance) * 0.5 + 5.0) * scale
	var thickness := 1.0
	var center := Vector2(16.0, 16.0) * scale
	offset_left = -16.0 * scale
	offset_top = -16.0 * scale
	offset_right = 16.0 * scale
	offset_bottom = 16.0 * scale
	segments[0].position = Vector2(center.x - thickness * 0.5, center.y - gap - length)
	segments[0].size = Vector2(thickness, length)
	segments[1].position = Vector2(center.x - thickness * 0.5, center.y + gap)
	segments[1].size = Vector2(thickness, length)
	segments[2].position = Vector2(center.x - gap - length, center.y - thickness * 0.5)
	segments[2].size = Vector2(length, thickness)
	segments[3].position = Vector2(center.x + gap, center.y - thickness * 0.5)
	segments[3].size = Vector2(length, thickness)
	var display_color := crosshair_color
	display_color.a = (0.55 if crosshair_translucent else 1.0) * (_alpha / 255.0)
	for segment in segments:
		segment.color = display_color


func get_weapon_name() -> String:
	if bomb_controller != null and bomb_controller.has_selected_bomb():
		return "c4"
	if grenade_controller != null and grenade_controller.has_selected_grenade():
		return grenade_controller.selected_grenade
	return weapon_controller.current_weapon if weapon_controller != null else "ak47"


func get_accuracy_flags(weapon_name: String) -> int:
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


func get_run_limit(weapon_name: String) -> float:
	if weapon_name == "p90":
		return 170.0
	if weapon_name in ["aug", "galil", "famas", "m249", "m4a1", "sg552", "ak47"]:
		return 140.0
	return 0.0
