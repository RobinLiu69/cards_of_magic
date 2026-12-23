"""聖殿：白大理石、金箔與光。"""
import numpy as np
from .sdf import *
from .beasts import wisp
from .spirits import base, face
from .props import block, put, prism

MARBLE, GOLDC, SHADE = "#ddd6c8", "#cfa03f", "#c3b9a6"


def feathers(p, root, spread, rows, bone1, bone2, sx, cols, split=0.35, thick=0.018, lift=0.0):
    """一片翅膀：由肩部往外展開的羽列。spread=(展開寬, 高)；rows=[(羽數, 長度, 起點比例, 垂角起, 垂角終)]"""
    root = np.array(root, float)
    W, H = spread
    top = lambda t: root + np.array((sx * W * t, H * np.sin(t * np.pi * 0.62), 0.05 + 0.10 * t + lift))
    pts = np.array([top(t) for t in np.linspace(0, 1, 8)])
    p.add(tube(pts, np.linspace(0.06, 0.026, 8)), cols[0], lambda P: _two(P, root, W, sx, bone1, bone2, split), 0.03)
    for r, (n, l, t0, a0, a1) in enumerate(rows):
        for i in range(n):
            t = t0 + (1 - t0) * i / (n - 1)
            a = np.radians(a0 + (a1 - a0) * t)
            d = np.array((sx * np.sin(a), -np.cos(a), 0.10))
            o = top(t) + np.array((0, 0, 0.022 * r))
            L = l * (0.75 + 0.45 * np.sin(np.pi * min(t * 0.8 + 0.15, 1)))
            c = o + d * L * 0.5
            deg = np.degrees(np.arctan2(-d[0], -d[1])) if False else -np.degrees(np.arctan2(d[0], -d[1])) * -1
            p.add(ell(c, (0.052, L * 0.54, thick), (0, 0, deg)), cols[(r + i % 2) % len(cols)], bone2 if t > split else bone1, 0.0)


def _two(P, root, W, sx, b1, b2, split):
    t = smooth(split - 0.1, split + 0.1, (P[:, 0] - root[0]) * sx / W)
    return {b1: 1 - t, b2: t}


def halo(m, c, r, bone, tilt=0, w=0.016):
    q = m.piece(0.014, 0.0, "glow", "ink", 700, param=0.45)
    q.add(torus(c, r, w, (tilt, 0, 0)), "#ffdc85", bone)
    return q


