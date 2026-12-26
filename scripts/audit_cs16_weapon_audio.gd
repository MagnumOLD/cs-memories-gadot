extends SceneTree
## Verifies that every original weapon sound currently wired into gameplay is present and loadable.

const REQUIRED_FILES := [
	"usp1.wav",
	"usp2.wav",
	"usp_unsil-1.wav",
	"usp_clipout.wav",
	"usp_clipin.wav",
	"usp_sliderelease.wav",
	"usp_silencer_on.wav",
	"usp_silencer_off.wav",
	"glock18-1.wav",
	"glock18-2.wav",
	"p228-1.wav",
	"deagle-1.wav",
	"deagle-2.wav",
	"fiveseven-1.wav",
	"elite_fire.wav",
	"elite_deploy.wav",
	"m3-1.wav",
	"xm1014-1.wav",
	"mac10-1.wav",
	"tmp-1.wav",
	"tmp-2.wav",
	"mp5-1.wav",
	"mp5-2.wav",
	"ump45-1.wav",
	"p90-1.wav",
	"m249-1.wav",
	"m249-2.wav",
	"generic_reload.wav",
	"generic_shot_reload.wav",
	"m3_insertshell.wav",
	"m3_pump.wav",
	"clipout1.wav",
	"clipin1.wav",
	"sliderelease1.wav",
	"dryfire_pistol.wav",
	"dryfire_rifle.wav",
	"grenade_hit1.wav",
	"grenade_hit2.wav",
	"grenade_hit3.wav",
	"hegrenade-1.wav",
	"hegrenade-2.wav",
	"flashbang-1.wav",
	"flashbang-2.wav",
	"sg_explode.wav",
	"c4_click.wav",
	"c4_plant.wav",
	"c4_disarm.wav",
	"c4_disarmed.wav",
	"c4_explode1.wav",
	"c4_beep1.wav",
	"c4_beep2.wav",
	"c4_beep3.wav",
	"c4_beep4.wav",
	"c4_beep5.wav",
	"ak47-1.wav",
	"ak47_clipout.wav",
	"ak47_clipin.wav",
	"ak47_boltpull.wav",
	"m4a1-1.wav",
	"m4a1_unsil-1.wav",
	"m4a1_clipout.wav",
	"m4a1_clipin.wav",
	"m4a1_boltpull.wav",
	"m4a1_silencer_on.wav",
	"m4a1_silencer_off.wav",
	"m4a1_deploy.wav",
	"awp_deploy.wav",
	"galil-1.wav",
	"galil_clipout.wav",
	"galil_clipin.wav",
	"galil_boltpull.wav",
	"famas-1.wav",
	"famas-burst.wav",
	"famas_clipout.wav",
	"famas_clipin.wav",
	"famas_forearm.wav",
	"famas_boltslap.wav",
	"aug-1.wav",
	"aug_boltpull.wav",
	"aug_clipout.wav",
	"aug_clipin.wav",
	"aug_boltslap.wav",
	"sg552-1.wav",
	"sg552_clipout.wav",
	"sg552_clipin.wav",
	"sg552_boltpull.wav",
	"awp1.wav",
	"awp_clipout.wav",
	"awp_clipin.wav",
	"scout_fire-1.wav",
	"scout_clipout.wav",
	"scout_clipin.wav",
	"scout_bolt.wav",
	"g3sg1-1.wav",
	"g3sg1_clipout.wav",
	"g3sg1_clipin.wav",
	"g3sg1_slide.wav",
	"sg550-1.wav",
	"sg550_clipout.wav",
	"sg550_clipin.wav",
	"sg550_boltpull.wav",
	"knife_deploy1.wav",
	"knife_hit1.wav",
	"knife_hit2.wav",
	"knife_hit3.wav",
	"knife_hit4.wav",
	"knife_hitwall1.wav",
	"knife_slash1.wav",
	"knife_slash2.wav",
	"knife_stab.wav",
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var checked := 0
	for filename in REQUIRED_FILES:
		var required_audio_path: String = "res://sound/weapons/" + String(filename)
		if not ResourceLoader.exists(required_audio_path):
			_fail("Missing original weapon audio resource: " + required_audio_path)
			return
		var stream: AudioStream = load(required_audio_path) as AudioStream
		if stream == null:
			_fail("Weapon audio resource did not load as AudioStream: " + required_audio_path)
			return
		checked += 1

	var manifest_path := "res://data/cs16_rifle_source_audit.json"
	if not FileAccess.file_exists(manifest_path):
		_fail("Original CS16 weapon audio source manifest is missing.")
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if not parsed is Dictionary or not parsed.get("sounds", []) is Array:
		_fail("Original CS16 weapon audio source manifest is invalid.")
		return
	var imported_sounds: Array = parsed["sounds"]
	if imported_sounds.size() < REQUIRED_FILES.size():
		_fail("Original sound manifest contains fewer files than the wired gameplay audio set.")
		return
	for entry in imported_sounds:
		if not entry is Dictionary or not entry.has("file"):
			_fail("Original sound manifest contains an invalid entry.")
			return
		var manifest_audio_path: String = "res://sound/weapons/" + String(entry["file"])
		if not FileAccess.file_exists(manifest_audio_path):
			_fail("Manifested original sound is missing from the project: " + manifest_audio_path)
			return

	print("CS16 weapon audio audit passed: %d wired original sounds load; all %d imported source WAV files are present." % [checked, imported_sounds.size()])
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
