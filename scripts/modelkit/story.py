"""故事模式才出場的人物與佈景：便服的萊茵、雷恩、哥達、出聲挑戰的學生、麻雀，還有首都、馬車與校舍裡的家具。"""
import random
import numpy as np
from .sdf import *
from .figure import Figure, Head, cloth, unit, folds, GOLD, SILVER
from .people import rhine_head, swept
from .crowd import NAVY, NAVY2, LINEN
from .props import block, prism, put, scenery, STONE, courses
from .beasts import quad, tail, ears, eyes, stars, wisp, BODY


# ---------------------------------------------------------------- 人物

def uniform(c, k=1.0, vest="#54678c", tie="#7c3a34", trousers="#4a4a58", cape_a=(38, 322), wind=(0, 0.07)):
    """學院制服：背心、亞麻襯衫、短斗篷。站在鏡頭前的人做得比圍觀的細"""
    c.legs(trousers, "#33241c", boot_h=0.16)
    c.torso(vest, open_v=(0.055, c.ch[1] - 0.04), inner=LINEN)
    c.body.paint(lambda P: np.maximum(np.abs(P[:, 0] - c.ch[0]) - 0.005, np.maximum(P[:, 2], P[:, 1] - c.ch[1] + 0.04)), "#3a4a6a")
    c.neck()
    for s in "rl":
        c.sleeve(s, LINEN, puff=0.010, cuff=(0.045, "#c9bb98"))
    c.coat_tail(vest, y1=0.88 * k, a=(16, 344), r=(0.15, 0.225), n=6, amp=0.020, sway=(0, 0.03), power=1.0, trim=(0.10, GOLD))
    c.belt("#33241c", grow=1.13)
    c.cape(NAVY, y1=c.ch[1] - 0.30, a=cape_a, r1=0.34, over=(0.272, 0.172), n=7, amp=0.030, wind=wind, trim=(0.07, GOLD), lining=tie, seed=3, bones=("chest", "chest", "cape"))
    c.collar(NAVY2, h=0.075, r=(0.082, 0.112), a=(40, 320), trim=(0.16, GOLD))
    q = c.m.piece(0.009, 0.004, "metal", "ink", 420)
    o = c.ch
    for i in range(3):
        q.add(ell(o + (0.016, -0.09 - i * 0.065, -0.140 + i * 0.006), 0.0095), GOLD, "chest")
    for s in (1, -1):
        q.add(ell(o + (0.076 * s, 0.226, -0.118), 0.018), GOLD, "chest")
    t = c.m.piece(0.011, 0.008, "cloth", "ink", 300)
    t.add(poly(o + (0.004, 0.150, -0.142), [(-0.024, 0.055), (0.024, 0.055), (0.030, -0.085), (0.0, -0.120), (-0.026, -0.085)], 0.008, (-8, 0, 2), r=0.004), tie, "chest")


def rhine_casual():
    """便服的萊茵：亞麻襯衫、圍巾、斜背的書袋。一手搭著背帶，還在到處看"""
    c = Figure("rhine_casual", 2.35, skin="#e2b48c", hips=(0.01, 1.17, 0.02), chest=(0.0, 1.645, 0.0), head=(0.0, 2.145, -0.05), look=(6, -9, 4),
               foot_r=(0.13, 0.05, 20), foot_l=(-0.13, -0.10, -10), shoulder=0.202, bulk=0.93, waist=0.95)
    m = c.m
    c.legs("#5a5046", "#6b4527", cuff="#8a5d36", boot_h=0.30)
    c.torso("#e4d8bc", open_v=(0.05, 1.63), inner="#dba983")
    c.neck()
    c.arm_to("r", (0.10, 1.60, -0.235), (1.0, -0.7, 0.2))
    c.arm_to("l", (-0.27, 1.10, -0.10), (0.7, -0.3, 0.8))
    c.sleeve("r", "#e4d8bc", puff=0.014, cuff=(0.05, "#8a5d36"))
    c.sleeve("l", "#e4d8bc", puff=0.014, cuff=(0.05, "#8a5d36"))
    c.hand("r", "grip", axis=(0.55, 1, 0.1), palm=(-0.3, 0, 1))
    c.hand("l", "open", axis=(0, 0, 1), palm=(1, 0, 0), curl=0.5)
    c.coat_tail("#e4d8bc", y1=0.98, a=(6, 354), r=(0.150, 0.215), n=7, amp=0.022, sway=(0.0, 0.02), lining="#c9bb98", power=1.0)
    c.belt("#5c3b22", grow=1.13)
    q = m.piece(0.014, 0.018, "cloth", "ink", 1300, soft=0.004)
    n0 = c.ch + (0, 0.30, 0.01)
    q.add(torus(n0, 0.093, 0.040, (8, 0, 4), (1.1, 1.0, 1.0)), "#b5552e", "chest")
    q.add(torus(n0 + (0.0, 0.045, -0.008), 0.080, 0.034, (-4, 0, -6), (1.1, 1.0, 1.0)), "#c9683a", "chest")
    c.ribbon([n0 + (-0.07, -0.01, -0.085), n0 + (-0.095, -0.16, -0.135), n0 + (-0.085, -0.34, -0.140), n0 + (-0.10, -0.50, -0.125)], 0.105, "#b5552e", "chest", up=(0.2, 0, -1), trim=(0.10, "#e9d3a0"), amp=0.012)
    rhine_head(c, mood=-0.1, raise_=(0.25, 0.4), smile=(0.4, 0.8))
    o = c.ch
    s = m.piece(0.012, 0.006, "matte", "ink", 620)
    s.add(tube([o + (0.12, 0.275, 0.03), o + (0.075, 0.12, -0.138), o + (-0.05, -0.10, -0.142), o + (-0.150, -0.26, -0.06), o + (-0.18, -0.40, 0.04)], 0.0135, 5), "#6b4527", "chest")
    f = m.piece(0.013, 0.010, "matte", "ink", 800)
    f.add(box((-0.215, 1.09, 0.11), (0.042, 0.115, 0.125), 0.022, (0, 8, -7)), "#8a5d36", "skirt")
    f.add(box((-0.240, 1.140, 0.11), (0.032, 0.070, 0.130), 0.018, (0, 8, -7)), "#6b4527", "skirt")
    return m


