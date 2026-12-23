"""元素精靈：純粹的元素與「把元素框住」的一點實體。"""
import numpy as np
from .sdf import *
from .beasts import wisp, _ball

GLOW = {"fire": "#ff9a2a", "water": "#6fd6ff", "wood": "#b6ec5a", "wind": "#d8fff2", "earth": "#ffc65a"}


def base(name, h, rig="spirit", floating=True, hips=0.5, chest=0.75, head=1.0, **k):
    m = Model(name, h, rig, floating, **k)
    m.bone("hips", "root", (0, hips, 0))
    m.bone("chest", "hips", (0, chest, 0))
    m.bone("head", "chest", (0, head, 0))
    return m


def face(m, eyes, r, col, bone="head", surf="star", stretch=1.0, tilt=0):
    q = m.piece(0.008, 0.004, "glow", surf, 300, param=0.5)
    x, y, z = eyes
    q.add(ell((x, y, z), (r, r * stretch, r * 0.6), (0, 0, tilt)), col, bone, mirror=True)
    return q


def fire_spirit():
    """火焰的身體，胸口抱著一塊燒紅的炭；鐵面具是牠唯一的「臉」"""
    m = base("fire_spirit", 1.45, hips=0.42, chest=0.68, head=0.98)
    for i, z in enumerate((0.0,)):
        pass
    p = m.piece(0.02, 0.07, "matte", "mana_fire", 5200, soft=0.04)
    H, M, L = (1.0, 0.0, 0.2), (0.75, 0.15, 0.2), (0.45, 0.35, 0.2)
    p.add(tube([(0, 0.10, 0.06), (0.05, 0.28, 0.02), (0, 0.50, 0)], [0.012, 0.10, 0.17], 4), L, "hips")
    p.add(ell((0, 0.62, 0), (0.205, 0.21, 0.175)), M, "chest")
    p.add(ell((0, 0.96, -0.02), (0.175, 0.175, 0.165)), H, "head", 0.08)
    # 頭頂往上竄的火舌
    for x, z, h, bx, r in ((0, 0.02, 0.46, 0.04, 0.11), (-0.10, 0.03, 0.32, -0.12, 0.08), (0.11, 0.02, 0.34, 0.12, 0.08), (0.0, 0.11, 0.30, -0.03, 0.09), (-0.05, -0.06, 0.24, -0.02, 0.06)):
        wisp(p, [(x, 1.02, z), (x + bx * 0.3, 1.02 + h * 0.5, z + 0.03), (x + bx * 1.3, 1.02 + h, z + 0.05)], [r, r * 0.65, 0.004], "head", 0.85, 0.05, 0.1)
    m.bone2("arm", "chest", (0.19, 0.72, -0.02))
    m.bone2("fore", "arm_", (0.33, 0.58, -0.08))
    p.add(tube([(0.17, 0.72, 0), (0.33, 0.58, -0.08), (0.36, 0.66, -0.26)], [0.075, 0.06, 0.07], 4), M, lambda P: (lambda t: {"arm_r": 1 - t, "fore_r": t})(smooth(0.02, -0.14, P[:, 2]) if False else np.clip((0.02 - P[:, 2]) / 0.16, 0, 1)), 0.06, mirror=True)
    for s, b in ((1, "_r"), (-1, "_l")):
        wisp(p, [(0.36 * s, 0.68, -0.27), (0.39 * s, 0.80, -0.27), (0.37 * s, 0.92, -0.24)], [0.07, 0.045, 0.004], "fore" + b, 0.95, 0.04, 0.1)
        wisp(p, [(0.17 * s, 0.76, 0.04), (0.27 * s, 0.88, 0.10), (0.28 * s, 1.02, 0.14)], [0.07, 0.05, 0.004], "chest", 0.7, 0.04, 0.2)
    c = m.piece(0.016, 0.01, "stone", "ink", 1200)             # 炭與鐵面具
    for (x, y, z), r in (((0.0, 0.60, -0.155), 0.075), ((0.09, 0.68, -0.13), 0.05), ((-0.09, 0.65, -0.135), 0.055), ((0.03, 0.50, -0.13), 0.045)):
        c.add(box((x, y, z), (r, r * 0.85, r * 0.7), 0.02, (r * 400, x * 300, y * 90)), "#2f2629", "chest")
    f = m.piece(0.011, 0.012, "metal", "ink", 1300)
    f.add(ell((0, 0.955, -0.075), (0.145, 0.165, 0.125)), "#4a4048", "head")
    f.cut(box((0, 0.95, 0.02), (0.3, 0.3, 0.105), 0.0))
    f.cut(ell((0.062, 0.975, -0.19), (0.042, 0.024, 0.09), (0, 0, 18)), 0.006, mirror=True)
    for i in range(3):
        f.cut(box(((i - 1) * 0.042, 0.875, -0.18), (0.009, 0.03, 0.08), 0.004), 0.002)
    f.add(tube([(0.10, 1.08, -0.10), (0.16, 1.18, -0.10), (0.15, 1.27, -0.06)], [0.028, 0.02, 0.004], 4), "#4a4048", "head", mirror=True)
    m.pieces = [q for q in m.pieces]
    return m


