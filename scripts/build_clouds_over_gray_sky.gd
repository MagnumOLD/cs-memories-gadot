extends SceneTree
## Builds a native Godot Cubemap and Sky resource from the six original GoldSrc TGA faces.

const FACE_PATHS := [
	"res://textures/skybox/desrt.tga", # +X
	"res://textures/skybox/deslf.tga", # -X
	"res://textures/skybox/desup.tga", # +Y
	"res://textures/skybox/desdn.tga", # -Y
	"res://textures/skybox/desbk.tga", # +Z
	"res://textures/skybox/desft.tga", # -Z
]
const SHADER_PATH := "res://shaders/cs16_cubemap_sky.gdshader"
const CUBEMAP_PATH := "res://textures/skybox/clouds_over_gray_cubemap.tres"
const SKY_PATH := "res://textures/skybox/clouds_over_gray_sky.tres"


func _initialize() -> void:
	call_deferred("_build")


func _build() -> void:
	var images: Array[Image] = []
	for face_path in FACE_PATHS:
		var texture := ResourceLoader.load(face_path) as Texture2D
		if texture == null:
			_fail("Missing original sky face: " + face_path)
			return
		var image := texture.get_image()
		if image == null or image.is_empty() or image.get_width() != 256 or image.get_height() != 256:
			_fail("Sky face must be a readable 256x256 image: " + face_path)
			return
		if image.is_compressed():
			var decompress_error := image.decompress()
			if decompress_error != OK:
				_fail("Could not decompress sky face: " + face_path)
				return
		image.convert(Image.FORMAT_RGBA8)
		image.generate_mipmaps()
		images.append(image)

	var cubemap := Cubemap.new()
	var cubemap_error := cubemap.create_from_images(images)
	if cubemap_error != OK:
		_fail("Godot rejected the six original sky faces while creating the Cubemap.")
		return
	var cubemap_error_save := ResourceSaver.save(cubemap, CUBEMAP_PATH)
	if cubemap_error_save != OK:
		_fail("Could not save the native Cubemap resource.")
		return

	var shader := ResourceLoader.load(SHADER_PATH) as Shader
	if shader == null:
		_fail("Cubemap sky shader is missing.")
		return
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("source_cubemap", cubemap)
	var sky := Sky.new()
	sky.sky_material = material
	var sky_error := ResourceSaver.save(sky, SKY_PATH)
	if sky_error != OK:
		_fail("Could not save the native Godot Sky resource.")
		return

	print("Clouds over Gray sky build passed: six original 256x256 TGA faces, native Cubemap, native Sky and shader material.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
