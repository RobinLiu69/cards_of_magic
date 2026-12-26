"""人物：七頭身、有骨架站姿的人體。衣服用一片片的布（cloth）披在身上，不用圓錐。

臉只交代大的面與黑影，像木刻插畫：眉骨、鼻樑、顴骨、下顎，加上一道眼影。
座標以 2.4 高的成人為準；head 內的座標以頭部中心為原點。
"""
import numpy as np
from .sdf import *

GOLD, SILVER, INK = "#c79a3e", "#b9c0ce", "#17141f"


def unit(v):
    v = np.array(v, float)
    return v / max(np.linalg.norm(v), 1e-9)


def ik(a, b, l1, l2, pole):
    """兩段骨頭：由 a 伸到 b，關節往 pole 方向彎"""
    a, b = np.array(a, float), np.array(b, float)
    d = b - a
    L = min(np.linalg.norm(d), (l1 + l2) * 0.999)
    d = unit(d)
    x = (l1 * l1 - l2 * l2 + L * L) / (2 * L)
    h = np.sqrt(max(l1 * l1 - x * x, 0))
    p = np.array(pole, float)
    p = unit(p - d * (p @ d))
    return a + d * x + p * h, a + d * L


def folds(u, n, seed=0, sharp=0.75):
    """布紋：圓的稜、尖的谷。回傳 -1..1"""
    r = np.random.default_rng(seed)
    out = 0
    tot = 0
    for f, a in ((n, 1.0), (n * 1.7 + 0.3, 0.45), (n * 0.55 + 0.2, 0.6)):
        out = out + a * (2 * np.abs(np.sin(np.pi * (f * u + r.random()))) ** sharp - 1)
        tot += a
    return out / tot * 1.4


def cloth(m, fn, col, lining=None, nu=40, nv=22, u=(0, 1), v=(0, 1), bone="chest", trim=None, side=None, th=0.010, mat="cloth", valley=0.42, flip=False):
    """一片有厚度的布。fn(u,v)->(P, w)，w 為布紋高低（用來加深谷底）。
    trim=(寬, 顏色) 下緣滾邊；side=(寬, 顏色) 左右緣滾邊；bone 可為 callable(P,u,v)->{骨:權重}"""
    lining = shade(col, 0.62) if lining is None else rgb(lining)
    us, vs = [u[0], u[1]], [v[0], v[1]]
    if side:
        us = [u[0], u[0] + side[0], u[1] - side[0], u[1]]
    if trim:
        vs = [v[0], v[1] - trim[0], v[1]]

    def ev(U, V):
        P, w = fn(U, np.clip(V, v[0], v[1]))
        return P, np.broadcast_to(w, U.shape)

    def add(P, N, C, w, U, V, F):
        n = len(P)
        if callable(bone):
            W = np.zeros((n, len(m.bones)))
            for k, x in bone(P, U, V).items():
                W[:, m.names[k]] += x
        else:
            W = np.zeros((n, len(m.bones)))
            W[:, m.names[bone]] = 1
        fnrm = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
        if (np.einsum("ij,ij->i", fnrm, N[F[:, 0]]) > 0).mean() < 0.5:
            F = F[:, ::-1]
        m.raw(P, F, np.tile(rgb(C), (n, 1)), N, "root", mat, "ink", 0.0, W, 1 - valley * np.clip(0.5 - 0.5 * w, 0, 1) ** 1.6)

    e = 2e-3
    for i in range(len(us) - 1):
        for j in range(len(vs) - 1):
            a = max(2, int(np.ceil(nu * (us[i + 1] - us[i]) / (u[1] - u[0])))) + 1
            b = max(2, int(np.ceil(nv * (vs[j + 1] - vs[j]) / (v[1] - v[0])))) + 1
            U, V = np.meshgrid(np.linspace(us[i], us[i + 1], a), np.linspace(vs[j], vs[j + 1], b), indexing="ij")
            U, V = U.ravel(), V.ravel()
            P, w = ev(U, V)
            du = ev(U + e, V)[0] - ev(U - e, V)[0]
            dv = ev(U, V + e)[0] - ev(U, V - e)[0]
            N = np.cross(du, dv)
            ln = np.linalg.norm(N, axis=1, keepdims=True)
            N = np.where(ln > 1e-10, N / np.maximum(ln, 1e-12), (0.0, 1.0, 0.0))
            if flip:
                N = -N
            q = np.array([(x * b + y, (x + 1) * b + y, (x + 1) * b + y + 1, x * b + y + 1) for x in range(a - 1) for y in range(b - 1)])
            F = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
            c = trim[1] if trim and j == len(vs) - 2 else side[1] if side and i in (0, 2) else col
            t = th * np.clip((V - v[0]) / 0.08 + 0.3, 0.3, 1)[:, None] / 2
            add(P + N * t, N, c, w, U, V, F)
            add(P - N * t, -N, lining, -w, U, V, F.copy())
            for on, sel, T in ((j == len(vs) - 2, np.arange(a) * b + b - 1, dv), (i == 0, np.arange(b), -du), (i == len(us) - 2, (a - 1) * b + np.arange(b), du)):
                if not on:
                    continue
                k = len(sel)
                T = T[sel] / np.maximum(np.linalg.norm(T[sel], axis=1, keepdims=True), 1e-9)
                PP = np.concatenate([P[sel] + N[sel] * t[sel], P[sel] - N[sel] * t[sel]])
                F2 = np.array([f for x in range(k - 1) for f in ((x, x + 1, k + x + 1), (x, k + x + 1, k + x))])
                add(PP, np.concatenate([T, T]), c, np.concatenate([w[sel]] * 2), np.concatenate([U[sel]] * 2), np.concatenate([V[sel]] * 2), F2)


def xform(shape, R, t):
    """把形狀由局部座標搬到世界座標"""
    f, lo, hi = shape
    t = np.array(t, float)
    c = np.array([[x, y, z] for x in (lo[0], hi[0]) for y in (lo[1], hi[1]) for z in (lo[2], hi[2])]) @ R.T + t
    return (lambda P: f((P - t) @ R)), c.min(0), c.max(0)


