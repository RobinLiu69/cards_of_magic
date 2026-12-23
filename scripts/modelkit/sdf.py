"""SDF 雕塑工具：把許多圓滑相接的基本形組成一個造型，再取等值面變成網格。

座標：y 向上，角色面向 -Z，角色的右手在 +X。長度單位與遊戲場景相同。
"""
import numpy as np
from skimage.measure import marching_cubes
import fast_simplification

MATS = {"matte": 0, "metal": 1, "glow": 2, "stone": 3, "wood": 4, "fur": 5, "cloth": 6, "leaf": 7, "gloss": 8, "paper": 9, "skin": 10}


def rgb(c):
    if isinstance(c, str):
        c = c.lstrip("#")
        return np.array([int(c[i:i + 2], 16) / 255 for i in (0, 2, 4)])
    return np.array(c, float)


def mix(a, b, t):
    return rgb(a) * (1 - t) + rgb(b) * t


def shade(c, f):
    """f<1 變暗，f>1 變亮"""
    c = rgb(c)
    return np.clip(c * f if f <= 1 else 1 - (1 - c) * (2 - f), 0, 1)


def rot(deg):
    """依 x、y、z 順序的歐拉角（度）旋轉矩陣"""
    x, y, z = np.radians(deg)
    cx, sx, cy, sy, cz, sz = np.cos(x), np.sin(x), np.cos(y), np.sin(y), np.cos(z), np.sin(z)
    rx = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    rz = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return ry @ rx @ rz


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def spline(pts, n=6):
    """通過各點的 Catmull-Rom 曲線（每點可帶半徑等額外欄位）"""
    p = np.array(pts, float)
    if len(p) < 3:
        return p
    q = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for i in range(1, len(q) - 2):
        for t in np.linspace(0, 1, n, endpoint=False):
            a, b, c, d = q[i - 1], q[i], q[i + 1], q[i + 2]
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    out.append(p[-1])
    return np.array(out)


# ---------------------------------------------------------------- 基本形：回傳 (距離函式, 最小角, 最大角)

def ell(c, r, r3=None):
    c = np.array(c, float)
    r = np.array([r, r, r] if np.isscalar(r) else r, float)
    R = rot(r3) if r3 is not None else None

    def f(P):
        q = P - c
        if R is not None:
            q = q @ R
        k0 = np.linalg.norm(q / r, axis=-1)
        k1 = np.linalg.norm(q / (r * r), axis=-1)
        return k0 * (k0 - 1) / np.maximum(k1, 1e-6)
    m = r.max() if R is not None else r
    return f, c - m, c + m


def tube(pts, radii, n=1):
    """沿折線（n>1 時先圓滑）的管子，半徑逐段漸變"""
    pts = np.array(pts, float)
    radii = np.array([radii] * len(pts) if np.isscalar(radii) else radii, float)
    if n > 1:
        s = spline(np.column_stack([pts, radii]), n)
        pts, radii = s[:, :3], np.maximum(s[:, 3], 0.002)

    def f(P):
        d = None
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            ba = b - a
            t = np.clip(((P - a) @ ba) / max(ba @ ba, 1e-9), 0, 1)
            e = np.linalg.norm(P - (a + t[..., None] * ba), axis=-1) - (radii[i] + (radii[i + 1] - radii[i]) * t)
            d = e if d is None else np.minimum(d, e)
        return d
    m = radii.max()
    return f, pts.min(0) - m, pts.max(0) + m


def cap(a, b, r1, r2=None):
    return tube([a, b], [r1, r1 if r2 is None else r2])


def box(c, h, r=0.02, r3=None):
    c, h = np.array(c, float), np.array(h, float)
    R = rot(r3) if r3 is not None else None
    r = min(r, h.min() * 0.95)

    def f(P):
        q = P - c
        if R is not None:
            q = q @ R
        q = np.abs(q) - (h - r)
        return np.linalg.norm(np.maximum(q, 0), axis=-1) + np.minimum(q.max(-1), 0) - r
    m = np.full(3, np.linalg.norm(h)) if R is not None else h
    return f, c - m, c + m


