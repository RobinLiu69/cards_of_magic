"""場景物件：石牆、窗、圍欄、旗桿、靶子、魔杖架、觀戰的學生。"""
import random
import numpy as np
from .sdf import *

GOLD = "#c79a3e"

STONE = "#b5a384"


def block(c, h, bevel=0.03, col=STONE, r3=None):
    """倒角方塊（硬邊但相連，外框墨線才不會裂開）"""
    c, h = np.array(c, float), np.array(h, float)
    b = min(bevel, h.min() * 0.6)
    V, N, idx = [], [], {}
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                s = np.array([sx, sy, sz])
                for a in range(3):
                    p = s * (h - b)
                    p[a] = s[a] * h[a]
                    n = np.zeros(3)
                    n[a] = s[a]
                    idx[(sx, sy, sz, a)] = len(V)
                    V.append(p)
                    N.append(n)
    F = []

    def tri(a, b_, c_):
        n = np.cross(V[b_] - V[a], V[c_] - V[a])
        F.append((a, b_, c_) if n @ (V[a] + V[b_] + V[c_]) > 0 else (a, c_, b_))

    def quad4(a, b_, c_, d):
        tri(a, b_, c_)
        tri(a, c_, d)
    S = (-1, 1)
    for a in range(3):
        u, w = (a + 1) % 3, (a + 2) % 3
        for s in S:
            q = []
            for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                k = [0, 0, 0]
                k[a], k[u], k[w] = s, x, y
                q.append(idx[(*k, a)])
            quad4(*q)
        for x in S:
            for y in S:
                q = []
                for (e, ax) in ((-1, u), (1, u), (1, w), (-1, w)):
                    k = [0, 0, 0]
                    k[a], k[u], k[w] = e, x, y
                    q.append(idx[(*k, ax)])
                quad4(*q)
    for k in {k[:3] for k in idx}:
        tri(*(idx[(*k, a)] for a in range(3)))
    V, N = np.array(V), np.array(N)
    if r3 is not None:
        R = rot(r3)
        V, N = V @ R.T, N @ R.T
    return V + c, np.array(F), np.tile(rgb(col), (len(V), 1)), N


def prism(pts, z0, z1, bevel=0.02, col=STONE):
    """凸多邊形柱（正面朝 -z），正面倒角"""
    p = np.array(pts, float)
    area = np.sum(p[:, 0] * np.roll(p[:, 1], -1) - np.roll(p[:, 0], -1) * p[:, 1])
    if area < 0:
        p = p[::-1]
    n = len(p)
    cen = p.mean(0)
    d = cen - p
    ins = p + d / np.linalg.norm(d, axis=1, keepdims=True) * bevel * 1.4
    V, N, F = [], [], []
    for q in ins:
        V.append((q[0], q[1], z0))
        N.append((0, 0, -1))
    for i in range(1, n - 1):
        F.append((0, i + 1, i))
    for i in range(n):
        a, b = p[i], p[(i + 1) % n]
        e = b - a
        nn = np.array([e[1], -e[0]]) / max(np.hypot(*e), 1e-9)
        base = len(V)
        for q in (a, b):
            V.append((q[0], q[1], z0 + bevel))
            N.append((nn[0], nn[1], 0))
        for q in (a, b):
            V.append((q[0], q[1], z1))
            N.append((nn[0], nn[1], 0))
        F += [(base, base + 1, base + 3), (base, base + 3, base + 2)]
        F += [(i, (i + 1) % n, base + 1), (i, base + 1, base)]
    V, N, F = np.array(V), np.array(N), np.array(F)
    fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    s = np.einsum("ij,ij->i", fn, N[F].mean(1))
    F[s < 0] = F[s < 0][:, ::-1]
    return V, F, np.tile(rgb(col), (len(V), 1)), N


def put(m, g, mat="stone", surf="ink", param=0.0, bone="root"):
    m.raw(g[0], g[1], g[2], g[3], bone, mat, surf, param)


