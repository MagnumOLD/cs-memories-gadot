extends Node
class_name CS16WeaponController
## Single-player CS 1.6 pistol gameplay. GoldSrc units are converted through UNIT_SCALE.

signal weapon_changed(weapon_name: String)
signal ammo_changed(weapon_name: String, magazine: int, reserve: int)
signal shot_fired(weapon_name: String, hit: bool, damage: float)
signal target_damaged(target: Node, amount: float)
signal hit_registered(target: Node, hitgroup: int, health_damage: float, hit_position: Vector3)

const UNIT_SCALE := 0.025
const AUTO_ACCURACY_WEAPONS := ["ak47", "m4a1", "galil", "famas", "aug", "sg552", "mac10", "tmp", "mp5", "ump45", "p90", "m249"]
const SCOPED_WEAPONS := ["awp", "scout", "g3sg1", "sg550", "aug", "sg552"]

const WEAPONS := {
	"usp": {
		"magazine_size": 12, "max_reserve": 100, "starting_reserve": 24,
		"damage": 34.0, "silenced_damage": 30.0, "range": 4096.0,
		"range_modifier": 0.79, "fire_interval": 0.15, "reload_time": 2.7,
		"empty_interval": 0.2, "accuracy_start": 0.92, "accuracy_min": 0.6,
		"accuracy_recovery_interval": 0.3, "accuracy_recovery_rate": 0.275,
		"silencer_time": 3.13, "recoil_degrees": 2.0,
		"penetration_count": 1, "bullet_type": "45acp", "max_speed": 250.0,
	},
	"glock18": {
		"magazine_size": 20, "max_reserve": 120, "starting_reserve": 40,
		"damage": 25.0, "range": 8192.0, "range_modifier": 0.75,
		"fire_interval": 0.15, "reload_time": 2.2, "empty_interval": 0.2,
		"accuracy_start": 0.9, "accuracy_min": 0.6,
		"accuracy_recovery_interval": 0.325, "accuracy_recovery_rate": 0.275,
		"recoil_degrees": 0.0, "penetration_count": 1, "bullet_type": "9mm", "max_speed": 250.0, "burst_cycle_time": 0.5, "burst_shot_interval": 0.1,
	},
	"ak47": {
		"magazine_size": 30, "max_reserve": 90, "starting_reserve": 90,
		"damage": 36.0, "range": 8192.0, "range_modifier": 0.98,
		"fire_interval": 0.0955, "reload_time": 2.45, "empty_interval": 0.2,
		"accuracy_start": 0.2, "accuracy_min": 0.2, "accuracy_divisor": 200.0,
		"accuracy_base": 0.35, "accuracy_max": 1.25,
		"penetration_count": 2, "bullet_type": "762mm",
		"penetration_power": 39, "penetration_distance": 5000.0,
		"recoil_degrees": 0.0, "max_speed": 221.0, "automatic": true,
	},
	"m4a1": {
		"magazine_size": 30, "max_reserve": 90, "starting_reserve": 90,
		"damage": 32.0, "silenced_damage": 33.0, "range": 8192.0,
		"range_modifier": 0.97, "silenced_range_modifier": 0.95,
		"fire_interval": 0.0875, "reload_time": 3.05, "empty_interval": 0.2,
		"accuracy_start": 0.2, "accuracy_min": 0.2, "accuracy_divisor": 220.0,
		"accuracy_base": 0.3, "accuracy_max": 1.0,
		"penetration_count": 2, "bullet_type": "556mm",
		"penetration_power": 35, "penetration_distance": 4000.0,
		"recoil_degrees": 0.0, "max_speed": 230.0, "automatic": true,
	},
	"galil": {
		"magazine_size": 35, "max_reserve": 90, "starting_reserve": 90,
		"damage": 30.0, "range": 8192.0, "range_modifier": 0.98,
		"fire_interval": 0.0875, "reload_time": 2.45, "empty_interval": 0.2,
		"accuracy_start": 0.2, "accuracy_min": 0.2, "accuracy_divisor": 200.0,
		"accuracy_base": 0.35, "accuracy_max": 1.25,
		"penetration_count": 2, "bullet_type": "556mm",
		"penetration_power": 35, "penetration_distance": 4000.0,
		"recoil_degrees": 0.0, "max_speed": 240.0, "automatic": true,
	},
	"famas": {
		"magazine_size": 25, "max_reserve": 90, "starting_reserve": 90,
		"damage": 30.0, "burst_damage": 34.0, "range": 8192.0, "range_modifier": 0.96,
		"fire_interval": 0.0825, "reload_time": 3.3, "empty_interval": 0.2,
		"accuracy_start": 0.2, "accuracy_min": 0.2, "accuracy_divisor": 215.0,
		"accuracy_base": 0.3, "accuracy_max": 1.0,
		"penetration_count": 2, "bullet_type": "556mm",
		"penetration_power": 35, "penetration_distance": 4000.0,
		"recoil_degrees": 0.0, "max_speed": 240.0, "automatic": true, "burst_capable": true, "burst_cycle_time": 0.55, "burst_shot_interval": 0.1,
	},
	"aug": {
		"magazine_size": 30, "max_reserve": 90, "starting_reserve": 90,
		"damage": 32.0, "range": 8192.0, "range_modifier": 0.96,
		"fire_interval": 0.0825, "scoped_fire_interval": 0.135, "reload_time": 3.3, "empty_interval": 0.2,
		"accuracy_start": 0.2, "accuracy_min": 0.2, "accuracy_divisor": 215.0,
		"accuracy_base": 0.3, "accuracy_max": 1.0,
		"penetration_count": 2, "bullet_type": "556mm",
		"penetration_power": 35, "penetration_distance": 4000.0,
		"recoil_degrees": 0.0, "max_speed": 240.0, "automatic": true, "scoped": true,
	},
	"sg552": {
		"magazine_size": 30, "max_reserve": 90, "starting_reserve": 90,
		"damage": 33.0, "range": 8192.0, "range_modifier": 0.955,
		"fire_interval": 0.0825, "scoped_fire_interval": 0.135, "reload_time": 3.0, "empty_interval": 0.2,
		"accuracy_start": 0.2, "accuracy_min": 0.2, "accuracy_divisor": 220.0,
		"accuracy_base": 0.3, "accuracy_max": 1.0,
		"penetration_count": 2, "bullet_type": "556mm",
		"penetration_power": 35, "penetration_distance": 4000.0,
		"recoil_degrees": 0.0, "max_speed": 235.0, "max_speed_scoped": 200.0, "automatic": true, "scoped": true,
	},
	"awp": {
		"magazine_size": 10, "max_reserve": 30, "starting_reserve": 30,
		"damage": 115.0, "range": 8192.0, "range_modifier": 0.99,
		"fire_interval": 1.45, "reload_time": 2.5, "empty_interval": 0.2,
		"accuracy_start": 1.0, "accuracy_min": 0.0, "accuracy_divisor": 1.0,
		"accuracy_base": 0.0, "accuracy_max": 1.0,
		"penetration_count": 3, "bullet_type": "338magnum",
		"penetration_power": 45, "penetration_distance": 8000.0,
		"recoil_degrees": 0.0, "max_speed": 210.0, "max_speed_scoped": 150.0, "scoped": true,
	},
	"scout": {
		"magazine_size": 10, "max_reserve": 90, "starting_reserve": 90,
		"damage": 75.0, "range": 8192.0, "range_modifier": 0.98,
		"fire_interval": 1.25, "reload_time": 2.0, "empty_interval": 0.2,
		"accuracy_start": 0.2, "accuracy_min": 0.2, "accuracy_divisor": 1.0,
		"accuracy_base": 0.0, "accuracy_max": 0.98,
		"penetration_count": 3, "bullet_type": "762mm",
		"penetration_power": 39, "penetration_distance": 5000.0,
		"recoil_degrees": 0.0, "max_speed": 260.0, "max_speed_scoped": 220.0, "scoped": true,
	},
	"g3sg1": {
		"magazine_size": 20, "max_reserve": 90, "starting_reserve": 90,
		"damage": 80.0, "range": 8192.0, "range_modifier": 0.98,
		"fire_interval": 0.25, "reload_time": 3.5, "empty_interval": 0.2,
		"accuracy_start": 0.2, "accuracy_min": 0.0, "accuracy_divisor": 1.0,
		"accuracy_base": 0.0, "accuracy_max": 0.98,
		"penetration_count": 3, "bullet_type": "762mm",
		"penetration_power": 39, "penetration_distance": 5000.0,
		"recoil_degrees": 0.0, "max_speed": 210.0, "max_speed_scoped": 150.0, "automatic": true, "scoped": true,
	},
	"sg550": {
		"magazine_size": 30, "max_reserve": 90, "starting_reserve": 90,
		"damage": 70.0, "range": 8192.0, "range_modifier": 0.98,
		"fire_interval": 0.25, "reload_time": 3.35, "empty_interval": 0.2,
		"accuracy_start": 0.9, "accuracy_min": 0.0, "accuracy_divisor": 1.0,
		"accuracy_base": 0.0, "accuracy_max": 0.98,
		"penetration_count": 2, "bullet_type": "556mm",
		"penetration_power": 35, "penetration_distance": 4000.0,
		"recoil_degrees": 0.0, "max_speed": 210.0, "max_speed_scoped": 150.0, "automatic": true, "scoped": true,
	},
	"p228": {"magazine_size":13,"max_reserve":52,"starting_reserve":52,"damage":32.0,"range":4096.0,"range_modifier":0.8,"fire_interval":0.2,"reload_time":2.7,"empty_interval":0.2,"accuracy_start":0.9,"accuracy_min":0.6,"accuracy_recovery_interval":0.325,"accuracy_recovery_rate":0.3,"recoil_degrees":0.0,"penetration_count":1,"bullet_type":"357sig","max_speed":250.0},
	"deagle": {"magazine_size":7,"max_reserve":35,"starting_reserve":35,"damage":54.0,"range":4096.0,"range_modifier":0.81,"fire_interval":0.3,"reload_time":2.2,"empty_interval":0.2,"accuracy_start":0.9,"accuracy_min":0.55,"accuracy_recovery_interval":0.4,"accuracy_recovery_rate":0.35,"recoil_degrees":2.0,"penetration_count":2,"bullet_type":"50ae","max_speed":250.0},
	"fiveseven": {"magazine_size":20,"max_reserve":100,"starting_reserve":100,"damage":20.0,"range":4096.0,"range_modifier":0.885,"fire_interval":0.2,"reload_time":2.7,"empty_interval":0.2,"accuracy_start":0.92,"accuracy_min":0.725,"accuracy_recovery_interval":0.275,"accuracy_recovery_rate":0.25,"recoil_degrees":0.0,"penetration_count":1,"bullet_type":"57mm","max_speed":250.0},
	"elite": {"magazine_size":30,"max_reserve":120,"starting_reserve":120,"damage":36.0,"range":8192.0,"range_modifier":0.75,"fire_interval":0.2,"reload_time":4.5,"empty_interval":0.2,"accuracy_start":0.88,"accuracy_min":0.55,"accuracy_recovery_interval":0.325,"accuracy_recovery_rate":0.275,"recoil_degrees":0.0,"penetration_count":1,"bullet_type":"9mm","max_speed":250.0},
	"m3": {"magazine_size":8,"max_reserve":32,"starting_reserve":32,"damage":20.0,"range":3000.0,"range_modifier":1.0,"fire_interval":0.875,"reload_time":4.5,"empty_interval":0.2,"accuracy_start":1.0,"accuracy_min":1.0,"accuracy_recovery_interval":0.325,"accuracy_recovery_rate":0.3,"recoil_degrees":2.5,"penetration_count":1,"bullet_type":"buckshot","pellet_count":9,"pellet_spread":0.0675,"max_speed":230.0,"shotgun":true},
	"xm1014": {"magazine_size":7,"max_reserve":32,"starting_reserve":32,"damage":20.0,"range":3048.0,"range_modifier":1.0,"fire_interval":0.25,"reload_time":4.5,"empty_interval":0.2,"accuracy_start":1.0,"accuracy_min":1.0,"accuracy_recovery_interval":0.325,"accuracy_recovery_rate":0.3,"recoil_degrees":2.0,"penetration_count":1,"bullet_type":"buckshot","pellet_count":6,"pellet_spread":0.0725,"max_speed":240.0,"shotgun":true},
	"mac10": {"magazine_size":30,"max_reserve":100,"starting_reserve":100,"damage":29.0,"range":8192.0,"range_modifier":0.82,"fire_interval":0.07,"reload_time":3.15,"empty_interval":0.2,"accuracy_start":0.15,"accuracy_min":0.0,"accuracy_recovery_interval":0.3,"accuracy_recovery_rate":0.3,"accuracy_divisor":200.0,"accuracy_base":0.6,"accuracy_max":1.65,"penetration_count":1,"bullet_type":"45acp","max_speed":250.0,"automatic":true},
	"tmp": {"magazine_size":30,"max_reserve":120,"starting_reserve":120,"damage":20.0,"range":8192.0,"range_modifier":0.85,"fire_interval":0.07,"reload_time":2.12,"empty_interval":0.2,"accuracy_start":0.2,"accuracy_min":0.0,"accuracy_recovery_interval":0.3,"accuracy_recovery_rate":0.3,"accuracy_divisor":200.0,"accuracy_base":0.55,"accuracy_max":1.4,"penetration_count":1,"bullet_type":"9mm","max_speed":250.0,"automatic":true},
	"mp5": {"magazine_size":30,"max_reserve":120,"starting_reserve":120,"damage":26.0,"range":8192.0,"range_modifier":0.84,"fire_interval":0.075,"reload_time":2.63,"empty_interval":0.2,"accuracy_start":0.0,"accuracy_min":0.0,"accuracy_recovery_interval":0.3,"accuracy_recovery_rate":0.3,"accuracy_divisor":220.1,"accuracy_base":0.45,"accuracy_max":0.75,"penetration_count":1,"bullet_type":"9mm","max_speed":250.0,"automatic":true},
	"ump45": {"magazine_size":25,"max_reserve":100,"starting_reserve":100,"damage":30.0,"range":8192.0,"range_modifier":0.82,"fire_interval":0.1,"reload_time":3.5,"empty_interval":0.2,"accuracy_start":0.0,"accuracy_min":0.0,"accuracy_recovery_interval":0.3,"accuracy_recovery_rate":0.3,"accuracy_divisor":210.0,"accuracy_base":0.5,"accuracy_max":1.0,"penetration_count":1,"bullet_type":"45acp","max_speed":250.0,"automatic":true},
	"p90": {"magazine_size":50,"max_reserve":100,"starting_reserve":100,"damage":21.0,"range":8192.0,"range_modifier":0.885,"fire_interval":0.066,"reload_time":3.4,"empty_interval":0.2,"accuracy_start":0.2,"accuracy_min":0.0,"accuracy_recovery_interval":0.3,"accuracy_recovery_rate":0.3,"accuracy_divisor":175.0,"accuracy_base":0.45,"accuracy_max":1.0,"penetration_count":1,"bullet_type":"57mm","max_speed":245.0,"automatic":true},
	"m249": {"magazine_size":100,"max_reserve":200,"starting_reserve":200,"damage":32.0,"range":8192.0,"range_modifier":0.97,"fire_interval":0.1,"reload_time":4.7,"empty_interval":0.2,"accuracy_start":0.2,"accuracy_min":0.0,"accuracy_recovery_interval":0.3,"accuracy_recovery_rate":0.3,"accuracy_divisor":175.0,"accuracy_base":0.4,"accuracy_max":0.9,"penetration_count":2,"bullet_type":"556mm","max_speed":220.0,"automatic":true},
	"knife": {
		"magazine_size": 0, "max_reserve": 0, "starting_reserve": 0,
		"damage": 20.0, "stab_damage": 65.0, "range": 48.0, "stab_range": 32.0,
		"fire_interval": 0.4, "stab_interval": 1.1, "reload_time": 0.0,
		"empty_interval": 0.4, "accuracy_start": 1.0, "accuracy_min": 1.0,
		"recoil_degrees": 0.0, "max_speed": 250.0, "automatic": false, "melee": true,
	},
}
const WORLD_AND_HITBOX_MASK := 1 | 4
const WORLD_WEAPON_SCENE := preload("res://scenes/world_weapon.tscn")
const PRIMARY_WEAPONS: Array[String] = ["m3", "xm1014", "mac10", "tmp", "mp5", "ump45", "p90", "ak47", "m4a1", "galil", "famas", "aug", "sg552", "awp", "scout", "g3sg1", "sg550", "m249"]
const PISTOL_WEAPONS: Array[String] = ["usp", "glock18", "p228", "deagle", "fiveseven", "elite"]

