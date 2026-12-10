// Per-instance and vertex colours in PixDog are authored as sRGB hex values.
// Forward+ and Mobile light in linear space, so convert them there; the GL
// Compatibility fallback already treats them as sRGB.
vec3 authored_color(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
#endif
}
