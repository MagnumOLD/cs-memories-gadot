extends Node3D
## Procedural 3D cloud formations with independent drift and real shadow-casting geometry.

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

const CLOUD_SHADER_PATH := "res://shaders/cloud_surface.gdshader"

var _cloud_groups: Array[Node3D] = []
var _cloud_speeds: Array[float] = []
var _cloud_material: ShaderMaterial


func _ready() -> void:
	_create_material()
	if _cloud_material == null:
		return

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
	var cloud_shader := load(CLOUD_SHADER_PATH) as Shader
	if cloud_shader == null:
		push_error("The procedural cloud surface shader could not be loaded.")
		return

	_cloud_material = ShaderMaterial.new()
	_cloud_material.shader = cloud_shader
	_cloud_material.set_shader_parameter("cloud_color", Color(0.94, 0.97, 1.0, 1.0))


func _create_cloud(seed_value: int) -> Node3D:
	var cloud := Node3D.new()
	cloud.name = "Cloud_%02d" % seed_value

	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 32
	sphere.rings = 20
	sphere.material = _cloud_material

	var lobe_positions: Array[Vector3] = [
		Vector3.ZERO,
		Vector3(-0.43, -0.02, -0.10),
		Vector3(-0.27, 0.31, 0.02),
		Vector3(-0.06, 0.43, -0.13),
		Vector3(0.20, 0.29, 0.12),
		Vector3(0.43, 0.06, 0.04),
		Vector3(0.30, -0.16, -0.28),
		Vector3(-0.17, -0.19, 0.28),
		Vector3(0.02, 0.10, 0.34)
	]

	var cloud_mesh := MultiMesh.new()
	cloud_mesh.transform_format = MultiMesh.TRANSFORM_3D
	cloud_mesh.use_custom_data = true
	cloud_mesh.mesh = sphere
	cloud_mesh.instance_count = lobe_positions.size()

	for index in lobe_positions.size():
		var variation := 0.88 + 0.12 * sin(float(seed_value * 13 + index * 7))
		var puff_scale := Vector3(
			0.34 + 0.08 * variation,
			0.37 + 0.10 * variation,
			0.35 + 0.09 * variation
		)
		if index == 0:
			puff_scale = Vector3(0.57, 0.54, 0.62)

		var puff_transform := Transform3D(Basis.from_scale(puff_scale), lobe_positions[index])
		cloud_mesh.set_instance_transform(index, puff_transform)
		var seed_offset := Vector3(
			float(seed_value) * 0.173,
			float(index) * 0.319,
			float(seed_value * index) * 0.071
		)
		cloud_mesh.set_instance_custom_data(index, Color(seed_offset.x, seed_offset.y, seed_offset.z, 1.0))

	var cloud_instance := MultiMeshInstance3D.new()
	cloud_instance.name = "CloudVolume"
	cloud_instance.multimesh = cloud_mesh
	cloud_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	cloud_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	cloud.add_child(cloud_instance)

	return cloud
