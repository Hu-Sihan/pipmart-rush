shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Orthographic ground decals. The same UVs work in Compatibility and Forward+.
uniform sampler2D approach : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 plaza = vec2(8.0);
uniform vec2 extent = vec2(32.0);
uniform vec4 open_roads = vec4(1.0);
uniform vec4 bays[4];
uniform vec4 kerb;
uniform float inset = 4.18;
varying vec2 at;
const vec3 WHITE = vec3(1.0,.98,.88);
const vec3 GOLD = vec3(1.0,.71,.16);

void vertex() {
	at = VERTEX.xz * extent * 2.0;
}
float stripe(float d, float w, float aa) {
	return 1.0 - smoothstep(w-aa,w+aa,abs(d));
}
float bit(float mask, int slot) {
	return float((int(mask) >> slot) & 1);
}
vec3 stalls(vec3 base, vec2 p, int side, float aa) {
	float u = abs(p.x)-1.22;
	float v = p.y-plaza[side%2==0 ? 1 : 0];
	if(v>0.0 && v<5.4) {
		if(abs(p.x)<.88 && v>.45 && v<4.0) {
			return mix(base, WHITE, stripe(mod(v-.45,.60)-.17,.16,aa));
		}
		int col = int(floor(u/3.34));
		if(col>=0 && col<32) {
			int k = col + (p.x<0.0 ? 0 : 32);
			float active_bay = bit(bays[side][k/16], k%16);
			float x = mod(u,3.34)-1.67;
			float y = v-2.78;
			float line = max(abs(x)-1.60, -y-2.19);
			float mark = stripe(line,.046,aa)*step(y,2.19);
			return mix(base,GOLD,active_bay*mark);
		}
	} else if(abs(v-14.585)<1.19 && abs(p.x)<11.08) {
		int k = int(floor((p.x+11.08)/5.54));
		float x = mod(p.x,5.54)-2.77;
		float y = v-14.585;
		float box = max(abs(x)-2.71,abs(y)-1.04);
		return mix(base,WHITE,bit(kerb[side],k)*stripe(box,.044,aa));
	}
	return base;
}
vec3 paint(vec3 ground, vec2 p, float span, bool junction, float aa) {
	float along = abs(p.x)-span;
	float distance_to_node = abs(along);
	float dir = -sign(p.x)*sign(along);
	float off = junction ? distance_to_node : -along;
	float y = p.y*dir;
	float stop = inset+1.45;
	if(off>stop) {
		float dash = stripe(mod(p.x+1.55,3.1)-1.55,.89,aa);
		float solid = 1.0-smoothstep(9.6,9.8,off);
		ground = mix(ground,GOLD,stripe(y,.068,aa)*max(solid,dash));
	}
	vec2 uv = vec2((inset+4.92-off)/6.0, .5+y/4.4);
	vec4 ink = texture(approach,clamp(uv,vec2(0.),vec2(1.)));
	return mix(ground,ink.rgb,ink.a);
}
void fragment() {
	vec2 d = abs(at)-plaza;
	int h = at.y>0.0 ? 0 : 2;
	int v = at.x>0.0 ? 1 : 3;
	float aa = clamp(max(fwidth(at.x),fwidth(at.y))*.53,.009,.24);
	vec2 centers = plaza+vec2(11.055);
	vec2 q = centers-abs(at);
	vec2 dist = abs(q)-vec2(2.2);
	bool hr = open_roads[h]>.5;
	bool vr = open_roads[v]>.5;
	if(!hr) dist.y = 100000.0;
	if(!vr) dist.x = 100000.0;
	// One rounded footprint per intersection. No coplanar road pieces.
	float bend = max(1.85-abs(dist.x-dist.y),0.0);
	float edge = min(dist.x,dist.y)-bend*bend/7.4;
	float tile = max(stripe(mod(at.x,1.0),.022,aa),stripe(mod(at.y,1.0),.022,aa));
	vec3 walk = vec3(.83,.79,.68)-vec3(.085*tile);
	vec3 ground = vec3(.44,.48,.52);
	if(max(d.x,d.y)>15.76 || (!hr && d.y>8.85) || (!vr && d.x>8.85)) ground = walk;
	if(d.x>15.85 && d.y>15.85) ground = vec3(.37,.63,.46);
	ground = stalls(ground,at*sign(at.y),h,aa);
	ground = stalls(ground,vec2(-at.y,at.x)*sign(at.x),v,aa);
	if(edge<aa) {
		vec3 lane = vec3(.295,.338,.39);
		if(dist.y<dist.x) lane = paint(lane,vec2(-at.x*sign(at.y),q.y),centers.x,vr,aa);
		else lane = paint(lane,vec2(at.y*sign(at.x),q.x),centers.y,hr,aa);
		lane = mix(lane,WHITE,stripe(edge+.108,.047,aa));
		ground = mix(lane,ground,smoothstep(-aa,aa,edge));
	}
	ALBEDO = OUTPUT_IS_SRGB ? ground : pow(ground,vec3(2.2));
	ROUGHNESS = .95;
}