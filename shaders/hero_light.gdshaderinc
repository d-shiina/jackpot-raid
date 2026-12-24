// 主人公の灯り。敵や小物の質感（figure.gdshader）と同じ、カメラの左上に置いた大きな撮影用の灯り。
// どの場面・どの向きでも顔と服が黒く沈まない。場面の点光源は light() で弱く足す。

global uniform float figure_studio;    // 必殺技などで場面を暗くするときに下げる

uniform vec3 key_color = vec3(0.80, 0.765, 0.71);
uniform float band = 0.9;              // 陰の境目の、はっきりした度合い（0 = やわらかい）。敵と背景の塗りに合わせる
uniform float lamp = 0.36;             // 場面の点光源の効き

vec3 studio_key(vec3 up) {
	return normalize(vec3(-0.50, 0.0, 0.62) + up * 0.62);
}

// 光の当たり具合。band が大きいほど、陰・ふつう・明るい所の 3 段に分かれる
float steps(float d, float from, float to) {
	float soft = smoothstep(from, to, d);
	float a = mix(from, to, 0.38);
	float hard = 0.10 + smoothstep(a, a + 0.13, d) * 0.68 + smoothstep(0.66, 0.78, d) * 0.22;
	return mix(soft, hard, band);
}

// 陰から明るい所までの色。shade は素材ごとの陰の色
vec3 studio(vec3 n, vec3 up, vec3 shade, float from, float to) {
	float sky = dot(n, up) * 0.5 + 0.5;
	return mix(shade * mix(0.80, 1.12, sky), key_color, steps(dot(n, studio_key(up)), from, to));
}

// 顔と髪は、正面にも回り込む大きな灯りで照らす。陰は輪郭の近くへやわらかく落ちる
vec3 soft_key(vec3 up, vec3 view) {
	return normalize(studio_key(up) + view * 0.9);
}

// 輪郭の内側の、冷たい縁の光。敵（af_figure.gdshader）と同じ形と色
vec3 rim_light(vec3 c, vec3 n, vec3 view, vec3 up, float power) {
	float sky = dot(n, up) * 0.5 + 0.5;
	float edge = smoothstep(0.64, 0.74, 1.0 - clamp(dot(n, view), 0.0, 1.0)) * mix(0.3, 1.0, sky);
	return (c + 0.08) * vec3(0.55, 0.62, 0.60) * edge * power;
}

// 重なりの影（頂点の a = 開け具合）。黒ではなく、tone の色へ沈む
vec3 nook(float open, float power, vec3 tone) {
	return mix(vec3(1.0), tone, smoothstep(0.0, 1.0, clamp((1.0 - open) * power, 0.0, 1.0)));
}
