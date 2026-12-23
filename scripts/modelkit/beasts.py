"""四足動物。奧術獸由魔力凝成：身體是一片星空，表面浮著把牠「畫」出來的星圖連線。"""
import numpy as np
from .sdf import *

# 奧術獸的頂點色不是顏色而是資料：R = 明度、G = 逸散程度（越大越像煙）、B = 紋路強度
BODY, WISP, TIP = (0.35, 0.0, 0.5), (0.65, 0.75, 0.2), (0.95, 1.0, 0.0)


def legs(m, p, col, foot, o):
    """前後腿：後腿有明顯的飛節"""
    hy, hz = o["hip"]
    cy, cz = o["chest"]
    xh, xc = o["spread"]
    rt, rl, rf = o["leg"]
    fl = o.get("foot_len", 1.5)
    k = o.get("leg_k", 0.06)
    lift = o.get("lift", 0.0)
    m.bone2("fleg_up", "chest", (xc, cy - 0.02, cz + 0.02))
    m.bone2("fleg_lo", "fleg_up_", (xc, cy * 0.52, cz + 0.05))
    m.bone2("fleg_ft", "fleg_lo_", (xc, rf * 1.1, cz + 0.0))
    m.bone2("bleg_up", "hips", (xh, hy - 0.02, hz))
    m.bone2("bleg_lo", "bleg_up_", (xh, hy * 0.55, hz - 0.09))
    m.bone2("bleg_ft", "bleg_lo_", (xh, hy * 0.24, hz + 0.10))
    s = o.get("stance", 0.02)
    p.add(tube([(xc * 0.9, cy, cz), (xc, cy * 0.52, cz + 0.05)], [rt, rl * 1.15]), col, "fleg_up_r", k, mirror=True)
    p.add(tube([(xc, cy * 0.52, cz + 0.05), (xc + s, rf, cz + 0.0)], [rl * 1.15, rl * 0.85]), col, "fleg_lo_r", k * 0.6, mirror=True)
    p.add(ell((xc + s, rf * 0.75 + lift, cz - rf * 0.55), (rf, rf * 0.8, rf * fl)), foot, "fleg_ft_r", k * 0.5, mirror=True)
    p.add(tube([(xh * 0.9, hy, hz), (xh, hy * 0.55, hz - 0.09)], [rt * 1.25, rl * 1.35]), col, "bleg_up_r", k, mirror=True)
    p.add(tube([(xh, hy * 0.55, hz - 0.09), (xh, hy * 0.24, hz + 0.10)], [rl * 1.35, rl * 0.85]), col, "bleg_lo_r", k * 0.6, mirror=True)
    p.add(tube([(xh, hy * 0.24, hz + 0.10), (xh + s, rf, hz + 0.05)], [rl * 0.85, rl * 0.85]), col, "bleg_ft_r", k * 0.6, mirror=True)
    p.add(ell((xh + s, rf * 0.75 + lift, hz + 0.05 - rf * 0.5), (rf, rf * 0.8, rf * fl)), foot, "bleg_ft_r", k * 0.5, mirror=True)


def tail(m, p, pts, radii, cols, k=0.05, parent="hips"):
    """尾巴：每一段一根骨頭"""
    s = spline(np.column_stack([pts, radii]), 5)
    n = len(pts) - 1
    for i in range(n):
        m.bone("tail%d" % (i + 1), "tail%d" % i if i else parent, pts[i])
    for i in range(n):
        seg = s[i * 5:(i + 1) * 5 + 1]
        p.add(tube(seg[:, :3], seg[:, 3]), cols[min(i, len(cols) - 1)], "tail%d" % (i + 1), k if i == 0 else 0.02)


def quad(name, height, o, mana=True, col="#888", foot=None, belly=None, mat="fur", tris=6500, res=0.022):
    """o：各部位尺寸。回傳 (模型, 身體塊)，之後可再加角、鬃毛等"""
    m = Model(name, height, "quad", weld=0.06, legs=o["hip"][0])
    hy, hz = o["hip"]
    cy, cz = o["chest"]
    rh, rw, rc = o["body"]
    ny, nz, nr = o["neck"]
    ey, ez, er = o["head"]
    m.bone("hips", "root", (0, hy, hz))
    m.bone("chest", "hips", (0, (hy + cy) / 2, (hz + cz) / 2))
    m.bone("neck", "chest", (0, cy + 0.03, cz - 0.02))
    m.bone("head", "neck", (0, ny, nz))
    if mana:
        p = m.piece(res, 0.07, "fur", "mana", tris, soft=0.03)
        col, foot = BODY, (0.75, 0.45, 0.2)
    else:
        p = m.piece(res, 0.07, mat, "ink", tris, soft=0.03)
    foot = col if foot is None else foot
    w = o.get("wide", 0.92)
    mid = ((hy + cy) / 2 + o.get("arch", 0.0), (hz + cz) / 2)
    p.add(ell((0, hy, hz), (rh * w, rh, rh * 1.12)), col, "hips")
    p.add(tube([(0, hy, hz), (0, *mid), (0, cy, cz)], [rh * 0.86, rw, rc * 0.9], 4), col,
          lambda P: (lambda t: {"hips": 1 - t, "chest": t})(smooth(hz * 0.7 + cz * 0.3, hz * 0.3 + cz * 0.7, P[:, 2]) if cz > hz else 1 - smooth(cz * 0.7 + hz * 0.3, cz * 0.3 + hz * 0.7, P[:, 2])), 0.08)
    p.add(ell((0, cy, cz), (rc * w, rc * 1.08, rc)), col, "chest", 0.08)
    p.add(tube([(0, cy + rc * 0.25, cz - rc * 0.2), (0, ny, nz)], [nr * 1.35, nr]), col, "neck", 0.09)
    # 頭
    hw = o.get("head_w", 0.95)
    p.add(ell((0, ey, ez), (er * hw, er, er * 1.08)), col, "head", 0.05)
    sl, s1, s2, sd = o["snout"]
    p.add(tube([(0, ey - er * 0.2, ez - er * 0.5), (0, ey - er * 0.2 - sd, ez - er * 0.5 - sl)], [s1, s2]), col, "head", 0.05)
    if belly is not None:
        lo, hi = min(cz, hz) - 0.1, max(cz, hz) + 0.1
        p.paint(ell((0, (hy + cy) / 2 - rw * 1.15, (hz + cz) / 2), (rc * 0.8, rw * 0.7, (hi - lo) * 0.5)), belly, 0.06)
        p.paint(ell((0, ey - er * 0.55 - sd, ez - er * 0.6 - sl * 0.6), (s1 * 1.1, s1 * 0.75, sl * 0.8)), belly, 0.04)
    legs(m, p, col, foot, o)
    return m, p


