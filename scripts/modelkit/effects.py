"""法術的實體（fx_*，面向 -Z 飛行）與會從石縫裡長出來的地形物件（t_*）。
fx_* 的表面都是 "mana"，顏色由施放者的派系決定。"""
import numpy as np
from .sdf import *
from .beasts import wisp
from .props import block, put
from .figure import unit
from .warlock import chain
from .devices import TAU, BONE, _slab

HOT, WARM, SMOKE = (0.98, 0.0, 0.2), (0.85, 0.25, 0.2), (0.6, 0.6, 0.2)


def fx(name, h, res=0.03, k=0.03, tris=1600):
    m = Model(name, h, "object", True)
    m.bone("body", "root", (0, 0, 0))
    m.bone("spin", "body", (0, 0, 0))
    return m, m.piece(res, k, "matte", "mana", tris, soft=0.03)


def spiral(p, a0, turns, r0, r1, y0, y1, w, bone="spin", n=26, col=WARM, power=1.0):
    t = np.linspace(0, 1, n)
    a = a0 + t * turns
    r = r0 + (r1 - r0) * t ** power
    p.add(tube(np.stack([np.cos(a) * r, y0 + (y1 - y0) * t, np.sin(a) * r], -1), w * np.sin(np.pi * np.clip(t * 0.94 + 0.03, 0, 1)) ** 0.7 + 0.003), col, bone)


def fx_comet():
    """拖著尾焰的魔力團（半徑 1）"""
    m, p = fx("fx_comet", 2.0, 0.075, 0.15, 1500)
    p.add(ell((0, 0, 0), (0.72, 0.72, 0.80)), HOT, "body")
    r = np.random.default_rng(3)
    for i in range(7):
        a = TAU * i / 7 + 0.3
        x, y = np.cos(a), np.sin(a)
        L = r.uniform(1.6, 2.9)
        p.add(tube([(x * 0.42, y * 0.42, 0.05), (x * 0.66, y * 0.66, 0.65), (x * 0.40 - y * 0.25, y * 0.40 + x * 0.25, L * 0.65), (x * 0.12, y * 0.12, L)], [0.34, 0.27, 0.15, 0.01], 5), (0.75, 0.35 + 0.05 * (i % 3), 0.2), "body")
    p.add(tube([(0, 0, 0.3), (0.05, 0.1, 1.7), (0, 0, 3.4)], [0.55, 0.28, 0.01], 5), (0.9, 0.3, 0.2), "body")
    return m


def fx_dart():
    """奧術飛彈：一枚箭頭狀的星"""
    m, p = fx("fx_dart", 1.0, 0.05, 0.05, 700)
    p.add(tube([(0, 0, -1.2), (0, 0, -0.35), (0, 0, 0.5), (0, 0, 2.2)], [0.01, 0.34, 0.20, 0.01], 4), HOT, "body")
    for i in range(3):
        a = TAU * i / 3 + 0.5
        p.add(tube([(0, 0, -0.1), (np.cos(a) * 0.62, np.sin(a) * 0.62, 0.45), (np.cos(a) * 0.70, np.sin(a) * 0.70, 1.15)], [0.16, 0.11, 0.01], 4), (0.8, 0.2, 0.2), "body")
    return m


def fx_crescent():
    """奧術波動：一道橫切過去的新月（半徑 1）"""
    m, p = fx("fx_crescent", 0.6, 0.042, 0.02, 1500)
    t = np.linspace(-1, 1, 21)
    for dz, w, h, c in ((0.0, 0.20, 1.0, HOT), (0.24, 0.11, 0.9, (0.75, 0.3, 0.2)), (0.44, 0.06, 0.78, (0.6, 0.5, 0.2))):
        a = t * 1.35 * h
        p.add(tube(np.stack([np.sin(a) * 1.25, 0.10 * t * t, -np.cos(a) * 1.0 + 0.62 + dz], -1), w * (1 - np.abs(t) ** 2.4) + 0.006), c, "body")
    for x in (-0.6, -0.15, 0.35, 0.75):
        p.add(tube([(x, 0, 0.05 + x * x * 0.4), (x * 1.05, 0.05, 0.5 + x * x * 0.4), (x * 1.02, 0.0, 1.05)], [0.030, 0.022, 0.003], 4), (0.7, 0.5, 0.2), "body")
    return m


def fx_burst():
    """炸開的冠：放射狀的尖焰（半徑 1，底在 y=0）"""
    m, p = fx("fx_burst", 1.2, 0.05, 0.05, 2600)
    p.add(ell((0, 0.12, 0), (0.42, 0.34, 0.42)), HOT, "body")
    r = np.random.default_rng(7)
    for ring, (n, el, L) in enumerate(((11, 0.22, 1.05), (8, 0.75, 1.0), (4, 1.2, 0.95))):
        for i in range(n):
            a = TAU * (i + 0.5 * ring) / n + r.uniform(-0.15, 0.15)
            e = el + r.uniform(-0.12, 0.12)
            d = np.array((np.cos(a) * np.cos(e), np.sin(e), np.sin(a) * np.cos(e)))
            l = L * r.uniform(0.75, 1.15)
            s = np.array((-d[2], 0, d[0])) * r.uniform(-0.2, 0.2)
            p.add(tube([d * 0.25, d * l * 0.55 + s, d * l], [0.15, 0.105, 0.004], 4), (0.95 - 0.12 * ring, 0.12 + 0.08 * (i % 3), 0.2), "body")
    return m


