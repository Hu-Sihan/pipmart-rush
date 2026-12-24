shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D under_ice : hint_screen_texture, repeat_disable, filter_linear;
uniform float clarity : hint_range(0.0,1.0) = 0.46;
uniform float gloss : hint_range(0.0,1.0) = 0.72;
varying vec2 pos;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
}

void fragment() {
	vec3 eye = normalize(mat3(INV_VIEW_MATRIX)*VIEW);
	vec2 grain = vec2(sin(dot(pos,vec2(3.6,5.2))),cos(dot(pos,vec2(5.5,-2.3))));
	vec2 ripple = grain*0.011 + 0.0007*sin(pos.yx*53.0+grain*2.0);
	vec3 n = normalize(vec3(ripple.x,1.0,ripple.y));
	NORMAL = normalize(mat3(VIEW_MATRIX)*n);
	float fresnel = pow(1.0-clamp(dot(eye,n),0.0,1.0),3.0);
	// 折射方向随视线改变，透出下方地砖和封在冰里的气泡。
	vec2 slope = (mat3(VIEW_MATRIX)*(n-0.72*eye)).xy;
	vec2 offset = vec2(slope.x,-slope.y)*0.025;
	vec2 span = max(vec2(length(dFdx(pos)),length(dFdy(pos))),vec2(0.0001));
	vec3 below = textureLod(under_ice,SCREEN_UV+offset/(span*VIEWPORT_SIZE),0.0).rgb;
	vec3 ray = reflect(-eye,n);
	vec2 sky = pos + ray.xz*2.7;
	vec2 pane = mat2(vec2(0.82,0.57),vec2(-0.57,0.82))*sky;
	vec2 uv = fract(pane/vec2(3.5,4.7))-0.5;
	float width = 0.095 * (1.0-smoothstep(0.17,0.45,abs(uv.y)));
	float shine = (1.0-smoothstep(0.0,0.04,abs(uv.x)-width))*smoothstep(0.0,0.35,0.46-abs(uv.y));
	shine *= 0.66+0.34*smoothstep(0.001,0.01,abs(uv.x+0.04));
	float frost = smoothstep(0.15,1.0,grain.x*grain.y+0.18*sin(pos.y*23.0+pos.x*8.0));
	vec3 core = mix(vec3(0.37,0.70,0.94),vec3(0.78,0.97,1.0),0.21+0.58*frost);
	vec3 transmitted = mix(core,below*vec3(0.72,0.87,1.0),clarity);
	float fleck = smoothstep(0.72,0.99,min(below.b,below.r));
	transmitted = mix(transmitted,vec3(0.93,0.996,1.0),fleck*0.43);
	ALBEDO = transmitted*0.50;
	EMISSION = transmitted*0.66 + vec3(0.82,0.96,1.0)*(0.1+0.28*shine*gloss+0.40*fresnel);
	float glint = pow(max(0.0,sin(dot(pos,vec2(17.0,9.0))+TIME*1.2)),18.0);
	EMISSION += vec3(0.09,0.13,0.15)*glint*frost*shine;
	ROUGHNESS = mix(0.42,0.11,gloss)+frost*0.17;
	SPECULAR = 0.42;
	ALPHA = 0.98;
}