def torus(c, R0, r, r3=None, sq=(1, 1, 1)):
    """圓環躺在 xz 平面；sq 可壓扁"""
    c, sq = np.array(c, float), np.array(sq, float)
    R = rot(r3) if r3 is not None else None

    def f(P):
        q = P - c
        if R is not None:
            q = q @ R
        q = q / sq
        a = np.hypot(q[..., 0], q[..., 2]) - R0
        return (np.hypot(a, q[..., 1]) - r) * sq.min()
    m = np.full(3, (R0 + r) * sq.max())
    return f, c - m, c + m


def _poly2(p, x, y):
    """2D 多邊形的有號距離"""
    n = len(p)
    d = np.full(x.shape, 1e9)
    s = np.ones(x.shape)
    for i in range(n):
        a, b = p[i], p[i - 1]
        ex, ey = b[0] - a[0], b[1] - a[1]
        wx, wy = x - a[0], y - a[1]
        t = np.clip((wx * ex + wy * ey) / max(ex * ex + ey * ey, 1e-12), 0, 1)
        bx, by = wx - ex * t, wy - ey * t
        d = np.minimum(d, bx * bx + by * by)
        c1, c2, c3 = y >= a[1], y < b[1], ex * wy > ey * wx
        s = np.where((c1 & c2 & c3) | (~c1 & ~c2 & ~c3), -s, s)
    return s * np.sqrt(d)


def lathe(c, prof, sx=1.0, sz=1.0, r3=None, folds=None, r=0.0):
    """旋轉體。prof 為 (半徑, 高度) 由下到上；folds=(數量, 振幅, 相位, 底高, 頂高) 為布料皺褶"""
    c = np.array(c, float)
    p = np.array(prof, float)
    poly = np.vstack([[0, p[0, 1]], p, [0, p[-1, 1]]])
    R = rot(r3) if r3 is not None else None

    def f(P):
        q = P - c
        if R is not None:
            q = q @ R
        x, z = q[..., 0] / sx, q[..., 2] / sz
        rad = np.hypot(x, z)
        if folds:
            n, amp, ph, y0, y1 = folds
            th = np.arctan2(z, x)
            w = 1 - smooth(y0, y1, q[..., 1])
            wave = np.sin(th * n + ph) + 0.45 * np.sin(th * (n * 2 + 1) + ph * 2.3)
            rad = rad / (1 + amp * w * wave)
        return _poly2(poly, rad, q[..., 1]) * min(sx, sz, 1.0) - r
    m = np.array([p[:, 0].max() * sx, 0, p[:, 0].max() * sz]) * (1.0 + (folds[1] * 1.5 if folds else 0)) + r
    lo, hi = np.array([-m[0], p[:, 1].min() - r, -m[2]]), np.array([m[0], p[:, 1].max() + r, m[2]])
    if R is not None:
        w = np.linalg.norm(np.maximum(np.abs(lo), np.abs(hi)))
        lo, hi = np.full(3, -w), np.full(3, w)
    return f, c + lo, c + hi


def poly(c, pts, th, r3=None, r=0.01, curve=0.0, taper=0.0):
    """把 xy 平面的多邊形往 z 方向擠出（半厚 th）。curve 使其沿 x 彎曲，taper 使遠端變薄"""
    c = np.array(c, float)
    p = np.array(pts, float)
    R = rot(r3) if r3 is not None else None
    ext = np.abs(p).max()

    def f(P):
        q = P - c
        if R is not None:
            q = q @ R
        z = q[..., 2]
        if curve:
            z = z - curve * q[..., 0] ** 2
        d2 = _poly2(p, q[..., 0], q[..., 1]) + r
        h = th
        if taper:
            h = th * (1 - taper * np.clip(np.hypot(q[..., 0], q[..., 1]) / ext, 0, 1))
        dz = np.abs(z) - np.maximum(h - r, 0.001)
        return (np.hypot(np.maximum(d2, 0), np.maximum(dz, 0)) + np.minimum(np.maximum(d2, dz), 0) - r) * (0.8 if curve else 1.0)
    zz = th + abs(curve) * ext ** 2
    lo = np.array([p[:, 0].min(), p[:, 1].min(), -zz])
    hi = np.array([p[:, 0].max(), p[:, 1].max(), zz])
    if R is not None:
        w = np.linalg.norm(np.maximum(np.abs(lo), np.abs(hi)))
        lo, hi = np.full(3, -w), np.full(3, w)
    return f, c + lo, c + hi