def water_spirit():
    """捲起的浪化成人形，頭上頂著浪冠與珊瑚"""
    m = base("water_spirit", 1.4, hips=0.40, chest=0.68, head=1.0)
    p = m.piece(0.02, 0.07, "matte", "mana_water", 5600, soft=0.04)
    A, B, C = (0.30, 0.0, 0.3), (0.55, 0.0, 0.2), (0.95, 0.25, 0.1)
    p.add(tube([(0.10, 0.10, 0.22), (0.02, 0.16, 0.05), (0, 0.42, 0)], [0.05, 0.13, 0.16], 5), A, "hips")
    p.add(torus((0, 0.12, 0.02), 0.20, 0.05, None, (1.1, 0.7, 1.0)), B, "root", 0.08)
    p.add(torus((0, 0.05, 0.02), 0.34, 0.032, None, (1.1, 0.7, 1.0)), C, "root", 0.03)
    p.add(ell((0, 0.66, 0), (0.17, 0.20, 0.14)), A, "chest", 0.10)
    p.add(ell((0, 1.0, -0.01), (0.185, 0.18, 0.175)), B, "head", 0.07)
    # 後腦捲起的浪
    p.add(tube([(0, 1.08, 0.10), (0, 1.28, 0.12), (0, 1.40, -0.04), (0, 1.30, -0.16), (0, 1.22, -0.10)], [0.15, 0.12, 0.09, 0.055, 0.02], 5), B, "head", 0.06)
    for s in (1, -1):
        p.add(tube([(0.12 * s, 1.08, 0.06), (0.24 * s, 1.20, 0.06), (0.27 * s, 1.27, -0.06), (0.22 * s, 1.24, -0.12)], [0.08, 0.06, 0.04, 0.012], 5), C, "head", 0.05)
    m.bone2("arm", "chest", (0.17, 0.76, 0))
    m.bone2("fore", "arm_", (0.34, 0.62, -0.03))
    p.add(tube([(0.13, 0.78, 0), (0.34, 0.62, -0.03)], [0.065, 0.06], 1), A, "arm_r", 0.06, mirror=True)
    p.add(tube([(0.34, 0.62, -0.03), (0.42, 0.74, -0.20), (0.36, 0.90, -0.24), (0.28, 0.88, -0.20)], [0.06, 0.07, 0.05, 0.012], 5), B, "fore_r", 0.05, mirror=True)
    for x, y, z, r in ((0.30, 1.10, -0.28, 0.035), (0.46, 0.98, -0.18, 0.026), (-0.38, 1.12, -0.26, 0.03), (-0.44, 0.52, -0.16, 0.024), (0.24, 0.40, -0.24, 0.028)):
        p.add(ell((x, y, z), r), C, "chest", 0.0)
    face(m, (0.065, 1.0, -0.175), 0.028, "#f4ffff", stretch=1.35)
    c = m.piece(0.011, 0.012, "matte", "ink", 1000)
    for pts in ([(0.10, 1.10, -0.10), (0.15, 1.22, -0.12), (0.13, 1.33, -0.13)], [(0.135, 1.18, -0.115), (0.21, 1.25, -0.13)], [(-0.12, 1.10, -0.09), (-0.18, 1.20, -0.10), (-0.17, 1.30, -0.12)], [(-0.16, 1.17, -0.10), (-0.10, 1.25, -0.13)]):
        c.add(tube(pts, [0.022] + [0.017] * (len(pts) - 1), 3 if len(pts) > 2 else 1), "#d9674f", "head")
    c.add(ell((0, 0.74, -0.145), (0.06, 0.055, 0.02)), "#eadfc6", "chest")
    for i in range(5):
        c.paint(box((-0.04 + i * 0.02, 0.74, -0.16), (0.003, 0.05, 0.02), 0.001, (0, 0, (i - 2) * -14)), "#a88f6a")
    return m


