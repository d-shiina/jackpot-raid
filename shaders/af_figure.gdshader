shader_type spatial;
render_mode specular_disabled, ambient_light_disabled;
// 敵の体。af_paint と同じ、手塗りの面とはっきりした段の陰。主な光はカメラの左上に置き、どの構図でも顔が陰に沈まないようにする。
// かがり火などの点光源は、その上に色として足す。
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 shade = vec3(0.33, 0.39, 0.49);
uniform vec3 key_color = vec3(0.80, 0.765, 0.71);
uniform vec3 rim_color = vec3(0.55, 0.62, 0.60);
uniform float rim = 0.35;
uniform sampler2D glow_tex : source_color, filter_linear_mipmap_anisotropic, hint_default_black;
uniform float glow = 0.0;          // 光る模様の強さ（glow_tex）。FigureLook.set_glow が決める
uniform float glow_scale = 0.8;
uniform vec3 tint = vec3(1.0);     // 色違いの敵
uniform float lift = 1.0;
uniform float inner = 0.0;         // 内側からの光（精霊の体と、攻撃の前の合図）

global uniform float figure_studio;    // 必殺技などで場面を暗くするときに下げる（BattleField3D.set_dim）

void fragment() {
	vec3 c = texture(paint, UV).rgb * tint * lift;
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 key = normalize(vec3(-0.50, 0.0, 0.62) + up * 0.62);
	float d = dot(NORMAL, key);
	float lit = smoothstep(0.12, 0.26, d) * 0.78 + smoothstep(0.66, 0.78, d) * 0.22;
	float sky = dot(NORMAL, up) * 0.5 + 0.5;
	float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float edge = smoothstep(0.64, 0.74, fres) * mix(0.3, 1.0, sky);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	EMISSION = (c * mix(shade * mix(0.80, 1.10, sky), key_color, lit) + (c + 0.08) * rim_color * edge * rim + c * inner) * figure_studio + texture(glow_tex, UV).rgb * glow * glow_scale;
}
void light() {
	float d = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * smoothstep(0.10, 0.30, d) * 0.40 / PI;
}