def ears(m, p, o, kind, size, col, inner=None):
    ey, ez, er = o["head"]
    x, y, z = er * 0.55, ey + er * 0.62, ez + er * 0.15
    m.bone2("ear", "head", (x, y, z))
    s = size
    if kind == "point":
        p.add(poly((x, y - 0.02, z), [(-s * 0.36, 0), (s * 0.36, 0), (s * 0.24, s * 0.55), (0, s), (-s * 0.3, s * 0.5)], s * 0.11, (-6, 14, -16), 0.02, taper=0.5), col, "ear_r", 0.03, mirror=True)
    elif kind == "round":
        p.add(ell((x * 1.25, y + s * 0.1, z), (s * 0.5, s * 0.5, s * 0.2), (0, 15, -20)), col, "ear_r", 0.03, mirror=True)
    elif kind == "flop":
        p.add(tube([(x * 1.1, y, z), (x * 1.9, y + s * 0.05, z), (x * 2.5, y - s * 0.55, z - 0.02)], [s * 0.16, s * 0.24, s * 0.1], 4), col, "ear_r", 0.03, mirror=True)
    elif kind == "long":
        p.add(tube([(x * 0.8, y - 0.02, z), (x * 1.2, y + s * 0.5, z + 0.03), (x * 1.5, y + s, z + 0.08)], [s * 0.11, s * 0.17, s * 0.05], 5), col, "ear_r", 0.03, mirror=True)
    elif kind == "leaf":
        p.add(ell((x * 1.9, y - s * 0.1, z + 0.02), (s * 0.55, s * 0.24, s * 0.14), (0, 20, 12)), col, "ear_r", 0.03, mirror=True)


def eyes(m, o, col="#1a1420", r=0.03, glow=False, fwd=0.72, up=0.18, x=0.6, surf=None):
    ey, ez, er = o["head"]
    q = m.piece(0.008, 0.005, "glow" if glow else "gloss", surf or "ink", 260)
    q.add(ell((er * x, ey + er * up, ez - er * fwd), (r * 0.75, r, r * 0.8), (0, -35, 0)), col, "head", mirror=True)
    if not glow:
        g = m.piece(0.006, 0.003, "glow", "ink", 120, param=0.6)
        g.add(ell((er * x + r * 0.45, ey + er * up + r * 0.45, ez - er * fwd - r * 0.72), r * 0.3), "#ffffff", "head", mirror=True)


def _ball(c, r):
    t = (1 + 5 ** 0.5) / 2
    v = np.array([(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t), (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)])
    v = v / np.linalg.norm(v[0]) * r + c
    f = np.array([(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)])
    return v, f


def _rod(pts, r, sides=4):
    V, F = [], []
    pts = np.array(pts)
    for i, p in enumerate(pts):
        t = pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]
        t /= max(np.linalg.norm(t), 1e-9)
        u = np.cross(t, (0.3, 1, 0.2))
        u /= max(np.linalg.norm(u), 1e-9)
        v = np.cross(t, u)
        for s in range(sides):
            a = 2 * np.pi * s / sides
            V.append(p + r * (np.cos(a) * u + np.sin(a) * v))
    for i in range(len(pts) - 1):
        for s in range(sides):
            a, b = i * sides + s, i * sides + (s + 1) % sides
            F += [(a, b, a + sides), (b, b + sides, a + sides)]
    return np.array(V), np.array(F)


def stars(m, p, chains, big=0.019, line=0.0055, side_only=False):
    """在身體表面畫星圖：chains 是一串串骨架內的點，往兩側推到表面"""
    def surface(P, s):
        q = np.array(P, float)
        d = np.array([s, 0.12, 0.0])
        d /= np.linalg.norm(d)
        live = np.ones(len(q), bool)
        for _ in range(60):
            f = p.field(q[live])
            q[live] += d * np.maximum(0.008 - f, 0.006)[:, None] * 0.8 * (f <= 0.008)[:, None]
            live[np.flatnonzero(live)[f > 0.008]] = False
            if not live.any():
                break
        return q
    done = set()
    for s in (1, -1):
        pts, segs = [], []
        for ch in chains:
            for i, c in enumerate(ch):
                key = (s, *np.round(c[:3], 3))
                if key not in done:
                    done.add(key)
                    segs.append(("n", len(pts), big * (c[3] if len(c) > 3 else 1.0)))
                    pts.append(c[:3])
            for a, b in zip(ch[:-1], ch[1:]):
                a, b = np.array(a[:3]), np.array(b[:3])
                segs.append(("l", len(pts), 7))
                pts += [a + (b - a) * t for t in np.linspace(0, 1, 7)]
        Q = surface(pts, s)
        for kind, i, r in segs:
            if kind == "n":
                V, F = _ball(Q[i], r)
                _, W = p.skin(Q[i][None])
                m.raw(V, F, np.tile((1.0, 0, 1.0), (len(V), 1)), (V - Q[i]) / r, surf="star", mat="glow", W=np.repeat(W, len(V), 0))
            else:
                L = Q[i:i + r]
                V, F = _rod(L, line)
                _, W = p.skin(V)
                n = V - np.repeat(L, 4, 0)
                m.raw(V, F, np.tile((0.8, 0, 0.0), (len(V), 1)), n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9), surf="star", mat="glow", W=W)


