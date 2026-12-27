extends Resource
class_name CS16MapDefinition
## Data contract between the shared CS16 game session and an individual map.

@export var map_id: StringName = &""
@export var display_name: String = ""
@export var scene: PackedScene
@export var ct_spawn_class: StringName = &"info_player_start"
@export var t_spawn_class: StringName = &"info_player_deathmatch"
@export var default_spawn_origin_goldsrc: Vector3 = Vector3.ZERO
@export var default_spawn_yaw_degrees: float = 0.0
@export var goldsrc_unit_scale: float = 0.025
@export var player_hull_min_z_goldsrc: float = -36.0
@export var bsp_importer_yaw_offset_degrees: float = 90.0
@export var buy_zone_node_prefix: String = "func_buyzone"
@export var bomb_target_node_prefix: String = "func_bomb_target"
@export var bomb_target_sites: Dictionary = {"tgt_a": "A", "tgt_b": "B"}
@export var baked_sky_light: Vector3 = Vector3(0.16, 0.16, 0.16)
@export var dynamic_sun_energy: float = 0.2692
@export var sun_color: Color = Color(1.0, 1.0, 0.501961)
@export var sun_yaw_degrees: float = 43.0
@export var sun_pitch_degrees: float = -60.0
@export var requires_sun_material_hook: bool = false
@export var apply_roof_shadow_overrides: bool = false
@export var requires_visible_meshes: bool = true


func goldsrc_spawn_to_godot_feet(origin: Vector3) -> Vector3:
	return Vector3(-origin.x, origin.z + player_hull_min_z_goldsrc, origin.y) * goldsrc_unit_scale
