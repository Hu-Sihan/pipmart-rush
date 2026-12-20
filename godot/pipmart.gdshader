shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// glTF COLOR_0 is linear. Compatibility renders directly to sRGB.
void vertex() {
	if (OUTPUT_IS_SRGB) {
		vec3 c = COLOR.rgb;
		COLOR.rgb = mix(12.92 * c, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85;
}