def fx_tornado():
    m, p = fx("fx_tornado", 3.0, 0.05, 0.0, 3400)
    m.bone("spin2", "body", (0, 0, 0))
    for i in range(5):
        spiral(p, TAU * i / 5, 7.5, 0.16, 0.95, 0.02, 2.9 - 0.2 * (i % 2), 0.105, "spin" if i % 2 else "spin2", 34, ((0.9, 0.7, 0.8)[i % 3], 0.30, 0.2), 1.5)
    for i in range(3):
        spiral(p, TAU * i / 3 + 0.5, 4.2, 0.55, 0.85, 0.05, 0.18, 0.06, "spin", 20, (0.7, 0.45, 0.2))
    return m


def fx_wave():
    """潮汐波：捲起來的浪（寬 2，往 -Z 前進）"""
    m, p = fx("fx_wave", 1.3, 0.062, 0.08, 3400)
    for i, x in enumerate(np.linspace(-0.95, 0.95, 13)):
        h = 0.95 + 0.16 * np.sin(i * 1.9) - 0.35 * abs(x) ** 3
        c = 0.10 * np.sin(i * 2.3)
        p.add(tube([(x, 0.02, 0.75), (x, 0.32 * h, 0.36), (x, 0.78 * h, 0.12), (x, 1.06 * h, -0.16 + c), (x + 0.03, 0.98 * h, -0.46 + c), (x + 0.02, 0.76 * h, -0.58 + c)], [0.12, 0.19, 0.17, 0.12, 0.07, 0.012], 5), (0.62 + 0.10 * (i % 3), 0.12, 0.2), "body")
        if i % 2 == 0:
            p.add(ell((x, 0.92 * h, -0.42 + c), (0.085, 0.07, 0.085)), HOT, "body")
    for x in (-0.8, -0.3, 0.25, 0.75):
        p.add(ell((x, 1.22 + 0.08 * np.sin(x * 9), -0.42), 0.045), HOT, "body")
    return m


def fx_pillar():
    """從天而降的光：中心光柱外纏著兩條光帶（高 8、半徑 1）"""
    m, p = fx("fx_pillar", 8.0, 0.09, 0.02, 3000)
    p.add(tube([(0, 0.0, 0), (0, 4, 0), (0, 8, 0)], [0.44, 0.34, 0.30], 2), HOT, "body")
    for i in range(3):
        spiral(p, TAU * i / 3, 9.0, 0.95, 0.52, 0.05, 7.6, 0.10, "spin", 60, (0.85, 0.25, 0.2))
    for i in range(9):
        a = TAU * i / 9
        p.add(tube([(np.cos(a) * 0.35, 0.12, np.sin(a) * 0.35), (np.cos(a) * 0.9, 0.10, np.sin(a) * 0.9), (np.cos(a) * 1.35, 0.32, np.sin(a) * 1.35)], [0.16, 0.10, 0.006], 4), (0.8, 0.25, 0.2), "body")
    return m


def fx_sword():
    """審判：劍尖朝下的光之巨劍（長 3.2，尖端在原點）"""
    m, p = fx("fx_sword", 3.2, 0.045, 0.02, 2200)
    p.add(poly((0, 0, 0), [(0, 0.0), (0.20, 0.42), (0.17, 2.25), (-0.17, 2.25), (-0.20, 0.42)], 0.055, r=0.015), (0.85, 0.0, 0.2), "body")
    p.add(poly((0, 0, 0), [(0, 0.35), (0.055, 0.6), (0.05, 2.2), (-0.05, 2.2), (-0.055, 0.6)], 0.075, r=0.015), HOT, "body")
    for s in (1, -1):
        p.add(tube([(0, 2.30, 0), (0.42 * s, 2.28, 0), (0.70 * s, 2.52, 0)], [0.10, 0.085, 0.01], 5), (0.95, 0.05, 0.2), "body")
        for i in range(4):
            p.add(ell(((0.20 + i * 0.13) * s, 2.16 - 0.02 * i, 0), (0.05, 0.20 - i * 0.025, 0.035), (0, 0, 20 * s)), (0.8, 0.15, 0.2), "body")
    p.add(cap((0, 2.3, 0), (0, 2.95, 0), 0.062), (0.7, 0.0, 0.2), "body")
    p.add(ell((0, 3.05, 0), 0.115), HOT, "body")
    return m


def fx_hand():
    """從地底伸出的影之手（高 1.6）"""
    m, p = fx("fx_hand", 1.7, 0.034, 0.05, 2600)
    p.add(tube([(0, -0.1, 0), (0.03, 0.4, 0.02), (0, 0.80, 0)], [0.24, 0.13, 0.17], 4), (0.35, 0.2, 0.2), "body")
    for i, (x, l) in enumerate(((-0.17, 0.62), (-0.06, 0.74), (0.06, 0.72), (0.17, 0.58))):
        p.add(tube([(x, 0.86, 0), (x * 1.9, 0.86 + l * 0.48, 0.12), (x * 1.8, 0.86 + l * 0.92, -0.06), (x * 1.3, 0.86 + l, -0.30)], [0.085, 0.066, 0.050, 0.006], 5), (0.6, 0.1, 0.2), "body")
    p.add(tube([(0.13, 0.66, 0), (0.40, 0.82, -0.06), (0.44, 1.05, -0.22)], [0.085, 0.066, 0.006], 5), (0.6, 0.1, 0.2), "body")
    for i in range(5):
        a = TAU * i / 5
        p.add(tube([(np.cos(a) * 0.15, 0.02, np.sin(a) * 0.15), (np.cos(a) * 0.45, 0.10, np.sin(a) * 0.45), (np.cos(a + 0.4) * 0.60, 0.34, np.sin(a + 0.4) * 0.60)], [0.12, 0.08, 0.005], 4), SMOKE, "body")
    return m


