extends RefCounted
## Generates a warm Dust2 desert sky and soft moving clouds entirely in a Godot sky shader.

const SKY_SHADER_CODE := """
shader_type sky;

uniform float exposure = 1.0;
uniform vec3 sun_direction = vec3(0.365677, 0.866025, -0.340999);
uniform float cloud_coverage = 0.47;
uniform float cloud_scale = 3.5;
uniform float cloud_speed = 0.006;

float hash_value(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float value_noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 local = fract(p);
	local = local * local * (3.0 - 2.0 * local);
	float n000 = hash_value(cell);
	float n100 = hash_value(cell + vec3(1.0, 0.0, 0.0));
	float n010 = hash_value(cell + vec3(0.0, 1.0, 0.0));
	float n110 = hash_value(cell + vec3(1.0, 1.0, 0.0));
	float n001 = hash_value(cell + vec3(0.0, 0.0, 1.0));
	float n101 = hash_value(cell + vec3(1.0, 0.0, 1.0));
	float n011 = hash_value(cell + vec3(0.0, 1.0, 1.0));
	float n111 = hash_value(cell + vec3(1.0, 1.0, 1.0));
	float z0 = mix(mix(n000, n100, local.x), mix(n010, n110, local.x), local.y);
	float z1 = mix(mix(n001, n101, local.x), mix(n011, n111, local.x), local.y);
	return mix(z0, z1, local.z);
}

float cloud_noise(vec3 p) {
	float value = 0.0;
	float amplitude = 0.5;
	for (int octave = 0; octave < 5; octave++) {
		value += value_noise(p) * amplitude;
		p = p * 2.03 + vec3(13.7, 7.1, 3.3);
		amplitude *= 0.5;
	}
	return value;
}

void sky() {
	vec3 direction = normalize(EYEDIR);
	float height = clamp(direction.y, -0.08, 1.0);
	float upper_sky = smoothstep(-0.08, 0.78, height);
	vec3 sky_color = mix(
		vec3(0.86, 0.65, 0.46),
		vec3(0.23, 0.48, 0.72),
		upper_sky
	);
	float horizon_glow = exp(-abs(height) * 5.0);
	sky_color = mix(sky_color, vec3(0.98, 0.73, 0.49), horizon_glow * 0.32);

	vec3 cloud_coordinates = direction * cloud_scale;
	cloud_coordinates += vec3(TIME * cloud_speed, TIME * cloud_speed * 0.08, TIME * cloud_speed * 0.3);
	float cloud_density = cloud_noise(cloud_coordinates);
	float cloud_mask = smoothstep(cloud_coverage, cloud_coverage + 0.12, cloud_density);
	cloud_mask *= smoothstep(-0.04, 0.18, direction.y);

	float sun_amount = max(dot(direction, normalize(sun_direction)), 0.0);
	float sun_lighting = smoothstep(0.0, 0.9, sun_amount);
	vec3 cloud_shadow = vec3(0.43, 0.50, 0.58);
	vec3 cloud_highlight = mix(vec3(0.91, 0.91, 0.89), vec3(1.0, 0.88, 0.73), sun_lighting);
	vec3 cloud_color = mix(cloud_shadow, cloud_highlight, 0.68 + sun_lighting * 0.32);
	sky_color = mix(sky_color, cloud_color, cloud_mask * 0.88);

	float sun_disc = smoothstep(0.99994, 0.999992, sun_amount);
	float sun_halo = pow(sun_amount, 30.0) * 0.18;
	sky_color += vec3(1.0, 0.67, 0.38) * sun_halo;
	sky_color = mix(sky_color, vec3(1.0, 0.91, 0.73), sun_disc);
	COLOR = sky_color * exposure;
}
"""


static func create_sky(exposure: float = 1.0) -> Sky:
	var shader := Shader.new()
	shader.code = SKY_SHADER_CODE
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("exposure", exposure)
	material.set_shader_parameter("sun_direction", Vector3(0.365677, 0.866025, -0.340999))
	material.set_shader_parameter("cloud_coverage", 0.53)
	material.set_shader_parameter("cloud_scale", 2.0)
	material.set_shader_parameter("cloud_speed", 0.006)

	var sky := Sky.new()
	sky.sky_material = material
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	return sky
