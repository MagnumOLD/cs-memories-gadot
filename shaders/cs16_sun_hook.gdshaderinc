#ifdef GOLDSRC_HOOK_WORLD
// Keep half of the sky contribution already baked into GoldSrc lightmaps.
// The other half is supplied by the live DirectionalLight3D and its shadows.
uniform vec3 cs16_baked_sky_light = vec3(0.5);

vec3 goldsrc_lightmap(vec3 lm, float sun_share, vec3 world_pos) {
	return lm * pow(max(mix(vec3(1.0), cs16_baked_sky_light, sun_share), vec3(0.0)), vec3(0.55));
}

void goldsrc_surface(inout vec3 lit_srgb, inout vec3 albedo, vec3 light, float sun_share,
		vec3 world_pos, vec3 world_normal, vec3 normal_view, vec3 view) {
}
#endif

#ifdef GOLDSRC_HOOK_LIQUID
vec3 goldsrc_liquid(vec3 albedo, int liquid_type) {
	return albedo;
}
#endif

#ifdef GOLDSRC_HOOK_SKY
vec3 goldsrc_sky(vec3 color, vec3 eye_dir) {
	return color;
}
#endif