def fx_vine():
    """繞上去的藤（高 2、半徑 0.7）：木系與祝福類法術"""
    m = Model("fx_vine", 2.2, "object", True)
    m.bone("body", "root", (0, 0, 0))
    m.bone("spin", "body", (0, 0, 0))
    q = m.piece(0.026, 0.0, "wood", "ink", 1500)
    l = m.piece(0.026, 0.004, "leaf", "ink", 2200, soft=0.003)
    f = m.piece(0.026, 0.0, "matte", "mana", 500, soft=0.02)
    r = np.random.default_rng(5)
    for i in range(3):
        t = np.linspace(0, 1, 34)
        a = TAU * i / 3 + t * 6.2
        R = 0.72 - 0.25 * t
        pts = np.stack([np.cos(a) * R, t * 2.0, np.sin(a) * R], -1)
        q.add(tube(pts, 0.040 * (1 - t) + 0.010), "#5a7a35", "spin")
        for j in range(3, 34, 3):
            d = unit((np.cos(a[j]), 0.4, np.sin(a[j])))
            c = pts[j] + d * 0.10
            l.add(ell(c, (0.052, 0.020, 0.115), (r.uniform(-30, 30), 90 - np.degrees(a[j]), r.uniform(-30, 30))), ["#7fae45", "#5d8f38", "#a8c25a"][j % 3], "spin")
        f.add(ell(pts[-1] + (0, 0.05, 0), 0.085), HOT, "spin")
    return m


def fx_rock():
    m = Model("fx_rock", 1.0, "object", True)
    m.bone("body", "root", (0, 0, 0))
    r = np.random.default_rng(12)
    q = m.piece(0.055, 0.02, "stone", "ink", 900)
    q.add(ell((0, 0, 0), (0.52, 0.44, 0.48)), "#8d7a5e", "body")
    for i in range(12):
        n = unit(r.normal(0, 1, 3))
        d = r.uniform(0.30, 0.42)
        q.cut((lambda P, n=n, d=d: d - P @ n + np.clip(np.linalg.norm(P, axis=-1) - 0.7, 0, 9) * 4, np.full(3, -0.7), np.full(3, 0.7)), 0.02)
    e = m.piece(0.03, 0.0, "glow", "ink", 300, param=0.35)
    e.add(tube([(-0.2, 0.30, -0.25), (0.02, 0.24, -0.36), (0.12, 0.02, -0.40), (0.25, -0.08, -0.33)], 0.022), "#ffc14a", "body")
    return m


def fx_shard():
    """魔晶碎片：治療、智慧等輕法術繞身飛的光點"""
    m, p = fx("fx_shard", 1.0, 0.055, 0.0, 300)
    p.add(tube([(0, -0.5, 0), (0, 0, 0), (0, 0.8, 0)], [0.01, 0.26, 0.01], 1), HOT, "body")
    return m


def fx_wings():
    """聖光之翼：在身後張開一瞬（寬 4）"""
    from .holy import feathers
    m, p = fx("fx_wings", 2.2, 0.036, 0.0, 6000)
    for s in (1, -1):
        m.bone("wing1_" + ("r" if s > 0 else "l"), "body", (0.08 * s, 0.9, 0.1))
        b = "wing1_" + ("r" if s > 0 else "l")
        feathers(p, (0.08 * s, 0.85, 0.1), (1.55, 0.95), [(11, 1.25, 0.05, -4, 74), (9, 0.75, 0.02, -8, 60)], b, b, s, [(0.92, 0.12, 0.1), (0.75, 0.25, 0.1)], 0.45, 0.030)
    return m


def fx_skull():
    """瘟疫的骷髏煙：升起、張口、散去（高 1.4）"""
    m, p = fx("fx_skull", 1.5, 0.036, 0.05, 2400)
    m.bone("jaw", "body", (0, 0.72, 0.05))
    o = np.array((0, 0.95, 0))
    p.add(ell(o, (0.40, 0.38, 0.42)), (0.75, 0.1, 0.2), "body")
    p.add(ell(o + (0, -0.24, -0.16), (0.25, 0.20, 0.26)), (0.75, 0.1, 0.2), "body")
    for s in (1, -1):
        p.cut(ell(o + (0.16 * s, -0.02, -0.38), (0.115, 0.125, 0.20), (0, 0, 10 * s)), 0.03)
    p.cut(ell(o + (0, -0.20, -0.42), (0.045, 0.075, 0.10)), 0.02)
    for s in (1, -1):                                    # 眼窩、鼻孔與牙縫塗成最深的墨
        p.paint(ell(o + (0.16 * s, -0.02, -0.30), (0.125, 0.135, 0.22), (0, 0, 10 * s)), (0.0, 0.0, 0.0), 0.012)
    p.paint(ell(o + (0, -0.20, -0.36), (0.05, 0.08, 0.16)), (0.0, 0.0, 0.0), 0.012)
    for x in (-0.13, -0.045, 0.045, 0.13):
        p.paint(box(o + (x, -0.385, -0.36), (0.012, 0.055, 0.16), 0.002), (0.0, 0.0, 0.0), 0.008)
    p.add(tube([(0.22, 0.62, 0.02), (0.15, 0.48, -0.26), (-0.15, 0.48, -0.26), (-0.22, 0.62, 0.02)], [0.07, 0.085, 0.085, 0.07], 4), (0.65, 0.15, 0.2), "jaw", 0.02)
    for i in range(6):
        a = TAU * i / 6
        p.add(tube([(np.cos(a) * 0.20, 0.80, np.sin(a) * 0.14 + 0.24), (np.cos(a) * 0.30, 0.45, np.sin(a) * 0.20 + 0.34), (np.cos(a + 0.7) * 0.20, 0.02, np.sin(a + 0.7) * 0.16 + 0.30)], [0.13, 0.075, 0.006], 5), SMOKE, "body")
    return m