def scenery(name, h, **k):
    return Model(name, h, "prop", **k)


def courses(m, rnd, x0, x1, y0, y1, z=0.0, depth=0.35, hole=None, col=STONE, h=0.46):
    """一排排石塊，避開 hole(x,y) 為真的地方"""
    y, row = y0, 0
    while y < y1 - 0.05:
        hh = min(h * rnd.uniform(0.9, 1.1), y1 - y)
        x = x0 - (0.45 if row % 2 else 0.0)
        while x < x1:
            w = rnd.choice([0.7, 0.9, 1.1])
            a, b = max(x, x0), min(x + w, x1)
            x += w
            if b - a < 0.12:
                continue
            if hole:                                        # 跨到洞口的石塊只留洞外那一截
                hw = max(hole(y + 0.02), hole(y + hh - 0.02))
                if hw > 0 and b > -hw and a < hw:
                    if a < -hw - 0.12 and b <= hw:
                        b = -hw
                    elif b > hw + 0.12 and a >= -hw:
                        a = hw
                    else:
                        continue
            c = shade(mix(col, "#8f8aa0", rnd.random() * 0.35), rnd.uniform(0.80, 1.06))
            off = rnd.uniform(-0.035, 0.035)
            put(m, block(((a + b) / 2, y + hh / 2, z + off), ((b - a) / 2 - 0.012, hh / 2 - 0.012, depth), 0.035, c))
        y += hh
        row += 1


W, H = 4.0, 7.2


def base_and_cornice(m, rnd, w=W, top=H):
    for i in range(4):
        x = -w / 2 + (i + 0.5) * w / 4
        put(m, block((x, 0.22, -0.14), (w / 8 - 0.012, 0.22, 0.42), 0.05, shade(STONE, rnd.uniform(0.70, 0.82))))
        put(m, block((x, top + 0.12, -0.16), (w / 8 - 0.012, 0.13, 0.44), 0.05, shade(STONE, rnd.uniform(0.9, 1.02))))


def wall_plain():
    m, rnd = scenery("wall_plain", H), random.Random(3)
    base_and_cornice(m, rnd)
    courses(m, rnd, -W / 2, W / 2, 0.44, H)
    return m