def body_chain(o):
    """沿著四足動物骨架的星圖"""
    hy, hz = o["hip"]
    cy, cz = o["chest"]
    xh, xc = o["spread"]
    ey, ez, er = o["head"]
    ny, nz, _ = o["neck"]
    sl = o["snout"][0]
    return [
        [(0.02, ey - er * 0.25, ez - er * 0.6 - sl * 0.75, 0.7), (0.02, ey + er * 0.35, ez, 1.0), (0.02, (ny + cy) / 2, (nz + cz) / 2, 0.7), (0.02, cy + 0.02, cz, 1.25), (0.02, (hy + cy) / 2, (hz + cz) / 2, 0.8), (0.02, hy + 0.03, hz, 1.25)],
        [(0.02, cy + 0.02, cz, 1.25), (xc, cy * 0.52, cz + 0.05, 0.8), (xc, 0.08, cz, 0.7)],
        [(0.02, hy + 0.03, hz, 1.25), (xh, hy * 0.55, hz - 0.09, 0.8), (xh, hy * 0.24, hz + 0.10, 0.6), (xh, 0.08, hz + 0.04, 0.7)],
    ]


def wisp(p, pts, radii, bone, tone=0.65, k=0.04, g0=0.35):
    """一縷往後飄散的魔力：越往末端越像煙"""
    s = spline(np.column_stack([pts, radii]), 6)
    n = len(s) - 1
    cuts = [0, int(n * 0.45), int(n * 0.75), n]
    for i in range(3):
        g = (g0, 0.72, 0.98)[i]
        seg = s[cuts[i]:cuts[i + 1] + 1]
        p.add(tube(seg[:, :3], np.maximum(seg[:, 3], 0.004)), (tone, g, 0.2), bone, k if i == 0 else 0.015)


def mane(p, spots, bones, tone=0.65):
    """沿背脊往後飄的一排魔力；spots = (y, z, 長度, 後傾, 粗細)"""
    for i, (y, z, l, back, r) in enumerate(spots):
        for s in ((0,) if i % 2 else (0.035, -0.035)):
            wisp(p, [(s, y - 0.06, z), (s * 1.6, y + l * 0.45, z + back * 0.35), (s * 2.0, y + l * 0.75, z + back)], [r, r * 0.72, 0.004], bones[min(i, len(bones) - 1)], tone + 0.08 * (i % 2))


def starry(m, p, o, extra=()):
    eyes(m, o, "#eafcff", o.get("eye", 0.028), True, o.get("eye_f", 0.62), o.get("eye_u", 0.2), o.get("eye_x", 0.62), "star")
    stars(m, p, body_chain(o) + list(extra))
    return m


def arcane_jackal():
    o = dict(hip=(0.66, 0.34), chest=(0.69, -0.24), body=(0.15, 0.12, 0.18), neck=(0.96, -0.42, 0.09), head=(1.03, -0.50, 0.13), snout=(0.26, 0.072, 0.04, 0.05),
             spread=(0.115, 0.12), leg=(0.09, 0.038, 0.05), arch=0.03, head_w=0.9)
    m, p = quad("arcane_jackal", 1.35, o)
    m.extras["wide"] = 1.9
    ears(m, p, o, "point", 0.31, BODY)
    tail(m, p, [(0, 0.70, 0.47), (0, 0.58, 0.68), (0, 0.60, 0.92), (0, 0.80, 1.14)], [0.045, 0.09, 0.10, 0.01], [(0.4, 0.1, 0.3), (0.6, 0.5, 0.2), (0.8, 0.95, 0)])
    mane(p, [(1.10, -0.36, 0.16, 0.24, 0.05), (1.0, -0.22, 0.18, 0.28, 0.055), (0.88, -0.06, 0.16, 0.28, 0.05), (0.83, 0.12, 0.13, 0.26, 0.045)], ["neck", "neck", "chest", "hips"])
    return starry(m, p, o, [[(0.02, 0.69, 0.34, 1.0), (0, 0.60, 0.68, 0.8), (0, 0.63, 0.92, 0.6)], [(0.02, 1.08, -0.50, 1.0), (0.10, 1.32, -0.47, 0.6)]])


def arcane_cat():
    o = dict(hip=(0.44, 0.24), chest=(0.45, -0.20), body=(0.125, 0.105, 0.125), neck=(0.62, -0.32, 0.075), head=(0.72, -0.38, 0.145), snout=(0.07, 0.07, 0.05, 0.03),
             spread=(0.09, 0.085), leg=(0.068, 0.034, 0.044), arch=0.02, head_w=1.08, eye=0.034, eye_x=0.5, eye_u=0.05, eye_f=0.86)
    m, p = quad("arcane_cat", 1.0, o)
    m.extras["wide"] = 1.35
    ears(m, p, o, "point", 0.17, BODY)
    tail(m, p, [(0, 0.48, 0.34), (0, 0.56, 0.55), (0.03, 0.80, 0.62), (0.0, 1.02, 0.50)], [0.035, 0.042, 0.045, 0.012], [(0.4, 0.1, 0.3), (0.5, 0.3, 0.2), (0.8, 0.9, 0)])
    mane(p, [(0.64, -0.20, 0.10, 0.18, 0.035), (0.57, -0.05, 0.10, 0.18, 0.035), (0.56, 0.10, 0.09, 0.16, 0.03)], ["neck", "chest", "hips"])
    return starry(m, p, o, [[(0.02, 0.47, 0.24, 1.0), (0, 0.56, 0.55, 0.7), (0.03, 0.80, 0.62, 0.8)]])