def gate_of_light():
    """光之門：金門半掩，門縫透出來的不是另一邊，是光"""
    m = Model("gate_of_light", 2.2, "object", True, wide=2.2)
    m.bone("body", "root", (0, 0, 0))
    hw, ys = 0.46, 1.25
    rnd = np.random.default_rng(3)
    for s in (1, -1):
        for i in range(5):
            put(m, block((s * (hw + 0.13), 0.20 + i * 0.23, 0), (0.13, 0.108, 0.17), 0.02, shade(MARBLE, rnd.uniform(0.92, 1.03))), "stone", bone="body")
        put(m, block((s * (hw + 0.13), 0.05, 0), (0.18, 0.05, 0.22), 0.02, SHADE), "stone", bone="body")
        put(m, block((s * (hw + 0.13), 1.30, 0), (0.16, 0.035, 0.20), 0.015, GOLDC), "metal", bone="body")
    for i in range(9):
        a0, a1 = np.pi * i / 9, np.pi * (i + 1) / 9
        q = [(np.cos(a) * r, 1.34 + np.sin(a) * r * 1.12) for a, r in ((a0, hw), (a0, hw + 0.26), (a1, hw + 0.26), (a1, hw))]
        put(m, prism(q, -0.17, 0.17, 0.02, GOLDC if i == 4 else shade(MARBLE, rnd.uniform(0.94, 1.04))), "metal" if i == 4 else "stone", bone="body")
    g = m.piece(0.024, 0.0, "matte", "mana_holy", 1500, soft=0.05)
    A = [(np.cos(a) * hw, 1.32 + np.sin(a) * hw * 1.1) for a in np.linspace(0, np.pi, 12)]
    g.add(poly((0, 0, 0.05), [(hw, 0.06)] + A + [(-hw, 0.06)], 0.03, r=0.005), (0.98, 0.0, 0.2), "body")
    for i, x in enumerate((-0.26, 0.0, 0.26)):
        wisp(g, [(x, 0.5 + 0.2 * i, 0.0), (x * 1.1, 0.75 + 0.2 * i, -0.10), (x * 1.3, 1.05 + 0.2 * i, -0.16)], [0.07, 0.05, 0.004], "body", 0.98, 0.03, 0.3)
    m.bone("door_r", "body", (hw, 0, -0.06))
    m.bone("door_l", "body", (-hw, 0, -0.06))
    d = m.piece(0.017, 0.004, "metal", "ink", 2600)
    D = [(0.02, 0.07)] + [(hw - np.cos(a) * hw + 0.0, 1.32 + np.sin(a) * hw * 1.08) for a in np.linspace(0, np.pi / 2, 7)] + [(hw - 0.012, 0.07)]
    for s, b in ((1, "door_r"), (-1, "door_l")):
        P = [(s * (hw - x), y) for x, y in D]
        d.add(poly((0, 0, -0.09), P, 0.028, r=0.006), GOLDC, b)
        for y, h in ((0.42, 0.24), (1.02, 0.24)):
            d.cut(box((s * 0.235, y, -0.13), (0.15, h, 0.022), 0.02), 0.008)
            d.add(ell((s * 0.235, y, -0.105), (0.075, 0.12, 0.022)), "#e8c876", b, 0.004)
        d.add(torus((s * 0.06, 0.74, -0.135), 0.036, 0.009, (90, 0, 0)), "#8d6a27", b)
    for i, a in enumerate(np.radians((60, 90, 120))):
        n = m.piece(0.012, 0.0, "metal", "ink", 160)
        o = np.array((np.cos(a) * 0.80, 1.36 + np.sin(a) * 0.86, 0))
        n.add(tube([o, o + np.array((np.cos(a), np.sin(a), 0)) * (0.22 if i == 1 else 0.14)], [0.028, 0.004]), GOLDC, "body")
    return m


def light_wisp():
    m = Model("light_wisp", 1.1, "spirit", True)
    m.bone("hips", "root", (0, 0.62, 0))
    m.bone("head", "hips", (0, 0.62, 0))
    p = m.piece(0.014, 0.04, "matte", "mana_holy", 2600, soft=0.03)
    p.add(ell((0, 0.62, 0), (0.185, 0.18, 0.175)), (0.98, 0.0, 0.2), "head")
    for x, z, l in ((0.0, 0.04, 0.36), (-0.08, 0.02, 0.24), (0.08, 0.02, 0.26)):
        p.add(tube([(x, 0.50, z), (x * 1.3 + 0.02, 0.50 - l * 0.5, z + 0.04), (x * 1.2 - 0.02, 0.50 - l, z + 0.09)], [0.075, 0.04, 0.003], 4), (0.75, 0.45, 0.2), "hips", 0.03)
    p.add(tube([(0.0, 0.77, 0.02), (0.05, 0.85, 0.05), (0.02, 0.90, 0.07)], [0.05, 0.03, 0.003], 4), (0.95, 0.2, 0.2), "head", 0.03)
    e = m.piece(0.007, 0.003, "gloss", "ink", 260)
    e.add(ell((0.068, 0.635, -0.165), (0.024, 0.036, 0.016)), "#4a3418", "head", mirror=True)
    m.bone2("wing1", "hips", (0.12, 0.66, 0.05))
    m.bone2("wing2", "wing1_", (0.26, 0.72, 0.08))
    w = m.piece(0.012, 0.0, "paper", "ink", 2600, soft=0.004)
    for s, b in ((1, "_r"), (-1, "_l")):
        feathers(w, (0.11 * s, 0.66, 0.04), (0.30, 0.14), [(5, 0.20, 0.1, 5, 70), (4, 0.13, 0.05, 0, 50)], "wing1" + b, "wing2" + b, s, ["#f2ecdc", "#e4dac2"], 0.5, 0.012)
    halo(m, (0, 0.96, 0), 0.13, "head", 12, 0.011)
    return m


