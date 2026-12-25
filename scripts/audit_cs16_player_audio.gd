extends SceneTree
## Verifies original player sound resources and the player audio controller.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const REQUIRED_FILES := [
	"pl_step1.wav", "pl_step2.wav", "pl_step3.wav", "pl_step4.wav",
	"pl_metal1.wav", "pl_dirt1.wav", "pl_duct1.wav", "pl_grate1.wav",
	"pl_tile1.wav", "pl_tile5.wav", "pl_snow1.wav", "pl_ladder1.wav", "pl_swim1.wav",
	"pl_jump1.wav", "pl_jump2.wav",
	"pl_fallpain1.wav", "pl_fallpain2.wav", "pl_fallpain3.wav",
	"pl_pain2.wav", "pl_pain4.wav", "pl_pain5.wav", "pl_pain6.wav", "pl_pain7.wav",
	"die1.wav", "die2.wav", "die3.wav",
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var checked := 0
	for file_name in REQUIRED_FILES:
		var path: String = "res://sound/player/" + String(file_name)
		if not ResourceLoader.exists(path):
			_fail("Original CS16 player audio resource is missing: " + path)
			return
		var stream := load(path) as AudioStream
		if stream == null:
			_fail("Original CS16 player audio failed to load: " + path)
			return
		checked += 1

	var manifest_path := "res://data/cs16_rifle_source_audit.json"
	if not FileAccess.file_exists(manifest_path):
		_fail("Original CS16 source audit manifest is missing.")
		return
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if not manifest is Dictionary or not manifest.get("additional_sounds", []) is Array:
		_fail("Original player audio manifest section is missing or invalid.")
		return
	var imported: Array = manifest["additional_sounds"]
	var player_sound_count := 0
	for entry in imported:
		if not entry is Dictionary or not entry.has("file"):
			_fail("Original additional sound manifest contains an invalid entry.")
			return
		var relative_path := String(entry["file"])
		var resource_path := "res://sound/" + relative_path
		if not FileAccess.file_exists(resource_path):
			_fail("Imported original player/item sound is missing: " + resource_path)
			return
		if relative_path.begins_with("player/"):
			player_sound_count += 1
	if player_sound_count < REQUIRED_FILES.size():
		_fail("Original player audio bank is incomplete.")
		return

	var player := PLAYER_SCENE.instantiate() as PmoveCharacter3D
	if player == null:
		_fail("Could not instantiate player for audio integration audit.")
		return
	get_root().add_child(player)
	await process_frame
	var audio_controller := player.get_node_or_null("PlayerAudio") as CS16PlayerAudio
	if audio_controller == null:
		_fail("Player scene does not contain CS16PlayerAudio.")
		return
	var audio := audio_controller.get_node_or_null("PlayerAudio3D") as AudioStreamPlayer3D
	if audio == null:
		_fail("Player audio output node was not created.")
		return
	if not player.jumped.is_connected(Callable(audio_controller, "_on_jumped")):
		_fail("Player jump signal is not connected to the original audio controller.")
		return
	if not player.landed.is_connected(Callable(audio_controller, "_on_landed")):
		_fail("Player landing signal is not connected to the original audio controller.")
		return
	var damageable := player.get_node("CS16Damageable") as CS16Damageable
	if not damageable.damaged.is_connected(Callable(audio_controller, "_on_damaged")) or not damageable.died.is_connected(Callable(audio_controller, "_on_died")):
		_fail("Player damage/death signals are not connected to the original audio controller.")
		return

	player.queue_free()
	await process_frame
	print("CS16 player audio audit passed: %d required original player WAVs load; manifest contains %d original player/item sound files; movement, jump and damage/death callbacks are wired." % [checked, player_sound_count])
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