# ---------------------------------------------------------------- 造型

class Prim:
    __slots__ = ("f", "lo", "hi", "col", "bone", "k", "op")


class Piece:
    """一塊連續的表面。同一塊裡的形狀會圓滑相接並互相暈染，不同塊之間則是俐落的接縫"""

    def __init__(self, model, res, k, mat, surf, tris, param, soft):
        self.model, self.res, self.k, self.mat, self.surf = model, res, k, mat, surf
        self.tris, self.param, self.soft = tris, param, soft
        self.prims, self.paints, self.disp = [], [], None

    def add(self, shape, col="#888888", bone="root", k=None, op="+", mirror=False):
        """bone 可為名稱，或 (名稱A, 名稱B, yA, yB) 依高度漸變，或 callable(P)->{骨頭:權重}"""
        p = Prim()
        p.f, p.lo, p.hi = shape
        p.col, p.bone, p.k, p.op = rgb(col), bone, self.k if k is None else k, op
        self.prims.append(p)
        if mirror:
            q = Prim()
            f0 = p.f
            q.f = lambda P: f0(P * np.array([-1, 1, 1]))
            q.lo = np.array([-p.hi[0], p.lo[1], p.lo[2]])
            q.hi = np.array([-p.lo[0], p.hi[1], p.hi[2]])
            q.col, q.k, q.op = p.col, p.k, p.op
            q.bone = _mirror_bone(bone)
            self.prims.append(q)
        return self

    def cut(self, shape, k=0.01, mirror=False):
        return self.add(shape, k=k, op="-", mirror=mirror)

    def paint(self, shape, col, soft=0.0, mirror=False):
        """在形狀範圍內上色。soft=0 時沿邊界切開三角形，得到俐落的色塊；shape 可直接給 P->距離 的函式"""
        f = shape if callable(shape) else shape[0]
        self.paints.append((f, rgb(col), soft))
        if mirror:
            self.paints.append((lambda P: f(P * np.array([-1, 1, 1])), rgb(col), soft))
        return self

    def paintf(self, fn):
        """fn(P, N, C) -> C"""
        self.paints.append((fn, None, 0))
        return self

    def displace(self, fn):
        """fn(P) -> 往外推的距離"""
        self.disp = fn
        return self

    # 距離場
    def field(self, P):
        d = None
        for p in self.prims:
            e = p.f(P)
            if p.op == "-":
                h = np.clip(0.5 - 0.5 * (d + e) / max(p.k, 1e-6), 0, 1)
                d = d + (-e - d) * h + p.k * h * (1 - h)
            elif d is None:
                d = e
            else:
                k = max(p.k, 1e-6)
                h = np.clip(0.5 + 0.5 * (e - d) / k, 0, 1)
                d = e + (d - e) * h - k * h * (1 - h)
        if self.disp is not None:
            d = d - self.disp(P)
        return d

    def mesh(self):
        adds = [p for p in self.prims if p.op == "+"]
        pad = self.res * 3 + 0.02
        lo = np.min([p.lo for p in adds], 0) - pad
        hi = np.max([p.hi for p in adds], 0) + pad
        n = np.ceil((hi - lo) / self.res).astype(int) + 1
        ax = [lo[i] + np.arange(n[i]) * self.res for i in range(3)]
        vol = np.empty(n, np.float32)
        Y, Z = np.meshgrid(ax[1], ax[2], indexing="ij")
        step = max(1, int(400000 / (n[1] * n[2])))
        for i in range(0, n[0], step):
            xs = ax[0][i:i + step]
            P = np.empty((len(xs), n[1], n[2], 3))
            P[..., 0] = xs[:, None, None]
            P[..., 1] = Y
            P[..., 2] = Z
            vol[i:i + step] = self.field(P)
        V, F, _, _ = marching_cubes(vol, 0.0, spacing=(self.res,) * 3)
        V = V + lo
        F = F[:, ::-1]
        if self.tris and len(F) > self.tris:
            V, F = fast_simplification.simplify(V.astype(np.float32), F.astype(np.int32), target_count=int(self.tris), agg=3)
            V = V.astype(float)
        e = self.res * 0.7
        N = np.stack([self.field(V + d) - self.field(V - d) for d in np.eye(3) * e], -1)
        N /= np.maximum(np.linalg.norm(N, axis=-1, keepdims=True), 1e-9)
        # 面的方向要與法線一致
        fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        if (np.einsum("ij,ij->i", fn, N[F[:, 0]]) > 0).mean() < 0.5:
            F = F[:, ::-1]
        hard = [(f, c) for f, c, soft in self.paints if c is not None and not soft]
        side = np.zeros(len(F), int)
        for i, (f, c) in enumerate(hard):
            V, F, side = _split(V, F, side, f, 1 << i)
        if hard:
            N = np.stack([self.field(V + d) - self.field(V - d) for d in np.eye(3) * e], -1)
            N /= np.maximum(np.linalg.norm(N, axis=-1, keepdims=True), 1e-9)
            key = F.reshape(-1) * (1 << len(hard)) + np.repeat(side, 3)
            u, inv = np.unique(key, return_inverse=True)
            V, N, vs, F = V[u >> len(hard)], N[u >> len(hard)], u & ((1 << len(hard)) - 1), inv.reshape(-1, 3)
        C, W = self.skin(V, N)
        for i, (f, c) in enumerate(hard):
            C[(vs >> i) & 1 == 1] = c
        return V, N, C, F, W

    def skin(self, V, N=None):
        """各頂點的顏色與骨頭權重"""
        adds = [p for p in self.prims if p.op == "+"]
        D = np.stack([p.f(V) for p in adds], -1)
        near = np.maximum(D - D.min(-1, keepdims=True), 0)
        wc = np.exp(-near / max(self.soft, 1e-4))
        wc /= wc.sum(-1, keepdims=True)
        C = wc @ np.stack([p.col for p in adds])
        for f, c, soft in self.paints:
            if c is None:
                C = np.clip(f(V, N, C), 0, 1) if N is not None else C
            elif soft:
                t = np.clip(0.5 - f(V) / max(soft, 1e-5), 0, 1)[:, None]
                C = C * (1 - t) + c * t
        wb = np.exp(-near / max(self.model.weld, 1e-4))
        wb /= wb.sum(-1, keepdims=True)
        names = self.model.names
        W = np.zeros((len(V), len(names)))
        for i, p in enumerate(adds):
            b = p.bone
            if callable(b):
                for nm, w in b(V).items():
                    W[:, names[nm]] += wb[:, i] * w
            elif isinstance(b, tuple):
                t = smooth(b[2], b[3], V[:, 1])
                W[:, names[b[0]]] += wb[:, i] * (1 - t)
                W[:, names[b[1]]] += wb[:, i] * t
            else:
                W[:, names[b]] += wb[:, i]
        return C, W


