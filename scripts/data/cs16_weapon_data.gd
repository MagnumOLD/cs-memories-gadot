extends Resource
class_name CS16WeaponData
## Inspector-editable weapon tuning data. Runtime dictionary views preserve legacy APIs.

const OPTIONAL_FLOAT_FIELDS := [
	"silenced_damage", "burst_damage", "stab_damage", "stab_range",
	"silenced_range_modifier", "scoped_fire_interval", "stab_interval",
	"accuracy_recovery_interval", "accuracy_recovery_rate", "accuracy_divisor",
	"accuracy_base", "accuracy_max", "silencer_time", "penetration_distance",
	"max_speed_scoped", "burst_cycle_time", "burst_shot_interval",
	"burst_initial_shot_delay", "pellet_spread"
]
const OPTIONAL_INT_FIELDS := ["penetration_power", "pellet_count"]

@export var id: StringName
@export var display_name: String
@export var magazine_size: int = 0
@export var max_reserve: int = 0
@export var starting_reserve: int = 0
@export var damage: float = 0.0
@export var silenced_damage: float = -1.0
@export var burst_damage: float = -1.0
@export var stab_damage: float = -1.0
@export var weapon_range: float = 0.0
@export var stab_range: float = -1.0
@export var range_modifier: float = 0.0
@export var silenced_range_modifier: float = -1.0
@export var fire_interval: float = 0.0
@export var scoped_fire_interval: float = -1.0
@export var reload_time: float = 0.0
@export var stab_interval: float = -1.0
@export var empty_interval: float = 0.0
@export var accuracy_start: float = 0.0
@export var accuracy_min: float = 0.0
@export var accuracy_recovery_interval: float = -1.0
@export var accuracy_recovery_rate: float = -1.0
@export var accuracy_divisor: float = -1.0
@export var accuracy_base: float = -1.0
@export var accuracy_max: float = -1.0
@export var silencer_time: float = -1.0
@export var recoil_degrees: float = 0.0
@export var penetration_count: int = 0
@export var bullet_type: StringName
@export var penetration_power: int = -1
@export var penetration_distance: float = -1.0
@export var max_speed: float = 0.0
@export var max_speed_scoped: float = -1.0
@export var automatic: bool = false
@export var burst_capable: bool = false
@export var burst_cycle_time: float = -1.0
@export var burst_shot_interval: float = -1.0
@export var burst_initial_shot_delay: float = -1.0
@export var scoped: bool = false
@export var shotgun: bool = false
@export var pellet_count: int = -1
@export var pellet_spread: float = -1.0
@export var melee: bool = false
@export var scope_level_count: int = 0


func to_dictionary() -> Dictionary:
	var result := {
		"magazine_size": magazine_size,
		"max_reserve": max_reserve,
		"starting_reserve": starting_reserve,
		"damage": damage,
		"range": weapon_range,
		"range_modifier": range_modifier,
		"fire_interval": fire_interval,
		"reload_time": reload_time,
		"empty_interval": empty_interval,
		"accuracy_start": accuracy_start,
		"accuracy_min": accuracy_min,
		"recoil_degrees": recoil_degrees,
		"penetration_count": penetration_count,
		"bullet_type": String(bullet_type),
		"max_speed": max_speed
	}
	for field_name in OPTIONAL_FLOAT_FIELDS:
		var value := float(get(field_name))
		if value >= 0.0:
			result[field_name] = value
	for field_name in OPTIONAL_INT_FIELDS:
		var value := int(get(field_name))
		if value >= 0:
			result[field_name] = value
	if automatic:
		result["automatic"] = true
	if burst_capable:
		result["burst_capable"] = true
	if scoped:
		result["scoped"] = true
	if shotgun:
		result["shotgun"] = true
	if melee:
		result["melee"] = true
	if scope_level_count > 0:
		result["scope_level_count"] = scope_level_count
	return result
