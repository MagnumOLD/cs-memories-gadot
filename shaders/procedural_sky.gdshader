shader_type sky;
render_mode use_debanding;

// Clean sky background. Clouds are rendered as independent 3D objects.
uniform vec3 zenith_color : source_color = vec3(0.025, 0.105, 0.30);
uniform vec3 horizon_color : source_color = vec3(0.22, 0.48, 0.72);
uniform vec3 sun_direction = vec3(0.42, 0.52, -0.74);
uniform float sun_glow : hint_range(0.0, 2.0) = 0.8;

void sky() {
	vec3 direction = normalize(EYEDIR);
	float horizon_blend = pow(1.0 - max(direction.y, 0.0), 2.0);
	vec3 sky_color = mix(zenith_color, horizon_color, horizon_blend * 0.82);

	vec3 sun_dir = normalize(sun_direction);
	float sun_alignment = max(dot(direction, sun_dir), 0.0);
	float glow = pow(sun_alignment, 18.0) * sun_glow * 0.22;
	float bright_disc = pow(sun_alignment, 420.0) * sun_glow * 0.55;
	sky_color += vec3(1.0, 0.82, 0.62) * glow;
	sky_color += vec3(1.0, 0.94, 0.82) * bright_disc;

	COLOR = sky_color;
}
