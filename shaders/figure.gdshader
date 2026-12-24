shader_type spatial;
render_mode ambient_light_disabled;
// 主人公と敵の質感: 塗装したフィギュアのような、やわらかい陰と控えめなつや。FigureLook が標準の材質から作る。
// 主役の光は、カメラの左上に置いた大きな撮影用の灯り（studio）。どの構図でも面が黒く沈まず、色が濁らない。
// 灯火や結晶の点光源は、その上に色として足す。映り込みの景色が無いので、金属は本物の反射ではなく、濃淡の帯で見せる。

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D glow_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_black;
uniform vec3 tint = vec3(1.0);
uniform float glow = 0.0;

uniform float metal = 0.0;             // 金属の地図の効き
uniform float normal_depth = 0.55;     // 凹凸の効き。強いと、離れたときに陰が細かく割れてざらつく
uniform float lift = 1.0;              // 地の色の明るさ
uniform float saturation = 1.06;
uniform float gloss = 0.16;            // つやの強さ
uniform float rim = 0.22;              // 輪郭の内側の淡い光

uniform vec3 key_color = vec3(0.72, 0.69, 0.65);
uniform vec3 shade_color = vec3(0.17, 0.19, 0.26);
uniform float backlight = 0.55;        // 後ろの光が作る縁取り
uniform float lamp = 0.45;             // 場面の点光源の効き

global uniform float figure_studio;    // 必殺技などで場面を暗くするときに下げる（BattleField3D.set_dim）

varying float metal_here;

void fragment() {
	vec3 c = texture(tex, UV).rgb * tint;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = max(mix(vec3(l), c, saturation), vec3(0.0)) * lift;
	vec3 orm = texture(orm_tex, UV).rgb;
	metal_here = smoothstep(0.10, 0.42, orm.b * metal);
	c = mix(c, c * (0.45 + 0.75 * c), metal_here * 0.7);   // 金属は地の色を濃くして重さを出す
	float rough = mix(0.62, 0.92, orm.g);

	NORMAL_MAP = texture(normal_tex, UV).xyz;
	NORMAL_MAP_DEPTH = normal_depth;
	vec3 t = NORMAL_MAP * 2.0 - 1.0;
	t.xy *= normal_depth;
	t.z = sqrt(max(1.0 - dot(t.xy, t.xy), 0.0));
	vec3 n = normalize(TANGENT * t.x + BINORMAL * t.y + NORMAL * t.z);

	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 key = normalize(vec3(-0.50, 0.0, 0.62) + up * 0.62);
	float lit = smoothstep(-0.45, 0.95, dot(n, key));
	float sky = dot(n, up) * 0.5 + 0.5;
	vec3 light = mix(shade_color * mix(0.72, 1.15, sky), key_color, lit);

	// つや: 大きな灯りがぼんやり映る程度。粗い所ほど広く弱い
	float nh = max(dot(n, normalize(key + VIEW)), 0.0);
	float sheen = pow(nh, mix(26.0, 7.0, rough)) * gloss * (1.25 - rough);
	float fres = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	vec3 col = c * light + sheen * mix(vec3(1.0, 0.97, 0.92), c * 2.2 + 0.1, metal_here);
	col += (c * 0.7 + 0.04) * fres * rim * mix(0.45, 1.0, sky);

	// 金属: 上からの明るい帯と、すぐ下の濃い帯
	float r = dot(reflect(-VIEW, n), up);
	float band = smoothstep(0.05, 0.75, r) * 0.62 - smoothstep(0.10, -0.55, r) * 0.20;
	col += c * band * metal_here;

	ALBEDO = c;
	METALLIC = 0.0;
	ROUGHNESS = rough;
	SPECULAR = 0.0;
	EMISSION = col * figure_studio + texture(glow_tex, UV).rgb * glow;
}

void light() {
	float d = dot(NORMAL, LIGHT);
	float wrap = smoothstep(-0.35, 1.0, d);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * wrap * lamp / PI;
	// 後ろから来る光は、体の縁だけを明るく縁取る
	float behind = smoothstep(0.05, -0.75, dot(LIGHT, VIEW));
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5) * smoothstep(-0.1, 0.5, d);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * edge * behind * backlight / PI;
	float nh = max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * pow(nh, mix(26.0, 7.0, ROUGHNESS)) * max(d, 0.0) * gloss * (1.25 - ROUGHNESS) * 0.25 / PI;
}