def wall_window():
    """尖拱高窗：鉛條菱格玻璃"""
    m, rnd = scenery("wall_window", H), random.Random(8)
    base_and_cornice(m, rnd)
    hw, y0, ys = 0.95, 2.0, 4.6                             # 半寬、窗台、起拱
    rad = hw * 2.0
    ytop = ys + np.sqrt(rad ** 2 - (rad - hw) ** 2)

    def inside(y):
        if y < y0 or y > ytop:
            return 0.0
        return hw + 0.12 if y < ys else max(np.sqrt(max(rad ** 2 - (y - ys) ** 2, 0)) - (rad - hw), 0) + 0.12
    courses(m, rnd, -W / 2, W / 2, 0.44, H, hole=inside)

    def arch(r_off, n):
        """拱的兩條弧（圓心在對側起拱點）"""
        a1 = np.arccos((rad - hw) / rad)
        t = np.linspace(0, a1, n)
        R = rad + r_off
        a2 = np.arccos((rad - hw) / R)
        t2 = np.linspace(0, a2, n)
        return np.column_stack([-(rad - hw) + R * np.cos(t2), ys + R * np.sin(t2)])
    A, B = arch(0.0, 7), arch(0.30, 7)
    for s in (1, -1):                                       # 拱石
        for i in range(6):
            q = [(s * A[i][0], A[i][1]), (s * B[i][0], B[i][1]), (s * B[i + 1][0], B[i + 1][1]), (s * A[i + 1][0], A[i + 1][1])]
            put(m, prism(q, -0.52, 0.0, 0.03, shade(STONE, rnd.uniform(0.95, 1.1))))
        y = y0
        while y < ys - 0.01:                                 # 窗框
            hh = min(0.52, ys - y)
            put(m, block((s * (hw + 0.15), y + hh / 2, -0.30), (0.15, hh / 2 - 0.01, 0.23), 0.03, shade(STONE, rnd.uniform(0.95, 1.1))))
            y += hh
    put(m, block((0, y0 - 0.12, -0.34), (hw + 0.42, 0.12, 0.30), 0.04, shade(STONE, 1.05)))
    # 玻璃：菱格，微微不同的淡色
    glass, lead = ["#dfe9e4", "#e9e6cf", "#cfe0ea", "#efe6c2"], "#3a3744"
    put(m, prism([(-hw, y0), (hw, y0), (hw, ys + 0.5), (0, ytop), (-hw, ys + 0.5)], 0.02, 0.06, 0.005, lead), "matte")
    sx, sy = 0.27, 0.40

    def ok(x, y):
        if y < y0 + 0.02 or abs(x) > hw - 0.02:
            return False
        return y < ys or np.hypot(abs(x) + (rad - hw), y - ys) < rad - 0.03
    for i in range(-5, 6):
        for j in range(0, 22):
            cx, cy = i * sx + (sx / 2 if j % 2 else 0), y0 + j * sy / 2
            q = [(cx, cy - sy / 2 + 0.03), (cx + sx / 2 - 0.02, cy), (cx, cy + sy / 2 - 0.03), (cx - sx / 2 + 0.02, cy)]
            if sum(ok(*p) for p in q) < 4:
                q = [p for p in q if ok(*p)]
                if len(q) < 3:
                    continue
            put(m, prism(q, -0.02, 0.0, 0.004, rnd.choice(glass)), "glow", param=0.02)
    for x in (0,):
        put(m, block((x, (y0 + ytop) / 2 - 0.1, -0.10), (0.05, (ytop - y0) / 2 - 0.1, 0.07), 0.02, shade(STONE, 0.95)))
    put(m, block((0, ys - 0.15, -0.10), (hw, 0.05, 0.07), 0.02, shade(STONE, 0.95)))
    return m


def pillar():
    m, rnd = scenery("pillar", H + 0.6), random.Random(5)
    p = m.piece(0.035, 0.03, "stone", "ink", 1500)
    for dx, dz in ((0, -0.22), (0.22, 0), (-0.22, 0)):
        p.add(cap((dx, 0.8, dz), (dx, H - 0.6, dz), 0.20), shade(STONE, 0.96), k=0.01)
    p.add(box((0, H / 2, 0.05), (0.26, H / 2 - 0.4, 0.26), 0.02), shade(STONE, 0.9), k=0.01)
    for y, w, h in ((0.2, 0.62, 0.2), (0.52, 0.52, 0.13), (0.72, 0.46, 0.08), (H - 0.55, 0.44, 0.08), (H - 0.32, 0.52, 0.15), (H - 0.02, 0.62, 0.15)):
        put(m, block((0, y, -0.03), (w, h - 0.008, w * 0.92), 0.05, shade(STONE, rnd.uniform(0.85, 1.05))))
    return m


def nave_arch():
    """橫跨穿堂的尖拱肋（跨距 10.8，起拱點在柱頂）"""
    m, rnd = scenery("nave_arch", H + 6), random.Random(9)
    hw, ys = 5.4, H - 0.1
    R0, th = hw * 1.06, 0.62
    a1 = np.arccos((R0 - hw) / R0)
    n = 9
    t = np.linspace(0, a1, n + 1)
    t2 = np.linspace(0, np.arccos((R0 - hw) / (R0 + th)), n + 1)
    A = np.column_stack([-(R0 - hw) + R0 * np.cos(t), ys + R0 * np.sin(t)])
    B = np.column_stack([-(R0 - hw) + (R0 + th) * np.cos(t2), ys + (R0 + th) * np.sin(t2)])
    for s in (1, -1):
        for i in range(n):
            q = [(s * A[i][0], A[i][1]), (s * B[i][0], B[i][1]), (s * B[i + 1][0], B[i + 1][1]), (s * A[i + 1][0], A[i + 1][1])]
            c = shade(STONE, rnd.uniform(0.86, 1.04))
            put(m, prism(q, -0.34, 0.34, 0.05, c))
    top = B[-1][1]
    put(m, block((0, top - 0.35, 0), (0.30, 0.52, 0.42), 0.06, shade(STONE, 1.05)))
    put(m, block((0, top - 0.95, 0), (0.17, 0.17, 0.46), 0.05, GOLD), "metal")
    return m


