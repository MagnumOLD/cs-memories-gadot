extends RefCounted
## Generates a warm Dust2 desert sky and soft moving clouds entirely in a Godot sky shader.

const SKY_SHADER_CODE := """
shader_type sky;

uniform float exposure = 1.0;
uniform vec3 sun_direction = vec3(0.365677, 0.866025, -0.340999);
uniform float cloud_coverage = 0.53;
uniform float cloud_scale = 2.0;
uniform float cloud_speed = 0.006;

float hash_value(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 local = fract(p);
	local = local * local * (3.0 - 2.0 * local);
	float a = hash_value(cell);
	float b = hash_value(cell + vec2(1.0, 0.0));
	float c = hash_value(cell + vec2(0.0, 1.0));
	float d = hash_value(cell + vec2(1.0, 1.0));
	return mix(mix(a, b, local.x), mix(c, d, local.x), local.y);
}

float cloud_noise(vec2 p) {
	float value = 0.0;
	float amplitude = 0.5;
	for (int octave = 0; octave < 5; octave++) {
		value += value_noise(p) * amplitude;
		p = p * 2.03 + vec2(13.7, 7.1);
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

	vec2 cloud_coordinates = vec2(atan(direction.x, direction.z), asin(clamp(direction.y, -1.0, 1.0)));
	cloud_coordinates *= vec2(cloud_scale, cloud_scale * 1.35);
	cloud_coordinates += vec2(TIME * cloud_speed, TIME * cloud_speed * 0.27);
	float cloud_density = cloud_noise(cloud_coordinates);
	float cloud_mask = smoothstep(cloud_coverage, cloud_coverage + 0.14, cloud_density);
	cloud_mask *= smoothstep(-0.04, 0.18, direction.y);

	float sun_amount = max(dot(direction, normalize(sun_direction)), 0.0);
	float sun_lighting = smoothstep(0.0, 0.9, sun_amount);
	vec3 cloud_shadow = vec3(0.48, 0.52, 0.56);
	vec3 cloud_highlight = mix(vec3(0.88, 0.86, 0.82), vec3(1.0, 0.86, 0.68), sun_lighting);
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
