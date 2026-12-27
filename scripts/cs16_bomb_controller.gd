extends Node
class_name CS16BombController

const WORLD_ITEM_SCENE := preload("res://scenes/world_item.tscn")
const MODEL_TEXTURE_BINDER := preload("res://scripts/cs16_model_texture_binder.gd")
## Classic single-carrier C4 planting, fuse and defuse rules for the de_dust2 prototype.

enum BombState {
	NONE,
	CARRIED,
	DROPPED,
	PLANTING,
	PLANTED,
	DEFUSING,
	EXPLODED,
	DEFUSED,
}

const PLANT_SECONDS := 3.0
const BOMB_FUSE_SECONDS := 35.0
const DEFUSE_SECONDS := 10.0
const DEFUSE_WITH_KIT_SECONDS := 5.0
const INTERACTION_RADIUS := 1.6
const PLANT_MOVE_TOLERANCE := 0.18
const EXPLOSION_RADIUS := 20.0

signal bomb_state_changed(state: int)
signal bomb_planted(site: String)
signal bomb_timer_changed(seconds_left: float)
signal round_result(winner: int)

var match_state: CS16MatchState
var buy_system: CS16BuySystem
var player: CharacterBody3D
var world_root: Node3D
var bomb_state := BombState.NONE
var has_bomb := false
var bomb_selected := false
var current_bomb_site := ""
var planted_position := Vector3.ZERO
var _plant_started_at_msec := 0
var _plant_origin := Vector3.ZERO
var _plant_button_held := false
var _plant_speed_scale_before := -1.0
var _planted_at_msec := 0
var _defuse_started_at_msec := 0
var _defuse_duration := DEFUSE_SECONDS
var _planted_device: Node3D
var _last_timer_second := -1


func configure(state: CS16MatchState, purchases: CS16BuySystem, controlled_player: CharacterBody3D, world: Node3D) -> void:
	match_state = state
	buy_system = purchases
	player = controlled_player
	world_root = world


func assign_bomb(carrier: CharacterBody3D) -> bool:
	if match_state == null or match_state.team != CS16MatchState.Team.TERRORISTS:
		return false
	if bomb_state not in [BombState.NONE, BombState.CARRIED, BombState.DROPPED]:
		return false
	player = carrier
	has_bomb = true
	bomb_selected = false
	_set_state(BombState.CARRIED)
	return true


func clear_carried_bomb() -> void:
	if bomb_state == BombState.CARRIED:
		has_bomb = false
		bomb_selected = false
		_set_state(BombState.NONE)


func drop_carried_bomb() -> bool:
	if not has_bomb or bomb_state not in [BombState.CARRIED, BombState.PLANTING] or player == null:
		return false
	var world := world_root
	if world == null:
		return false
	var dropped := WORLD_ITEM_SCENE.instantiate() as CS16WorldItem
	if dropped == null:
		return false
	dropped.configure("c4")
	world.add_child(dropped)
	var forward := -player.global_basis.z
	dropped.global_position = player.global_position + forward * 0.55 + Vector3.UP * 0.2
	dropped.global_rotation.y = player.global_rotation.y
	dropped.apply_central_impulse(forward * 0.06 + Vector3.UP * 0.06)
	has_bomb = false
	bomb_selected = false
	_plant_button_held = false
	_restore_plant_speed()
	_plant_started_at_msec = 0
	_set_state(BombState.DROPPED)
	return true


func try_pickup_bomb(carrier: CharacterBody3D) -> bool:
	if bomb_state != BombState.DROPPED or carrier == null or match_state == null:
		return false
	if match_state.team != CS16MatchState.Team.TERRORISTS or not carrier.is_in_group("cs16_team_t"):
		return false
	var damageable := carrier.get_node_or_null("CS16Damageable") as CS16Damageable
	if damageable == null or not damageable.is_alive:
		return false
	return assign_bomb(carrier)


func select_bomb() -> bool:
	if not has_bomb or bomb_state != BombState.CARRIED:
		return false
	bomb_selected = true
	return true


func clear_selection() -> void:
	bomb_selected = false


func toggle_selection() -> bool:
	if not has_bomb or bomb_state != BombState.CARRIED:
		return false
	bomb_selected = not bomb_selected
	return true


func has_selected_bomb() -> bool:
	return has_bomb and bomb_selected and bomb_state == BombState.CARRIED


func set_bomb_zone(site: String, inside: bool) -> void:
	if inside:
		current_bomb_site = site
	elif current_bomb_site == site:
		current_bomb_site = ""


func begin_plant() -> bool:
	if not has_selected_bomb() or not in_bomb_zone() or match_state == null or player == null:
		return false
	if not match_state.round_active or match_state.team != CS16MatchState.Team.TERRORISTS:
		return false
	if not _is_player_on_ground():
		return false
	_plant_started_at_msec = Time.get_ticks_msec()
	_plant_button_held = true
	_plant_speed_scale_before = float(player.get("game_speed_scale"))
	player.set("game_speed_scale", 1.0 / 320.0)
	player.velocity = Vector3.ZERO
	_play_world_sound("c4_click.wav")
	_plant_origin = player.global_position
	_set_state(BombState.PLANTING)
	return true


