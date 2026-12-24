shader_type spatial;
render_mode unshaded, fog_disabled;

void fragment() {
	vec2 p = (UV - vec2(0.5, 0.52)) * vec2(2.4, 1.0);
	float beam = smoothstep(-0.02, 0.02, sin(atan(p.y, p.x + 0.0001) * 17.0 + TIME * 0.48));
	float glow = 1.0 - smoothstep(0.0, 0.52, length(p));
	ALBEDO = mix(vec3(0.006, 0.105, 0.115), vec3(0.028, 0.62, 0.43), glow * (0.77 + 0.23 * beam));
}