def fx_rune():
    """打轉的星盤（半徑 1，平躺）"""
    m, p = fx("fx_rune", 0.3, 0.036, 0.0, 2400)
    p.add(torus((0, 0, 0), 0.95, 0.040), HOT, "spin")
    p.add(torus((0, 0, 0), 0.62, 0.026), (0.8, 0, 0.2), "spin")
    for k in range(2):
        v = [np.array((np.cos(TAU * i / 3 + k * np.pi / 3), 0, np.sin(TAU * i / 3 + k * np.pi / 3))) * 0.95 for i in range(4)]
        for i in range(3):
            p.add(cap(v[i], v[i + 1], 0.022), (0.85, 0, 0.2), "spin")
    for i in range(6):
        a = TAU * i / 6 + 0.26
        p.add(ell((np.cos(a) * 0.79, 0, np.sin(a) * 0.79), 0.055), HOT, "spin")
    return m


# ---------------------------------------------------------------- 地形

def terrain(name, h):
    m = Model(name, h, "object", False)
    m.bone("body", "root", (0, 0, 0))
    return m


def slabs(m, seed, col, n=4, r=0.30, h=(0.12, 0.45), tilt=26):
    """被頂起來、翹開的地磚"""
    g = np.random.default_rng(seed)
    for i in range(n):
        a = TAU * i / n + g.uniform(-0.4, 0.4)
        R = r * g.uniform(0.7, 1.25)
        put(m, block((np.cos(a) * R, g.uniform(*h) * 0.4, np.sin(a) * R), (g.uniform(0.09, 0.17), g.uniform(*h) * 0.5, g.uniform(0.08, 0.14)), 0.025, shade(col, g.uniform(0.85, 1.1)), (tilt * np.sin(a), -np.degrees(a) + g.uniform(-20, 20), -tilt * np.cos(a))), "stone", bone="body")


def t_fire_a():
    m = terrain("t_fire_a", 1.1)
    slabs(m, 2, "#4a3a34", 5, 0.34, (0.2, 0.55))
    f = m.piece(0.026, 0.05, "matte", "mana_fire", 1500, soft=0.03)
    m.bone("tail1", "body", (0, 0.25, 0))
    f.add(ell((0, 0.05, 0), (0.26, 0.10, 0.26)), HOT, "body")
    for x, z, h in ((0, 0, 0.95), (0.13, 0.06, 0.62), (-0.12, 0.05, 0.72), (0.02, -0.14, 0.50)):
        f.add(tube([(x, 0.05, z), (x * 1.4 + 0.04, h * 0.42, z), (x * 0.7 - 0.05, h * 0.75, z), (x * 0.9, h, z)], [0.12, 0.105, 0.055, 0.004], 5), (0.92, 0.2, 0.2), ("body", "tail1", 0.1, 0.35))
    return m


def t_fire_b():
    m = terrain("t_fire_b", 0.7)
    q = m.piece(0.03, 0.05, "stone", "ink", 1300)
    q.add(ell((0, 0.0, 0), (0.42, 0.34, 0.38)), "#33262a", "body")
    q.add(ell((0.22, 0.02, 0.12), (0.24, 0.20, 0.22)), "#3f2e2e", "body")
    q.cut(ell((0, 0.36, 0), (0.17, 0.12, 0.16)), 0.03)
    e = m.piece(0.018, 0.0, "glow", "ink", 700, param=0.5)
    e.add(ell((0, 0.265, 0), (0.14, 0.03, 0.13)), "#ff9a2e", "body")
    for a in (0.3, 1.6, 2.9, 4.1, 5.3):
        d = np.array((np.cos(a), 0, np.sin(a) * 0.9))
        e.add(tube([d * 0.14 + (0, 0.29, 0), d * 0.29 + (0.02, 0.22, 0.02), d * 0.375 + (0, 0.11, 0), d * 0.43 + (0.03, 0.0, 0)], [0.022, 0.019, 0.016, 0.010], 3), "#ff7a1e", "body")
    f = m.piece(0.024, 0.02, "matte", "mana_fire", 500, soft=0.03)
    m.bone("tail1", "body", (0, 0.3, 0))
    f.add(tube([(0, 0.27, 0), (0.05, 0.42, 0), (-0.02, 0.56, 0), (0.02, 0.70, 0)], [0.08, 0.07, 0.04, 0.003], 5), (0.92, 0.2, 0.2), "tail1")
    return m


def t_water_a():
    m = terrain("t_water_a", 0.8)
    w = m.piece(0.028, 0.04, "matte", "mana_water", 2000, soft=0.03)
    w.add(ell((0, 0.01, 0), (0.60, 0.030, 0.48)), (0.55, 0, 0.3), "body")
    w.add(ell((0.35, 0.01, 0.25), (0.30, 0.026, 0.24)), (0.55, 0, 0.3), "body")
    for x, z, h, b in ((0.0, 0.0, 0.72, 0.20), (-0.22, 0.06, 0.45, -0.14), (0.24, 0.12, 0.38, 0.13)):
        w.add(tube([(x, 0.0, z), (x - b * 0.2, h * 0.55, z), (x + b * 0.4, h, z), (x + b, h * 0.86, z - 0.02), (x + b * 0.95, h * 0.66, z - 0.03)], [0.10, 0.075, 0.055, 0.035, 0.004], 6), (0.8, 0.1, 0.2), "body")
    return m


