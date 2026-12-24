"""髪と顔がひと続きの人型モデルから、髪を切り離して少し浮かせる（build_character.py が間引く前に呼ぶ）。

1. 色と形（出っ張り・くぼみの折れ目）で、面を髪とそれ以外に分ける。前髪の横や裏に塗られた肌の色も髪に含める。
2. 髪の下に隠れていた額と頭皮を、まわりの肌となめらかにつながる面で作り足す。
3. 髪に裏側を付けて閉じ、頭から離す向きへ浮かせる。
4. テクスチャの境目のにじみ（髪に付いた肌の色、肌に付いた髪の色）を塗り直す。
5. 顔に貼られた余分なもの（絆創膏）を、まわりとつながるなめらかな面に置き換える（PLASTER）。
6. 目とまゆのまわりの凹凸をならし、顔の正面を継ぎ目のない専用の画像に焼き直して、目とまゆをアニメ調に描く（draw_face.py）。
7. 髪に毛束の溝の線とつやの帯を描き、法線をならして、アニメ調の陰が細かく割れないようにする。
口・耳の形と頂点は動かさない。顔を細かく残す量は DETAIL（build_character.py の間引きが使う）。
"""
import bpy
import numpy as np
import scipy.sparse as sp
from numpy.polynomial.legendre import legvander2d
import draw_face
from PIL import Image, ImageDraw
from scipy import ndimage
from scipy.sparse.csgraph import connected_components
from scipy.sparse.linalg import cg, spsolve
from scipy.spatial import cKDTree

FACE = "face"   # 顔の正面の材質の名前
SKIN = "skin_under_hair"   # 作り足した額の材質の名前


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


