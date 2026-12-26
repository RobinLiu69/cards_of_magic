"""隕落戰士：死在帝國邊境的那一整支軍團。盔甲是真的——生鏽、凹陷、缺了一塊；裡面撐著它的是魂火。"""
import numpy as np
from .sdf import *
from .beasts import quad, wisp, tail
from .spirits import base
from .devices import obj, stand
from .people import tatter, swept
from .figure import Figure, Head, cloth, folds, unit, xform, _euler, GOLD

IRON, IRON2, STEEL, RUST = "#747a80", "#4f545b", "#a7aeb4", "#7d4a2c"
BRASS, ASH, TEAL, LEATHER, BLOOD = "#a07c3c", "#b3a98f", "#2f6b66", "#4a3526", "#7c3a30"
INKY = "#191a20"
CORE, BODY, THIN, SMOKE = (0.95, 0.05, 0.1), (0.58, 0.14, 0.35), (0.72, 0.45, 0.25), (0.85, 0.85, 0.1)
TAU = np.pi * 2


# ---------------------------------------------------------------- 共用零件

def turn(d, hint=(0, 0, -1)):
    """讓局部 +Y 對準 d、-Z 大致朝 hint 的旋轉角"""
    y = unit(d)
    z = -np.array(hint, float)
    z = z - y * (z @ y)
    z = unit(z) if np.linalg.norm(z) > 1e-3 else unit(np.cross(y, (1, 0, 0)))
    return _euler(np.stack([np.cross(y, z), y, z], 1))


def ghost(c, legs=True, b=0.84, head=True, tris=4600, arms="rl", res=0.0185, smoke=1.0):
    """魂火的身體：盔甲底下撐著它的東西。legs=False 時腰以下散成煙"""
    m = c.m
    b *= c.bulk
    p = m.piece(res, 0.05, "matte", "mana_fallen", tris, soft=0.05)
    p.add(ell(c.hip, (0.140 * b, 0.125, 0.110 * b)), BODY, "hips")
    p.add(ell(c.wst, (0.120 * b, 0.170, 0.092 * b)), BODY, ("hips", "chest", c.wst[1] - 0.1, c.wst[1] + 0.08))
    p.add(ell(c.ch + (0, 0.02, 0), (0.170 * b, 0.205, 0.125 * b)), BODY, "chest", 0.08)
    if head:
        p.add(tube([c.ch + (0, 0.22, 0.02), c.hc + (0, -0.05, 0.02)], [0.060, 0.058]), BODY, "chest")
        p.add(ell(c.hc, (0.088, 0.112, 0.100)), CORE, "head", 0.04)
    for s in arms:
        sh, el, wr = c.arm[s]
        p.add(tube([sh, el], [0.062 * b, 0.050 * b]), BODY, "arm_" + s)
        p.add(tube([el, wr], [0.050 * b, 0.036 * b]), THIN, "fore_" + s, 0.03)
    if legs:
        for s in "rl":
            j, kn, an, fwd = c.leg[s]
            p.add(tube([j, kn], [0.094 * b, 0.060 * b]), BODY, "leg_up_" + s)
            p.add(tube([kn, an], [0.060 * b, 0.040 * b]), THIN, "leg_lo_" + s, 0.03)
    else:
        h = c.hip
        for i, (x, z, l, r) in enumerate(((0.0, 0.02, 0.96, 0.115), (0.085, -0.03, 0.70, 0.085), (-0.09, 0.0, 0.80, 0.085), (0.03, 0.09, 0.62, 0.075), (-0.05, 0.10, 0.50, 0.060))):
            q = h + (x * smoke, -0.04, z * smoke)
            r *= smoke
            sw = (0.05, -0.07, 0.03, -0.04, 0.06)[i]
            wisp(p, [q, q + (sw, -h[1] * l * 0.45, 0.06), q + (-sw * 0.6, -h[1] * l * 0.78, 0.16), q + (sw, -h[1] * l * 0.96, 0.30)], [r, r * 0.80, r * 0.46, 0.004], "skirt", 0.62, 0.05, 0.25)
    return p


def cuirass(c, col=IRON, trim=BRASS, breach=(0.07, 0.02, 0.055), tris=2300, wear=0.5, keel=True):
    """胸甲。breach=(x, y, 大小)：被打穿的地方，裡面的魂火露出來"""
    m, b, w = c.m, c.bulk, c.waist
    p = m.piece(0.0155 / c.lod ** 0.5, 0.030, "metal", "ink", int(tris * c.lod), soft=0.004)
    p.add(ell(c.ch + (0, 0.015, -0.002), (0.202 * b, 0.232, 0.152 * b)), col, "chest")
    p.add(ell(c.wst + (0, 0.01, 0), (0.156 * b * w, 0.150, 0.120 * b * w)), col, ("hips", "chest", c.wst[1] - 0.1, c.wst[1] + 0.06), 0.06)
    if keel:
        p.add(tube([c.ch + (0.004, 0.10, -0.140 * b), c.ch + (0, -0.08, -0.158 * b), c.wst + (0, -0.02, -0.118 * b * w)], [0.012, 0.022, 0.010], 4), col, "chest", 0.03)
    p.cut(ell(c.ch + (0, 0.275, -0.01), (0.105, 0.085, 0.105)), 0.010)
    for s in "rl":
        sx = 1 if s == "r" else -1
        p.cut(ell(c.sh[s] + (0.045 * sx, -0.055, 0), (0.072, 0.115, 0.082)), 0.010)
    y0 = c.wst[1] - 0.045
    p.cut(box((c.wst[0], y0 - 0.14, c.wst[2]), (0.4, 0.14, 0.4), 0.0), 0.006)
    if breach:
        x, y, r = breach
        o = c.ch + (x, y, -0.15 * b)
        p.cut(poly(o, [(-r * 1.0, r * 0.2), (-r * 0.35, r * 0.5), (-r * 0.2, r * 1.5), (r * 0.25, r * 0.55), (r * 1.2, r * 0.75), (r * 0.5, -r * 0.1), (r * 0.8, -r * 1.2), (0, -r * 0.55), (-r * 0.8, -r * 1.3)], 0.13, None, 0.002), 0.003)
    p.paint(lambda P: np.abs(np.hypot((P[:, 0] - c.ch[0]) / 1.05, P[:, 1] - c.ch[1] - 0.285) - 0.118) - 0.009, trim)
    p.paint(lambda P: P[:, 1] - y0 - 0.016, trim)
    rust(p, c.ch, wear, len(m.name))
    return p


def rust(p, o, k=0.5, seed=1, col=RUST, n=9, r=0.26):
    """不規則的鏽斑與刮痕"""
    g = np.random.default_rng(seed)
    for _ in range(int(n * k * 2)):
        d = unit(g.normal(0, 1, 3) * (1, 0.8, 1.2))
        q = np.array(o, float) + d * r * g.uniform(0.5, 1.0)
        p.paint(ell(q, g.uniform(0.012, 0.045, 3), tuple(g.uniform(-60, 60, 3))), mix(col, "#4a3a30", g.uniform(0, 0.6)), 0.018)


def gorget(c, col=IRON, h=0.060):
    p = c.m.piece(0.0125, 0.008, "metal", "ink", 520)
    p.add(lathe(c.ch + (0, 0.215, 0.008), [(0.150, -0.012), (0.132, 0.022), (0.098, 0.040), (0.092, 0.040 + h), (0.102, 0.046 + h)], 1.0, 0.92, r=0.006), col, "chest")
    p.cut(lathe(c.ch + (0, 0.215, 0.008), [(0.080, -0.10), (0.080, 0.2)], 1.0, 0.92), 0.003)
    return p


def pauldron(c, s, r=0.105, col=IRON, trim=BRASS, lames=2, tilt=24, tris=900):
    """肩甲：一片主甲，下面疊幾片甲葉"""
    sx = 1 if s == "r" else -1
    sh, el, _ = c.arm[s]
    d = unit(el - sh)
    p = c.m.piece(0.0125, 0.004, "metal", "ink", tris, soft=0.004)
    for i in range(lames, -1, -1):
        k = 1.0 - 0.10 * i
        o = sh + (0.028 * sx, 0.028, 0) + d * (0.052 * i + (0.02 if i else 0))
        R = (0, 0, -tilt * sx * (1 - 0.18 * i))
        p.add(ell(o, (r * k * 1.02, r * k * 0.86, r * k * 1.10), R), shade(col, 1.0 - 0.10 * i), "arm_" + s)
    p.cut(ell(sh + d * 0.10 + (-0.055 * sx, -0.10, 0), (r * 0.86, r * 1.18, r * 0.90)), 0.006)
    q = sh + (0.028 * sx, 0.028, 0)
    M = rot((0, 0, -tilt * sx))
    p.paint(lambda P: np.maximum(np.abs(((P - q) @ M)[:, 1] + 0.004) - 0.009, 0.92 - np.linalg.norm((P - q) @ M / (r * 1.02, r * 0.86, r * 1.1), axis=1)), trim)
    return p


def bracer(c, s, col=IRON, trim=BRASS, r=0.050):
    sh, el, wr = c.arm[s]
    d = unit(wr - el)
    p = c.m.piece(0.0115, 0.006, "metal", "ink", 420)
    p.add(tube([el + d * 0.07, wr - d * 0.03], [r * 1.12, r * 0.92]), col, "fore_" + s)
    for t in (0.075, np.linalg.norm(wr - el) - 0.04):
        p.add(torus(el + d * t, r * (1.14 if t < 0.1 else 0.95), 0.008, turn(d)), trim, "fore_" + s, 0.004)
    return p


def greaves(c, s, col=IRON, trim=BRASS, boot=True, tris=900):
    j, kn, an, fwd = c.leg[s]
    d = unit(an - kn)
    p = c.m.piece(0.0135, 0.010, "metal", "ink", tris, soft=0.004)
    p.add(tube([kn + d * 0.05, kn + (an - kn) * 0.45 - fwd * 0.012, an], [0.074, 0.076, 0.056], 3), col, "leg_lo_" + s)
    p.add(ell(kn + fwd * 0.030, (0.066, 0.070, 0.058)), shade(col, 1.08), "leg_lo_" + s, 0.012)
    if boot:
        g = np.array((an[0], 0, an[2]))
        p.add(tube([an + (0, -0.01, 0), g + (0, 0.055, 0) - fwd * 0.040], [0.056, 0.048]), shade(col, 0.9), "foot_" + s)
        p.add(tube([g + (0, 0.070, 0), g + (0, 0.050, 0) + fwd * 0.11, g + (0, 0.034, 0) + fwd * 0.20], [0.056, 0.050, 0.026], 3), shade(col, 0.9), "foot_" + s, 0.02)
        p.cut(box(g + (0, -0.05, 0), (0.4, 0.05, 0.4), 0), 0.002)
    p.paint(lambda P: np.abs((P - kn) @ d - 0.062) - 0.007, trim)
    return p


def tabard(c, col=TEAL, y1=0.72, w=(-34, 34), seed=1, sway=(0.0, 0.0), back=True, amp=0.10, trim=None, lining=None):
    """破爛的罩袍下襬"""
    kw = dict(r=(0.150, 0.215), n=4, amp=0.022, hem=tatter(5, amp, seed), nu=80, nv=14, trim=trim, lining=lining)
    c.coat_tail(col, y1=y1, a=w, seed=seed, sway=sway, **kw)
    if back:
        c.coat_tail(col, y1=y1 - 0.06, a=(150 - w[1] * 0.2, 216), seed=seed + 3, sway=(sway[0], sway[1] + 0.10), **kw)


def eyes(c, y=-0.004, x=0.036, z=-0.112, r=0.0135, tilt=(8, -14), col="#f4fff2", size=(1.0, 0.86)):
    """頭盔裡的兩點魂火，一大一小"""
    q = Head(c, 0.0050, 0.002, "glow", "star", 220, param=0.5)
    for i, s in enumerate((1, -1)):
        q.add(ell((x * s, y + 0.002 * s, z), (r * size[i] * 1.2, r * size[i], r * 0.6), (0, 0, tilt[i])), col)
    return q


def blade(m, bone, o, d, L=0.8, w=0.045, hint=(1, 0, 0), col=STEEL, broken=None, tris=420, mat="metal", surf="ink", nick=True, res=0.0085):
    """劍身：o 為根部、d 為方向。broken=(斜口高低差) 斷劍"""
    r3 = turn(d, hint)
    p = m.piece(res, 0.0, mat, surf, tris, soft=0.003)
    if broken is None:
        pts = [(-w, 0), (w, 0), (w * 0.86, L * 0.86), (0, L), (-w * 0.86, L * 0.86)]
    else:
        pts = [(-w, 0), (w, 0), (w * 0.92, L + broken), (w * 0.35, L - broken * 0.3), (-w * 0.1, L + broken * 0.5), (-w * 0.92, L - broken)]
    p.add(poly(o, pts, max(0.010, res * 1.1), r3, 0.002), col, bone, 0.0)
    R = rot(r3)
    if surf == "ink":
        p.paint(lambda P: np.abs(((P - o) @ R)[:, 0]) - w * 0.22, shade(col, 0.72))
        if nick:
            for t, s in ((0.34, 1), (0.58, -1), (0.71, 1)):
                p.cut(ell(np.array(o) + R @ np.array((w * 1.05 * s, L * t, 0)), (w * 0.34, w * 0.26, 0.05), r3), 0.002)
    return p, R


def hilt(m, bone, G, d, hint=(1, 0, 0), grip=0.16, guard=0.12, col=BRASS, wrap=LEATHER, droop=0.02, r=0.017):
    """劍柄：G 是握點。回傳劍身根部"""
    d = unit(d)
    r3 = turn(d, hint)
    R = rot(r3)
    p = m.piece(0.0095, 0.004, "metal", "ink", 460)
    top = G + d * grip * 0.5
    p.add(cap(G - d * grip * 0.5, top, r), wrap, bone)
    p.add(tube([top + R @ np.array((-guard, -droop, 0)), top + (0, 0, 0), top + R @ np.array((guard, -droop * 0.4, 0))], [0.012, 0.019, 0.012], 4), col, bone, 0.004)
    p.add(ell(G - d * (grip * 0.5 + 0.018), 0.026), col, bone, 0.004)
    return top + d * 0.012


def helm(c, col=IRON, tris=1700, jaw=-0.115, wide=1.0, res=0.0102):
    """頭盔的底：盔殼、裡面是一片黑"""
    k = Head(c, 0.013, 0.02, "matte", "ink", 420)
    k.add(ell((0, 0.0, 0.004), (0.100 * wide, 0.128, 0.106)), INKY)
    h = Head(c, res, 0.012, "metal", "ink", tris, soft=0.004)
    h.add(ell((0, 0.050, 0.018), (0.127 * wide, 0.130, 0.146)), col)
    h.add(lathe((0, 0, 0.014), [(0.112 * wide, jaw), (0.124 * wide, -0.03), (0.127 * wide, 0.05)], 1.0, 1.12, r=0.004), col, 0.01)
    h.cut(lathe((0, 0, 0.014), [(0.096 * wide, jaw - 0.05), (0.108 * wide, 0.02), (0.060, 0.12)], 1.0, 1.12), 0.004)
    return h


def shrink(m, k):
    m.scale = k
    return m


# ---------------------------------------------------------------- 一般亡魂

def soul_shard():
    """亡魂碎片：半頂被劈開的頭盔、一小團不肯熄的魂火，還惦記著自己的名牌"""
    m = base("soul_shard", 1.08, "spirit", True, 0.42, 0.60, 0.76)
    p = m.piece(0.0165, 0.045, "matte", "mana_fallen", 3600, soft=0.05)
    p.add(ell((0.01, 0.64, 0.0), (0.135, 0.150, 0.130)), CORE, "head")
    wisp(p, [(0, 0.56, 0.01), (0.05, 0.36, 0.05), (-0.04, 0.19, 0.12), (0.03, 0.05, 0.22)], [0.125, 0.092, 0.050, 0.004], "hips", 0.62, 0.06, 0.2)
    wisp(p, [(-0.06, 0.52, 0.02), (-0.15, 0.36, 0.05), (-0.12, 0.22, 0.12)], [0.060, 0.042, 0.004], "hips", 0.6, 0.05, 0.4)
    wisp(p, [(-0.04, 0.72, 0.03), (-0.12, 0.88, 0.05), (-0.09, 1.04, 0.10)], [0.080, 0.048, 0.004], "head", 0.75, 0.05, 0.2)         # 從裂口冒出去
    wisp(p, [(0.00, 0.74, 0.05), (-0.01, 0.90, 0.10), (0.05, 0.99, 0.16)], [0.070, 0.040, 0.004], "head", 0.72, 0.05, 0.3)
    h = m.piece(0.0115, 0.010, "metal", "ink", 1700, soft=0.004)
    T = (-6, 0, -14)
    o = np.array((0.02, 0.69, 0.01))
    h.add(lathe(o, [(0.150, -0.11), (0.162, 0.0), (0.150, 0.085), (0.090, 0.150), (0.0, 0.170)], 1.0, 1.08, T, r=0.004), IRON, "head")
    h.cut(lathe(o, [(0.134, -0.2), (0.146, 0.0), (0.134, 0.075), (0.070, 0.135)], 1.0, 1.08, T), 0.004)
    h.cut(poly(o + (-0.115, 0.06, 0.0), [(-0.12, -0.25), (0.035, -0.25), (0.005, -0.12), (0.055, -0.04), (0.018, 0.03), (0.075, 0.09), (0.06, 0.22), (-0.12, 0.22)], 0.4, (0, 0, -8), 0.0), 0.003)
    h.cut(box(o + (0.055, -0.018, -0.17), (0.058, 0.015, 0.06), 0.006, (0, 0, -20)), 0.004)
    h.cut(box(o + (0.028, -0.080, -0.17), (0.010, 0.050, 0.06), 0.004, (0, 0, -14)), 0.004)
    h.add(tube([o + (0.03, 0.166, -0.01), o + (0.045, 0.090, -0.150), o + (0.030, 0.010, -0.176)], [0.010, 0.014, 0.012], 4), BRASS, "head", 0.006)
    rust(h, o, 0.8, 4, r=0.15)
    e = m.piece(0.0055, 0.002, "glow", "star", 200, param=0.5)
    e.add(ell((0.078, 0.668, -0.142), (0.020, 0.017, 0.010), (0, 0, -20)), "#f4fff2", "head")
    e.add(ell((-0.035, 0.700, -0.136), (0.014, 0.018, 0.010)), "#f4fff2", "head")
    k = m.piece(0.0095, 0.002, "metal", "ink", 700)
    m.bone("orbit1", "chest", (0, 0.55, 0))                                                 # 跟著牠轉的碎片
    for a, y, r, s in ((0.6, 0.50, 0.25, 0.052), (2.5, 0.78, 0.26, 0.040), (4.4, 0.40, 0.23, 0.045)):
        q = (np.cos(a) * r, y, np.sin(a) * r)
        k.add(poly(q, [(-s, -s * 0.6), (s * 0.4, -s), (s, s * 0.2), (-s * 0.2, s * 1.1)], 0.007, (20, -np.degrees(a), 30 * a), 0.002, 1.2), IRON2 if y < 0.5 else IRON, "orbit1", 0.0)
    m.bone("tail1", "chest", (0.05, 0.52, -0.12))
    t = m.piece(0.0062, 0.0, "metal", "ink", 520)
    t.add(tube([(0.10, 0.60, -0.140), (0.080, 0.48, -0.172), (0.050, 0.43, -0.170)], 0.0068, 4), BRASS, "tail1")
    t.add(box((0.044, 0.378, -0.172), (0.034, 0.046, 0.0060), 0.012, (0, 0, 12)), BRASS, "tail1", 0.0)
    for y in (0.392, 0.374):
        t.paint(box((0.044 + (y - 0.378) * -0.2, y, -0.180), (0.020, 0.0035, 0.01), 0.0, (0, 0, 12)), "#4a3820")
    return m