var current_weapon := "usp"
var last_weapon := ""
var owned_weapons: Array[String] = ["usp", "glock18", "ak47", "m4a1", "galil", "famas", "aug", "sg552", "awp", "scout", "g3sg1", "sg550"]
var surface_query: CS16SurfaceQuery
var magazine := {"usp": 12, "glock18": 20, "p228": 13, "deagle": 7, "fiveseven": 20, "elite": 30, "m3": 8, "xm1014": 7, "mac10": 30, "tmp": 30, "mp5": 30, "ump45": 25, "p90": 50, "m249": 100, "ak47": 30, "m4a1": 30, "galil": 35, "famas": 25, "aug": 30, "sg552": 30, "awp": 10, "scout": 10, "g3sg1": 20, "sg550": 30, "knife": 0}
var reserve := {"usp": 24, "glock18": 40, "p228": 52, "deagle": 35, "fiveseven": 100, "elite": 120, "m3": 32, "xm1014": 32, "mac10": 100, "tmp": 120, "mp5": 120, "ump45": 100, "p90": 100, "m249": 200, "ak47": 90, "m4a1": 90, "galil": 90, "famas": 90, "aug": 90, "sg552": 90, "awp": 30, "scout": 90, "g3sg1": 90, "sg550": 90, "knife": 0}
var burst_mode := false
var silenced := false
var accuracy := 0.92
var _last_shot_spread := 0.0
var _burst_spread := 0.0
var _m_b_delay_fire := false
var _primary_attack_held := false
var _shots_decrease_at := 0.0
var last_fire_time := -1.0
var _last_fire_times := {
	"usp": -1.0, "glock18": -1.0, "p228": -1.0, "deagle": -1.0, "fiveseven": -1.0, "elite": -1.0, "m3": -1.0, "xm1014": -1.0, "mac10": -1.0, "tmp": -1.0, "mp5": -1.0, "ump45": -1.0, "p90": -1.0, "m249": -1.0, "ak47": -1.0, "m4a1": -1.0,
	"galil": -1.0, "famas": -1.0, "aug": -1.0, "sg552": -1.0,
	"awp": -1.0, "scout": -1.0, "g3sg1": -1.0, "sg550": -1.0
}
var next_fire_time := 0.0
var action_lock_until := 0.0
var reload_finishes_at := -1.0
var burst_shots_remaining := 0
var burst_next_shot_at := 0.0
var _recoil_pitch := 0.0
var _recoil_yaw_degrees := 0.0
var _rifle_shots_fired := {"ak47": 0, "m4a1": 0, "galil": 0, "famas": 0, "aug": 0, "sg552": 0, "awp": 0, "scout": 0, "g3sg1": 0, "sg550": 0, "mac10": 0, "tmp": 0, "mp5": 0, "ump45": 0, "p90": 0, "m249": 0}
var _rifle_recoil_direction := {"ak47": 1, "m4a1": 1, "galil": 1, "famas": 1, "aug": 1, "sg552": 1, "awp": 1, "scout": 1, "g3sg1": 1, "sg550": 1, "mac10": 1, "tmp": 1, "mp5": 1, "ump45": 1, "p90": 1, "m249": 1}
var _scope_enabled := false
var _scope_level := 0
var _scope_resume_at := -1.0
var _scope_resume_fov := 0.0
var _default_camera_fov := 90.0
var _weapon_audio: AudioStreamPlayer
var _effects: CS16WeaponEffects
var _scope_overlay: CS16ScopeOverlay
var _reload_event_schedules: Dictionary = {}
var _reload_event_schedule: Array = []
var _reload_event_index := 0
var _reload_event_started_at := -1.0