class Head:
    """頭部局部座標的包裝：add/cut/paint 都會自動轉到世界座標"""

    def __init__(self, fig, *a, **k):
        self.p, self.fig, self.bone = fig.m.piece(*a, **k), fig, "head"

    def _m(self, shape, mirror):
        out = [shape]
        if mirror:
            f, lo, hi = shape
            out.append(((lambda P: f(P * np.array([-1, 1, 1]))), np.array([-hi[0], lo[1], lo[2]]), np.array([-lo[0], hi[1], hi[2]])))
        return [xform(s, self.fig.hR, self.fig.hc) for s in out]

    def add(self, shape, col="#888888", k=None, mirror=False, bone=None):
        for s in self._m(shape, mirror):
            self.p.add(s, col, bone or self.bone, k)
        return self

    def cut(self, shape, k=0.01, mirror=False):
        for s in self._m(shape, mirror):
            self.p.cut(s, k)
        return self

    def paint(self, shape, col, soft=0.0, mirror=False):
        if callable(shape):
            f = shape
            self.p.paint(lambda P: f((P - self.fig.hc) @ self.fig.hR), col, soft)
            if mirror:
                self.p.paint(lambda P: f(((P - self.fig.hc) @ self.fig.hR) * np.array([-1, 1, 1])), col, soft)
            return self
        for s in self._m(shape, mirror):
            self.p.paint(s, col, soft)
        return self


    def lay(self, pts, lift=0.0, n=0):
        """把局部座標的點沿 +z 貼到這塊表面上（皺紋、眉毛、雀斑用）"""
        q = np.atleast_2d(np.array(pts, float))
        if n:
            q = spline(q, n)
        q = q.copy()
        q[:, 2] = -0.24
        for _ in range(40):
            q[:, 2] += np.clip(self.p.field(q @ self.fig.hR.T + self.fig.hc), -0.02, 0.05) * 0.85
        q[:, 2] -= lift
        return q


