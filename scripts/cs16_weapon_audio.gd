extends Node
class_name CS16WeaponAudio
## Owns weapon sound playback and original MDL reload-event scheduling.

var _audio_player: AudioStreamPlayer
var _rng: RandomNumberGenerator
var _reload_event_schedules: Dictionary = {}
var _reload_event_schedule: Array = []
var _reload_event_index := 0
var _reload_event_started_at := -1.0


func configure(random_generator: RandomNumberGenerator) -> void:
	_rng = random_generator


func _ready() -> void:
	_audio_player = AudioStreamPlayer.new()
	_audio_player.name = "WeaponAudio"
	_audio_player.volume_db = -2.0
	_audio_player.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	add_child(_audio_player)
	_load_reload_event_manifest()


func play_deploy(weapon_name: String) -> void:
	match weapon_name:
		"knife":
			play_sound("knife_deploy1.wav")
		"deagle":
			play_sound("de_deploy.wav")
		"elite":
			play_sound("elite_deploy.wav")
		"m4a1":
			play_sound("m4a1_deploy.wav")
		"awp":
			play_sound("awp_deploy.wav")


func play_fire(weapon_name: String, silenced: bool, burst_mode: bool, rng: RandomNumberGenerator) -> void:
	match weapon_name:
		"usp":
			if silenced:
				play_sound("usp%d.wav" % rng.randi_range(1, 2))
			else:
				play_sound("usp_unsil-1.wav")
		"glock18":
			play_sound("glock18-%d.wav" % rng.randi_range(1, 2))
		"p228":
			play_sound("p228-1.wav")
		"deagle":
			play_sound("deagle-%d.wav" % rng.randi_range(1, 2))
		"fiveseven":
			play_sound("fiveseven-1.wav")
		"elite":
			play_sound("elite_fire.wav")
		"m3":
			play_sound("m3-1.wav")
		"xm1014":
			play_sound("xm1014-1.wav")
		"mac10":
			play_sound("mac10-1.wav")
		"tmp":
			play_sound("tmp-%d.wav" % rng.randi_range(1, 2))
		"mp5":
			play_sound("mp5-1.wav")
		"ump45":
			play_sound("ump45-1.wav")
		"p90":
			play_sound("p90-1.wav")
		"m249":
			play_sound("m249-%d.wav" % rng.randi_range(1, 2))
		"ak47":
			play_sound("ak47-%d.wav" % rng.randi_range(1, 2))
		"m4a1":
			if silenced:
				play_sound("m4a1-1.wav")
			else:
				play_sound("m4a1_unsil-%d.wav" % rng.randi_range(1, 2))
		"galil":
			play_sound("galil-%d.wav" % rng.randi_range(1, 2))
		"famas":
			play_sound("famas-burst.wav" if burst_mode else "famas-1.wav")
		"aug":
			play_sound("aug-1.wav")
		"sg552":
			play_sound("sg552-%d.wav" % rng.randi_range(1, 2))
		"awp":
			play_sound("awp1.wav")
		"scout":
			play_sound("scout_fire-1.wav")
		"g3sg1":
			play_sound("g3sg1-1.wav")
		"sg550":
			play_sound("sg550-1.wav")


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


func schedule_reload_audio_events(weapon_name: String, animation_name: String, started_at: float) -> void:
	_cancel_reload_audio_events()
	var weapon_data: Dictionary = _reload_event_schedules.get(weapon_name, {})
	var sequences: Dictionary = weapon_data.get("sequences", {})
	var sequence: Dictionary = sequences.get(animation_name, {})
	var events: Array = sequence.get("events", [])
	if events.is_empty():
		play_sound("generic_reload.wav")
		return
	_reload_event_schedule = events.duplicate(true)
	_reload_event_index = 0
	_reload_event_started_at = started_at


func process_reload_audio_events(now: float) -> void:
	while _reload_event_index < _reload_event_schedule.size():
		var event: Dictionary = _reload_event_schedule[_reload_event_index]
		if now < _reload_event_started_at + float(event.get("time", 0.0)):
			break
		play_sound(String(event.get("sound", "")))
		_reload_event_index += 1
	if _reload_event_index >= _reload_event_schedule.size():
		_cancel_reload_audio_events()


func cancel_reload_audio_events() -> void:
	_reload_event_schedule.clear()
	_reload_event_index = 0
	_reload_event_started_at = -1.0


func play_sound(filename: String) -> void:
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