def ryan():
    """雷恩：友善、樂觀又沉穩。一手抓著後腦勺苦笑，另一手的小法杖沒什麼精神地垂著"""
    c = Figure("ryan", 2.4, skin="#cf9d78", hips=(-0.01, 1.19, 0.02), chest=(0.01, 1.67, 0.015), head=(0.02, 2.175, -0.03), look=(5, 7, -8),
               foot_r=(0.15, -0.09, 22), foot_l=(-0.13, 0.08, -14), shoulder=0.212, bulk=1.02, waist=1.03)
    m = c.m
    c.arm_to("r", (0.135, 2.16, 0.105), (1.0, 0.35, -0.15))
    c.arm_to("l", (-0.27, 1.17, -0.17), (0.8, -0.3, 0.8))
    uniform(c)
    c.hand("r", "open", axis=(0, 1, 0.3), palm=(-1, 0, 0), curl=0.55)
    c.hand("l", "grip", axis=(0.1, 0.6, -1), palm=(1, 0, 0))
    c.face(31, wide=1.06, long=0.98, jaw=1.06, chin=(1.10, 0.0), cheek=1.12, nose=(0.95, 1.22, 0.92, -0.25, 0.0018), eye="#6a4a2a", eye_w=1.02, eye_x=1.03, tilt=-4, lids=(0.70, 0.80), brow="#6b4522", thick=1.55, arch=1.15, mood=-0.55, raise_=(0.15, 0.55),
           lips="#a9665a", full=0.95, mouth_w=1.14, smile=(0.95, 0.70), part=0.45, blush=1.45, freckles=0)
    H = "#a87238"
    c.hair(H, [
        ([(0.03, 0.150, -0.05), (0.075, 0.150, -0.120), (0.110, 0.085, -0.125)], [0.036, 0.034, 0.006]),
        ([(-0.02, 0.155, -0.05), (-0.010, 0.170, -0.130), (0.030, 0.115, -0.160)], [0.036, 0.032, 0.005]),
        ([(-0.06, 0.145, -0.04), (-0.085, 0.145, -0.110), (-0.060, 0.085, -0.150)], [0.036, 0.032, 0.005]),
        ([(-0.09, 0.115, -0.02), (-0.125, 0.085, -0.070), (-0.118, 0.015, -0.090)], [0.034, 0.030, 0.005]),
        ([(0.095, 0.095, 0.0), (0.135, 0.050, -0.010), (0.128, -0.030, -0.018)], [0.036, 0.034, 0.006], True),
        ([(0.09, 0.090, 0.07), (0.140, 0.040, 0.095), (0.132, -0.055, 0.080)], [0.044, 0.042, 0.008], True),
        ([(0.04, 0.080, 0.13), (0.060, -0.010, 0.172), (0.060, -0.105, 0.150)], [0.050, 0.046, 0.010], True),
        ([(0.0, 0.160, 0.02), (0.045, 0.205, 0.035), (0.085, 0.185, 0.080)], [0.040, 0.034, 0.006]),
        ([(-0.03, 0.160, 0.05), (-0.075, 0.195, 0.085), (-0.105, 0.160, 0.130)], [0.040, 0.034, 0.006]),
        ([(0.01, 0.150, 0.09), (0.020, 0.170, 0.160), (-0.010, 0.110, 0.195)], [0.042, 0.036, 0.006])], wild=0.012)
    g = c.grip["l"]
    d = unit((-0.05, -0.62, -1.0))
    w = m.piece(0.0075, 0.008, "wood", "ink", 380)
    w.add(tube([g - d * 0.08, g + d * 0.10, g + d * 0.33], [0.014, 0.012, 0.007], 3), "#a07a48", "hand_l")
    return m


def goda():
    """哥達：機械師。捲起的袖子、皮圍裙、推到額頭上的護目鏡；話不多，眼睛都在手上那顆電池"""
    c = Figure("goda", 2.3, skin="#b98a68", hips=(0.0, 1.10, 0.03), chest=(0.0, 1.57, -0.02), head=(0.01, 2.055, -0.10), look=(-11, -12, 3),
               foot_r=(0.17, 0.02, 24), foot_l=(-0.17, -0.02, -22), shoulder=0.238, bulk=1.12, waist=1.10)
    m = c.m
    c.legs("#4b4640", "#2f2521", cuff="#5d4a38", boot_h=0.30)
    c.torso("#8d8a7c", open_v=(0.05, 1.62), inner="#b98a68")
    c.neck()
    c.arm_to("r", (0.33, 1.27, -0.38), (0.9, -0.6, 0.3))
    c.arm_to("l", (-0.17, 1.40, -0.40), (0.9, -0.8, 0.2))
    for s in "rl":
        c.sleeve(s, "#8d8a7c", r=(0.080, 0.062, 0.050), bare="#b98a68")
        sh, el, wr = c.arm[s]
        q = m.piece(0.014, 0.010, "cloth", "ink", 360)
        q.add(torus(el + (wr - el) * 0.06, 0.060, 0.022, None), "#7b786a", "fore_" + s)
    # 皮圍裙：胸片、下襬、口袋與燒痕
    a = m.piece(0.017, 0.02, "matte", "ink", 1500, soft=0.004)
    a.add(poly(c.ch + (0, -0.02, -0.150), [(-0.115, 0.17), (0.115, 0.17), (0.165, -0.19), (-0.165, -0.19)], 0.014, (-3, 0, 0), r=0.01), "#7a4e2e", "chest")
    def fall(U, V):
        x = (U - 0.5) * (0.40 + 0.10 * V)
        return np.stack([x, 1.20 - 0.62 * V, -0.150 - 0.030 * V + 0.35 * x * x + 0.012 * folds(U, 4, 3) * V], -1), folds(U, 4, 3) * V
    cloth(m, fall, "#7a4e2e", "#4e311d", 34, 12, bone="skirt", trim=(0.05, "#4e311d"), side=(0.05, "#4e311d"), th=0.012, mat="matte")
    b = m.piece(0.012, 0.008, "matte", "ink", 460)
    b.add(box((0.10, 0.93, -0.205), (0.070, 0.055, 0.018), 0.012, (4, 0, 0)), "#5f3b22", "skirt")
    for s in (1, -1):
        b.add(tube([c.ch + (0.105 * s, 0.14, -0.155), c.ch + (0.115 * s, 0.28, -0.03), c.ch + (0.05 * s, 0.26, 0.14)], 0.014, 4), "#5f3b22", "chest")
    w = m.piece(0.009, 0.004, "metal", "ink", 420)
    w.add(tube([(0.085, 0.94, -0.225), (0.080, 1.08, -0.215)], 0.011), "#8d919c", "skirt")
    w.add(torus((0.079, 1.105, -0.214), 0.024, 0.010, (90, 0, 0)), "#8d919c", "skirt")
    w.add(tube([(0.130, 0.94, -0.222), (0.136, 1.05, -0.212)], [0.008, 0.012]), GOLD, "skirt")
    c.belt("#3a2618", grow=1.12)
    c.face(33, wide=1.08, long=1.02, jaw=1.14, chin=(1.2, 0.002), cheek=1.05, nose=(1.08, 1.30, 1.12, 0.35, -0.0016), eye="#4f5b52", eye_w=0.96, tilt=-1, lids=(0.72, 0.66), bags=0.55, brow="#2b211d", thick=1.7, arch=0.8, mood=0.25, raise_=(0.0, 0.25),
           lips="#94604f", full=0.85, smile=(0.05, 0.25), age=0.45, blush=0.9, stubble="#3a2e2a")
    H = "#33272a"
    c.hair(H, [
        ([(0.04, 0.155, 0.0), (0.085, 0.205, 0.00), (0.145, 0.205, 0.03)], [0.036, 0.028, 0.004]),
        ([(-0.03, 0.160, 0.0), (-0.060, 0.220, 0.02), (-0.120, 0.235, 0.05)], [0.036, 0.028, 0.004]),
        ([(0.0, 0.160, 0.05), (0.020, 0.225, 0.08), (0.010, 0.245, 0.14)], [0.038, 0.028, 0.004]),
        ([(0.105, 0.080, 0.02), (0.138, 0.030, 0.035), (0.136, -0.055, 0.045)], [0.036, 0.032, 0.005], True),
        ([(0.05, 0.080, 0.13), (0.075, -0.010, 0.170), (0.090, -0.090, 0.165)], [0.048, 0.042, 0.006], True),
        ([(0.0, 0.110, 0.13), (-0.02, 0.050, 0.190), (-0.03, -0.050, 0.180)], [0.048, 0.040, 0.006])])
    g = Head(c, 0.009, 0.004, "metal", "ink", 900)                       # 護目鏡
    for s in (1, -1):
        g.add(torus((0.046 * s, 0.118, -0.122), 0.034, 0.0105, (62, 14 * s, 0)), "#a8713c")
    g.add(tube([(-0.012, 0.122, -0.140), (0.012, 0.122, -0.140)], 0.008), "#a8713c")
    l = Head(c, 0.009, 0.0, "gloss", "ink", 260)
    for s in (1, -1):
        l.add(ell((0.046 * s, 0.119, -0.124), (0.030, 0.030, 0.008), (-28, 14 * s, 0)), "#4f8fa8")
    st = Head(c, 0.010, 0.0, "matte", "ink", 400)
    st.add(tube([(0.080, 0.112, -0.105), (0.128, 0.092, -0.02), (0.120, 0.070, 0.08)], 0.011, 5), "#3a2618", mirror=True)
    c.hand("r", "point", axis=(1, 0, 0), palm=(0, -1, 0))
    c.hand("l", "open", axis=(1, 0, 0), palm=(0, 1, 0), curl=0.65)
    o = c.arm["l"][2] + (0.02, 0.055, -0.085)                              # 手上的電池
    t = m.piece(0.0095, 0.004, "metal", "ink", 520)
    for y in (0.0, 0.150):
        t.add(lathe(o + (0, y, 0), [(0.046, 0.0), (0.046, 0.022)]), "#a8713c", "hand_l")
    t.add(cap(o + (0, 0.17, 0), o + (0, 0.20, 0), 0.013), GOLD, "hand_l")
    e = m.piece(0.0095, 0.0, "glow", "ink", 300, param=0.45)
    e.add(lathe(o + (0, 0.022, 0), [(0.038, 0.0), (0.038, 0.128)]), "#58b4f0", "hand_l")
    return m


