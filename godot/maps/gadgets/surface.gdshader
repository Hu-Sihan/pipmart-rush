shader_type spatial;
render_mode cull_disabled;
varying vec3 pos;
uniform bool rollers = false;

void vertex() {
	pos = VERTEX;
}

void fragment() {
	float side = abs(pos.x);
	float along = rollers ? pos.z / 0.438 : pos.z / 1.902;
	float phase = along - TIME*(rollers ? 1.8/0.438 : 3.6);
	float rib = fract(phase*4.0);
	vec3 belt = mix(vec3(0.06,0.25,0.24),vec3(0.13,0.49,0.43),smoothstep(0.025,0.14,rib));
	belt += vec3(0.05,0.09,0.08)*smoothstep(0.78,1.0,rib);
	vec2 v = vec2(side,fract(phase+0.5)-0.62);
	vec2 arrow = vec2(0.19,-0.23);
	float stroke = length((v - arrow*clamp(dot(v,arrow)/dot(arrow,arrow),0.0,1.0))*vec2(1.0,0.65));
	belt = mix(belt,vec3(1.0,0.91,0.53),1.0-smoothstep(0.035,0.053,stroke));
	ALBEDO = belt;
	ROUGHNESS = 0.44;
}