def t_water_b():
    m = terrain("t_water_b", 0.8)
    w = m.piece(0.028, 0.03, "matte", "mana_water", 700, soft=0.03)
    w.add(ell((0, 0.01, 0), (0.55, 0.028, 0.50)), (0.5, 0, 0.3), "body")
    l = m.piece(0.020, 0.0, "leaf", "ink", 1300)
    for x, z, r in ((-0.20, -0.12, 0.17), (0.16, 0.10, 0.14), (0.05, -0.28, 0.11)):
        l.add(ell((x, 0.045, z), (r, 0.012, r)), "#6f9a56", "body")
        l.cut(poly((x, 0.05, z), [(0, 0), (r * 1.2, r * 0.35), (r * 1.2, -r * 0.35)], 0.1, (90, 0, 0), r=0.0), 0.002)
    for i in range(6):
        x, z = 0.30 + 0.05 * (i % 3), -0.05 + 0.06 * i
        l.add(tube([(x, 0, z), (x + 0.02 * (i % 2), 0.35, z), (x + 0.10 * (-1) ** i, 0.62 + 0.04 * i, z)], [0.014, 0.012, 0.003], 4), "#7c9a4a", "body")
    f = m.piece(0.016, 0.004, "matte", "ink", 600)
    for i in range(7):
        a = TAU * i / 7
        f.add(ell((-0.20 + np.cos(a) * 0.045, 0.095, -0.12 + np.sin(a) * 0.045), (0.045, 0.014, 0.024), (0, -np.degrees(a), 32)), "#e8b9c4", "body")
    f.add(ell((-0.20, 0.10, -0.12), 0.022), "#e0b040", "body")
    return m


def t_wood_a():
    """頂開石磚的小樹"""
    m = terrain("t_wood_a", 1.15)
    slabs(m, 5, "#b5a384", 4, 0.30, (0.10, 0.28), 20)
    q = m.piece(0.022, 0.02, "wood", "ink", 900)
    q.add(tube([(0, 0, 0), (0.03, 0.30, 0.01), (-0.02, 0.62, 0.0), (0.02, 0.85, 0)], [0.075, 0.050, 0.036, 0.010], 5), "#6f5638", "body")
    q.add(tube([(-0.01, 0.50, 0), (0.14, 0.66, 0.03), (0.22, 0.80, 0.02)], [0.030, 0.020, 0.005], 4), "#6f5638", "body")
    q.add(tube([(0.0, 0.42, 0), (-0.14, 0.58, -0.03), (-0.20, 0.72, -0.04)], [0.028, 0.018, 0.005], 4), "#6f5638", "body")
    l = m.piece(0.024, 0.02, "leaf", "ink", 1800)
    g = np.random.default_rng(3)
    for x, y, z, r in ((0.02, 0.94, 0, 0.20), (0.24, 0.84, 0.03, 0.15), (-0.21, 0.78, -0.04, 0.15), (0.05, 0.80, 0.14, 0.13), (0.0, 0.82, -0.14, 0.12)):
        for j in range(5):
            d = g.normal(0, 1, 3) * r * 0.42
            l.add(ell(np.array((x, y, z)) + d, (r * 0.62, r * 0.40, r * 0.62), (g.uniform(-25, 25), 0, g.uniform(-25, 25))), ["#6f9a3f", "#5a8438", "#8fb04f"][j % 3], "body")
    return m


def t_wood_b():
    m = terrain("t_wood_b", 0.6)
    l = m.piece(0.020, 0.0, "leaf", "ink", 2400, soft=0.004)
    g = np.random.default_rng(8)
    for i in range(11):
        a = TAU * i / 11 + g.uniform(-0.2, 0.2)
        R, h = g.uniform(0.26, 0.44), g.uniform(0.28, 0.50)
        d = np.array((np.cos(a), 0, np.sin(a)))
        pts = spline([(0, 0, 0), d * R * 0.45 + (0, h, 0), d * R + (0, h * 0.62, 0)], 8)
        l.add(tube(pts, np.linspace(0.013, 0.003, len(pts))), "#5a7a35", "body")
        for j in range(3, len(pts) - 1, 2):
            s = np.cross(d, (0, 1, 0))
            for k in (1, -1):
                l.add(ell(pts[j] + s * 0.045 * k, (0.050, 0.008, 0.020), (0, -np.degrees(np.arctan2((s * k)[2], (s * k)[0])), -14)), ["#6f9a3f", "#83a848"][j % 2], "body")
    f = m.piece(0.016, 0.004, "matte", "ink", 900)
    for x, z, h, c in ((0.16, -0.14, 0.42, "#e6dcc0"), (-0.18, -0.08, 0.50, "#d98a5a"), (0.04, 0.20, 0.36, "#e6dcc0")):
        f.add(tube([(x * 0.6, 0, z * 0.6), (x, h, z)], [0.010, 0.008]), "#5a7a35", "body")
        for i in range(6):
            a = TAU * i / 6
            f.add(ell((x + np.cos(a) * 0.042, h + 0.012, z + np.sin(a) * 0.042), (0.040, 0.012, 0.024), (0, -np.degrees(a), 18)), c, "body")
        f.add(ell((x, h + 0.02, z), 0.020), "#d9a63a", "body")
    return m