def challenger():
    """出聲挑戰的學生：下巴抬著、斗篷甩到肩後，剛從袖口抽出來的魔杖在指間亮了一下"""
    c = Figure("challenger", 2.42, skin="#e6c3a4", hips=(0.03, 1.205, 0.02), chest=(-0.01, 1.685, 0.03), head=(-0.02, 2.195, 0.01), look=(12, -14, 6),
               foot_r=(0.19, -0.12, 30), foot_l=(-0.11, 0.10, -26), shoulder=0.208, bulk=0.95, waist=0.92)
    m = c.m
    c.arm_to("r", (0.31, 1.70, -0.36), (0.9, -0.9, 0.2))
    c.arm_to("l", (-0.185, 1.235, -0.02), (1.2, 0.1, 0.35))
    uniform(c, vest="#3c4a70", tie="#a8782a", trousers="#2c2c38", cape_a=(96, 330), wind=(0.05, 0.16))
    c.hand("r", "grip", axis=(-0.45, 1, -0.35), palm=(-1, 0, 0))
    c.hand("l", "fist", axis=(0, 0, 1), palm=(1, 0, 0))
    c.face(35, wide=0.95, long=1.05, jaw=0.92, chin=(0.85, 0.003), cheek=1.10, hollow=0.35, nose=(1.05, 0.88, 1.08, -0.15, 0.0014), eye="#4d6f8f", eye_w=1.02, tilt=5, lids=(0.66, 0.78), brow="#8a6a3a", thick=0.95, arch=1.5, mood=0.15, raise_=(-0.1, 0.85),
           lips="#b4706a", full=0.8, mouth_w=1.02, smile=(0.95, -0.05), part=0.15, blush=0.8)
    H = "#caa25c"
    c.hair(H, swept((-0.080, -0.042, -0.004, 0.038), 0.178, -0.02, 0.036) + [
        ([(0.070, 0.130, -0.085), (0.118, 0.110, -0.110), (0.128, 0.020, -0.105)], [0.030, 0.028, 0.004]),
        ([(0.055, 0.145, -0.090), (0.085, 0.125, -0.140), (0.098, 0.045, -0.140)], [0.024, 0.020, 0.003]),
        ([(0.106, 0.070, -0.010), (0.124, 0.010, 0.012), (0.118, -0.070, 0.020)], [0.026, 0.024, 0.004], True),
        ([(0.05, 0.040, 0.14), (0.055, -0.060, 0.156), (0.045, -0.150, 0.140)], [0.048, 0.042, 0.008], True)])
    g = c.grip["r"]
    d = unit((-0.40, 1.0, -0.55))
    w = m.piece(0.0070, 0.006, "gloss", "ink", 520)                       # 魔杖：短、直、上了漆
    w.add(tube([g - d * 0.07, g + d * 0.05, g + d * 0.25], [0.012, 0.0105, 0.006], 3), "#5a1f2a", "hand_r")
    k = m.piece(0.0070, 0.003, "metal", "ink", 260)
    for t in (-0.075, 0.045, 0.075):
        k.add(ell(g + d * t, 0.0145 if t < 0 else 0.0125), GOLD, "hand_r")
    e = m.piece(0.008, 0.003, "glow", "ink", 220, param=0.7)
    e.add(ell(g + d * 0.268, 0.019), "#7fd4ff", "hand_r")
    r = m.piece(0.007, 0.002, "metal", "ink", 160)
    r.add(ell(c.ch + (-0.115, 0.10, -0.142), (0.024, 0.030, 0.008)), GOLD, "chest")
    return m


def arcane_sparrow():
    """萊茵陪著雷恩弄了好久才成形的麻雀"""
    m = Model("arcane_sparrow", 0.55, "bird", True, weld=0.04, wide=0.9)
    m.bone("hips", "root", (0, 0.30, 0))
    m.bone("head", "hips", (0, 0.39, -0.10))
    m.bone("jaw", "head", (0, 0.395, -0.19))
    m.bone("fan", "hips", (0, 0.29, 0.13))
    m.bone2("wing1", "hips", (0.06, 0.34, -0.02))
    m.bone2("wing2", "wing1_", (0.21, 0.37, -0.02))
    p = m.piece(0.0125, 0.03, "fur", "mana", 2400, soft=0.02)
    p.add(ell((0, 0.30, 0.0), (0.098, 0.100, 0.135), (14, 0, 0)), BODY, "hips")
    p.add(ell((0, 0.405, -0.115), (0.078, 0.076, 0.080)), BODY, "head", 0.05)
    p.add(tube([(0, 0.395, -0.18), (0, 0.385, -0.235)], [0.024, 0.004]), (0.95, 0.1, 0.0), "head", 0.01)
    for x in (-0.03, 0.0, 0.03):
        wisp(p, [(x, 0.28, 0.10), (x * 1.8, 0.27, 0.20), (x * 2.6, 0.26 + abs(x), 0.30)], [0.034, 0.028, 0.004], "fan", 0.7, 0.02)
    for i in range(5):
        t = i / 4
        a = np.array((0.07 + 0.23 * t, 0.345 + 0.03 * t, -0.03))
        d = unit((0.25 + 0.8 * t, 0.02, 0.9 - 0.4 * t))
        l = 0.17 - 0.03 * t
        p.add(tube([a, a + d * l * 0.6, a + d * l], [0.030, 0.024, 0.004]), (0.55 + 0.08 * i, 0.35 + 0.3 * t, 0.2), "wing1_r" if t < 0.5 else "wing2_r", 0.012, mirror=True)
    p.add(tube([(0.05, 0.345, -0.05), (0.20, 0.375, -0.07), (0.31, 0.370, -0.04)], [0.034, 0.024, 0.010], 4), BODY, lambda P: (lambda t: {"wing1_r": 1 - t, "wing2_r": t})(smooth(0.16, 0.25, P[:, 0])), mirror=True)
    q = m.piece(0.006, 0.002, "glow", "star", 160)
    q.add(ell((0.056, 0.425, -0.165), 0.013), "#eafcff", "head", mirror=True)
    stars(m, p, [[(0.01, 0.43, -0.12, 0.7), (0.01, 0.36, -0.06, 0.8), (0.01, 0.31, 0.03, 0.9), (0.01, 0.28, 0.10, 0.6)]], big=0.012, line=0.0035)
    return m


