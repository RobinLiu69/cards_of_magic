"""圍觀的學生：制服是短斗篷、背心、長褲或裙；姿勢各不相同，臉只留大面。"""
import numpy as np
from .sdf import *
from .figure import Figure, unit, GOLD
from .people import swept

NAVY, NAVY2, LINEN, GREY = "#2a4272", "#1b2c54", "#ddd2b8", "#4a4a58"


def student(name, skin, hair, style, pose, skirt=False, tall=2.2):
    lean = {"rail": 0.10, "point": 0.05, "arms": -0.03, "cheer": 0.0, "whisper": 0.03, "book": 0.02}[pose]
    fr, fl = {"rail": ((0.13, 0.10, 14), (-0.12, 0.26, -10)), "arms": ((0.17, 0.02, 24), (-0.12, -0.10, -10)), "cheer": ((0.17, 0.06, 20), (-0.17, -0.06, -20)),
              "point": ((0.14, -0.16, 6), (-0.14, 0.14, -24)), "whisper": ((0.10, -0.02, 8), (-0.13, 0.08, -24)), "book": ((0.12, -0.05, 12), (-0.12, 0.05, -12))}[pose]
    look = {"rail": (4, 0, 0), "arms": (6, -10, 4), "cheer": (8, 0, 0), "point": (0, 6, 0), "whisper": (-2, -38, 8), "book": (-6, 4, 0)}[pose]
    k = tall / 2.2
    c = Figure(name, tall, skin=skin, hips=(0, 1.09 * k, 0.02), chest=(0, 1.53 * k, 0.02 - lean), head=(0, 1.53 * k + 0.49, -0.04 - lean * 1.7), look=look,
               foot_r=fr, foot_l=fl, shoulder=0.188 if skirt else 0.205, bulk=0.86 if skirt else 0.94, waist=0.86 if skirt else 0.98, rig="crowd", lod=0.42)
    m = c.m
    c.legs("#57525a" if skirt else GREY, "#33241c", boot_h=0.30 if skirt else 0.14, r=0.9)
    c.torso("#6f7f9c" if skirt else "#54678c", open_v=(0.05, c.ch[1] - 0.02), inner=LINEN)
    c.neck()
    W = {"rail": ((0.20, 1.14, -0.46), (-0.20, 1.14, -0.46)), "arms": ((-0.07, 1.36, -0.24), (0.07, 1.33, -0.26)), "cheer": ((0.30, 2.18, -0.14), (-0.24, 1.40, -0.30)),
         "point": ((0.20, 1.60, -0.62), (-0.20, 1.08, -0.02)), "whisper": ((-0.06, 1.88, -0.30), (-0.22, 1.12, -0.10)), "book": ((0.13, 1.27, -0.28), (-0.13, 1.27, -0.28))}[pose]
    P = {"rail": (0.9, -0.3, 0.8), "arms": (0.9, -0.8, 0.1), "cheer": (1, 0.0, -0.3), "point": (0.5, -1, 0.2), "whisper": (0.6, -1, -0.4), "book": (0.7, -1, 0.2)}[pose]
    for s, w in zip("rl", W):
        c.arm_to(s, np.array(w) * (1, k, 1), P if not (pose in ("point", "whisper", "cheer") and s == "l") else (0.8, -0.8, 0.6))
        c.sleeve(s, LINEN, puff=0.014, cuff=(0.045, NAVY2), tris=760)
        c.hand(s, {"point": "point", "cheer": "fist"}.get(pose, "open") if s == "r" else "fist" if pose == "cheer" else "open", axis=(1, 0, 0) if pose in ("rail", "book") else (0, 1, 0), palm=(0, -1, 0) if pose == "rail" else (0, 1, 0) if pose == "book" else None, tris=520)
    if skirt:
        for a0, a1, sd in ((-62, 62, 3), (118, 242, 5)):          # 前後兩片長罩衫，側邊開衩露出長褲
            c.coat_tail(NAVY, y1=0.58 * k, a=(a0, a1), r=(0.142, 0.205), n=5, amp=0.020, sway=(0, 0.02 if a0 > 0 else -0.01), trim=(0.08, GOLD), side=(0.05, NAVY2), nu=60, nv=8, power=1.0, ez=0.92, seed=sd)
    else:
        c.coat_tail("#54678c", y1=0.86 * k, a=(16, 344), r=(0.15, 0.21), n=5, amp=0.018, sway=(0, 0.03), nu=26, nv=5, power=1.0)
    c.belt("#33241c", grow=1.14, buckle=None)
    y1 = c.ch[1] - 0.24
    c.cape(NAVY, y1=y1, a=(38, 322), r1=0.32, over=(0.268, 0.170), n=6, amp=0.026, wind=(0, 0.06), trim=(0.08, GOLD), lining="#7c3a34", nu=30, nv=9, seed=len(name) + ord(name[-1]), bones=("chest", "chest", "cape"))
    c.collar(NAVY2, h=0.07, r=(0.080, 0.108), a=(40, 320), nu=12, nv=2)
    r = np.random.default_rng(ord(name[-1]) * 7)
    u = r.uniform
    c.face(ord(name[-1]), wide=u(0.94, 1.08), long=u(0.92, 1.06), jaw=u(0.82, 0.94) if skirt else u(0.94, 1.12), chin=(u(0.8, 1.15), u(-0.003, 0.003)), cheek=u(0.85, 1.15), nose=(u(0.88, 1.12), u(0.9, 1.35), u(0.8, 1.15), u(-0.2, 0.6), u(-0.002, 0.002)),
           eye=["#5a7a8c", "#5a3a24", "#4a6a4a", "#6a5030"][int(u(0, 4))], eye_w=u(0.98, 1.12), eye_x=u(0.96, 1.05), tilt=u(-4, 5), lids=(u(0.8, 1.1), u(0.8, 1.1)), brow=shade(hair, 0.8), thick=u(0.8, 1.5), arch=u(0.7, 1.3), mood={"arms": 0.5, "cheer": -0.4}.get(pose, u(-0.3, 0.3)),
           raise_=(u(-0.1, 0.5), u(-0.1, 0.5)), full=u(0.75, 1.35), mouth_w=u(0.9, 1.1), smile=(u(-0.1, 0.8), u(-0.1, 0.8)), part=0.9 if pose == "cheer" else 0.0, blush=u(0.7, 1.4))
    if style == "long":
        S = [([(0.03, 0.150, -0.06), (0.085, 0.110, -0.110), (0.112, 0.010, -0.085)], [0.034, 0.032, 0.006], True),
             ([(0.10, 0.080, 0.02), (0.138, -0.040, 0.030), (0.140, -0.200, 0.060), (0.110, -0.330, 0.090)], [0.046, 0.050, 0.046, 0.008], True),
             ([(0.05, 0.080, 0.12), (0.070, -0.080, 0.165), (0.065, -0.260, 0.180), (0.05, -0.400, 0.190)], [0.056, 0.060, 0.050, 0.008], True)]
    elif style == "bun":
        S = swept((-0.066, 0.0, 0.066), 0.165, 0.06, 0.040) + [([(0.0, 0.150, 0.13), (0.0, 0.190, 0.17)], [0.050, 0.050]), ([(0.108, 0.050, -0.03), (0.118, -0.040, -0.02)], [0.018, 0.004], True)]
    elif style == "tail":
        S = swept((-0.066, 0.0, 0.066), 0.165, 0.08, 0.040) + [([(0, 0.110, 0.14), (0.02, 0.070, 0.235), (0.04, -0.080, 0.250), (0.03, -0.260, 0.215)], [0.034, 0.046, 0.044, 0.005]), ([(0.05, 0.140, -0.09), (0.100, 0.080, -0.115), (0.112, -0.020, -0.085)], [0.024, 0.022, 0.003], True)]
    else:
        S = [([(x, 0.150, -0.05), (x * 1.3 + 0.01, 0.135, -0.135), (x * 1.5 + 0.02, 0.065 + 0.02 * np.sin(x * 60), -0.150)], [0.036, 0.030, 0.004]) for x in (-0.07, -0.025, 0.025, 0.07)] + [
            ([(0.10, 0.080, 0.0), (0.128, 0.010, -0.010), (0.122, -0.060, -0.020)], [0.036, 0.030, 0.004], True), ([(0.05, 0.080, 0.12), (0.060, -0.040, 0.160), (0.05, -0.120, 0.140)], [0.050, 0.046, 0.008], True)]
    c.hair(hair, S, tris=2600)
    if pose == "book":
        b = c.ch + (0, -0.205 * k, -0.37)
        q = m.piece(0.012, 0.003, "matte", "ink", 260)
        q.add(box(b, (0.10, 0.012, 0.075), 0.005, (28, 0, 0)), "#7e3f2c", "hand_r")
        q.add(box(b + (0, 0.018, 0.0), (0.092, 0.012, 0.068), 0.004, (28, 0, 0)), "#ecdfba", "hand_r")
    return m


ALL = {
    "student_a": lambda: student("student_a", "#d9aa84", "#2f2320", "short", "rail"),
    "student_b": lambda: student("student_b", "#e6bf9f", "#a8763a", "long", "cheer", True, 2.08),
    "student_c": lambda: student("student_c", "#9a6a48", "#1d191d", "bun", "arms", True, 2.12),
    "student_d": lambda: student("student_d", "#cf9a72", "#7a3f26", "short", "point", False, 2.26),
    "student_e": lambda: student("student_e", "#e2b896", "#4a3426", "tail", "whisper", True, 2.05),
    "student_f": lambda: student("student_f", "#b98058", "#26211f", "short", "book", False, 2.15),
}