def soul_footman():
    """步兵亡魂：鐵盔壓得很低，長戟的旗還沒換過。走在最前面，也最先倒下"""
    c = Figure("soul_footman", 2.30, hips=(0.0, 1.10, 0.02), chest=(0.02, 1.55, -0.03), head=(0.03, 2.02, -0.08), look=(6, -10, 4),
               foot_r=(0.15, 0.20, 24), foot_l=(-0.13, -0.24, -6), shoulder=0.215, bulk=0.96)
    m = c.m
    c.arm_to("r", (0.44, 1.34, -0.24), (0.7, -0.9, 0.4))
    c.arm_to("l", (-0.24, 1.22, -0.30), (0.9, -0.6, 0.4))
    ghost(c)
    q = m.piece(0.017, 0.03, "cloth", "ink", 1700, soft=0.004)                                 # 棉甲
    q.add(ell(c.hip + (0, 0.02, 0), (0.168, 0.110, 0.132)), ASH, "hips")
    for s in "rl":
        sh, el, wr = c.arm[s]
        q.add(tube([sh, sh + (el - sh) * 0.72], [0.080, 0.068]), ASH, "arm_" + s, 0.02)
        d = unit(el - sh)
        for t in (0.045, 0.100, 0.155, 0.205):                                                   # 絎縫
            q.cut(torus(sh + d * t, 0.082 - t * 0.05, 0.006, turn(d)), 0.010)
            q.paint(lambda P, sh=sh, d=d, t=t: np.maximum(np.abs((P - sh) @ d - t) - 0.005, np.linalg.norm(P - sh, axis=1) - 0.30), shade(ASH, 0.62))
    cuirass(c, IRON, BRASS, (-0.075, 0.03, 0.050), wear=0.8)
    tabard(c, TEAL, 0.62, (-36, 30), 4)
    c.belt(LEATHER, buckle=BRASS, grow=1.16)
    pauldron(c, "r", 0.100, IRON, BRASS, 1)
    for s in "rl":
        bracer(c, s, IRON2, BRASS)
        greaves(c, s, IRON2, BRASS)
        c.hand(s, "grip", axis=(0.10, 1, -0.05) if s == "r" else (0.8, 0.5, 0.2), palm=((-1 if s == "r" else 1), 0, 0), col=LEATHER)
    b = m.piece(0.0125, 0.010, "matte", "ink", 700)                                             # 行軍袋
    b.add(tube([c.ch + (0.17, 0.20, -0.09), c.ch + (0.0, -0.05, -0.165), c.wst + (-0.17, -0.08, -0.05)], [0.018, 0.020, 0.018], 5), LEATHER, "chest")
    b.add(box(c.hip + (-0.215, -0.02, 0.02), (0.045, 0.078, 0.085), 0.024), "#6a4e34", "hips")
    b.add(box(c.hip + (-0.228, 0.030, 0.02), (0.040, 0.034, 0.090), 0.016), LEATHER, "hips")
    # 寬簷鐵盔
    c.neck(ASH)
    h = helm(c, IRON, 1900, 0.030)
    h.add(lathe((0, 0.062, 0.020), [(0.200, -0.026), (0.203, -0.018), (0.135, 0.016), (0.120, 0.010)], 1.0, 1.06, (10, 0, -4), r=0.003), shade(IRON, 0.92), 0.006)
    h.add(tube([(0, 0.180, 0.02), (0.002, 0.140, -0.095), (0, 0.055, -0.140)], [0.008, 0.013, 0.010], 4), shade(IRON, 1.1), 0.008)
    h.cut(box((0, -0.075, -0.13), (0.2, 0.112, 0.15), 0.01), 0.004)
    h.cut(ell((-0.085, 0.150, -0.06), (0.050, 0.034, 0.050)), 0.02)                              # 凹了一塊
    rust(h, (0, 0, 0), 0.0, 1)
    sc = Head(c, 0.0115, 0.010, "cloth", "ink", 700, soft=0.004)                                 # 蒙著下半臉的布
    sc.add(tube([(0.088, -0.092, 0.03), (0.055, -0.100, -0.078), (-0.01, -0.104, -0.098), (-0.065, -0.094, -0.072), (-0.092, -0.086, 0.03)], [0.042, 0.048, 0.050, 0.048, 0.042], 4), TEAL)
    sc.add(tube([(-0.02, -0.13, -0.10), (-0.03, -0.215, -0.115)], [0.046, 0.016]), TEAL, 0.02)
    eyes(c, 0.000, 0.036, -0.104, 0.0155)
    # 長戟
    G = c.grip["r"]
    d = unit((0.10, 1.0, -0.06))
    a, t = G - d * (G[1] / d[1] - 0.02), G + d * 1.05
    w = m.piece(0.0125, 0.0, "wood", "ink", 700)
    w.add(tube([a, G + (0.008, 0, 0.006), t], [0.017, 0.019, 0.017], 6), "#5b3f28", "hand_r")
    s = m.piece(0.0090, 0.004, "metal", "ink", 1300, soft=0.003)
    R = turn(d, (1, 0, 0))
    M = rot(R)
    s.add(poly(t, [(-0.020, -0.12), (0.020, -0.12), (0.026, 0.06), (0.0, 0.33), (-0.026, 0.06)], 0.008, R, 0.002), STEEL, "hand_r")
    s.add(poly(t, [(0.018, -0.06), (0.10, -0.12), (0.185, -0.105), (0.205, 0.00), (0.165, 0.105), (0.08, 0.055), (0.018, 0.035)], 0.007, R, 0.002), STEEL, "hand_r")
    s.add(poly(t, [(-0.018, 0.03), (-0.15, -0.035), (-0.018, -0.05)], 0.007, R, 0.002), STEEL, "hand_r")
    s.cut(ell(t + M @ np.array((0.215, 0.035, 0)), (0.030, 0.024, 0.05)), 0.003)
    s.paint(ell(t + M @ np.array((0.17, -0.06, 0)), (0.05, 0.05, 0.05)), RUST, 0.04)
    s.add(tube([t - d * 0.17, t - d * 0.05], [0.024, 0.026]), BRASS, "hand_r")
    c.ribbon([t - d * 0.17, t - d * 0.20 + (0.10, 0, 0.10), t - d * 0.30 + (0.20, 0, 0.17), t - d * 0.34 + (0.33, 0, 0.27)], 0.15, TEAL, "hand_r", up=(0, 1, 0), n=5, amp=0.03, taper=0.75)
    return shrink(m, 0.80)


def soul_archer():
    """弓兵亡魂：兜帽、長弓，腿早就沒有了。箭在離弦之前就已經燒起來"""
    c = Figure("soul_archer", 2.32, hips=(0.03, 1.14, 0.06), chest=(0.02, 1.58, 0.0), head=(-0.02, 2.04, -0.05), look=(2, 24, 6),
               foot_r=(0.13, 0.10, 20), foot_l=(-0.12, -0.12, -6), shoulder=0.200, bulk=0.84, waist=0.92, floating=True)
    m = c.m
    c.arm_to("l", (-0.30, 1.86, -0.56), (0.7, -1, 0.3))
    c.arm_to("r", (0.17, 1.92, -0.10), (1, 0.15, 0.5))
    ghost(c, legs=False)
    c.torso("#54614f", tris=2000)
    for s in "rl":
        c.sleeve(s, ASH, r=(0.066, 0.052, 0.042), tris=700)
        c.hand(s, "grip", axis=(0, 1, 0.1) if s == "l" else (0, 1, 0), palm=((-1 if s == "r" else 1), 0, 0), col=LEATHER)
    bracer(c, "l", LEATHER, BRASS, 0.052)
    c.coat_tail("#54614f", y1=0.58, a=(24, 336), r=(0.135, 0.29), n=6, amp=0.035, sway=(0.02, 0.16), hem=tatter(9, 0.24, 6), nu=110, nv=18, lining="#3a4438")
    c.belt(LEATHER, buckle=BRASS, grow=1.12)
    p = pauldron(c, "l", 0.082, IRON2, BRASS, 1, tris=600)
    # 兜帽與披肩
    c.cape("#46524a", y1=1.30, a=(20, 340), top=0.090, over=(0.245, 0.160), r1=0.285, n=6, amp=0.030, wind=(0.02, 0.05), hem=tatter(8, 0.09, 2), nu=90, nv=10, bones=("chest", "chest", "chest"))
    k = Head(c, 0.013, 0.02, "matte", "ink", 420)
    k.add(ell((0, -0.01, 0.0), (0.098, 0.125, 0.100)), INKY)
    h = Head(c, 0.0125, 0.022, "cloth", "ink", 1900, soft=0.004)
    h.add(ell((0, 0.036, 0.034), (0.134, 0.150, 0.160)), "#46524a")
    h.add(tube([(0.0, 0.15, 0.09), (0.02, 0.165, 0.21), (0.05, 0.10, 0.30)], [0.095, 0.055, 0.012], 4), "#46524a", 0.05)
    h.add(tube([(0, -0.09, 0.05), (0, -0.20, 0.05)], [0.105, 0.130]), "#46524a", 0.04)
    h.add(tube([(0.0, 0.140, -0.120), (0.0, 0.110, -0.165)], [0.050, 0.020]), "#46524a", 0.05)                 # 帽簷的尖
    h.cut(ell((0, -0.028, -0.115), (0.096, 0.122, 0.165)), 0.012)
    v = Head(c, 0.0090, 0.008, "metal", "ink", 620, soft=0.003)                                  # 只剩一半的面甲
    v.add(ell((0.0, -0.045, -0.022), (0.092, 0.100, 0.094)), IRON)
    v.cut(box((0, 0.080, 0), (0.3, 0.085, 0.3), 0), 0.003)
    v.cut(box((0, -0.05, 0.10), (0.3, 0.3, 0.11), 0), 0.003)
    v.cut(poly((-0.075, -0.05, -0.1), [(-0.08, -0.12), (0.035, -0.12), (0.012, -0.05), (0.040, -0.015), (0.02, 0.07), (-0.08, 0.07)], 0.2, None, 0.0), 0.002)
    eyes(c, 0.012, 0.034, -0.090, 0.0135, (10, -12))
    # 長弓：弦與箭都是魂火
    G = c.grip["l"]
    S = c.grip["r"] + (-0.012, 0.0, -0.035)
    f = unit(G - S)
    u = unit(np.array((0.06, 1, 0.0)) - f * (f @ np.array((0.06, 1, 0.0))))
    w = m.piece(0.0110, 0.004, "wood", "ink", 900)
    tip = [G + u * 0.74 - f * 0.22, G - u * 0.70 - f * 0.22]
    w.add(tube([tip[0], G + u * 0.50 - f * 0.035, G + u * 0.20 + f * 0.015, G, G - u * 0.20 + f * 0.015, G - u * 0.48 - f * 0.035, tip[1]], [0.009, 0.017, 0.022, 0.020, 0.022, 0.017, 0.009], 5), "#6b4a30", "hand_l")
    w.add(tube([G + u * 0.07, G - u * 0.07], [0.026, 0.026]), LEATHER, "hand_l")
    g = m.piece(0.0068, 0.0, "matte", "mana_fallen", 1300, soft=0.02)
    for q in tip:
        g.add(cap(q, S, 0.0072), CORE, "chest")
    g.add(cap(S, G + f * 0.12, 0.0085), CORE, "chest")
    g.add(tube([G + f * 0.12, G + f * 0.17, G + f * 0.29], [0.010, 0.034, 0.003], 4), CORE, "chest", 0.01)
    for i in range(3):
        a = TAU * i / 3
        e = unit(np.cross(f, u)) * np.cos(a) + u * np.sin(a)
        g.add(tube([S + f * 0.02, S + f * 0.10 + e * 0.034, S + f * 0.13], [0.004, 0.009, 0.004], 3), CORE, "chest")
    # 箭袋
    b = m.piece(0.0120, 0.006, "matte", "ink", 520)
    b0, b1 = c.hip + (0.20, -0.16, 0.10), c.hip + (0.17, 0.24, 0.19)
    b.add(tube([b0, b1], [0.050, 0.064]), "#5a4430", "hips")
    b.add(torus(b1, 0.064, 0.010, turn(b1 - b0)), BRASS, "hips")
    a = m.piece(0.0085, 0.002, "wood", "ink", 620)
    dq = unit(b1 - b0)
    for i, (x, z) in enumerate(((0.02, 0.0), (-0.025, 0.02), (0.0, -0.03), (0.03, 0.03))):
        e = b1 + (x, 0, z)
        t = e + dq * (0.16 + 0.03 * (i % 3)) + (x * 0.6, 0, z * 0.6)
        a.add(cap(e - dq * 0.05, t, 0.006), "#8a6a42", "hips")
        for r3 in (0, 90):
            a.add(box(t - dq * 0.035, (0.020, 0.035, 0.003), 0.002, tuple(np.array(turn(dq)) + (0, r3, 0))), "#d8d2be", "hips", 0.0)
    return shrink(m, 0.80)


def soul_shieldman():
    """盾兵亡魂：人躲在門板一樣的大盾後面。盾上插著的箭，一支都沒拔下來"""
    c = Figure("soul_shieldman", 2.10, hips=(0.08, 0.92, 0.10), chest=(0.06, 1.34, -0.02), head=(0.02, 1.76, -0.13), look=(8, 12, 3),
               foot_r=(0.28, 0.30, 34), foot_l=(-0.10, -0.12, 4), shoulder=0.240, bulk=1.12, waist=1.06)
    m = c.m
    c.arm_to("l", (-0.17, 1.12, -0.36), (0.9, -0.7, 0.3))
    c.arm_to("r", (0.47, 1.12, -0.12), (0.9, -0.5, 0.6))
    ghost(c)
    cuirass(c, IRON2, BRASS, None, wear=0.9)
    q = m.piece(0.0165, 0.02, "metal", "ink", 1300, soft=0.004)                                # 鎖子甲裙
    q.add(lathe(c.hip + (0, 0, 0), [(0.200, 0.10), (0.212, 0.0), (0.262, -0.22), (0.250, -0.23), (0.17, 0.0)], 1.0, 0.92, folds=(8, 0.05, 0.6, 0.0, 0.9), r=0.004), "#5d6268", "hips")
    c.belt(LEATHER, buckle=BRASS, grow=1.18)
    gorget(c, IRON2)
    for s in "rl":
        pauldron(c, s, 0.128 if s == "r" else 0.112, IRON2, BRASS, 2)
        bracer(c, s, IRON2, BRASS, 0.058)
        greaves(c, s, IRON2, BRASS, tris=1100)
    c.hand("r", "grip", axis=(0.35, 1, -0.5), palm=(-1, 0, 0), col="#3a3d44")
    c.hand("l", "grip", axis=(1, 0.1, 0), palm=(0, 0, -1), col="#3a3d44")
    # 桶盔
    k = Head(c, 0.013, 0.02, "matte", "ink", 300)
    k.add(ell((0, 0.0, 0.004), (0.104, 0.120, 0.108)), INKY)
    h = Head(c, 0.0100, 0.006, "metal", "ink", 1900, soft=0.004)
    h.add(lathe((0, 0, 0.004), [(0.112, -0.165), (0.134, -0.10), (0.138, 0.06), (0.120, 0.150), (0.0, 0.165)], 1.0, 1.10, r=0.004), IRON)
    h.cut(lathe((0, 0, 0.004), [(0.098, -0.25), (0.120, -0.10), (0.124, 0.05), (0.104, 0.135)], 1.0, 1.10), 0.003)
    h.cut(box((0.052, 0.014, -0.13), (0.036, 0.0085, 0.06), 0.003), 0.003)
    h.cut(box((-0.052, 0.012, -0.13), (0.036, 0.0100, 0.06), 0.003, (0, 0, 5)), 0.003)
    for x, y in ((0.035, -0.055), (0.060, -0.062), (0.046, -0.085), (-0.040, -0.060)):
        h.cut(ell((x, y, -0.14), (0.0065, 0.0065, 0.04)), 0.002)
    h.paint(lambda P: np.maximum(np.abs(P[:, 0]) - 0.013, P[:, 2]), BRASS)
    h.paint(lambda P: np.maximum(np.abs(P[:, 1] - 0.013) - 0.027, P[:, 2] + 0.02), BRASS)
    h.add(tube([(0.118, 0.085, 0.01), (0.205, 0.125, 0.0), (0.245, 0.225, -0.02), (0.215, 0.300, -0.04)], [0.032, 0.027, 0.019, 0.004], 5), "#c8bc9c", 0.006)       # 只剩一支的角
    h.add(tube([(-0.118, 0.085, 0.01), (-0.172, 0.108, 0.005)], [0.032, 0.028]), "#c8bc9c", 0.006)
    eyes(c, 0.013, 0.050, -0.112, 0.0120, (0, 4))
    # 大盾
    O = c.arm["l"][2] + (-0.02, -0.18, -0.075)
    T = (-7, 8, 2)
    s = m.piece(0.0165, 0.006, "wood", "ink", 3000, soft=0.004)
    pts = [(-0.34, 0.60), (-0.20, 0.68), (0.0, 0.70), (0.20, 0.68), (0.34, 0.60), (0.345, 0.30), (0.33, -0.40), (0.20, -0.62), (0.0, -0.70), (-0.20, -0.62), (-0.33, -0.40), (-0.345, 0.30)]
    s.add(poly(O, pts, 0.022, T, 0.006, 1.1), "#5a4a3a", "fore_l")
    M = rot(T)
    loc = lambda P: (P - O) @ M
    s.paint(lambda P: np.maximum(np.abs(np.abs(loc(P)[:, 0]) - 0.165) - 0.110, 0.0 * P[:, 0] - 0.01) if False else np.abs(loc(P)[:, 0]) - 0.36, TEAL)
    for x in (-0.23, -0.115, 0.0, 0.115, 0.23):                                                  # 木板的接縫
        s.paint(lambda P, x=x: np.abs(loc(P)[:, 0] - x) - 0.004, shade(TEAL, 0.45))
    g = np.random.default_rng(8)
    for _ in range(16):                                                                          # 剝落的漆
        s.paint(ell(O + M @ np.array((g.uniform(-0.32, 0.32), g.uniform(-0.6, 0.6), -0.03)), (g.uniform(0.015, 0.05), g.uniform(0.03, 0.10), 0.08), (0, 0, g.uniform(-20, 20))), "#6a5644", 0.004)
    s.cut(poly(O + M @ np.array((0.33, 0.52, 0)), [(-0.10, 0.03), (-0.045, 0.0), (-0.06, -0.09), (0.0, -0.075), (0.03, -0.20), (0.12, -0.2), (0.12, 0.25), (-0.12, 0.25)], 0.2, T, 0.0), 0.003)      # 缺一角
    e = m.piece(0.0130, 0.004, "metal", "ink", 2000, soft=0.004)
    e.add(poly(O, pts, 0.030, T, 0.006, 1.1), IRON, "fore_l")
    e.cut(poly(O, [(x * 0.90, y * 0.945) for x, y in pts], 0.2, T, 0.0, 0.0), 0.003)
    e.cut(poly(O + M @ np.array((0.33, 0.52, 0)), [(-0.10, 0.03), (-0.045, 0.0), (-0.06, -0.09), (0.0, -0.075), (0.03, -0.20), (0.12, -0.2), (0.12, 0.25), (-0.12, 0.25)], 0.3, T, 0.0), 0.003)
    F = O + M @ np.array((0, 0.02, -0.055))
    e.add(ell(F, (0.115, 0.115, 0.060), T), IRON, "fore_l", 0.004)
    e.add(torus(F + M @ np.array((0, 0, 0.012)), 0.118, 0.014, (90 + T[0], 0, 0)), BRASS, "fore_l", 0.004)
    for a in (0, 90, 180, 270):
        r = np.radians(a)
        q = M @ np.array((np.cos(r), np.sin(r), 0))
        e.add(box(F + q * (0.22 if a % 180 else 0.31) + M @ np.array((0, 0, 0.018)), (0.024, 0.12 if a % 180 == 0 else 0.20, 0.012), 0.004, (T[0], T[1], T[2] + a - 90)), IRON, "fore_l", 0.0)
    rust(e, F, 0.9, 5, r=0.45)
    k = m.piece(0.0085, 0.0, "matte", "mana_fallen", 420, soft=0.01)                             # 盾上的裂縫透著光
    zz = lambda pts: [O + M @ np.array((x, y, -0.032)) for x, y in pts]
    k.add(tube(zz([(0.27, 0.40), (0.20, 0.30), (0.215, 0.20), (0.13, 0.11)]), [0.012, 0.010, 0.008, 0.002]), CORE, "fore_l")
    k.add(tube(zz([(0.20, 0.30), (0.12, 0.31), (0.09, 0.38)]), [0.008, 0.006, 0.002]), CORE, "fore_l")
    a = m.piece(0.0080, 0.002, "wood", "ink", 700)
    for x, y, r3 in ((-0.20, 0.42, (18, -14)), (-0.10, -0.20, (-10, 20)), (0.12, -0.36, (6, -22)), (-0.24, -0.02, (24, 10))):
        o = O + M @ np.array((x, y, -0.02))
        d = rot((r3[0], r3[1], 0)) @ np.array((0, 0, -1.0))
        a.add(cap(o, o + d * 0.24, 0.0065), "#8a6a42", "fore_l")
        for z in (0, 90):
            a.add(box(o + d * 0.21, (0.022, 0.038, 0.003), 0.002, tuple(np.array(turn(d)) + (0, z, 0))), "#d8d2be", "fore_l", 0.0)
    # 右手的釘頭錘
    G = c.grip["r"]
    d = unit((0.35, 1, -0.5))
    w = m.piece(0.0110, 0.004, "wood", "ink", 420)
    w.add(cap(G - d * 0.14, G + d * 0.34, 0.019), "#5b3f28", "hand_r")
    t = m.piece(0.0095, 0.003, "metal", "ink", 900)
    H = G + d * 0.40
    t.add(ell(H, (0.058, 0.066, 0.058), turn(d)), IRON, "hand_r")
    R = rot(turn(d))
    for i in range(6):
        a_ = TAU * i / 6
        t.add(poly(H, [(0.045, -0.055), (0.115, 0.0), (0.045, 0.055)], 0.007, _euler(R @ rot((0, np.degrees(a_), 0))), 0.002), STEEL, "hand_r", 0.0)
    return shrink(m, 0.84)