def arcane_dog():
    o = dict(hip=(0.55, 0.30), chest=(0.58, -0.24), body=(0.155, 0.14, 0.195), neck=(0.78, -0.40, 0.115), head=(0.86, -0.48, 0.16), snout=(0.17, 0.09, 0.068, 0.04),
             spread=(0.12, 0.13), leg=(0.095, 0.05, 0.062), head_w=0.98, eye=0.03, eye_x=0.55, eye_f=0.72)
    m, p = quad("arcane_dog", 1.15, o)
    m.extras["wide"] = 1.55
    ears(m, p, o, "flop", 0.25, (0.55, 0.15, 0.2))
    tail(m, p, [(0, 0.62, 0.42), (0, 0.78, 0.58), (0, 0.98, 0.56), (0, 1.02, 0.40)], [0.045, 0.065, 0.065, 0.012], [(0.4, 0.1, 0.3), (0.6, 0.5, 0.2), (0.8, 0.95, 0)])
    # 項圈般的光環與厚胸毛
    for i, x in enumerate((-0.09, -0.03, 0.03, 0.09)):
        wisp(p, [(x, 0.72, -0.44), (x * 1.3, 0.58, -0.47), (x * 1.2, 0.42 + abs(x), -0.42)], [0.06, 0.05, 0.004], "chest", 0.7, 0.05)
    mane(p, [(0.86, -0.30, 0.10, 0.2, 0.055), (0.76, -0.12, 0.10, 0.22, 0.05), (0.70, 0.08, 0.09, 0.2, 0.045)], ["neck", "chest", "hips"])
    return starry(m, p, o, [[(0.02, 0.58, 0.30, 1.0), (0, 0.78, 0.58, 0.8)]])


def arcane_pig():
    """野豬：低頭衝刺的姿勢、獠牙、豎起的鬃毛"""
    o = dict(hip=(0.55, 0.36), chest=(0.62, -0.22), body=(0.20, 0.21, 0.27), neck=(0.66, -0.46, 0.20), head=(0.58, -0.58, 0.19), snout=(0.24, 0.13, 0.085, 0.05),
             spread=(0.15, 0.16), leg=(0.105, 0.042, 0.05), foot_len=1.0, head_w=0.88, eye=0.024, eye_x=0.62, eye_f=0.45, eye_u=0.35)
    m, p = quad("arcane_pig", 1.15, o)
    m.extras["wide"] = 1.7
    p.add(ell((0, 0.49, -0.925), (0.085, 0.075, 0.03)), (0.8, 0.0, 0.3), "head", 0.01)
    ears(m, p, o, "leaf", 0.20, (0.6, 0.2, 0.2))
    p.add(tube([(0.085, 0.48, -0.84), (0.16, 0.50, -0.92), (0.17, 0.64, -0.94)], [0.032, 0.03, 0.005], 5), (1.0, 0.0, 0.0), "head", 0.01, mirror=True)
    tail(m, p, [(0, 0.64, 0.56), (0.03, 0.68, 0.66), (0, 0.60, 0.72)], [0.025, 0.022, 0.012], [(0.7, 0.4, 0.2)])
    mane(p, [(0.80, -0.56, 0.17, 0.10, 0.05), (0.92, -0.42, 0.24, 0.14, 0.06), (0.95, -0.26, 0.26, 0.18, 0.065), (0.90, -0.08, 0.22, 0.2, 0.06), (0.82, 0.12, 0.17, 0.2, 0.055), (0.76, 0.30, 0.12, 0.18, 0.045)], ["neck", "neck", "chest", "chest", "hips", "hips"], 0.72)
    return starry(m, p, o)


def arcane_bear():
    o = dict(hip=(0.68, 0.42), chest=(0.80, -0.26), body=(0.29, 0.29, 0.34), neck=(0.94, -0.56, 0.20), head=(0.98, -0.70, 0.215), snout=(0.19, 0.115, 0.08, 0.05),
             spread=(0.22, 0.24), leg=(0.17, 0.105, 0.115), leg_k=0.1, foot_len=1.35, eye=0.026, eye_x=0.5, eye_f=0.80, eye_u=0.12)
    m, p = quad("arcane_bear", 1.45, o, tris=7200, res=0.027)
    m.extras["wide"] = 2.0
    ears(m, p, o, "round", 0.17, BODY)
    tail(m, p, [(0, 0.80, 0.72), (0, 0.80, 0.86)], [0.06, 0.03], [(0.6, 0.6, 0.2)])
    for s in (1, -1):
        for i in range(3):                              # 爪
            p.add(cap((0.24 * s + (i - 1) * 0.055, 0.05, -0.44), (0.24 * s + (i - 1) * 0.06, 0.025, -0.52), 0.02, 0.006), (1.0, 0, 0), "fleg_ft" + ("_r" if s > 0 else "_l"), 0.01)
    mane(p, [(1.12, -0.52, 0.14, 0.26, 0.08), (1.14, -0.32, 0.16, 0.3, 0.09), (1.10, -0.08, 0.15, 0.3, 0.085), (1.0, 0.16, 0.13, 0.28, 0.075), (0.92, 0.38, 0.11, 0.25, 0.065)], ["neck", "chest", "chest", "hips", "hips"])
    # 大熊座：背上那把杓子
    dip = [[(0.02, 0.95, 0.42, 1.0), (0.10, 1.02, 0.14, 1.2), (0.14, 0.84, -0.06, 1.0), (0.10, 0.70, 0.16, 1.0), (0.02, 0.95, 0.42, 1.0)]]
    return starry(m, p, o, dip)


