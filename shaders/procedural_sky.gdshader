shader_type sky;
render_mode use_debanding;

// Texture-free layered clouds for the Godot 4.8 Compatibility renderer.
uniform vec3 zenith_color : source_color = vec3(0.025, 0.105, 0.30);
uniform vec3 horizon_color : source_color = vec3(0.22, 0.48, 0.72);
uniform vec3 cloud_shadow : source_color = vec3(0.30, 0.42, 0.55);
uniform vec3 cloud_light : source_color = vec3(0.92, 0.96, 1.0);
uniform vec3 sun_direction = vec3(0.42, 0.52, -0.74);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.48;
uniform float cloud_contrast : hint_range(0.5, 2.0) = 1.15;
uniform float sun_glow : hint_range(0.0, 2.0) = 0.8;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float x00 = mix(n000, n100, f.x);
	float x10 = mix(n010, n110, f.x);
	float x01 = mix(n001, n101, f.x);
	float x11 = mix(n011, n111, f.x);
	return mix(mix(x00, x10, f.y), mix(x01, x11, f.y), f.z);
}

float cloud_noise(vec3 p) {
	float value = 0.0;
	float amplitude = 0.55;
	value += noise3(p) * amplitude;
	p = p * 2.03 + vec3(7.1, 3.7, 5.2);
	amplitude *= 0.5;
	value += noise3(p) * amplitude;
	p = p * 2.01 + vec3(2.4, 8.3, 1.6);
	amplitude *= 0.5;
	value += noise3(p) * amplitude;
	return value / 0.9625;
}

void sky() {
	vec3 direction = normalize(EYEDIR);
	float height = clamp(direction.y * 0.5 + 0.5, 0.0, 1.0);
	float horizon_blend = pow(1.0 - max(direction.y, 0.0), 2.0);
	vec3 sky_color = mix(zenith_color, horizon_color, horizon_blend * 0.82);

	// Broad, broken cumulus formations.
	vec3 broad_position = direction * vec3(3.2, 4.8, 3.2);
	float broad = cloud_noise(broad_position);
	// A second, smaller field breaks up the silhouettes and avoids tiled-looking blobs.
	float detail = cloud_noise(direction * vec3(9.0, 12.0, 9.0) + vec3(4.0, 1.7, 8.2));
	float cloud_field = broad * 0.78 + detail * 0.22;
	float threshold = 0.68 - cloud_coverage * 0.25;
	float cloud_mask = smoothstep(threshold - 0.055, threshold + 0.055, cloud_field);

	// Fine high cloud streaks, kept faint so they do not become a uniform grid.
	float wisps_noise = cloud_noise(direction * vec3(5.5, 17.0, 5.5) + vec3(12.0, 4.0, 2.0));
	float wisp_bands = smoothstep(0.57, 0.78, wisps_noise);
	float wisp_mask = wisp_bands * (1.0 - cloud_mask) * 0.24;

	vec3 sun_dir = normalize(sun_direction);
	float sun_alignment = max(dot(direction, sun_dir), 0.0);
	float glow = pow(sun_alignment, 18.0) * sun_glow * 0.22;
	float bright_disc = pow(sun_alignment, 420.0) * sun_glow * 0.55;
	sky_color += vec3(1.0, 0.82, 0.62) * glow;
	sky_color += vec3(1.0, 0.94, 0.82) * bright_disc;

	float cloud_light_factor = 0.68 + 0.32 * max(dot(direction, sun_dir), 0.0);
	vec3 cloud_color = mix(cloud_shadow, cloud_light, cloud_light_factor);
	cloud_color = mix(cloud_color, vec3(1.0, 0.97, 0.91), glow * 0.55);
	sky_color = mix(sky_color, cloud_color, cloud_mask * cloud_contrast);
	sky_color = mix(sky_color, cloud_light * 0.82, wisp_mask);
	COLOR = sky_color;
}
