shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// 古代文字（glyph_sheet）。金属の輪・欠片の芯・真覚醒の祭壇で共通。sweep で左から右へ順に灯る。

uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;
uniform vec3 color = vec3(1.0, 0.82, 0.42);
uniform float amount = 1.0;
uniform float sweep = 1.0;          // 0..1。1 で全部灯る
uniform float sweep_half = 0.0;     // 並びの半分の幅（m）。0 で無効
uniform float shimmer = 0.25;

varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float a = texture(sheet, UV).a;
	float on = 1.0;
	if (sweep_half > 0.0) {
		float d = abs(at.x) / sweep_half;
		on = smoothstep(d - 0.02, d + 0.06, sweep * 1.1);
		on *= 1.0 + 1.5 * smoothstep(0.12, 0.0, abs(sweep * 1.1 - d)) * step(sweep, 0.999);
	}
	float s = 1.0 - shimmer * (0.5 + 0.5 * sin(TIME * 2.1 + floor(at.x * 9.0) * 1.7 + at.z * 20.0));
	ALBEDO = pow(clamp(color * a * amount * on * s, 0.0, 1.4), vec3(2.2));
}
