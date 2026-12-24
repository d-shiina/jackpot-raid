shader_type canvas_item;
// 虹色に流れる文字（DamageTally）。真っ白で描いた所だけを虹にし、縁取りなどほかの色はそのまま残す。

uniform float speed = 0.45;
uniform float shine = 0.30;        // 文字の上側の白いつや
uniform float top = 0.6;           // 文字の上端と下端（画面の高さに対する割合）
uniform float bottom = 0.8;
uniform bool linear_canvas = false;

varying float paint;

vec3 hue(float h) { return clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0); }

void vertex() {
	paint = step(0.999, min(COLOR.r, min(COLOR.g, COLOR.b)));
}

void fragment() {
	if (paint > 0.5) {
		float y = clamp((SCREEN_UV.y - top) / max(bottom - top, 0.001), 0.0, 1.0);
		vec3 c = hue(SCREEN_UV.x * 3.0 + y * 0.30 - TIME * speed);
		c = mix(vec3(0.16), vec3(1.0), c);
		c = mix(c, vec3(1.0), shine * smoothstep(0.55, 0.0, y));
		c *= 1.0 - 0.18 * smoothstep(0.6, 1.0, y);
		COLOR.rgb = linear_canvas ? pow(c, vec3(2.2)) : c;
	}
}
