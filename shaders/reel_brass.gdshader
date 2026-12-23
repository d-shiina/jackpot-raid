shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// リールの石板の間の境界（薄い影の溝）と、左右の縁（くすんだ真鍮）。
// リールの中で金色に光るのはマーキングの枠だけにするため、どちらも明るい金色やハイライトを使わない。
// リール本体と同じくライトは受けず、陰影は自前で付ける
// （筐体の中でも明るさが一定になるように）。
uniform vec3 brass = vec3(0.80, 0.62, 0.28);
uniform vec3 seam = vec3(0.46, 0.43, 0.38);   // 溝の色（石の影）
uniform float rim_uv = 0.04;                    // 左右の縁の幅（UV.x）

// 窓（上下の端）の外と裏側は描かない。枠を細くして、リールのまわりに戦闘を見せるため（Reel3D が毎コマ渡す）。
uniform vec3 clip_origin = vec3(0.0);
uniform vec3 clip_up = vec3(0.0, 1.0, 0.0);
uniform float clip_half = 0.0;      // 0 で切らない
varying vec3 clip_pos;
global uniform float toon_scene;

void vertex() {
	clip_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (clip_half > 0.0 && abs(dot(clip_pos - clip_origin, clip_up)) > clip_half) {
		discard;
	}
	vec3 nrm = normalize(NORMAL);
	float facing = clamp(nrm.z, 0.0, 1.0);
	// 上向きの面が明るく、正面の少し上に細いハイライトが乗る
	float shade = 0.30 + 0.70 * pow(facing, 1.4);
	shade = mix(shade, 0.52 + 0.48 * smoothstep(0.62, 0.66, facing), toon_scene);
	float spec = pow(clamp(dot(nrm, normalize(vec3(0.0, 0.45, 0.89))), 0.0, 1.0), 36.0);
	float scratch = toon_scene > 0.5 ? 1.0 : 0.94 + 0.06 * fract(sin(dot(floor(UV * vec2(40.0, 600.0)), vec2(12.9898, 78.233))) * 43758.5453);
	vec3 col = brass * shade * scratch + vec3(1.0, 0.93, 0.70) * spec * 0.12;
	if (UV.x > rim_uv + 0.001 && UV.x < 1.0 - rim_uv - 0.001) {
		col = seam * shade;   // 溝は光を返さない
	}
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));
}
