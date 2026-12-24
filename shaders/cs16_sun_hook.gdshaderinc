#ifdef GOLDSRC_HOOK_WORLD
// The v0.4.0 BSP importer bakes sky and direct-sun contribution into style 0.
// Keep half of that baked sky term as ambient fill and let DirectionalLight3D
// provide the other half with live shadows.
uniform vec3 cs16_baked_sky_light = vec3(0.5);

vec3 goldsrc_lightmap(vec3 lm, float sun_share, vec3 world_pos) {
	float sky_share := clamp(sun_share, 0.0, 1.0);
	vec3 retained_sky := mix(vec3(1.0), cs16_baked_sky_light, sky_share);
	return lm * pow(max(retained_sky, vec3(0.0)), vec3(0.55));
}

void goldsrc_surface(inout vec3 lit_srgb, inout vec3 albedo, vec3 light,
		float sun_share, vec3 world_pos, vec3 world_normal,
		vec3 normal_view, vec3 view) {
	// No extra surface treatment; the hook only separates baked sky from live sun.
}
#endif
