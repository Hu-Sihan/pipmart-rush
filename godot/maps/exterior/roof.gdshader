shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
varying vec2 deck;

void vertex() {
	deck = VERTEX.xz;
}
void fragment() {
	vec2 panel = deck/vec2(.52,2.6);
	vec2 d = abs(fract(panel+.5)-.5);
	vec2 aa = min(fwidth(panel)*.55,vec2(.15));
	vec2 seam = 1.0-smoothstep(vec2(.024,.006)-aa,vec2(.024,.006)+aa,d);
	vec3 zinc = mix(vec3(.83,.89,.88),vec3(.65,.75,.76),max(seam.x,seam.y));
	ALBEDO = OUTPUT_IS_SRGB ? zinc : pow(zinc,vec3(2.2));
	ROUGHNESS = .82;
}