var _player: CharacterBody3D
var _camera: Camera3D
var _viewmodel: CS16ViewModel
var _rng := RandomNumberGenerator.new()
var _shotgun_reload_stage := ""
var _bullet_solver := CS16BulletPenetration.new()


func _ready() -> void:
	_player = get_parent() as CharacterBody3D
	if _player == null:
		push_error("CS16WeaponController must be a child of the player CharacterBody3D.")
		return
	_camera = _player.get_node_or_null("Camera3D") as Camera3D
	if _camera == null:
		push_error("CS16WeaponController requires the player's Camera3D.")
		return
	_viewmodel = _camera.get_node_or_null("ViewModel") as CS16ViewModel
	if _viewmodel == null:
		push_error("CS16WeaponController requires the existing CS16ViewModel.")
		return
	_rng.randomize()
	_load_reload_event_manifest()
	_weapon_audio = AudioStreamPlayer.new()
	_weapon_audio.name = "WeaponAudio"
	_weapon_audio.volume_db = -2.0
	_weapon_audio.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	add_child(_weapon_audio)
	_effects = CS16WeaponEffects.new()
	_effects.name = "WeaponEffects"
	add_child(_effects)
	var overlay_layer := CanvasLayer.new()
	overlay_layer.name = "ScopeOverlayLayer"
	overlay_layer.layer = 20
	add_child(overlay_layer)
	_scope_overlay = CS16ScopeOverlay.new()
	_scope_overlay.name = "ScopeOverlay"
	_scope_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay_layer.add_child(_scope_overlay)
	accuracy = float(WEAPONS[current_weapon].accuracy_start)
	_default_camera_fov = _camera.fov
	_emit_ammo()


func _process(delta: float) -> void:
	if _camera != null and _player != null:
		_camera.rotation.x = clampf(float(_player.get("pitch")) + _recoil_pitch, deg_to_rad(-89.0), deg_to_rad(89.0))
		_camera.rotation.y = -deg_to_rad(_recoil_yaw_degrees)
	_decay_recoil(delta)
	var now := _now()
	if _scope_resume_at >= 0.0 and now >= _scope_resume_at:
		_resume_scope_after_shot()
	if _m_b_delay_fire and not _primary_attack_held:
		release_primary_attack()
	_decrease_rifle_shots(now)
	_process_reload_audio_events(now)
	if reload_finishes_at >= 0.0 and now >= reload_finishes_at:
		_finish_reload()
	if burst_shots_remaining > 0 and now >= burst_next_shot_at and now >= action_lock_until:
		_fire_one(now, true)
		burst_shots_remaining -= 1
		burst_next_shot_at = now + float(WEAPONS[current_weapon].get("burst_shot_interval", 0.1))

	if bool(WEAPONS[current_weapon].get("automatic", false)) and _primary_attack_held:
		if now >= next_fire_time:
			try_fire()


func try_fire() -> bool:
	var now := _now()
	if current_weapon in ["m3", "xm1014"] and reload_finishes_at >= 0.0:
		if int(magazine[current_weapon]) <= 0:
			return false
		reload_finishes_at = -1.0
		action_lock_until = 0.0
		_shotgun_reload_stage = ""
	if not _ready_for_action(now):
		return false
	if now < next_fire_time:
		return false
	_cancel_reload_audio_events()
	if current_weapon == "knife":
		return _try_knife_attack(false)
	if int(magazine[current_weapon]) <= 0:
		# GoldSrc empty clicks play the dry-fire sound without replaying a shot animation.
		_play_sound("dryfire_pistol.wav" if current_weapon in PISTOL_WEAPONS else "dryfire_rifle.wav")
		next_fire_time = now + float(WEAPONS[current_weapon].empty_interval)
		return true

	_fire_one(now, false)
	if (current_weapon == "glock18" or bool(WEAPONS[current_weapon].get("burst_capable", false))) and burst_mode:
		_burst_spread = _last_shot_spread
		burst_shots_remaining = mini(2, int(magazine[current_weapon]))
		burst_next_shot_at = now + float(WEAPONS[current_weapon].get("burst_shot_interval", 0.1))
		next_fire_time = now + float(WEAPONS[current_weapon].get("burst_cycle_time", 0.5))
	else:
		var fire_interval := float(WEAPONS[current_weapon].fire_interval)
		if _scope_enabled:
			fire_interval = float(WEAPONS[current_weapon].get("scoped_fire_interval", fire_interval))
		next_fire_time = now + fire_interval
	return true


func _try_knife_attack(stab: bool) -> bool:
	var now := _now()
	if not _ready_for_action(now) or now < next_fire_time:
		return false
	var direction := -_camera.global_basis.z
	var reach_units := float(WEAPONS.knife.stab_range if stab else WEAPONS.knife.range)
	var origin := _camera.global_position
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * reach_units * UNIT_SCALE)
	query.collision_mask = WORLD_AND_HITBOX_MASK
	var exclude_rids: Array[RID] = [_player.get_rid()]
	var shooter_visual := _player.get_node_or_null("CharacterVisual") as CS16PlayerVisual
	if shooter_visual != null:
		for own_hitbox in shooter_visual.hitbox_areas:
			if is_instance_valid(own_hitbox):
				exclude_rids.append(own_hitbox.get_rid())
	query.exclude = exclude_rids
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(query)
	var collider: Object = hit.get("collider")
	var damageable := _find_damageable(collider)
	var did_hit := damageable != null
	if not _viewmodel.play_knife_attack(stab, did_hit):
		return false
	var hit_position: Vector3 = hit.get("position", origin + direction * reach_units * UNIT_SCALE)
	var hit_normal: Vector3 = hit.get("normal", -direction)
	var health_damage := 0.0
	if did_hit:
		var base_damage := float(WEAPONS.knife.stab_damage if stab else WEAPONS.knife.damage)
		var hitgroup := _get_hitgroup(collider)
		health_damage = float(damageable.apply_damage(base_damage, hit_position, direction, _player, hitgroup))
		target_damaged.emit(damageable, health_damage)
		hit_registered.emit(damageable, hitgroup, health_damage, hit_position)
		if _effects != null:
			_effects.play_knife_hit(_player.get_parent(), hit_position, hit_normal)
		if stab:
			_play_sound("knife_stab.wav")
		else:
			_play_sound("knife_hit%d.wav" % _rng.randi_range(1, 4))
	elif not hit.is_empty():
		_play_sound("knife_hitwall1.wav")
	else:
		_play_sound("knife_slash%d.wav" % _rng.randi_range(1, 2))
	# GoldSrc CKnife timing differs by attack result: a swing can repeat after
	# 0.35 s on a miss or 0.40 s on a hit; a stab uses 1.0/1.1 s respectively.
	var attack_delay := (1.1 if did_hit else 1.0) if stab else (0.4 if did_hit else 0.35)
	action_lock_until = now + attack_delay
	next_fire_time = now + attack_delay
	shot_fired.emit("knife", did_hit, health_damage)
	return true