func release_plant_input() -> void:
	if bomb_state == BombState.PLANTING:
		_plant_button_held = false
		_cancel_plant()


func _is_player_on_ground() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var movement_state: Variant = player.get("state")
	return movement_state != null and bool(movement_state.on_floor)


func _restore_plant_speed() -> void:
	if _plant_speed_scale_before < 0.0:
		return
	if player != null and is_instance_valid(player):
		player.set("game_speed_scale", _plant_speed_scale_before)
	_plant_speed_scale_before = -1.0


func in_bomb_zone() -> bool:
	return not current_bomb_site.is_empty()


func try_interact() -> bool:
	if bomb_state not in [BombState.PLANTED, BombState.DEFUSING] or player == null or match_state == null:
		return false
	if match_state.team != CS16MatchState.Team.COUNTER_TERRORISTS:
		return false
	if player.global_position.distance_to(planted_position) > INTERACTION_RADIUS:
		return false
	if bomb_state == BombState.DEFUSING:
		return true
	_defuse_started_at_msec = Time.get_ticks_msec()
	_defuse_duration = DEFUSE_WITH_KIT_SECONDS if buy_system != null and buy_system.defuse_kit_owned else DEFUSE_SECONDS
	_set_state(BombState.DEFUSING)
	_play_world_sound("c4_disarm.wav")
	return true


func get_hud_text() -> String:
	match bomb_state:
		BombState.CARRIED:
			return "C4 — нажми 5, чтобы выбрать" if not bomb_selected else ("C4 — зона " + current_bomb_site if in_bomb_zone() else "C4 — иди на точку A/B")
		BombState.DROPPED:
			return "C4 — бомба на земле"
		BombState.PLANTING:
			var elapsed := float(Time.get_ticks_msec() - _plant_started_at_msec) / 1000.0
			return "УСТАНОВКА C4: %.1f сек." % maxf(0.0, PLANT_SECONDS - elapsed)
		BombState.PLANTED, BombState.DEFUSING:
			var elapsed_bomb := float(Time.get_ticks_msec() - _planted_at_msec) / 1000.0
			var remaining := maxf(0.0, BOMB_FUSE_SECONDS - elapsed_bomb)
			return ("РАЗМИНИРОВАНИЕ — " if bomb_state == BombState.DEFUSING else "БОМБА — ") + "%.1f сек." % remaining
		BombState.EXPLODED:
			return "C4 ВЗОРВАНА"
		BombState.DEFUSED:
			return "C4 ОБЕЗВРЕЖЕНА"
		_:
			return ""


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if bomb_state == BombState.PLANTING:
		if player == null or not _plant_button_held or not in_bomb_zone() or not _is_player_on_ground() or player.global_position.distance_to(_plant_origin) > PLANT_MOVE_TOLERANCE:
			_cancel_plant()
			return
		var plant_elapsed := float(now - _plant_started_at_msec) / 1000.0
		if plant_elapsed >= PLANT_SECONDS:
			_complete_plant()
	elif bomb_state in [BombState.PLANTED, BombState.DEFUSING]:
		var elapsed := float(now - _planted_at_msec) / 1000.0
		var remaining := maxf(0.0, BOMB_FUSE_SECONDS - elapsed)
		var second := int(ceil(remaining))
		if second != _last_timer_second:
			_last_timer_second = second
			bomb_timer_changed.emit(remaining)
			_play_world_sound(_get_bomb_beep_file(remaining), -8.0)
		if remaining <= 0.0:
			_explode_bomb()
			return
		if bomb_state == BombState.DEFUSING:
			if player == null or player.global_position.distance_to(planted_position) > INTERACTION_RADIUS:
				_set_state(BombState.PLANTED)
				return
			var defuse_elapsed := float(now - _defuse_started_at_msec) / 1000.0
			if defuse_elapsed >= _defuse_duration:
				_complete_defuse()


func _cancel_plant() -> void:
	_plant_started_at_msec = 0
	_plant_button_held = false
	_restore_plant_speed()
	_set_state(BombState.CARRIED)


func _complete_plant() -> void:
	if bomb_state != BombState.PLANTING or player == null:
		return
	_restore_plant_speed()
	_plant_button_held = false
	planted_position = player.global_position + Vector3.UP * 0.08
	has_bomb = false
	bomb_selected = false
	_planted_at_msec = Time.get_ticks_msec()
	_last_timer_second = -1
	_spawn_planted_device()
	_play_world_sound("c4_plant.wav")
	_set_state(BombState.PLANTED)
	bomb_planted.emit(current_bomb_site)


