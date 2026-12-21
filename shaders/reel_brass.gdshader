shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// リールの石板の間の境界と、左右の縁（真鍮）。リール本体と同じくライトは受けず、陰影は自前で付ける
// （筐体の中でも明るさが一定になるように）。
uniform vec3 brass = vec3(0.80, 0.62, 0.28);

void fragment() {
	vec3 nrm = normalize(NORMAL);
	float facing = clamp(nrm.z, 0.0, 1.0);
	// 上向きの面が明るく、正面の少し上に細いハイライトが乗る
	float shade = 0.30 + 0.70 * pow(facing, 1.4);
	float spec = pow(clamp(dot(nrm, normalize(vec3(0.0, 0.45, 0.89))), 0.0, 1.0), 36.0);
	float scratch = 0.94 + 0.06 * fract(sin(dot(floor(UV * vec2(40.0, 600.0)), vec2(12.9898, 78.233))) * 43758.5453);
	vec3 col = brass * shade * scratch + vec3(1.0, 0.93, 0.70) * spec * 0.55;
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));
}
