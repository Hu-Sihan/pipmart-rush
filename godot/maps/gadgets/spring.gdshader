shader_type spatial;
render_mode cull_disabled;
uniform bool wall = false;
uniform float lift = 0.0;
void vertex() {
	float t = (wall ? VERTEX.y-0.435 : VERTEX.z) / 0.435;
	vec3 axis = wall ? vec3(0,0,1) : vec3(0,1,0);
	vec3 tangent = wall ? vec3(0,1,0) : vec3(0,0,1);
	float bow = 1.0 - t*t;
	VERTEX += axis * (bow * lift);
	NORMAL = normalize(NORMAL + tangent * (dot(NORMAL,axis)*2.0*t*lift/0.435));
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.47;
}