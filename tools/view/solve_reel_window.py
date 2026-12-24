"""リールの窓に 0.5＋3＋0.5 コマが同じ量ずつ見える、リールの高さ・傾き・コマの高さを求める（要 numpy）。

使い方: python3 tools/view/solve_reel_window.py [REEL_FRONT] [REEL_SCALE] [LCD_Y]
出た値を src/view3d/cabinet_3d.gd に書き、tests/reel_window_check.tscn で確かめる。
カメラは操作の画面（PLAYER_SPIN）。構図を変えたら CAMERA・PITCH_SIN・CABINET も合わせる。
"""
import sys

import numpy as np

CAMERA = (1.86, 4.4)       # 高さ、奥行き
PITCH_SIN = 0.013635       # 上を向く角度の sin
CABINET = 1.3              # 筐体の拡大率
LCD_Z, WINDOW_H, LCD_PITCH, REEL_W = .432, .420, .572, .505
DRUM_KOMA = 21


def solve(front, scale, lcd_y):
    eye = np.array(CAMERA) / CABINET
    c = np.sqrt(1 - PITCH_SIN ** 2)
    forward, up = np.array([PITCH_SIN, -c]), np.array([c, PITCH_SIN])

    def screen(y, z):
        d = np.array([y, z]) - eye
        return (d @ up) / (d @ forward)

    top, bottom = screen(lcd_y + WINDOW_H * scale, LCD_Z), screen(lcd_y - WINDOW_H * scale, LCD_Z)

    def error(v):
        axis, tilt, koma = v
        r = koma * DRUM_KOMA / (2 * np.pi)

        def at(k):     # 中段から下へ k コマの点の、窓の中での位置（0 上端 〜 1 下端）
            a = tilt - k * 2 * np.pi / DRUM_KOMA
            return (top - screen(axis + r * np.sin(a), front - r + r * np.cos(a))) / (top - bottom)
        return np.array([at(-2), at(0) - .5, at(2) - 1])

    v = np.array([lcd_y, .01, .23 * scale])
    for _ in range(30):
        e = error(v)
        jacobian = np.array([(error(v + d) - e) / 1e-6 for d in np.eye(3) * 1e-6]).T
        v = v - np.linalg.solve(jacobian, e)
    widen = (eye[1] - front) / (eye[1] - LCD_Z)
    return v, LCD_PITCH * scale * widen, REEL_W * scale * widen


if __name__ == "__main__":
    args = [float(x) for x in sys.argv[1:]] + [.350, .80, 1.288][len(sys.argv) - 1:]
    (axis, tilt, koma), pitch, width = solve(*args)
    print(f"REEL_Y {axis:.5f}  REEL_TILT {tilt:.6f}  KOMA_H {koma:.5f}  REEL_PITCH {pitch:.4f}  REEL_W {width:.3f}")