func try_reload() -> bool:
	var now := _now()
	if not _ready_for_action(now) or now < next_fire_time:
		return false
	if current_weapon == "knife":
		return false
	var data: Dictionary = WEAPONS[current_weapon]
	var missing := int(data.magazine_size) - int(magazine[current_weapon])
	if missing <= 0 or int(reserve[current_weapon]) <= 0:
		return false
	_cancel_reload_audio_events()
	if current_weapon in ["m3", "xm1014"]:
		if not _viewmodel.play_reload("start_reload"):
			return false
		_cancel_scope_for_reload()
		burst_shots_remaining = 0
		_shotgun_reload_stage = "start"
		_play_sound("generic_shot_reload.wav")
		reload_finishes_at = now + 0.45
		action_lock_until = reload_finishes_at
		return true
	var reload_animation_name := _viewmodel.get_reload_animation_name()
	if current_weapon == "glock18":
		reload_animation_name = "reload" if _rng.randi_range(0, 1) == 0 else "reload2"
	if not _viewmodel.play_reload(reload_animation_name):
		return false
	_schedule_reload_audio_events(current_weapon, reload_animation_name, now)
	_cancel_scope_for_reload()
	burst_shots_remaining = 0
	if current_weapon in AUTO_ACCURACY_WEAPONS:
		_rifle_shots_fired[current_weapon] = 0
		_m_b_delay_fire = false
		_shots_decrease_at = 0.0
		accuracy = 0.0 if current_weapon in ["famas", "aug"] else 0.2
	elif current_weapon in PISTOL_WEAPONS:
		accuracy = float(data.accuracy_start)
	elif current_weapon == "g3sg1":
		accuracy = 0.2
	reload_finishes_at = now + float(data.reload_time)
	action_lock_until = reload_finishes_at
	return true


func switch_weapon(value: String) -> bool:
	if not WEAPONS.has(value) or (not owned_weapons.has(value) and value != "knife") or value == current_weapon:
		return false
	_primary_attack_held = false
	var now := _now()
	if reload_finishes_at >= 0.0:
		if current_weapon in ["m3", "xm1014"]:
			reload_finishes_at = -1.0
			action_lock_until = 0.0
			_shotgun_reload_stage = ""
		else:
			return false
	# Weapon selection remains responsive during the short draw/deploy lock.
	# The lock still prevents firing through _ready_for_action().
	_cancel_reload_audio_events()
	_primary_attack_held = false
	_m_b_delay_fire = false
	burst_shots_remaining = 0
	var old_weapon := current_weapon
	if old_weapon in AUTO_ACCURACY_WEAPONS:
		_rifle_shots_fired[old_weapon] = 0
	_m_b_delay_fire = false
	_shots_decrease_at = 0.0
	_scope_enabled = false
	_scope_level = 0
	_scope_resume_at = -1.0
	_scope_resume_fov = 0.0
	_camera.fov = _default_camera_fov
	_update_scope_overlay()
	if old_weapon == "glock18":
		_viewmodel.play_holster()
	current_weapon = value
	burst_mode = false
	accuracy = float(WEAPONS[current_weapon].accuracy_start)
	last_fire_time = float(_last_fire_times.get(current_weapon, -1.0))
	_m_b_delay_fire = false
	_shots_decrease_at = 0.0
	if _rifle_shots_fired.has(current_weapon):
		_rifle_shots_fired[current_weapon] = 0
	if not _viewmodel.set_weapon(current_weapon):
		current_weapon = old_weapon
		last_fire_time = float(_last_fire_times.get(old_weapon, -1.0))
		_viewmodel.set_weapon(old_weapon)
		return false
	last_weapon = old_weapon
	silenced = _viewmodel.silenced
	_player.game_speed_scale = float(WEAPONS[current_weapon].get("max_speed", 240.0)) / 320.0
	_viewmodel.play_draw()
	_play_deploy_sound()
	action_lock_until = now + 0.45
	next_fire_time = action_lock_until
	weapon_changed.emit(current_weapon)
	_emit_ammo()
	return true


func switch_to_slot(slot: int) -> bool:
	var candidates: Array[String] = []
	if slot == 1:
		for owned in owned_weapons:
			if owned in PRIMARY_WEAPONS:
				candidates.append(owned)
	elif slot == 2:
		for owned in owned_weapons:
			if owned in PISTOL_WEAPONS:
				candidates.append(owned)
	elif slot == 3:
		return switch_weapon("knife")
	else:
		return false
	if candidates.is_empty():
		return false
	for candidate_index in range(candidates.size() - 1, -1, -1):
		var candidate: String = candidates[candidate_index]
		if candidate != current_weapon:
			return switch_weapon(candidate)
	return true


func cycle_owned_weapon(direction: int) -> bool:
	if direction == 0:
		return false
	var cycle_candidates := owned_weapons.duplicate()
	if not cycle_candidates.has("knife"):
		cycle_candidates.append("knife")
	if cycle_candidates.size() < 2:
		return false
	var current_index := cycle_candidates.find(current_weapon)
	if current_index < 0:
		return false
	var next_index := posmod(current_index + signi(direction), cycle_candidates.size())
	return switch_weapon(cycle_candidates[next_index])


func switch_to_last_weapon() -> bool:
	if last_weapon.is_empty() or last_weapon == current_weapon:
		return false
	if last_weapon != "knife" and not owned_weapons.has(last_weapon):
		return false
	return switch_weapon(last_weapon)


func set_starting_weapon(weapon_name: String) -> bool:
	if not WEAPONS.has(weapon_name) or _viewmodel == null:
		return false
	var stats: Dictionary = WEAPONS[weapon_name]
	var previous_weapon := current_weapon
	last_weapon = ""
	_primary_attack_held = false
	_cancel_reload_audio_events()
	# A new round must restore the source model as well as gameplay flags. Reloading
	# the same viewmodel also clears an attached USP/M4A1 silencer left by the last round.
	if not _viewmodel.set_weapon(weapon_name, true):
		return false
	current_weapon = weapon_name
	owned_weapons = [weapon_name]
	for weapon in WEAPONS:
		magazine[weapon] = 0
		reserve[weapon] = 0
	magazine[weapon_name] = int(stats.magazine_size)
	reserve[weapon_name] = int(stats.starting_reserve)
	burst_mode = false
	silenced = _viewmodel.silenced
	accuracy = float(stats.accuracy_start)
	for weapon_name_to_reset in _last_fire_times:
		_last_fire_times[weapon_name_to_reset] = -1.0
	last_fire_time = -1.0
	_m_b_delay_fire = false
	_shots_decrease_at = 0.0
	next_fire_time = 0.0
	action_lock_until = 0.0
	reload_finishes_at = -1.0
	burst_shots_remaining = 0
	burst_next_shot_at = 0.0
	_burst_spread = 0.0
	_recoil_pitch = 0.0
	_recoil_yaw_degrees = 0.0
	for rifle in _rifle_shots_fired:
		_rifle_shots_fired[rifle] = 0
		_rifle_recoil_direction[rifle] = 1
	_scope_enabled = false
	_scope_level = 0
	_scope_resume_at = -1.0
	_scope_resume_fov = 0.0
	if _camera != null:
		_camera.fov = _default_camera_fov
	if _player != null:
		_player.game_speed_scale = float(stats.get("max_speed", 240.0)) / 320.0
	_update_scope_overlay()
	if previous_weapon != current_weapon:
		weapon_changed.emit(current_weapon)
	_emit_ammo()
	return true


func purchase_weapon(weapon_name: String) -> bool:
	if not WEAPONS.has(weapon_name):
		return false
	var is_primary := weapon_name in PRIMARY_WEAPONS
	var slot_weapons: Array[String] = PRIMARY_WEAPONS if is_primary else PISTOL_WEAPONS
	var replaced: Array[String] = []
	for owned in owned_weapons:
		if owned in slot_weapons:
			replaced.append(owned)
	for old_weapon in replaced:
		owned_weapons.erase(old_weapon)
	if not owned_weapons.has(weapon_name):
		owned_weapons.append(weapon_name)
	var stats: Dictionary = WEAPONS[weapon_name]
	magazine[weapon_name] = int(stats.magazine_size)
	reserve[weapon_name] = int(stats.starting_reserve)
	if current_weapon == weapon_name:
		_emit_ammo()
		return true
	var previous_action_lock := action_lock_until
	var previous_next_fire := next_fire_time
	action_lock_until = 0.0
	next_fire_time = 0.0
	if not switch_weapon(weapon_name):
		action_lock_until = previous_action_lock
		next_fire_time = previous_next_fire
		for old_weapon in replaced:
			if not owned_weapons.has(old_weapon):
				owned_weapons.append(old_weapon)
		return false
	return true


func _get_ammo_weapon_for_slot(slot: String) -> String:
	var slot_weapons: Array[String] = PRIMARY_WEAPONS if slot == "primary" else PISTOL_WEAPONS if slot == "secondary" else []
	if slot_weapons.is_empty():
		return ""
	if current_weapon in slot_weapons:
		return current_weapon
	for weapon_name in owned_weapons:
		if weapon_name in slot_weapons:
			return weapon_name
	return ""