def graft(m, f, parent, tag="r_"):
    """把另一個人物（騎士）的骨頭和形體接到 m 的 parent 上，骨頭改名避免撞名"""
    ren = {}
    for i, (n, par, pos) in enumerate(f.bones):
        if n == "root":
            ren[n] = parent
            continue
        ren[n] = tag + n
        m.bone(tag + n, ren[f.bones[par][0]], pos)

    def bone(b):
        if callable(b):
            return lambda P: {ren[k]: v for k, v in b(P).items()}
        return (ren[b[0]], ren[b[1]], b[2], b[3]) if isinstance(b, tuple) else ren[b]
    for p in f.pieces:
        p.model = m
        for q in p.prims:
            q.bone = bone(q.bone)
        m.pieces.append(p)
    for V, F, C, N, b, mat, surf, param, W, ao in f.raws:
        W2 = np.zeros((len(V), len(m.bones)))
        if W is None:
            W2[:, m.names[ren[b]]] = 1
        else:
            for i in range(W.shape[1]):
                W2[:, m.names[ren[f.bones[i][0]]]] += W[:, i]
        m.raws.append((V, F, C, N, parent, mat, surf, param, W2, ao))


HORSE = dict(hip=(0.98, 0.46), chest=(1.02, -0.32), body=(0.225, 0.205, 0.245), neck=(1.40, -0.62, 0.118), head=(1.47, -0.70, 0.122), snout=(0.27, 0.092, 0.066, 0.17),
             spread=(0.135, 0.140), leg=(0.112, 0.042, 0.052), foot_len=1.0, head_w=0.80, eye=0.026, eye_x=0.72, eye_f=0.42)


def steed(name, h, o, tris=6200):
    """魂火凝成的戰馬：鬃毛與尾巴往後燒"""
    m, p = quad(name, h, o, tris=tris)
    p.displace(lambda P: 0.0)
    hy, hz = o["hip"]
    cy, cz = o["chest"]
    ny, nz, _ = o["neck"]
    ey, ez, _ = o["head"]
    for s in (1, -1):                                                                             # 耳朵
        p.add(tube([(0.052 * s, ey + 0.10, ez + 0.05), (0.070 * s, ey + 0.20, ez + 0.03), (0.062 * s, ey + 0.27, ez + 0.05)], [0.030, 0.026, 0.004], 4), (0.75, 0.3, 0.2), "head", 0.02)
    for i, (y, z, l, back) in enumerate(((ey + 0.10, ez + 0.10, 0.12, 0.26), (ny + 0.02, nz + 0.14, 0.14, 0.34), (ny - 0.12, nz + 0.22, 0.12, 0.36), (cy + 0.20, cz - 0.02, 0.10, 0.30))):
        for s in (0.03, -0.025) if i % 2 else (0.0,):
            wisp(p, [(s, y - 0.05, z), (s * 2 + 0.02, y + l * 0.5, z + back * 0.45), (s * 2.5 - 0.03, y + l * 0.55 + 0.03, z + back)], [0.070, 0.052, 0.004], "head" if i == 0 else ("neck" if i < 3 else "chest"), 0.75, 0.05, 0.25)
    tail(m, p, [(0, hy + 0.12, hz + 0.20), (0.02, hy + 0.10, hz + 0.40), (0.05, hy - 0.18, hz + 0.56), (0.0, hy - 0.50, hz + 0.72)], [0.045, 0.085, 0.075, 0.006], [(0.6, 0.35, 0.2), (0.7, 0.6, 0.2), (0.9, 0.95, 0.1)])
    for x, z in ((o["spread"][1] + 0.02, cz - 0.04), (o["spread"][0] + 0.02, hz + 0.02)):         # 蹄邊的火
        for s in (1, -1):
            wisp(p, [(x * s, 0.10, z + 0.03), (x * s * 1.1, 0.12, z + 0.14), (x * s, 0.20 + 0.03 * s, z + 0.23)], [0.044, 0.030, 0.003], ("fleg_ft" if z < 0 else "bleg_ft") + ("_r" if s > 0 else "_l"), 0.85, 0.03, 0.5)
    e = m.piece(0.0060, 0.002, "glow", "star", 260, param=0.5)
    for s in (1, -1):
        e.add(ell((0.084 * s, ey + 0.012, ez - 0.075), (0.012, 0.020, 0.024), (10, 0, 0)), "#f4fff2", "head")
    return m, p


def chanfron(m, o, col=IRON, horn=False, seed=3):
    """馬面甲"""
    ey, ez, er = o["head"]
    sl, s1, s2, sd = o["snout"]
    q = m.piece(0.0120, 0.012, "metal", "ink", 1300, soft=0.004)
    a = np.array((0, ey - er * 0.2, ez - er * 0.5))
    b = np.array((0, ey - er * 0.2 - sd, ez - er * 0.5 - sl))
    d = unit(b - a)
    n = unit(np.array((0, -d[2], d[1])))
    n = n if n[1] > 0 else -n
    q.add(tube([a - d * 0.10 + n * 0.030, a + d * 0.10 + n * 0.020, b - d * 0.03 + n * 0.012], [0.112, 0.092, 0.066], 4), col, "head")
    q.cut(tube([a - d * 0.20 - n * 0.045, a + d * 0.10 - n * 0.050, b + d * 0.08 - n * 0.050], [0.120, 0.100, 0.085], 4), 0.006)
    for s in (1, -1):
        q.cut(ell(np.array((0.084 * s, ey + 0.012, ez - 0.075)), (0.05, 0.030, 0.036), (30, 0, 0)), 0.006)
    q.paint(lambda P: np.maximum(np.abs(P[:, 0]) - 0.012, 0.0 * P[:, 0] - 1), BRASS)
    if horn:
        r0 = a + d * 0.02 + n * 0.10
        q.add(tube([r0, r0 + n * 0.12 + d * 0.03, r0 + n * 0.25 + d * 0.02], [0.030, 0.019, 0.003], 3), BRASS, "head", 0.008)
    rust(q, a + d * 0.1, 0.8, seed, r=0.16)
    return q


def soul_warhorse():
    """戰馬亡魂：鞍上已經沒有人了，牠還是照著號角往前衝"""
    o = dict(HORSE)
    m, p = steed("soul_warhorse", 1.98, o)
    chanfron(m, o, IRON)
    # 破爛的馬衣
    for s in (1, -1):
        hem = tatter(5, 0.16, 3 + s)

        def fn(U, V, s=s, hem=hem):
            z = -0.42 + 1.02 * U
            w = folds(U, 5, 4 + s)
            top = 1.235 + 0.02 * np.cos(U * 6)
            r = 0.265 + 0.030 * V + 0.020 * w * V
            a = np.clip(V / 0.42, 0, 1) * np.pi / 2
            y = np.where(V < 0.42, top - 0.265 * (1 - np.cos(a)), 0.97 - (V - 0.42) / 0.58 * (0.42 - hem(U)))
            x = np.where(V < 0.42, 0.265 * np.sin(a), r)
            return np.stack([x * s, y, z + 0.10 * V * (0.5 if s > 0 else 0.8)], -1), w * V ** 0.5
        cloth(m, fn, TEAL if s > 0 else shade(TEAL, 0.92), shade(ASH, 0.8), 90, 20, bone=lambda P, U, V: {"chest": 1 - smooth(0.25, 0.75, U), "hips": smooth(0.25, 0.75, U)}, th=0.012)
    q = m.piece(0.0140, 0.012, "matte", "ink", 1500, soft=0.004)                                  # 空馬鞍
    q.add(ell((0, 1.235, 0.03), (0.165, 0.060, 0.215)), LEATHER, ("chest", "hips", 9, 10))
    q.add(tube([(0.10, 1.25, -0.14), (0, 1.345, -0.17), (-0.10, 1.25, -0.14)], [0.028, 0.034, 0.028], 4), "#5e4330", "chest", 0.02)
    q.add(tube([(0.13, 1.25, 0.20), (0, 1.380, 0.25), (-0.13, 1.25, 0.20)], [0.030, 0.038, 0.030], 4), "#5e4330", "chest", 0.02)
    q.add(torus((0, 1.00, -0.05), 0.262, 0.016, (90, 0, 0), (1.0, 1.0, 1.0)), LEATHER, "chest")
    g = m.piece(0.0100, 0.003, "metal", "ink", 900)
    for s, y in ((1, 0.76), (-1, 0.72)):                                                          # 晃著的馬鐙
        g.add(tube([(0.27 * s, 1.12, 0.02), (0.315 * s, y + 0.09, 0.03 + 0.05 * s)], [0.010, 0.009]), LEATHER, "chest")
        g.add(torus((0.317 * s, y + 0.03, 0.03 + 0.05 * s), 0.050, 0.010, (90, 0, 90), (1, 1, 1)), BRASS, "chest")
    r = m.piece(0.0100, 0.004, "matte", "ink", 700)                                               # 斷掉的韁繩
    r.add(tube([(0.075, 1.23, -0.93), (0.15, 1.24, -0.62), (0.13, 1.33, -0.20)], 0.011, 6), LEATHER, "neck")
    r.add(tube([(-0.075, 1.23, -0.93), (-0.14, 1.12, -0.74), (-0.13, 0.94, -0.68)], [0.011, 0.011, 0.006], 5), LEATHER, "neck")
    r.add(torus((0, 1.215, -0.935), 0.082, 0.011, (62, 0, 0)), LEATHER, "head")
    b = m.piece(0.0115, 0.004, "wood", "ink", 520)                                                # 鞍旁的斷槍
    b.add(tube([(-0.20, 1.18, 0.05), (-0.30, 1.42, 0.62)], [0.019, 0.017]), "#6b4a30", "hips")
    b.cut(box((-0.305, 1.45, 0.66), (0.10, 0.05, 0.03), 0.0, (20, 40, 30)), 0.002)
    m.extras["wide"] = 2.2
    return shrink(m, 0.86)


def crest(c, col=BLOOD, across=True, n=15, h=0.20, seed=2, bald=()):
    """盔纓：一排馬鬃。across=True 是百夫長的橫纓；bald 為掉了毛的位置"""
    k = Head(c, 0.0105, 0.006, "fur", "ink", 1900, soft=0.003)
    b = Head(c, 0.0100, 0.003, "metal", "ink", 420)
    g = np.random.default_rng(seed)
    A = np.linspace(-1.28, 1.28, n)
    q = []
    for i, a in enumerate(A):
        o = np.array((np.sin(a) * 0.148, 0.055 + np.cos(a) * 0.150, 0.015)) if across else np.array((0.0, 0.055 + np.cos(a * 0.9) * 0.150, 0.02 + np.sin(a * 0.9) * 0.165))
        q.append(o)
        if i in bald:
            continue
        d = unit(o - (0, 0.03, 0.015))
        l = h * g.uniform(0.82, 1.05)
        e = o + d * l + np.array((0.01, -0.015, 0.05)) * g.uniform(0.4, 1.2)
        k.add(tube([o, o + d * l * 0.5 + (0, 0, 0.01), e], [0.018, 0.024, 0.010], 3), shade(col, g.uniform(0.80, 1.14)), 0.006)
    b.add(tube(q, 0.016, 2), BRASS)
    return k


def centurion():
    """百夫長：橫著的紅纓、缺了一塊的披風。劍往前一指，整排的人就跟著動"""
    c = Figure("centurion", 2.46, hips=(0.0, 1.20, 0.02), chest=(-0.02, 1.68, 0.0), head=(-0.03, 2.17, -0.05), look=(0, -18, -3),
               foot_r=(0.16, -0.20, 10), foot_l=(-0.17, 0.14, -30), shoulder=0.232, bulk=1.06)
    m = c.m
    c.arm_to("r", (0.42, 1.92, -0.56), (0.9, -0.6, 0.2))
    c.arm_to("l", (-0.30, 1.30, -0.20), (0.9, -0.3, 0.6))
    ghost(c, res=0.0195)
    q = c.torso("#8f3a30", tris=1500)
    p = cuirass(c, "#8b7a52", "#d2ab58", (0.085, -0.03, 0.050), tris=2600, wear=0.35, keel=False)
    for s in (1, -1):                                                                              # 肌理胸甲
        p.add(ell(c.ch + (0.075 * s, 0.070, -0.105), (0.080, 0.062, 0.062), (0, 0, -8 * s)), "#8b7a52", "chest", 0.022)
        for y in (-0.045, -0.105, -0.160):
            p.add(ell(c.ch + (0.034 * s, y, -0.128 + 0.10 * (y + 0.045) ** 2), (0.030, 0.024, 0.026)), "#8b7a52", "chest", 0.016)
    g = m.piece(0.0100, 0.003, "metal", "ink", 1500)                                               # 胸前的獎章，每一枚換過一次命
    for x, y in ((-0.09, 0.015), (0.0, 0.03), (-0.055, -0.075), (0.02, -0.075)):
        g.add(lathe(c.ch + (x, y, -0.158 + 0.45 * x * x), [(0.028, -0.006), (0.028, 0.005), (0.014, 0.011)], 1, 1, (-90, 0, 0), r=0.002), "#e0bd6a", "chest")
    q = m.piece(0.0110, 0.0, "matte", "ink", 1500, soft=0.003)                                    # 皮條戰裙
    for i in range(13):
        a = np.radians(-150 + 25 * i)
        l = 0.30 - 0.04 * (i % 2) - (0.13 if i in (4, 9) else 0)
        o = c.hip + (np.sin(a) * 0.178, 0.03, -np.cos(a) * 0.150)
        q.add(box(o + (np.sin(a) * 0.030, -l * 0.5, -np.cos(a) * 0.030), (0.032, l * 0.5, 0.010), 0.006, (np.cos(a) * 9, -np.degrees(a), 0) if False else tuple(np.array((-9 * 1.0, -np.degrees(a), 0)))), LEATHER if i % 2 else "#5e4230", "skirt", 0.0)
        g.add(ell(o + (np.sin(a) * 0.052, -l + 0.03, -np.cos(a) * 0.052), 0.016), "#c9a24e", "skirt")
    c.coat_tail("#8f3a30", y1=0.80, a=(20, 340), r=(0.150, 0.205), n=9, amp=0.022, hem=tatter(8, 0.10, 5), nu=100, nv=12)
    c.belt(LEATHER, buckle="#d2ab58", grow=1.18)
    c.cape(BLOOD, y1=0.40, a=(98, 268), top=0.110, over=(0.262, 0.175), r1=0.40, n=6, amp=0.045, wind=(-0.10, 0.42), hem=tatter(8, 0.30, 9), nu=120, nv=26, lining="#4e2320", trim=(0.025, "#c9a24e"))
    gorget(c, "#8b7a52", 0.045)
    for s in "rl":
        pauldron(c, s, 0.112, "#8b7a52", "#d2ab58", 3 if s == "r" else 2)
        bracer(c, s, "#6d6044", "#d2ab58")
        greaves(c, s, "#8b7a52", "#d2ab58")
    c.hand("r", "grip", axis=(0.05, 0.10, -1), palm=(0, -1, 0), col=LEATHER)
    c.hand("l", "fist", axis=(1, 0.2, -0.2), palm=(0, 0, 1), col=LEATHER)
    h = helm(c, "#8b7a52", 2100, -0.030)
    for s in (1, -1):                                                                              # 護頰，左邊那片歪了
        h.add(poly((0.092 * s, -0.080, -0.048), [(-0.052, 0.085), (0.050, 0.090), (0.040, -0.030), (0.012, -0.085 + 0.012 * s), (-0.030, -0.050)], 0.007, (0, 90 + 26 * s if s < 0 else 90 - 26, 7 * s), 0.004, 0.8), "#8b7a52", 0.004)
    h.add(tube([(0.112, 0.052, -0.070), (0.055, 0.066, -0.142), (-0.055, 0.066, -0.142), (-0.112, 0.052, -0.070)], [0.012, 0.018, 0.018, 0.012], 5), "#d2ab58", 0.006)
    h.add(lathe((0, -0.020, 0.075), [(0.120, -0.012), (0.165, -0.050), (0.168, -0.044), (0.122, 0.008)], 1.0, 0.95, (-14, 0, 0), r=0.003), "#8b7a52", 0.006)
    h.cut(box((0, -0.05, -0.16), (0.076, 0.088, 0.09), 0.02), 0.006)
    crest(c, BLOOD, True, 17, 0.17, bald=(12, 13))
    eyes(c, 0.004, 0.034, -0.106, 0.0155, (-6, 14))
    G = c.grip["r"]
    d = unit((-0.02, 0.10, -1.0))
    o = hilt(m, "hand_r", G, d, (1, 0, 0), 0.15, 0.085, "#d2ab58")
    blade(m, "hand_r", o, d, 0.66, 0.040, (1, 0, 0), STEEL)
    gl = m.piece(0.0085, 0.0, "matte", "mana_fallen", 420, soft=0.01)
    gl.add(tube([o + d * 0.05 + (0, 0.012, 0), o + d * 0.55 + (0, 0.012, 0)], [0.008, 0.003]), CORE, "hand_r")
    return shrink(m, 0.88)