def horse():
    """拉車的栗色馬"""
    o = dict(hip=(1.02, 0.46), chest=(1.05, -0.32), body=(0.215, 0.195, 0.235), neck=(1.50, -0.66, 0.105), head=(1.62, -0.76, 0.130), snout=(0.24, 0.085, 0.066, 0.10),
             spread=(0.13, 0.135), leg=(0.115, 0.042, 0.062), foot_len=1.0, head_w=0.80, eye=0.026, eye_x=0.72, eye_f=0.35)
    m, p = quad("horse", 2.0, o, False, "#7a4a2c", "#3a2a22", "#93603a", "fur", 5200)
    ears(m, p, o, "leaf", 0.13, "#7a4a2c", "#5a3622")
    eyes(m, o, "#1a1218", 0.026, False, 0.35, 0.2, 0.72)
    tail(m, p, [(0, 1.16, 0.66), (0, 1.02, 0.82), (0, 0.62, 0.88), (0, 0.34, 0.86)], [0.050, 0.070, 0.062, 0.010], ["#2f221e", "#2f221e", "#2f221e"])
    for i in range(7):
        t = i / 6
        y, z = 1.74 - 0.50 * t, -0.72 + 0.46 * t
        p.add(tube([(0, y + 0.02, z + 0.04), (0.05, y - 0.03, z + 0.13), (0.075, y - 0.17, z + 0.12)], [0.034, 0.036, 0.006], 3), "#2f221e", "neck", 0.02)
    h = m.piece(0.012, 0.006, "matte", "ink", 1000)
    h.add(torus((0, 1.16, -0.43), 0.232, 0.040, (62, 0, 0), (1.0, 1.0, 1.25)), "#33221a", "chest")
    h.add(tube([(0.215, 1.10, -0.30), (0.235, 1.02, 0.30), (0.225, 0.98, 0.95)], 0.017, 5), "#33221a", "hips", mirror=True)
    h.add(tube([(0.115, 1.56, -1.02), (0.128, 1.64, -0.86), (0.110, 1.74, -0.72)], 0.011, 4), "#33221a", "head", mirror=True)
    return m


# ---------------------------------------------------------------- 首都

SLATE = "#3f5276"


def turret(m, x, z, r, h, roof, rnd, flag=True, col=STONE):
    """圓塔：錐頂、垛口與旗"""
    p = m.piece(0.045, 0.02, "stone", "ink", 900)
    p.add(lathe((x, 0, z), [(r * 1.12, 0.0), (r, 0.18), (r * 0.97, h - 0.20), (r * 1.18, h - 0.06), (r * 1.18, h + 0.04)]), shade(col, rnd.uniform(0.88, 1.02)))
    q = m.piece(0.045, 0.01, "matte", "ink", 520)
    q.add(lathe((x, h + 0.02, z), [(r * 1.26, 0.0), (r * 0.62, roof * 0.50), (0.02, roof)]), shade(SLATE, rnd.uniform(0.85, 1.12)))
    for i in range(3):
        a = np.radians(-90 + (i - 1) * 42)
        y = h * rnd.uniform(0.45, 0.80)
        put(m, block((x + np.cos(a) * r * 0.99, y, z + np.sin(a) * r * 0.99), (0.035, 0.10, 0.035), 0.012, "#2f3148", (0, -np.degrees(a) - 90, 0)), "matte")
    if flag:
        t = h + roof
        put(m, block((x, t + 0.14, z), (0.012, 0.20, 0.012), 0.004, "#4a3626"), "wood")
        w = rnd.uniform(0.30, 0.38)
        put(m, prism([(x, t + 0.34), (x + w, t + 0.28), (x + w * 0.72, t + 0.21), (x + w, t + 0.13), (x, t + 0.10)], z - 0.012, z + 0.012, 0.004, "#2a4a8a"), "cloth")


def curtain(m, x0, x1, z, h, rnd, th=0.14):
    """城牆與垛口"""
    n = max(int((x1 - x0) / 0.62), 1)
    for i in range(n):
        for j in range(3):
            w = (x1 - x0) / n
            put(m, block((x0 + (i + 0.5) * w, h * (j + 0.5) / 3, z + rnd.uniform(-0.008, 0.008)), (w / 2 - 0.006, h / 6 - 0.006, th), 0.018, shade(mix(STONE, "#8f8aa0", rnd.random() * 0.3), rnd.uniform(0.84, 1.03))))
    k = int((x1 - x0) / 0.24)
    for i in range(k):
        put(m, block((x0 + (i + 0.5) * (x1 - x0) / k, h + 0.06, z), (0.07, 0.07, th * 0.9), 0.015, shade(STONE, rnd.uniform(0.92, 1.05))))


def castle():
    """石堡：城牆圍起的魔法學院，上面高掛著整齊的旗幟"""
    m, rnd = scenery("castle", 6.0, weld=0.0), random.Random(12)
    p = m.piece(0.09, 0.10, "stone", "ink", 900)                          # 小丘
    p.add(ell((0, -0.55, 0.9), (5.4, 0.95, 2.4)), "#8c8a62")
    # 主堡
    for x, z, w, d, h in ((0, 1.1, 1.05, 0.7, 2.9), (-1.35, 1.0, 0.55, 0.55, 2.1), (1.45, 1.05, 0.62, 0.55, 2.3)):
        for j in range(int(h / 0.42)):
            for i in range(3):
                put(m, block((x + (i - 1) * w * 0.667, 0.21 + j * 0.42, z + rnd.uniform(-0.01, 0.01)), (w / 3 - 0.006, 0.204, d), 0.02, shade(mix(STONE, "#8f8aa0", rnd.random() * 0.3), rnd.uniform(0.86, 1.05))))
        y = int(h / 0.42) * 0.42
        put(m, prism([(x - w - 0.10, y), (x + w + 0.10, y), (x, y + w * 0.95)], z - d - 0.05, z + d + 0.05, 0.03, shade(SLATE, rnd.uniform(0.9, 1.1))), "matte")
        for i in range(2):
            for s in (-1, 1):
                put(m, block((x + s * w * 0.42, y - 0.55 - i * 0.75, z - d - 0.005), (0.07, 0.17, 0.02), 0.012, "#e8d79a" if rnd.random() < 0.35 else "#2f3148"), "matte")
    turret(m, 0.0, 1.7, 0.42, 4.1, 1.25, rnd)
    turret(m, -0.95, 0.75, 0.27, 3.35, 0.95, rnd)
    turret(m, 1.02, 0.80, 0.29, 3.05, 0.90, rnd)
    turret(m, -2.15, 1.2, 0.32, 2.75, 0.95, rnd)
    turret(m, 2.35, 1.3, 0.34, 2.95, 1.0, rnd)
    # 外牆與角塔
    curtain(m, -3.4, -0.62, -0.55, 1.05, rnd)
    curtain(m, 0.62, 3.4, -0.55, 1.05, rnd)
    turret(m, -3.45, -0.5, 0.36, 1.75, 0.80, rnd)
    turret(m, 3.45, -0.5, 0.36, 1.85, 0.80, rnd)
    turret(m, -0.60, -0.60, 0.27, 1.70, 0.66, rnd)
    turret(m, 0.60, -0.60, 0.27, 1.70, 0.66, rnd)
    put(m, block((0, 1.15, -0.55), (0.36, 0.30, 0.15), 0.03, shade(STONE, 0.98)))
    put(m, prism([(-0.24, 0), (0.24, 0), (0.24, 0.55), (0, 0.88), (-0.24, 0.55)], -0.74, -0.40, 0.02, "#3a2c26"), "wood")
    return m