def fence():
    """木板圍欄，一段寬 1.9"""
    m, rnd = scenery("fence", 1.15), random.Random(2)
    n = 7
    for i in range(n):
        x = -0.95 + (i + 0.5) * 1.9 / n
        h = rnd.uniform(0.44, 0.52)
        c = shade(rnd.choice(["#7a5a3c", "#6d4f36", "#846545", "#715540"]), rnd.uniform(0.85, 1.1))
        put(m, block((x, h + 0.02, rnd.uniform(-0.015, 0.015)), (1.9 / n / 2 - 0.008, h, 0.035), 0.012, c, (0, 0, rnd.uniform(-1.6, 1.6))), "wood")
        for y in (0.28, 0.80):
            put(m, block((x + rnd.uniform(-0.03, 0.03), y, -0.05), (0.016, 0.016, 0.012), 0.005, "#3b3742"), "metal")
    for y in (0.27, 0.80):
        put(m, block((0, y, 0.075), (0.95, 0.055, 0.04), 0.012, "#5f3f26"), "wood")
    put(m, block((-0.95, 0.60, 0.05), (0.075, 0.60, 0.075), 0.02, "#6a472b"), "wood")
    put(m, block((-0.95, 1.21, 0.05), (0.095, 0.035, 0.095), 0.02, "#a9803d"), "metal")
    return m


def barrel_target():
    """木桶做的靶子"""
    m = scenery("barrel_target", 1.7)
    b = m.piece(0.022, 0.01, "wood", "ink", 1500)
    b.add(lathe((0, 0.62, 0), [(0.36, -0.52), (0.44, -0.2), (0.45, 0.1), (0.38, 0.52)], folds=(14, 0.012, 0, 5, 6)), "#80603f")
    h = m.piece(0.02, 0.01, "metal", "ink", 900)
    for y, r in ((0.24, 0.43), (0.94, 0.42)):
        h.add(torus((0, y, 0), r, 0.028, None, (1, 1.4, 1)), "#4c4a57", k=0.0)
    t = m.piece(0.018, 0.006, "wood", "ink", 900)
    t.add(lathe((0, 1.42, -0.02), [(0.33, -0.035), (0.33, 0.035)], r3=(90, 0, 0)), "#e8dab8")
    for r, c in ((0.27, "#b5402f"), (0.19, "#e8dab8"), (0.11, "#b5402f")):
        t.paint(lambda P, r=r: np.hypot(P[:, 0], P[:, 1] - 1.42) - r, c)
    s = m.piece(0.02, 0.01, "wood", "ink", 200)
    s.add(cap((0, 1.05, 0.04), (0, 1.5, 0.06), 0.035), "#5f3f26")
    return m


def wand_rack():
    m, rnd = scenery("wand_rack", 1.6), random.Random(4)
    for x in (-0.8, 0.8):
        put(m, block((x, 0.75, 0), (0.05, 0.75, 0.06), 0.015, "#6a472b"), "wood")
        put(m, block((x, 0.04, 0), (0.08, 0.04, 0.26), 0.015, "#5f3f26"), "wood")
    for y in (0.45, 1.25):
        put(m, block((0, y, 0), (0.8, 0.045, 0.05), 0.015, "#6d4f36"), "wood")
    for i, x in enumerate((-0.58, -0.30, 0.0, 0.29, 0.60)):
        p = m.piece(0.014, 0.012, "wood", "ink", 420)
        c = rnd.choice(["#6b4a2c", "#4c3425", "#8a6238"])
        p.add(tube([(x, 0.05, -0.10), (x + 0.02, 0.8, -0.07), (x, 1.56 + (i % 3) * 0.03, -0.08)], [0.018, 0.02, 0.026]), c)
        g = m.piece(0.012, 0.01, "glow" if i % 2 else "metal", "ink", 200, param=0.1)
        g.add(ell((x, 1.60 + (i % 3) * 0.03, -0.08), (0.05, 0.065, 0.05)), ["#c79a3e", "#79c6f2"][i % 2])
    return m


