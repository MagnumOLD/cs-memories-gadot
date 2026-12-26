shader_type canvas_item;

uniform vec3 radar_dark : source_color = vec3(0.035, 0.045, 0.052);
uniform vec3 radar_light : source_color = vec3(0.76, 0.78, 0.76);
uniform float contrast = 1.18;

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	float luminance = dot(source.rgb, vec3(0.2126, 0.7152, 0.0722));
	float wall_value = clamp((luminance - 0.08) * contrast + 0.04, 0.0, 1.0);
	wall_value = smoothstep(0.12, 0.82, wall_value);
	vec3 radar_color = mix(radar_dark, radar_light, wall_value);
	COLOR = vec4(radar_color, source.a) * COLOR;
}
