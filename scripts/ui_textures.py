"""介面貼圖：羊皮紙頁、紙條、皮革鈕、黃銅牌、各派系的卡框與卡背。由 build_textures.py 呼叫，全部以程式繪製。"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

from build_textures import GOLD, GOLD2, INK, NAVY, NAVY2, OUT, PAPER, crest_shapes, fbm, hexrgb

SS = 4                                     # 線稿以四倍大小繪製再縮小


def arr(c):
    return np.array(hexrgb(c), float)


def rrect_sdf(w, h, x0, y0, x1, y1, r):
    """圓角矩形的距離場（內負外正）"""
    y, x = np.mgrid[0:h, 0:w] + 0.5
    cx, cy, hx, hy = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2 - r, (y1 - y0) / 2 - r
    dx, dy = np.abs(x - cx) - hx, np.abs(y - cy) - hy
    return np.hypot(np.maximum(dx, 0), np.maximum(dy, 0)) + np.minimum(np.maximum(dx, dy), 0) - r


def cover(d, soft=1.0):
    return np.clip(0.5 - d / soft, 0, 1)


def over(base, alpha, color, mask):
    """把 color 以 mask 疊到 (base, alpha)"""
    color = np.asarray(color, float)
    out_a = mask + alpha * (1 - mask)
    k = np.where(out_a > 0, mask / np.maximum(out_a, 1e-6), 0)[..., None]
    return base * (1 - k) + color * k, out_a


def save(name, rgb, a, quality=92):
    im = Image.fromarray(np.dstack([np.clip(rgb, 0, 255), np.clip(a, 0, 1) * 255]).astype("u1"), "RGBA")
    if name.endswith(".webp"):
        im.save(os.path.join(OUT, name), quality=quality, method=6)
    else:
        im.save(os.path.join(OUT, name), optimize=True)


def lines(w, h, fn):
    """以四倍大小畫線稿，回傳 0–1 的覆蓋率"""
    im = Image.new("L", (w * SS, h * SS), 0)
    fn(ImageDraw.Draw(im), SS)
    return np.asarray(im.resize((w, h), Image.LANCZOS), float) / 255


def grain(w, h, seed, amp=1.0):
    g = (fbm(w, h, 90, seed, 5) - 0.5) * 0.16 + (fbm(w, h, 16, seed + 1, 2) - 0.5) * 0.07
    return 1 + g * amp


def shadow(w, h, d, soft, dy, strength):
    m = Image.fromarray((cover(d, 1.5) * 255).astype("u1")).filter(ImageFilter.GaussianBlur(soft))
    m = np.roll(np.asarray(m, float) / 255, dy, 0)
    return m * strength


def star_pts(cx, cy, r, inner=0.30, rot=0.0):
    return [(cx + math.cos(rot + math.tau * i / 8 - math.pi / 2) * (r if i % 2 == 0 else r * inner),
             cy + math.sin(rot + math.tau * i / 8 - math.pi / 2) * (r if i % 2 == 0 else r * inner)) for i in range(8)]


# ---------------------------------------------------------------- 紙

def sheet(name, size, pad, rough, tone, rules, corner=None, edge=0.30, shade=0.45, seed=3, radius=3, rim=None):
    """一張紙：毛邊、邊緣略深、內框線與角花。pad 是留給影子的空白"""
    w, h = size
    d = rrect_sdf(w, h, pad, pad, w - pad, h - pad, radius)
    d = d + (fbm(w, h, 9, seed, 3) - 0.5) * rough * 2
    rgb = np.zeros((h, w, 3))
    a = shadow(w, h, d, pad * 0.42, max(1, pad // 5), shade)
    rgb[:] = arr(INK)
    col = arr(tone) * grain(w, h, seed)[..., None]
    k = np.clip(1 + d / 16, 0, 1)[..., None] ** 2
    col = col * (1 - k * edge * np.array([0.62, 0.86, 1.18]))
    rgb, a = over(rgb, a, col, cover(d))
    rgb, a = over(rgb, a, arr("#5d4526"), cover(np.abs(d + 0.6) - 0.35) * 0.55)

    def draw(dr, s):
        for off, lw in rules:
            o = pad + off
            dr.rectangle([o * s, o * s, (w - o) * s, (h - o) * s], outline=255, width=max(1, int(lw * s)))
        if corner:
            for sx in (0, 1):
                for sy in (0, 1):
                    corner(dr, s, lambda x, y: (((w - x) if sx else x) * s, ((h - y) if sy else y) * s), pad)
    if rules or corner:
        ln = lines(w, h, draw)
        rgb, a = over(rgb, a, arr(rim or "#4a3a2c"), ln * a * 0.85)
    save(name, rgb, a)


def corner_star(dr, s, P, pad):
    """角花：一顆奧術星與兩道捲草"""
    c = pad + 15
    dr.polygon([P(pad + 5, pad + 5), P(pad + 27, pad + 5), P(pad + 27, pad + 9), P(pad + 9, pad + 27), P(pad + 5, pad + 27)], fill=0)
    dr.polygon([P(x, y) for x, y in star_pts(c - 3, c - 3, 8.5, 0.26)], fill=255)
    for f in (lambda x, y: P(x, y), lambda x, y: P(y, x)):
        pts = []
        for i in range(26):
            t = i / 25
            r = 5.4 * (1 - t * 0.78)
            ang = t * 5.6
            pts.append(f(pad + 27 + math.cos(ang) * r - 5.4 + 5.0, pad + 12.5 - math.sin(ang) * r))
        dr.line(pts, fill=255, width=int(1.2 * s), joint="curve")
        dr.line([f(pad + 27, pad + 7), f(pad + 40, pad + 7)], fill=255, width=int(1.6 * s))


# ---------------------------------------------------------------- 皮革與黃銅

def plaque(name, base, rim_hi, rim_lo, inner=None, glow=0.0, press=0, size=(128, 72), pad=8, leather=True, tone=1.0, seed=5):
    w, h = size
    d = rrect_sdf(w, h, pad, pad - 2, w - pad, h - pad - 2, 9)
    if press:
        d = np.roll(d, press, 0)
    rgb = np.zeros((h, w, 3))
    rgb[:] = arr("#ffd98a") if glow else arr(INK)
    a = shadow(w, h, d - (2 if glow else 0), pad * (0.55 if glow else 0.40), 0 if glow else 2, glow or 0.55)
    y = np.linspace(0, 1, h)[:, None]
    if leather:
        n = fbm(w, h, 5, seed, 3)
        col = arr(base) * (1.12 - 0.26 * y + (n - 0.5) * 0.34)[..., None] * tone
    else:
        n = fbm(w, h, 40, seed, 4)
        br = (np.random.default_rng(seed).random((h, 1)) - 0.5) * 0.05
        col = arr(base) * (1.13 - 0.24 * y + (n - 0.5) * 0.18 + br)[..., None] * tone
    rgb, a = over(rgb, a, arr(INK), cover(d - 1.4))
    ring = np.clip((np.roll(d, 2, 0) - np.roll(d, -2, 0)) / 4, -1, 1)            # 上緣亮、下緣暗
    metal = arr(rim_lo) + (arr(rim_hi) - arr(rim_lo)) * np.clip(0.5 + ring * 0.55, 0, 1)[..., None]
    rgb, a = over(rgb, a, metal, cover(d))
    rgb, a = over(rgb, a, arr(INK), cover(d + 3.0) * 0.85)
    rgb, a = over(rgb, a, col, cover(d + 4.2))
    rgb, a = over(rgb, a, col * 0.62, cover(np.abs(d + 5.6) - 0.7) * 0.6)
    if inner:                                                                  # 縫線或內刻線
        per = np.arctan2(np.linspace(-1, 1, h)[:, None] * h, np.linspace(-1, 1, w)[None] * w)
        x = np.arange(w)[None] + np.arange(h)[:, None]
        dash = (x % 8) < 5 if leather else np.ones_like(x, bool)
        rgb, a = over(rgb, a, arr(inner), cover(np.abs(d + 8.4) - 0.35) * dash * (0.75 if leather else 0.7))
        del per
    save(name, rgb, a)


def knob():
    S = 34
    d = rrect_sdf(S, S, 4, 4, S - 4, S - 4, 13)
    rgb = np.zeros((S, S, 3)) + arr(INK)
    a = shadow(S, S, d, 2.2, 2, 0.5)
    y, x = (np.mgrid[0:S, 0:S] + 0.5) / S
    rgb, a = over(rgb, a, arr(INK), cover(d))
    rgb, a = over(rgb, a, arr("#8d6a27") + (arr("#f3d488") - arr("#8d6a27")) * np.clip(1.25 - y - x * 0.25, 0, 1)[..., None], cover(d + 1.5))
    rgb, a = over(rgb, a, arr("#c79a3e"), cover(d + 5))
    save("ui_knob.png", rgb, a)


def switch(on):
    w, h = 56, 30
    d = rrect_sdf(w, h, 3, 4, w - 3, h - 4, 11)
    rgb = np.zeros((h, w, 3)) + arr(INK)
    a = np.zeros((h, w))
    rgb, a = over(rgb, a, arr(INK), cover(d))
    rgb, a = over(rgb, a, arr("#2f6fb8" if on else "#b3a27f"), cover(d + 1.8))
    cx = w - 15 if on else 15
    k = rrect_sdf(w, h, cx - 11, h / 2 - 11, cx + 11, h / 2 + 11, 11)
    y = np.linspace(0, 1, h)[:, None]
    rgb, a = over(rgb, a, arr(INK), cover(k))
    rgb, a = over(rgb, a, (arr("#f3d488") - (arr("#f3d488") - arr("#8d6a27")) * np.repeat(y, w, 1)[..., None]), cover(k + 1.6))
    save("ui_switch_%s.png" % ("on" if on else "off"), rgb, a)


# ---------------------------------------------------------------- 卡框

CW, CH, K = 480, 696, 2.4                  # 卡面 200×290 的 2.4 倍

BANDS = {  # 派系／元素：帶子底色、暗、亮（線）、紙色、題字帶
    "arcane": ("#24407e", "#0e1c45", "#a8dcff", "#e9e0c8"),
    "elemental": ("#8a5a34", "#4a2a14", "#f0c98a", "#ebdfc0"),
    "warlock": ("#3a2352", "#140c1e", "#b48be0", "#e0d5c0"),
    "holy": ("#c99a3a", "#7a5418", "#fff2c0", "#f0e6cc"),
    "plague": ("#5f7a35", "#2c3b18", "#cfe08a", "#dfd8b2"),
    "fire": ("#b0431c", "#5e1a0a", "#ffc46a", "#edddbd"),
    "water": ("#2a7198", "#10364f", "#a8e4f2", "#e4dfc8"),
    "wood": ("#4f7a34", "#23401a", "#cfe89a", "#e6dfbe"),
    "wind": ("#6aa79e", "#2f625e", "#e8fff6", "#e8e2ca"),
    "earth": ("#94683a", "#4c3218", "#f0cc8a", "#e8dbba"),
    "trickster": ("#8f2436", "#2a0d16", "#f0c9a0", "#ecdfc6"),
    "dream": ("#3c4a86", "#171a3c", "#f0c6dc", "#e6e0d6"),
    "fallen": ("#2f625c", "#0d211f", "#a9e8d2", "#e2ddc8"),
    "none": ("#6f675c", "#38332c", "#d8cfba", "#e8dfc6"),
}


def seg_lines(pts, dr, s, wd, close=False):
    p = [(x * s, y * s) for x, y in pts]
    dr.line(p + ([p[0]] if close else []), fill=255, width=max(1, int(wd * s)), joint="curve")


def band_art(kind, rnd):
    """卡框帶子上的刻紋（只畫在邊帶上，之後以遮罩裁切）"""
    B = 26.0                                # 帶寬

    def along(n):
        """沿著邊帶均勻取點，回傳 (x, y, 切線角)"""
        W, H = CW - B, CH - B
        per = 2 * (W + H)
        for i in range(n):
            t = per * (i + 0.5) / n
            if t < W:
                yield B / 2 + t, B / 2, 0.0
            elif t < W + H:
                yield CW - B / 2, B / 2 + t - W, math.pi / 2
            elif t < 2 * W + H:
                yield CW - B / 2 - (t - W - H), CH - B / 2, math.pi
            else:
                yield B / 2, CH - B / 2 - (t - 2 * W - H), -math.pi / 2

    def draw(dr, s):
        if kind == "arcane":                # 星圖
            prev = None
            for i, (x, y, a) in enumerate(along(46)):
                x, y = x + rnd.uniform(-6, 6), y + rnd.uniform(-6, 6)
                r = rnd.choice([2.2, 2.8, 5.5, 2.4])
                dr.polygon([(px * s, py * s) for px, py in star_pts(x, y, r * 1.35, 0.28)], fill=255)
                if prev and i % 5:
                    seg_lines([prev, (x, y)], dr, s, 0.7)
                prev = (x, y)
        elif kind in ("fire", "elemental"):
            for i, (x, y, a) in enumerate(along(58)):
                c, sn = math.cos(a), math.sin(a)
                L = 9 + 3 * (i % 2)
                pts = []
                for k in range(9):
                    t = k / 8
                    u, v = 4.5 * math.sin(t * 3.1) + 3.5 * t, L * (0.9 - 1.75 * t)
                    pts.append((x + c * u - sn * v, y + sn * u + c * v))
                seg_lines(pts, dr, s, 1.5)
        elif kind == "water":
            for i, (x, y, a) in enumerate(along(44)):
                c, sn = math.cos(a), math.sin(a)
                for r0 in (4.0, 8.5):
                    pts = [(x + c * r0 * 1.4 * math.cos(q) - sn * (r0 * math.sin(q) + 4), y + sn * r0 * 1.4 * math.cos(q) + c * (r0 * math.sin(q) + 4)) for q in np.linspace(math.pi, math.tau, 12)]
                    seg_lines(pts, dr, s, 1.2)
        elif kind == "wood":
            for i, (x, y, a) in enumerate(along(52)):
                c, sn = math.cos(a), math.sin(a)
                sd = 1 if i % 2 else -1
                leaf = [(0, 0), (6, 5 * sd), (13, 5.5 * sd), (17, 2 * sd), (9, 0.5 * sd)]
                dr.polygon([((x + c * u - sn * v) * s, (y + sn * u + c * v) * s) for u, v in leaf], fill=255)
                seg_lines([(x - c * 8, y - sn * 8), (x + c * 8, y + sn * 8)], dr, s, 1.3)
        elif kind == "wind":
            for i, (x, y, a) in enumerate(along(34)):
                c, sn = math.cos(a), math.sin(a)
                pts = []
                for k in range(22):
                    t = k / 21
                    r, q = 9 * (1 - t * 0.85), t * 7.5
                    u, v = 5 - math.cos(q) * r, math.sin(q) * r * 0.85
                    pts.append((x + c * u - sn * v, y + sn * u + c * v))
                seg_lines([(x - c * 14 + sn * 1, y - sn * 14)] + pts, dr, s, 1.2)
        elif kind in ("earth", "none"):
            for i, (x, y, a) in enumerate(along(40)):
                c, sn = math.cos(a), math.sin(a)
                j = rnd.uniform(-3, 3)
                pts = [(-11, j), (-4, -8 + j), (2, 3), (8, -5), (13, 6)]
                seg_lines([(x + c * u - sn * v, y + sn * u + c * v) for u, v in pts], dr, s, 1.1)
                if i % 2:
                    seg_lines([(x + c * 2 - sn * 3, y + sn * 2 + c * 3), (x - sn * 13, y + c * 13)], dr, s, 0.9)
        elif kind == "warlock":             # 荊棘
            pv = None
            for i, (x, y, a) in enumerate(along(120)):
                c, sn = math.cos(a), math.sin(a)
                v = 6 * math.sin(i * 0.62)
                q = (x - sn * v, y + c * v)
                if pv:
                    seg_lines([pv, q], dr, s, 2.0)
                if i % 3 == 0:
                    sd = 1 if i % 2 else -1
                    dr.polygon([((q[0] + c * u - sn * w_) * s, (q[1] + sn * u + c * w_) * s) for u, w_ in ((-2, 0), (2.5, 0), (4.5 * sd, 8.5 * sd))], fill=255)
                pv = q
        elif kind == "holy":                # 光芒與菱花
            for i, (x, y, a) in enumerate(along(36)):
                c, sn = math.cos(a), math.sin(a)
                dr.polygon([((x + c * u - sn * v) * s, (y + sn * u + c * v) * s) for u, v in ((-7, 0), (0, -8), (7, 0), (0, 8))], outline=255, width=int(1.3 * s))
                dr.ellipse([(x - 1.8) * s, (y - 1.8) * s, (x + 1.8) * s, (y + 1.8) * s], fill=255)
                for q in (-4, 0, 4):
                    seg_lines([(x + c * 13 - sn * q * 1.6, y + sn * 13 + c * q * 1.6), (x + c * 13 - sn * q * 0.5, y + sn * 13 + c * q * 0.5)], dr, s, 0.9)
        elif kind == "plague":              # 孢子
            for i, (x, y, a) in enumerate(along(92)):
                x, y, r = x + rnd.uniform(-8, 8), y + rnd.uniform(-8, 8), rnd.uniform(1.4, 5.2)
                dr.ellipse([(x - r) * s, (y - r) * s, (x + r) * s, (y + r) * s], outline=255, width=int(1.1 * s))
                if r > 3.4:
                    dr.ellipse([(x - 1) * s, (y - 1) * s, (x + 1) * s, (y + 1) * s], fill=255)
        elif kind == "trickster":           # 牌桌的菱格與四種花色
            for i, (x, y, a) in enumerate(along(44)):
                c, sn = math.cos(a), math.sin(a)
                at = lambda u, v: ((x + c * u - sn * v) * s, (y + sn * u + c * v) * s)
                if i % 2:
                    dr.polygon([at(-8, 0), at(0, -9), at(8, 0), at(0, 9)], outline=255, width=int(1.2 * s))
                    dr.polygon([at(-3.4, 0), at(0, -4), at(3.4, 0), at(0, 4)], fill=255)
                    continue
                k = (i // 2) % 4

                def dot(u, v, r):
                    px, py = at(u, v)
                    dr.ellipse([px - r * s, py - r * s, px + r * s, py + r * s], fill=255)
                if k in (0, 2):             # 黑桃／紅心
                    f = 1 if k == 0 else -1
                    dot(-2.9, 1.2 * f, 3.3)
                    dot(2.9, 1.2 * f, 3.3)
                    dr.polygon([at(-6.0, 0.2 * f), at(6.0, 0.2 * f), at(0, -7.5 * f)], fill=255)
                    if k == 0:
                        dr.polygon([at(0, 0), at(-2.6, 7.5), at(2.6, 7.5)], fill=255)
                elif k == 1:                # 梅花
                    dot(0, -3.6, 3.0)
                    dot(-3.3, 1.4, 3.0)
                    dot(3.3, 1.4, 3.0)
                    dr.polygon([at(0, -1), at(-2.4, 7.5), at(2.4, 7.5)], fill=255)
                else:                       # 方塊
                    dr.polygon([at(-5, 0), at(0, -7), at(5, 0), at(0, 7)], fill=255)
        elif kind == "dream":               # 雲、月牙與斷線的星
            for i, (x, y, a) in enumerate(along(30)):
                c, sn = math.cos(a), math.sin(a)
                at = lambda u, v: (x + c * u - sn * v, y + sn * u + c * v)
                if i % 3 == 0:              # 月牙
                    f = 1 if i % 2 else -1
                    o = [(7.5 * math.cos(q), 7.5 * math.sin(q)) for q in np.linspace(0.6, math.tau - 0.6, 16)]
                    n = [(3.2 + 5.6 * math.cos(q), 5.6 * math.sin(q)) for q in np.linspace(math.tau - 0.95, 0.95, 14)]
                    dr.polygon([(px * s, py * s) for px, py in (at(u * f, v) for u, v in o + n)], fill=255)
                else:                       # 捲雲
                    pts = []
                    for u0, r in ((-10, 4.0), (-3, 6.0), (5, 4.6)):
                        pts += [at(u0 + r - r * math.cos(q), 4.5 - r * 1.15 * math.sin(q)) for q in np.linspace(0, math.pi, 9)]
                    seg_lines(pts, dr, s, 1.25)
                    seg_lines([at(-15, 4.5), at(14, 4.5)], dr, s, 1.1)
                    seg_lines([at(-8, 8.2), at(8, 8.2)], dr, s, 0.8)
                px, py = at(16, -5 if i % 2 else 5)
                dr.polygon([(qx * s, qy * s) for qx, qy in star_pts(px, py, 3.4, 0.28)], fill=255)
        elif kind == "fallen":              # 斷劍與魂火，一支一支排下去
            for i, (x, y, a) in enumerate(along(34)):
                c, sn = math.cos(a), math.sin(a)
                f = 1 if i % 2 else -1
                at = lambda u, v: ((x + c * u - sn * v) * s, (y + sn * u + c * v) * s)
                if i % 3 == 2:              # 魂火
                    pts = [(0, -10.5), (2.2, -5.5), (5.2, -2.0), (5.4, 3.0), (2.8, 6.6), (0, 7.4), (-2.8, 6.6), (-5.4, 3.0), (-4.0, -0.8), (-3.4, -5.0)]
                    dr.polygon([at(u * f, v) for u, v in pts], outline=255, width=int(1.2 * s))
                    dr.polygon([at(u * f * 0.46, v * 0.46 + 2.2) for u, v in pts], fill=255)
                else:                       # 斷劍
                    dr.polygon([at(-2.2, 2 * f), at(2.2, 2 * f), at(2.2, -8 * f), at(0.5, -5.6 * f), at(-0.8, -9.5 * f), at(-2.2, -6.5 * f)], fill=255)
                    seg_lines([(x + c * u - sn * 3.2 * f, y + sn * u + c * 3.2 * f) for u in (-6.5, 6.5)], dr, s, 1.8)
                    seg_lines([(x - sn * v * f, y + c * v * f) for v in (3.2, 9.0)], dr, s, 1.6)
                dr.ellipse([at(17, 0)[0] - 1.3 * s, at(17, 0)[1] - 1.3 * s, at(17, 0)[0] + 1.3 * s, at(17, 0)[1] + 1.3 * s], fill=255)
    return lines(CW, CH, draw)


def card(kind):
    base, dark, light, page = BANDS[kind]
    seed = sum(map(ord, kind))
    rnd = random.Random(seed)
    w, h = CW, CH
    d = rrect_sdf(w, h, 3, 3, w - 3, h - 3, 20)
    rgb = np.zeros((h, w, 3)) + arr(INK)
    a = cover(d)
    n = fbm(w, h, 60, seed, 5)
    yy = np.linspace(0, 1, h)[:, None]
    band = arr(dark) + (arr(base) - arr(dark)) * np.clip(0.95 - 0.45 * yy + (n - 0.5) * 1.1, 0, 1)[..., None]
    rgb, a = over(rgb, a, band, cover(d + 4.0))
    art = band_art(kind, rnd)
    rgb, a = over(rgb, a, arr(light), art * cover(d + 6.5) * 0.80)
    # 內頁
    rough = {"warlock": 7.0, "plague": 6.0, "fallen": 4.5, "wood": 3.0, "earth": 3.0}.get(kind, 1.6)
    pg = rrect_sdf(w, h, 27, 27, w - 27, h - 27, 7) + (fbm(w, h, 12, seed + 4, 3) - 0.5) * rough * 2
    rgb, a = over(rgb, a, arr(dark) * 0.55, cover(pg - 3.0, 3.0))
    if kind in ("holy", "arcane", "trickster", "dream"):
        rgb, a = over(rgb, a, arr("#c9cfe6" if kind == "dream" else "#e9c45c"), cover(pg - 1.2))
    pcol = arr(page) * grain(w, h, seed + 2)[..., None]
    e = np.clip(1 + pg / 26, 0, 1)[..., None] ** 2
    pcol = pcol * (1 - e * 0.20 * np.array([0.7, 0.9, 1.15])) * (1 - e * 0.14) + arr(base) * e * 0.10
    if kind in ("plague", "warlock"):                                      # 霉斑或滲墨
        sp = np.clip((fbm(w, h, 70, seed + 6, 4) - 0.56) * 5, 0, 1) * np.clip(1.15 + pg / 120, 0.10, 1)
        pcol = pcol * (1 - sp[..., None] * 0.34) + arr(base) * sp[..., None] * 0.30
    rgb, a = over(rgb, a, pcol, cover(pg))
    # 題字帶
    def cart(dr, s):
        y0, y1, x0, x1 = 32, 84, 40, w - 40
        m = (y0 + y1) / 2
        dr.polygon([(x * s, y * s) for x, y in ((x0, m), (x0 + 15, y0), (x1 - 15, y0), (x1, m), (x1 - 15, y1), (x0 + 15, y1))], fill=255)
    cm = lines(w, h, cart)
    cm_in = np.asarray(Image.fromarray((cm * 255).astype("u1")).filter(ImageFilter.MinFilter(5)), float) / 255
    cm_in2 = np.asarray(Image.fromarray((cm_in * 255).astype("u1")).filter(ImageFilter.MinFilter(5)), float) / 255
    rgb, a = over(rgb, a, arr(dark), cm)
    rgb, a = over(rgb, a, arr(light) * 0.92, cm_in * 0.9)
    rgb, a = over(rgb, a, band * 0.92, cm_in2)
    # 圖版框（12,38)-(188,150) 與下方細線
    def plate(dr, s):
        x0, y0, x1, y1 = 12 * K, 38 * K, 188 * K, 150 * K
        dr.rectangle([(x0 - 6) * s, (y0 - 6) * s, (x1 + 6) * s, (y1 + 6) * s], outline=255, width=int(1.4 * s))
        dr.rectangle([(x0 - 2.5) * s, (y0 - 2.5) * s, (x1 + 2.5) * s, (y1 + 2.5) * s], outline=255, width=int(3.0 * s))
        y = 171 * K
        dr.line([(40 * s, y * s), ((w - 40) * s, y * s)], fill=255, width=int(1.2 * s))
        dr.polygon([(px * s, py * s) for px, py in star_pts(w / 2, y, 7, 0.3)], fill=255)
    rgb, a = over(rgb, a, arr("#3a2c22"), lines(w, h, plate) * 0.9)
    rgb, a = over(rgb, a, arr(INK), cover(np.abs(d + 1.2) - 1.6))
    save("card_%s.webp" % kind, rgb, a, 90)


def card_back():
    w, h = CW, CH
    d = rrect_sdf(w, h, 3, 3, w - 3, h - 3, 20)
    rgb = np.zeros((h, w, 3)) + arr(INK)
    a = cover(d)
    n, g = fbm(w, h, 7, 5, 3), fbm(w, h, 120, 9, 4)
    col = arr(NAVY) * (0.86 + (n - 0.5) * 0.42 + (g - 0.5) * 0.35)[..., None]
    rgb, a = over(rgb, a, col, cover(d + 4))

    def gild(dr, s):
        for o, wd in ((22, 3.2), (31, 1.2)):
            dr.rounded_rectangle([o * s, o * s, (w - o) * s, (h - o) * s], int(10 * s), outline=255, width=int(wd * s))
        cx, cy = w / 2, h * 0.455
        for r, wd in ((168, 2.6), (158, 1.0), (126, 1.0)):
            dr.ellipse([(cx - r) * s, (cy - r) * s, (cx + r) * s, (cy + r) * s], outline=255, width=int(wd * s))
        for i in range(48):
            q = math.tau * i / 48
            r1 = 154 if i % 4 else 158
            r0 = 146 if i % 4 else 131
            dr.line([((cx + math.cos(q) * r0) * s, (cy + math.sin(q) * r0) * s), ((cx + math.cos(q) * r1) * s, (cy + math.sin(q) * r1) * s)], fill=255, width=int(1.3 * s))
        for sy in (0, 1):
            y = (h - 92) if sy else 92
            for x in (cx - 90, cx, cx + 90):
                dr.polygon([(px * s, py * s) for px, py in star_pts(x, y, 13 if x == cx else 8, 0.28)], fill=255)
    ln = lines(w, h, gild) * (0.75 + 0.25 * (fbm(w, h, 6, 21, 2) > 0.34))
    rgb, a = over(rgb, a, arr("#0c1530"), np.roll(ln, 2, 0) * 0.7)
    rgb, a = over(rgb, a, arr("#d9ae52") * (0.9 + 0.35 * (g - 0.5))[..., None], ln)
    c = Image.new("RGBA", (w * 2, h * 2), (0, 0, 0, 0))
    crest_shapes(ImageDraw.Draw(c), w, h * 2 * 0.462, 224, hexrgb("#d9ae52") + (255,), hexrgb(NAVY2) + (255,), hexrgb("#bfe8ff") + (255,))
    c = np.asarray(c.resize((w, h), Image.LANCZOS), float)
    rgb, a = over(rgb, a, c[..., :3], c[..., 3] / 255)

    def metal(dr, s):                       # 四角銅包角
        for sx in (0, 1):
            for sy in (0, 1):
                f = lambda x, y: (((w - x) if sx else x) * s, ((h - y) if sy else y) * s)
                pts = [(5, 5), (84, 5), (72, 17), (56, 22), (44, 34), (34, 44), (22, 56), (17, 72), (5, 84)]
                dr.polygon([f(*p) for p in pts], fill=255)
    m = lines(w, h, metal) * cover(d + 4)
    m2 = np.asarray(Image.fromarray((m * 255).astype("u1")).filter(ImageFilter.MinFilter(5)), float) / 255
    rgb, a = over(rgb, a, arr(INK), m)
    y, x = np.mgrid[0:h, 0:w]
    sh = np.clip(0.75 + 0.35 * np.sin((x + y) * 0.055) * 0.5 + (g - 0.5) * 0.5, 0, 1.2)
    rgb, a = over(rgb, a, arr(GOLD) * sh[..., None] * 1.05, m2)
    for sx in (28, w - 28):
        for sy in (28, h - 28):
            r = np.hypot(x - sx, y - sy)
            rgb, a = over(rgb, a, arr("#5a3f12"), cover(r - 7))
            rgb, a = over(rgb, a, arr("#f3d488"), cover(np.hypot(x - sx + 1, y - sy + 1.5) - 5))
    rgb, a = over(rgb, a, arr(INK), cover(np.abs(d + 1.2) - 1.6))
    save("card_back.webp", rgb, a, 90)


def rarity_star():
    """稀有度的星形壓印（白色，介面上再染色）"""
    s = 64
    im = Image.new("RGBA", (s * 4, s * 4), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    dr.polygon(star_pts(s * 2, s * 2, s * 1.95, 0.46), fill=hexrgb(INK) + (255,))
    dr.polygon(star_pts(s * 2, s * 2, s * 1.62, 0.44), fill=(255, 255, 255, 255))
    dr.polygon([(s * 2, s * 2)] + star_pts(s * 2, s * 2, s * 1.62, 0.44)[3:6], fill=(196, 196, 196, 255))
    im.resize((s, s), Image.LANCZOS).save(os.path.join(OUT, "ui_star.png"), optimize=True)


def ui():
    sheet("ui_page.png", (176, 176), 14, 1.5, PAPER, ((5, 2.0), (9, 0.8)), corner_star, seed=3)
    sheet("ui_slip.png", (112, 88), 9, 0.9, "#efe5cb", ((3.5, 0.9),), None, 0.18, 0.38, 6)
    sheet("ui_slip_on.png", (112, 88), 9, 0.9, "#f7edcf", ((3.0, 2.6), (7.5, 0.9)), None, 0.10, 0.5, 6, rim="#b07a1e")
    sheet("ui_field.png", (96, 64), 4, 0.5, "#f4ecd6", ((2.0, 1.1),), None, 0.12, 0.0, 8)
    navy = dict(base="#2b4580", rim_hi="#f0cf86", rim_lo="#80591c", inner="#c79a3e")
    plaque("ui_btn.png", **navy)
    plaque("ui_btn_hover.png", **{**navy, "base": "#3a5da6", "rim_hi": "#ffe7a8", "inner": "#f0cf86"})
    plaque("ui_btn_down.png", **{**navy, "base": "#1c2f5c"}, press=1)
    plaque("ui_btn_off.png", base="#8f8776", rim_hi="#b9ad92", rim_lo="#7a705c", inner="#a89d86", tone=0.98)
    brass = dict(base="#d3a548", rim_hi="#fff0bd", rim_lo="#8d6a27", inner="#7a5418", leather=False)
    plaque("ui_brass.png", **brass)
    plaque("ui_brass_hover.png", **{**brass, "base": "#e6bd62"})
    plaque("ui_brass_glow.png", **{**brass, "base": "#e2b756"}, glow=0.95, pad=12, size=(136, 80))
    knob()
    switch(True)
    switch(False)
    rarity_star()


def cards():
    for k in BANDS:
        card(k)
    card_back()


PARTS = {"ui": ui, "cards": cards}