def light_aegis():
    """光明護翼：六翼合攏護著一面盾，沒有身體"""
    m = Model("light_aegis", 1.55, "spirit", True, wide=1.8)
    m.bone("hips", "root", (0, 0.80, 0))
    m.bone("head", "hips", (0, 0.80, 0))
    p = m.piece(0.018, 0.01, "metal", "ink", 1700)
    S = [(0, -0.42), (-0.18, -0.24), (-0.27, 0.0), (-0.27, 0.27), (-0.12, 0.31), (0, 0.38), (0.12, 0.31), (0.27, 0.27), (0.27, 0.0), (0.18, -0.24)]
    p.add(poly((0, 0.80, -0.10), S, 0.035, r=0.015, curve=0.55), GOLDC, "head")
    p.add(poly((0, 0.80, -0.128), [(x * 0.82, y * 0.82) for x, y in S], 0.03, r=0.012, curve=0.55), "#e9e3d5", "head", 0.0)
    c = m.piece(0.012, 0.006, "metal", "ink", 900)
    c.add(ell((0, 0.84, -0.158), (0.075, 0.075, 0.03)), GOLDC, "head")
    for i in range(8):
        a = np.pi / 4 * i
        l = 0.21 if i % 2 == 0 else 0.13
        c.add(tube([(np.cos(a) * 0.06, 0.84 + np.sin(a) * 0.06, -0.152), (np.cos(a) * l, 0.84 + np.sin(a) * l, -0.135)], [0.022, 0.003]), GOLDC, "head")
    g = m.piece(0.01, 0.0, "glow", "ink", 200, param=0.6)
    g.add(ell((0, 0.84, -0.18), 0.036), "#fff0b8", "head")
    m.bone2("wing1", "hips", (0.12, 0.92, 0.06))
    m.bone2("wing2", "wing1_", (0.36, 1.14, 0.12))
    w = m.piece(0.017, 0.0, "paper", "ink", 7200, soft=0.004)
    for s, b in ((1, "_r"), (-1, "_l")):
        feathers(w, (0.10 * s, 0.92, 0.04), (0.62, 0.42), [(9, 0.58, 0.05, -4, 62), (7, 0.36, 0.02, -8, 48), (6, 0.20, 0.0, -8, 40)], "wing1" + b, "wing2" + b, s, ["#f4eee0", "#e6dcc6", "#f0d99a"], 0.45, 0.014)
        feathers(w, (0.10 * s, 0.66, 0.09), (0.34, 0.02), [(5, 0.40, 0.1, 4, 40)], "wing1" + b, "wing2" + b, s, ["#e6dcc6", "#d8ccb2"], 0.6, 0.014)
    halo(m, (0, 1.36, 0.04), 0.19, "head", 14, 0.014)
    return m


