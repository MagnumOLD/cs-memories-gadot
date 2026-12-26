shader_type canvas_item;

uniform vec4 top_tone : source_color = vec4(0.010, 0.020, 0.055, 1.0);
uniform vec4 bottom_tone : source_color = vec4(0.025, 0.045, 0.085, 1.0);
uniform vec4 blue_tone : source_color = vec4(0.055, 0.105, 0.190, 1.0);
uniform vec4 gold_tone : source_color = vec4(0.78, 0.62, 0.24, 1.0);

void fragment() {
	vec2 uv = UV;
	float vertical_mix = smoothstep(0.0, 1.0, uv.y);
	vec3 color = mix(top_tone.rgb, bottom_tone.rgb, vertical_mix);

	vec2 focal = (uv - vec2(0.77, 0.43)) * vec2(0.82, 1.08);
	float blue_glow = exp(-dot(focal, focal) * 3.2);
	color += blue_tone.rgb * blue_glow * 0.72;

	float right_panel = smoothstep(0.54, 0.60, uv.x) * (1.0 - smoothstep(0.94, 0.99, uv.x));
	color += blue_tone.rgb * right_panel * 0.20;

	// Restrained diagonal bands recall the original CS title-screen artwork.
	float diagonal_a = abs(uv.x - (0.72 + (uv.y - 0.40) * 0.34));
	float diagonal_b = abs(uv.x - (0.82 + (uv.y - 0.40) * 0.34));
	float diagonal_line_a = 1.0 - smoothstep(0.0012, 0.0040, diagonal_a);
	float diagonal_line_b = 1.0 - smoothstep(0.0012, 0.0040, diagonal_b);
	color += gold_tone.rgb * (diagonal_line_a * 0.13 + diagonal_line_b * 0.055);

	// Thin horizontal gold traces add the characteristic blue-and-gold rhythm.
	float scan_a = 1.0 - smoothstep(0.0010, 0.0030, abs(uv.y - 0.34));
	float scan_b = 1.0 - smoothstep(0.0010, 0.0030, abs(uv.y - 0.37));
	float scan_c = 1.0 - smoothstep(0.0010, 0.0030, abs(uv.y - 0.40));
	float scan_mask = smoothstep(0.06, 0.24, uv.x) * (1.0 - smoothstep(0.94, 1.0, uv.x));
	color += gold_tone.rgb * (scan_a * 0.11 + scan_b * 0.065 + scan_c * 0.035) * scan_mask;

	float horizon_edge = 1.0 - smoothstep(0.0, 0.0025, abs(uv.y - 0.72));
	color += blue_tone.rgb * horizon_edge * 0.24;

	float left_shade = 1.0 - smoothstep(0.0, 0.62, uv.x);
	color *= 1.0 - left_shade * 0.16;

	float vignette = smoothstep(0.25, 0.95, distance(uv, vec2(0.52, 0.46)));
	color *= 1.0 - vignette * 0.24;

	float grain = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	color += (grain - 0.5) * 0.0020;

	COLOR = vec4(color, 1.0) * COLOR;
}