def t_wind():
    m = terrain("t_wind", 1.1)
    m.bone("spin", "body", (0, 0, 0))
    m.bone("spin2", "body", (0, 0, 0))
    p = m.piece(0.026, 0.0, "matte", "mana_wind", 2000, soft=0.03)
    for i in range(3):
        spiral(p, TAU * i / 3, 5.2, 0.10, 0.36, 0.02, 1.0 - 0.1 * i, 0.034, "spin", 26, (0.85, 0.30, 0.2), 1.3)
    l = m.piece(0.018, 0.0, "leaf", "ink", 600)
    for i in range(6):
        a = i * 1.9
        l.add(ell((np.cos(a) * 0.34, 0.25 + i * 0.13, np.sin(a) * 0.34), (0.060, 0.010, 0.030), (30 * (-1) ** i, 60 * i, 20)), ["#c98a3a", "#8a9a4a", "#b86a3a"][i % 3], "spin2")
    return m


def t_earth_a():
    m = terrain("t_earth_a", 1.1)
    slabs(m, 9, "#a08c6a", 7, 0.26, (0.35, 1.15), 17)
    slabs(m, 4, "#8d7a5e", 5, 0.48, (0.12, 0.35), 32)
    return m


def t_earth_b():
    m = terrain("t_earth_b", 0.9)
    q = m.piece(0.030, 0.03, "stone", "ink", 1100)
    g = np.random.default_rng(6)
    q.add(ell((0, 0.10, 0), (0.42, 0.28, 0.36)), "#8d7a5e", "body")
    q.add(ell((0.26, 0.05, 0.16), (0.22, 0.17, 0.20)), "#a08c6a", "body")
    for i in range(9):
        n = unit(g.normal(0, 1, 3) * (1, 0.6, 1) + (0, 0.5, 0))
        q.cut((lambda P, n=n, d=g.uniform(0.24, 0.32): d - (P - (0, 0.08, 0)) @ n + np.clip(np.linalg.norm(P, axis=-1) - 0.7, 0, 9) * 4, np.full(3, -0.8), np.full(3, 0.8)), 0.02)
    c = m.piece(0.018, 0.0, "gloss", "ink", 700)
    for i, (x, z, h, tx, tz) in enumerate(((0.0, 0.0, 0.80, 0.05, 0.0), (-0.16, 0.05, 0.55, -0.20, 0.04), (0.13, -0.08, 0.60, 0.20, -0.10), (0.05, 0.14, 0.46, 0.10, 0.18))):
        a, b = np.array((x, 0.15, z)), np.array((x + tx, h, z + tz))
        d = b - a
        c.add(tube([a, a + d * 0.78, b], [0.062, 0.055, 0.004]), ["#d9a63a", "#c98a2a", "#e8c46a"][i % 3], "body")
    return m


def t_plague_a():
    m = terrain("t_plague_a", 0.9)
    q = m.piece(0.022, 0.010, "matte", "ink", 2600, soft=0.004)
    g = np.random.default_rng(2)
    for i, (x, z, h, r) in enumerate(((0.0, 0.0, 0.72, 0.24), (0.27, 0.05, 0.45, 0.17), (-0.24, 0.08, 0.52, 0.19), (0.08, -0.24, 0.30, 0.13), (-0.12, -0.20, 0.20, 0.10), (0.18, 0.26, 0.24, 0.11))):
        b = g.uniform(-0.06, 0.06)
        q.add(tube([(x, 0, z), (x + b, h * 0.5, z), (x + b * 0.4, h, z)], [r * 0.30, r * 0.20, r * 0.24], 4), "#cfc79c", "body")
        T = (g.uniform(-12, 12), 0, g.uniform(-12, 12))
        q.add(lathe((x + b * 0.4, h - r * 0.10, z), [(r * 0.2, 0.02), (r * 0.98, -r * 0.10), (r, 0.0), (r * 0.72, r * 0.42), (r * 0.25, r * 0.60), (0.01, r * 0.62)], 1, 1, T, r=0.004), ["#7f9a35", "#8a5a72", "#b08a3a"][i % 3], "body")
        for j in range(5):
            a = j * 2.4 + i
            q.paint(ell((x + b * 0.4 + np.cos(a) * r * 0.55, h + r * 0.34, z + np.sin(a) * r * 0.55), r * 0.16), "#e0dcae")
    return m


def t_plague_b():
    m = terrain("t_plague_b", 0.7)
    w = m.piece(0.026, 0.05, "matte", "mana_plague", 1600, soft=0.03)
    w.add(ell((0, 0.01, 0), (0.56, 0.045, 0.46)), (0.45, 0, 0.3), "body")
    w.add(ell((-0.30, 0.01, 0.22), (0.26, 0.035, 0.22)), (0.45, 0, 0.3), "body")
    for x, z, r in ((0.12, -0.06, 0.12), (-0.16, 0.10, 0.09), (0.28, 0.12, 0.07), (-0.05, -0.22, 0.06)):
        w.add(ell((x, 0.05 + r * 0.3, z), r), (0.85, 0.05, 0.2), "body", 0.02)
    m.bone("tail1", "body", (0, 0.15, 0))
    m.bone("tail2", "tail1", (0, 0.40, 0))
    w.add(tube([(0, 0.03, 0.05), (0.05, 0.25, 0.05), (-0.05, 0.45, 0.05), (0.04, 0.68, 0.06)], [0.055, 0.080, 0.050, 0.004], 5), (0.75, 0.5, 0.2), ("tail1", "tail2", 0.25, 0.45), 0.03)
    b = m.piece(0.018, 0.006, "matte", "ink", 500)
    b.add(ell((0.34, 0.06, -0.14), (0.085, 0.075, 0.095)), BONE, "body")
    for s in (1, -1):
        b.cut(ell((0.34 + 0.033 * s, 0.07, -0.225), (0.024, 0.026, 0.03)), 0.004)
    return m