def arcane_bison():
    o = dict(hip=(0.72, 0.44), chest=(0.86, -0.26), body=(0.23, 0.25, 0.34), neck=(0.80, -0.56, 0.23), head=(0.70, -0.72, 0.21), snout=(0.20, 0.13, 0.095, 0.06),
             spread=(0.18, 0.20), leg=(0.13, 0.055, 0.065), foot_len=1.0, arch=0.02, head_w=0.88, eye=0.025, eye_x=0.72, eye_f=0.4, eye_u=0.1)
    m, p = quad("arcane_bison", 1.55, o, tris=7600, res=0.027)
    m.extras["wide"] = 2.05
    p.add(ell((0, 1.05, -0.24), (0.22, 0.24, 0.30)), BODY, "chest", 0.14)
    ears(m, p, o, "leaf", 0.16, (0.6, 0.2, 0.2))
    p.add(tube([(0.13, 0.86, -0.72), (0.32, 0.86, -0.76), (0.40, 1.00, -0.80), (0.36, 1.14, -0.80)], [0.055, 0.05, 0.036, 0.005], 5), (0.98, 0.0, 0.0), "head", 0.015, mirror=True)
    tail(m, p, [(0, 0.86, 0.68), (0, 0.66, 0.80), (0, 0.44, 0.82), (0, 0.28, 0.80)], [0.028, 0.022, 0.05, 0.008], [(0.4, 0.1, 0.3), (0.5, 0.3, 0.2), (0.8, 0.9, 0)])
    # 濃密的額毛、鬍鬚與前胸長毛
    for x in (-0.12, -0.04, 0.04, 0.12):
        wisp(p, [(x, 0.90, -0.74), (x * 1.3, 0.86, -0.90), (x * 1.2, 0.72, -0.94)], [0.07, 0.055, 0.004], "head", 0.75, 0.04)
        wisp(p, [(x, 0.56, -0.66), (x * 1.2, 0.40, -0.66), (x, 0.24 + abs(x), -0.60)], [0.085, 0.06, 0.004], "neck", 0.68, 0.05)
    mane(p, [(1.10, -0.50, 0.15, 0.2, 0.09), (1.24, -0.34, 0.16, 0.26, 0.10), (1.26, -0.14, 0.15, 0.3, 0.095), (1.10, 0.08, 0.13, 0.28, 0.08)], ["neck", "chest", "chest", "hips"], 0.7)
    return starry(m, p, o, [[(0.02, 1.15, -0.24, 1.3), (0.2, 0.90, -0.70, 0.9)]])


def arcane_stag():
    o = dict(hip=(0.88, 0.36), chest=(0.92, -0.26), body=(0.155, 0.135, 0.195), neck=(1.32, -0.48, 0.085), head=(1.42, -0.55, 0.125), snout=(0.21, 0.07, 0.048, 0.07),
             spread=(0.12, 0.125), leg=(0.095, 0.034, 0.045), foot_len=1.0, head_w=0.85, eye=0.026, eye_x=0.7, eye_f=0.42)
    m, p = quad("arcane_stag", 2.25, o, tris=7600)
    m.extras["wide"] = 2.4
    ears(m, p, o, "leaf", 0.20, (0.6, 0.2, 0.2))
    A = (0.98, 0.12, 0.0)
    m.bone("antler", "head", (0, 1.52, -0.52))
    main = [(0.055, 1.51, -0.52), (0.16, 1.70, -0.40), (0.34, 1.90, -0.36), (0.40, 2.12, -0.46), (0.34, 2.28, -0.56)]
    p.add(tube(main, [0.034, 0.030, 0.026, 0.020, 0.004], 5), A, "antler", 0.02, mirror=True)
    for a, b, c in (((0.08, 1.55, -0.50), (0.13, 1.66, -0.66), (0.12, 1.80, -0.74)), ((0.20, 1.76, -0.39), (0.17, 1.94, -0.44), (0.20, 2.08, -0.50)),
                    ((0.34, 1.90, -0.36), (0.50, 1.98, -0.32), (0.58, 2.10, -0.36)), ((0.40, 2.06, -0.42), (0.53, 2.16, -0.44), (0.56, 2.28, -0.50))):
        p.add(tube([a, b, c], [0.024, 0.019, 0.004], 5), A, "antler", 0.015, mirror=True)
    tail(m, p, [(0, 0.98, 0.50), (0, 0.96, 0.62), (0, 0.84, 0.68)], [0.035, 0.05, 0.01], [(0.7, 0.6, 0.2)])
    for x in (-0.05, 0.0, 0.05):
        wisp(p, [(x, 1.18, -0.47), (x * 1.4, 1.02, -0.53), (x * 1.2, 0.84, -0.50)], [0.06, 0.055, 0.004], "neck", 0.72, 0.05)
    mane(p, [(1.42, -0.40, 0.10, 0.2, 0.04), (1.26, -0.32, 0.12, 0.24, 0.05), (1.10, -0.12, 0.11, 0.24, 0.045), (1.04, 0.12, 0.10, 0.22, 0.04)], ["neck", "neck", "chest", "hips"])
    an = [[(0.055, 1.51, -0.52, 0.8), (0.16, 1.70, -0.40, 0.8), (0.34, 1.90, -0.36, 1.0), (0.40, 2.12, -0.46, 0.8)]]
    return starry(m, p, o, an)


def arcane_rabbit():
    """俄倫教授一次能召喚一大群的那種"""
    o = dict(hip=(0.24, 0.13), chest=(0.24, -0.10), body=(0.135, 0.11, 0.105), neck=(0.34, -0.17, 0.07), head=(0.42, -0.20, 0.115), snout=(0.06, 0.06, 0.045, 0.02),
             spread=(0.085, 0.065), leg=(0.06, 0.035, 0.04), foot_len=1.7, eye=0.024, eye_x=0.75, eye_f=0.55)
    m, p = quad("arcane_rabbit", 0.75, o, tris=3000, res=0.016)
    ears(m, p, o, "long", 0.27, (0.55, 0.15, 0.2))
    p.add(ell((0, 0.27, 0.27), 0.055), (0.85, 0.5, 0), "hips", 0.02)
    m.bone("tail1", "hips", (0, 0.27, 0.22))
    return starry(m, p, o)


# ---------------------------------------------------------------- 有血有肉的動物

def patches(p, spots, col):
    for c, r in spots:
        p.paint(ell(c, r), col, 0.0)