def _refine(V, F, side, f, rounds=3):
    """邊的兩端同側、中間卻跨過色塊邊界時，先把那條邊剖半，細的花紋才不會漏掉"""
    for _ in range(rounds):
        E = np.unique(np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1), axis=0)
        a, b = V[E[:, 0]], V[E[:, 1]]
        n0, n1 = f(a) < 0, f(b) < 0
        hit = np.zeros(len(E), bool)
        for t in (0.2, 0.35, 0.5, 0.65, 0.8):
            hit |= (f(a + (b - a) * t) < 0) != n0
        hit &= n0 == n1
        if not hit.any():
            break
        idx = {(int(x), int(y)): len(V) + i for i, (x, y) in enumerate(E[hit])}
        V = np.vstack([V, (a[hit] + b[hit]) / 2])
        out, os_ = [], []
        for tri, s0 in zip(F.tolist(), side.tolist()):
            m = [idx.get((min(tri[i], tri[(i + 1) % 3]), max(tri[i], tri[(i + 1) % 3]))) for i in range(3)]
            n = sum(x is not None for x in m)
            if n == 0:
                new = [tri]
            elif n == 3:
                new = [(tri[0], m[0], m[2]), (m[0], tri[1], m[1]), (m[2], m[1], tri[2]), (m[0], m[1], m[2])]
            else:
                i = next(j for j in range(3) if m[j] is not None and (n == 1 or m[(j + 1) % 3] is not None))
                p, q, r = tri[i], tri[(i + 1) % 3], tri[(i + 2) % 3]
                new = [(p, m[i], r), (m[i], q, r)] if n == 1 else [(p, m[i], r), (m[i], m[(i + 1) % 3], r), (m[i], q, m[(i + 1) % 3])]
            out += new
            os_ += [s0] * len(new)
        F, side = np.array(out), np.array(os_)
    return V, F, side


