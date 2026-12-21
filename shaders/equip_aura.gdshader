shader_type spatial;
// 装備の強化・覚醒・系統の発光（部品の material_overlay に重ねる加算の膜）。見た目だけで、結果には関与しない。
// 輪郭（フレネル）を主に光らせ、面の中央は薄くする。リールの絵柄の上には載せない（筐体の石にだけ掛ける）。
render_mode blend_add, unshaded, cull_back, depth_draw_never, shadows_disabled;

uniform vec3 tint = vec3(0.6, 0.9, 1.0);      // sRGB 相当の色
uniform vec3 tint2 = vec3(1.0, 1.0, 1.0);     // 流れる帯・玉虫色の相手の色
uniform float intensity = 0.0;                // 全体の強さ（0 で見えない）
uniform float fresnel_power = 2.6;
uniform float face_glow = 0.0;                // 面の中央にも載せる量
uniform float band = 0.0;                     // 下から上へ流れる光の帯
uniform float scroll_speed = 0.35;
uniform float noise_amount = 0.0;             // ゆらぎ（炎・雷など）
uniform float noise_scale = 3.0;
uniform float iridescence = 0.0;              // 見る角度で色が変わる量
uniform float pulse = 0.0;                    // 明滅の深さ
uniform float pulse_speed = 2.0;
uniform float shell = 0.0;                    // 法線方向へ膨らませる量（オーラの膜）

varying vec3 world_pos;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	VERTEX += NORMAL * shell;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fres = pow(1.0 - ndv, fresnel_power);
	float n = noise(world_pos * noise_scale + vec3(0.0, -TIME * scroll_speed * 2.0, TIME * 0.3));
	float n2 = noise(world_pos * noise_scale * 2.3 + vec3(TIME * 0.4, -TIME * scroll_speed * 3.0, 0.0));
	float flicker = mix(1.0, 0.35 + 1.3 * n * n2 * 2.0, noise_amount);
	// 下から上へ流れる帯
	float y = world_pos.y * 1.6 - TIME * scroll_speed;
	float bands = pow(0.5 + 0.5 * sin(y * 6.2831), 6.0) * band;
	float glow = (fres + face_glow * (0.35 + 0.65 * n)) * flicker + bands * (0.25 + 0.75 * fres);
	glow *= 1.0 - pulse * (0.5 + 0.5 * sin(TIME * pulse_speed));
	// 玉虫色: 角度と位置で色相を回す
	vec3 iri = 0.5 + 0.5 * cos(6.2831 * (ndv * 1.3 + world_pos.y * 0.35 + TIME * 0.08 + vec3(0.0, 0.33, 0.67)));
	vec3 col = mix(tint, tint2, clamp(bands + n * 0.35, 0.0, 1.0));
	col = mix(col, iri, iridescence);
	col *= glow * intensity;
	// sRGB 相当で作った色をリニアへ
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));
}