def rabbit():
    """術士拿來獻祭的白兔：頸上繫著黑緞帶，額上畫了墨印"""
    o = dict(hip=(0.26, 0.14), chest=(0.26, -0.11), body=(0.15, 0.12, 0.115), neck=(0.37, -0.18, 0.075), head=(0.46, -0.21, 0.13), snout=(0.065, 0.068, 0.05, 0.025),
             spread=(0.095, 0.07), leg=(0.068, 0.04, 0.045), foot_len=1.8)
    m, p = quad("rabbit", 0.88, o, False, "#e4ddd2", "#d6cdc0", "#f4efe6", tris=4200, res=0.017)
    ears(m, p, o, "long", 0.34, "#e4ddd2")
    p.paint(tube([(0.10, 0.60, -0.215), (0.12, 0.74, -0.19), (0.135, 0.84, -0.15)], [0.012, 0.024, 0.008], 4), "#c98f88", mirror=True)
    p.add(ell((0, 0.30, 0.30), 0.065), "#f7f2ea", "hips", 0.02)
    m.bone("tail1", "hips", (0, 0.30, 0.24))
    p.paint(ell((0, 0.445, -0.40), (0.016, 0.012, 0.03)), "#a5605c")
    eyes(m, o, "#8c1626", 0.032, False, 0.55, 0.1, 0.78)
    q = m.piece(0.011, 0.01, "cloth", "ink", 700)
    q.add(torus((0, 0.355, -0.165), 0.088, 0.02, (-32, 0, 0)), "#241a30", "neck")
    for s in (1, -1):
        q.add(ell((0.055 * s, 0.33, -0.27), (0.055, 0.032, 0.018), (0, 0, 24 * s)), "#33224a", "neck")
        q.add(tube([(0.01 * s, 0.32, -0.27), (0.05 * s, 0.23, -0.27)], [0.014, 0.022]), "#33224a", "neck")
    k = m.piece(0.007, 0.003, "matte", "ink", 500)
    k.add(torus((0, 0.545, -0.302), 0.034, 0.0055, (62, 0, 0)), "#2a1b3c", "head")
    for a in range(3):
        t = np.pi * a / 3
        d = np.array((np.cos(t), np.sin(t) * 0.5, np.sin(t) * 0.88)) * 0.034
        c = np.array((0, 0.548, -0.304))
        k.add(cap(c - d, c + d, 0.004), "#2a1b3c", "head")
    return m


def plague_rat():
    o = dict(hip=(0.36, 0.24), chest=(0.32, -0.20), body=(0.20, 0.17, 0.155), neck=(0.36, -0.36, 0.105), head=(0.36, -0.46, 0.125), snout=(0.21, 0.072, 0.028, 0.035),
             spread=(0.14, 0.12), leg=(0.075, 0.032, 0.036), foot_len=1.9, arch=0.05, head_w=0.88)
    m, p = quad("plague_rat", 0.72, o, False, "#6d6256", "#c79a92", "#8d8272", tris=5200, res=0.018)
    m.extras["wide"] = 1.5
    ears(m, p, o, "round", 0.20, "#b98a80")
    p.paint(ell((0, 0.30, -0.735), 0.032), "#c26a68")
    patches(p, [((0.14, 0.44, 0.20), (0.09, 0.08, 0.10)), ((-0.12, 0.42, -0.02), (0.08, 0.06, 0.08))], "#9b7d72")
    tail(m, p, [(0, 0.36, 0.44), (0.05, 0.16, 0.62), (0.10, 0.07, 0.84), (0.02, 0.10, 1.06), (-0.10, 0.22, 1.18)], [0.045, 0.032, 0.026, 0.018, 0.006], ["#c08d84", "#b98078"])
    eyes(m, o, "#d8f060", 0.026, True, 0.55, 0.28, 0.62)
    b = m.piece(0.012, 0.01, "gloss", "ink", 700)           # 膿包
    for c, r in (((0.12, 0.50, 0.10), 0.042), ((0.18, 0.44, 0.02), 0.03), ((-0.10, 0.52, 0.24), 0.046), ((-0.17, 0.44, 0.30), 0.03), ((0.04, 0.48, -0.20), 0.028)):
        b.add(ell(c, r), "#a8b83c", "hips" if c[2] > 0 else "chest")
    t = m.piece(0.008, 0.004, "matte", "ink", 200)
    for s in (1, -1):
        t.add(cap((0.013 * s, 0.275, -0.70), (0.014 * s, 0.225, -0.71), 0.011, 0.007), "#e8dcae", "head")
    w = m.piece(0.006, 0.002, "matte", "ink", 600)
    for s in (1, -1):
        for i in range(3):
            w.add(tube([(0.03 * s, 0.30, -0.68), (0.13 * s, 0.31 + i * 0.03, -0.70 + i * 0.02), (0.22 * s, 0.27 + i * 0.05, -0.66 + i * 0.03)], [0.004, 0.0035, 0.002], 3), "#3a3230", "head")
    return m


