shader_type sky;

uniform samplerCube source_cubemap : source_color, filter_linear_mipmap;

void sky() {
	// GoldSrc sky faces use the opposite handedness on X from Godot's sky shader.
	COLOR = texture(source_cubemap, vec3(-EYEDIR.x, EYEDIR.y, EYEDIR.z)).rgb;
}