def dread_knight():
    """無畏鎧騎：人和馬都裹在鐵裡，胸口中了那一箭之後就沒有再停過"""
    o = dict(HORSE)
    m, p = steed("dread_knight", 2.72, o, 5200)
    chanfron(m, o, IRON2, horn=True, seed=6)
    q = m.piece(0.0165, 0.012, "metal", "ink", 3400, soft=0.004)                                   # 馬甲：前胸、頸、後臀
    q.add(ell((0, 1.02, -0.36), (0.262, 0.285, 0.225)), IRON2, "chest")
    q.cut(box((0, 0.66, -0.30), (0.5, 0.14, 0.5), 0.0), 0.006)
    q.cut(box((0, 1.05, -0.02), (0.5, 0.5, 0.20), 0.0), 0.006)
    q.add(ell((0, 1.04, 0.48), (0.268, 0.235, 0.280)), IRON2, "hips")
    q.cut(box((0, 0.78, 0.55), (0.5, 0.12, 0.5), 0.0), 0.006)
    q.cut(box((0, 1.05, 0.14), (0.5, 0.5, 0.10), 0.0), 0.006)
    q.cut(ell((0, 1.10, 0.78), (0.10, 0.12, 0.12)), 0.01)
    for y in (0.84, 0.97):
        q.paint(lambda P, y=y: np.abs(P[:, 1] - y) - 0.007, BRASS)
    for i in range(4):                                                                             # 頸上的甲片
        t = i / 3
        a = np.array((0, 1.22 + 0.17 * t, -0.42 - 0.17 * t))
        q.add(torus(a + (0, 0.02, 0.0), 0.140 - 0.014 * i, 0.028, (46, 0, 0), (0.92, 1, 1)), shade(IRON2, 0.92 + 0.06 * i), "neck", 0.004)
    rust(q, (0, 1.02, -0.40), 1.0, 5, r=0.28)
    rust(q, (0, 1.04, 0.50), 1.0, 7, r=0.28)
    for s in (1, -1):
        hem = tatter(4, 0.14, 8 + s)

        def fn(U, V, s=s, hem=hem):
            z = 0.22 + 0.50 * U
            w = folds(U, 4, 2 + s)
            return np.stack([(0.245 + 0.05 * V + 0.02 * w * V) * s * (1 - 0.25 * U ** 3), 0.92 - V * (0.46 - hem(U)), z + 0.12 * V], -1), w * V ** 0.5
        cloth(m, fn, "#3c3f52", "#2a2a38", 60, 12, bone="hips", th=0.012)
    # 騎士
    c = Figure("rider", 2.7, hips=(0.0, 1.32, 0.06), chest=(0.0, 1.76, 0.0), head=(0.0, 2.20, -0.06), look=(8, 0, 0),
               foot_r=(0.36, -0.14, 14), foot_l=(-0.36, -0.02, -14), shoulder=0.240, bulk=1.10, heel=0.46)
    c.arm_to("r", (0.42, 1.50, -0.10), (0.9, -0.2, 0.9))
    c.arm_to("l", (-0.20, 1.52, -0.36), (0.9, -0.5, 0.3))
    ghost(c, tris=2600, res=0.022)
    cuirass(c, IRON2, BRASS, (0.05, 0.035, 0.060), wear=0.7)
    gorget(c, IRON2, 0.07)
    for s in "rl":
        pauldron(c, s, 0.128, IRON2, BRASS, 2)
        bracer(c, s, IRON2, BRASS, 0.056)
        j, kn, an, fwd = c.leg[s]
        t = c.m.piece(0.0155, 0.01, "metal", "ink", 520, soft=0.004)
        t.add(tube([j + (kn - j) * 0.20, kn], [0.108, 0.080]), IRON2, "leg_up_" + s)
        greaves(c, s, IRON2, BRASS, boot=False, tris=520)
        b = c.m.piece(0.0135, 0.01, "metal", "ink", 420)
        b.add(tube([an + (0, 0.02, 0), an + (0, -0.035, 0) + fwd * 0.10, an + (0, -0.05, 0) + fwd * 0.17], [0.052, 0.048, 0.026], 3), shade(IRON2, 0.9), "foot_" + s)
        c.hand(s, "grip", axis=(0.05, 0.16, -1) if s == "r" else (1, 0, 0), palm=(-1, 0, 0) if s == "r" else (0, -1, 0), col="#33353c", tris=420)
    c.coat_tail("#3c3f52", y1=0.98, a=(110, 250), r=(0.150, 0.300), n=5, amp=0.025, sway=(0, 0.14), hem=tatter(5, 0.10, 4), nu=70, nv=10)
    c.cape("#3c3f52", y1=1.00, a=(92, 268), top=0.110, over=(0.275, 0.180), r1=0.42, n=6, amp=0.050, wind=(0.12, 0.62), hem=tatter(8, 0.30, 3), nu=110, nv=22, lining="#2a2a38")
    h = helm(c, IRON2, 2000, -0.135, 0.98)
    h.add(tube([(0, 0.115, -0.070), (0, 0.012, -0.160), (0, -0.085, -0.125)], [0.058, 0.052, 0.040], 4), IRON2, 0.030)                # 尖嘴面甲
    h.cut(box((0.050, 0.030, -0.150), (0.046, 0.0085, 0.08), 0.003, (0, 0, 9)), 0.003)
    h.cut(box((-0.050, 0.030, -0.150), (0.046, 0.0085, 0.08), 0.003, (0, 0, -9)), 0.003)
    for i in range(4):
        h.cut(ell((0.030 + 0.014 * (i % 2), -0.020 - 0.017 * i, -0.155), (0.006, 0.006, 0.05)), 0.002)
    h.paint(lambda P: np.maximum(np.abs(P[:, 0]) - 0.008, -P[:, 1] - 0.02), BRASS)
    h.add(tube([(0, 0.170, 0.0), (0.0, 0.225, 0.10), (0.0, 0.190, 0.20)], [0.016, 0.020, 0.006], 4), IRON2, 0.010)
    f = Head(c, 0.0125, 0.02, "matte", "mana_fallen", 1100, soft=0.03)                            # 盔纓燒成了魂火
    s0 = spline([(0, 0.200, 0.06), (0.03, 0.300, 0.20), (-0.03, 0.270, 0.40), (0.03, 0.330, 0.60)], 5)
    for i, (a, b, g) in enumerate(((0, 6, 0.2), (6, 11, 0.6), (11, 16, 0.95))):
        f.add(tube(s0[a:b], np.interp(np.arange(a, b), [0, 5, 10, 15], [0.034, 0.062, 0.046, 0.004])), (0.8, g, 0.2))
    eyes(c, 0.030, 0.050, -0.128, 0.0125, (8, -8))
    # 騎槍
    G = c.grip["r"]
    d = unit((-0.07, 0.13, -1.0))
    w = c.m.piece(0.0135, 0.006, "wood", "ink", 900, soft=0.004)
    w.add(tube([G - d * 0.62, G - d * 0.10, G + d * 0.12], [0.030, 0.026, 0.026]), "#4a3a30", "hand_r")
    w.add(tube([G + d * 0.16, G + d * 0.60, G + d * 1.28], [0.052, 0.044, 0.026]), "#5a4a3a", "hand_r")
    M = rot(turn(d))
    w.paint(lambda P: np.maximum(np.abs(((np.arctan2(((P - G) @ M)[:, 0], ((P - G) @ M)[:, 2]) / TAU + ((P - G) @ M)[:, 1] * 2.2) % 1.0) - 0.5) * 0.3 - 0.075, 0.18 - (P - G) @ d), TEAL)
    t = c.m.piece(0.0110, 0.004, "metal", "ink", 620)
    t.add(lathe(G + d * 0.13, [(0.115, 0.0), (0.105, 0.03), (0.050, 0.075), (0.044, 0.07)], 1, 1, turn(d), r=0.004), IRON, "hand_r")
    t.add(tube([G + d * 1.26, G + d * 1.32, G + d * 1.50], [0.030, 0.034, 0.003]), STEEL, "hand_r")
    c.ribbon([G + d * 1.16, G + d * 1.02 + (0.12, -0.02, 0.06), G + d * 0.84 + (0.22, 0.03, 0.10), G + d * 0.66 + (0.34, -0.04, 0.14)], 0.12, "#3c3f52", "hand_r", n=5, amp=0.03, taper=0.8)
    graft(m, c.m, "chest")
    m.extras["wide"] = 2.5
    return shrink(m, 0.88)


def watch_ballista():
    """哨塔戰弩：從倒塌的邊境哨塔上拆下來的那一座。弩手不在了，弦自己會拉滿"""
    m = obj("watch_ballista", 2.05, wide=1.9)
    w = m.piece(0.0185, 0.006, "wood", "ink", 4200, soft=0.004)
    W1, W2 = "#6d5138", "#523c2a"
    foot = [(0.40, 0.36), (-0.42, 0.34), (0.38, -0.38), (-0.36, -0.40)]
    for i, (x, z) in enumerate(foot):                                                             # 四根歪掉的木柱
        w.add(tube([(x * 1.12, 0.0, z * 1.12), (x * 0.86, 0.78, z * 0.86)], [0.050, 0.044]), W1, "body")
    for a, b, y0, y1 in ((0, 1, 0.14, 0.66), (2, 3, 0.62, 0.18), (0, 2, 0.60, 0.20), (1, 3, 0.16, 0.62)):
        f = lambda i, y: np.array((foot[i][0] * (1.12 - 0.33 * y), y, foot[i][1] * (1.12 - 0.33 * y)))
        w.add(cap(f(a, y0), f(b, y1), 0.027), W2, "body")
    for i in range(7):                                                                            # 平台木板，少了一塊
        if i == 5:
            continue
        x = -0.42 + i * 0.140
        w.add(box((x, 0.81, 0.02 * ((i * 3) % 4 - 1.5)), (0.062, 0.024, 0.47 - 0.03 * (i % 3)), 0.006, (0, 1.2 * ((i * 5) % 3 - 1), 0)), shade(W1, 0.92 + 0.05 * (i % 4)), "body")
    s = m.piece(0.0205, 0.012, "stone", "ink", 1300, soft=0.006)                                  # 哨塔的殘磚
    g = np.random.default_rng(3)
    for x, z, k in ((0.50, 0.42, 1.2), (0.58, 0.12, 0.9), (-0.56, 0.44, 1.1), (-0.52, -0.42, 0.8), (0.34, 0.60, 0.8), (-0.30, 0.56, 0.9)):
        s.add(box((x, 0.075 * k, z), (0.105 * k, 0.070 * k, 0.085 * k), 0.018, tuple(g.uniform(-16, 16, 3) * (1, 3, 1))), shade("#8b8478", g.uniform(0.85, 1.1)), "body", 0.0)
    # 弩身
    m.bone("tail1", "body", (0, 0.86, 0.05))
    O = np.array((0.0, 1.13, 0.0))
    d = unit((0, 0.13, -1.0))
    M = rot(turn(d, (0, 1, 0)))
    at = lambda x, y, z=0.0: O + M @ np.array((x, y, -z))
    n = M @ np.array((0, 0, -1.0))
    n = n if n[1] > 0 else -n
    up = lambda x, y, h=0.0: O + M @ np.array((x, y, 0)) + n * h
    w.add(tube([(0, 0.82, 0.05), (0, 1.12, 0.02)], [0.085, 0.060]), W2, "tail1")
    w.add(tube([up(0, -0.62, -0.03), up(0, 0.60, -0.03)], [0.060, 0.056]), W1, "tail1", 0.01)
    w.add(box(up(0, 0.0, 0.028), (0.072, 0.62, 0.022), 0.006, turn(d, (0, 1, 0))), W2, "tail1", 0.004)
    q = m.piece(0.0120, 0.006, "metal", "ink", 2600, soft=0.004)
    for y in (-0.42, 0.10, 0.46):
        q.add(box(up(0, y, -0.005), (0.085, 0.024, 0.062), 0.008, turn(d, (0, 1, 0))), IRON, "tail1", 0.0)
    q.add(torus((0, 0.99, 0.03), 0.085, 0.018), IRON, "tail1")
    for sx in (1, -1):                                                                            # 弓臂：一邊是補上去的
        a = [up(0.04 * sx, 0.42, 0.03), up(0.34 * sx, 0.40, 0.045), up(0.62 * sx, 0.24, 0.03), up(0.80 * sx, 0.00, 0.02)]
        w.add(tube(a, [0.058, 0.050, 0.038, 0.022], 5), W1 if sx > 0 else "#7d6a50", "tail1", 0.01)
        q.add(ell(a[3], 0.030), IRON, "tail1")
        q.add(tube([a[0], a[1]], [0.064, 0.056]), IRON, "tail1") if False else None
        q.add(torus(a[1] * 0.9 + a[2] * 0.1, 0.054, 0.013, turn(a[2] - a[1])), IRON if sx > 0 else "#8a7a5a", "tail1")
        q.add(torus(up(0.17 * sx, 0.415, 0.035), 0.060, 0.013, turn(a[1] - a[0])), IRON, "tail1")
    q.add(tube([up(-0.13, -0.50, 0.0), up(0.13, -0.50, 0.0)], [0.024, 0.024]), IRON, "tail1")       # 絞盤
    for i in range(4):
        e = np.radians(45 + 90 * i)
        for sx in (1, -1):
            q.add(cap(up(0.15 * sx, -0.50), up(0.15 * sx, -0.50 + 0.12 * np.sin(e), 0.12 * np.cos(e)), 0.011), IRON2, "tail1")
    rust(q, up(0, 0.3), 1.0, 9, r=0.4)
    b = m.piece(0.0090, 0.0, "matte", "mana_fallen", 1800, soft=0.02)                              # 弦與箭：魂火拉滿的
    hook = up(0, -0.30, 0.068)
    for sx in (1, -1):
        b.add(cap(up(0.80 * sx, 0.0, 0.03), hook, 0.0100), CORE, "tail1")
    b.add(cap(hook, up(0, 0.70, 0.068), 0.0185), CORE, "tail1")
    b.add(tube([up(0, 0.66, 0.068), up(0, 0.74, 0.068), up(0, 0.98, 0.068)], [0.018, 0.058, 0.004], 4), CORE, "tail1", 0.01)
    wisp(b, [up(0, 0.70, 0.07), up(0.03, 0.56, 0.15), up(-0.02, 0.36, 0.20)], [0.040, 0.030, 0.003], "tail1", 0.85, 0.02, 0.4)
    for e in (0.3, 2.4, 4.5):
        v = M @ np.array((np.cos(e), 0, np.sin(e)))
        b.add(tube([up(0, -0.26, 0.068), up(0, -0.20, 0.068) + v * 0.07, up(0, -0.10, 0.068)], [0.006, 0.016, 0.006], 3), CORE, "tail1")
    # 旗杆與一盞還亮著的哨燈
    w.add(tube([(-0.36, 0.80, 0.36), (-0.40, 1.96, 0.42)], [0.022, 0.016]), W2, "body")
    m.bone("tail2", "body", (-0.39, 1.80, 0.41))
    f = Figure.__new__(Figure)
    f.m = m
    f.ribbon([(-0.39, 1.80, 0.42), (-0.24, 1.76, 0.50), (-0.06, 1.80, 0.56), (0.14, 1.72, 0.66)], 0.26, TEAL, "tail2", n=4, amp=0.03, taper=0.45)
    q.add(tube([(0.38, 0.84, 0.34), (0.40, 1.16, 0.38), (0.48, 1.20, 0.38)], [0.013, 0.012, 0.010], 4), IRON2, "body")
    q.add(lathe((0.485, 1.02, 0.38), [(0.050, 0.0), (0.050, 0.012), (0.014, 0.012)], r=0.003), IRON2, "body")
    q.add(lathe((0.485, 1.13, 0.38), [(0.052, 0.0), (0.030, 0.035), (0.008, 0.05)], r=0.003), IRON2, "body")
    for i in range(4):
        q.add(cap((0.485 + 0.042 * np.cos(i * TAU / 4 + 0.7), 1.02, 0.38 + 0.042 * np.sin(i * TAU / 4 + 0.7)), (0.485 + 0.042 * np.cos(i * TAU / 4 + 0.7), 1.135, 0.38 + 0.042 * np.sin(i * TAU / 4 + 0.7)), 0.006), IRON2, "body")
    b.add(tube([(0.485, 1.035, 0.38), (0.485, 1.065, 0.38), (0.487, 1.115, 0.38)], [0.020, 0.027, 0.003], 4), CORE, "body")
    return m