def t_holy_a():
    m = terrain("t_holy_a", 0.75)
    l = m.piece(0.018, 0.0, "leaf", "ink", 1000)
    f = m.piece(0.016, 0.004, "matte", "ink", 2200, soft=0.004)
    g = m.piece(0.014, 0.0, "glow", "ink", 300, param=0.35)
    r = np.random.default_rng(4)
    for i in range(7):
        a = TAU * i / 7 + r.uniform(-0.3, 0.3)
        R, h = r.uniform(0.08, 0.30), r.uniform(0.38, 0.70)
        c = np.array((np.cos(a) * R, h, np.sin(a) * R))
        t = np.array((np.cos(a), 0, np.sin(a)))
        l.add(tube([c * (0.5, 0, 0.5), c * (0.8, 0.6, 0.8), c], [0.012, 0.010, 0.009], 4), "#7f9a5a", "body")
        l.add(ell(c * (0.7, 0.35, 0.7) + t * 0.06, (0.10, 0.012, 0.028), (0, -np.degrees(a), 38)), "#8fa866", "body")
        for j in range(5):
            b = TAU * j / 5 + i
            d = np.array((np.cos(b), 0.9, np.sin(b)))
            f.add(tube([c, c + d * 0.055, c + d * 0.085 + np.array((np.cos(b), 0, np.sin(b))) * 0.03], [0.012, 0.028, 0.004], 3), "#f0e6cc" if i % 2 else "#e6bd55", "body", 0.004)
        g.add(ell(c + (0, 0.045, 0), 0.020), "#ffd873", "body")
    return m


def t_holy_b():
    m = terrain("t_holy_b", 0.8)
    q = m.piece(0.018, 0.012, "matte", "ink", 1700)
    g = m.piece(0.014, 0.0, "glow", "ink", 700, param=0.6)
    for i, (x, z, h, r) in enumerate(((0.0, 0.0, 0.60, 0.070), (0.15, 0.06, 0.40, 0.060), (-0.14, 0.07, 0.46, 0.065), (0.06, -0.15, 0.28, 0.055), (-0.10, -0.12, 0.20, 0.055), (0.22, -0.10, 0.16, 0.05))):
        q.add(cap((x, 0, z), (x, h, z), r * 0.92), "#e9dfc6", "body")
        q.add(ell((x, 0.01, z), (r * 1.9, 0.035, r * 1.9)), "#ddd0b0", "body", 0.03)
        for j in range(3):
            a = j * 2.2 + i
            q.add(tube([(x + np.cos(a) * r * 0.9, h, z + np.sin(a) * r * 0.9), (x + np.cos(a) * r, h - 0.08 - 0.03 * j, z + np.sin(a) * r)], [0.016, 0.020]), "#efe7d2", "body", 0.01)
        g.add(tube([(x, h + r * 0.8, z), (x + 0.004, h + r * 0.8 + 0.055, z), (x, h + r * 0.8 + 0.14, z)], [0.013, 0.024, 0.002], 4), "#ffd15a", "body")
    return m


def t_dark_a():
    m = terrain("t_dark_a", 0.95)
    q = m.piece(0.024, 0.010, "stone", "ink", 1300)
    q.add(poly((0, 0, 0), [(-0.25, -0.1), (0.25, -0.1), (0.24, 0.55), (0.16, 0.76), (0.0, 0.84), (-0.16, 0.76), (-0.24, 0.55)], 0.075, (7, 0, -7), r=0.02), "#6f6878", "body")
    q.cut(poly((0.14, 0.82, 0), [(-0.05, 0.12), (0.2, 0.12), (0.2, -0.16), (0.08, -0.10)], 0.3, (7, 0, -7), r=0.0), 0.005)
    q.add(box((0.02, 0.02, 0.0), (0.33, 0.07, 0.17), 0.03, (0, 8, 0)), "#5a5464", "body")
    e = m.piece(0.014, 0.0, "glow", "ink", 700, param=0.4)
    for pts in ([(0.02, 0.62), (0.02, 0.30)], [(-0.10, 0.50), (0.14, 0.52)], [(0.02, 0.30), (0.06, 0.20), (0.02, 0.12)]):
        e.add(tube([(x + y * 0.12, y, -0.082 + y * 0.12) for x, y in pts], 0.014), "#a45cf0", "body")
    s = m.piece(0.016, 0.01, "matte", "ink", 600)
    s.add(ell((-0.26, 0.08, -0.20), (0.080, 0.078, 0.090)), BONE, "body")
    s.add(box((-0.26, 0.02, -0.265), (0.042, 0.028, 0.035), 0.012), BONE, "body")
    for k in (1, -1):
        s.cut(ell((-0.26 + 0.031 * k, 0.085, -0.285), (0.023, 0.025, 0.03)), 0.004)
    return m