def house(name, seed, w, plaster, roof, floors=2):
    """首都街上的木筋房：石砌底層、出挑的樓層、陡屋頂"""
    m, rnd = scenery(name, 6.0), random.Random(seed)
    d, y = 1.6, 0.0
    courses(m, rnd, -w / 2, w / 2, 0.0, 1.9, z=-d + 0.2, depth=0.2, hole=lambda y: 0.52 if y < 1.62 else 0.0)
    put(m, block((0, 0.95, 0.15), (w / 2 - 0.05, 0.94, d - 0.25), 0.05, shade(STONE, 0.72)))
    put(m, prism([(-0.40, 0), (0.40, 0), (0.40, 1.28), (0, 1.55), (-0.40, 1.28)], -d - 0.02, -d + 0.25, 0.02, "#6d4527"), "wood")
    put(m, block((0.27, 0.80, -d - 0.05), (0.03, 0.03, 0.03), 0.01, GOLD), "metal")
    y = 1.9
    over = 0.16
    B = "#4a3324"
    for f in range(floors):
        W2, D2, h = w / 2 + over * (f + 1) * 0.6, d + over * (f + 1), 1.55
        put(m, block((0, y + h / 2, 0), (W2, h / 2, D2), 0.03, shade(plaster, rnd.uniform(0.95, 1.03))), "paper" if False else "matte")
        zf = -D2 - 0.03
        for yy in (y + 0.06, y + h - 0.06):
            put(m, block((0, yy, zf), (W2 + 0.03, 0.075, 0.05), 0.015, shade(B, rnd.uniform(0.9, 1.15))), "wood")
        n = 4 if w > 3.2 else 3
        for i in range(n + 1):
            put(m, block((-W2 + 2 * W2 * i / n, y + h / 2, zf), (0.06, h / 2, 0.05), 0.015, shade(B, rnd.uniform(0.9, 1.15))), "wood")
        for s in (1, -1):                                              # 側面的木筋
            for i in range(3):
                put(m, block((s * (W2 + 0.03), y + h / 2, -D2 + 2 * D2 * i / 2), (0.05, h / 2, 0.06), 0.015, B), "wood")
            put(m, block((s * (W2 + 0.03), y + h - 0.06, 0), (0.05, 0.075, D2), 0.015, B), "wood")
        for i in range(n):
            cx = -W2 + 2 * W2 * (i + 0.5) / n
            if (i + f + seed) % 3 == 1:                                # 斜撐
                for s in (1, -1):
                    put(m, block((cx, y + h / 2, zf), (0.05, h * 0.52, 0.04), 0.012, shade(B, 1.1), (0, 0, 32 * s)), "wood")
                continue
            lit = rnd.random() < 0.4
            put(m, block((cx, y + h * 0.54, zf + 0.01), (0.25, 0.36, 0.03), 0.012, "#efdca0" if lit else "#7f97a8"), "glow" if lit else "gloss", param=0.0)
            for a, b, hw, hh in ((0, 0, 0.025, 0.36), (0, 0.05, 0.25, 0.022), (0, -0.39, 0.32, 0.045), (0, 0.38, 0.28, 0.035)):
                put(m, block((cx + a, y + h * 0.54 + b, zf - 0.03), (hw, hh, 0.035), 0.010, B), "wood")
            if rnd.random() < 0.6:                                     # 窗台花
                q = m.piece(0.035, 0.03, "matte", "ink", 260)
                for k in range(5):
                    q.add(ell((cx - 0.22 + k * 0.11, y + h * 0.54 - 0.30, zf - 0.09), 0.065), rnd.choice(["#6f8a45", "#5d7a3e", "#c2503c", "#d8a83c"]))
        y += h
    W2, D2 = w / 2 + over * floors * 0.6, d + over * floors
    H = w * 0.62
    put(m, prism([(-W2 + 0.02, y), (W2 - 0.02, y), (0, y + H)], -D2 + 0.02, D2 - 0.02, 0.02, plaster), "matte")
    ang = np.degrees(np.arctan2(H + 0.05, W2))
    L = np.hypot(H, W2) / 2 + 0.16
    for s in (1, -1):
        for i in range(5):
            t = (i + 0.5) / 5
            put(m, block((s * W2 * (1 - t) * 1.03, y + H * t + 0.07 + 0.02 * (i % 2), 0), (L / 5 + 0.035, 0.055, D2 + 0.22), 0.02, shade(roof, rnd.uniform(0.85, 1.12)), (0, 0, -s * ang)), "matte")
        put(m, block((s * W2 / 2, y + H / 2 - 0.02, -D2 - 0.12), (L - 0.06, 0.075, 0.04), 0.015, B, (0, 0, -s * ang)), "wood")
    put(m, block((0, y + 0.42, -D2 - 0.02), (0.17, 0.22, 0.03), 0.012, "#efdca0"), "glow")
    put(m, block((w * 0.24, y + H * 0.85, 0.3), (0.20, 0.55, 0.20), 0.04, shade(STONE, 0.8)))
    return m


def stall():
    """街邊的小攤：條紋棚子下堆著蔬果"""
    m, rnd = scenery("stall", 2.5), random.Random(4)
    for x in (-1.0, 1.0):
        for z, h in ((-0.55, 1.95), (0.55, 2.30)):
            put(m, block((x, h / 2, z), (0.045, h / 2, 0.045), 0.012, "#6a472b"), "wood")
    for i in range(8):
        put(m, block((-1.05 + 0.15 + i * 0.30, 2.18, -0.04), (0.148, 0.022, 0.74), 0.01, "#b5402f" if i % 2 else "#efe4c8", (-17, 0, 0)), "cloth")
        put(m, prism([(-1.05 + i * 0.30, 1.97), (-0.75 + i * 0.30, 1.97), (-0.90 + i * 0.30, 1.77)], -0.765, -0.745, 0.004, "#b5402f" if i % 2 else "#efe4c8"), "cloth")
    put(m, block((0, 0.86, 0), (1.08, 0.04, 0.56), 0.015, "#7c5636"), "wood")
    for i in range(6):
        put(m, block((-0.90 + i * 0.36, 0.43, -0.50), (0.17, 0.40, 0.025), 0.012, shade("#7c5636", rnd.uniform(0.85, 1.1))), "wood")
    q = m.piece(0.028, 0.004, "gloss", "ink", 1500)
    for k, (cx, cols) in enumerate(((-0.68, ["#b8303a", "#c8483a"]), (0.0, ["#d8a030", "#e0b84a"]), (0.68, ["#6a9a3a", "#5d8434"]))):
        put(m, block((cx, 0.95, -0.02), (0.30, 0.07, 0.38), 0.015, "#5f3f26", (-10, 0, 0)), "wood")
        for i in range(3):
            for j in range(4):
                q.add(ell((cx - 0.19 + i * 0.19, 1.05 + rnd.uniform(0, 0.03) + j * 0.035, -0.28 + j * 0.17), 0.088), rnd.choice(cols))
    return m