def angel_statue():
    """天使聖石像：雙手拄劍、閉著眼的大理石像，裂縫裡補了金"""
    m = Model("angel_statue", 2.75, "object", False, weld=0.06, wide=2.4)
    m.bone("body", "root", (0, 0, 0))
    m.bone("head", "body", (0, 1.86, 0))
    m.bone2("wing1", "body", (0.14, 1.62, 0.16))
    m.bone2("arm", "body", (0.24, 1.62, 0))
    put(m, block((0, 0.10, 0), (0.56, 0.10, 0.48), 0.03, SHADE), "stone", bone="body")
    put(m, block((0, 0.26, 0), (0.46, 0.065, 0.39), 0.025, MARBLE), "stone", bone="body")
    put(m, block((0, 0.10, -0.485), (0.26, 0.05, 0.012), 0.005, GOLDC), "metal", bone="body")
    p = m.piece(0.026, 0.05, "stone", "ink", 7400, soft=0.01)
    p.add(lathe((0, 0, 0), [(0.36, 0.31), (0.37, 0.36), (0.30, 0.75), (0.235, 1.15), (0.20, 1.27), (0.235, 1.46), (0.25, 1.58), (0.18, 1.70), (0.09, 1.78), (0.07, 1.86)], 1.0, 0.82, folds=(10, 0.10, 0.5, 0.3, 1.25)), MARBLE, "body")
    p.add(ell((0, 2.03, -0.02), (0.165, 0.195, 0.175)), MARBLE, "head", 0.04)
    p.add(ell((0, 1.92, -0.09), (0.09, 0.085, 0.09)), MARBLE, "head", 0.05)
    p.add(tube([(0, 2.02, -0.19), (0, 1.965, -0.215)], [0.013, 0.021]), MARBLE, "head", 0.015)
    p.add(tube([(0.17, 1.62, 0), (0.33, 1.32, -0.12), (0.06, 1.24, -0.34)], [0.105, 0.085, 0.055], 4), MARBLE, "arm_r", 0.05, mirror=True)
    p.add(ell((0, 1.23, -0.36), (0.075, 0.075, 0.06)), MARBLE, "body", 0.03)
    for x in (-0.14, -0.07, 0.0, 0.07, 0.14):                    # 長髮
        p.add(tube([(x * 0.8, 2.20, -0.05), (x * 1.5, 2.16, 0.10), (x * 1.7, 1.90, 0.16), (x * 1.5, 1.62, 0.17)], [0.055, 0.07, 0.07, 0.03], 4), SHADE, "head", 0.03)
    for s in (1, -1):
        p.add(tube([(0.10 * s, 2.18, -0.10), (0.18 * s, 2.06, -0.06), (0.17 * s, 1.86, -0.05), (0.15 * s, 1.68, -0.12)], [0.045, 0.05, 0.04, 0.012], 4), SHADE, "head", 0.02)
        p.paint(tube([(0.035 * s, 2.035, -0.185), (0.07 * s, 2.026, -0.18), (0.105 * s, 2.038, -0.16)], 0.006, 3), "#7d7466")
    rng = np.random.default_rng(8)                               # 金繕：裂縫填金
    for (x, y), n in (((-0.30, 0.55), 9), ((0.12, 1.62), 8), ((0.26, 0.80), 7)):
        pts, a = [(x, y)], rng.uniform(0, 6)
        for _ in range(n):
            a += rng.uniform(-0.8, 0.8)
            x, y = x + np.cos(a) * 0.06, y + np.sin(a) * 0.075
            pts.append((x, y))
        pts = np.array(pts)

        def crack(P, pts=pts):
            d = np.min([np.hypot(*(P[:, :2] - (a + (b - a) * np.clip(((P[:, :2] - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)[:, None])).T) for a, b in zip(pts[:-1], pts[1:])], 0)
            return np.maximum(d - 0.011, P[:, 2])
        p.paint(crack, GOLDC)
    w = m.piece(0.024, 0.0, "stone", "ink", 7600, soft=0.006)
    for s, b in ((1, "wing1_r"), (-1, "wing1_l")):
        feathers(w, (0.12 * s, 1.66, 0.13), (0.92, 0.72), [(10, 0.98, 0.04, -6, 46), (8, 0.62, 0.02, -8, 36), (7, 0.34, 0.0, -8, 30)], b, b, s, [MARBLE, SHADE, "#e8e2d4"], 0.5, 0.026)
    g = m.piece(0.014, 0.004, "metal", "ink", 1300)
    g.add(poly((0, 0, -0.37), [(-0.045, 1.10), (0.045, 1.10), (0.035, 0.46), (0, 0.36), (-0.035, 0.46)], 0.016, r=0.006), "#cfd3da", "body")
    g.add(box((0, 1.115, -0.37), (0.17, 0.028, 0.03), 0.012), GOLDC, "body")
    g.add(cap((0, 1.12, -0.37), (0, 1.34, -0.37), 0.022), "#5a3a22", "body")
    g.add(ell((0, 1.37, -0.37), 0.036), GOLDC, "body")
    halo(m, (0, 2.36, 0.05), 0.24, "head", 16, 0.018)
    return m


ALL = {f.__name__: f for f in (gate_of_light, light_wisp, light_aegis, angel_statue)}