def wood_spirit():
    """會走路的老樹樁：樹皮、枝枒手臂、苔與一頂葉冠"""
    m = base("wood_spirit", 1.6, "biped", False, 0.42, 0.66, 0.92, weld=0.05)
    K, D = "#6d5036", "#4d3827"
    m.bone2("leg_up", "hips", (0.12, 0.36, 0))
    p = m.piece(0.02, 0.05, "wood", "ink", 5200, soft=0.02)
    p.add(lathe((0, 0, 0), [(0.20, 0.30), (0.235, 0.5), (0.215, 0.80), (0.235, 1.04), (0.20, 1.12)], 1.0, 0.88, folds=(9, 0.055, 0.4, 5, 6)), K, ("hips", "head", 0.45, 0.95))
    for s, b in ((1, "_r"), (-1, "_l")):
        p.add(tube([(0.11 * s, 0.40, 0), (0.15 * s, 0.18, -0.02), (0.14 * s, 0.04, -0.02)], [0.11, 0.085, 0.09], 3), D, "leg_up" + b)
        for a in (-50, 0, 50):
            t = np.radians(a - 90)
            p.add(tube([(0.14 * s, 0.05, -0.03), (0.14 * s + np.cos(t) * 0.17, 0.02, np.sin(t) * 0.17)], [0.05, 0.016]), D, "leg_up" + b, 0.03)
    m.bone2("arm", "chest", (0.21, 0.82, 0))
    m.bone2("fore", "arm_", (0.42, 0.68, -0.04))
    p.add(tube([(0.17, 0.82, 0), (0.42, 0.68, -0.04)], [0.06, 0.042]), K, "arm_r", 0.04, mirror=True)
    p.add(tube([(0.42, 0.68, -0.04), (0.50, 0.84, -0.22)], [0.045, 0.034]), K, "fore_r", 0.03, mirror=True)
    for dx, dy, dz in ((0.07, 0.17, -0.08), (-0.03, 0.17, -0.15), (0.13, 0.07, -0.12)):
        p.add(tube([(0.50, 0.84, -0.22), (0.50 + dx * 0.6, 0.84 + dy * 0.6, -0.22 + dz * 0.5), (0.50 + dx, 0.84 + dy, -0.22 + dz)], [0.028, 0.02, 0.007]), D, "fore_r", 0.015, mirror=True)
    p.add(tube([(0.0, 0.88, -0.19), (0.0, 0.85, -0.29), (0.03, 0.86, -0.36)], [0.04, 0.028, 0.02], 3), K, "head", 0.03)
    p.cut(ell((0.085, 0.95, -0.215), (0.05, 0.058, 0.07)), 0.02, mirror=True)
    p.cut(tube([(-0.08, 0.76, -0.22), (0, 0.735, -0.235), (0.09, 0.765, -0.22)], [0.012, 0.028, 0.01], 4), 0.012)
    for sp in (((0.20, 0.55, -0.06), (0.09, 0.12, 0.10)), ((-0.17, 0.98, -0.10), (0.10, 0.10, 0.09)), ((-0.15, 0.40, -0.10), (0.08, 0.07, 0.1))):
        p.paint(ell(*sp), "#6f8a3a", 0.02)
    e = m.piece(0.009, 0.004, "glow", "ink", 260, param=0.4)
    e.add(ell((0.085, 0.95, -0.178), 0.026), GLOW["wood"], "head", mirror=True)
    # 葉冠：一片片的葉子
    q = m.piece(0.017, 0.006, "leaf", "ink", 5200, soft=0.004)
    rng = np.random.default_rng(4)
    for i in range(40):
        a, h = rng.random() * 2 * np.pi, rng.random()
        r = 0.31 * np.cos(h * 1.35) + 0.03
        c = np.array((np.cos(a) * r, 1.13 + h * 0.34, np.sin(a) * r))
        q.add(ell(c, (0.10, 0.028, 0.055), (rng.uniform(-35, 35), -np.degrees(a), 20 + h * 40)), ["#4f7a34", "#6d9440", "#3f6630", "#8aa646"][i % 4], "head")
    q.add(ell((0, 1.18, 0), (0.24, 0.20, 0.22)), "#3f6630", "head")
    b = m.piece(0.011, 0.006, "matte", "ink", 900)
    for a, h in ((-1.2, 0.15), (-2.0, 0.3), (0.3, 0.2), (2.6, 0.25), (-1.6, 0.55)):
        r = 0.35 * np.cos(h)
        b.add(ell((np.cos(a) * r, 1.14 + h * 0.4, np.sin(a) * r), 0.036), "#c9493a", "head")
    b.add(cap((0.22, 0.60, -0.12), (0.30, 0.64, -0.17), 0.018), "#e6dcb8", "hips")
    b.add(ell((0.31, 0.655, -0.175), (0.055, 0.03, 0.055), (0, 0, -20)), "#c9803a", "hips")
    return m