def _split(V, F, side, f, bit):
    """沿 f=0 切開跨界的三角形，並在 side 記下每個面是否落在 f<0 的一側"""
    V, F, side = _refine(V, F, side, f)
    d = f(V)
    d = np.where(np.abs(d) < 1e-6, 1e-6, d)
    neg = d < 0
    cross = [(neg[F[:, i]] != neg[F[:, (i + 1) % 3]]) for i in range(3)]
    any_c = cross[0] | cross[1] | cross[2]
    if not any_c.any():
        return V, F, side | (neg[F[:, 0]] * bit)
    T = F[any_c]
    E = np.sort(np.concatenate([T[:, [0, 1]], T[:, [1, 2]], T[:, [2, 0]]]), 1)
    E = np.unique(E[neg[E[:, 0]] != neg[E[:, 1]]], axis=0)
    a, b = V[E[:, 0]], V[E[:, 1]]
    lo, hi, dl = np.zeros(len(E)), np.ones(len(E)), d[E[:, 0]]
    for _ in range(12):
        t = (lo + hi) / 2
        same = (f(a + (b - a) * t[:, None]) < 0) == (dl < 0)
        lo, hi = np.where(same, t, lo), np.where(same, hi, t)
    t = np.clip((lo + hi) / 2, 0.02, 0.98)
    base = len(V)
    idx = {(int(x), int(y)): base + i for i, (x, y) in enumerate(E)}
    V = np.vstack([V, a + (b - a) * t[:, None]])
    nf, ns = [F[~any_c]], [side[~any_c] | (neg[F[~any_c][:, 0]] * bit)]
    out, os_ = [], []
    for tri, s0 in zip(T, side[any_c]):
        n = [bool(neg[v]) for v in tri]
        # 轉到「單獨一側」的頂點在最前面
        lone = next(i for i in range(3) if n[i] != n[(i + 1) % 3] and n[i] != n[(i + 2) % 3])
        p, q, r = (int(tri[(lone + j) % 3]) for j in range(3))
        pq, pr = idx[(min(p, q), max(p, q))], idx[(min(p, r), max(p, r))]
        sp, so = s0 | (bit if n[lone] else 0), s0 | (0 if n[lone] else bit)
        out += [(p, pq, pr), (pq, q, r), (pq, r, pr)]
        os_ += [sp, so, so]
    nf.append(np.array(out))
    ns.append(np.array(os_))
    return V, np.concatenate(nf), np.concatenate(ns)


def _mirror_bone(b):
    def m(s):
        if s.endswith("_r"):
            return s[:-2] + "_l"
        if s.endswith("_l"):
            return s[:-2] + "_r"
        return s
    if isinstance(b, tuple):
        return (m(b[0]), m(b[1]), b[2], b[3])
    if callable(b):
        return lambda P: {m(k): v for k, v in b(P * np.array([-1, 1, 1])).items()}
    return m(b)