class Hair:
    """c: 部位の寸法。low = 髪の下端の高さ、fit = 額の面を当てはめる高さ（中心, 幅の半分）、brow = 額の下端、cheek = こめかみの下端、top = 額の上端、wide = 額とこめかみの左右（度）、eyes = 目のある範囲（度）、center = 頭の中心、lift = 浮かせる量、under = 額の側で髪の下の面を作る奥行き、sink = 髪の下の面を内側へ沈める範囲（縁からの距離）、layer = 顔の画像で手前とみなす厚み。"""

    def __init__(self, o, kind):
        self.kind, self.c = kind, HAIR[kind]
        self.o = o
        c = self.c
        me = o.data
        nv, nf = len(me.vertices), len(me.polygons)
        self.P = np.empty(nv * 3, np.float32)
        me.vertices.foreach_get("co", self.P)
        self.P = self.P.reshape(-1, 3).astype(float)
        self.F = np.empty(nf * 3, np.int32)
        me.loops.foreach_get("vertex_index", self.F)
        self.F = self.F.reshape(-1, 3)
        self.UV = np.empty(nf * 6, np.float32)
        me.uv_layers.active.data.foreach_get("uv", self.UV)
        self.UV = self.UV.reshape(-1, 3, 2)
        self.image = [i for i in bpy.data.images if "basecolor" in i.name][0]
        w, h = self.image.size
        px = np.empty(w * h * 4, np.float32)
        self.image.pixels.foreach_get(px)
        self.px = px.reshape(h, w, 4)
        uv = self.UV.mean(1) % 1
        self.col = self.px[(uv[:, 1] * h).astype(int).clip(0, h - 1), (uv[:, 0] * w).astype(int).clip(0, w - 1), :3].astype(float)
        self.C = self.P[self.F].mean(1)
        n = np.cross(self.P[self.F[:, 1]] - self.P[self.F[:, 0]], self.P[self.F[:, 2]] - self.P[self.F[:, 0]])
        self.A = np.linalg.norm(n, axis=1)
        self.N = n / np.maximum(self.A, 1e-12)[:, None]

    def run(self):
        self.link()
        self.plaster()
        self.split()
        self.flatten()
        self.shape()
        self.paint()
        self.rebuild()

    def link(self):
        """面どうしのつながり。"""
        F, n = self.F, len(self.F)
        e = np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1)
        f = np.tile(np.arange(n), 3)
        k = e[:, 0].astype(np.int64) * (1 << 32) + e[:, 1]
        o = np.argsort(k, kind="stable")
        k, f, e = k[o], f[o], e[o]
        m = np.nonzero(k[1:] == k[:-1])[0]
        self.e, self.fa, self.fb = e[m], f[m], f[m + 1]
        g = sp.coo_matrix((np.ones(len(m), np.float32), (self.fa, self.fb)), (n, n)).tocsr()
        self.G = g + g.T

    def biggest(self, mask):
        k = np.nonzero(mask)[0]
        _, lab = connected_components(self.G[k][:, k], directed=False)
        r = np.zeros(len(mask), bool)
        r[k[lab == np.bincount(lab).argmax()]] = True
        return r

    def grow(self, mask, rings):
        for _ in range(rings):
            mask = mask | (self.G @ mask.astype(np.float32) > 0)
        return mask

    def plaster(self):
        """鼻筋の絆創膏を取り、まわりの面をなめらかに延ばしてつなぐ。色は、作り足す額と同じ仕組みで塗る。"""
        P, F = self.P, self.F
        self.patch = np.zeros(len(F), bool)
        if "plaster" not in self.c:
            return
        inside = self.c["plaster"](P) & (P[:, 1] < self.c["ear"])
        self.patch = inside[F].any(1)
        nv = len(P)
        E = np.unique(self.e, axis=0)
        g = sp.coo_matrix((np.ones(len(E)), (E[:, 0], E[:, 1])), (nv, nv)).tocsr()
        g = g + g.T
        near = inside.copy()
        for _ in range(3):
            near |= g @ near.astype(float) > 0
        k = np.nonzero(near)[0]
        lk = g[k][:, k]
        L = sp.diags(1 / np.maximum(np.asarray(lk.sum(1)).ravel(), 1)) @ lk - sp.identity(len(k))
        K = (L.T @ L).tocsr()
        fr = inside[k]
        P[k[fr]] = spsolve(K[fr][:, fr].tocsc(), -(K[fr][:, ~fr] @ P[k[~fr]]))
        print("絆創膏の頂点", fr.sum())

    def split(self):
        c, C, N, col = self.c, self.C, self.N, self.col
        z = C[:, 2]
        brown, skin = c["is_hair"](col), c["is_skin"](col)
        # 額とこめかみの面を、頭の軸からの距離 = 多項式(向き, 高さ) で当てはめる。前髪に塗られた肌の色は、出っ張りとして外していく
        lon, R = np.degrees(np.arctan2(C[:, 0], -C[:, 1])), np.hypot(C[:, 0], C[:, 1])
        facing = (N[:, :2] * C[:, :2]).sum(1) / np.maximum(R, 1e-6)
        front = (abs(lon) < c["wide"]) & (z > np.where(abs(lon) < c["eyes"], c["brow"], c["cheek"])) & (z < c["top"]) & (R > .08)
        s = fr = skin & front & (facing > .6)
        B = legvander2d(lon[front] / 80, (z[front] - c["fit"][0]) / c["fit"][1], [6, 3])
        for i in range(16):
            t, w = s[front], self.A[s] ** .5
            calm = np.eye(B.shape[1]) * (self.A[s].sum() * 1e-5) ** .5
            k = np.linalg.lstsq(np.vstack([B[t] * w[:, None], calm]), np.concatenate([R[s] * w, np.zeros(len(calm))]), rcond=None)[0]
            h = np.full(len(C), 9.0)
            h[front] = R[front] - B @ k
            s = fr & (abs(h) < max(.005 * .75 ** i, .0009))
        hair0 = self.biggest(brown & (z > c["low"]))
        near = self.grow(hair0, 14)
        flat = front & (abs(h) < .0012) & (facing > .75)   # 額の面に乗っているなら、色が茶でも肌
        seed_skin = (~near & ~hair0) | flat
        seed_skin |= skin & ~front & (facing > .3) & ~self.grow(~skin, 3)
        if "tip" in c:   # 目のあいだへ垂れた毛先には肌の色が塗られているので、色では決めず折れ目にまかせる
            seed_skin &= ~((abs(lon) < 16) & (z > c["tip"][0] - .025) & (z < c["brow"]) & self.grow(hair0, 8))
        seed_hair = hair0 & ~self.grow(~hair0, 2) & ~front
        seed_hair |= front & near & ((h > .0022) | (facing < -.2)) & (h > .0004)
        seed_hair &= ~seed_skin
        # 残りは、くぼんだ折れ目で分かれやすい重みを付けて、近いほうへ割り当てる
        a, b = self.fa, self.fb
        d = C[b] - C[a]
        ang = np.arccos(np.clip((N[a] * N[b]).sum(1), -1, 1))
        w = np.linalg.norm(self.P[self.e[:, 1]] - self.P[self.e[:, 0]], axis=1) / (np.linalg.norm(d, axis=1) + 1e-9)
        w = np.clip(w * np.where(((N[b] - N[a]) * d).sum(1) < 0, np.exp(-(ang / .18) ** 2) + 1e-4, 1.0), 1e-5, 20)
        n = len(C)
        W = sp.coo_matrix((w, (a, b)), (n, n)).tocsr()
        W = W + W.T
        L = sp.diags(np.asarray(W.sum(1)).ravel()) - W
        u = seed_hair.astype(float)
        i = np.nonzero(near & ~seed_hair & ~seed_skin)[0]
        M = L[i][:, i].tocsr()
        u[i], bad = cg(M, -(L[i] @ u), x0=hair0[i].astype(float), rtol=1e-6, maxiter=4000, M=sp.diags(1 / M.diagonal()))
        assert bad == 0
        self.hair = ~self.biggest(~self.biggest(u > .5))
        # 頂点ごとの、額の面からの高さ（髪を切る線に使う。額の範囲の端では切らない）
        P = self.P
        vl, vr = np.degrees(np.arctan2(P[:, 0], -P[:, 1])), np.hypot(P[:, 0], P[:, 1])
        fade = (1 - smooth(c["wide"] - 9, c["wide"], abs(vl))) * smooth(c["cheek"] - .004, c["cheek"] + .006, P[:, 2]) * (1 - smooth(c["top"] - .015, c["top"], P[:, 2]))
        if "tip" in c:   # 眉より下へ垂れた前髪は、目のあいだでは切りそろえない（額の面が当てはまらない）
            fade *= np.where(abs(vl) < c["eyes"], smooth(*c["tip"], P[:, 2]), 1)
        self.q = np.full(len(P), 9.0)
        i = np.nonzero((fade > 0) & (P[:, 1] < c["ear"]))[0]
        self.q[i] = vr[i] - legvander2d(vl[i] / 80, (P[i, 2] - c["fit"][0]) / c["fit"][1], [6, 3]) @ k - c["trim"] * fade[i]
        self.q[i[fade[i] < .02]] = 9.0
        self.brown, self.skin, self.front = brown, skin, front
        # 眉・まつ毛・目（まとまった、肌でない面）は触らない。残りの小さな暗い面は、肌に付いた髪の色
        dark = ~self.hair & ~skin & (z > c["low"])
        k = np.nonzero(dark)[0]
        _, lab = connected_components(self.G[k][:, k], directed=False)
        size = np.bincount(lab)
        self.smear = np.zeros(n, bool)
        self.smear[k[size[lab] < c["feature"]]] = True
        self.feature = dark & ~self.smear
        print("髪の面", self.hair.sum(), "うち肌の色が塗られていた面", (self.hair & skin).sum())

    def flatten(self):
        """目とまゆの凹凸をならし、なめらかな顔の面にする（目は絵として描く。draw_face.py）。"""
        P, F, c = self.P, self.F, self.c
        lon, z = abs(np.degrees(np.arctan2(P[:, 0], -P[:, 1]))), P[:, 2]
        a, b, z0, z1 = c["flat"]
        inside = (lon > a) & (lon < b) & (z > z0) & (z < z1) & (P[:, 1] < -.03)
        inside[F[self.hair]] = False
        nv = len(P)
        E = np.unique(self.e, axis=0)
        g = sp.coo_matrix((np.ones(len(E)), (E[:, 0], E[:, 1])), (nv, nv)).tocsr()
        g = g + g.T
        near = inside.copy()
        for _ in range(3):
            near |= g @ near.astype(float) > 0
        k = np.nonzero(near)[0]
        lk = g[k][:, k]
        L = sp.diags(1 / np.maximum(np.asarray(lk.sum(1)).ravel(), 1)) @ lk - sp.identity(len(k))
        K = (L.T @ L).tocsr()
        fr = inside[k]
        P[k[fr]] = spsolve(K[fr][:, fr].tocsc(), -(K[fr][:, ~fr] @ P[k[~fr]]))
        print("ならした目のまわりの頂点", fr.sum())

    def shape(self):
        P, F, c = self.P, self.F, self.c
        nv = len(P)
        in_hair, in_skin = np.zeros(nv, bool), np.zeros(nv, bool)
        in_hair[F[self.hair]] = True
        in_skin[F[~self.hair]] = True
        rim = in_hair & in_skin
        E = np.unique(self.e, axis=0)
        g = sp.coo_matrix((np.ones(len(E)), (E[:, 0], E[:, 1])), (nv, nv)).tocsr()
        g = g + g.T
        deg = np.asarray(g.sum(1)).ravel()
        L = sp.diags(1 / np.maximum(deg, 1)) @ g - sp.identity(nv)
        # 髪の下の面: 境目のまわりも少しだけならして、折れ目の丸みを消す
        keep = np.zeros(nv, bool)
        keep[F[self.feature]] = True
        soft = rim.copy()
        for _ in range(c["soften"]):
            soft |= g @ soft.astype(float) > 0
        soft &= self.near_forehead(P) & ~keep
        free = np.nonzero((in_hair & ~rim) | soft)[0]
        # 境目からの距離（髪の内側、辺の長さで測る）
        self.dist = self.distance(g, E, rim, in_hair)
        K = (L.T @ L).tocsr()
        S = P.copy()
        S[free] = 0
        S[free] = spsolve(K[free][:, free].tocsc(), -(K[free] @ S))
        o = P - c["center"]
        o /= np.linalg.norm(o, axis=1)[:, None]
        S -= o * (.012 * smooth(*c["sink"], self.dist) * in_hair)[:, None]   # 奥は髪の溝より内側へ
        self.S = S
        self.trim()
        # 作り足す面と、まわりの肌の色: 境目から離れたきれいな肌の色を、なめらかに広げる
        ring = self.hair.copy()
        ring = self.grow(ring, c["repaint"]) & ~self.hair & ~self.feature & (self.C[:, 1] < c["ear"])
        self.ring = ring | (self.grow(self.smear & self.front, 5) & self.front & ~self.hair) | (self.grow(self.patch, 4) & ~self.grow(~self.skin & ~self.patch, 2))
        w, h = self.image.size
        vc = np.zeros((nv, 3))
        vc[F.ravel()] = np.repeat(self.col, 3, 0)
        redo = in_hair.copy()
        redo[F[self.ring]] = True
        clean = np.zeros(nv, bool)
        clean[F[self.skin & ~self.ring & ~self.hair]] = True
        k = np.nonzero(redo | (~clean & self.near_forehead(P) & ~keep))[0]
        known = clean.astype(float)
        known[k] = 0
        # 肌でないもの（布や目）からは色をもらわない
        idx = np.nonzero((known > 0) | np.isin(np.arange(nv), k))[0]
        gg = g[idx][:, idx]
        lap = sp.diags(np.asarray(gg.sum(1)).ravel() + 1e-6) - gg
        fr = known[idx] == 0
        x = vc[idx]
        x[fr] = 0
        base = np.median(self.col[self.skin & ~self.ring & (self.C[:, 2] > c["brow"])], 0)
        x[fr] = spsolve(lap[fr][:, fr].tocsc(), -(lap[fr] @ x) + 1e-6 * base)
        vc[idx] = x
        self.vc = vc
        self.rim, self.in_hair = rim, in_hair

    def trim(self):
        """髪の縁を、額から一定の高さの線で切りそろえ、裏側を付けて浮かせる。"""
        c = self.c
        F, UV, V = self.F[self.hair], self.UV[self.hair], self.P
        q = self.q[F]
        up = q > 0
        n = up.sum(1)
        tris, uvs = [F[n == 3]], [UV[n == 3]]
        extra, nv = [], len(V)
        key, at = [], []
        for count in (1, 2):   # 1 つだけ上なら三角形、2 つ上なら四角形が残る
            k = np.nonzero(n == count)[0]
            lone = np.argmax(up[k] if count == 1 else ~up[k], 1)
            o = (lone[:, None] + np.arange(3)) % 3
            f, u, w = np.take_along_axis(F[k], o, 1), np.take_along_axis(UV[k], o[..., None], 1), np.take_along_axis(q[k], o, 1)
            cut = []
            for b in (1, 2):
                t = w[:, 0] / (w[:, 0] - w[:, b])
                lo, hi = np.minimum(f[:, 0], f[:, b]), np.maximum(f[:, 0], f[:, b])
                key.append(lo.astype(np.int64) * nv + hi)
                at.append(V[f[:, 0]] + (V[f[:, b]] - V[f[:, 0]]) * t[:, None])
                cut.append((nv + sum(len(x) for x in extra), u[:, 0] + (u[:, b] - u[:, 0]) * t[:, None]))
                extra.append(at[-1])
            i1, i2 = (np.arange(len(k)) + s for s, _ in cut)
            u1, u2 = cut[0][1], cut[1][1]
            if count == 1:
                tris.append(np.stack([f[:, 0], i1, i2], 1)); uvs.append(np.stack([u[:, 0], u1, u2], 1))
            else:
                tris += [np.stack([i1, f[:, 1], f[:, 2]], 1), np.stack([i1, f[:, 2], i2], 1)]
                uvs += [np.stack([u1, u[:, 1], u[:, 2]], 1), np.stack([u1, u[:, 2], u2], 1)]
        T, U = np.concatenate(tris), np.concatenate(uvs)
        pos = np.concatenate([V] + extra)
        # 同じ辺の上の切り口をまとめ、使う頂点だけにする
        _, first, inv = np.unique(np.concatenate(key), return_index=True, return_inverse=True)
        T = np.where(T >= nv, nv + first[inv[np.maximum(T - nv, 0)]], T)
        used, inv = np.unique(T, return_inverse=True)
        T, pos = inv.reshape(-1, 3), pos[used]
        ok = (T[:, 0] != T[:, 1]) & (T[:, 1] != T[:, 2]) & (T[:, 0] != T[:, 2])
        T, U = T[ok], U[ok]
        m = len(pos)
        # 切り離された小さなかけらを捨てる
        E = np.sort(np.concatenate([T[:, [0, 1]], T[:, [1, 2]], T[:, [2, 0]]]), 1)
        E, cnt = np.unique(E, axis=0, return_counts=True)
        g = sp.coo_matrix((np.ones(len(E)), (E[:, 0], E[:, 1])), (m, m)).tocsr()
        g = g + g.T
        _, lab = connected_components(g, directed=False)
        good = lab == np.bincount(lab).argmax()
        ok = good[T[:, 0]]
        T, U = T[ok], U[ok]
        line = E[(cnt == 1) & good[E[:, 0]]]
        rim = np.zeros(m, bool)
        rim[line.ravel()] = True
        L = sp.coo_matrix((np.ones(len(line)), (line[:, 0], line[:, 1])), (m, m)).tocsr()
        L = L + L.T
        k = np.nonzero(rim)[0]
        lk = L[k][:, k]
        deg = np.asarray(lk.sum(1)).ravel()[:, None]
        for step in (.5, -.53) * 12:   # 縮ませずに縁の線をならす
            pos[k] += step * ((lk @ pos[k]) / deg - pos[k])
        for _ in range(3):   # 縁のすぐ内側もなじませる
            k2 = np.nonzero((g @ rim.astype(float) > 0) & ~rim & good)[0]
            pos[k2] = .5 * pos[k2] + .5 * (g[k2] @ pos) / np.asarray(g[k2].sum(1)).ravel()[:, None]
        w = np.linalg.norm(pos[E[:, 0]] - pos[E[:, 1]], axis=1) + 1e-7
        from scipy.sparse.csgraph import dijkstra
        d = dijkstra(sp.coo_matrix((w, (E[:, 0], E[:, 1])), (m, m)).tocsr(), directed=False, indices=k, min_only=True, limit=.08)
        d[~np.isfinite(d)] = .08
        # 裏側: 縁に張った、なめらかな面
        K = sp.diags(1 / np.maximum(np.asarray(g.sum(1)).ravel(), 1)) @ g - sp.identity(m)
        K = (K.T @ K).tocsr()
        free = np.nonzero(~rim & good)[0]
        back = pos.copy()
        back[free] = spsolve(K[free][:, free].tocsc(), -(K[free][:, k] @ pos[k]))
        o = pos - c["center"]
        o /= np.linalg.norm(o, axis=1)[:, None]
        back -= o * (.012 * smooth(.012, .05, d) * ~rim)[:, None]
        move = o * c["lift"](pos)[:, None]
        self.hair_mesh = (T, U, pos + move, back + move, d, rim)

    def near_forehead(self, P):
        c = self.c
        return (P[:, 2] > c["brow"] - .065) & (P[:, 1] < c["ear"])

    def distance(self, g, E, start, inside):
        from scipy.sparse.csgraph import dijkstra
        w = np.linalg.norm(self.P[E[:, 0]] - self.P[E[:, 1]], axis=1) + 1e-7
        n = len(self.P)
        k = np.nonzero(inside)[0]
        G = sp.coo_matrix((w, (E[:, 0], E[:, 1])), (n, n)).tocsr()
        d = np.zeros(n)
        d[k] = dijkstra(G[k][:, k], directed=False, indices=np.nonzero(start[k])[0], min_only=True, limit=.08)
        d[~np.isfinite(d)] = .08
        return d

    def mask(self, faces, size, pad):
        im = Image.new("L", (size, size), 0)
        d = ImageDraw.Draw(im)
        for t in self.UV[faces] * size - .5:
            pts = [tuple(p) for p in t]
            d.polygon(pts, fill=1)
            if pad:
                d.line(pts + pts[:1], fill=1, width=pad)
        return np.array(im).astype(bool)

    def paint(self):
        """髪に塗られていた肌の色を、髪の色に塗り直す（肌の側は、作り足す面が受け持つ）。"""
        size = self.px.shape[0]
        near_hair = self.hair & (self.dist[self.F].min(1) < .03)
        # 髪とひと続きに切り離した帽子と髪留めは、塗りや法線の手直しから外す
        k = np.nonzero(self.hair & ~self.brown & ~self.skin)[0]
        _, lab = connected_components(self.G[k][:, k], directed=False)
        self.fur = self.hair.copy()
        self.fur[k[np.bincount(lab)[lab] > 400]] = False
        self.hair_color = np.median(self.col[self.hair & self.brown], 0)
        rgb = self.px[..., :3]
        m = self.mask(near_hair, size, 3)
        off = smooth(.05, .12, np.linalg.norm(rgb[m] - self.hair_color, axis=1))[:, None]
        rgb[m] = rgb[m] * (1 - off) + self.hair_color * off
        self.strands(rgb)
        self.image.pixels.foreach_set(self.px.ravel())
        self.image.update()

    def bake_face(self, faces, uv):
        """顔の正面を、継ぎ目のない 1 枚の画像に焼き直す。目や眉のまわりに散った細い線は肌の色で消す。"""
        w, h = 2048, 1024
        size = self.px.shape[0]
        n = 12
        i, j = np.array([(i, j) for i in range(n) for j in range(n - i)]).T
        B = np.stack([i + 1 / 3, j + 1 / 3, n - i - j - 2 / 3], 1) / n   # 三角形の中に散らした点
        total, count = np.zeros((h * w, 3)), np.zeros(h * w)
        # まつ毛と目のように面が重なるところは、手前の面の色だけを使う
        far = np.hypot(self.S[:, 0], self.S[:, 1])
        top = np.zeros(h * w)
        for f in np.array_split(faces, 8):
            at = np.einsum("pk,fkc->fpc", B, uv[self.F[f]])
            k = (at[..., 1] * h).astype(int).clip(0, h - 1) * w + (at[..., 0] * w).astype(int).clip(0, w - 1)
            np.maximum.at(top, k.ravel(), np.einsum("pk,fk->fp", B, far[self.F[f]]).ravel())
        top = ndimage.maximum_filter(top.reshape(h, w), 3).ravel()
        for f in np.array_split(faces, 8):
            at = np.einsum("pk,fkc->fpc", B, uv[self.F[f]])
            src = np.einsum("pk,fkc->fpc", B, self.UV[f]) % 1
            c = self.px[(src[..., 1] * size).astype(int).clip(0, size - 1), (src[..., 0] * size).astype(int).clip(0, size - 1), :3]
            made = self.ring[f]
            c[made] = np.einsum("pk,fkc->fpc", B, self.vc[self.F[f[made]]])
            k = ((at[..., 1] * h).astype(int).clip(0, h - 1) * w + (at[..., 0] * w).astype(int).clip(0, w - 1)).ravel()
            seen = np.einsum("pk,fk->fp", B, far[self.F[f]]).ravel() > top[k] - self.c["layer"]
            k, c = k[seen], c.reshape(-1, 3)[seen]
            count += np.bincount(k, minlength=h * w)
            for ch in range(3):
                total[:, ch] += np.bincount(k, c[:, ch], minlength=h * w)
        seen = (count > 0).reshape(h, w)
        rgb = (total / np.maximum(count, 1)[:, None]).reshape(h, w, 3)
        rgb = rgb[tuple(ndimage.distance_transform_edt(~seen, return_distances=False, return_indices=True))]
        rgb = self.clean_face(rgb)
        rgb = draw_face.draw(rgb[::-1], self.kind)[::-1]   # Blender の画像は下が 0 行目
        px = np.ones((h, w, 4), np.float32)
        px[..., :3] = rgb
        return self.new_image(FACE, px)

    def clean_face(self, rgb):
        """元の目とまゆを肌の色で消す。口のある下のほうは元のまま。"""
        h, w = rgb.shape[:2]
        z = (np.arange(h)[:, None] + .5) / h
        odd = ~self.c["is_skin"](rgb.reshape(-1, 3)).reshape(h, w)
        usual = np.median(rgb[~odd], 0)
        odd |= np.abs(rgb - usual).max(-1) > .09   # 髪の影が焼き込まれたところも使わない
        good = (~ndimage.binary_dilation(ndimage.binary_opening(odd, iterations=2), iterations=14)).astype(float)
        plain = np.stack([ndimage.gaussian_filter(rgb[..., ch] * good, (26, 44)) for ch in range(3)], -1)
        plain /= np.maximum(ndimage.gaussian_filter(good, (26, 44)), 1e-6)[..., None]
        t = smooth(self.c["clean_above"] - .06, self.c["clean_above"], z)[..., None]
        return rgb * (1 - t) + plain * t

    def strands(self, rgb):
        """毛束の溝に濃い線、頭の丸みに沿ってつやの帯を描く（アニメ調の髪）。元の色むらは弱める。"""
        c, size = self.c, rgb.shape[0]
        F = self.F[self.fur]
        k = np.unique(F)
        co = self.P[k]
        cell = np.unique(np.floor(co / .0022).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
        at = np.stack([np.bincount(cell, co[:, a]) for a in range(3)], 1) / np.bincount(cell)[:, None]
        N = np.stack([np.bincount(F.ravel(), np.repeat((self.N * self.A[:, None])[self.fur][:, a], 3), len(self.P)) for a in range(3)], 1)[k]
        n = np.stack([np.bincount(cell, N[:, a]) for a in range(3)], 1)
        n /= np.maximum(np.linalg.norm(n, axis=1), 1e-12)[:, None]
        tree = cKDTree(at)
        d = tree.sparse_distance_matrix(tree, .018, output_type="coo_matrix")
        same = (n[d.row] * n[d.col]).sum(1) > 0   # 裏側の面は混ぜない
        g = sp.coo_matrix((np.exp(-(d.data / .009) ** 2) * same, (d.row, d.col)), d.shape).tocsr() + sp.identity(len(at))
        mid = (g @ at) / np.asarray(g.sum(1))
        deep = ((mid - at) * n).sum(1)[cell]   # 正 = まわりより引っ込んだ溝
        E = np.unique(self.e, axis=0)
        near = sp.coo_matrix((np.ones(len(E)), (E[:, 0], E[:, 1])), (len(self.P),) * 2).tocsr()
        near = (near + near.T)[k][:, k] + sp.identity(len(k))
        for _ in range(6):   # 線のガタつきをならす
            deep = near @ deep / np.asarray(near.sum(1)).ravel()
        o = co - c["center"]
        o /= np.linalg.norm(o, axis=1)[:, None]
        lon, up = np.arctan2(o[:, 0], -o[:, 1]), np.degrees(np.arcsin(o[:, 2]))
        wave = 2.2 * np.sin(lon * 23) + 1.6 * np.sin(lon * 41 + 1) + 1.2 * np.sin(lon * 67 + 2)
        mid_up, wide = c["shine_at"]
        shine = (1 - smooth(wide * .8, wide, abs(up - mid_up + wave))) * smooth(-.0002, .0006, -deep)
        line = smooth(.0008, .0013, deep)
        both = np.zeros((len(self.P), 2))
        both[k] = np.stack([line, shine], 1)
        v = (both[F].mean(1) * 255).astype(int)
        im = [Image.new("L", (size, size), 0) for _ in range(3)]
        draw = [ImageDraw.Draw(i) for i in im]
        for t, (a, b) in zip(self.UV[self.fur] * size - .5, v):
            pts = [tuple(p) for p in t]
            for d_, x in zip(draw, (int(a), int(b), 255)):
                d_.polygon(pts, fill=x, outline=x)
        a, b, m = (ndimage.gaussian_filter(np.asarray(i, np.float32) / 255, 1.0)[..., None] for i in im)
        m = np.minimum(m * 2, 1)
        flat = rgb * (1 - m * .6) + self.hair_color * m * .6
        flat = flat * (1 - a * m) + flat * np.array(c["groove"]) * a * m
        rgb[:] = flat * (1 - b * m * .85) + np.array(c["shine"]) * b * m * .85

    def rebuild(self):
        F, UV, nv = self.F, self.UV, len(self.P)
        under = self.hair & (self.dist[F].min(1) < np.where((self.C[:, 2] > self.c["brow"]) & (self.C[:, 1] < self.c["ear"]), self.c["under"], .045))   # 隠れて見えない奥は作らない
        T, U, front, back, d, rim = self.hair_mesh
        hid = d[T].min(1) < .045
        m = len(front)
        touched = self.in_hair | self.near_forehead(self.P)
        V = np.concatenate([np.where(touched[:, None], self.S, self.P), front, back])
        share = np.where(rim, np.arange(m) + nv, np.arange(m) + nv + m)   # 裏側は、縁の頂点を表と共有する
        face = ~self.hair & self.c["face"](self.C)
        shown = ~self.hair & ~self.ring & ~face
        new = under | (self.ring & ~face)
        d = self.S - self.c["center"]
        sphere = np.stack([np.arctan2(d[:, 0], -d[:, 1]) / (2 * np.pi) + .5, np.arctan2(d[:, 2], np.hypot(d[:, 0], d[:, 1])) / np.pi + .5], 1)
        used = np.unique(F[new])
        self.bake(sphere[used], self.vc[used] * self.shade(self.dist[used]))
        flat = self.c["face_uv"](self.S)
        self.face_image = self.bake_face(np.nonzero(face)[0], flat)
        faces = [F[shown], F[new], T + nv, share[T[hid]][:, ::-1], F[face]]
        uvs = [UV[shown], sphere[F[new]], U, U[hid][:, ::-1], flat[F[face]]]
        mats = np.concatenate([np.full(len(f), i) for f, i in zip(faces, (0, 1, 0, 0, 2))]).astype(np.int32)
        faces, uvs = np.concatenate(faces), np.concatenate(uvs)
        used, inv = np.unique(faces, return_inverse=True)
        faces = inv.reshape(-1, 3).astype(np.int32)
        me = bpy.data.meshes.new("Body")
        me.vertices.add(len(used))
        me.vertices.foreach_set("co", V[used].astype(np.float32).ravel())
        me.loops.add(faces.size)
        me.loops.foreach_set("vertex_index", faces.ravel())
        me.polygons.add(len(faces))
        me.polygons.foreach_set("loop_start", np.arange(0, faces.size, 3, dtype=np.int32))
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", uvs.astype(np.float32).ravel())
        me.materials.append(self.o.data.materials[0])
        me.materials.append(self.skin_material(SKIN, self.skin_image))
        me.materials.append(self.skin_material(FACE, self.face_image))
        me.polygons.foreach_set("material_index", mats)
        me.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
        me.update()
        me.validate()
        self.soften(me, faces, np.concatenate([np.zeros(len(self.S), bool), np.ones(2 * m, bool)])[used])
        self.o.data = me

    def soften(self, me, faces, hair):
        """髪の法線をならし、細かい溝ごとに陰が割れるのを防ぐ（アニメ調の陰は境目がはっきり出るため）。形は変えない。"""
        n = len(me.vertices)
        co = np.empty(n * 3, np.float32)
        me.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3).astype(float)
        f = np.cross(co[faces[:, 1]] - co[faces[:, 0]], co[faces[:, 2]] - co[faces[:, 0]])
        N = np.stack([np.bincount(faces.ravel(), np.repeat(f[:, a], 3), n) for a in range(3)], 1)
        N /= np.maximum(np.linalg.norm(N, axis=1), 1e-12)[:, None]
        k = np.nonzero(hair)[0]
        k = k[self.fur[self.hair][cKDTree(self.C[self.hair]).query(co[k])[1]]]
        # 近くの表向きの法線を平均する。房の大きな丸みは残り、溝は消える
        o = co[k] - self.c["center"]
        o /= np.linalg.norm(o, axis=1)[:, None]
        cell = np.floor(co[k] / .004).astype(np.int64)
        _, one, inv = np.unique(cell, axis=0, return_index=True, return_inverse=True)
        inv = inv.ravel()
        w = np.maximum((N[k] * o).sum(1), 0) + 1e-3
        mean = np.stack([np.bincount(inv, N[k][:, a] * w) for a in range(3)], 1)
        at = np.stack([np.bincount(inv, co[k][:, a]) for a in range(3)], 1) / np.bincount(inv)[:, None]
        tree = cKDTree(at)
        size = self.c["strand"]
        pairs = tree.sparse_distance_matrix(tree, size * 2, output_type="coo_matrix")
        g = sp.coo_matrix((np.exp(-(pairs.data / size) ** 2 * 2), (pairs.row, pairs.col)), pairs.shape).tocsr() + sp.identity(len(at)) * 1e-3
        mean = (g @ mean)[inv]
        mean /= np.maximum(np.linalg.norm(mean, axis=1), 1e-9)[:, None]
        a, b = self.c["blend"]   # 元の法線・頭の丸みの割合（残りが、ならした法線）
        out = N.copy()
        out[k] = N[k] * a + o * b + mean * (1 - a - b)
        out /= np.maximum(np.linalg.norm(out, axis=1), 1e-9)[:, None]
        me.normals_split_custom_set_from_vertices(out.astype(np.float32))

    @staticmethod
    def shade(dist):
        """髪の下へ入るほど暗く、少し赤みに寄せる。"""
        t = smooth(0, .012, dist)[:, None]
        return 1 - t * np.array([.26, .33, .38])

    def bake(self, uv, color, size=512):
        """作り足した面の色を、頭の中心から見た向きの画像に焼く。"""
        from scipy.interpolate import griddata
        y, x = np.mgrid[0:size, 0:size]
        at = np.stack([(x + .5) / size, (y + .5) / size], -1)
        px = np.ones((size, size, 4), np.float32)
        v = griddata(uv, color, at, "linear")
        near = griddata(uv, color, at, "nearest")
        px[..., :3] = np.where(np.isfinite(v), v, near)
        self.skin_image = self.new_image(SKIN, px)

    @staticmethod
    def new_image(name, px):
        im = bpy.data.images.new(name, px.shape[1], px.shape[0])
        im.pixels.foreach_set(px.ravel())
        im.pack()
        return im

    @staticmethod
    def skin_material(name, image):
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        t = mat.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = image
        b = mat.node_tree.nodes["Principled BSDF"]
        mat.node_tree.links.new(t.outputs[0], b.inputs["Base Color"])
        b.inputs["Roughness"].default_value = .7
        b.inputs["Metallic"].default_value = 0.0
        return mat


