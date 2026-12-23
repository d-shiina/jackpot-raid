// 画面全体に重ねる 2D の演出を、リールが回っている間だけ、リールと枠の上から抜く（目押しの邪魔をしない。D-079）。
// 値は SlotStage3D が毎コマ入れる（ReelCutout）。止まっているときと、リールが見えていない画面では抜かない。

global uniform vec4 reel_cutout;   // 左上と右下（画面に対する割合）。大きさが 0 なら抜かない

// リールの外なら 1、上なら 0。
float outside_reels(vec2 uv) {
	vec2 half_size = (reel_cutout.zw - reel_cutout.xy) * 0.5;
	if (half_size.x <= 0.0 || half_size.y <= 0.0) {
		return 1.0;
	}
	vec2 d = abs(uv - (reel_cutout.xy + reel_cutout.zw) * 0.5) - half_size;
	return smoothstep(-0.0008, 0.0008, max(d.x, d.y));
}