def devourer():
    """吞噬者：同一個戰壕裡的魂魄熔成了一團。肚子上那張嘴是斷劍長成的，吃過誰就會變得像誰"""
    m = Model("devourer", 1.98, "biped", False, weld=0.07, wide=1.9)
    m.bone("hips", "root", (0, 0.62, 0.08))
    m.bone("chest", "hips", (0, 1.05, 0.0))
    m.bone("head", "chest", (0.10, 1.56, -0.20))
    p = m.piece(0.0265, 0.09, "matte", "mana_fallen", 7200, soft=0.07)
    D = (0.42, 0.06, 0.45)
    p.add(ell((0, 0.70, 0.06), (0.44, 0.36, 0.37)), D, "hips")
    p.add(ell((0.03, 1.12, 0.0), (0.47, 0.40, 0.36)), D, "chest")
    p.add(ell((-0.20, 1.38, 0.05), (0.27, 0.23, 0.24)), BODY, "chest")
    p.add(ell((0.28, 1.36, 0.02), (0.24, 0.20, 0.22)), BODY, "chest")
    p.add(ell((0.11, 1.57, -0.16), (0.150, 0.150, 0.150)), BODY, "head", 0.06)
    m.bone2("leg_up", "hips", (0.24, 0.48, 0.06))
    p.add(tube([(0.24, 0.50, 0.06), (0.34, 0.26, -0.04), (0.32, 0.07, 0.03)], [0.200, 0.150, 0.125], 4), BODY, "leg_up_r", 0.08, mirror=True)
    p.add(ell((0.33, 0.055, -0.07), (0.115, 0.060, 0.155)), BODY, "leg_up_r", 0.03, mirror=True)
    # 右臂粗、垂到地上；左臂是另一個人的
    m.bone("arm_r", "chest", (0.42, 1.34, 0.0))
    m.bone("fore_r", "arm_r", (0.72, 0.92, -0.06))
    m.bone("arm_l", "chest", (-0.42, 1.34, 0.0))
    m.bone("fore_l", "arm_l", (-0.66, 1.04, -0.12))
    p.add(tube([(0.38, 1.34, 0.0), (0.64, 1.16, 0.02), (0.72, 0.90, -0.06)], [0.180, 0.150, 0.125], 4), BODY, "arm_r")
    p.add(tube([(0.72, 0.90, -0.06), (0.74, 0.55, -0.20), (0.70, 0.30, -0.30)], [0.130, 0.165, 0.120], 4), THIN, "fore_r")
    p.add(tube([(-0.38, 1.34, 0.0), (-0.66, 1.04, -0.10)], [0.140, 0.095]), BODY, "arm_l")
    p.add(tube([(-0.66, 1.04, -0.10), (-0.60, 0.92, -0.46)], [0.095, 0.070]), THIN, "fore_l")
    for s, w, b, k in ((1, (0.69, 0.24, -0.33), "fore_r", 1.25), (-1, (-0.585, 0.90, -0.52), "fore_l", 0.80)):       # 爪
        w = np.array(w)
        for i in range(4):
            a = (i - 1.5) * 0.42
            e = np.array((np.sin(a) * 0.12, -0.05 if s > 0 else 0.03, -np.cos(a) * 0.15)) * k
            p.add(tube([w, w + e, w + e * 1.75 + np.array((0, -0.08, 0.0)) * k], [0.055 * k, 0.042 * k, 0.006], 4), CORE, b, 0.02)
    for x, y, z, h, bn in ((-0.26, 1.50, 0.14, 0.34, "chest"), (0.34, 1.46, 0.12, 0.26, "chest"), (0.02, 1.48, 0.22, 0.42, "chest"), (0.14, 1.66, -0.06, 0.26, "head")):
        wisp(p, [(x, y, z), (x * 1.2, y + h * 0.5, z + 0.10), (x * 0.9 + 0.05, y + h, z + 0.24)], [0.110, 0.070, 0.004], bn, 0.72, 0.08, 0.3)
    # 肚子上的嘴
    mouth = lambda t, k=1.0: np.array((0.03 + 0.335 * k * np.cos(t), 0.86 + 0.02 * np.cos(t) + 0.215 * k * np.sin(t), -0.335 - 0.055 * (1 - np.cos(t) ** 2)))
    p.cut(ell((0.03, 0.865, -0.40), (0.330, 0.205, 0.290), (0, 0, 4)), 0.02)
    k = m.piece(0.0220, 0.02, "matte", "ink", 520)
    k.add(ell((0.03, 0.88, -0.05), (0.330, 0.235, 0.140)), "#0d1514", "hips")
    r = m.piece(0.0165, 0.015, "matte", "ink", 1300, soft=0.004)                                   # 嘴唇：皮帶和鎖甲縫在一起
    r.add(tube([mouth(t) for t in np.linspace(0, TAU, 25)], np.r_[[0.036 + 0.010 * np.sin(i * 1.7) for i in range(25)]], 2), LEATHER, "hips")
    t = m.piece(0.0105, 0.0, "metal", "ink", 3000, soft=0.003)                                     # 牙：斷劍、矛頭、匕首
    g = np.random.default_rng(12)
    for i, a in enumerate(np.linspace(0.25, np.pi - 0.25, 8)):
        o = mouth(a, 0.97) + (0, 0, 0.01)
        L = g.uniform(0.13, 0.22)
        dd = unit((mouth(a, 0.4) - o) * (0.35, 1, 0.3) + (0, 0, -0.03))
        t.add(poly(o, [(-0.034, -0.03), (0.034, -0.03), (0.028, L * 0.75), (0.004 * (-1) ** i, L), (-0.028, L * 0.6)], 0.009, turn(dd, (1, 0, 0.0)) if False else turn(dd, (0, 0, -1)), 0.002), STEEL if i % 3 else "#9a8a6a", "chest", 0.0)
    for i, a in enumerate(np.linspace(np.pi + 0.2, TAU - 0.2, 8)):
        o = mouth(a, 0.97) + (0, 0, 0.01)
        L = g.uniform(0.10, 0.19)
        dd = unit((mouth(a, 0.4) - o) * (0.35, 1, 0.3) + (0, 0, -0.03))
        t.add(poly(o, [(-0.036, -0.03), (0.036, -0.03), (0.026, L * 0.6), (-0.006 * (-1) ** i, L), (-0.030, L * 0.7)], 0.009, turn(dd, (0, 0, -1)), 0.002), IRON if i % 2 else STEEL, "hips", 0.0)
    # 不同人的盔甲，被吞了一半
    h = m.piece(0.0150, 0.010, "metal", "ink", 3600, soft=0.004)
    h.add(ell((0.44, 1.42, 0.0), (0.225, 0.165, 0.225), (0, 0, -28)), IRON2, "arm_r")
    h.cut(ell((0.40, 1.20, 0.0), (0.24, 0.20, 0.24)), 0.01)
    h.paint(lambda P: np.maximum(np.abs(P[:, 1] + 0.53 * (P[:, 0] - 0.44) - 1.42) - 0.012, 0.3 - P[:, 0]), BRASS)
    for i, (x, y) in enumerate(((0.52, 1.60), (0.62, 1.52), (0.42, 1.62))):
        h.add(tube([(x, y - 0.06, 0.0 + 0.04 * i), (x + 0.05, y + 0.10, 0.03 * i)], [0.032, 0.003]), IRON, "arm_r", 0.006)
    h.add(tube([(0.735, 0.68, -0.14), (0.715, 0.42, -0.255)], [0.185, 0.160]), IRON, "fore_r")
    for y in (0.0, 1.0):
        q0, q1 = np.array((0.735, 0.68, -0.14)), np.array((0.715, 0.42, -0.255))
        h.add(torus(q0 + (q1 - q0) * y, 0.182 - 0.022 * y, 0.016, turn(q1 - q0)), BRASS, "fore_r", 0.004)
    h.add(tube([(-0.645, 1.01, -0.18), (-0.610, 0.945, -0.38)], [0.098, 0.080]), "#8b7a52", "fore_l")
    h.add(ell((-0.20, 1.50, -0.02), (0.170, 0.120, 0.180), (0, 0, 16)), "#8b7a52", "chest")
    h.cut(ell((-0.20, 1.40, -0.02), (0.19, 0.12, 0.20)), 0.008)
    rust(h, (0.45, 1.3, 0), 1.2, 8, r=0.35)
    # 頭：一頂歪著的盔，和從身上浮出來的另外兩張臉
    c = m.piece(0.0120, 0.010, "metal", "ink", 2600, soft=0.004)
    e = m.piece(0.0070, 0.003, "glow", "star", 520, param=0.5)
    d = m.piece(0.0165, 0.01, "matte", "ink", 420)
    for (x, y, z), R, k_, col, bn in (((0.11, 1.62, -0.17), (8, 4, -13), 1.25, IRON, "head"), ((-0.28, 1.28, -0.27), (-14, 26, 22), 0.92, "#8b7a52", "chest"), ((0.33, 1.23, -0.27), (-6, -24, -30), 0.80, IRON2, "chest")):
        o, M = np.array((x, y, z)), rot(R)
        c.add(xform(lathe((0, 0, 0), [(0.118 * k_, -0.09 * k_), (0.128 * k_, 0.0), (0.112 * k_, 0.075 * k_), (0.0, 0.130 * k_)], 1.0, 1.1, r=0.004), M, o), col, bn, 0.0)
        c.cut(xform(lathe((0, 0, 0), [(0.104 * k_, -0.2 * k_), (0.113 * k_, 0.0), (0.090 * k_, 0.070 * k_)], 1.0, 1.1), M, o), 0.004)
        c.cut(xform(box((0, -0.012 * k_, -0.14 * k_), (0.082 * k_, 0.020 * k_, 0.07 * k_), 0.006), M, o), 0.004)
        c.cut(xform(box((0.006, -0.075 * k_, -0.14 * k_), (0.013 * k_, 0.060 * k_, 0.07 * k_), 0.004), M, o), 0.004)
        d.add(xform(ell((0, -0.02 * k_, 0), (0.100 * k_, 0.100 * k_, 0.108 * k_)), M, o), INKY, bn, 0.0)
        for s in (1, -1):
            e.add(xform(ell((0.042 * s * k_, -0.012 * k_, -0.108 * k_), (0.0185 * k_, 0.0150 * k_, 0.010)), M, o), "#f4fff2", bn, 0.0)
    for a, b, col in (((-0.36, 1.10, 0.28), (-0.62, 1.92, 0.46), "#5b3f28"), ((0.20, 1.30, 0.30), (0.34, 1.84, 0.62), "#6b4a30")):          # 背上插著的矛與箭
        w = m.piece(0.0125, 0.0, "wood", "ink", 300)
        w.add(cap(a, b, 0.017), col, "chest")
        t.add(tube([b, np.array(b) + unit(np.array(b) - a) * 0.05, np.array(b) + unit(np.array(b) - a) * 0.19], [0.018, 0.034, 0.003], 3), STEEL, "chest")
    return shrink(m, 0.94)


def star_ruin():
    """毀滅者星魂：整支軍團隕落的那一夜，天上也掉下來一顆星。它撿起了他們全部人的恨"""
    c = Figure("star_ruin", 2.95, hips=(0.0, 1.42, 0.06), chest=(0.0, 1.98, 0.0), head=(0.02, 2.52, -0.12), look=(12, -8, 0),
               foot_r=(0.24, -0.20, 14), foot_l=(-0.20, 0.16, -22), shoulder=0.315, bulk=1.34, waist=0.86, floating=True)
    m = c.m
    m.extras["wide"] = 1.9
    N, N2, S = "#2e3340", "#1c202b", "#8f98a6"
    c.arm_to("r", (0.72, 1.86, -0.36), (0.9, -0.5, 0.5), 0.42, 0.40)
    c.arm_to("l", (-0.62, 1.52, -0.30), (0.9, -0.6, 0.5), 0.42, 0.40)
    ghost(c, legs=False, b=0.98, tris=6200, res=0.0215)
    p = cuirass(c, N, S, None, tris=2600, wear=0.0, keel=False)
    O = c.ch + (0.0, 0.0, -0.195)
    p.cut(ell(O, (0.105, 0.118, 0.14)), 0.012)                                                    # 胸口的窟窿：那顆星就卡在裡面
    for a, l in ((0.5, 0.20), (1.7, 0.16), (2.9, 0.22), (3.9, 0.17), (5.3, 0.21)):
        d = np.array((np.cos(a), np.sin(a), 0))
        q = np.array((np.cos(a + 0.35), np.sin(a + 0.35), 0))
        p.cut(tube([O + d * 0.08 + (0, 0, 0.02), O + d * l * 0.7 + q * 0.02 + (0, 0, 0.03), O + d * l * 1.15 + (0, 0, 0.06)], [0.022, 0.014, 0.003], 3), 0.003)
    l = m.piece(0.0150, 0.008, "metal", "ink", 1900, soft=0.004)                                   # 腰腹的環甲與上臂的甲片
    for i, (y, w_) in enumerate(((-0.175, 0.214), (-0.225, 0.196), (-0.272, 0.182), (-0.318, 0.176))):
        l.add(lathe(c.ch + (0, y, 0), [(w_ * 1.02, -0.034), (w_ * 1.05, -0.030), (w_ * 0.98, 0.026), (w_ * 0.94, 0.022)], 1.0, 0.80, (6, 0, 0), r=0.005), shade(N, 1.0 + 0.10 * (i % 2)), "chest" if i < 2 else "hips", 0.0)
    for k_ in "rl":
        sh, el, wr = c.arm[k_]
        d = unit(el - sh)
        for i, t in enumerate((0.13, 0.22, 0.31)):
            l.add(lathe(sh + d * t, [(0.094 - 0.006 * i, -0.044), (0.100 - 0.006 * i, -0.040), (0.082 - 0.006 * i, 0.034), (0.078 - 0.006 * i, 0.030)], 1.0, 1.0, turn(-d), r=0.004), shade(N, 1.0 + 0.10 * (i % 2)), "arm_" + k_, 0.0)
    e = m.piece(0.0110, 0.0, "glow", "star", 900, param=0.5)
    for i in range(8):
        a = TAU * i / 8 + 0.2
        r = 0.150 if i % 2 == 0 else 0.085
        d = np.array((np.cos(a), np.sin(a), 0))
        e.add(tube([O + (0, 0, 0.020), O + d * r + (0, 0, 0.0)], [0.040, 0.003]), "#f4fff2", "chest", 0.012)
    e.add(ell(O + (0, 0, 0.01), 0.058), "#f4fff2", "chest", 0.02)
    gorget(c, N, 0.075)
    # 肩：隕石的碎塊，一大一小
    r = m.piece(0.0190, 0.010, "stone", "ink", 3600, soft=0.008)
    g = np.random.default_rng(21)
    for s, n, k in (("r", 7, 1.25), ("l", 4, 0.85)):
        sx = 1 if s == "r" else -1
        q = c.sh[s] + (0.05 * sx, 0.06, 0)
        for i in range(n):
            a = TAU * i / n
            o = q + np.array((0.07 * sx + 0.09 * np.cos(a) * k, 0.02 + 0.055 * g.uniform(-1, 1), 0.13 * np.sin(a) * k))
            h = g.uniform(0.10, 0.20) * k
            r.add(xform(poly((0, 0, 0), [(-0.075 * k, -0.06), (0.070 * k, -0.07), (0.055 * k, h * 0.7), (0.0, h * 1.5), (-0.05 * k, h * 0.8)], 0.045 * k, None, 0.008), rot((g.uniform(-24, 24), g.uniform(0, 180), -32 * sx + g.uniform(-18, 18))), o), shade("#454b5a", g.uniform(0.82, 1.18)), "arm_" + s, 0.006)
    v = m.piece(0.0095, 0.0, "matte", "mana_fallen", 900, soft=0.01)                              # 石縫裡的光
    for s, sx in (("r", 1), ("l", -1)):
        q = c.sh[s] + (0.05 * sx, 0.06, 0)
        v.add(tube([q + (0.02 * sx, 0.10, -0.15), q + (0.10 * sx, 0.12, -0.10), q + (0.16 * sx, 0.06, -0.12)], [0.004, 0.012, 0.003], 4), CORE, "arm_" + s)
    for s in "rl":
        sh, el, wr = c.arm[s]
        d = unit(wr - el)
        a = m.piece(0.0160, 0.010, "metal", "ink", 1100, soft=0.004)
        big = 1.35 if s == "r" else 1.0
        a.add(tube([el + d * 0.02, wr - d * 0.02], [0.092 * big, 0.074 * big]), N, "fore_" + s)
        for t in (0.04, 0.19, 0.33):
            a.add(torus(el + d * t, (0.094 - 0.05 * t) * big, 0.014, turn(d)), S, "fore_" + s, 0.004)
        a.add(tube([el - d * 0.03, el - d * 0.18 + (0, 0.05, 0.05)], [0.060 * big, 0.004]), N, "fore_" + s, 0.02)
        c.hand(s, "grip", axis=(0.16, 1, 0.10) if s == "r" else (1, 0.3, 0), palm=((-1 if s == "r" else 1), 0, 0), col="#23262f", tris=900)
    c.coat_tail(N2, y1=0.62, a=(20, 340), r=(0.170, 0.42), n=7, amp=0.050, sway=(0.0, 0.18), hem=tatter(9, 0.42, 7), nu=130, nv=22, lining="#3b4660")
    c.belt(N, buckle=None, grow=1.12, w=0.045)
    b = m.piece(0.0120, 0.004, "metal", "ink", 520)
    b.add(ell(c.wst + (0, -0.03, -0.165), (0.060, 0.060, 0.020)), S, "hips")
    c.cape("#222838", y1=0.56, a=(88, 272), top=0.130, over=(0.300, 0.200), r1=0.62, n=8, amp=0.075, wind=(0.10, 0.62), hem=tatter(10, 0.48, 11), nu=150, nv=28, lining="#3b4660")
    # 頭：沒有臉，只有一頂裂開的冠盔與光
    h = helm(c, N, 2400, -0.150, 1.05)
    h.cut(poly((0, -0.03, -0.14), [(-0.082, 0.050), (-0.030, 0.024), (0.0, 0.034), (0.030, 0.024), (0.082, 0.050), (0.070, 0.004), (0.022, -0.008), (0.016, -0.130), (-0.016, -0.130), (-0.022, -0.008), (-0.070, 0.004)], 0.10, None, 0.002), 0.003)
    for i, (a, l) in enumerate(((-1.25, 0.17), (-0.72, 0.26), (-0.22, 0.31), (0.30, 0.13), (0.78, 0.27), (1.28, 0.20))):          # 冠上的尖角，有一根斷了
        d = np.array((np.sin(a), 0, -np.cos(a)))
        o = np.array((0, 0.105, 0.016)) + d * (0.118, 0, 0.138)
        h.add(tube([o, o + d * 0.050 + (0, l * 0.5, 0), o + d * 0.064 + (0, l * 1.12, 0.02)] if i != 3 else [o, o + d * 0.028 + (0, l * 0.6, 0)], [0.023, 0.017, 0.003] if i != 3 else [0.023, 0.019], 4), N, 0.006)
    h.add(torus((0, 0.100, 0.016), 0.126, 0.015, None, (1.0, 1.0, 1.12)), S, 0.006)
    eyes(c, -0.008, 0.044, -0.112, 0.0190, (16, -16))
    f = Head(c, 0.0140, 0.03, "matte", "mana_fallen", 1500, soft=0.04)
    for x, l, z in ((0.0, 0.34, 0.20), (0.05, 0.24, 0.13), (-0.055, 0.26, 0.16)):
        for i, (t0, t1, gg) in enumerate(((0.0, 0.55, 0.25), (0.5, 1.0, 0.85))):
            P = spline([(x, 0.12, 0.05), (x * 1.6 + 0.02, 0.12 + l * 0.6, 0.05 + z * 0.5), (x * 1.3 - 0.02, 0.12 + l, 0.05 + z * 1.4)], 8)
            a, b_ = int(t0 * 16), int(t1 * 16) + 1
            f.add(tube(P[a:b_], np.interp(np.arange(a, b_), [0, 8, 16], [0.062, 0.044, 0.003])), (0.85, gg, 0.2))
    # 星隕大劍：劍身有一半是石頭，一半是光
    G = c.grip["r"]
    d = unit((0.16, 1.0, 0.10))
    o = hilt(m, "hand_r", G, d, (1, 0, 0), 0.30, 0.17, S, "#23262f", 0.05, 0.022)
    R = turn(d, (1, 0, 0))
    M = rot(R)
    w = m.piece(0.0140, 0.004, "stone", "ink", 1800, soft=0.006)
    w.add(poly(o, [(-0.085, 0.0), (0.075, 0.0), (0.100, 0.30), (0.082, 0.62), (0.112, 0.86), (0.060, 1.08), (0.010, 1.34), (-0.040, 1.12), (-0.105, 0.92), (-0.080, 0.60), (-0.108, 0.28)], 0.020, R, 0.006), "#3d4352", "hand_r")
    w.cut(poly(o, [(-0.022, 0.10), (0.020, 0.06), (0.034, 0.38), (0.008, 0.62), (0.036, 0.86), (0.004, 1.12), (-0.030, 0.84), (-0.012, 0.60), (-0.034, 0.36)], 0.2, R, 0.0), 0.003)
    w.paint(lambda P: 0.080 - np.abs(((P - o) @ M)[:, 0]) + 0.014 * np.sin(((P - o) @ M)[:, 1] * 22), "#98a1b0")
    v.add(poly(o, [(-0.022, 0.10), (0.020, 0.06), (0.034, 0.38), (0.008, 0.62), (0.036, 0.86), (0.004, 1.12), (-0.030, 0.84), (-0.012, 0.60), (-0.034, 0.36)], 0.012, R, 0.002), CORE, "hand_r")
    # 繞著他轉的星屑
    m.bone("orbit1", "chest", c.ch + (0, 0.05, 0))
    m.bone("orbit2", "chest", c.ch + (0, -0.20, 0))
    k = m.piece(0.0145, 0.004, "stone", "ink", 1500, soft=0.006)
    for i, (a, rr, y, sz, bn) in enumerate(((0.3, 0.86, 0.34, 0.075, "orbit1"), (1.7, 0.92, 0.10, 0.052, "orbit1"), (3.2, 0.82, 0.46, 0.066, "orbit1"), (4.6, 0.95, 0.20, 0.045, "orbit1"), (0.9, 0.74, -0.52, 0.060, "orbit2"), (3.0, 0.80, -0.40, 0.046, "orbit2"), (5.1, 0.72, -0.62, 0.055, "orbit2"))):
        q = c.ch + (np.cos(a) * rr, y, np.sin(a) * rr)
        k.add(xform(box((0, 0, 0), (sz, sz * 0.8, sz * 0.7), sz * 0.2), rot(tuple(g.uniform(0, 90, 3))), q), shade("#4a5162", g.uniform(0.85, 1.2)), bn, 0.0)
        v.add(ell(q + (0, sz * 0.2, -sz * 0.6), sz * 0.34), CORE, bn)
    return shrink(m, 0.92)