def _hsv(col):
    r, g, b = col.T
    mx = col.max(1)
    return mx, (mx - col.min(1)) / np.maximum(mx, 1e-3), np.degrees(np.arctan2(np.sqrt(3) * (g - b), 2 * r - g - b))


def _brown(col):
    v, s, h = _hsv(col)
    return (v < .42) & (h > 15) & (h < 50) & (s > .45)


def _skin(col):
    v, s, h = _hsv(col)
    return (v > .6) & (h > 10) & (h < 45) & (s > .25) & (s < .65)


def _face(z0, z1):
    """顔の正面（目・眉・頬・口）。高さは z0 〜 z1。"""
    return lambda P: (abs(np.degrees(np.arctan2(P[:, 0], -P[:, 1]))) < 62) & (P[:, 1] < -.03) & (P[:, 2] > z0) & (P[:, 2] < z1)


def _face_uv(z0, z1):
    """顔の正面の画像の座標。横は向き、縦は高さ。"""
    return lambda P: np.stack([np.degrees(np.arctan2(P[:, 0], -P[:, 1])) / 130 + .5, (P[:, 2] - z0 + .004) / (z1 - z0 + .008)], 1)


def _eyes(z0, z1):
    return lambda P: (P[:, 1] < -.03) & (abs(np.degrees(np.arctan2(P[:, 0], -P[:, 1]))) < 62) & (P[:, 2] > z0) & (P[:, 2] < z1) & (abs(P[:, 0]) > .018)