func can_buy_ammo_for_slot(slot: String) -> bool:
	var weapon_name := _get_ammo_weapon_for_slot(slot)
	if weapon_name.is_empty():
		return false
	var stats: Dictionary = WEAPONS[weapon_name]
	return int(reserve[weapon_name]) < int(stats.max_reserve)


func buy_ammo_for_slot(slot: String) -> int:
	var weapon_name := _get_ammo_weapon_for_slot(slot)
	if weapon_name.is_empty():
		return 0
	var stats: Dictionary = WEAPONS[weapon_name]
	var previous := int(reserve[weapon_name])
	reserve[weapon_name] = int(stats.max_reserve)
	var added := int(reserve[weapon_name]) - previous
	if added > 0 and current_weapon == weapon_name:
		_emit_ammo()
	return added


func buy_ammo() -> int:
	var slot := "secondary" if current_weapon in PISTOL_WEAPONS else "primary"
	return buy_ammo_for_slot(slot)


func try_secondary() -> bool:
	var now := _now()
	if not _ready_for_action(now) or now < next_fire_time:
		return false
	burst_shots_remaining = 0
	if current_weapon == "knife":
		return _try_knife_attack(true)
	if current_weapon == "usp":
		var desired := not silenced
		if not _viewmodel.set_silenced(desired):
			return false
		action_lock_until = now + float(WEAPONS.usp.silencer_time)
		next_fire_time = action_lock_until
		silenced = desired
		_play_sound("usp_silencer_on.wav" if desired else "usp_silencer_off.wav")
		return true
	if current_weapon == "glock18" or bool(WEAPONS[current_weapon].get("burst_capable", false)):
		burst_mode = not burst_mode
		action_lock_until = now + 0.3
		next_fire_time = action_lock_until
		return true
	if bool(WEAPONS[current_weapon].get("scoped", false)):
		_scope_resume_at = -1.0
		_scope_resume_fov = 0.0
		var scope_fovs: Array[float] = [40.0, 15.0]
		if current_weapon == "awp":
			scope_fovs = [40.0, 10.0]
		elif current_weapon in ["aug", "sg552"]:
			scope_fovs = [55.0]
		_scope_level = (_scope_level + 1) % (scope_fovs.size() + 1)
		_scope_enabled = _scope_level > 0
		_camera.fov = _default_camera_fov if not _scope_enabled else scope_fovs[_scope_level - 1]
		_update_scope_overlay()
		var scoped_speed := float(WEAPONS[current_weapon].get("max_speed_scoped", WEAPONS[current_weapon].max_speed))
		_player.game_speed_scale = scoped_speed / 320.0 if _scope_enabled else float(WEAPONS[current_weapon].max_speed) / 320.0
		action_lock_until = now + 0.3
		next_fire_time = action_lock_until
		return true
	if current_weapon == "m4a1":
		var desired := not silenced
		if not _viewmodel.set_silenced(desired):
			return false
		silenced = desired
		_play_sound("m4a1_silencer_on.wav" if desired else "m4a1_silencer_off.wav")
		action_lock_until = now + 2.0
		next_fire_time = action_lock_until
		return true
	return false


func _begin_scope_resume(now: float) -> void:
	if current_weapon not in ["awp", "scout"] or not _scope_enabled:
		return
	_scope_resume_fov = _camera.fov
	_scope_resume_at = now + float(WEAPONS[current_weapon].fire_interval)
	_scope_enabled = false
	_camera.fov = _default_camera_fov
	_player.game_speed_scale = float(WEAPONS[current_weapon].max_speed) / 320.0
	_update_scope_overlay()


func _resume_scope_after_shot() -> void:
	_scope_resume_at = -1.0
	if current_weapon not in ["awp", "scout"] or _scope_level <= 0 or _scope_resume_fov <= 0.0:
		_scope_resume_fov = 0.0
		return
	_scope_enabled = true
	_camera.fov = _scope_resume_fov
	_scope_resume_fov = 0.0
	_player.game_speed_scale = float(WEAPONS[current_weapon].max_speed_scoped) / 320.0
	_update_scope_overlay()


func _update_scope_overlay() -> void:
	if _scope_overlay != null:
		_scope_overlay.set_scope(_scope_enabled, current_weapon, _scope_level)


func set_surface_query(value: CS16SurfaceQuery) -> void:
	surface_query = value
	_bullet_solver.surface_query = value


func drop_current_weapon() -> bool:
	var now := _now()
	if not _ready_for_action(now) or owned_weapons.size() <= 1:
		return false
	var dropped_name := current_weapon
	var fallback := ""
	if dropped_name != "usp" and owned_weapons.has("usp"):
		fallback = "usp"
	else:
		for candidate in owned_weapons:
			if candidate != dropped_name:
				fallback = candidate
				break
	if fallback.is_empty():
		return false

	var dropped := WORLD_WEAPON_SCENE.instantiate()
	if dropped == null:
		return false
	dropped.call("configure", dropped_name, get_magazine(), get_reserve())
	if not switch_weapon(fallback):
		dropped.free()
		return false
	owned_weapons.erase(dropped_name)
	var world := _player.get_parent()
	if world == null:
		dropped.free()
		return false
	world.add_child(dropped)
	var forward := -_player.global_basis.z
	dropped.global_position = _player.global_position + forward * 0.8 + Vector3.UP * 0.3
	dropped.global_rotation.y = _player.global_rotation.y
	dropped.apply_central_impulse(forward * 0.12 + Vector3.UP * 0.04)
	return true


func drop_primary_on_death() -> bool:
	var dropped_name := ""
	if current_weapon in PRIMARY_WEAPONS:
		dropped_name = current_weapon
	else:
		for owned in owned_weapons:
			if owned in PRIMARY_WEAPONS:
				dropped_name = owned
				break
	if dropped_name.is_empty() or _player == null:
		return false
	var world := _player.get_parent()
	if world == null:
		return false
	var dropped := WORLD_WEAPON_SCENE.instantiate() as CS16WorldWeapon
	if dropped == null:
		return false
	dropped.configure(dropped_name, int(magazine[dropped_name]), int(reserve[dropped_name]))
	world.add_child(dropped)
	var forward := -_player.global_basis.z
	dropped.global_position = _player.global_position + forward * 0.8 + Vector3.UP * 0.3
	dropped.global_rotation.y = _player.global_rotation.y
	dropped.apply_central_impulse(forward * 0.12 + Vector3.UP * 0.04)
	owned_weapons.erase(dropped_name)
	if current_weapon == dropped_name:
		var fallback := ""
		for owned in owned_weapons:
			if owned in PISTOL_WEAPONS:
				fallback = owned
				break
		if not fallback.is_empty() and _viewmodel != null and _viewmodel.set_weapon(fallback, true):
			current_weapon = fallback
			silenced = _viewmodel.silenced
			accuracy = float(WEAPONS[current_weapon].accuracy_start)
			_scope_enabled = false
			_scope_level = 0
			_scope_resume_at = -1.0
			_scope_resume_fov = 0.0
			if _camera != null:
				_camera.fov = _default_camera_fov
			_update_scope_overlay()
			weapon_changed.emit(current_weapon)
			_emit_ammo()
	return true


func pickup_weapon(value: String, magazine_ammo: int, reserve_ammo: int, auto_switch: bool = true) -> bool:
	if not WEAPONS.has(value) or owned_weapons.has(value):
		return false
	# CS 1.6 permits one primary and one pistol. A pickup never silently
	# replaces an occupied weapon slot.
	var slot_weapons: Array[String] = PRIMARY_WEAPONS if value in PRIMARY_WEAPONS else PISTOL_WEAPONS
	for owned in owned_weapons:
		if owned in slot_weapons:
			return false
	owned_weapons.append(value)
	var stats: Dictionary = WEAPONS[value]
	magazine[value] = clampi(magazine_ammo, 0, int(stats.magazine_size))
	reserve[value] = clampi(reserve_ammo, 0, int(stats.max_reserve))
	var should_switch := auto_switch and (
		(value in PRIMARY_WEAPONS and current_weapon not in PRIMARY_WEAPONS)
		or (value in PISTOL_WEAPONS and current_weapon == "knife"))
	# Picking up a more useful slot must not be lost just because the previous
	# draw animation is still inside its short action lock.
	if should_switch and reload_finishes_at < 0.0:
		var previous_action_lock := action_lock_until
		var previous_next_fire := next_fire_time
		action_lock_until = 0.0
		next_fire_time = 0.0
		if not switch_weapon(value):
			action_lock_until = previous_action_lock
			next_fire_time = previous_next_fire
			owned_weapons.erase(value)
			return false
	return true


func try_pickup_nearby() -> bool:
	if _player == null:
		return false
	for candidate in get_tree().get_nodes_in_group("cs16_world_weapons"):
		if is_instance_valid(candidate) and candidate.has_method("try_pickup"):
			if bool(candidate.call("try_pickup", _player)):
				return true
	return false


func get_magazine() -> int:
	return int(magazine[current_weapon])


func get_reserve() -> int:
	return int(reserve[current_weapon])