def soul_songstress():
    """亡魂歌姬：出征前夜替他們唱歌的那個人，後來一直沒有停。聽過的人都捨不得對她動手"""
    c = Figure("soul_songstress", 2.42, skin="#c4d6cc", hips=(0.03, 1.20, 0.03), chest=(0.0, 1.66, 0.03), head=(0.03, 2.13, -0.03), look=(-10, 16, 8),
               foot_r=(0.10, -0.10, 14), foot_l=(-0.10, 0.10, -20), shoulder=0.178, bulk=0.76, waist=0.86, floating=True)
    m = c.m
    D, D2, L = "#2c5450", "#1d3936", "#e6e2d0"
    c.arm_to("r", (0.52, 1.72, -0.34), (0.8, -0.9, 0.3), 0.32, 0.31)
    c.arm_to("l", (-0.17, 1.50, -0.27), (0.9, -0.7, 0.4), 0.32, 0.31)
    ghost(c, legs=False, b=0.86, head=False, tris=2200, arms="", smoke=0.62)
    c.torso(D, tris=2200)
    c.body.paint(lambda P: np.maximum(np.abs(P[:, 0] - 0.004) - 0.030 + 0.05 * (P[:, 1] - 1.55), P[:, 2]), L)
    c.neck()
    for s in "rl":
        c.sleeve(s, D, r=(0.062, 0.048, 0.038), tris=700)
        c.wide_sleeve(s, D, 0.050, 0.150, droop=0.30 if s == "r" else 0.22, start=0.10, lining="#7aa79a", trim=(0.10, L), seed=2 if s == "r" else 5)
        c.hand(s, "open", axis=(0, 0.2, -1) if s == "r" else (0, 1, -0.2), palm=(-0.2, 1, 0) if s == "r" else (0, 0, 1), curl=0.42 if s == "r" else 0.22)
    # 長裙：外層裂開，內層往下化成煙
    c.coat_tail(L, y1=0.42, a=(-60, 60), r=(0.128, 0.24), n=6, amp=0.030, sway=(0.03, 0.05), seed=6, hem=tatter(6, 0.18, 3), nu=100, nv=18)
    c.coat_tail(D, y1=0.22, a=(26, 334), r=(0.128, 0.43), n=8, amp=0.055, sway=(-0.06, 0.24), seed=3, hem=tatter(10, 0.26, 8), nu=140, nv=24, lining="#7aa79a", trim=(0.05, L))
    c.collar(D, h=0.10, r=(0.074, 0.092), a=(24, 336), lining=L, trim=(0.25, L))
    b = m.piece(0.0095, 0.004, "metal", "ink", 520)
    b.add(ell(c.ch + (0.006, 0.225, -0.105), (0.024, 0.030, 0.011)), "#c9a24e", "chest")
    b.add(torus(c.wst + (0, -0.02, 0.0), 0.120, 0.009, (3, 0, 4), (0.92, 1, 0.76)), "#c9a24e", "hips")
    c.face(17, wide=0.92, long=1.02, jaw=0.84, chin=(0.74, 0.002), cheek=1.0, hollow=0.15, nose=(0.95, 0.86, 1.0, 0.0, 0.0012), eye="#3f9a8a", eye_w=1.10, eye_x=1.02, tilt=2, lids=(0.66, 0.58), brow="#7f988f", thick=0.72, arch=1.35, mood=-0.8, raise_=(0.3, 0.1), lips="#8a5a62", full=1.12, mouth_w=0.92, smile=(0.2, 0.35), part=1.6, blush=0.35)
    H = "#dfe6da"
    c.hair(H, [
        ([(0.022, 0.150, -0.055), (0.070, 0.105, -0.108), (0.104, 0.020, -0.088), (0.120, -0.075, -0.062)], [0.030, 0.026, 0.018, 0.003]),
        ([(0.015, 0.152, -0.050), (-0.055, 0.115, -0.112), (-0.100, 0.035, -0.092), (-0.108, -0.045, -0.072)], [0.030, 0.027, 0.019, 0.003]),
        ([(0.100, 0.070, 0.02), (0.140, -0.06, 0.04), (0.165, -0.24, 0.09), (0.150, -0.44, 0.10)], [0.046, 0.044, 0.034, 0.004], True),
        ([(0.055, 0.080, 0.110), (0.090, -0.10, 0.17), (0.150, -0.36, 0.25), (0.110, -0.62, 0.34), (0.200, -0.86, 0.44)], [0.070, 0.066, 0.056, 0.040, 0.004], True),
        ([(0.0, 0.090, 0.130), (-0.01, -0.12, 0.20), (0.05, -0.42, 0.31), (-0.03, -0.72, 0.42), (0.06, -0.98, 0.56)], [0.074, 0.072, 0.062, 0.044, 0.004])], tris=4200, wild=0.012)
    k = Head(c, 0.0082, 0.003, "leaf", "ink", 900, soft=0.003)                                      # 乾掉的花環，少了半邊
    f = Head(c, 0.0078, 0.002, "cloth", "ink", 900, soft=0.004)
    ring = lambda a: np.array((np.sin(a) * 0.126, 0.098 + 0.012 * np.cos(a * 3), 0.022 - np.cos(a) * 0.142))
    k.add(tube([ring(a) for a in np.linspace(-0.5, 2.7, 12)], 0.0065, 2), "#4a5a3c")
    for i, a in enumerate(np.linspace(-0.4, 2.6, 7)):
        o = ring(a)
        n = unit(o - (0, 0.05, 0.02))
        for s in (1, -1):
            k.add(ell(o + n * 0.014 + (0.012 * s, 0.014, 0), (0.009, 0.026, 0.005), (20 * s, np.degrees(-a), 34 * s)), "#6d8058")
        if i in (0, 2, 3, 5):
            for j in range(5):
                q = TAU * j / 5 + i
                t = unit(np.cross(n, (0, 1, 0)))
                u_ = np.cross(t, n)
                f.add(ell(o + n * 0.020 + (t * np.cos(q) + u_ * np.sin(q)) * 0.017, (0.013, 0.013, 0.008)), ["#efe3cf", "#c98a8a"][i % 2])
            f.add(ell(o + n * 0.026, 0.009), "#c9a24e")
    # 從掌心飄出去的歌：一條五線譜和幾個音符
    G = c.arm["r"][2] + (0.05, 0.10, -0.10)
    v = m.piece(0.0085, 0.0, "matte", "mana_fallen", 1700, soft=0.01)
    m.bone("orbit1", "chest", c.ch + (0, 0.0, 0))
    base_ = np.array([(0.46, 0.13, -0.50), (0.74, 0.17, -0.18), (0.70, 0.32, 0.20), (0.34, 0.50, 0.50), (-0.24, 0.58, 0.52)]) + c.ch - (0, 0.36, 0)
    for i in range(3):
        v.add(tube(base_ + (0, 0.036 * (i - 1), 0), [0.003, 0.0085, 0.0085, 0.0085, 0.002], 7), CORE, "orbit1")
    P = spline(base_, 7)
    for i, t in enumerate((5, 9, 14, 18, 23)):
        q = P[t] + (0, 0.036 * ((i * 2) % 3 - 1), 0)
        v.add(ell(q, (0.027, 0.020, 0.018), (0, 0, 24)), CORE, "orbit1")
        v.add(cap(q + (0.021, 0.006, 0), q + (0.025, 0.125, 0), 0.0068), CORE, "orbit1")
        if i % 2:
            v.add(tube([q + (0.025, 0.125, 0), q + (0.055, 0.092, 0.0), q + (0.052, 0.058, 0)], [0.010, 0.010, 0.003], 3), CORE, "orbit1")
    return shrink(m, 0.90)


def fallen_warrior():
    """隕落戰士：全軍覆沒之後，只有這個人走回來。左手留在了那裡，斷劍缺的那一半也是——現在都是魂火"""
    c = Figure("fallen_warrior", 2.55, skin="#c08a66", hips=(0.0, 1.22, 0.02), chest=(0.02, 1.71, 0.0), head=(0.03, 2.21, -0.06), look=(6, -4, -3),
               foot_r=(0.19, -0.18, 16), foot_l=(-0.17, 0.12, -28), shoulder=0.232, bulk=1.08)
    m = c.m
    U, U2, C = "#4a4f57", "#6a5a48", "#6e2f2a"
    c.arm_to("r", (0.42, 1.30, -0.24), (0.9, -0.5, 0.6))
    c.arm_to("l", (-0.44, 1.52, -0.34), (0.8, -0.8, 0.5))
    c.legs("#3f3a36", "#4a3526", boot_h=0.36)
    c.torso(U2, tris=2200)
    c.neck()
    c.sleeve("r", U2, r=(0.080, 0.062, 0.050), tris=900)
    p = c.m.piece(0.0165, 0.02, "cloth", "ink", 520, soft=0.004)                                     # 左袖在手肘以上就斷了
    sh, el, wr = c.arm["l"]
    e0 = sh + (el - sh) * 0.72
    p.add(tube([sh + (0.045, 0, 0), sh, e0], [0.076, 0.082, 0.072]), U2, "arm_l")
    for i in range(6):
        a = TAU * i / 6
        d = unit(el - sh)
        t = unit(np.cross(d, (0, 0, 1)))
        q = np.cross(d, t)
        p.add(tube([e0 + (t * np.cos(a) + q * np.sin(a)) * 0.055 - d * 0.03, e0 + (t * np.cos(a) + q * np.sin(a)) * 0.062 + d * (0.05 + 0.03 * (i % 3))], [0.026, 0.004]), U2, "arm_l", 0.01)
    f = m.piece(0.0125, 0.02, "matte", "mana_fallen", 3000, soft=0.03)                              # 魂火凝成的左手
    f.add(tube([sh + (el - sh) * 0.62, el], [0.056, 0.060]), BODY, "arm_l")
    f.add(tube([el, el + (wr - el) * 0.4, wr], [0.060, 0.062, 0.042], 3), BODY, "fore_l", 0.03)
    dv = unit(wr - el)
    nn = unit(np.cross(dv, (0, 1, 0)))
    uu = np.cross(nn, dv)
    f.add(ell(wr + dv * 0.045, (0.044, 0.044, 0.044)), CORE, "hand_l", 0.02)
    for i in range(4):
        a = (i - 1.5) * 0.36
        k = nn * np.sin(a) + dv * np.cos(a)
        f.add(tube([wr + dv * 0.05 + nn * np.sin(a) * 0.05, wr + dv * 0.05 + k * 0.080 + uu * 0.010, wr + dv * 0.05 + k * 0.105 + uu * 0.055], [0.020, 0.017, 0.006], 3), CORE, "hand_l", 0.008)
    f.add(tube([wr + dv * 0.03 + nn * 0.03, wr + dv * 0.05 + nn * 0.075 + uu * 0.03, wr + dv * 0.07 + nn * 0.070 + uu * 0.07], [0.020, 0.016, 0.006], 3), CORE, "hand_l", 0.008)
    for o, l, z, bn in ((el, 0.20, 0.10, "fore_l"), (el + (wr - el) * 0.45, 0.24, 0.12, "fore_l"), (wr, 0.16, 0.07, "hand_l")):
        wisp(f, [o + (0, 0.03, 0.02), o + (-0.03, 0.03 + l * 0.55, 0.04 + z * 0.4), o + (0.01, 0.03 + l, 0.04 + z)], [0.040, 0.027, 0.003], bn, 0.85, 0.03, 0.35)
    # 還穿著的甲：胸甲裂了、只剩右肩
    q = cuirass(c, U, "#8f7a50", (-0.062, 0.060, 0.062), tris=2600, wear=0.8)
    for pts in ([(-0.02, 0.10), (0.05, 0.02), (0.045, -0.07), (0.12, -0.15)], [(-0.11, 0.02), (-0.14, -0.06), (-0.10, -0.13)]):
        q.cut(tube([c.ch + (x, y, -0.150 - 0.012 * (1 - (x / 0.16) ** 2)) for x, y in pts], [0.004, 0.009, 0.007, 0.003][:len(pts)], 4), 0.004)
    g = m.piece(0.0110, 0.0, "matte", "mana_fallen", 420, soft=0.02)
    g.add(ell(c.ch + (-0.060, 0.062, -0.085), (0.092, 0.105, 0.074)), CORE, "chest")
    gorget(c, U, 0.035)
    pauldron(c, "r", 0.124, U, "#8f7a50", 3)
    bracer(c, "r", U, "#8f7a50", 0.056)
    greaves(c, "r", U, "#8f7a50", boot=False, tris=700)
    c.belt(LEATHER, buckle="#a08a58", grow=1.18, w=0.036)
    c.coat_tail("#54483c", y1=0.70, a=(-28, 62), r=(0.155, 0.235), n=4, amp=0.022, hem=tatter(5, 0.12, 6), nu=80, nv=12)
    c.coat_tail("#54483c", y1=0.62, a=(118, 236), r=(0.155, 0.270), n=5, amp=0.030, hem=tatter(6, 0.14, 2), nu=80, nv=12, sway=(0, 0.08))
    t = m.piece(0.0120, 0.006, "matte", "ink", 700)                                                  # 斜背帶與掛著的一串名牌
    t.add(tube([c.ch + (0.18, 0.20, -0.07), c.ch + (0.02, -0.03, -0.170), c.wst + (-0.16, -0.08, -0.07)], [0.019, 0.021, 0.019], 5), LEATHER, "chest")
    n = m.piece(0.0070, 0.001, "metal", "ink", 900)
    for i in range(6):
        a = c.wst + (-0.155 + 0.030 * i, -0.075 - 0.006 * (i % 2), -0.128 - 0.004 * i)
        n.add(cap(a, a + (0.004 * (i % 3 - 1), -0.07 - 0.02 * (i % 2), -0.015), 0.0055), "#8f7a50", "skirt")
        n.add(box(a + (0.004 * (i % 3 - 1), -0.10 - 0.02 * (i % 2), -0.020), (0.016, 0.026, 0.0045), 0.006, (6, 0, 9 * (i % 3 - 1))), "#c3b48c" if i % 2 else "#a3a7ab", "skirt", 0.0)
    c.cape(C, y1=0.36, a=(100, 292), top=0.112, over=(0.275, 0.175), r1=0.44, n=6, amp=0.055, wind=(0.20, 0.44), hem=tatter(8, 0.40, 4), nu=130, nv=26, lining="#43201e", trim=(0.02, "#9a8250"))
    s_ = m.piece(0.0150, 0.02, "fur", "ink", 900, soft=0.01)                                           # 領口的舊毛皮
    s_.add(tube([c.ch + (0.17, 0.245, -0.03), c.ch + (0.10, 0.285, 0.10), c.ch + (-0.06, 0.29, 0.12), c.ch + (-0.19, 0.250, 0.02)], [0.040, 0.062, 0.064, 0.045], 4), "#7a6a56", "chest")
    # 臉：五十歲上下，風霜、斷過的鼻樑、一道從眉毛劃到臉頰的疤
    fp = c.face(23, wide=1.05, long=1.08, jaw=1.16, chin=(1.18, 0.004), cheek=1.12, hollow=0.45, ridge=1.28, fore=0.98, nose=(1.08, 1.16, 1.14, 0.8, -0.0034), eye="#5a7f78", eye_w=0.94, eye_x=0.98, tilt=-3, lids=(0.72, 0.60), bags=0.9, brow="#4a4038", thick=1.35, arch=0.7, mood=0.55, raise_=(0.0, -0.25), lips="#9a6152", full=0.72, mouth_w=1.06, smile=(-0.5, -0.15), age=0.85, stubble="#4a443e", blush=0.9, ears=1.05)
    sc = Head(c, 0.0030, 0.001, "skin", "ink", 520, param=0.9)
    P = fp.lay([(-0.050, 0.046, 0), (-0.047, 0.026, 0), (-0.056, -0.022, 0), (-0.050, -0.052, 0), (-0.040, -0.074, 0)], -0.0002, 5)
    sc.add(tube(P, np.interp(np.linspace(0, 1, len(P)), [0, 0.3, 0.7, 1], [0.0008, 0.0026, 0.0024, 0.0008])), "#d8a48c")
    H1, H2 = "#4a433e", "#a8a49a"
    c.hair(H1, swept((-0.075, -0.04, 0.0, 0.04, 0.075), 0.135, 0.020, 0.030) + [
        ([(0.085, 0.080, 0.02), (0.112, 0.01, 0.06), (0.080, -0.06, 0.115)], [0.040, 0.034, 0.012], True),
        ([(0.0, 0.10, 0.11), (0.0, 0.00, 0.160), (0.01, -0.09, 0.165)], [0.060, 0.050, 0.020]),
        ([(0.01, -0.06, 0.150), (0.05, -0.20, 0.190), (0.02, -0.36, 0.180)], [0.034, 0.034, 0.004])], tris=2600)
    w = Head(c, 0.0095, 0.006, "fur", "ink", 900, soft=0.003)                                          # 白掉的那一綹與鬢角
    w.add(tube([(-0.045, 0.158, -0.060), (-0.075, 0.150, 0.010), (-0.080, 0.085, 0.085), (-0.055, -0.02, 0.135)], [0.009, 0.016, 0.018, 0.006], 5), H2)
    w.add(tube([(0.108, 0.030, -0.010), (0.114, -0.040, -0.008), (0.104, -0.080, -0.022)], [0.010, 0.009, 0.003], 4), "#6b645b", None, True)
    w.add(torus((0.010, -0.070, 0.158), 0.034, 0.009, (24, 0, 0)), LEATHER)
    # 斷劍：前半截是鋼，後半截是魂火
    c.hand("r", "grip", axis=(0.12, 1, 0.22), palm=(-1, 0, 0), col=LEATHER)
    G = c.grip["r"]
    d = -unit((-0.10, 0.62, 0.52))
    o = hilt(m, "hand_r", G, d, (1, 0, 0), 0.24, 0.135, "#8f7a50", LEATHER, 0.03, 0.020)
    b, M = blade(m, "hand_r", o, d, 0.46, 0.058, (1, 0, 0), STEEL, broken=0.055, tris=520)
    x = m.piece(0.0095, 0.0, "matte", "mana_fallen", 700, soft=0.02)
    x.add(poly(o + d * 0.42, [(-0.050, 0.0), (0.050, 0.05), (0.054, 0.34), (0.0, 0.50), (-0.048, 0.30)], 0.0095, turn(d, (1, 0, 0)), 0.003), CORE, "hand_r")
    return m