def wind_spirit():
    """只看得見風捲起的線條和一張白羽面具"""
    m = base("wind_spirit", 1.5, hips=0.40, chest=0.70, head=1.05)
    m.bone("spin", "hips", (0, 0.40, 0))
    m.bone("spin2", "chest", (0, 0.72, 0))
    p = m.piece(0.018, 0.02, "matte", "mana_wind", 6200, soft=0.03)

    def swirl(y0, y1, r0, r1, turns, ph, w, bone, n=26):
        t = np.linspace(0, 1, n)
        a = ph + t * turns * 2 * np.pi
        r = r0 + (r1 - r0) * t
        pts = np.column_stack([np.cos(a) * r, y0 + (y1 - y0) * t, np.sin(a) * r])
        rad = w * np.sin(np.pi * np.clip(t * 0.94 + 0.03, 0, 1)) ** 0.6 + 0.004
        p.add(tube(pts, rad), (0.8, 0.12, 0.2), bone, 0.0)
        return pts
    swirl(0.06, 0.60, 0.05, 0.30, 1.9, 0.0, 0.042, "spin")
    swirl(0.10, 0.66, 0.05, 0.27, 1.7, 2.4, 0.034, "spin")
    swirl(0.55, 0.98, 0.33, 0.10, 1.4, 1.0, 0.045, "spin2")
    swirl(0.50, 1.02, 0.36, 0.13, 1.3, 3.9, 0.034, "spin2")
    p.add(ell((0, 1.06, 0.02), (0.15, 0.165, 0.145)), (0.6, 0.1, 0.2), "head", 0.05)
    for x, h, bx in ((0, 0.34, 0.16), (-0.07, 0.26, 0.10), (0.08, 0.28, 0.24)):
        wisp(p, [(x, 1.16, 0.05), (x + bx * 0.6, 1.18 + h * 0.55, 0.14), (x + bx * 1.8, 1.14 + h, 0.24)], [0.085, 0.06, 0.004], "head", 0.8, 0.04, 0.1)
    m.bone2("arm", "chest", (0.16, 0.86, 0))
    m.bone2("fore", "arm_", (0.40, 0.80, -0.02))
    p.add(tube([(0.16, 0.88, 0.0), (0.40, 0.80, -0.02), (0.52, 0.94, -0.18), (0.44, 1.06, -0.24), (0.38, 1.00, -0.20)], [0.035, 0.055, 0.05, 0.03, 0.006], 5), (0.75, 0.15, 0.2), "fore_r", 0.03, mirror=True)
    f = m.piece(0.01, 0.008, "paper", "ink", 1500)
    f.add(ell((0, 1.05, -0.06), (0.135, 0.17, 0.11)), "#f1ead8", "head")
    f.cut(box((0, 1.05, 0.04), (0.3, 0.3, 0.115), 0.0))
    f.cut(ell((0.052, 1.075, -0.16), (0.036, 0.018, 0.08), (0, 0, -16)), 0.004, mirror=True)
    f.paint(ell((0, 1.17, -0.15), (0.02, 0.045, 0.05)), "#4f9a93")
    f.paint(ell((0.075, 1.0, -0.14), (0.016, 0.045, 0.05), (0, 0, 14)), "#4f9a93", mirror=True)
    for i, a in enumerate((-62, -34, 34, 62)):
        t = np.radians(a)
        d = np.array((np.sin(t), np.cos(t), 0.25))
        o = np.array((0, 1.10, -0.06)) + d * 0.10
        f.add(ell(o + d * 0.12, (0.03, 0.13, 0.012), (0, 0, -a)), "#dfe9e0" if i % 2 else "#f1ead8", "head", 0.004)
    q = m.piece(0.01, 0.0, "leaf", "ink", 700)
    for i, (x, y, z) in enumerate(((0.34, 0.50, 0.10), (-0.36, 0.66, -0.10), (0.10, 0.34, -0.30), (-0.20, 0.92, 0.24))):
        q.add(ell((x, y, z), (0.05, 0.012, 0.028), (i * 40, i * 70, 30)), ["#c98a35", "#6d9440"][i % 2], "spin2" if y > 0.6 else "spin")
    return m


