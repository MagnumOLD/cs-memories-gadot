shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform vec3 cloud_color : source_color = vec3(0.94, 0.97, 1.0);

varying vec3 cloud_local_position;

float hash_3d(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float value_noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 local = fract(p);
	local = local * local * (3.0 - 2.0 * local);

	float n000 = hash_3d(cell + vec3(0.0, 0.0, 0.0));
	float n100 = hash_3d(cell + vec3(1.0, 0.0, 0.0));
	float n010 = hash_3d(cell + vec3(0.0, 1.0, 0.0));
	float n110 = hash_3d(cell + vec3(1.0, 1.0, 0.0));
	float n001 = hash_3d(cell + vec3(0.0, 0.0, 1.0));
	float n101 = hash_3d(cell + vec3(1.0, 0.0, 1.0));
	float n011 = hash_3d(cell + vec3(0.0, 1.0, 1.0));
	float n111 = hash_3d(cell + vec3(1.0, 1.0, 1.0));

	float x00 = mix(n000, n100, local.x);
	float x10 = mix(n010, n110, local.x);
	float x01 = mix(n001, n101, local.x);
	float x11 = mix(n011, n111, local.x);
	return mix(mix(x00, x10, local.y), mix(x01, x11, local.y), local.z);
}

float cloud_fbm(vec3 p) {
	float value = 0.0;
	float amplitude = 0.5;
	for (int octave = 0; octave < 4; octave++) {
		value += value_noise(p) * amplitude;
		p *= 2.03;
		amplitude *= 0.5;
	}
	return value;
}

void vertex() {
	cloud_local_position = VERTEX + INSTANCE_CUSTOM.xyz * 0.37;
	float broad_shape = cloud_fbm(cloud_local_position * 3.2);
	float fine_shape = cloud_fbm(cloud_local_position * 8.5 + INSTANCE_CUSTOM.yzx * 2.0);
	float displacement = (broad_shape - 0.5) * 0.22 + (fine_shape - 0.5) * 0.065;
	VERTEX += NORMAL * displacement;
}

void fragment() {
	float broad_variation = cloud_fbm(cloud_local_position * 3.0 + INSTANCE_CUSTOM.xyz);
	float fine_variation = cloud_fbm(cloud_local_position * 9.0 + INSTANCE_CUSTOM.zxy * 2.0);
	float lighting_variation = 0.91 + broad_variation * 0.13 + (fine_variation - 0.5) * 0.07;
	ALBEDO = cloud_color * lighting_variation;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
