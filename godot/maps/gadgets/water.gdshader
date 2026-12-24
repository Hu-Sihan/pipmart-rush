shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D floor_view : hint_screen_texture, filter_linear, repeat_disable;
uniform vec2 impact = vec2(0.0);
uniform float age = 2.0;
varying vec2 p;
varying float depth;
varying vec3 eye;
void vertex(){
	p = VERTEX.xz;
	depth = smoothstep(0.005,0.018,VERTEX.y);
	eye = normalize((inverse(MODELVIEW_MATRIX)*vec4(0.0,0.0,0.0,1.0)).xyz-VERTEX);
	float d = length(p-impact);
	float h = d-age*0.87;
	float wave = exp(-65.0*h*h)*sin(53.0*h)*(1.0-smoothstep(0.0,0.84,age));
	VERTEX.y += depth*(0.008*wave+0.001*sin(18.0*p.x+TIME));
}
void fragment(){
	vec2 delta = p-impact;
	float d = length(delta);
	float h = d-age*0.87;
	float ring = cos(52.0*h)*exp(-48.0*h*h)*(1.0-smoothstep(0.0,0.84,age));
	vec2 slope = vec2(cos(19.0*p.x+TIME*1.3+p.y*7.0),sin(27.0*p.y+TIME*1.8+6.0*p.x))*0.02;
	slope += delta/max(d,0.001)*ring*0.17;
	float edge = smoothstep(0.05,0.35,depth)*(1.0-smoothstep(0.37,0.83,depth));
	vec3 floor_color = textureLod(floor_view, SCREEN_UV+slope*0.027*depth,0.0).rgb;
	vec3 water = mix(floor_color*vec3(0.57,0.84,0.93),vec3(0.19,0.67,0.79),0.32+depth*0.17);
	vec2 reflection = p + slope + eye.xz*0.32;
	float window = dot(reflection,vec2(1.0,0.77));
	float shine = (1.0-smoothstep(0.0,0.02,abs(window+0.16)-0.042))+0.65*(1.0-smoothstep(0.012,0.027,abs(window+0.058)));
	float canopy = smoothstep(-0.24,0.18,-p.y+slope.y+cos(14.0*p.x+TIME*0.6)*0.03);
	water = mix(water,vec3(0.27,0.67,0.98),0.23+0.32*canopy);
	float crest = pow(max(0.0,ring),5.0)*(0.65+0.35*sin(25.0*p.x+16.0*p.y));
	float glint = smoothstep(0.28,0.82,sin(p.x*21.0+p.y*5.0+TIME*.48));
	water = mix(water,vec3(0.87,0.97,1.0),0.5*shine*depth+0.12*(1.0-eye.y)+0.12*canopy);
	float lip = smoothstep(0.6,0.83,depth)*(1.0-smoothstep(0.83,0.97,depth));
	float streak = exp(-pow(abs(9.0*(p.x+0.215)),4.0)-pow(abs(110.0*(p.y+0.095+slope.y*0.52)),2.0));
	streak += exp(-pow(abs(14.0*(p.x-0.23)),4.0)-pow(abs(146.0*(p.y-0.11+slope.y*0.42)),2.0));
	water *= 1.0-0.22*lip*(1.0-glint)-0.24*max(-ring,0.0);
	ALBEDO = mix(water,vec3(1.0),clamp(edge*(0.08+0.98*glint)+crest+streak,0.0,0.98));
	ALPHA = 0.32+0.62*smoothstep(0.0,0.26,depth);
}