def rock(q, c, r, col, bone, seed=0, k=0.0):
    """不規則石塊：幾個錯開的方塊相交成稜角"""
    rng = np.random.default_rng(seed)
    r = np.array([r] * 3 if np.isscalar(r) else r)
    f1, lo, hi = box(c, r, r.min() * 0.25, rng.uniform(-25, 25, 3))
    f2, _, _ = box(c, r * 1.05, r.min() * 0.2, rng.uniform(20, 70, 3))
    q.add((lambda P: np.maximum(f1(P), f2(P) - r.min() * 0.22), lo, hi), col, bone, k)


def earth_spirit():
    """浮石拼成的小巨人，縫隙裡透出琥珀光"""
    m = base("earth_spirit", 1.4, "biped", False, 0.40, 0.66, 1.0)
    S = ["#8f7b62", "#a08b70", "#7d6a55", "#94826c"]
    p = m.piece(0.02, 0.0, "stone", "ink", 6400, soft=0.004)
    m.bone2("leg_up", "hips", (0.15, 0.34, 0))
    rock(p, (0, 0.42, 0), (0.17, 0.11, 0.14), S[2], "hips", 1)
    rock(p, (0, 0.72, 0), (0.27, 0.20, 0.20), S[0], "chest", 2)
    rock(p, (0, 1.08, -0.03), (0.17, 0.14, 0.15), S[1], "head", 3)
    m.bone2("arm", "chest", (0.33, 0.84, 0))
    m.bone2("fore", "arm_", (0.42, 0.56, -0.03))
    for s, b in ((1, "_r"), (-1, "_l")):
        rock(p, (0.16 * s, 0.15, -0.02), (0.11, 0.14, 0.14), S[2 if s > 0 else 3], "leg_up" + b, 4 + s)
        rock(p, (0.35 * s, 0.86, 0), (0.12, 0.11, 0.12), S[1], "arm" + b, 7 + s)
        rock(p, (0.43 * s, 0.50, -0.06), (0.14, 0.17, 0.15), S[0 if s > 0 else 1], "fore" + b, 10 + s)
        rock(p, (0.10 * s, 1.24, 0.0), (0.045, 0.09, 0.05), S[2], "head", 14 + s)
    p.paint(lambda P: np.abs(np.hypot(P[:, 0], P[:, 1] - 0.72) - 0.09) - 0.012 + (P[:, 2] > 0) * 1.0, "#e0a63e")
    p.paint(lambda P: np.maximum(np.abs(P[:, 0]) - 0.011, np.abs(P[:, 1] - 0.72) - 0.06) + (P[:, 2] > 0) * 1.0, "#e0a63e")
    g = m.piece(0.018, 0.03, "glow", "ink", 900, param=0.2)
    for c, r, b in (((0, 0.56, 0), (0.10, 0.07, 0.08), "hips"), ((0, 0.93, 0), (0.08, 0.06, 0.08), "chest"), ((0.33, 0.72, -0.02), (0.05, 0.09, 0.05), "arm_r"), ((-0.33, 0.72, -0.02), (0.05, 0.09, 0.05), "arm_l"), ((0.15, 0.30, 0), 0.06, "leg_up_r"), ((-0.15, 0.30, 0), 0.06, "leg_up_l")):
        g.add(ell(c, r), GLOW["earth"], b, 0.0)
    e = m.piece(0.009, 0.0, "glow", "ink", 200, param=0.4)
    e.add(box((0.07, 1.10, -0.185), (0.03, 0.016, 0.03), 0.008, (0, 0, -10)), "#ffdc7a", "head", mirror=True)
    q = m.piece(0.016, 0.02, "leaf", "ink", 800)
    q.add(ell((-0.12, 1.21, 0.0), (0.12, 0.035, 0.11), (0, 0, 8)), "#6d8f3c", "head")
    q.add(ell((0.34, 0.965, 0.0), (0.10, 0.03, 0.10)), "#7a9a44", "arm_r")
    return m


