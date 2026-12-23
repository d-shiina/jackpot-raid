"""顔の比率から要の点を作るルール。

長さの単位は「目の高さの顔幅 = およそ 1.07」。アニメ顔が崩れない条件を式にしてあり、
つまみは比率だけなので、どの組み合わせでも左右対称でなめらかな頭になる。

ルールの要点
  1. 目の中心は頭の高さの約1/3。顔の部品は下に集める。
  2. 目と目の間は、目1つ分より少し広い。
  3. 正中は、額で出て、目の高さで引っこみ、鼻先で出て、あごへ引く。
  4. 正面の断面は平らな板ではない。正中から外へ行くほど後ろへ下がり、
     目尻のすぐ外で一気に側面へ回る。そのため目は外側へ約20度傾く。
  5. 鼻筋から口の上までは、正中が船の先のように折れる。丸い山にすると、のっぺりする。
  6. 頬の最大幅は鼻の高さ。そこからあご先まで、角を作らず1本の曲線で閉じる。
"""
from dataclasses import dataclass, replace

import numpy as np

from .surface import CENTER, HeadParams

# 横位置(半幅に対する割合) → 正中からの後退
FRAC = np.array([.0, .2, .4, .6, .8, .95])
BACKSET = np.array([.0, .014, .050, .100, .170, .275])


@dataclass(frozen=True)
class FaceRatios:
    """顔の比率。既定値は、頭身の低いアニメ調の中立な顔。"""
    head_height: float = 1.48   # あご先から頭頂
    width: float = .535         # 目の高さの半幅
    crown_width: float = 1.06   # 額の幅 / 目の高さの幅
    cheek_width: float = .94    # 頬の幅 / 目の高さの幅
    cheek_height: float = .35   # 頬がいちばん広い高さ
    jaw_round: float = 1.65     # 大きいほど丸いあご、小さいほどとがる
    jaw_fill: float = .7        # 小さいほど、あごの横が張る
    chin_out: float = .0        # +であご先が前へ
    face_out: float = .488      # 目の高さの正中の、前への出
    forehead_out: float = .062  # 目の高さより額が前へ出る量
    muzzle_out: float = .028    # 目の高さより口元が前へ出る量
    ridge: float = .042         # 鼻筋から口の上まで通る、正中の折れ目の高さ
    ridge_wide: float = .20     # 折れ目のすその広さ / 半幅
    mouth_in: float = .0        # +で口の周りをへこませる
    eye_depth: float = .0       # +で目の面をへこませる
    side_turn: float = 1.0      # 正面から側面への回り込みの強さ
    skull_back: float = .68     # 後頭部の張り出し
    eye_z: float = .485         # 瞳の高さ
    eye_gap: float = .335       # 目頭どうしの間
    eye_width: float = .290
    eye_height: float = .205
    eye_open: float = .46       # 瞳の中心より上に開く割合。小さいと眠そうになる
    iris: float = .66           # 瞳の幅 / 目の幅
    nose_drop: float = .160     # 瞳から鼻先まで
    mouth_drop: float = .314    # 瞳から口まで
    brow_rise: float = .290     # 瞳から眉まで

    def but(self, **kw):
        return replace(self, **kw)

    def profile(self, z):
        """高さ z での (半幅, 正中のy, 後ろのy)"""
        z = np.asarray(z, float)
        H, zc = self.head_height, self.cheek_height
        cheek = self.width * self.cheek_width
        jaw = cheek * (1 - np.clip(1 - z / zc, 0, 1) ** self.jaw_round) ** self.jaw_fill
        crown = self.width * self.crown_width
        zt = .60 * H
        k = np.clip((z - zc) / (zt - zc), 0, 1)
        up = cheek + (crown - cheek) * np.sin(k * np.pi / 2)
        cap = (1 - np.clip((z - zt) / (H - zt), 0, 1) ** 2.5) ** .5
        w = np.where(z < zc, jaw, up * cap)
        eye = -self.face_out
        zn, zm = self.eye_z - self.nose_drop, self.eye_z - self.mouth_drop
        mid = np.interp(z, [0, .03, .085, zm, zn, self.eye_z - .02, self.eye_z + .11, self.eye_z + .24, zt],
                        [-.235 - self.chin_out, -.33 - self.chin_out, -.43 - self.chin_out * .8, eye - self.muzzle_out * .6 + self.mouth_in,
                         eye - self.muzzle_out, eye, eye - self.forehead_out * .30, eye - self.forehead_out * .75,
                         eye - self.forehead_out * 1.45])
        back = np.interp(z, [.1, .22, .4, .55, .8, zt + .1], np.array([.25, .55, .90, 1., .93, .84]) * self.skull_back)
        return w, mid * cap, back * cap

    def marks(self):
        H = self.head_height
        out = [(0, CENTER[1], H), (0, -.10, .02)]
        low = [.03, .085, self.eye_z - self.mouth_drop, .255, self.cheek_height]
        for z in low + list(np.linspace(self.eye_z, .93 * H, 8)):
            w, mid, back = (float(v) for v in self.profile(z))
            # あご先へ近づくほど、断面は小さな丸になる
            k = min(1., (w / self.width) ** 1.3) * self.side_turn
            eye = np.exp(-((z - self.eye_z) / .10) ** 2) * self.eye_depth * np.array([0, .4, 1, 1, .6, .2])
            y = mid + BACKSET * k + eye
            out += list(zip(FRAC * w, y, [z] * len(FRAC)))
            side = min(y[-1] + .12 * k, -.02)
            out.append((w, side, z))
            # あごの裏も断面を閉じる。ここが空くと、下から見た輪郭に角やへこみが出る
            if z > .05:
                for a in (35, 65, 90):
                    s, c = np.sin(np.radians(a)), np.cos(np.radians(a))
                    out.append((w * c, side + (back - side) * s, z))
        return tuple(tuple(float(v) for v in q) for q in out)

    def params(self, **kw):
        """表情や線の太さなど、比率でないつまみは kw で渡す。"""
        e0, e1 = self.eye_gap / 2, self.eye_gap / 2 + self.eye_width
        top = self.eye_z + self.eye_height * self.eye_open
        d = dict(marks=self.marks(), smooth=1e-2, eye_in=e0, eye_out=e1, eye_top=top, eye_h=self.eye_height + .012,
                 iris_w=self.eye_width * self.iris / 2, iris_h=self.eye_height * .58, iris_x=.40, iris_z=self.eye_z,
                 nose_z=self.eye_z - self.nose_drop, ridge=self.ridge, ridge_w=self.ridge_wide * self.width,
                 ridge_top=self.eye_z, ridge_low=self.eye_z - self.mouth_drop, mouth_z=self.eye_z - self.mouth_drop, brow_z=self.eye_z + self.brow_rise)
        return HeadParams(**{**d, **kw})
