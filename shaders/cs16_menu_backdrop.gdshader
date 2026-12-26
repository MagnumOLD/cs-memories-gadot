shader_type canvas_item;

uniform vec4 top_tone : source_color = vec4(0.008, 0.014, 0.022, 1.0);
uniform vec4 bottom_tone : source_color = vec4(0.022, 0.034, 0.043, 1.0);
uniform vec4 accent_tone : source_color = vec4(0.055, 0.082, 0.096, 1.0);

void fragment() {
	vec2 uv = UV;
	float vertical_mix = smoothstep(0.0, 1.0, uv.y);
	vec3 color = mix(top_tone.rgb, bottom_tone.rgb, vertical_mix);

	vec2 glow_uv = (uv - vec2(0.76, 0.38)) * vec2(0.86, 1.12);
	float glow = exp(-dot(glow_uv, glow_uv) * 4.2);
	color += accent_tone.rgb * glow * 0.34;

	float right_panel = step(0.57, uv.x) * (1.0 - step(0.96, uv.x));
	color += vec3(0.012, 0.019, 0.024) * right_panel * 0.8;

	float diagonal_distance = abs(uv.x - (0.73 + (uv.y - 0.42) * 0.28));
	float diagonal_edge = 1.0 - smoothstep(0.0, 0.0028, diagonal_distance);
	color += accent_tone.rgb * diagonal_edge * 0.12;

	float horizon_edge = 1.0 - smoothstep(0.0, 0.0022, abs(uv.y - 0.72));
	color += vec3(0.028, 0.043, 0.051) * horizon_edge * 0.12;

	float left_shade = 1.0 - smoothstep(0.0, 0.58, uv.x);
	color *= 1.0 - left_shade * 0.18;

	float vignette = smoothstep(0.28, 0.92, distance(uv, vec2(0.5, 0.46)));
	color *= 1.0 - vignette * 0.34;

	float grain = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	color += (grain - 0.5) * 0.0025;

	COLOR = vec4(color, 1.0) * COLOR;
}