def lamp():
    """黃銅魔晶燈"""
    m = scenery("lamp", 2.6)
    p = m.piece(0.018, 0.015, "metal", "ink", 1300)
    p.add(lathe((0, 0, 0), [(0.26, 0.0), (0.27, 0.05), (0.10, 0.12), (0.045, 0.3), (0.035, 1.1), (0.06, 1.16), (0.035, 1.22), (0.032, 2.0), (0.12, 2.12), (0.13, 2.17)]), "#a57c38")
    for a in range(4):
        t = np.pi / 2 * a
        p.add(tube([(0.12 * np.cos(t), 2.15, 0.12 * np.sin(t)), (0.18 * np.cos(t), 2.36, 0.18 * np.sin(t)), (0.02 * np.cos(t), 2.60, 0.02 * np.sin(t))], 0.014, 4), "#a57c38")
    p.add(ell((0, 2.64, 0), 0.035), "#c79a3e")
    g = m.piece(0.018, 0.01, "glow", "ink", 300, param=0.35)
    g.add(poly((0, 2.34, 0), [(0, -0.17), (0.10, 0), (0, 0.18), (-0.10, 0)], 0.09), "#8fd4ff")
    return m


def dais():
    """英雄站的八角石台（高 1，實際使用時以 y 縮放）"""
    m, rnd = scenery("dais", 1.0), random.Random(6)
    for r0, r1, y0, y1, s in ((0.0, 1.55, 0.0, 0.5, 0.82), (0.0, 1.25, 0.5, 1.0, 1.0)):
        for i in range(8):
            a0, a1 = np.pi / 4 * i + np.pi / 8, np.pi / 4 * (i + 1) + np.pi / 8
            c = shade(mix(STONE, "#8f8aa0", rnd.random() * 0.25), s * rnd.uniform(0.92, 1.04))
            q = [(0.02 * np.cos((a0 + a1) / 2), 0.02 * np.sin((a0 + a1) / 2)), (r1 * np.cos(a0), r1 * np.sin(a0)), (r1 * np.cos(a1), r1 * np.sin(a1))]
            V, F, C, N = prism(q, 0.0, y1 - y0, 0.03, c)
            # 轉成朝上
            V = np.column_stack([V[:, 0], y1 - V[:, 2], V[:, 1]])
            N = np.column_stack([N[:, 0], -N[:, 2], N[:, 1]])
            fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
            s2 = np.einsum("ij,ij->i", fn, N[F].mean(1))
            F = F.copy()
            F[s2 < 0] = F[s2 < 0][:, ::-1]
            put(m, (V, F, C, N))
    return m


def crest_banner():
    """掛旗的布面與橫桿；圖案由貼圖提供"""
    m = scenery("banner_rod", 0.4)
    p = m.piece(0.02, 0.01, "metal", "ink", 500)
    p.add(cap((-0.78, 0, 0), (0.78, 0, 0), 0.035), "#a57c38")
    for s in (1, -1):
        p.add(ell((0.84 * s, 0, 0), (0.075, 0.065, 0.065)), "#c79a3e")
        p.add(cap((0.5 * s, 0, 0), (0.0, 0.32, 0), 0.012), "#a57c38")
    return m


ALL = {
    "wall_plain": wall_plain, "wall_window": wall_window, "pillar": pillar, "nave_arch": nave_arch, "fence": fence, "barrel_target": barrel_target,
    "wand_rack": wand_rack, "lamp": lamp, "dais": dais, "banner_rod": crest_banner,
}