def carriage():
    """載他進城的馬車"""
    m, rnd = scenery("carriage", 2.5), random.Random(7)
    b = m.piece(0.032, 0.05, "wood", "ink", 2400, soft=0.01)
    b.add(box((0, 1.42, 0), (0.66, 0.62, 0.92), 0.12), "#6b2f2a")
    b.add(box((0, 0.98, 0), (0.56, 0.30, 0.78), 0.14), "#5a2622")
    r = m.piece(0.030, 0.02, "matte", "ink", 900)
    r.add(ell((0, 2.05, 0), (0.76, 0.16, 1.03)), "#2f2622")
    r.add(box((0, 1.12, -1.15), (0.52, 0.05, 0.20), 0.03), "#33241c")
    r.add(box((0, 0.80, -1.25), (0.50, 0.035, 0.26), 0.02, (-24, 0, 0)), "#33241c")
    for s in (1, -1):
        for z in (-0.52, 0.0, 0.52):                                     # 車窗；中間那扇是門
            put(m, block((s * 0.665, 1.62, z), (0.02, 0.26, 0.19), 0.02, "#9db4bd"), "gloss")
            for a, c, hy, hz in ((0.28, 0, 0.025, 0.22), (-0.28, 0, 0.025, 0.22), (0, 0.205, 0.28, 0.022), (0, -0.205, 0.28, 0.022)):
                put(m, block((s * 0.682, 1.62 + a, z + c), (0.024, hy, hz), 0.010, GOLD), "metal")
        for z in (-0.24, 0.24):
            put(m, block((s * 0.675, 1.22, z), (0.014, 0.62, 0.014), 0.006, GOLD), "metal")
        put(m, block((s * 0.69, 1.22, 0.17), (0.03, 0.02, 0.05), 0.008, GOLD), "metal")
        g = m.piece(0.022, 0.004, "glow", "ink", 160, param=0.2)
        g.add(box((s * 0.74, 1.72, -0.90), (0.065, 0.10, 0.065), 0.02), "#ffdf8e")
        put(m, block((s * 0.74, 1.85, -0.90), (0.085, 0.022, 0.085), 0.01, "#2f2622"), "metal")
        for z, R in ((-0.88, 0.44), (0.78, 0.60)):
            w = m.piece(0.028, 0.004, "wood", "ink", 900)
            w.add(torus((s * 0.80, R, z), R - 0.05, 0.048, (0, 0, 90)), "#7c5636")
            w.add(ell((s * 0.82, R, z), (0.09, 0.085, 0.085)), "#4a3324")
            for i in range(8):
                a = np.pi / 4 * i + 0.2
                w.add(cap((s * 0.80, R, z), (s * 0.80, R + np.sin(a) * (R - 0.05), z + np.cos(a) * (R - 0.05)), 0.022), "#7c5636")
    a = m.piece(0.030, 0.0, "wood", "ink", 500)
    for z, R in ((-0.88, 0.44), (0.78, 0.60)):
        a.add(cap((-0.80, R, z), (0.80, R, z), 0.040), "#4a3324")
    for s in (1, -1):
        a.add(cap((s * 0.36, 0.72, -1.1), (s * 0.36, 0.95, -3.2), 0.032), "#6a472b")
    return m


def coach_window():
    """坐在車廂裡看出去的那面車窗：窗框、簾子、皮椅背。窗口寬 2.3、高 1.5，中心在 (0, 1.55)"""
    m, rnd = scenery("coach_window", 3.4), random.Random(3)
    P, G = "#6b3a2a", GOLD
    for x in (-2.2, 2.2):
        for i in range(4):
            put(m, block((x + (i - 1.5) * 0.505, 1.55, 0), (0.248, 1.9, 0.07), 0.02, shade(P, rnd.uniform(0.86, 1.06))), "wood")
    for i in range(5):
        x = (i - 2) * 0.48
        put(m, block((x, 0.22, 0), (0.236, 0.56, 0.07), 0.02, shade(P, rnd.uniform(0.86, 1.06))), "wood")
        put(m, block((x, 2.95, 0), (0.236, 0.62, 0.07), 0.02, shade(P, rnd.uniform(0.86, 1.06))), "wood")
    for y in (0.78, 2.32):
        put(m, block((0, y, 0.09), (1.30, 0.07, 0.09), 0.025, G), "metal")
    for x in (-1.19, 1.19):
        put(m, block((x, 1.55, 0.09), (0.07, 0.80, 0.09), 0.025, G), "metal")
    put(m, block((0, 0.66, 0.17), (1.36, 0.045, 0.16), 0.02, "#7c4a32"), "wood")
    for s in (1, -1):                                                    # 束起來的簾子
        def fall(U, V, s=s):
            pin = np.interp(V, [0, 0.45, 0.62, 1.0], [0.62, 0.42, 0.20, 0.34])
            x = s * (1.32 - pin * (1 - U))
            return np.stack([x, 2.44 - 1.85 * V, 0.20 + 0.055 * folds(U, 6, 4)], -1), folds(U, 6, 4)
        cloth(m, fall, "#2a4272", "#1b2c54", 60, 18, bone="root", trim=(0.05, G), th=0.012, flip=s < 0)
        put(m, block((s * 1.20, 1.30, 0.26), (0.15, 0.035, 0.05), 0.02, G, (0, 0, 8 * s)), "metal")
    r = m.piece(0.03, 0.01, "metal", "ink", 300)
    r.add(cap((-1.45, 2.46, 0.20), (1.45, 2.46, 0.20), 0.028), G)
    return m


# ---------------------------------------------------------------- 校舍

def grand_stair():
    """學院門口的石階：寬 7，六階，頂上是平台"""
    m, rnd = scenery("grand_stair", 1.4), random.Random(6)
    n, h, d = 6, 0.20, 0.42
    for i in range(n):
        for j in range(6):
            w = 7.0 / 6
            z1 = 3.6
            z0 = -n * d / 2 + i * d
            put(m, block((-3.5 + (j + 0.5) * w, h * (i + 0.5), (z0 + z1) / 2), (w / 2 - 0.006, h / 2, (z1 - z0) / 2), 0.022, shade(mix(STONE, "#8f8aa0", rnd.random() * 0.25), rnd.uniform(0.88, 1.05))))
    for s in (1, -1):
        for i in range(3):
            put(m, block((s * 3.78, 0.35 + i * 0.34, -0.95 + i * 0.86), (0.26, 0.36 + i * 0.34, 0.42), 0.05, shade(STONE, rnd.uniform(0.85, 1.0))))
            put(m, block((s * 3.78, 0.76 + i * 0.68, -0.95 + i * 0.86), (0.32, 0.06, 0.45), 0.03, shade(STONE, 1.05)))
    return m