def clay_spirit_king():
    """黏土精靈王：陶土巨人，身上有手指按出來的紋路，頭頂嵌著五元素寶石的陶冠"""
    m = base("clay_spirit_king", 2.0, "biped", False, 0.62, 1.0, 1.42, weld=0.07)
    C, D, L = "#b0694a", "#8d4f38", "#c98263"
    m.bone2("leg_up", "hips", (0.22, 0.50, 0))
    p = m.piece(0.028, 0.10, "matte", "ink", 6800, soft=0.05)
    p.add(ell((0, 0.62, 0.02), (0.34, 0.26, 0.27)), C, "hips")
    p.add(ell((0, 1.02, 0.0), (0.46, 0.34, 0.32)), C, "chest", 0.14)
    p.add(ell((0, 1.42, -0.12), (0.23, 0.20, 0.21)), L, "head", 0.08)
    p.add(ell((0, 1.33, -0.24), (0.17, 0.09, 0.10)), L, "head", 0.05)
    m.bone2("arm", "chest", (0.46, 1.16, 0))
    m.bone2("fore", "arm_", (0.66, 0.78, -0.04))
    for s, b in ((1, "_r"), (-1, "_l")):
        p.add(tube([(0.22 * s, 0.50, 0), (0.25 * s, 0.14, -0.02)], [0.18, 0.17]), D, "leg_up" + b, 0.08)
        p.add(ell((0.25 * s, 0.10, -0.08), (0.18, 0.11, 0.22)), D, "leg_up" + b, 0.05)
        p.add(ell((0.48 * s, 1.18, 0.0), (0.21, 0.20, 0.20)), L, "arm" + b, 0.06)
        p.add(tube([(0.50 * s, 1.12, 0), (0.66 * s, 0.78, -0.04)], [0.15, 0.14]), C, "arm" + b, 0.06)
        p.add(tube([(0.66 * s, 0.78, -0.04), (0.66 * s, 0.46, -0.16)], [0.15, 0.20]), C, "fore" + b, 0.06)
        for i in range(3):
            p.add(tube([(0.60 * s + (i - 1) * 0.10, 0.36, -0.26), (0.60 * s + (i - 1) * 0.10, 0.22, -0.28)], [0.072, 0.055]), L, "fore" + b, 0.03)
    # 螺旋指紋與刻線
    r3 = lambda P, c: np.linalg.norm(P - np.array(c), axis=1)
    p.paint(lambda P: np.maximum(np.abs((r3(P, (0, 1.02, -0.30)) * 15 - np.arctan2(P[:, 1] - 1.02, P[:, 0]) / (2 * np.pi)) % 1 - 0.5) - 0.17, r3(P, (0, 1.02, -0.30)) - 0.24), D)
    for s in (1, -1):
        p.paint(lambda P, s=s: np.maximum(np.abs((r3(P, (0.60 * s, 1.20, -0.12)) * 17) % 1 - 0.5) - 0.18, r3(P, (0.60 * s, 1.20, -0.12)) - 0.19), D)
        for y in (0.60, 0.66):
            p.paint(lambda P, s=s, y=y: np.maximum(np.abs(P[:, 1] - y) - 0.014, 0.45 - np.abs(P[:, 0])), D)
    p.cut(ell((0.085, 1.46, -0.32), (0.045, 0.035, 0.08), (0, 0, -14)), 0.015, mirror=True)
    p.cut(box((0, 1.31, -0.36), (0.09, 0.014, 0.06), 0.01), 0.01)
    e = m.piece(0.01, 0.0, "glow", "ink", 240, param=0.35)
    e.add(ell((0.085, 1.455, -0.29), 0.026), "#ffd27a", "head", mirror=True)
    q = m.piece(0.018, 0.012, "stone", "ink", 1500)
    q.add(lathe((0, 1.60, -0.08), [(0.195, -0.05), (0.215, -0.04), (0.225, 0.05), (0.19, 0.05), (0.18, -0.05)], r=0.004), "#d9b98a", "head")
    g = m.piece(0.012, 0.0, "glow", "ink", 900, param=0.25)
    for i, k in enumerate(("water", "wood", "fire", "wind", "earth")):
        a = np.radians(-90 + (i - 2) * 40)
        x, z = np.cos(a) * 0.21, -0.08 + np.sin(a) * 0.21
        h = 0.17 if i == 2 else 0.12
        q.add(tube([(x, 1.62, z), (x * 1.06, 1.64 + h, z + (z + 0.08) * 0.06)], [0.05, 0.014]), "#d9b98a", "head", 0.012)
        g.add(ell((np.cos(a) * 0.236, 1.605, -0.08 + np.sin(a) * 0.236), 0.034), {"water": "#58b9ea", "wood": "#8fce45", "fire": "#ff7a2a", "wind": "#c9f5e6", "earth": "#f0b445"}[k], "head")
    return m