def filth_pig():
    o = dict(hip=(0.50, 0.32), chest=(0.52, -0.20), body=(0.29, 0.31, 0.30), neck=(0.56, -0.44, 0.22), head=(0.58, -0.58, 0.22), snout=(0.13, 0.125, 0.105, 0.04),
             spread=(0.18, 0.18), leg=(0.12, 0.062, 0.068), foot_len=1.0)
    m, p = quad("filth_pig", 1.05, o, False, "#c99a8c", "#4b3b30", None, tris=6000, res=0.024)
    m.extras["wide"] = 1.7
    ears(m, p, o, "leaf", 0.24, "#b98577")
    p.paint(lambda P: P[:, 1] - (0.40 + 0.05 * np.sin(P[:, 2] * 9) + 0.035 * np.sin(P[:, 2] * 21 + P[:, 0] * 14)), "#57452f")
    patches(p, [((0.24, 0.66, 0.26), (0.10, 0.12, 0.13)), ((-0.22, 0.70, -0.02), (0.10, 0.10, 0.12)), ((0.12, 0.76, -0.56), (0.10, 0.07, 0.09))], "#6b5638")
    p.add(ell((0, 0.50, -0.80), (0.10, 0.085, 0.028)), "#d8a698", "head", 0.012)
    p.paint(ell((0.036, 0.505, -0.83), (0.018, 0.028, 0.03)), "#5c332c", mirror=True)
    tail(m, p, [(0, 0.62, 0.60), (0.05, 0.68, 0.68), (-0.03, 0.62, 0.74), (0.03, 0.56, 0.78)], [0.026, 0.022, 0.02, 0.01], ["#c08d80"])
    eyes(m, o, "#2a1a16", 0.022, False, 0.84, 0.22, 0.42)
    f = m.piece(0.014, 0.012, "matte", "ink", 1500)          # 背上長的菌菇
    for i, (x, y, z, h, r) in enumerate([(0.03, 0.80, 0.08, 0.16, 0.10), (-0.10, 0.80, 0.22, 0.10, 0.07), (0.14, 0.78, 0.30, 0.09, 0.065), (-0.05, 0.82, -0.14, 0.09, 0.06)]):
        b = "hips" if z > 0.05 else "chest"
        f.add(cap((x, y - 0.05, z), (x * 1.2, y + h, z + 0.02), 0.026, 0.02), "#d9d2ae", b)
        f.add(ell((x * 1.2, y + h, z + 0.02), (r, r * 0.55, r)), ["#7c8c2f", "#8a5a72", "#97a13c", "#7c8c2f"][i], b, 0.008)
    t = m.piece(0.012, 0.01, "matte", "ink", 300)
    t.add(tube([(0.075, 0.49, -0.74), (0.13, 0.52, -0.79), (0.135, 0.60, -0.80)], [0.022, 0.02, 0.005], 4), "#e3d6a8", "head", mirror=True)
    return m


def stray_cat():
    """弓背炸毛的浪貓：缺了一角的耳朵、會發綠光的眼睛"""
    o = dict(hip=(0.52, 0.22), chest=(0.50, -0.18), body=(0.12, 0.10, 0.125), neck=(0.60, -0.31, 0.075), head=(0.64, -0.39, 0.14), snout=(0.065, 0.068, 0.05, 0.03),
             spread=(0.085, 0.085), leg=(0.066, 0.032, 0.042), arch=0.13, head_w=1.08)
    m, p = quad("stray_cat", 1.05, o, False, "#5b5a55", "#8a877c", "#8f8b7e", tris=5200, res=0.018)
    m.extras["wide"] = 1.35
    ears(m, p, o, "point", 0.18, "#5b5a55")
    p.cut(ell((-0.12, 0.90, -0.36), (0.04, 0.05, 0.06)), 0.006)
    for i, z in enumerate((-0.10, 0.0, 0.10, 0.20)):          # 虎斑
        p.paint(lambda P, z=z: np.maximum(np.abs(P[:, 2] - z - 0.03 * np.sin(P[:, 1] * 16)) - 0.018, 0.50 - P[:, 1]), "#34332f")
    for i in range(11):                                        # 豎起的背毛
        z = -0.24 + i * 0.052
        y = 0.66 + 0.085 * np.sin((i + 1.5) / 12.5 * np.pi)
        p.add(tube([(0.012 * (-1) ** i, y - 0.03, z), (0.02 * (-1) ** i, y + 0.05, z + 0.045)], [0.022, 0.003]), "#45443f", "chest" if z < 0 else "hips", 0.012)
    tail(m, p, [(0, 0.58, 0.32), (0, 0.76, 0.44), (0.02, 0.96, 0.40), (0.05, 1.08, 0.30)], [0.034, 0.06, 0.066, 0.01], ["#5b5a55", "#45443f"])
    p.paint(ell((0, 0.615, -0.525), 0.016), "#a5605c")
    p.paint(ell((0, 0.575, -0.52), (0.035, 0.014, 0.03)), "#3a1c20")
    eyes(m, o, "#c6f24a", 0.034, True, 0.80, 0.08, 0.5)
    k = m.piece(0.006, 0.002, "matte", "ink", 200)
    k.add(ell((0.075, 0.652, -0.533), (0.006, 0.024, 0.006)), "#1d1a16", "head", mirror=True)
    f = m.piece(0.006, 0.002, "matte", "ink", 160)
    f.add(cap((0.018, 0.582, -0.53), (0.018, 0.558, -0.535), 0.006, 0.003), "#efe6cc", "head", mirror=True)
    return m