func get_recoil_pitch() -> float:
	return _recoil_pitch


func is_scope_enabled() -> bool:
	return _scope_enabled


func get_weapon_stats(value: String) -> Dictionary:
	return WEAPONS.get(value, {}).duplicate(true)


func _fire_one(now: float, is_burst_round: bool) -> void:
	var data: Dictionary = WEAPONS[current_weapon]
	if int(magazine[current_weapon]) <= 0:
		return
	var is_rifle := _rifle_shots_fired.has(current_weapon)
	var weapon_last_fire_time := float(_last_fire_times.get(current_weapon, -1.0))
	var accuracy_after_spread := -1.0
	if not is_burst_round:
		if not is_rifle and weapon_last_fire_time >= 0.0:
			var recovered_accuracy := accuracy - (float(data.accuracy_recovery_interval) - (now - weapon_last_fire_time)) * float(data.accuracy_recovery_rate)
			if current_weapon in PISTOL_WEAPONS:
				# GoldSrc calculates pistol spread before each pistol updates accuracy.
				accuracy_after_spread = clampf(recovered_accuracy, float(data.accuracy_min), float(data.accuracy_start))
			else:
				accuracy = recovered_accuracy
		elif current_weapon == "g3sg1":
			# PrimaryAttack supplies spread from the old accuracy; G3SG1Fire updates m_flAccuracy afterward.
			accuracy_after_spread = clampf(minf((now - weapon_last_fire_time) * 0.3 + 0.55, 0.98) if weapon_last_fire_time >= 0.0 else 0.98, float(data.accuracy_min), float(data.accuracy_max))
		elif current_weapon == "sg550" and weapon_last_fire_time >= 0.0:
			# SG550 receives a spread already scaled by the previous accuracy; it updates accuracy afterward.
			accuracy_after_spread = clampf(minf((now - weapon_last_fire_time) * 0.35 + 0.65, 0.98), float(data.accuracy_min), float(data.accuracy_max))
		if accuracy_after_spread < 0.0:
			if is_rifle:
				accuracy = clampf(accuracy, float(data.accuracy_min), float(data.accuracy_max))
			else:
				accuracy = clampf(accuracy, float(data.accuracy_min), float(data.accuracy_start))
		_last_fire_times[current_weapon] = now
		last_fire_time = now

	var spread := _calculate_spread()
	if is_burst_round:
		if current_weapon == "glock18":
			# GoldSrc FireRemaining uses a fixed 0.05 spread for Glock burst follow-up shots.
			spread = 0.05
		elif current_weapon == "famas":
			# GoldSrc stores the first FAMAS burst spread and reuses it for both remaining rounds.
			spread = _burst_spread
	_last_shot_spread = spread
	if accuracy_after_spread >= 0.0:
		accuracy = accuracy_after_spread
	var direction := _spread_direction(spread)
	var exclude_rids: Array[RID] = [_player.get_rid()]
	var shooter_visual := _player.get_node_or_null("CharacterVisual") as CS16PlayerVisual
	if shooter_visual != null:
		for own_hitbox in shooter_visual.hitbox_areas:
			if is_instance_valid(own_hitbox):
				exclude_rids.append(own_hitbox.get_rid())

	var base_damage := float(data.damage)
	if current_weapon == "famas" and burst_mode:
		base_damage = float(data.burst_damage)
	var range_modifier := float(data.range_modifier)
	if current_weapon in ["usp", "m4a1"] and silenced:
		base_damage = float(data.silenced_damage)
		if current_weapon == "m4a1":
			range_modifier = float(data.silenced_range_modifier)
	_bullet_solver.surface_query = surface_query
	var trace_result := {"hit": false, "damage": 0.0, "hits": [], "impacts": []}
	var pellet_count := int(data.get("pellet_count", 1))
	for pellet_index in range(pellet_count):
		var pellet_direction := direction
		if pellet_count > 1:
			pellet_direction = _spread_direction(float(data.get("pellet_spread", spread)))
		var pellet_result := _bullet_solver.fire(
			_player.get_world_3d().direct_space_state,
			_camera.global_position,
			pellet_direction,
			float(data.range),
			int(data.get("penetration_count", 1)),
			String(data.get("bullet_type", "9mm")),
			base_damage,
			range_modifier,
			_player,
			exclude_rids
		)
		trace_result["hit"] = bool(trace_result["hit"]) or bool(pellet_result.get("hit", false))
		trace_result["damage"] = float(trace_result["damage"]) + float(pellet_result.get("damage", 0.0))
		for pellet_hit in pellet_result.get("hits", []):
			trace_result["hits"].append(pellet_hit)
		for pellet_impact in pellet_result.get("impacts", []):
			trace_result["impacts"].append(pellet_impact)
	if _effects != null:
		_effects.play_shot(_camera, _player, current_weapon, trace_result.impacts, _viewmodel)
	var dealt := float(trace_result.damage)
	for registered_hit in trace_result.hits:
		var target: Node = registered_hit["target"]
		var hitgroup := int(registered_hit["hitgroup"])
		var health_damage := float(registered_hit["health_damage"])
		var hit_position: Vector3 = registered_hit["position"]
		target_damaged.emit(target, health_damage)
		hit_registered.emit(target, hitgroup, health_damage, hit_position)

	magazine[current_weapon] = maxi(0, int(magazine[current_weapon]) - 1)
	if current_weapon in AUTO_ACCURACY_WEAPONS and not (current_weapon == "famas" and is_burst_round):
		_m_b_delay_fire = true
		var shots := int(_rifle_shots_fired[current_weapon]) + 1
		_rifle_shots_fired[current_weapon] = shots
		accuracy = minf(
			pow(float(shots), float(data.get("accuracy_power", 3))) / float(data.accuracy_divisor) + float(data.accuracy_base),
			float(data.accuracy_max)
		)
	# Glock burst follow-up rounds are scheduled by the controller; replaying
	# another authored recoil clip for each sub-shot creates overlapping bursts.
	if not is_burst_round:
		_viewmodel.play_fire(false)
	_begin_scope_resume(now)
	_apply_recoil(float(data.recoil_degrees), is_burst_round)
	_play_fire_sound()
	_emit_ammo()
	shot_fired.emit(current_weapon, bool(trace_result.hit), dealt)

func _calculate_spread() -> float:
	var horizontal_speed := Vector2(_player.velocity.x, _player.velocity.z).length() / UNIT_SCALE
	var movement_state: Variant = _player.get("state")
	var on_floor := bool(movement_state.on_floor) if movement_state != null else false
	var crouched := bool(movement_state.is_crouched) if movement_state != null else false
	var airborne := not on_floor
	var moving := horizontal_speed > 140.0

	if current_weapon in ["m3", "xm1014"]:
		return float(WEAPONS[current_weapon].pellet_spread)
	if current_weapon in ["p228", "deagle", "fiveseven", "elite"]:
		var pistol_air := 1.5 if current_weapon != "elite" else 1.3
		var pistol_move := 0.255 if current_weapon != "elite" else 0.175
		var pistol_crouch := 0.075 if current_weapon != "elite" else 0.08
		var pistol_stand := 0.15 if current_weapon != "elite" else 0.1
		if airborne:
			return pistol_air * (1.0 - accuracy)
		if horizontal_speed > 0.0:
			return pistol_move * (1.0 - accuracy)
		if crouched:
			return pistol_crouch * (1.0 - accuracy)
		return pistol_stand * (1.0 - accuracy)
	if current_weapon in ["mac10", "tmp", "mp5", "ump45", "p90", "m249"]:
		if airborne:
			return 0.04 + 0.3 * accuracy
		if moving:
			return 0.03 + 0.07 * accuracy
		if crouched:
			return 0.01 * accuracy
		return 0.02 * accuracy
	if current_weapon == "awp":
		var awp_spread := 0.0
		if airborne:
			awp_spread = 0.85
		elif horizontal_speed > 140.0:
			awp_spread = 0.25
		elif horizontal_speed > 10.0:
			awp_spread = 0.1
		elif crouched:
			awp_spread = 0.0
		else:
			awp_spread = 0.001
		return awp_spread + (0.0 if _scope_enabled else 0.08)
	if current_weapon == "scout":
		var scout_spread := 0.007
		if airborne:
			scout_spread = 0.2
		elif horizontal_speed > 170.0:
			scout_spread = 0.075
		elif crouched:
			scout_spread = 0.0
		return scout_spread + (0.0 if _scope_enabled else 0.025)
	if current_weapon == "g3sg1":
		var g3_spread := 0.055
		if airborne:
			g3_spread = 0.45
		elif horizontal_speed > 0.0:
			g3_spread = 0.15
		elif crouched:
			g3_spread = 0.035
		return (1.0 - accuracy) * g3_spread + (0.0 if _scope_enabled else 0.025)
	if current_weapon == "sg550":
		var unscoped_bonus := 0.0 if _scope_enabled else 0.025
		if airborne:
			return (1.0 - accuracy) * 0.45 + unscoped_bonus
		if horizontal_speed > 0.0:
			return 0.15 + unscoped_bonus
		if crouched:
			return (1.0 - accuracy) * 0.04 + unscoped_bonus
		return (1.0 - accuracy) * 0.05 + unscoped_bonus
	if current_weapon in ["galil", "famas", "aug", "sg552"]:
		var weapon_spread := 0.0375
		var air_spread := 0.3
		var move_spread := 0.07
		var burst_spread_bonus := 0.0 if current_weapon == "famas" and burst_mode else (0.01 if current_weapon == "famas" else 0.0)
		if current_weapon == "famas":
			weapon_spread = 0.02
			air_spread = 0.3
		elif current_weapon == "aug":
			weapon_spread = 0.02
			air_spread = 0.4
		elif current_weapon == "sg552":
			weapon_spread = 0.02
			air_spread = 0.45
			move_spread = 0.075
		if airborne:
			return (0.03 if current_weapon == "famas" else 0.035 if current_weapon in ["aug", "sg552"] else 0.04) + air_spread * accuracy + burst_spread_bonus
		if moving:
			return (0.03 if current_weapon == "famas" else 0.035 if current_weapon in ["aug", "sg552"] else 0.04) + move_spread * accuracy + burst_spread_bonus
		return weapon_spread * accuracy + burst_spread_bonus
	if current_weapon == "ak47":
		if airborne:
			return 0.04 + (0.4 * accuracy)
		if moving:
			return 0.04 + (0.07 * accuracy)
		return 0.0275 * accuracy

	if current_weapon == "m4a1":
		if airborne:
			return 0.035 + (0.4 * accuracy)
		if moving:
			return 0.035 + (0.07 * accuracy)
		return (0.025 if silenced else 0.02) * accuracy

	if current_weapon == "usp":
		if airborne:
			return (1.3 if silenced else 1.2) * (1.0 - accuracy)
		if horizontal_speed > 0.0:
			return (0.25 if silenced else 0.225) * (1.0 - accuracy)
		if crouched:
			return (0.125 if silenced else 0.08) * (1.0 - accuracy)
		return (0.15 if silenced else 0.1) * (1.0 - accuracy)

	if airborne:
		return (1.2 if burst_mode else 1.0) * (1.0 - accuracy)
	if horizontal_speed > 0.0:
		return (0.185 if burst_mode else 0.165) * (1.0 - accuracy)
	if crouched:
		return (0.095 if burst_mode else 0.075) * (1.0 - accuracy)
	return (0.3 if burst_mode else 0.1) * (1.0 - accuracy)


