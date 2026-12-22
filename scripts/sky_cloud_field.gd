extends Node3D
## Lightweight 3D cloud formations for the map preview.
## Each cloud is a separate cluster of overlapping smooth ellipsoids, not a sky texture.

const CLOUD_LAYOUTS := [
	{"position": Vector3(-72.0, 42.0, -38.0), "size": Vector3(17.0, 6.5, 10.0), "speed": 0.65},
	{"position": Vector3(-28.0, 51.0, -104.0), "size": Vector3(22.0, 8.0, 13.0), "speed": 0.38},
	{"position": Vector3(38.0, 38.0, -82.0), "size": Vector3(14.0, 5.5, 9.0), "speed": -0.52},
	{"position": Vector3(94.0, 48.0, -24.0), "size": Vector3(20.0, 7.0, 12.0), "speed": 0.44},
	{"position": Vector3(78.0, 58.0, 66.0), "size": Vector3(24.0, 8.5, 14.0), "speed": -0.31},
	{"position": Vector3(8.0, 43.0, 108.0), "size": Vector3(16.0, 6.0, 10.0), "speed": 0.57},
	{"position": Vector3(-82.0, 55.0, 76.0), "size": Vector3(21.0, 7.5, 12.0), "speed": -0.40},
	{"position": Vector3(-118.0, 47.0, 4.0), "size": Vector3(13.0, 5.0, 8.0), "speed": 0.48}
]

var _cloud_groups: Array[Node3D] = []
var _cloud_speeds: Array[float] = []
var _cloud_material: StandardMaterial3D


func _ready() -> void:
	_create_material()
	for index in CLOUD_LAYOUTS.size():
		var layout: Dictionary = CLOUD_LAYOUTS[index]
		var cloud := _create_cloud(index)
		cloud.position = layout["position"]
		cloud.scale = layout["size"]
		add_child(cloud)
		_cloud_groups.append(cloud)
		_cloud_speeds.append(float(layout["speed"]))


func _process(delta: float) -> void:
	for index in _cloud_groups.size():
		var cloud := _cloud_groups[index]
		cloud.position.x += _cloud_speeds[index] * delta
		if cloud.position.x > 145.0:
			cloud.position.x = -145.0
		elif cloud.position.x < -145.0:
			cloud.position.x = 145.0


func _create_material() -> void:
	_cloud_material = StandardMaterial3D.new()
	_cloud_material.albedo_color = Color(0.91, 0.95, 1.0, 1.0)
	_cloud_material.roughness = 1.0
	_cloud_material.metallic = 0.0


func _create_cloud(seed_value: int) -> Node3D:
	var cloud := Node3D.new()
	cloud.name = "Cloud_%02d" % seed_value

	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 20
	sphere.rings = 12

	_add_puff(cloud, sphere, Vector3.ZERO, Vector3(0.57, 0.54, 0.62))

	# Uneven overlapping lobes create a soft, broken cumulus silhouette.
	var lobe_positions := [
		Vector3(-0.43, -0.02, -0.10),
		Vector3(-0.27, 0.31, 0.02),
		Vector3(-0.06, 0.43, -0.13),
		Vector3(0.20, 0.29, 0.12),
		Vector3(0.43, 0.06, 0.04),
		Vector3(0.30, -0.16, -0.28),
		Vector3(-0.17, -0.19, 0.28),
		Vector3(0.02, 0.10, 0.34)
	]

	for index in lobe_positions.size():
		var variation := 0.88 + 0.12 * sin(float(seed_value * 13 + index * 7))
		var puff_scale := Vector3(
			0.34 + 0.08 * variation,
			0.37 + 0.10 * variation,
			0.35 + 0.09 * variation
		)
		_add_puff(cloud, sphere, lobe_positions[index], puff_scale)

	return cloud


func _add_puff(parent: Node3D, sphere: SphereMesh, offset: Vector3, puff_scale: Vector3) -> void:
	var puff := MeshInstance3D.new()
	puff.mesh = sphere
	puff.position = offset
	puff.scale = puff_scale
	puff.material_override = _cloud_material
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(puff)
