// 主人公の灯り。敵や小物の質感（figure.gdshader）と同じ、カメラの左上に置いた大きな撮影用の灯り。
// どの場面・どの向きでも顔と服が黒く沈まない。場面の点光源は light() で弱く足す。

global uniform float figure_studio;    // 必殺技などで場面を暗くするときに下げる

uniform vec3 key_color = vec3(0.92, 0.89, 0.85);
uniform float lamp = 0.45;             // 場面の点光源の効き

vec3 studio_key(vec3 up) {
	return normalize(vec3(-0.50, 0.0, 0.62) + up * 0.62);
}

// 陰から明るい所までの色。shade は素材ごとの陰の色
vec3 studio(vec3 n, vec3 up, vec3 shade, float from, float to) {
	float sky = dot(n, up) * 0.5 + 0.5;
	return mix(shade * mix(0.80, 1.12, sky), key_color, smoothstep(from, to, dot(n, studio_key(up))));
}

// 顔と髪は、正面にも回り込む大きな灯りで照らす。陰は輪郭の近くへやわらかく落ちる
vec3 soft_key(vec3 up, vec3 view) {
	return normalize(studio_key(up) + view * 0.9);
}

// 重なりの影（頂点の a = 開け具合）。黒ではなく、tone の色へ沈む
vec3 nook(float open, float power, vec3 tone) {
	return mix(vec3(1.0), tone, smoothstep(0.0, 1.0, clamp((1.0 - open) * power, 0.0, 1.0)));
}