def guardian_beast():
    """祐獸：白石般的皮毛、金色捲鬃與獨角的瑞獸"""
    o = dict(hip=(0.70, 0.42), chest=(0.76, -0.24), body=(0.22, 0.20, 0.27), neck=(1.02, -0.46, 0.15), head=(1.12, -0.58, 0.19), snout=(0.17, 0.11, 0.085, 0.05),
             spread=(0.16, 0.18), leg=(0.13, 0.07, 0.085), foot_len=1.25, head_w=0.95)
    G, W = "#d0a244", "#e6e0d2"
    m, p = quad("guardian_beast", 1.75, o, False, W, "#d8cfbb", "#f2ede0", tris=7000, res=0.026)
    m.extras["wide"] = 2.1
    ears(m, p, o, "leaf", 0.20, W)
    p.paint(ell((0, 1.05, -0.83), (0.045, 0.03, 0.04)), "#8a6a3a")
    for i in range(3):                                         # 身側的金色雲紋
        p.paint(torus((0.20, 0.80 - i * 0.05, 0.02 + i * 0.17), 0.055, 0.013, (0, 0, 90), (1.6, 1, 1)), G, mirror=True)
    M = []
    for r, (n, y, z, l) in enumerate(((7, 1.26, -0.50, 0.17), (9, 1.12, -0.40, 0.22), (9, 0.98, -0.32, 0.24))):
        for i in range(n):
            a = np.radians(-128 + 256 * i / (n - 1))
            x, yy = np.sin(a) * (0.17 + r * 0.03), y + np.cos(a) * (0.12 + r * 0.02) - 0.08
            d = np.array((np.sin(a), np.cos(a) * 0.8, 0.45))
            a0 = np.array((x, yy, z))
            M.append(([a0, a0 + d * l * 0.6, a0 + d * l * 0.95 + (0, 0.05, 0.05), a0 + d * l * 0.75 + (0, 0.10, 0.09)], [0.065, 0.055, 0.035, 0.01]))
    q = m.piece(0.018, 0.02, "metal", "ink", 4200)
    for pts, rad in M:
        q.add(tube(pts, rad, 3), G, "neck", 0.02)
    h = m.piece(0.012, 0.01, "metal", "ink", 400)
    h.add(tube([(0, 1.28, -0.66), (0, 1.48, -0.74), (0, 1.72, -0.72)], [0.045, 0.03, 0.004], 5), G, "head")
    tail(m, q, [(0, 0.80, 0.62), (0, 0.98, 0.78), (0, 1.26, 0.80), (0, 1.42, 0.66), (0, 1.30, 0.56)], [0.05, 0.075, 0.10, 0.07, 0.01], [G])
    f = m.piece(0.018, 0.02, "metal", "ink", 900)              # 腳踝的火焰毛
    for s, b in ((1, "_r"), (-1, "_l")):
        for x, z, bn in ((0.16, 0.50, "bleg_ft"), (0.18, -0.20, "fleg_ft")):
            f.add(tube([(x * s, 0.20, z), (x * s * 1.15, 0.27, z + 0.10), (x * s * 1.2, 0.38, z + 0.13)], [0.055, 0.04, 0.004], 3), G, bn + b)
    eyes(m, o, "#3a2c1a", 0.028, False, 0.80, 0.14, 0.52)
    r = m.piece(0.014, 0.004, "glow", "ink", 700, param=0.5)
    r.add(torus((0, 1.30, -0.20), 0.36, 0.014, (78, 0, 0)), "#ffdf86", "neck")
    return m


def crow():
    m = Model("crow", 0.95, "bird", True, weld=0.05, wide=1.7)
    K, K2 = "#26242c", "#3b3946"
    m.bone("hips", "root", (0, 0.55, 0))
    m.bone("head", "hips", (0, 0.68, -0.20))
    m.bone("jaw", "head", (0, 0.70, -0.34))
    m.bone("fan", "hips", (0, 0.54, 0.24))
    m.bone2("wing1", "hips", (0.09, 0.62, -0.06))
    m.bone2("wing2", "wing1_", (0.42, 0.68, -0.08))
    p = m.piece(0.018, 0.05, "fur", "ink", 2600)
    p.add(ell((0, 0.55, 0.02), (0.125, 0.13, 0.24), (12, 0, 0)), K, "hips")
    p.add(ell((0, 0.71, -0.24), (0.105, 0.105, 0.115)), K, "head", 0.06)
    for i in range(5):
        x = (i - 2) * 0.045
        p.add(tube([(x * 0.6, 0.54, 0.20), (x * 1.9, 0.52, 0.52 - abs(x) * 0.8)], [0.035, 0.022]), K2, "fan", 0.02)
    for i in range(4):                                          # 蓬亂的頸羽
        x = (i - 1.5) * 0.05
        p.add(tube([(x, 0.60, -0.22), (x * 1.4, 0.46, -0.25), (x * 1.3, 0.38, -0.20)], [0.04, 0.03, 0.004], 3), K2, "hips", 0.02)
    b = m.piece(0.01, 0.01, "gloss", "ink", 600)
    b.add(tube([(0, 0.72, -0.32), (0, 0.715, -0.44), (0, 0.67, -0.53)], [0.042, 0.03, 0.005], 4), "#54505a", "head")
    b2 = m.piece(0.01, 0.01, "gloss", "ink", 300)
    b2.add(tube([(0, 0.685, -0.32), (0, 0.67, -0.42), (0, 0.65, -0.48)], [0.03, 0.02, 0.004], 4), "#45414b", "jaw")
    e = m.piece(0.007, 0.004, "glow", "ink", 200)
    e.add(ell((0.082, 0.735, -0.295), 0.021), "#cdf05a", "head", mirror=True)
    w = m.piece(0.016, 0.012, "fur", "ink", 3600)
    w.add(tube([(0.08, 0.62, -0.08), (0.42, 0.69, -0.12), (0.70, 0.66, -0.06)], [0.045, 0.036, 0.02], 4), K, lambda P: (lambda t: {"wing1_r": 1 - t, "wing2_r": t})(smooth(0.34, 0.50, P[:, 0])), mirror=True)
    for i in range(9):                                          # 飛羽，參差不齊
        t = i / 8
        a = np.array((0.14 + 0.54 * t, 0.63 + 0.05 * np.sin(t * 3), -0.08 + 0.03 * t))
        l = 0.36 + 0.10 * np.sin(t * 2.6) - (0.12 if i in (3, 6) else 0)
        d = np.array((0.15 + 0.95 * t * t, -0.06, 0.95 - 0.55 * t))
        d /= np.linalg.norm(d)
        w.add(tube([a, a + d * l * 0.6, a + d * l], [0.036, 0.034, 0.008]), K2 if i % 2 else K, "wing1_r" if t < 0.5 else "wing2_r", 0.012, mirror=True)
    f = m.piece(0.01, 0.008, "matte", "ink", 500)
    f.add(tube([(0.05, 0.46, 0.06), (0.055, 0.36, 0.10), (0.055, 0.33, 0.04)], [0.018, 0.013, 0.012]), "#5b5148", "hips", mirror=True)
    return m


ALL = {f.__name__: f for f in (arcane_jackal, arcane_cat, arcane_dog, arcane_pig, arcane_bear, arcane_bison, arcane_stag, arcane_rabbit,
                               rabbit, plague_rat, filth_pig, stray_cat, guardian_beast, crow)}