class Figure:
    def __init__(self, name, height=2.4, skin="#dfb491", hips=(0, 1.22, 0), chest=(0, 1.70, 0), head=(0, 2.21, -0.03), look=(0, 0, 0),
                 foot_r=(0.16, 0.06, 18), foot_l=(-0.14, -0.16, -8), shoulder=0.225, bulk=1.0, waist=1.0, rig="mage", lod=1.0, heel=0.0, floating=False, **extras):
        """foot_*=(x, z, 外八角度)；look=(仰, 轉, 傾) 度"""
        self.m = m = Model(name, height, rig, floating, weld=0.035, **extras)
        self.skin, self.bulk, self.waist, self.lod = rgb(skin), bulk, waist, lod
        self.hip, self.ch = np.array(hips, float), np.array(chest, float)
        self.hc, self.hR = np.array(head, float), rot(look)
        self.wst = self.hip * 0.55 + self.ch * 0.45 + (0, 0.0, 0)
        m.bone("hips", "root", self.hip)
        m.bone("skirt", "hips", self.hip + (0, 0.10, 0))
        m.bone("chest", "hips", self.wst)
        m.bone("head", "chest", self.hc + (0, -0.16, 0.03))
        m.bone("cape", "chest", self.ch + (0, 0.22, 0.10))
        m.bone("cape2", "cape", self.ch + (0, -0.45, 0.22))
        self.sh, self.arm, self.leg, self.grip = {}, {}, {}, {}
        sides = (("r", 1, foot_r), ("l", -1, foot_l))
        L = max(np.linalg.norm(self.hip + (0.092 * sx * bulk - ft[0], -0.13 - heel, -ft[1])) for _, sx, ft in sides) * 1.008
        for s, sx, ft in sides:
            j = self.hip + np.array((0.092 * sx * bulk, -0.03, 0))
            an = np.array((ft[0], 0.10 + heel, ft[1]))
            yaw = np.radians(ft[2])
            fwd = np.array((np.sin(yaw), 0, -np.cos(yaw)))
            kn, an = ik(j, an, L * 0.508, L * 0.492, fwd + (0, 0, -0.2))
            m.bone("leg_up_" + s, "hips", j)
            m.bone("leg_lo_" + s, "leg_up_" + s, kn)
            m.bone("foot_" + s, "leg_lo_" + s, an)
            self.leg[s] = (j, kn, an, fwd)
            self.sh[s] = self.ch + np.array((shoulder * sx, 0.215, 0.0))

    # ---- 身體
    def legs(self, trouser="#3a3a48", boot="#3a2a20", cuff=None, boot_h=0.30, r=1.0, tris=1700, sole="#1c1614", mat="cloth", boot_mat="matte"):
        b = self.bulk * r
        p = self.m.piece(0.02 / self.lod ** 0.5, 0.03, mat, "ink", int(tris * self.lod), soft=0.004)
        q = self.m.piece(0.017 / self.lod ** 0.5, 0.022, boot_mat, "ink", int(tris * 0.8 * self.lod), soft=0.004)
        for s in "rl":
            j, kn, an, fwd = self.leg[s]
            calf = kn + (an - kn) * 0.33 - fwd * 0.016
            p.add(tube([j, j + (kn - j) * 0.45 + fwd * 0.012, kn], [0.102 * b, 0.092 * b, 0.066 * b], 3), trouser, "leg_up_" + s)
            p.add(tube([kn, calf, an], [0.064 * b, 0.068 * b, 0.046 * b], 3), trouser, "leg_lo_" + s, 0.02)
            top = an + unit(kn - an) * boot_h
            q.add(tube([top, an + unit(kn - an) * boot_h * 0.45 - fwd * 0.008, an], [0.078 * b, 0.068 * b, 0.052 * b], 3), boot, "leg_lo_" + s)
            g = np.array((an[0], 0, an[2]))
            q.add(tube([an + (0, -0.02, 0), g + (0, 0.055, 0) - fwd * 0.045], [0.052 * b, 0.046]), boot, "foot_" + s)
            q.add(tube([g + (0, 0.075, 0) + fwd * 0.02, g + (0, 0.05, 0) + fwd * 0.12, g + (0, 0.038, 0) + fwd * 0.20], [0.052, 0.047, 0.032], 3), boot, "foot_" + s, 0.03)
            if cuff:
                q.paint(lambda P, t=top, a=an: -((P - t) @ unit(kn - a)) - 0.045 if False else 0.045 - ((P - a) @ unit(t - a) - boot_h + 0.09), cuff)
        q.paint(lambda P: P[:, 1] - 0.018, sole)
        return p, q

    def torso(self, col, tris=2600, k=0.06, mat="cloth", open_v=None, inner="#e3d8bf", skirt=None):
        """上身。open_v=(領口寬, 收合高) 露出內襯；skirt=(長, 顏色) 短上衣下襬"""
        b, w = self.bulk, self.waist
        p = self.m.piece(0.019 / self.lod ** 0.5, k, mat, "ink", int(tris * self.lod), soft=0.004)
        c, h, ws = self.ch, self.hip, self.wst
        p.add(ell(h + (0, 0.0, 0.005), (0.158 * b, 0.125, 0.122 * b)), col, "hips")
        p.add(ell(ws, (0.138 * b * w, 0.17, 0.103 * b * w)), col, ("hips", "chest", ws[1] - 0.1, ws[1] + 0.08))
        p.add(ell(c + (0, 0.02, 0.0), (0.186 * b, 0.215, 0.135 * b)), col, "chest", 0.08)
        p.add(tube([self.sh["l"] + (0.02, -0.01, 0), c + (0, 0.245, 0.015), self.sh["r"] + (-0.02, -0.01, 0)], [0.07 * b, 0.075, 0.07 * b], 3), col, "chest", 0.07)
        if open_v:
            wd, y = open_v
            top = c[1] + 0.27
            f = lambda P: np.maximum(np.abs(P[:, 0] - (h[0] + (c[0] - h[0]) * smooth(h[1], c[1], P[:, 1]))) - wd * np.clip((P[:, 1] - y) / (top - y), 0, 1) - 0.004, P[:, 2] - c[2] + 0.02)
            p.paint(f, inner)
        self.body = p
        return p

    def neck(self, col=None):
        p = self.m.piece(0.016 / self.lod ** 0.5, 0.02, "skin" if col is None else "matte", "ink", int(300 * max(self.lod, 0.5)))
        p.add(tube([self.ch + (0, 0.24, 0.02), self.hc + (0, -0.10, 0.035)], [0.062 * self.bulk, 0.056 * self.bulk]), shade(self.skin if col is None else col, 0.90), ("chest", "head", self.hc[1] - 0.22, self.hc[1] - 0.12))

    def arm_to(self, s, wrist, pole=(0.6, -1, 0.5), l1=0.345, l2=0.325):
        """手腕位置（世界座標）；pole 為手肘彎的方向（以右手為準，左手鏡射）"""
        sx = 1 if s == "r" else -1
        el, wr = ik(self.sh[s], wrist, l1, l2, np.array(pole, float) * (sx, 1, 1))
        self.m.bone("arm_" + s, "chest", self.sh[s])
        self.m.bone("fore_" + s, "arm_" + s, el)
        self.m.bone("hand_" + s, "fore_" + s, wr)
        self.arm[s] = (self.sh[s], el, wr)
        return el, wr

    def sleeve(self, s, col, r=(0.074, 0.056, 0.044), cuff=None, tris=900, mat="cloth", puff=0.0, bare=None):
        """合身的袖子；cuff=(長, 顏色) 反摺袖口；bare 為前臂露出的膚色"""
        sh, el, wr = self.arm[s]
        b = self.bulk
        sx = 1 if s == "r" else -1
        p = self.m.piece(0.017 / self.lod ** 0.5, 0.03, mat, "ink", int(tris * self.lod), soft=0.004)
        p.add(tube([sh + (-0.045 * sx, 0.0, 0), sh, sh + (el - sh) * 0.5, el], [0.070 * b, (r[0] + puff) * b, (r[0] * 0.92 + puff * 0.6) * b, r[1] * b], 3), col, "arm_" + s)
        d = unit(wr - el)
        p.add(tube([el, el + (wr - el) * 0.4, wr - d * 0.02], [r[1] * b, r[1] * 1.04 * b, r[2] * b], 3), col if bare is None else bare, "fore_" + s, 0.02)
        if cuff:
            q = self.m.piece(0.014 / self.lod ** 0.4, 0.006, mat, "ink", int(260 * max(self.lod, 0.5)))
            q.add(tube([wr - d * cuff[0], wr - d * 0.012], [r[2] * 1.32 * b, r[2] * 1.42 * b]), cuff[1], "fore_" + s)
        return p

    def wide_sleeve(self, s, col, r0=0.062, r1=0.15, droop=0.20, start=0.05, lining=None, trim=None, nu=26, nv=14, seed=1, n=5):
        """寬袖：從前臂中段散開、下緣往下垂的一片布"""
        sh, el, wr = self.arm[s]
        d = unit(wr - el)
        a0 = el + (wr - el) * start
        ln = np.linalg.norm(wr - a0) + 0.03
        up = np.array((0, 1.0, 0)) if abs(d[1]) < 0.9 else np.array((0, 0, 1.0))
        y = unit(up - d * (up @ d))
        x = np.cross(d, y)
        b = self.bulk

        def fn(U, V):
            a = U * 2 * np.pi
            w = np.interp(np.cos(np.pi * U * 2 * 1), [-1, 1], [1, 1]) * folds(U, n, seed)
            r = (r0 + (r1 - r0) * V ** 1.5) * b * (1 + 0.16 * V * w)
            low = np.clip(-np.cos(a), 0, 1) ** 1.4
            P = a0 + d * (V * ln)[:, None] + (y * np.cos(a)[:, None] + x * np.sin(a)[:, None]) * r[:, None]
            P[:, 1] -= droop * V ** 1.7 * low
            return P, w * V
        cloth(self.m, fn, col, lining, nu, nv, bone="fore_" + s, trim=trim, th=0.012)

    def hand(self, s, pose="grip", axis=(0, 1, 0), palm=None, col=None, tris=700, curl=0.35):
        """手：grip 握住沿 axis 的東西（握點存在 self.grip[s]）、open 張開、point 食指前伸、fist 握拳"""
        sh, el, wr = self.arm[s]
        sx = 1 if s == "r" else -1
        c = self.skin if col is None else rgb(col)
        d = unit(wr - el)
        a = unit(axis)
        a = unit(a - d * (a @ d)) if abs(a @ d) < 0.97 else unit(np.cross(d, (1, 0, 0)))
        n = unit(np.cross(d, a))
        want = np.array((-sx, 0, 0.0)) if palm is None else np.array(palm, float)
        if n @ want < 0:
            n = -n
        k = 1.12
        p = self.m.piece(0.0095 / self.lod ** 0.4, 0.010, "skin" if col is None else "matte", "ink", int(tris * max(self.lod, 0.35)))
        R = np.stack([a, d, n], 1)
        deg = _euler(R)
        p.add(tube([wr - d * 0.035, wr + d * 0.02], [0.031 * k, 0.030 * k]), c, "hand_" + s)
        p.add(box(wr + d * 0.052 * k, (0.040 * k, 0.040 * k, 0.017 * k), 0.013, deg), c, "hand_" + s, 0.018)
        base = wr + d * 0.088 * k
        for i in range(4):
            o = a * (1.5 - i) * 0.0205 * k
            l = (0.92, 1.0, 0.95, 0.80)[i] * k
            r = 0.0115 * k
            if pose == "point" and i == 0:
                pts = [base + o, base + o + d * 0.045 * l, base + o + d * 0.092 * l]
            elif pose in ("grip", "fist", "point"):
                pts = [base + o, base + o + d * 0.024 * l + n * 0.024, base + o + n * 0.050 - d * 0.004, base + o + n * 0.048 - d * 0.034]
            else:
                q = curl
                pts = [base + o, base + o * 1.25 + (d * np.cos(q) + n * np.sin(q)) * 0.045 * l, base + o * 1.4 + (d * np.cos(q) + n * np.sin(q)) * 0.045 * l + (d * np.cos(q * 2.4) + n * np.sin(q * 2.4)) * 0.045 * l]
            p.add(tube(pts, [r * 1.1] * (len(pts) - 1) + [r * 0.8], 2), c, "hand_" + s, 0.006)
        t0 = wr + d * 0.03 + a * 0.036
        if pose in ("grip", "fist", "point"):
            pts = [t0, t0 + d * 0.035 + a * 0.008 + n * 0.030, t0 + d * 0.050 - a * 0.012 + n * 0.055]
        else:
            pts = [t0, t0 + d * 0.030 + a * 0.032 + n * 0.012, t0 + d * 0.062 + a * 0.050 + n * 0.018]
        p.add(tube(pts, [0.016 * k, 0.0135 * k, 0.010 * k], 3), c, "hand_" + s, 0.012)
        self.grip[s] = wr + d * 0.074 * k + n * 0.034
        self.axis = a
        return p

    # ---- 臉
    def face(self, seed=0, **o):
        """自然的臉。每個人給自己的比例，左右再各自偏一點（seed 決定偏法）。

        形狀：wide 臉寬、long 下半臉長、jaw 下顎角寬、chin=(寬, 前凸)、cheek 顴骨、hollow 兩頰凹陷、ridge 眉骨、fore 額頭高
        鼻：nose=(長, 寬, 高挺, 鷹鉤, 歪斜)　眼：eye 虹膜色、eye_w 寬、eye_x 眼距、tilt 眼尾上揚、lids=(右, 左) 張開程度、bags 眼袋
        眉：brow 顏色、thick 粗、arch 拱、mood 壓眉(+)／揚起內側(-)、raise_=(右, 左) 單邊挑眉
        嘴：lips 顏色、full 厚度、mouth_w、smile=(右, 左) 嘴角、part 微張　其他：age、freckles、stubble、blush
        """
        g = dict(wide=1.0, long=1.0, jaw=1.0, chin=(1.0, 0.0), cheek=1.0, hollow=0.0, ridge=1.0, fore=1.0, nose=(1.0, 1.0, 1.0, 0.0, 0.0),
                 eye="#4a5a66", eye_w=1.0, eye_x=1.0, tilt=0.0, lids=(1.0, 1.0), bags=0.0, brow="#3a2a22", thick=1.0, arch=1.0, mood=0.0, raise_=(0.0, 0.0),
                 lips="#b0695a", full=1.0, mouth_w=1.0, smile=(0.0, 0.0), part=0.0, age=0.0, freckles=0, stubble=None, blush=1.0, ears=1.0, shadow=None, tris=5200)
        g.update(o)
        lod, c, hero = self.lod, self.skin, self.lod >= 0.9
        rn = np.random.default_rng(seed + 7)
        J = lambda a: rn.uniform(-a, a)                     # 兩側各自的小偏差
        W, L = g["wide"], g["long"]
        Y = lambda y: y * L if y < -0.03 else y
        bend = J(0.0022) + g["nose"][4]
        cx = lambda y: bend * np.clip((0.01 - y) / 0.06, 0, 1.2) + J(0.0)      # 中線微微歪斜
        sx = (1, -1)
        p = Head(self, 0.0066 if hero else 0.0115, 0.022, "skin", "ink", int(g["tris"] * lod), soft=0.010)
        p.add(ell((0, 0.043, 0.022), (0.106 * W, 0.112 * g["fore"], 0.131)), c)
        p.add(ell((cx(-0.05) * 0.5, Y(-0.048), -0.022), (0.083 * W, 0.103 * L, 0.086)), c, 0.035)
        for s in sx:
            p.add(ell(((0.068 * g["jaw"] + J(0.0025)) * W * s, Y(-0.084) + J(0.002), 0.004), (0.022, 0.034, 0.036)), c, 0.040)
            if g["cheek"] > 0:
                p.add(ell(((0.055 + J(0.0015)) * W * s, -0.031 + J(0.002), -0.064), (0.029 * g["cheek"], 0.021, 0.029)), c, 0.030)
        cw, cf = g["chin"]
        ccx = cx(-0.15) + J(0.002)
        p.add(ell((ccx, Y(-0.140), -0.080 - cf), (0.027 * cw, 0.021, 0.024)), c, 0.030)
        p.add(ell((cx(-0.09), Y(-0.088), -0.086), (0.036, 0.032, 0.029)), c, 0.022)            # 口鼻部
        for s in sx:
            y = 0.031 + J(0.0012)
            p.add(tube([(0.012 * s, y - 0.002, -0.106), (0.040 * s, y + 0.002, -0.103), (0.074 * W * s, y - 0.007, -0.076)], [0.009 * g["ridge"], 0.0115 * g["ridge"], 0.009], 3), c, 0.020)
            if g["hollow"]:
                p.cut(ell((0.082 * W * s, Y(-0.078), -0.078), (0.016, 0.034, 0.020)), 0.016 + 0.020 * g["hollow"])
        nl, nw, nh, hump, _ = g["nose"]
        ny = -0.012 - 0.036 * nl
        tip = np.array((cx(ny), ny, -0.121 - 0.019 * nh))
        p.add(tube([(0, 0.020, -0.103), (cx(-0.01), -0.008, -0.1085 - 0.006 * nh - 0.006 * hump), (cx(-0.03), ny * 0.72, -0.1165 - 0.0115 * nh - 0.004 * hump), tip], [0.0085, 0.0082 * (0.6 + 0.4 * nw), 0.0088 * (0.5 + 0.5 * nw), 0.0112 * (0.55 + 0.45 * nw)], 4), c, 0.012)
        for s in sx:
            p.add(ell((tip[0] + (0.0115 * nw + J(0.0006)) * s, ny - 0.0045 + J(0.0008), tip[2] + 0.015), (0.0078 * nw, 0.0070, 0.0095)), c, 0.007)
            p.cut(ell((tip[0] + 0.0066 * nw * s, ny - 0.0125, tip[2] + 0.0135), (0.0036 * nw, 0.0026, 0.0050)), 0.002)
        # 眼窩
        E = {}
        for i, s in enumerate(sx):
            e = np.array(((0.0345 * g["eye_x"] + J(0.0007)) * s, -0.0015 + J(0.0011), -0.0800))
            E[s] = e
            p.cut(ell(e + (0.002 * s, 0.003, -0.0215), (0.0250 * g["eye_w"], 0.0165, 0.0125), (0, -16 * s, 0)), 0.013)
        # 耳朵
        if g["ears"]:
            for s in sx:
                k = g["ears"] * (1 + J(0.05))
                p.add(ell((0.104 * W * s, -0.016 + J(0.003), 0.016), (0.0085, 0.031 * k, 0.019 * k), (0, 20 * s * k, -8 * s)), mix(c, "#c0604a", 0.14), 0.006)
                p.cut(ell((0.114 * W * s, -0.014, 0.010), (0.006, 0.019 * k, 0.010 * k), (0, 20 * s, -8 * s)), 0.005)
        # 膚色：鼻頭、兩頰、眼周、唇周
        warm, deep = mix(c, "#c8533c", 0.24 * g["blush"]), mix(shade(c, 0.74), "#8a4a48", 0.28)
        for s in sx:
            p.paint(ell((0.055 * W * s, Y(-0.046) + J(0.004), -0.085), (0.030, 0.024, 0.04)), warm, 0.034)
            p.paint(ell(E[s] + (-0.001 * s, 0.009, -0.024), (0.0165, 0.0058, 0.016)), mix(c, deep, 0.62) if g["shadow"] is None else g["shadow"], 0.009)
            if g["bags"]:
                p.paint(ell(E[s] + (0.001 * s, -0.0125, -0.02), (0.018, 0.0052, 0.03)), mix(c, "#7a4a5a", 0.45 * g["bags"]), 0.008)
            p.paint(ell((0.108 * W * s, -0.016, 0.012), (0.02, 0.03, 0.02)), warm, 0.02)
        p.paint(ell(tip, (0.016 * nw, 0.012, 0.014)), warm, 0.014)
        for s in sx:
            p.paint(ell((tip[0] + 0.0066 * nw * s, ny - 0.0110, tip[2] + 0.0125), (0.0040 * nw, 0.0026, 0.006)), shade(deep, 0.45), 0.002)
        if g["stubble"] is not None:
            f = lambda P: np.maximum(np.maximum(P[:, 1] - Y(-0.066) - 0.9 * np.clip(np.abs(P[:, 0]) - 0.028, 0, 1), P[:, 2] - 0.012), -(np.hypot(P[:, 0] / 0.026, (P[:, 1] - Y(-0.096)) / 0.011) - 1) * 0.012)
            p.paint(f, mix(c, g["stubble"], 0.20), 0.030)
        self.facep = p
        # ---- 眼睛
        ew = 0.0212 * g["eye_w"]
        ball = Head(self, 0.0026 if hero else 0.0045, 0.0, "matte", "ink", 420 if hero else 160, param=0.9)
        lid = Head(self, 0.0027 if hero else 0.0045, 0.003, "skin", "ink", 1500 if hero else 420, soft=0.003, param=0.9)
        line = Head(self, 0.0021 if hero else 0.0036, 0.0015, "matte", "ink", 1500 if hero else 460, param=0.9)
        iris = rgb(g["eye"])
        # 皺紋與雀斑：貼著皮膚走的細線
        a = g["age"]
        ln = mix(shade(c, 0.62), "#6a3a38", 0.3)
        wr = lambda pts, r, k=0.24: line.add(tube(p.lay(pts, 0.0001, 5), np.interp(np.linspace(0, 1, len(spline(np.atleast_2d(np.array(pts, float)), 5))), [0, 0.35, 1], [r * 0.4, r, r * 0.3]), 2), mix(c, ln, k + 0.16 * a))
        if a > 0:
            for s in sx:
                q = J(0.003)
                wr([(0.019 * nw * s, ny - 0.002, 0), (0.032 * s, Y(-0.076) + q, 0), (0.036 * s, Y(-0.104) + q * 2, 0)], 0.0008 + 0.0005 * a)
                for t in range(2 if a < 0.8 else 3):
                    wr([E[s] + (0.025 * s, 0.002 - t * 0.005, 0), E[s] + (0.036 * s, 0.006 - t * 0.009 + J(0.003), 0)], 0.0008 + 0.0004 * a)
            for t in range(int(round(a * 3))):
                q = J(0.003)
                wr([(-0.040 + J(0.012), 0.056 + t * 0.013, 0), (J(0.01), 0.058 + t * 0.013 + q, 0), (0.040 + J(0.012), 0.055 + t * 0.013 + q, 0)], 0.0008 + 0.0004 * a)
        for _ in range(g["freckles"]):
            x, y = rn.uniform(-0.060, 0.060), rn.uniform(-0.050, -0.018)
            line.add(ell(p.lay([(x, y + 0.010 * (abs(x) < 0.015), 0)])[0], rn.uniform(0.0011, 0.0019)), mix(c, "#8a4a2c", rn.uniform(0.30, 0.55)))
        for i, s in enumerate(sx):
            e, op = E[s], g["lids"][i]
            tl = g["tilt"] + J(1.6)
            hu, hl = 0.0067 * op + 0.0004, 0.0042 * min(op, 1.15) + 0.0005
            R = rot((0, -13 * s, tl * s))
            M = lambda sh, e=e, R=R: xform(sh, R, e)
            ball.add(ell(e, (0.0190 * g["eye_w"] ** 0.5, 0.0140, 0.0145), (0, -13 * s, 0)), "#e9e0d2")
            gz = np.array((J(0.0006), -0.0002, 0))
            P0 = R @ np.array((0, 0, -0.0135)) + e + gz
            ball.paint(ell(P0, (0.0073, 0.0076, 0.006)), shade(iris, 0.55))
            ball.paint(ell(P0 + (0, -0.0008, -0.0004), (0.0060, 0.0060, 0.006)), iris)
            ball.paint(ell(P0 + (0, 0, -0.0005), (0.0029, 0.0031, 0.006)), "#120f14")
            ball.paint(ell(P0 + (0.0024, 0.0027, 0), (0.0016, 0.0016, 0.005)), "#ffffff")
            x = lambda t, s=s: t * s
            up = [(x(-ew), -0.0012), (x(-ew * 0.62), hu * 0.66), (x(-ew * 0.12), hu), (x(ew * 0.45), hu * 0.80), (x(ew), 0.0008)]
            lo = [(x(ew * 0.52), -hl * 0.86), (x(0.0), -hl), (x(-ew * 0.55), -hl * 0.70)]
            Z = lambda a: 0.0152 * np.sqrt(np.clip(1 - (a[0] / 0.0255) ** 2 - (a[1] / 0.0170) ** 2, 0.02, 1))
            lid.add(ell(e, (0.0245 * g["eye_w"], 0.0168, 0.0160), (0, -13 * s, tl * s)), mix(c, deep, 0.30))
            lid.cut(M(poly((0, 0, -0.012), up + lo, 0.012, r=0.0)), 0.0012)
            w3 = lambda pts, dz=0.0007, e=e, R=R: [R @ np.array((a[0], a[1], -Z(a) - dz)) + e for a in pts]
            line.add(tube(w3(up), [0.0008, 0.0013, 0.0017, 0.0018, 0.0011], 4), "#2a1b1c")                    # 睫毛線
            line.add(tube(w3([(x(ew), 0.0008), (x(ew * 1.16), 0.0032 + 0.0002 * tl)]), [0.0011, 0.0003]), "#2a1b1c")
            line.add(tube(w3([(x(ew * 0.9), -0.0004)] + lo, 0.0002), [0.0007, 0.0007, 0.0006, 0.0004], 3), mix(ln, "#3a2020", 0.3))
            line.add(tube(w3([(x(-ew * 0.8), hu * 0.66 + 0.0028), (x(-0.001), hu + 0.0038), (x(ew * 0.75), hu * 0.80 + 0.0026)], 0.0001), [0.0003, 0.0008, 0.0004], 4), ln)      # 雙眼皮褶
            # 眉毛：幾束順著生長方向的短毛
            by = 0.0275 + g["raise_"][i] * 0.006 + J(0.0012)
            m0 = g["mood"]
            pts = np.array([(0.0125, by - 0.0042 * m0 - 0.001, -0.1165), (0.026, by + 0.0040 * g["arch"] - 0.0012 * m0, -0.1160), (0.043, by + 0.0062 * g["arch"], -0.1085), (0.060, by - 0.0006 + 0.0016 * m0, -0.0935)])
            pts[:, 0] *= g["eye_x"] ** 0.5
            for k in range(4 if hero else 2):
                off = (k - 1.5 if hero else k - 0.5) * 0.0019 * g["thick"]
                q = pts.copy()
                q[:, 1] += off * np.array([1.2, 1.1, 0.8, 0.2]) + rn.uniform(-0.0005, 0.0005, 4)
                q[:, 0] += k * 0.0012 + J(0.001)
                q = p.lay(q * (s, 1, 1), 0.0006, 4)
                line.add(tube(q, np.interp(np.linspace(0, 3, len(q)), range(4), [0.0015, 0.0024, 0.0021, 0.0006]) * (0.7 + 0.3 * g["thick"]) * (1 if hero else 1.5), 2), shade(g["brow"], rn.uniform(0.85, 1.12)))
        # ---- 嘴
        mw = 0.0255 * g["mouth_w"]
        mx, my = cx(-0.095) + J(0.0008), Y(-0.0955)
        cr, cl = (0.0045 * (g["smile"][0]) + J(0.0009)), (0.0045 * (g["smile"][1]) + J(0.0009))
        f, gap = g["full"], 0.0034 * g["part"]
        CR, CL = np.array((mx + mw, my + cr, -0.1035)), np.array((mx - mw * (1 + J(0.05)), my + cl, -0.1035))
        lp = Head(self, 0.0026 if hero else 0.0042, 0.0025, "skin", "ink", 900 if hero else 260, soft=0.003, param=0.9)
        lc, lc2 = mix(g["lips"], c, 0.28), mix(g["lips"], c, 0.42)
        z0 = -0.1135
        lp.add(tube([CR, (mx + mw * 0.45, my + 0.0030 * f + gap * 0.3, z0 - 0.0012), (mx + 0.0045, my + 0.0050 * f + gap * 0.4, z0 - 0.0030), (mx, my + 0.0038 * f + gap * 0.4, z0 - 0.0028), (mx - 0.0045, my + 0.0050 * f + gap * 0.4, z0 - 0.0030), (mx - mw * 0.45, my + 0.0030 * f + gap * 0.3, z0 - 0.0012), CL],
                    np.array([0.0010, 0.0038, 0.0045, 0.0042, 0.0045, 0.0038, 0.0010]) * (0.55 + 0.45 * f), 4), lc)
        lp.add(tube([CR, (mx + mw * 0.42, my - 0.0046 * f - gap, z0 - 0.0008), (mx, my - 0.0062 * f - gap, z0 - 0.0026), (mx - mw * 0.42, my - 0.0046 * f - gap, z0 - 0.0008), CL], np.array([0.0010, 0.0044, 0.0056, 0.0044, 0.0010]) * (0.55 + 0.45 * f), 4), lc2)
        md = [CR + (0.0010, 0, -0.0010), (mx + mw * 0.45, my - 0.0004, z0 - 0.0046), (mx, my + 0.0002 * f, z0 - 0.0064), (mx - mw * 0.45, my - 0.0004, z0 - 0.0046), CL + (-0.0010, 0, -0.0010)]
        line.add(tube(md, np.array([0.0007, 0.0010, 0.0013, 0.0010, 0.0007]) + gap * np.array([0, 0.5, 0.8, 0.5, 0]), 4), "#4a201f")
        return p

    def hair(self, col, strands, cap=True, res=0.011, k=0.012, tris=3200, seg=5, crown=1.0, back=0.0, fringe_cut=True, wild=0.006):
        """strands=[(點列, 半徑列[, 鏡射])]，座標為頭部局部。鏡射的那一側也會有自己的走向，不會真的左右對稱"""
        p = Head(self, res / self.lod ** 0.6, k, "fur", "ink", int(tris * self.lod), soft=0.003)
        if cap:
            p.add(ell((0, 0.052 * crown, 0.030), (0.117, 0.115 * crown, 0.136)), col)
            if fringe_cut:
                p.cut(box((0, -0.075, -0.115), (0.2, 0.12, 0.115), 0.0, (-14, 0, 0)), 0.012)
        r = np.random.default_rng(len(self.m.name) * 13 + ord(self.m.name[0]))
        for st in strands:
            for s in ((1, -1) if len(st) > 2 and st[2] else (1,)):
                pts = np.array(st[0], float) * (s, 1, 1)
                t = np.linspace(0, 1, len(pts))[:, None]
                pts = pts + r.normal(0, wild, pts.shape) * t
                p.add(tube(pts, np.array(st[1]) * r.uniform(0.86, 1.12), seg), shade(col, r.uniform(0.86, 1.10)), k)
        return p

    # ---- 布
    def coat_tail(self, col, y1=0.35, a=(28, 332), r=(0.165, 0.33), ez=0.84, n=6, amp=0.05, sway=(0.0, 0.10), seed=2, lining=None, trim=None, side=None, split=None, hem=None, nu=52, nv=20, y0=None, bone2="skirt", th=0.012, power=1.25):
        """腰部以下的外衣。a=(起,迄) 度，0 為正前方、180 為正後方；split=[角度…] 開衩；hem(u)->下緣加減"""
        o = self.wst + (0, -0.02, 0)
        y0 = o[1] if y0 is None else y0
        h = self.hip
        b = self.bulk * (0.5 + 0.5 * self.waist)
        cuts = [a[0]] + list(split or []) + [a[1]]
        for i, (a0, a1) in enumerate(zip(cuts[:-1], cuts[1:])):
            def fn(U, V, a0=a0, a1=a1, i=i):
                ang = np.radians(a0 + (a1 - a0) * U)
                w = folds((a0 + (a1 - a0) * U) / 360 * 3, n / 3, seed + i)
                rr = (r[0] * b + (r[1] - r[0] * b) * V ** power) + amp * V ** 0.9 * w
                bot = y1 + (hem(U) if hem else 0)
                t = smooth(0, 0.35, V)
                x0, z0 = o[0] * (1 - t) + h[0] * t, o[2] * (1 - t) + h[2] * t
                P = np.stack([x0 + rr * np.sin(ang) + sway[0] * V ** 1.7, y0 + (bot - y0) * V, z0 - rr * ez * np.cos(ang) + sway[1] * V ** 1.7], -1)
                return P, w * V ** 0.5
            cloth(self.m, fn, col, lining, max(8, int(nu * (a1 - a0) / 360)), nv, bone=lambda P, U, V: {"hips": 1 - smooth(0.0, 0.5, V), bone2: smooth(0.0, 0.5, V)}, trim=trim, side=side, th=th)

    def cape(self, col, y1=0.5, a=(75, 285), top=0.105, over=(0.285, 0.165), r1=0.42, n=5, amp=0.05, wind=(0.05, 0.30), seed=3, lining=None, trim=None, side=None, hem=None, nu=52, nv=26, y0=None, ez=0.8, th=0.012, drop=0.085, bones=("chest", "cape", "cape2")):
        """披風：由頸部越過肩膀落下。wind=(側, 後) 下緣被風帶走的距離"""
        c = self.ch
        y0 = c[1] + 0.315 if y0 is None else y0
        b = self.bulk
        s = 0.16                                              # 前 s 段是肩面

        def fn(U, V):
            ang = np.radians(a[0] + (a[1] - a[0]) * U)
            t = np.clip(V / s, 0, 1)
            f = np.clip((V - s) / (1 - s), 0, 1)
            w = folds(U * (a[1] - a[0]) / 210, n, seed)
            ex = top + (over[0] * b - top) * np.sin(t * np.pi / 2)
            zz = top + (over[1] * b - top) * np.sin(t * np.pi / 2)
            ex = ex + (r1 - over[0] * b) * f ** 1.1
            zz = zz + (r1 * ez - over[1] * b) * f ** 1.1
            m = 1 + amp / 0.3 * w * (0.25 * t + f ** 0.7)
            bot = y1 + (hem(U) if hem else 0)
            y = y0 - drop * (1 - np.cos(t * np.pi / 2)) + (bot - y0 + drop) * f
            back = np.clip(-np.cos(ang), 0, 1)
            P = np.stack([c[0] + ex * np.sin(ang) * m + wind[0] * f ** 1.6, y, c[2] + 0.015 - zz * np.cos(ang) * m + wind[1] * f ** 1.6 * (0.35 + 0.65 * back)], -1)
            return P, w * (0.3 * t + 0.7 * f ** 0.5)

        def bone(P, U, V):
            t, q = smooth(0.12, 0.35, V), smooth(0.45, 0.8, V)
            out = {}
            for b, w in zip(bones, (1 - t, t * (1 - q), t * q)):      # 同一根骨頭可能出現兩次（短披肩），權重要相加
                out[b] = out.get(b, 0) + w
            return out
        cloth(self.m, fn, col, lining, nu, nv, bone=bone, trim=trim, side=side, th=th)

    def collar(self, col, h=0.13, r=(0.085, 0.125), a=(30, 330), lining=None, trim=None, lean=0.0, pts=0.0, y0=None, nu=26, nv=6):
        """立領。pts 讓前端翹起成尖角"""
        c = self.ch + (0, 0.262, 0.012)
        if y0 is not None:
            c = np.array((c[0], y0, c[2]))
        t = self.hc - self.ch

        def fn(U, V):
            ang = np.radians(a[0] + (a[1] - a[0]) * U)
            rr = r[0] + (r[1] - r[0]) * V
            e = np.abs(U * 2 - 1) ** 5
            P = np.stack([c[0] + (rr + pts * e * V * 0.6) * np.sin(ang) + t[0] * 0.2 * V, c[1] + V * (h + pts * e), c[2] - rr * 0.95 * np.cos(ang) + (t[2] * 0.2 + lean) * V], -1)
            return P, np.zeros_like(U)
        cloth(self.m, fn, col, lining, nu, nv, bone="chest", trim=trim, th=0.012)

    def ribbon(self, pts, width, col, bone, up=(0, 1, 0), n=4, amp=0.015, lining=None, seg=8, trim=None, th=0.010, seed=1, taper=0.0):
        """飄帶（圍巾尾、聖帶、腰帶尾）：沿 pts 的一條布"""
        s = spline(pts, seg)
        T = np.gradient(s, axis=0)
        T /= np.maximum(np.linalg.norm(T, axis=1, keepdims=True), 1e-9)
        up = unit(up)
        B = np.cross(T, up)
        B /= np.maximum(np.linalg.norm(B, axis=1, keepdims=True), 1e-9)
        X = np.cross(B, T)
        k = np.linspace(0, 1, len(s))

        def at(A, V):
            return np.stack([np.interp(V, k, A[:, i]) for i in range(3)], -1)

        def fn(U, V):
            w = folds(V, n, seed) * 0.6
            wd = width * (1 - taper * V)
            return at(s, V) + at(X, V) * ((U - 0.5) * wd)[:, None] + at(B, V) * (amp * np.sin(U * np.pi * 2 + 1) * (0.4 + V))[:, None], np.sin(U * np.pi * 2)
        cloth(self.m, fn, col, lining, 6, len(s) - 1, bone=bone, trim=trim, th=th)

    def belt(self, col="#4a3020", y=None, w=0.032, buckle=GOLD, grow=1.10):
        o = self.wst + (0, -0.03, 0) if y is None else np.array((self.wst[0], y, self.wst[2]))
        b = self.bulk * self.waist
        p = self.m.piece(0.014 / self.lod ** 0.5, 0.01, "matte", "ink", int(520 * self.lod))
        p.add(lathe(o, [(0.143 * b * grow, -w), (0.146 * b * grow, w)], 1.0, 0.76, r=0.008), col, "hips")
        if buckle:
            q = self.m.piece(0.009, 0.004, "metal", "ink", 220)
            z = o[2] - 0.146 * b * grow * 0.76 - 0.008
            q.add(box((o[0], o[1], z), (0.034, 0.030, 0.010), 0.008), buckle, "hips")
            q.cut(box((o[0], o[1], z), (0.018, 0.014, 0.05), 0.003))
        return p


def _euler(R):
    """旋轉矩陣 → rot() 用的角度（度）。欄向量為新座標軸"""
    x = -np.arcsin(np.clip(R[1, 2], -1, 1))
    y = np.arctan2(R[0, 2], R[2, 2])
    z = np.arctan2(R[1, 0], R[1, 1])
    return tuple(np.degrees((x, y, z)))


def staff(m, bone, foot, top, r=0.017, col="#5b3f28", mat="wood", bend=0.01):
    p = m.piece(0.012, 0.015, mat, "ink", 620)
    a, b = np.array(foot, float), np.array(top, float)
    p.add(tube([a, (a + b) / 2 + (bend, 0, bend), b], [r * 0.85, r, r * 1.1], 4), col, bone)
    return p