def school_gate():
    """學院正門：雙扇木門開著，尖拱上掛校徽"""
    m, rnd = scenery("school_gate", 7.2), random.Random(15)
    hw, ys = 1.7, 3.2
    R = hw * 1.9
    top = ys + np.sqrt(R ** 2 - (R - hw) ** 2)
    hole = lambda y: hw + 0.10 if y < ys else (max(np.sqrt(max(R ** 2 - (y - ys) ** 2, 0)) - (R - hw), 0) + (0.10 if y < top else 0.0))
    courses(m, rnd, -4.0, 4.0, 0.0, 7.2, depth=0.40, hole=hole)
    a1 = np.arccos((R - hw) / R)
    t = np.linspace(0, a1, 8)
    t2 = np.linspace(0, np.arccos((R - hw) / (R + 0.42)), 8)
    A = np.column_stack([-(R - hw) + R * np.cos(t), ys + R * np.sin(t)])
    B = np.column_stack([-(R - hw) + (R + 0.42) * np.cos(t2), ys + (R + 0.42) * np.sin(t2)])
    for s in (1, -1):
        for i in range(7):
            q = [(s * A[i][0], A[i][1]), (s * B[i][0], B[i][1]), (s * B[i + 1][0], B[i + 1][1]), (s * A[i + 1][0], A[i + 1][1])]
            put(m, prism(q, -0.62, 0.30, 0.04, shade(STONE, rnd.uniform(0.94, 1.10))))
        y = 0.0
        while y < ys - 0.01:
            put(m, block((s * (hw + 0.21), y + 0.32, -0.16), (0.21, 0.31, 0.46), 0.04, shade(STONE, rnd.uniform(0.94, 1.10))))
            y += 0.64
        for i in range(4):                                                # 往裡開的門扇
            put(m, block((s * (hw - 0.10), 1.65, 0.62 + i * 0.36), (0.055, 1.62, 0.175), 0.015, shade("#6d4527", rnd.uniform(0.85, 1.1))), "wood")
        for y in (0.6, 2.6):
            put(m, block((s * (hw - 0.17), y, 1.15), (0.02, 0.07, 0.66), 0.01, "#3b3742"), "metal")
    put(m, prism([(-0.55, 6.62), (0.55, 6.62), (0.55, 6.02), (0.0, 5.42), (-0.55, 6.02)], -0.62, -0.42, 0.05, "#2a4272"), "gloss")
    put(m, prism([(-0.66, 6.74), (0.66, 6.74), (0.66, 5.98), (0.0, 5.28), (-0.66, 5.98)], -0.54, -0.40, 0.05, GOLD), "metal")
    g = m.piece(0.03, 0.01, "metal", "ink", 420)                         # 盾上的塔與星
    g.add(box((0, 5.98, -0.66), (0.13, 0.20, 0.04), 0.02), GOLD)
    for x in (-0.11, 0.0, 0.11):
        g.add(box((x, 6.20, -0.66), (0.035, 0.06, 0.04), 0.01), GOLD)
    g.add(poly((0, 6.42, -0.66), [(0, 0.11), (0.03, 0.03), (0.11, 0), (0.03, -0.03), (0, -0.11), (-0.03, -0.03), (-0.11, 0), (-0.03, 0.03)], 0.03), "#f0dc98")
    return m


def hall_table():
    """餐廳的長桌：兩側長凳、燭台、盤子和還冒著熱氣的菜"""
    m, rnd = scenery("hall_table", 1.4), random.Random(9)
    for i in range(4):
        put(m, block((0, 0.92, -0.33 + i * 0.22), (2.3, 0.045, 0.106), 0.015, shade("#7c5636", rnd.uniform(0.88, 1.08))), "wood")
    for x in (-1.85, 0, 1.85):
        put(m, block((x, 0.45, 0), (0.07, 0.44, 0.30), 0.02, "#5f3f26"), "wood")
        put(m, block((x, 0.05, 0), (0.09, 0.05, 0.42), 0.02, "#55371f"), "wood")
    for s in (1, -1):
        put(m, block((0, 0.50, s * 0.86), (2.2, 0.04, 0.16), 0.015, shade("#7c5636", 0.92)), "wood")
        for x in (-1.7, 1.7):
            put(m, block((x, 0.24, s * 0.86), (0.06, 0.24, 0.13), 0.015, "#5f3f26"), "wood")
    y = 0.965
    p = m.piece(0.020, 0.003, "gloss", "ink", 2400)
    q = m.piece(0.018, 0.003, "metal", "ink", 1400)
    f = m.piece(0.020, 0.006, "matte", "ink", 1800)
    for i, x in enumerate((-1.75, -1.0, -0.25, 0.55, 1.30, 1.95)):
        for s in (1, -1):
            if rnd.random() < 0.2:
                continue
            z = s * 0.24
            p.add(lathe((x, y, z), [(0.07, 0.0), (0.135, 0.022), (0.135, 0.030), (0.10, 0.024)]), "#e8dfca")
            k = rnd.randrange(3)
            if k == 0:
                f.add(ell((x, y + 0.055, z), (0.075, 0.045, 0.055)), "#b8782e")
            elif k == 1:
                f.add(ell((x - 0.03, y + 0.045, z), 0.040), "#6f8a45")
                f.add(ell((x + 0.04, y + 0.045, z + 0.01), 0.038), "#b0522e")
            q.add(lathe((x + 0.21, y, z - s * 0.03), [(0.042, 0.0), (0.046, 0.10), (0.050, 0.105)]), "#a8713c")
    for x in (-0.65, 0.95):                                               # 燭台
        q.add(lathe((x, y, 0), [(0.085, 0.0), (0.020, 0.03), (0.020, 0.20), (0.055, 0.22)]), GOLD)
        f.add(cap((x, y + 0.22, 0), (x, y + 0.34, 0), 0.020), "#efe6d0")
        g = m.piece(0.012, 0.0, "glow", "ink", 120, param=0.6)
        g.add(tube([(x, y + 0.36, 0), (x, y + 0.39, 0), (x, y + 0.44, 0)], [0.012, 0.016, 0.002]), "#ffd98a")
    f.add(ell((0.15, y + 0.06, 0), (0.17, 0.075, 0.095), (0, 24, 0)), "#a8662c")       # 大麵包
    for i in range(3):
        f.paint(box((0.07 + i * 0.08, y + 0.125, 0), (0.010, 0.03, 0.09), 0.0, (0, 24, 0)), "#e0b878")
    return m


def workbench():
    """哥達課堂的工作檯：齒輪、圖紙、扳手"""
    m, rnd = scenery("workbench", 1.5), random.Random(8)
    for i in range(3):
        put(m, block((0, 0.90, -0.28 + i * 0.28), (1.35, 0.05, 0.136), 0.015, shade("#80603f", rnd.uniform(0.85, 1.05))), "wood")
    for x in (-1.2, 1.2):
        for z in (-0.3, 0.3):
            put(m, block((x, 0.42, z), (0.06, 0.43, 0.06), 0.015, "#5f3f26"), "wood")
    put(m, block((0, 0.25, 0), (1.2, 0.03, 0.30), 0.012, "#6d4f36"), "wood")
    q = m.piece(0.020, 0.003, "metal", "ink", 3000)
    for x, y0, z, r, c, up in ((-0.95, 1.24, 0.22, 0.26, "#a8713c", True), (-0.55, 0.975, -0.12, 0.17, "#8d919c", False), (0.98, 0.975, 0.10, 0.20, GOLD, False), (0.72, 0.36, 0.0, 0.16, "#8d919c", True)):
        rr = (90, 0, 0) if up else None
        q.add(torus((x, y0, z), r * 0.78, r * 0.13, rr, (1, 1, 1)), c)
        for i in range(10):
            a = 2 * np.pi * i / 10
            u, v = np.cos(a) * r * 0.95, np.sin(a) * r * 0.95
            q.add(box((x + u, y0 + v, z) if up else (x + u, y0, z + v), (r * 0.12, r * 0.12, r * 0.10), 0.01, (0, 0, np.degrees(a)) if up else (0, -np.degrees(a), 0)), c)
        for i in range(2):
            a = np.pi / 2 * i + 0.3
            u, v = np.cos(a) * r * 0.75, np.sin(a) * r * 0.75
            q.add(cap((x + u, y0 + v, z) if up else (x + u, y0, z + v), (x - u, y0 - v, z) if up else (x - u, y0, z - v), r * 0.075), c)
    q.add(cap((0.30, 0.975, -0.25), (0.62, 0.975, -0.12), 0.020), "#8d919c")
    q.add(torus((0.66, 0.975, -0.105), 0.040, 0.016), "#8d919c")
    put(m, block((0.12, 0.96, 0.10), (0.30, 0.008, 0.21), 0.004, "#e6dcc0", (0, 14, 0)), "paper")
    for i in range(3):
        put(m, block((0.08 + i * 0.09, 0.970, 0.08 + i * 0.03), (0.035, 0.003, 0.10), 0.001, "#4f7fa8", (0, 14 + i * 25, 0)), "matte")
    return m