# ---------------------------------------------------------------- 裝置

def lost_crystal():
    """遺落水晶：從一頂沒人來領的頭盔裡長出來的。每過一天，裡面就多一點聲音"""
    m = obj("lost_crystal", 1.30)
    g = np.random.default_rng(5)
    r = m.piece(0.0185, 0.012, "stone", "ink", 1300, soft=0.006)
    for x, z, k in ((0.0, 0.02, 1.7), (0.26, 0.10, 0.9), (-0.25, 0.12, 1.0), (0.12, -0.24, 0.8), (-0.16, -0.20, 0.7)):
        r.add(box((x, 0.055 * k, z), (0.115 * k, 0.050 * k, 0.095 * k), 0.018, tuple(g.uniform(-10, 10, 3) * (1, 4, 1))), shade("#6e6a66", g.uniform(0.86, 1.12)), "body", 0.0)
    o, M = np.array((0.02, 0.36, -0.02)), rot((-6, 12, 13))
    h = m.piece(0.0120, 0.010, "metal", "ink", 2300, soft=0.004)                                   # 破頂的頭盔
    h.add(xform(lathe((0, 0, 0), [(0.205, -0.21), (0.222, -0.04), (0.218, 0.05), (0.172, 0.165), (0.0, 0.225)], 1.0, 1.10, r=0.005), M, o), IRON, "body")
    h.cut(xform(lathe((0, 0, 0), [(0.186, -0.40), (0.202, -0.02), (0.196, 0.05), (0.150, 0.150), (0.0, 0.200)], 1.0, 1.10), M, o), 0.004)
    h.cut(xform(box((0, 0.010, -0.23), (0.150, 0.026, 0.10), 0.008), M, o), 0.004)
    h.cut(xform(box((0.012, -0.12, -0.23), (0.018, 0.12, 0.10), 0.004), M, o), 0.004)
    h.cut(xform(poly((0, 0.10, 0), [(-0.13, 0.02), (-0.06, -0.02), (-0.04, -0.07), (0.03, 0.01), (0.09, -0.04), (0.13, 0.05), (0.11, 0.30), (-0.13, 0.30)], 0.5, None, 0.002), M, o), 0.004)
    h.paint(lambda P: np.maximum(np.abs(((P - o) @ M)[:, 0]) - 0.020, ((P - o) @ M)[:, 2]), BRASS)
    rust(h, o + (0.1, -0.05, -0.2), 1.0, 4, r=0.16)
    m.bone("orbit1", "body", (0, 0.95, 0))
    c = m.piece(0.0125, 0.0, "gloss", "mana_fallen", 2100, soft=0.004)
    for x, z, L, w, a, b in ((0.02, 0.0, 0.70, 0.115, 3, -4), (0.13, 0.03, 0.42, 0.070, -6, -30), (-0.12, 0.02, 0.50, 0.080, 4, 25), (0.04, -0.12, 0.34, 0.058, -26, -10), (-0.05, 0.13, 0.36, 0.062, 22, 9)):
        q = np.array((x, 0.38, z))
        R = rot((a, 20 * x, b))
        c.add(xform(lathe((0, 0, 0), [(w * 0.62, 0.0), (w, L * 0.30), (w * 0.86, L * 0.72), (0.0, L)], 1.0, 0.9, r=0.0), R, q), (0.80, 0.10, 0.45), "body", 0.0)
        c.cut(xform(box((w * 0.92, L * 0.5, 0), (w * 0.28, L, w * 2), 0.0, (0, 0, 3)), R, q), 0.0)
        c.cut(xform(box((-w * 0.92, L * 0.5, 0), (w * 0.25, L, w * 2), 0.0, (0, 40, -4)), R, q), 0.0)
        c.cut(xform(box((0, L * 0.5, -w * 0.88), (w * 2, L, w * 0.26), 0.0, (2, 18, 0)), R, q), 0.0)
    e = m.piece(0.0085, 0.002, "glow", "star", 200, param=0.5)
    e.add(ell((0.0, 0.66, -0.03), (0.026, 0.070, 0.026)), "#f4fff2", "body")
    s_ = m.piece(0.0100, 0.0, "gloss", "mana_fallen", 420)
    for i, (a, rr, y) in enumerate(((0.5, 0.33, 0.92), (2.4, 0.28, 1.16), (4.3, 0.36, 0.78))):
        q = np.array((np.cos(a) * rr, y, np.sin(a) * rr))
        s_.add(tube([q + (0, -0.055, 0), q, q + (0.01, 0.075, 0)], [0.003, 0.026, 0.003], 2), CORE, "orbit1")
    b = m.piece(0.0110, 0.0, "matte", "ink", 300)
    b.add(tube([o + (0.20, -0.18, -0.06), (0.33, 0.12, -0.18), (0.36, 0.06, -0.32), (0.26, 0.055, -0.38)], [0.014, 0.014, 0.014, 0.012], 5), LEATHER, "body")
    return m


def silver_spear():
    """不屈銀槍：插在最後一個陣地上。整支軍團都倒下了，它沒有"""
    m = obj("silver_spear", 1.95)
    r = m.piece(0.0185, 0.014, "stone", "ink", 1600, soft=0.006)
    g = np.random.default_rng(9)
    for x, z, k in ((0.0, 0.0, 2.0), (0.24, 0.12, 1.2), (-0.24, 0.10, 1.1), (0.14, -0.22, 1.0), (-0.16, -0.20, 1.1), (0.34, -0.10, 0.6)):
        r.add(box((x, 0.055 * k, z), (0.100 * k, 0.055 * k, 0.090 * k), 0.02, tuple(g.uniform(-13, 13, 3) * (1, 4, 1))), shade("#6e6a66", g.uniform(0.84, 1.12)), "body", 0.006)
    d = unit((0.075, 1.0, 0.05))
    o = np.array((0.0, 0.10, 0.0))
    R = turn(d)
    w = m.piece(0.0105, 0.002, "metal", "ink", 1300)
    w.add(tube([o, o + d * 1.30], [0.021, 0.019]), "#c4ccd6", "body")
    for t in (0.30, 0.78, 1.18):
        w.add(torus(o + d * t, 0.022, 0.008, R), BRASS, "body")
    l = m.piece(0.0105, 0.002, "matte", "ink", 500)
    l.add(tube([o + d * 0.52, o + d * 0.72], [0.026, 0.026]), "#6e2f2a", "body")
    h = m.piece(0.0100, 0.002, "metal", "ink", 1500)
    h.add(poly(o + d * 1.30, [(-0.022, 0.0), (0.022, 0.0), (0.050, 0.07), (0.082, 0.17), (0.050, 0.34), (0.0, 0.52), (-0.050, 0.34), (-0.082, 0.17), (-0.050, 0.07)], 0.015, R, 0.004), "#dfe6ee", "body")
    M = rot(R)
    q0 = o + d * 1.30
    h.cut(poly(q0, [(-0.007, 0.12), (0.007, 0.12), (0.005, 0.38), (-0.005, 0.38)], 0.05, R, 0.0), 0.001)
    for s in (1, -1):                                                                                # 槍翼
        h.add(tube([q0 + M @ np.array((0.015 * s, 0.025, 0)), q0 + M @ np.array((0.105 * s, 0.045, 0)), q0 + M @ np.array((0.150 * s, 0.120 - 0.02 * (s > 0), 0))], [0.017, 0.013, 0.003], 4), "#c4ccd6", "body", 0.004)
    f = m.piece(0.0085, 0.0, "matte", "mana_fallen", 700, soft=0.02)
    f.add(poly(q0, [(-0.006, 0.12), (0.006, 0.12), (0.004, 0.37), (-0.004, 0.37)], 0.018, R, 0.0), CORE, "body")
    for a, l_ in ((0.4, 0.30), (2.5, 0.24), (4.4, 0.34)):                                             # 從裂開的石縫裡冒出來的火
        q = np.array((np.cos(a) * 0.15, 0.16, np.sin(a) * 0.13))
        f.add(tube([q, q + (0.02, l_ * 0.5, 0.01), q + (-0.01, l_, 0.02)], [0.024, 0.018, 0.002], 4), THIN, "body")
    m.bone("tail1", "body", o + d * 1.22)
    m.bone("tail2", "tail1", o + d * 1.22 + (0.22, -0.10, 0.12))
    c = Figure.__new__(Figure)
    c.m = m
    c.ribbon([o + d * 1.22, o + d * 1.22 + (0.13, -0.02, 0.05), o + d * 1.22 + (0.26, -0.11, 0.12), o + d * 1.22 + (0.42, -0.10, 0.20), o + d * 1.22 + (0.55, -0.20, 0.26)], 0.11, BLOOD, ("tail1", "tail2", 0, 1) if False else "tail1", n=5, amp=0.02, taper=0.55)
    c.ribbon([o + d * 1.21, o + d * 1.21 + (0.09, -0.12, -0.02), o + d * 1.21 + (0.13, -0.30, 0.03), o + d * 1.21 + (0.22, -0.44, 0.02)], 0.085, shade(BLOOD, 0.85), "tail1", n=4, amp=0.02, taper=0.5)
    return m


def rally_horn():
    """集結號角：吹的人早就沒有嘴唇了，但聽的人都還記得這個調子"""
    m = obj("rally_horn", 1.25)
    stand(m, "#5b4030", 0.27, 0.12, BRASS)
    w = m.piece(0.0125, 0.004, "wood", "ink", 900)
    w.add(tube([(0, 0.10, 0), (0.01, 0.46, 0.02)], [0.036, 0.026]), "#5b4030", "body")
    for s in (1, -1):
        w.add(tube([(0.01, 0.42, 0.02), (0.13 * s, 0.50, 0.02), (0.19 * s, 0.62 + 0.02 * s, 0.02)], [0.026, 0.022, 0.018], 4), "#5b4030", "body", 0.01)
    P = spline([(-0.52, 0.98, 0.03), (-0.36, 0.80, 0.03), (-0.14, 0.68, 0.0), (0.12, 0.68, -0.03), (0.34, 0.82, -0.07), (0.47, 1.05, -0.12)], 6)
    t = np.linspace(0, 1, len(P))
    R = np.interp(t, [0, 0.10, 0.45, 0.8, 1.0], [0.016, 0.022, 0.058, 0.102, 0.142])
    h = m.piece(0.0130, 0.004, "gloss", "ink", 2600, soft=0.004)
    h.add(tube(P, R, 2), "#d8c8a2", "body")
    d = unit(P[-1] - P[-3])
    h.cut(tube([P[-5], P[-1], P[-1] + d * 0.2], [0.060, 0.120, 0.150], 3), 0.004)
    h.paint(lambda Q: 0.30 - (Q[:, 0] + 0.62), "#8d7350", 0.10)
    b = m.piece(0.0115, 0.003, "metal", "ink", 1500)
    for i in (6, 14, 22):
        dd = unit(P[i + 1] - P[i - 1])
        b.add(lathe(P[i], [(R[i] + 0.006, -0.018), (R[i] + 0.012, 0.0), (R[i] + 0.006, 0.018), (R[i] - 0.008, 0.0)], 1, 1, turn(dd), r=0.004), BRASS, "body")
    b.add(torus(P[-1] - d * 0.008, 0.138, 0.014, turn(d)), BRASS, "body")
    b.add(tube([P[0] - unit(P[1] - P[0]) * 0.045, P[0]], [0.026, 0.016]), BRASS, "body")
    b.cut(tube([P[-1] + d * 0.0, P[-1] + d * 0.2], [0.116, 0.150]), 0.003)
    c = m.piece(0.0095, 0.0, "matte", "ink", 500)                                                    # 掛繩
    c.add(tube([P[6], P[6] + (0.03, -0.24, -0.09), (0.02, 0.36, -0.15), P[22] + (-0.05, -0.22, -0.10), P[22]], 0.0095, 7), "#6e2f2a", "body")
    k = Figure.__new__(Figure)
    k.m = m
    m.bone("tail1", "body", (0.02, 0.40, -0.14))
    k.ribbon([(0.02, 0.38, -0.15), (0.03, 0.26, -0.17), (0.0, 0.12, -0.20)], 0.12, TEAL, "tail1", n=3, amp=0.012, taper=0.8)
    f = m.piece(0.0110, 0.0, "matte", "mana_fallen", 1300, soft=0.03)                                # 號角裡傳出來的不是聲音，是人影
    m.bone("tail2", "body", P[-1])
    f.add(ell(P[-1] - d * 0.03, (0.105, 0.105, 0.05), turn(d)), CORE, "body")
    for i, (x, l_) in enumerate(((0.0, 0.36), (0.09, 0.26), (-0.08, 0.28))):
        q = P[-1] + np.array((x, 0, 0.03 * i))
        f.add(tube([q, q + d * l_ * 0.5 + (0.03, 0.02, 0), q + d * l_ + (-0.03 + 0.05 * i, 0.06, 0.05)], [0.060, 0.042, 0.003], 4), THIN, "tail2", 0.03)
    return m


# ---------------------------------------------------------------- 標記與插圖道具

def pl_flaw():
    """破綻：盔甲上綻開的一道裂痕（面向 -Z，中心在原點）"""
    m = obj("pl_flaw", 1.0, True)
    k = m.piece(0.0140, 0.0, "matte", "ink", 420)
    f = m.piece(0.0120, 0.0, "matte", "mana_fallen", 900, soft=0.01)
    arms = [[(0.02, 0.06), (0.10, 0.26), (0.03, 0.38), (0.12, 0.62)], [(0.04, 0.0), (0.24, 0.05), (0.30, -0.06), (0.50, 0.02)], [(0.0, -0.05), (-0.03, -0.26), (0.07, -0.36), (0.0, -0.64)],
            [(-0.05, 0.02), (-0.22, 0.12), (-0.28, 0.04), (-0.46, 0.18)], [(-0.04, -0.03), (-0.17, -0.16), (-0.31, -0.18)], [(0.05, -0.04), (0.19, -0.20), (0.27, -0.33)], [(0.02, 0.05), (-0.10, 0.22), (-0.13, 0.36)]]
    for a in arms:
        n = len(a)
        rr = np.linspace(0.062, 0.004, n)
        k.add(tube([(x, y, 0.035) for x, y in a], rr + 0.024, 1), INKY, "body")
        f.add(tube([(x, y, 0.0) for x, y in a], rr, 1), CORE, "body")
    f.add(ell((0, 0, -0.01), (0.090, 0.105, 0.045)), CORE, "body", 0.02)
    for x, y, a in ((0.20, 0.36, 30), (-0.33, -0.33, 70), (0.42, -0.24, 10), (-0.27, 0.40, 50)):      # 崩出去的碎片
        k.add(box((x, y, -0.03), (0.038, 0.028, 0.012), 0.004, (20, 10, a)), IRON2, "body")
    return m


def _sword(m, o, d, L=0.9, hint=(1, 0, 0), col=BRASS, broken=None, bone="body", w=0.050, res=0.0085):
    e = hilt(m, bone, o, d, hint, 0.24, 0.14, col)
    blade(m, bone, e, d, L, w, hint, STEEL, broken=broken, tris=520, res=res)
    return e


def pl_banner_war():
    """軍旗：破了三個洞，旗杆上綁滿了名牌"""
    m = obj("pl_banner_war", 2.5, True)
    w = m.piece(0.0140, 0.0, "wood", "ink", 700)
    w.add(tube([(0, 0, 0), (0.05, 2.30, 0.02)], [0.030, 0.023]), "#5b4030", "body")
    w.add(cap((-0.02, 2.12, 0.02), (0.92, 2.17, 0.10), 0.019), "#5b4030", "body")
    t = m.piece(0.0110, 0.0, "metal", "ink", 800)
    t.add(poly((0.05, 2.30, 0.02), [(-0.02, 0.0), (0.02, 0.0), (0.075, 0.12), (0.0, 0.34), (-0.075, 0.12)], 0.013, None, 0.004), STEEL, "body")
    t.add(ell((0.05, 2.29, 0.02), 0.036), BRASS, "body")
    t.add(ell((0.93, 2.17, 0.10), 0.030), BRASS, "body")
    hem = tatter(6, 0.34, 5)

    def fn(U, V):
        w_ = folds(U, 4, 3)
        return np.stack([0.07 + 0.82 * U + 0.05 * V * np.sin(V * 3), 2.12 + 0.045 * U - V * (1.22 - hem(U)), 0.02 + 0.08 * U + 0.075 * w_ * V + 0.16 * V * V * (0.4 + U)], -1), w_ * V ** 0.6
    cloth(m, fn, TEAL, shade(TEAL, 0.7), 110, 40, bone="body", th=0.012)
    e = m.piece(0.0100, 0.0, "matte", "ink", 900)                                                    # 旗上的徽：一頂沒有臉的頭盔
    z = lambda y: -0.035 + 0.02 * (2.1 - y)
    e.add(poly((0.46, 1.62, z(1.6)), [(-0.150, 0.06), (-0.125, 0.19), (-0.06, 0.27), (0.02, 0.29), (0.09, 0.25), (0.140, 0.16), (0.155, 0.04), (0.145, -0.17), (0.05, -0.27), (-0.03, -0.26), (-0.140, -0.18)], 0.030, (0, 4, 0), 0.006), "#d8c998", "body")
    e.cut(poly((0.46, 1.62, z(1.6)), [(-0.115, 0.035), (0.110, 0.060), (0.112, 0.005), (0.020, -0.005), (0.018, -0.215), (-0.014, -0.215), (-0.018, -0.008), (-0.115, -0.020)], 0.2, (0, 4, 0), 0.0), 0.002)
    return m