def t_dark_b():
    m = terrain("t_dark_b", 0.9)
    slabs(m, 13, "#5f5868", 4, 0.30, (0.10, 0.26), 26)
    q = m.piece(0.016, 0.010, "matte", "ink", 1500)
    for s in (0.014, -0.014):
        q.add(tube([(s, -0.05, 0.02), (s * 1.2, 0.40, 0.0)], [0.022, 0.018]), BONE, "body")
    q.add(ell((0, 0.44, 0), (0.050, 0.035, 0.035)), BONE, "body")
    for i, (x, l) in enumerate(((-0.055, 0.30), (-0.018, 0.36), (0.020, 0.35), (0.056, 0.28))):
        q.add(tube([(x, 0.46, 0), (x * 1.5, 0.56, 0.01), (x * 2.0, 0.46 + l * 0.72, 0.03), (x * 1.8, 0.46 + l * 0.98, -0.05)], [0.018, 0.015, 0.015, 0.006], 3), BONE, "body", 0.004)
    q.add(tube([(0.04, 0.45, 0), (0.13, 0.52, -0.02), (0.15, 0.62, -0.06)], [0.017, 0.015, 0.006], 3), BONE, "body", 0.004)
    f = m.piece(0.022, 0.02, "matte", "mana_warlock", 700, soft=0.02)
    m.bone("tail1", "body", (0, 0.62, 0))
    f.add(tube([(0, 0.60, -0.04), (0.02, 0.70, -0.04), (-0.015, 0.80, -0.03), (0.01, 0.92, -0.03)], [0.040, 0.050, 0.030, 0.003], 5), HOT, "tail1")
    for a in (0.4, 2.4, 4.3):
        f.add(tube([(np.cos(a) * 0.08, 0.0, np.sin(a) * 0.08), (np.cos(a) * 0.25, 0.05, np.sin(a) * 0.25), (np.cos(a + 0.5) * 0.36, 0.18, np.sin(a + 0.5) * 0.36)], [0.06, 0.045, 0.004], 4), SMOKE, "body")
    return m


def t_arcane_a():
    """自己翻開、飄起來的課本"""
    m = terrain("t_arcane_a", 1.1)
    m.bone("orbit1", "body", (0, 0.55, 0))
    c = m.piece(0.018, 0.0, "matte", "ink", 500)
    p = m.piece(0.017, 0.0, "paper", "ink", 700)
    for s in (1, -1):
        c.add(box((0.150 * s, 0.545, 0), (0.150, 0.008, 0.19), 0.004, (0, 0, 16 * s)), "#22386b", "orbit1")
        x = np.linspace(0, 0.27, 9)
        prof = [(a * s, 0.525 + a * 0.287) for a in x] + [(a * s, 0.53 + a * 0.287 + 0.050 * np.sin(np.pi * min(a / 0.27, 1) ** 0.45)) for a in x[::-1]]
        p.add(_slab(prof, 0.175), "#efe2c2", "orbit1")
    g = m.piece(0.020, 0.0, "matte", "mana_arcane", 1000, soft=0.02)
    m.bone("spin", "body", (0, 0.8, 0))
    g.add(ell((0, 0.86, 0), 0.062), HOT, "spin")
    spiral(g, 0, 5.4, 0.16, 0.20, 0.82, 0.90, 0.018, "spin", 22, WARM)
    for i, (y, a) in enumerate(((0.12, 0.3), (0.05, 2.4), (0.09, 4.4))):
        g.add(tube([(np.cos(a) * 0.10, 0.0, np.sin(a) * 0.10), (np.cos(a) * 0.26, y, np.sin(a) * 0.26), (np.cos(a + 0.8) * 0.32, y + 0.20, np.sin(a + 0.8) * 0.32)], [0.045, 0.036, 0.003], 4), SMOKE, "body")
    return m


def t_arcane_b():
    m = terrain("t_arcane_b", 1.05)
    slabs(m, 17, "#b5a384", 4, 0.27, (0.08, 0.22), 22)
    m.bone("orbit1", "body", (0, 0.6, 0))
    m.bone("spin", "body", (0, 0.6, 0))
    g = m.piece(0.022, 0.0, "matte", "mana_arcane", 1200, soft=0.02)
    g.add(tube([(0, 0.24, 0), (0, 0.50, 0), (0, 0.98, 0)], [0.004, 0.125, 0.004]), (0.7, 0.0, 0.4), "orbit1")
    for i in range(3):
        a = TAU * i / 3
        c = np.array((np.cos(a) * 0.30, 0.52 + 0.08 * (i - 1), np.sin(a) * 0.30))
        g.add(tube([c - (0, 0.10, 0), c, c + (0, 0.15, 0)], [0.003, 0.046, 0.003]), (0.85, 0.0, 0.3), "spin")
    b = m.piece(0.014, 0.0, "metal", "ink", 600)
    b.add(torus((0, 0.56, 0), 0.215, 0.012, (18, 0, 10)), "#c79a3e", "orbit1")
    b.add(torus((0, 0.56, 0), 0.185, 0.009, (75, 0, 20)), "#c79a3e", "orbit1")
    return m


ALL = {f.__name__: f for f in (fx_comet, fx_dart, fx_crescent, fx_burst, fx_tornado, fx_wave, fx_pillar, fx_sword, fx_hand, fx_vine, fx_rock, fx_shard, fx_wings, fx_skull, fx_rune,
                               t_fire_a, t_fire_b, t_water_a, t_water_b, t_wood_a, t_wood_b, t_wind, t_earth_a, t_earth_b, t_plague_a, t_plague_b,
                               t_holy_a, t_holy_b, t_dark_a, t_dark_b, t_arcane_a, t_arcane_b)}