func _spread_direction(spread: float) -> Vector3:
	# FireBullets3 uses the sum of two uniform samples per axis (a triangular spread).
	var horizontal := _rng.randf_range(-0.5, 0.5) + _rng.randf_range(-0.5, 0.5)
	var vertical := _rng.randf_range(-0.5, 0.5) + _rng.randf_range(-0.5, 0.5)
	var right := _camera.global_basis.x
	var up := _camera.global_basis.y
	# GoldSrc FireBullets3 adds the random spread axes without normalizing the result.
	return -_camera.global_basis.z + right * horizontal * spread + up * vertical * spread


func _apply_recoil(degrees: float, is_burst_round: bool) -> void:
	# ReGameDLL applies KickBack once when FAMAS starts a burst; FireRemaining's
	# two scheduled rounds consume ammo and fire without applying another kick.
	if current_weapon == "famas" and is_burst_round:
		return
	if _rifle_shots_fired.has(current_weapon):
		_apply_rifle_kickback()
		return
	# GoldSrc applies an unbounded 2-degree vertical punch to USP, AWP and Scout.
	if current_weapon in ["usp", "awp", "scout", "deagle", "m3", "xm1014"]:
		_recoil_pitch += deg_to_rad(degrees)
		_camera.rotation.x = clampf(float(_player.get("pitch")) + _recoil_pitch, deg_to_rad(-89.0), deg_to_rad(89.0))


func _apply_rifle_kickback() -> void:
	var state: Variant = _player.get("state")
	var on_floor := bool(state.on_floor) if state != null else false
	var crouched := bool(state.is_crouched) if state != null else false
	var horizontal_speed := Vector2(_player.velocity.x, _player.velocity.z).length() / UNIT_SCALE
	var params: Array[float]

	if current_weapon == "ak47":
		if horizontal_speed > 0.0:
			params = [1.5, 0.45, 0.225, 0.05, 6.5, 2.5, 7.0]
		elif not on_floor:
			params = [2.0, 1.0, 0.5, 0.35, 9.0, 6.0, 5.0]
		elif crouched:
			params = [0.9, 0.35, 0.15, 0.025, 5.5, 1.5, 9.0]
		else:
			params = [1.0, 0.375, 0.175, 0.0375, 5.75, 1.75, 8.0]
	elif current_weapon in ["m4a1", "galil"]:
		if horizontal_speed > 0.0:
			params = [1.0, 0.45, 0.28, 0.045, 3.75, 3.0, 7.0]
		elif not on_floor:
			params = [1.2, 0.5, 0.23, 0.15, 5.5, 3.5, 6.0]
		elif crouched:
			params = [0.6, 0.3, 0.2, 0.0125, 3.25, 2.0, 7.0]
		else:
			params = [0.65, 0.35, 0.25, 0.015, 3.5, 2.25, 7.0]
	elif current_weapon in ["famas", "aug"]:
		if horizontal_speed > 0.0:
			params = [1.0, 0.45, 0.275, 0.05, 4.0, 2.5, 7.0]
		elif not on_floor:
			params = [1.25, 0.45, 0.22, 0.18, 5.5, 4.0, 5.0]
		elif crouched:
			params = [0.575, 0.325, 0.2, 0.011, 3.25, 2.0, 8.0]
		else:
			params = [0.625, 0.375, 0.25, 0.0125, 3.5, 2.25, 8.0]
	elif current_weapon == "sg552":
		if horizontal_speed > 0.0:
			params = [1.0, 0.45, 0.28, 0.04, 4.25, 2.5, 7.0]
		elif not on_floor:
			params = [1.25, 0.45, 0.22, 0.18, 6.0, 4.0, 5.0]
		elif crouched:
			params = [0.6, 0.35, 0.2, 0.0125, 3.7, 2.0, 10.0]
		else:
			params = [0.625, 0.375, 0.25, 0.0125, 4.0, 2.25, 9.0]
	elif current_weapon in ["awp", "scout"]:
		# Both weapons use a boundaryless, vertical 2-degree punch in CS 1.6.
		_recoil_pitch += deg_to_rad(2.0)
		_camera.rotation.x = clampf(float(_player.get("pitch")) + _recoil_pitch, deg_to_rad(-89.0), deg_to_rad(89.0))
		return
	elif current_weapon in ["mac10", "tmp", "mp5", "ump45", "p90", "m249"]:
		if horizontal_speed > 0.0:
			params = [0.8, 0.3, 0.2, 0.04, 4.0, 2.0, 7.0]
		elif not on_floor:
			params = [1.0, 0.45, 0.25, 0.08, 5.0, 3.0, 5.0]
		elif crouched:
			params = [0.4, 0.2, 0.15, 0.025, 2.5, 1.5, 8.0]
		else:
			params = [0.5, 0.25, 0.18, 0.03, 3.0, 2.0, 8.0]
	elif current_weapon in ["g3sg1", "sg550"]:
		# ReGameDLL fixes direction to positive and samples independent vertical/lateral kicks.
		var kick_up := _rng.randf_range(0.75, 1.75) - rad_to_deg(_recoil_pitch) * 0.25
		var kick_lateral := _rng.randf_range(-0.75, 0.75)
		_recoil_pitch += deg_to_rad(kick_up)
		_recoil_yaw_degrees += kick_lateral
		_camera.rotation.x = clampf(float(_player.get("pitch")) + _recoil_pitch, deg_to_rad(-89.0), deg_to_rad(89.0))
		_camera.rotation.y = -deg_to_rad(_recoil_yaw_degrees)
		return

	# KickBack uses m_iShotsFired directly for every automatic rifle's ramp.
	var shots := int(_rifle_shots_fired[current_weapon])
	var kick_up := params[0] if shots == 1 else float(shots) * params[2] + params[0]
	var kick_lateral := params[1] if shots == 1 else float(shots) * params[3] + params[1]
	var up_max := params[4]
	var lateral_max := params[5]
	var direction := int(_rifle_recoil_direction[current_weapon])
	if direction == 1:
		_recoil_yaw_degrees = minf(_recoil_yaw_degrees + kick_lateral, lateral_max)
	else:
		_recoil_yaw_degrees = maxf(_recoil_yaw_degrees - kick_lateral, -lateral_max)
	if _rng.randi_range(0, int(params[6])) == 0:
		direction = 1 - direction
	_rifle_recoil_direction[current_weapon] = direction
	_recoil_pitch = minf(_recoil_pitch + deg_to_rad(kick_up), deg_to_rad(up_max))
	_camera.rotation.x = clampf(float(_player.get("pitch")) + _recoil_pitch, deg_to_rad(-89.0), deg_to_rad(89.0))
	_camera.rotation.y = -deg_to_rad(_recoil_yaw_degrees)