func _spawn_planted_device() -> void:
	var world := world_root
	if world == null:
		return
	_planted_device = Node3D.new()
	_planted_device.name = "CS16PlantedC4"
	var planted_scene := load("res://models/items/c4_planted/worldmodel.scn") as PackedScene
	if planted_scene == null:
		push_error("Could not load the original CS16 planted C4 world model.")
		return
	var original_model := planted_scene.instantiate() as Node3D
	if original_model == null:
		push_error("Could not instantiate the original CS16 planted C4 world model.")
		return
	original_model.name = "OriginalPlantedC4Model"
	var textured_surfaces := MODEL_TEXTURE_BINDER.apply_equipment_world(original_model, "c4_planted")
	if textured_surfaces <= 0:
		original_model.free()
		push_error("Original CS16 planted C4 world model has no bound GoldSrc textures.")
		return
	_planted_device.add_child(original_model)
	var led := OmniLight3D.new()
	led.name = "C4StatusLight"
	led.position = Vector3(0.0, 0.08, 0.0)
	led.light_color = Color(1.0, 0.04, 0.025)
	led.light_energy = 0.65
	led.omni_range = 1.1
	led.shadow_enabled = false
	_planted_device.add_child(led)
	world.add_child(_planted_device)
	_planted_device.global_position = planted_position


func _complete_defuse() -> void:
	_set_state(BombState.DEFUSED)
	_play_world_sound("c4_disarmed.wav")
	_remove_planted_device()
	if match_state != null:
		match_state.finish_round(CS16MatchState.Team.COUNTER_TERRORISTS)
	round_result.emit(CS16MatchState.Team.COUNTER_TERRORISTS)


func _explode_bomb() -> void:
	if bomb_state not in [BombState.PLANTED, BombState.DEFUSING]:
		return
	_set_state(BombState.EXPLODED)
	_play_world_sound("c4_explode1.wav", -1.0)
	_apply_bomb_damage()
	_spawn_bomb_blast()
	_remove_planted_device()
	if match_state != null:
		match_state.finish_round(CS16MatchState.Team.TERRORISTS)
	round_result.emit(CS16MatchState.Team.TERRORISTS)


func _apply_bomb_damage() -> void:
	if player == null:
		return
	for candidate in get_tree().get_nodes_in_group("cs16_players"):
		if not is_instance_valid(candidate) or not (candidate is CharacterBody3D):
			continue
		var target := candidate as CharacterBody3D
		var damageable := target.get_node_or_null("CS16Damageable") as CS16Damageable
		if damageable == null or not damageable.is_alive:
			continue
		var target_position := target.global_position + Vector3.UP * 0.85
		var distance := planted_position.distance_to(target_position)
		if distance > EXPLOSION_RADIUS:
			continue
		var amount := 500.0 * (1.0 - distance / EXPLOSION_RADIUS)
		damageable.apply_damage(amount, target_position, (target_position - planted_position).normalized(), player, CS16Damageable.HITGROUP_GENERIC)


func _spawn_bomb_blast() -> void:
	var world := world_root
	if world == null:
		return
	var light := OmniLight3D.new()
	light.name = "CS16BombBlast"
	light.light_color = Color(1.0, 0.52, 0.2)
	light.light_energy = 8.0
	light.omni_range = 20.0
	light.shadow_enabled = false
	world.add_child(light)
	light.global_position = planted_position
	var tween := get_tree().create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.35)
	tween.tween_callback(light.queue_free)


func _get_bomb_beep_file(seconds_left: float) -> String:
	if seconds_left > 28.0:
		return "c4_beep1.wav"
	if seconds_left > 21.0:
		return "c4_beep2.wav"
	if seconds_left > 14.0:
		return "c4_beep3.wav"
	if seconds_left > 7.0:
		return "c4_beep4.wav"
	return "c4_beep5.wav"


func _play_world_sound(file_name: String, volume_db: float = -3.0) -> void:
	var world := world_root
	if world == null:
		return
	var stream := load("res://sound/weapons/" + file_name) as AudioStream
	if stream == null:
		push_warning("Original CS16 C4 sound is unavailable: " + file_name)
		return
	var audio := AudioStreamPlayer3D.new()
	audio.name = "CS16C4Audio"
	audio.stream = stream
	audio.volume_db = volume_db
	audio.unit_size = 1.0
	audio.max_distance = 45.0
	world.add_child(audio)
	audio.global_position = planted_position if bomb_state in [BombState.PLANTED, BombState.DEFUSING, BombState.EXPLODED, BombState.DEFUSED] else (player.global_position if player != null else Vector3.ZERO)
	audio.finished.connect(audio.queue_free)
	audio.play()


func _remove_planted_device() -> void:
	if is_instance_valid(_planted_device):
		_planted_device.queue_free()
	_planted_device = null


func reset_for_new_round() -> void:
	_restore_plant_speed()
	_plant_button_held = false
	_remove_planted_device()
	has_bomb = false
	bomb_selected = false
	current_bomb_site = ""
	planted_position = Vector3.ZERO
	_plant_started_at_msec = 0
	_planted_at_msec = 0
	_defuse_started_at_msec = 0
	_last_timer_second = -1
	_set_state(BombState.NONE)


func _set_state(value: BombState) -> void:
	if bomb_state == value:
		return
	bomb_state = value
	bomb_state_changed.emit(bomb_state)