def quilt():
    """蓋在身上的被子，寬 1.5、長 2.0"""
    m = scenery("quilt", 0.5)
    p = m.piece(0.028, 0.05, "cloth", "ink", 3600, soft=0.008)
    p.add(box((0, 0.10, 0.0), (0.74, 0.10, 1.0), 0.09), "#2a4272")
    p.add(ell((0.02, 0.20, 0.10), (0.33, 0.17, 0.90)), "#2a4272", k=0.16)
    p.add(ell((-0.08, 0.24, -0.72), (0.12, 0.17, 0.12)), "#2a4272", k=0.10)
    p.add(ell((0.14, 0.23, -0.66), (0.11, 0.15, 0.12)), "#2a4272", k=0.10)
    p.add(tube([(-0.72, 0.18, 0.96), (-0.25, 0.32, 1.00), (0.25, 0.32, 1.00), (0.72, 0.17, 0.95)], [0.060, 0.072, 0.072, 0.060], 5), "#ece2c8", k=0.03)
    for x in (-0.45, 0.0, 0.45):
        p.paint(lambda P, x=x: np.abs(P[:, 0] - x) - 0.012, "#5673a8")
    for z in (-0.6, -0.1, 0.4):
        p.paint(lambda P, z=z: np.maximum(np.abs(P[:, 2] - z) - 0.012, P[:, 2] - 0.9), "#5673a8")
    return m


def primer():
    """《基礎魔導概論》：蓋頓教授交給萊茵的那本書"""
    m = scenery("primer", 0.5)
    put(m, block((0, 0.25, 0.045), (0.175, 0.245, 0.012), 0.008, "#22386b"), "cloth")
    put(m, block((0, 0.25, -0.045), (0.175, 0.245, 0.012), 0.008, "#22386b"), "cloth")
    put(m, block((0.008, 0.25, 0), (0.160, 0.230, 0.036), 0.006, "#ecdfba"), "paper")
    put(m, block((0.170, 0.25, 0), (0.014, 0.245, 0.054), 0.010, "#1b2c54"), "cloth")
    for x in (-0.145, 0.120):
        for y in (0.045, 0.455):
            put(m, block((x, y, -0.056), (0.030, 0.030, 0.006), 0.004, GOLD), "metal")
    g = m.piece(0.009, 0.003, "metal", "ink", 420)
    g.add(torus((-0.012, 0.27, -0.058), 0.085, 0.0075, (90, 0, 0)), GOLD)
    g.add(box((-0.012, 0.255, -0.060), (0.028, 0.038, 0.006), 0.003), GOLD)
    for x in (-0.034, -0.012, 0.010):
        g.add(box((x, 0.300, -0.060), (0.007, 0.012, 0.006), 0.002), GOLD)
    g.add(ell((-0.012, 0.327, -0.060), 0.008), "#f0dc98")
    return m


def story_wand():
    """課本插圖裡的魔杖：短、直，上了漆"""
    m = scenery("story_wand", 0.9)
    w = m.piece(0.010, 0.006, "gloss", "ink", 700)
    w.add(tube([(0, 0.0, 0), (0, 0.24, 0), (0.004, 0.86, 0)], [0.036, 0.030, 0.013], 3), "#5a1f2a")
    k = m.piece(0.010, 0.003, "metal", "ink", 420)
    for y, r in ((0.0, 0.043), (0.25, 0.036), (0.31, 0.034)):
        k.add(ell((0, y, 0), (r, 0.020, r)), GOLD)
    g = m.piece(0.010, 0.0, "glow", "ink", 160, param=0.7)
    g.add(ell((0.004, 0.90, 0), 0.032), "#7fd4ff")
    return m


def night_window():
    """宿舍的小窗：窗外是夜空與石堡的塔影"""
    m, rnd = scenery("night_window", 3.0), random.Random(2)
    put(m, block((0, 1.5, 0.12), (0.86, 1.16, 0.02), 0.01, "#1d2a52"), "matte")
    put(m, prism([(-0.80, 0.36), (0.80, 0.36), (0.80, 0.85), (0.52, 0.85), (0.52, 1.30), (0.34, 1.62), (0.16, 1.30), (0.16, 0.95), (-0.30, 0.95), (-0.30, 1.15), (-0.46, 1.42), (-0.62, 1.15), (-0.62, 0.80), (-0.80, 0.80)][:4], 0.08, 0.10, 0.004, "#131b38"), "matte")
    for x, w, h in ((0.34, 0.18, 1.35), (-0.46, 0.15, 1.15)):
        put(m, block((x, h / 2 + 0.2, 0.09), (w, h / 2 - 0.2 + 0.2, 0.01), 0.004, "#131b38"), "matte")
        put(m, prism([(x - w * 1.2, h + 0.18), (x + w * 1.2, h + 0.18), (x, h + 0.60)], 0.08, 0.10, 0.004, "#131b38"), "matte")
        put(m, block((x, h - 0.05, 0.075), (0.028, 0.055, 0.006), 0.003, "#ffdf8e"), "glow", param=0.3)
    g = m.piece(0.014, 0.0, "glow", "ink", 700, param=0.4)
    g.add(ell((-0.12, 2.28, 0.09), (0.15, 0.15, 0.02)), "#f6ecc8")
    for i in range(13):
        g.add(ell((rnd.uniform(-0.75, 0.75), rnd.uniform(1.7, 2.6), 0.095), (0.016, 0.016, 0.012)), "#dfeaff")
    for s in (1, -1):
        put(m, block((s * 0.93, 1.5, 0), (0.10, 1.26, 0.18), 0.03, shade(STONE, rnd.uniform(0.9, 1.05))))
        put(m, block((0, 1.5 + s * 1.26, 0), (1.06, 0.11, 0.20), 0.03, shade(STONE, rnd.uniform(0.95, 1.08))))
    put(m, block((0, 1.5, 0.02), (0.035, 1.16, 0.035), 0.01, "#4a3324"), "wood")
    put(m, block((0, 1.75, 0.02), (0.86, 0.035, 0.035), 0.01, "#4a3324"), "wood")
    return m


ALL = {f.__name__: f for f in (rhine_casual, ryan, goda, challenger, arcane_sparrow, horse, castle, stall, carriage, coach_window, grand_stair, school_gate, hall_table, workbench, quilt, primer, story_wand, night_window)}
ALL["house_a"] = lambda: house("house_a", 2, 3.0, "#e6d8b6", "#8a4632")
ALL["house_b"] = lambda: house("house_b", 5, 3.8, "#dcc9a0", "#5a5f78")
ALL["house_c"] = lambda: house("house_c", 8, 2.6, "#e9dcc0", "#6f5136", 3)
