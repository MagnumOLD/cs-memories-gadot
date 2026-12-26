extends RefCounted
## Builds the original CS16 Clouds over Gray six-face sky as a native Godot Cubemap.

const ATLAS_PATH := "res://assets/sky/clouds_over_gray/cubemap_atlas.webp"
const ATLAS_TEXTURE: Texture2D = preload("res://assets/sky/clouds_over_gray/cubemap_atlas.webp")
const FACE_SIZE := 256
# Godot Cubemap order: +X, -X, +Y, -Y, +Z, -Z.
# Atlas source layout: left/right/up on row 1; down/back/front on row 2.
const FACE_ORIGINS: Array[Vector2i] = [
	Vector2i(256, 0), Vector2i(0, 0), Vector2i(512, 0),
	Vector2i(0, 256), Vector2i(256, 256), Vector2i(512, 256),
]

const SKY_SHADER_CODE := """
shader_type sky;

uniform samplerCube source_panorama : source_color, filter_linear_mipmap;
uniform float exposure = 1.0;

void sky() {
	// GoldSrc sky faces use the opposite horizontal handedness from Godot.
	vec3 eye_direction = vec3(-EYEDIR.x, EYEDIR.y, EYEDIR.z);
	COLOR = texture(source_panorama, eye_direction).rgb * exposure;
}
"""


static func create_sky(exposure: float = 1.0) -> Sky:
	var atlas_texture := ATLAS_TEXTURE
	if atlas_texture == null:
		push_error("CS16 skybox atlas is missing: " + ATLAS_PATH)
		return null

	var atlas := atlas_texture.get_image()
	if atlas == null or atlas.is_empty() or atlas.get_size() != Vector2i(FACE_SIZE * 3, FACE_SIZE * 2):
		push_error("CS16 skybox atlas must be a 768x512 image.")
		return null

	var faces: Array[Image] = []
	for origin in FACE_ORIGINS:
		var face := atlas.get_region(Rect2i(origin, Vector2i(FACE_SIZE, FACE_SIZE)))
		face.convert(Image.FORMAT_RGBA8)
		face.generate_mipmaps()
		faces.append(face)

	var cubemap := Cubemap.new()
	var error := cubemap.create_from_images(faces)
	if error != OK:
		push_error("Godot could not create the CS16 Cubemap. Error: " + str(error))
		return null

	var shader := Shader.new()
	shader.code = SKY_SHADER_CODE
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("source_panorama", cubemap)
	material.set_shader_parameter("exposure", exposure)

	var sky := Sky.new()
	sky.sky_material = material
	return sky