def spirit_amalgam():
    """五種元素繞著一顆還沒決定模樣的陶胎"""
    m = Model("spirit_amalgam", 1.35, "spirit", True)
    m.bone("hips", "root", (0, 0.72, 0))
    m.bone("head", "hips", (0, 0.74, 0))
    p = m.piece(0.016, 0.02, "matte", "ink", 1800, soft=0.02)
    p.add(ell((0, 0.74, 0), (0.20, 0.23, 0.19)), "#e2d6bf", "head")
    for i, (a, c) in enumerate(zip(range(5), ("#d2643a", "#4f97bd", "#6f963f", "#a9cdc2", "#a07b4a"))):
        t = 2 * np.pi * a / 5
        p.paint(lambda P, t=t: np.abs((np.arctan2(P[:, 0], -P[:, 2]) + P[:, 1] * 3.0 - t + np.pi) % (2 * np.pi) - np.pi) * np.hypot(P[:, 0], P[:, 2]) - 0.022, c)
    e = m.piece(0.008, 0.004, "gloss", "ink", 300)
    e.add(ell((0.07, 0.77, -0.175), (0.026, 0.036, 0.02), (0, -18, 0)), "#2a2028", "head", mirror=True)
    R = 0.42
    B = []
    for i in range(5):
        a = 2 * np.pi * i / 5 - np.pi / 2
        c = np.array((np.cos(a) * R, 0.74 + 0.10 * np.sin(i * 2.4), np.sin(a) * R))
        B.append((m.bone("orbit%d" % (i + 1), "hips", c), c))
    b, c = B[0]
    f = m.piece(0.015, 0.03, "matte", "mana_fire", 800, soft=0.03)
    f.add(ell(c, 0.085), (0.95, 0, 0.2), b)
    wisp(f, [c + (0, 0.04, 0), c + (0.02, 0.15, 0.01), c + (0.0, 0.26, 0.03)], [0.075, 0.05, 0.004], b, 0.9, 0.03, 0.1)
    b, c = B[1]
    f = m.piece(0.015, 0.03, "matte", "mana_water", 700, soft=0.03)
    f.add(ell(c, 0.09), (0.5, 0, 0.2), b)
    f.add(tube([c, c + (0, 0.18, 0)], [0.07, 0.006]), (0.9, 0.1, 0), b)
    b, c = B[2]
    f = m.piece(0.014, 0.004, "leaf", "ink", 900, soft=0.004)
    for i in range(7):
        t = 2 * np.pi * i / 7
        f.add(ell(c + (np.cos(t) * 0.06, 0.02 * (i % 3), np.sin(t) * 0.06), (0.085, 0.022, 0.045), (10 * i, -np.degrees(t), 25)), ["#5f8a38", "#7da645"][i % 2], b)
    b, c = B[3]
    f = m.piece(0.014, 0.0, "matte", "mana_wind", 800, soft=0.03)
    t = np.linspace(0, 1, 18)
    f.add(tube(np.column_stack([c[0] + np.cos(t * 13) * (0.02 + 0.09 * t), c[1] - 0.09 + 0.2 * t, c[2] + np.sin(t * 13) * (0.02 + 0.09 * t)]), 0.026 * np.sin(np.pi * (t * 0.9 + 0.05)) + 0.004), (0.8, 0.1, 0.2), b)
    b, c = B[4]
    f = m.piece(0.014, 0.0, "stone", "ink", 600, soft=0.004)
    rock(f, c, 0.075, "#9a8466", b, 5)
    rock(f, c + (0.07, -0.05, 0.02), 0.045, "#7d6a55", b, 6)
    return m


ALL = {f.__name__: f for f in (fire_spirit, water_spirit, wood_spirit, wind_spirit, earth_spirit, clay_spirit_king, spirit_amalgam)}