def pl_cuirass():
    """架在十字木架上的胸甲：一層又一層補上去的"""
    m = obj("pl_cuirass", 1.55)
    stand(m, "#5b4030", 0.30, 0.10, IRON)
    w = m.piece(0.0140, 0.0, "wood", "ink", 500)
    w.add(cap((0, 0.08, 0), (0, 1.52, 0), 0.030), "#5b4030", "body")
    w.add(cap((-0.34, 1.20, 0), (0.34, 1.22, 0), 0.024), "#5b4030", "body")
    p = m.piece(0.0140, 0.020, "metal", "ink", 3000, soft=0.004)
    C = np.array((0, 1.02, 0.0))
    p.add(ell(C, (0.270, 0.290, 0.200)), IRON, "body")
    p.add(ell(C + (0, -0.26, 0), (0.205, 0.180, 0.158)), IRON, "body", 0.06)
    p.cut(ell(C + (0, 0.315, 0), (0.140, 0.120, 0.150)), 0.010)
    for s in (1, -1):
        p.cut(ell(C + (0.260 * s, 0.08, 0), (0.090, 0.150, 0.110)), 0.010)
    p.cut(box(C + (0, -0.50, 0), (0.4, 0.14, 0.4), 0.0), 0.006)
    p.cut(ell(C + (0, -0.02, 0.0), (0.235, 0.262, 0.165)), 0.0)
    p.paint(lambda P: np.abs(np.hypot((P[:, 0] - C[0]) / 1.05, P[:, 1] - C[1] - 0.33) - 0.165) - 0.012, BRASS)
    rust(p, C + (0.1, -0.1, -0.2), 0.8, 3, r=0.22)
    q = m.piece(0.0120, 0.006, "metal", "ink", 2300, soft=0.003)                                      # 補上去的甲片
    for x, y, a, k, col in ((0.10, 0.02, -8, 1.0, "#8b7a52"), (-0.09, -0.10, 12, 0.9, STEEL), (0.05, -0.23, -4, 0.8, IRON2)):
        z = -0.198 * np.sqrt(max(0.05, 1 - (x / 0.28) ** 2 - (min(0, y + 0.02) / 0.42) ** 2)) - 0.004
        q.add(poly(C + (x, y, z), [(-0.10 * k, 0.07 * k), (0.09 * k, 0.085 * k), (0.105 * k, -0.05 * k), (0.02 * k, -0.095 * k), (-0.09 * k, -0.06 * k)], 0.012, (0, -x * 150, a), 0.006), col, "body", 0.0)
        for dx, dy in ((-0.078, 0.048), (0.072, 0.060), (0.080, -0.036), (-0.070, -0.040)):
            q.add(ell(C + (x + dx * k, y + dy * k, z - 0.013 + abs(dx) * 0.10), 0.011), BRASS, "body")
    for i in range(3):                                                                               # 兩側的肩甲
        for s in (1, -1):
            q.add(ell(C + ((0.30 + 0.035 * i) * s, 0.20 - 0.085 * i, 0), (0.125 - 0.012 * i, 0.060, 0.135 - 0.012 * i), (0, 0, -34 * s)), shade(IRON, 0.92 + 0.08 * i), "body", 0.0)
    f = m.piece(0.0120, 0.0, "matte", "mana_fallen", 1300, soft=0.03)
    for x, h in ((0.0, 0.42), (0.10, 0.28), (-0.10, 0.32)):
        f.add(tube([C + (x * 0.6, 0.15, 0), C + (x, 0.26 + h * 0.4, 0.02), C + (x * 1.1 + 0.03, 0.24 + h, 0.06)], [0.080, 0.056, 0.003], 4), THIN, "body", 0.04)
    f.add(ell(C + (0, -0.02, 0.0), (0.215, 0.235, 0.140)), BODY, "body")
    return m


def pl_scythe():
    """收割用的長鐮：刃是魂火"""
    m = obj("pl_scythe", 2.1, True)
    w = m.piece(0.0130, 0.004, "wood", "ink", 900)
    w.add(tube([(-0.10, 0.0, 0), (0.06, 0.7, 0), (-0.04, 1.4, 0), (0.04, 1.95, 0)], [0.024, 0.029, 0.026, 0.030], 6), "#4a3a30", "body")
    w.add(tube([(0.04, 0.80, 0), (-0.02, 0.86, -0.18)], [0.020, 0.024]), "#4a3a30", "body")
    t = m.piece(0.0110, 0.0, "metal", "ink", 700)
    t.add(tube([(0.05, 1.80, 0), (0.04, 2.02, 0)], [0.044, 0.038]), IRON2, "body")
    t.add(poly((0, 0, 0), [(0.0, 1.98), (0.02, 1.84), (-0.26, 1.90), (-0.50, 1.80), (-0.52, 1.88), (-0.26, 2.00)], 0.020, None, 0.004), IRON2, "body")
    f = m.piece(0.0120, 0.0, "matte", "mana_fallen", 1500, soft=0.02)
    f.add(poly((0, 0, 0), [(-0.02, 2.00), (0.0, 1.84), (-0.28, 1.88), (-0.55, 1.76), (-0.80, 1.52), (-0.98, 1.16), (-0.94, 1.50), (-0.78, 1.80), (-0.54, 1.99), (-0.26, 2.07)], 0.013, None, 0.003), CORE, "body")
    for x, y in ((-0.40, 2.02), (-0.70, 1.86), (-0.90, 1.58)):
        f.add(tube([(x, y, 0), (x - 0.02, y + 0.12, 0.03), (x + 0.08, y + 0.26, 0.05)], [0.044, 0.030, 0.002], 4), THIN, "body", 0.02)
    return m


def pl_dagger():
    """從影子裡伸出來的手，握著一把短劍"""
    m = obj("pl_dagger", 1.35)
    p = m.piece(0.0165, 0.05, "matte", "mana_fallen", 2600, soft=0.05)
    p.add(ell((0, 0.02, 0), (0.46, 0.045, 0.34)), SMOKE, "body")
    p.add(tube([(0.10, 0.0, 0.05), (0.13, 0.26, 0.03), (0.02, 0.55, 0.0)], [0.170, 0.105, 0.070], 4), (0.75, 0.6, 0.2), "body", 0.10)
    for x, z, h in ((0.30, 0.05, 0.30), (-0.26, 0.08, 0.36), (-0.05, 0.22, 0.24), (0.18, -0.20, 0.20)):
        p.add(tube([(x, 0.02, z), (x + 0.04, h * 0.5, z), (x - 0.02, h, z + 0.04)], [0.070, 0.044, 0.003], 4), SMOKE, "body", 0.05)
    o = np.array((0.0, 0.64, -0.01))
    d = unit((-0.26, 1.0, -0.12))
    f = m.piece(0.0120, 0.012, "matte", "mana_fallen", 1500, soft=0.02)
    f.add(ell(o + (0.02, 0.0, 0.03), (0.085, 0.080, 0.062), (0, 0, 14)), BODY, "body")
    M = rot(turn(d))
    for i in range(4):
        q = o + M @ np.array((0, -0.055 + 0.036 * i, 0))
        f.add(tube([q + M @ np.array((0.068, 0, 0.010)), q + M @ np.array((0.034, 0.002, -0.052)), q + M @ np.array((-0.030, 0.002, -0.050)), q + M @ np.array((-0.045, 0, -0.012))], [0.022, 0.021, 0.019, 0.015], 4), CORE, "body", 0.004)
    f.add(tube([o + M @ np.array((0.05, 0.02, 0.03)), o + M @ np.array((-0.03, 0.085, 0.015)), o + M @ np.array((-0.045, 0.092, -0.035))], [0.026, 0.022, 0.016], 4), CORE, "body", 0.006)
    _sword(m, o, d, 0.62, (0.95, 0.2, -0.25), "#8f98a6", w=0.078)
    return m


def pl_dusk():
    """黃昏：戰場盡頭的半輪落日，和一排沒有人來拔的劍"""
    m = obj("pl_dusk", 1.7)
    s = m.piece(0.0220, 0.0, "matte", "mana_fire", 2600, soft=0.03)
    s.add(ell((0, 0.10, 0.85), (0.86, 0.86, 0.07)), (0.62, 0.30, 0.25), "body")
    s.cut(box((0, -0.5, 0.85), (2, 0.5, 1), 0.0), 0.0)
    for y, x in ((0.30, 0.04), (0.52, -0.05), (0.72, 0.03)):                                          # 橫過太陽的雲
        s.cut(poly((x, y, 0.85), [(-0.95, 0.0), (-0.3, 0.020), (0.4, 0.010), (0.95, 0.024), (0.5, -0.012), (-0.2, -0.004)], 0.4, None, 0.006), 0.0)
    g = np.random.default_rng(14)
    r = m.piece(0.0200, 0.03, "stone", "ink", 1500, soft=0.01)
    for x, z, w, h in ((0.0, 0.25, 0.62, 0.13), (-0.70, 0.35, 0.50, 0.10), (0.72, 0.30, 0.52, 0.12), (0.25, -0.15, 0.40, 0.07)):
        r.add(ell((x, 0.0, z), (w, h, 0.34)), shade("#5a5148", g.uniform(0.9, 1.1)), "body")
    for x, z, y, tx, k, b in ((-0.02, -0.05, 0.98, 0.05, 1.0, None), (-0.52, 0.16, 0.80, -0.16, 0.86, None), (0.54, 0.12, 0.74, 0.22, 0.84, None), (-0.98, 0.34, 0.60, 0.10, 0.70, None), (1.02, 0.36, 0.58, -0.09, 0.70, None)):
        d = -unit((tx, 1.0, 0.05))
        _sword(m, np.array((x + tx * y, y, z)), d, 0.72 * k, (1, 0.1, 0.25), [BRASS, IRON2][int(abs(x) * 10) % 2])
    h = m.piece(0.0130, 0.008, "metal", "ink", 900, soft=0.004)                                       # 掛在劍柄上的頭盔
    o = np.array((0.05, 1.05, -0.05))
    M = rot((8, 20, -12))
    h.add(xform(lathe((0, 0, 0), [(0.128, -0.13), (0.140, -0.02), (0.128, 0.05), (0.0, 0.140)], 1.0, 1.1, r=0.004), M, o), IRON, "body")
    h.cut(xform(lathe((0, 0, 0), [(0.114, -0.3), (0.124, -0.01), (0.110, 0.04), (0.0, 0.120)], 1.0, 1.1), M, o), 0.004)
    h.cut(xform(box((0, 0.0, -0.15), (0.095, 0.018, 0.07), 0.005), M, o), 0.003)
    h.cut(xform(box((0, -0.09, -0.15), (0.013, 0.09, 0.07), 0.003), M, o), 0.003)
    return m


def pl_oath():
    """眾志成城：許多隻手把劍尖交到同一點上"""
    m = obj("pl_oath", 1.9, True)
    T = np.array((0.0, 1.30, 0.0))
    f = m.piece(0.0175, 0.02, "matte", "mana_fallen", 4200, soft=0.03)
    g = m.piece(0.0160, 0.006, "metal", "ink", 1800, soft=0.004)
    for i in range(6):
        a = TAU * i / 6 + 0.28
        k = (1.0, 0.92, 1.06, 0.96, 1.03, 0.90)[i]
        u_ = np.array((np.cos(a), 0, np.sin(a)))
        o = u_ * 0.92 * k + (0, 0.62 + 0.07 * ((i * 2) % 3 - 1), 0)
        d = unit(T - o)
        L = np.linalg.norm(T - o) - 0.13
        _sword(m, o, d, L + 0.01 * i, np.cross(d, (0, 1, 0)), [BRASS, IRON2, "#8f98a6"][i % 3], w=0.044, res=0.0135)
        e = o + u_ * 0.36 + (0, -0.34, 0)
        f.add(tube([o - d * 0.02, o + u_ * 0.16 + (0, -0.12, 0), e], [0.052, 0.054, 0.080], 4), THIN, "body", 0.02)
        f.add(ell(o, (0.064, 0.064, 0.064)), CORE, "body", 0.02)
        g.add(tube([o + u_ * 0.10 + (0, -0.07, 0), o + u_ * 0.27 + (0, -0.23, 0)], [0.070, 0.086]), [IRON, "#8b7a52", IRON2][i % 3], "body")
        g.add(torus(o + u_ * 0.10 + (0, -0.07, 0), 0.068, 0.012, turn(unit(u_ + (0, -0.9, 0)))), BRASS, "body")
    s = m.piece(0.0120, 0.0, "glow", "star", 520, param=0.5)
    for i in range(6):
        a = TAU * i / 6
        r_ = 0.24 if i % 2 == 0 else 0.13
        s.add(tube([T + (0, 0.02, 0), T + (np.cos(a) * r_, 0.02 + np.sin(a) * r_, 0)], [0.036, 0.003]), "#f4fff2", "body", 0.01)
    f.add(tube([T + (0, 0.05, 0), T + (0.03, 0.26, 0), T + (-0.02, 0.56, 0)], [0.090, 0.060, 0.003], 4), CORE, "body")
    return m


# ---------------------------------------------------------------- 場地

def t_fallen_a():
    """插在碎石裡的劍，柄上掛著頭盔，旁邊半面盾"""
    m = obj("t_fallen_a", 1.05)
    g = np.random.default_rng(31)
    r = m.piece(0.0240, 0.012, "stone", "ink", 1100, soft=0.008)
    for i in range(7):
        a = TAU * i / 7
        k = g.uniform(0.7, 1.4)
        r.add(box((np.cos(a) * 0.25, 0.04 * k, np.sin(a) * 0.24), (0.085 * k, 0.050 * k, 0.070 * k), 0.014, tuple(g.uniform(-18, 18, 3) * (1, 5, 1))), shade("#5f5c5a", g.uniform(0.8, 1.15)), "body", 0.0)
    r.add(ell((0, 0.0, 0), (0.26, 0.10, 0.25)), "#4b4744", "body", 0.03)
    o = np.array((0.05, 0.80, 0.02))
    _sword(m, o, -unit((0.10, 1.0, 0.05)), 0.62, (1, 0, 0.3), BRASS)
    h = m.piece(0.0150, 0.008, "metal", "ink", 800, soft=0.004)
    q, M = o + np.array((0.02, 0.10, 0)), rot((10, 26, -16))
    h.add(xform(lathe((0, 0, 0), [(0.120, -0.13), (0.132, -0.02), (0.120, 0.05), (0.0, 0.135)], 1.0, 1.1, r=0.004), M, q), IRON, "body")
    h.cut(xform(lathe((0, 0, 0), [(0.104, -0.3), (0.114, -0.01), (0.100, 0.04), (0.0, 0.112)], 1.0, 1.1), M, q), 0.004)
    h.cut(xform(box((0, 0.0, -0.14), (0.090, 0.018, 0.07), 0.005), M, q), 0.003)
    rust(h, q, 1.0, 2, r=0.14)
    s = m.piece(0.0165, 0.004, "wood", "ink", 700)
    R = (-58, 32, 12)
    s.add(poly((-0.24, 0.17, -0.20), [(-0.22, 0.20), (0.05, 0.24), (0.02, 0.10), (0.12, 0.02), (0.05, -0.08), (0.10, -0.20), (-0.10, -0.24), (-0.24, -0.08)], 0.018, R, 0.006), TEAL, "body")
    h.add(ell((-0.23, 0.195, -0.215), (0.060, 0.060, 0.045), R), IRON, "body")
    return m


def t_fallen_b():
    """歪掉的墓碑，碑前一朵不肯熄的魂火"""
    m = obj("t_fallen_b", 0.95)
    g = np.random.default_rng(17)
    s = m.piece(0.0210, 0.010, "stone", "ink", 1300, soft=0.006)
    R = (7, 8, -9)
    s.add(poly((0.02, 0.36, 0.10), [(-0.19, -0.40), (0.19, -0.40), (0.195, 0.22), (0.13, 0.35), (0.02, 0.40), (-0.06, 0.31), (-0.10, 0.36), (-0.19, 0.20)], 0.058, R, 0.012), "#77736e", "body")
    s.cut(poly((0.02, 0.44, 0.04), [(-0.100, 0.03), (-0.080, 0.12), (-0.03, 0.165), (0.03, 0.165), (0.085, 0.11), (0.100, 0.02), (0.092, -0.11), (0.03, -0.165), (-0.03, -0.165), (-0.092, -0.11)], 0.036, R, 0.002), 0.003)
    s.add(poly((0.02, 0.44, 0.062), [(-0.080, 0.03), (-0.064, 0.105), (-0.02, 0.140), (0.025, 0.140), (0.068, 0.095), (0.080, 0.02), (0.074, -0.10), (0.03, -0.140), (-0.03, -0.140), (-0.074, -0.10)], 0.030, R, 0.002), "#8b8680", "body", 0.0)
    s.cut(poly((0.02, 0.44, 0.030), [(-0.060, 0.030), (0.060, 0.030), (0.060, 0.000), (0.013, 0.000), (0.012, -0.115), (-0.012, -0.115), (-0.013, 0.000), (-0.060, 0.000)], 0.024, R, 0.0), 0.002)
    for i in range(5):
        a = TAU * i / 5 + 0.4
        k = g.uniform(0.7, 1.2)
        s.add(box((np.cos(a) * 0.24, 0.035 * k, 0.05 + np.sin(a) * 0.17), (0.075 * k, 0.045 * k, 0.060 * k), 0.012, tuple(g.uniform(-16, 16, 3) * (1, 5, 1))), shade("#5f5c5a", g.uniform(0.85, 1.15)), "body", 0.0)
    s.add(ell((0, 0, 0.04), (0.27, 0.075, 0.24)), "#4b4744", "body", 0.03)
    f = m.piece(0.0125, 0.01, "matte", "mana_fallen", 1100, soft=0.03)
    b = m.bone("tail1", "body", (0.05, 0.10, -0.20))
    f.add(tube([(0.05, 0.08, -0.20), (0.05, 0.17, -0.20), (0.08, 0.30, -0.19), (0.04, 0.46, -0.17)], [0.050, 0.075, 0.048, 0.003], 5), (0.85, 0.2, 0.2), "tail1")
    f.add(tube([(0.00, 0.10, -0.21), (-0.03, 0.22, -0.21), (0.0, 0.33, -0.20)], [0.038, 0.030, 0.003], 4), THIN, "tail1", 0.03)
    for x, z in ((0.30, -0.10), (-0.26, -0.14)):
        f.add(tube([(x, 0.03, z), (x + 0.02, 0.09, z), (x, 0.17, z + 0.02)], [0.026, 0.020, 0.002], 4), THIN, "body")
    return m


ALL = {f.__name__: f for f in (soul_shard, soul_footman, soul_archer, soul_shieldman, soul_warhorse, centurion, dread_knight, watch_ballista, devourer,
                               star_ruin, soul_songstress, fallen_warrior, lost_crystal, silver_spear, rally_horn,
                               pl_flaw, pl_banner_war, pl_cuirass, pl_scythe, pl_dagger, pl_dusk, pl_oath, t_fallen_a, t_fallen_b)}