def _silver(col):
    v, s, h = _hsv(col)
    return (v > .5) & (h > -150) & (h < -50) & (s < .25)


def _pale_skin(col):
    v, s, h = _hsv(col)
    return (v > .65) & (h > 5) & (h < 45) & (s > .13) & (s < .42)


def _plaster(P):
    x = abs(P[:, 0] + .001) / .0245
    return (x < 1) & (P[:, 2] < .7935 - .004 * x ** 2) & (P[:, 2] > .7755 - .0125 * np.minimum(x, 1))


HAIR = {
    "explorer": {
        "face": _face(.742, .868), "plaster": _plaster, "face_uv": _face_uv(.742, .868), "fit": (.865, .07), "under": .045, "sink": (.012, .05), "layer": 1.0, "clean_above": .28, "groove": (.60, .55, .55), "shine": (.45, .29, .16), "shine_at": (36, 5), "strand": .014, "blend": (.25, .30), "flat": (6, 46, .776, .846),
        "low": .70, "brow": .845, "cheek": .782, "top": .93, "wide": 70, "eyes": 48, "center": (0, .0, .85), "soften": 6, "repaint": 7, "feature": 400, "trim": .0028, "ear": -.02,
        "is_hair": _brown, "is_skin": _skin,
        # 前と横は離し、うなじと頭頂はほとんど動かさない
        "lift": lambda P: .0055 * (1 - .75 * smooth(.0, .09, P[:, 1])) * (1 - .45 * smooth(.90, .97, P[:, 2])),
    },
    "mage": {
        "face": _face(.685, .815), "face_uv": _face_uv(.685, .815), "clean_above": .30, "groove": (.80, .77, .90), "shine": (.96, .95, 1.0), "shine_at": (17, 5), "strand": .014, "blend": (.25, .30), "flat": (6, 46, .728, .806), "fit": (.785, .085), "under": .079, "sink": (.045, .08), "tip": (.79, .803), "layer": .0008,
        "low": .655, "brow": .80, "cheek": .715, "top": .86, "wide": 60, "eyes": 38, "center": (0, .0, .80), "soften": 6, "repaint": 7, "feature": 400, "trim": .0028, "ear": -.02,
        "is_hair": _silver, "is_skin": _pale_skin,
        # 帽子のつばの下と、後ろは動かさない
        "lift": lambda P: .005 * (1 - smooth(-.02, .05, P[:, 1])) * (1 - smooth(.80, .845, P[:, 2])),
    },
}


# 間引くときに細かく残すところ（範囲, 三角形の数）。先に書いたほうを優先する
DETAIL = {
    "explorer": [(_eyes(.782, .845), 14000), (_face(.742, .868), 10000)],
    "mage": [(_eyes(.732, .805), 14000), (_face(.685, .815), 10000)],
}


def part_hair(o, kind):
    Hair(o, kind).run()
