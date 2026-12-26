extends Node
class_name CS16PlayerAudio
## Original CS16 footsteps, jump, fall, pain and death sounds for the local player.

const UNIT_SCALE := 0.025
const STEP_DISTANCE := 64.0
const STEP_PREFIX_BY_MATERIAL := {
	"M": "pl_metal",
	"V": "pl_duct",
	"D": "pl_dirt",
	"S": "pl_slosh",
	"T": "pl_tile",
	"G": "pl_grate",
	"N": "pl_snow",
}
const STEP_VARIANTS := {
	"pl_snow": 6,
	"pl_step": 4,
	"pl_metal": 4,
	"pl_duct": 4,
	"pl_dirt": 4,
	"pl_slosh": 4,
	"pl_grate": 4,
	"pl_tile": 5,
	"pl_swim": 4,
	"pl_ladder": 4,
}

var _player: PmoveCharacter3D
var _audio: AudioStreamPlayer3D
var _surface_query: CS16SurfaceQuery
var _step_distance := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_player = get_parent() as PmoveCharacter3D
	if _player == null:
		push_error("CS16PlayerAudio must be a child of PmoveCharacter3D.")
		set_physics_process(false)
		return

	_rng.randomize()
	_audio = AudioStreamPlayer3D.new()
	_audio.name = "PlayerAudio3D"
	_audio.volume_db = -6.0
	_audio.unit_size = 1.0
	_audio.max_distance = 35.0
	_audio.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	add_child(_audio)

	var world := _player.get_parent()
	if world != null:
		_surface_query = world.get_node_or_null("CS16SurfaceQuery") as CS16SurfaceQuery
	_player.jumped.connect(_on_jumped)
	_player.landed.connect(_on_landed)

	var damageable := _player.get_node_or_null("CS16Damageable") as CS16Damageable
	if damageable != null:
		damageable.damaged.connect(_on_damaged)
		damageable.died.connect(_on_died)


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var damageable := _player.get_node_or_null("CS16Damageable") as CS16Damageable
	if damageable != null and not damageable.is_alive:
		_step_distance = 0.0
		return

	if _player.is_crouched:
		_step_distance = 0.0
		return

	if _player.in_water:
		var swim_speed := _player.velocity.length() / UNIT_SCALE
		if swim_speed > 8.0:
			_step_distance += swim_speed * delta
			if _step_distance >= STEP_DISTANCE:
				_step_distance = fmod(_step_distance, STEP_DISTANCE)
				_play_variant("pl_swim", 4)
		return

	if _player.on_ladder:
		var ladder_speed := absf(_player.velocity.y) / UNIT_SCALE
		if ladder_speed > 8.0:
			_step_distance += ladder_speed * delta
			if _step_distance >= STEP_DISTANCE:
				_step_distance = fmod(_step_distance, STEP_DISTANCE)
				_play_variant("pl_ladder", 4)
		return

	if not _player.on_floor:
		_step_distance = 0.0
		return

	var horizontal_speed := Vector2(_player.velocity.x, _player.velocity.z).length() / UNIT_SCALE
	if horizontal_speed < 8.0:
		_step_distance = 0.0
		return

	_step_distance += horizontal_speed * delta
	if _step_distance >= STEP_DISTANCE:
		_step_distance = fmod(_step_distance, STEP_DISTANCE)
		_play_footstep()


func _play_footstep() -> void:
	var material_type := "C"
	if _surface_query != null and is_instance_valid(_surface_query):
		var start := _player.global_position + Vector3.UP * 0.06
		var finish := start - Vector3.UP * 0.4
		var query := PhysicsRayQueryParameters3D.create(start, finish, 1)
		query.exclude = [_player.get_rid()]
		var hit := _player.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			material_type = _surface_query.resolve_material_type(hit, start, finish)
	var prefix := String(STEP_PREFIX_BY_MATERIAL.get(material_type, "pl_step"))
	_play_variant(prefix, int(STEP_VARIANTS.get(prefix, 4)))


func _play_variant(prefix: String, variants: int) -> void:
	var available: Array[String] = []
	for index in range(1, variants + 1):
		var path := "res://sound/player/%s%d.wav" % [prefix, index]
		if ResourceLoader.exists(path):
			available.append(path)
	if available.is_empty() and prefix != "pl_step":
		_play_variant("pl_step", 4)
		return
	if available.is_empty():
		return
	_play_path(available[_rng.randi_range(0, available.size() - 1)])


func _play_path(path: String) -> void:
	if _audio == null:
		return
	var stream := load(path) as AudioStream
	if stream == null:
		return
	_audio.stream = stream
	_audio.play()


func _on_jumped() -> void:
	_step_distance = 0.0
	_play_variant("pl_jump", 2)


func _on_landed(impact_speed: float) -> void:
	if impact_speed >= 4.0:
		_play_variant("pl_fallpain", 3)
	_step_distance = 0.0


func _on_damaged(_health_damage: float, _remaining_health: float, _source: Node) -> void:
	_play_variant("pl_pain", 7)


func _on_died(_source: Node) -> void:
	_step_distance = 0.0
	_play_variant("die", 3)