func _find_damageable(collider: Object) -> Node:
	if not (collider is Node):
		return null
	var current := collider as Node
	while current != null:
		if current.has_method("apply_damage"):
			return current
		var damageable := current.get_node_or_null("CS16Damageable")
		if damageable != null and damageable.has_method("apply_damage"):
			return damageable
		current = current.get_parent()
	return null


func _get_hitgroup(collider: Object) -> int:
	if collider is Area3D and (collider as Area3D).has_meta("hitbox_group"):
		return int((collider as Area3D).get_meta("hitbox_group"))
	return CS16Damageable.HITGROUP_GENERIC


func _finish_reload() -> void:
	var data: Dictionary = WEAPONS[current_weapon]
	if current_weapon in ["m3", "xm1014"]:
		if _shotgun_reload_stage == "start":
			_shotgun_reload_stage = "insert"
			_viewmodel.play_reload("insert")
			_play_sound("m3_insertshell.wav" if current_weapon == "m3" else "generic_shot_reload.wav")
			reload_finishes_at = _now() + 0.55
			action_lock_until = reload_finishes_at
			return
		if _shotgun_reload_stage == "insert":
			magazine[current_weapon] = int(magazine[current_weapon]) + 1
			reserve[current_weapon] = maxi(0, int(reserve[current_weapon]) - 1)
			_emit_ammo()
			if int(magazine[current_weapon]) < int(data.magazine_size) and int(reserve[current_weapon]) > 0:
				_viewmodel.play_reload("insert")
				_play_sound("m3_insertshell.wav" if current_weapon == "m3" else "generic_shot_reload.wav")
				reload_finishes_at = _now() + 0.55
				action_lock_until = reload_finishes_at
			else:
				_shotgun_reload_stage = ""
				reload_finishes_at = -1.0
				action_lock_until = 0.0
				_viewmodel.play_reload("after_reload")
			if current_weapon == "m3":
				_play_sound("m3_pump.wav")
			return
		_shotgun_reload_stage = ""
		return
	var needed := int(data.magazine_size) - int(magazine[current_weapon])
	var transferred := mini(needed, int(reserve[current_weapon]))
	magazine[current_weapon] = int(magazine[current_weapon]) + transferred
	reserve[current_weapon] = int(reserve[current_weapon]) - transferred
	reload_finishes_at = -1.0
	action_lock_until = 0.0
	_emit_ammo()



func _play_deploy_sound() -> void:
	match current_weapon:
		"knife":
			_play_sound("knife_deploy1.wav")
		"deagle":
			_play_sound("de_deploy.wav")
		"elite":
			_play_sound("elite_deploy.wav")
		"m4a1":
			_play_sound("m4a1_deploy.wav")
		"awp":
			_play_sound("awp_deploy.wav")


func _play_fire_sound() -> void:
	match current_weapon:
		"usp":
			if silenced:
				_play_sound("usp%d.wav" % _rng.randi_range(1, 2))
			else:
				_play_sound("usp_unsil-1.wav")
		"glock18":
			_play_sound("glock18-%d.wav" % _rng.randi_range(1, 2))
		"p228":
			_play_sound("p228-1.wav")
		"deagle":
			_play_sound("deagle-%d.wav" % _rng.randi_range(1, 2))
		"fiveseven":
			_play_sound("fiveseven-1.wav")
		"elite":
			_play_sound("elite_fire.wav")
		"m3":
			_play_sound("m3-1.wav")
		"xm1014":
			_play_sound("xm1014-1.wav")
		"mac10":
			_play_sound("mac10-1.wav")
		"tmp":
			_play_sound("tmp-%d.wav" % _rng.randi_range(1, 2))
		"mp5":
			_play_sound("mp5-1.wav")
		"ump45":
			_play_sound("ump45-1.wav")
		"p90":
			_play_sound("p90-1.wav")
		"m249":
			_play_sound("m249-%d.wav" % _rng.randi_range(1, 2))
		"ak47":
			_play_sound("ak47-%d.wav" % _rng.randi_range(1, 2))
		"m4a1":
			if silenced:
				_play_sound("m4a1-1.wav")
			else:
				_play_sound("m4a1_unsil-%d.wav" % _rng.randi_range(1, 2))
		"galil":
			_play_sound("galil-%d.wav" % _rng.randi_range(1, 2))
		"famas":
			_play_sound("famas-burst.wav" if burst_mode else "famas-1.wav")
		"aug":
			_play_sound("aug-1.wav")
		"sg552":
			_play_sound("sg552-%d.wav" % _rng.randi_range(1, 2))
		"awp":
			_play_sound("awp1.wav")
		"scout":
			_play_sound("scout_fire-1.wav")
		"g3sg1":
			_play_sound("g3sg1-1.wav")
		"sg550":
			_play_sound("sg550-1.wav")


func _load_reload_event_manifest() -> void:
	var file := FileAccess.open("res://data/cs16_weapon_reload_events.json", FileAccess.READ)
	if file == null:
		push_error("Missing original CS 1.6 reload event manifest.")
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		_reload_event_schedules = parsed.get("weapons", {})
	else:
		push_error("Could not parse original CS 1.6 reload event manifest.")


func _schedule_reload_audio_events(weapon_name: String, animation_name: String, started_at: float) -> void:
	_cancel_reload_audio_events()
	var weapon_data: Dictionary = _reload_event_schedules.get(weapon_name, {})
	var sequences: Dictionary = weapon_data.get("sequences", {})
	var sequence: Dictionary = sequences.get(animation_name, {})
	var events: Array = sequence.get("events", [])
	if events.is_empty():
		_play_sound("generic_reload.wav")
		return
	_reload_event_schedule = events.duplicate(true)
	_reload_event_index = 0
	_reload_event_started_at = started_at


func _process_reload_audio_events(now: float) -> void:
	while _reload_event_index < _reload_event_schedule.size():
		var event: Dictionary = _reload_event_schedule[_reload_event_index]
		if now < _reload_event_started_at + float(event.get("time", 0.0)):
			break
		_play_sound(String(event.get("sound", "")))
		_reload_event_index += 1
	if _reload_event_index >= _reload_event_schedule.size():
		_cancel_reload_audio_events()


func _cancel_reload_audio_events() -> void:
	_reload_event_schedule.clear()
	_reload_event_index = 0
	_reload_event_started_at = -1.0


func _play_sound(filename: String) -> void:
	if _weapon_audio == null:
		return
	var path := "res://sound/weapons/" + filename
	if not ResourceLoader.exists(path):
		return
	var stream := load(path) as AudioStream
	if stream == null:
		return
	_weapon_audio.stream = stream
	_weapon_audio.play()


func _ready_for_action(now: float) -> bool:
	if _player == null or _viewmodel == null or reload_finishes_at >= 0.0 or now < action_lock_until:
		return false
	var damageable := _player.get_node_or_null("CS16Damageable") as CS16Damageable
	return damageable == null or damageable.is_alive


func _emit_ammo() -> void:
	if WEAPONS.has(current_weapon):
		ammo_changed.emit(current_weapon, get_magazine(), get_reserve())


func _cancel_scope_for_reload() -> void:
	if current_weapon not in SCOPED_WEAPONS:
		return
	_scope_enabled = false
	_scope_level = 0
	_scope_resume_at = -1.0
	_scope_resume_fov = 0.0
	if _camera != null:
		_camera.fov = _default_camera_fov
	if _player != null:
		_player.game_speed_scale = float(WEAPONS[current_weapon].max_speed) / 320.0
	_update_scope_overlay()


func set_primary_attack_held(held: bool) -> void:
	_primary_attack_held = held
	if not held:
		release_primary_attack()


func release_primary_attack() -> void:
	_primary_attack_held = false
	if not _m_b_delay_fire:
		return
	_m_b_delay_fire = false
	if current_weapon in AUTO_ACCURACY_WEAPONS:
		var shots := int(_rifle_shots_fired[current_weapon])
		if shots > 15:
			_rifle_shots_fired[current_weapon] = 15
		_shots_decrease_at = _now() + 0.4


func _decrease_rifle_shots(now: float) -> void:
	if _m_b_delay_fire or current_weapon not in AUTO_ACCURACY_WEAPONS:
		return
	var shots := int(_rifle_shots_fired[current_weapon])
	if shots <= 0 or now <= _shots_decrease_at:
		return
	shots -= 1
	_rifle_shots_fired[current_weapon] = shots
	_shots_decrease_at = now + 0.0225
	# Vanilla CS leaves cached m_flAccuracy unchanged when m_iShotsFired reaches zero.
	# The next PrimaryAttack uses that value once; its Fire method then recalculates accuracy.


func _decay_recoil(delta: float) -> void:
	# Valve HLSDK V_DropPunchAngle: decay the punch vector by magnitude,
	# preserving its direction instead of applying weapon-specific linear rates.
	var recoil := Vector2(rad_to_deg(_recoil_pitch), _recoil_yaw_degrees)
	var length := recoil.length()
	if length <= 0.0:
		return
	length = maxf(length - (10.0 + length * 0.5) * delta, 0.0)
	recoil = recoil.normalized() * length
	_recoil_pitch = deg_to_rad(recoil.x)
	_recoil_yaw_degrees = recoil.y


func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0