class Model:
    def __init__(self, name, height, rig="object", floating=False, weld=0.05, **extras):
        self.name, self.height, self.rig, self.floating, self.weld = name, height, rig, floating, weld
        self.extras = extras
        self.bones, self.names = [], {}
        self.pieces, self.raws = [], []
        self.bone("root", None, (0, 0, 0))

    def bone(self, name, parent, pos):
        self.names[name] = len(self.bones)
        self.bones.append((name, self.names[parent] if parent is not None else -1, np.array(pos, float)))
        return name

    def bone2(self, name, parent, pos):
        """左右對稱的一對骨頭：name 不含 _r/_l；parent 若以 _ 結尾則各自接到同側"""
        x, y, z = pos
        for s, sx in (("_r", 1), ("_l", -1)):
            self.bone(name + s, parent + s[1:] if parent.endswith("_") else parent, (x * sx, y, z))

    def piece(self, res=0.025, k=0.05, mat="cloth", surf="ink", tris=None, param=0.0, soft=0.012):
        p = Piece(self, res, k, mat, surf, tris, param, soft)
        self.pieces.append(p)
        return p

    def raw(self, V, F, C, N=None, bone="root", mat="matte", surf="ink", param=0.0, W=None, ao=None):
        """直接加入做好的網格（硬邊物件）。給了 ao 就會再疊上其他形體造成的遮蔽"""
        self.raws.append((np.array(V, float), np.array(F, int), np.array(C, float), N, bone, mat, surf, param, W, ao))

    def bake(self):
        """回傳 {surf: (V,N,C,F,W,mat,param)}"""
        self.pieces = [p for p in self.pieces if p.prims]
        out = {}
        parts = []
        for p in self.pieces:
            V, N, C, F, W = p.mesh()
            parts.append([p.surf, V, N, C, F, W, np.full(len(V), MATS[p.mat]), np.full(len(V), p.param)])
        # 環境遮蔽：往法線方向量到最近表面的距離
        solids = [p for p in self.pieces if p.surf == "ink" and p.param != 0.9]      # 貼在表面的細節不投影
        def occlusion(V, N):
            occ = np.zeros(len(V))
            for h, w in ((0.04, 0.4), (0.10, 0.35), (0.22, 0.25)):
                h *= max(self.height, 0.6) ** 0.5
                P = V + N * h
                d = np.min([p.field(P) for p in solids], 0) if solids else np.full(len(V), h)
                occ += w * np.clip(1 - d / h, 0, 1)
            floor = np.clip(1 - V[:, 1] / 0.25, 0, 1) * 0.25 * np.clip(0.6 - N[:, 1], 0, 1) if not self.floating else 0
            return np.clip(1 - occ * 0.95 - floor, 0.15, 1)
        for q in parts:
            q.append(occlusion(q[1], q[2]))
        for V, F, C, N, bone, mat, surf, param, W, ao in self.raws:
            if N is None:
                V, F, C, N = flat(V, F, C)
            if W is None:
                W = np.zeros((len(V), len(self.bones)))
                W[:, self.names[bone]] = 1
            elif W.shape[1] < len(self.bones):            # 之後才加的骨頭
                W = np.pad(W, ((0, 0), (0, len(self.bones) - W.shape[1])))
            parts.append([surf, V, N, C, F, W, np.full(len(V), MATS[mat]), np.full(len(V), param), np.ones(len(V)) if ao is None else np.clip(occlusion(V, N) * ao, 0.15, 1)])
        for surf in dict.fromkeys(q[0] for q in parts):
            sel = [q for q in parts if q[0] == surf]
            off, Fs = 0, []
            for q in sel:
                Fs.append(q[4] + off)
                off += len(q[1])
            out[surf] = tuple(np.concatenate([q[i] for q in sel]) for i in (1, 2, 3)) + (np.concatenate(Fs),) + tuple(
                np.concatenate([q[i] for q in sel]) for i in (5, 6, 7, 8))
        return out


def flat(V, F, C):
    """拆開頂點，讓每個面有自己的法線"""
    V2 = V[F].reshape(-1, 3)
    C2 = (C[F] if C.ndim == 2 and len(C) == len(V) else np.repeat(C, 3, 0) if C.ndim == 2 else np.tile(C, (len(F) * 3, 1))).reshape(-1, 3)
    n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
    return V2, np.arange(len(V2)).reshape(-1, 3), C2, np.repeat(n, 3, 0)
