shader_type spatial;
render_mode unshaded, blend_mul, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// 画面全体の輪郭線（アニメ調、D-072）。奥行きの折れ目を探して、背景・小物・筐体・敵の縁に墨の線を乗せる。
// 半透明の演出より先に描くので、光や粒の上には線が出ない。

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
global uniform float toon_scene;
uniform vec3 ink = vec3(0.045, 0.05, 0.09);
uniform float width = 1.6;       // 画面の高さ 1080 のときの太さ（画素）
uniform float crease = 0.0011;    // 折れ目とみなす奥行きのずれ（距離に対する比）
uniform float far = 34.0;         // これより遠くでは消える（メートル）
uniform float strength = 0.92;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

float dist_at(vec2 uv, mat4 inv) {
	float d = texture(depth_tex, uv).r;
	vec4 p = inv * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -p.z / p.w;
}

void fragment() {
	vec2 px = width * vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) / 1080.0;
	float c = 1.0 / max(dist_at(SCREEN_UV, INV_PROJECTION_MATRIX), 1e-3);
	// 平らな面では、距離の逆数が画面の上で直線になる。両隣の平均とのずれが、折れ目と段差
	float h = 1.0 / dist_at(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX) + 1.0 / dist_at(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX) - 2.0 * c;
	float v = 1.0 / dist_at(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX) + 1.0 / dist_at(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX) - 2.0 * c;
	// 手前の側だけに引く（線が太く二重にならない）
	float bend = max(-h, -v) / c;
	float line = smoothstep(crease, crease * 3.0, bend) * mix(0.72, 1.0, smoothstep(0.01, 0.03, bend));
	line *= smoothstep(far, far * 0.35, 1.0 / c) * strength * toon_scene;
	ALBEDO = mix(vec3(1.0), ink, line);
}
