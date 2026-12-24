shader_type canvas_item;
render_mode unshaded;

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_nearest;

// 点阵固定在屏幕像素上。只透出人物实心像素，抗锯齿边缘沿用主画面。
const int BAYER[16] = int[16](
	0, 8, 2, 10,
	12, 4, 14, 6,
	3, 11, 1, 9,
	15, 7, 13, 5
);

void fragment() {
	ivec2 p = ivec2(FRAGCOORD.xy) % 4;
	if (COLOR.a < 0.99 || BAYER[p.y * 4 + p.x] >= 7) {
		discard;
	}
	// 主画面的环境投影会压暗角色。先对齐亮度，避免把阴影当作遮挡。
	vec3 surface = textureLod(scene, SCREEN_UV, 0.0).rgb;
	vec3 actor = COLOR.rgb;
	float shade = clamp(dot(surface, actor) / max(dot(actor, actor), 0.001), 0.60, 1.10);
	vec3 delta = abs(surface - actor * shade);
	if (max(max(delta.r, delta.g), delta.b) < 0.09) {
		discard;
	}
}
