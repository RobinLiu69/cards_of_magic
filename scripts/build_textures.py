#!/usr/bin/env python3
"""產生美術用貼圖：石磚地板、羊皮紙、帝國旗幟與校徽、介面九宮格。全部以程式繪製，不含外部素材。

用法：python3 scripts/build_textures.py [--only 名稱]
"""
import argparse
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "game", "assets", "textures")
NAVY, NAVY2, GOLD, GOLD2, INK, PAPER = "#22386b", "#182850", "#c79a3e", "#8d6a27", "#1d1a26", "#e5d7b6"


def hexrgb(c):
    c = c.lstrip("#")
    return tuple(int(c[i:i + 2], 16) for i in (0, 2, 4))


def fbm(w, h, scale, seed, octaves=5, tile=True):
    """可無縫拼接的雜訊，值域約 0–1"""
    rng = np.random.default_rng(seed)
    out = np.zeros((h, w))
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        gx, gy = max(2, int(w / scale * 2 ** o)), max(2, int(h / scale * 2 ** o))
        g = rng.random((gy, gx))
        x = np.arange(w) * gx / w
        y = np.arange(h) * gy / h
        xi, yi = x.astype(int), y.astype(int)
        fx, fy = x - xi, y - yi
        fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
        a = g[yi][:, xi]
        b = g[yi][:, (xi + 1) % gx]
        c = g[(yi + 1) % gy][:, xi]
        d = g[(yi + 1) % gy][:, (xi + 1) % gx]
        out += amp * ((a * (1 - fx) + b * fx) * (1 - fy[:, None]) + (c * (1 - fx) + d * fx) * fy[:, None])
        tot += amp
        amp *= 0.5
    return out / tot


def warp(img, dx, dy):
    """依位移圖取樣（最近鄰足夠，因為之後會縮小）"""
    h, w = img.shape[:2]
    y, x = np.mgrid[0:h, 0:w]
    return img[np.clip(y + dy, 0, h - 1).astype(int), np.clip(x + dx, 0, w - 1).astype(int)]


# ---------------------------------------------------------------- 地板

def floor(size=2048, meters=26.0):
    """R 石塊明暗、G 接縫與裂紋、B 法陣鑲線"""
    S = 4096
    k = S / meters
    rnd = random.Random(11)
    tone = Image.new("L", (S, S), 128)
    line = Image.new("L", (S, S), 0)
    td, ld = ImageDraw.Draw(tone), ImageDraw.Draw(line)
    # 大小不一的石板
    y = 0.0
    while y < meters:
        h = rnd.choice([0.85, 1.0, 1.15])
        x = -rnd.random() * 1.4
        while x < meters:
            w = rnd.choice([0.9, 1.2, 1.5, 1.9])
            j = 0.02
            pts = [(x + rnd.uniform(-j, j), y + rnd.uniform(-j, j)), (x + w + rnd.uniform(-j, j), y + rnd.uniform(-j, j)), (x + w + rnd.uniform(-j, j), y + h + rnd.uniform(-j, j)), (x + rnd.uniform(-j, j), y + h + rnd.uniform(-j, j))]
            pts = [(a * k, b * k) for a, b in pts]
            td.polygon(pts, fill=int(128 + rnd.gauss(0, 20)))
            ld.line(pts + [pts[0]], fill=235, width=int(0.030 * k), joint="curve")
            x += w
        y += h
    c = S / 2
    # 中央圓盤：放射狀的石塊
    R = [0.0, 1.05, 2.5]
    for ring, (r0, r1, n) in enumerate([(1.05, 2.5, 14), (0.0, 1.05, 1)]):
        if n == 1:
            box = [c - r1 * k, c - r1 * k, c + r1 * k, c + r1 * k]
            td.ellipse(box, fill=112)
            ld.ellipse(box, fill=0, outline=235, width=int(0.03 * k))
            continue
        ld.ellipse([c - r1 * k, c - r1 * k, c + r1 * k, c + r1 * k], fill=0, outline=235, width=int(0.045 * k))
        for i in range(n):
            a0, a1 = 360 * i / n, 360 * (i + 1) / n
            td.pieslice([c - r1 * k, c - r1 * k, c + r1 * k, c + r1 * k], a0, a1, fill=int(118 + rnd.gauss(0, 16)))
            a = math.radians(a0)
            ld.line([c + r0 * k * math.cos(a), c + r0 * k * math.sin(a), c + r1 * k * math.cos(a), c + r1 * k * math.sin(a)], fill=235, width=int(0.026 * k))
    # 裂紋：從幾個「小意外」的落點往外爬
    crack = Image.new("L", (S, S), 0)
    cd = ImageDraw.Draw(crack)

    def crawl(x, y, a, length, w):
        while length > 0 and w > 0.6:
            step = rnd.uniform(0.10, 0.28) * k
            a += rnd.gauss(0, 0.42)
            nx, ny = x + math.cos(a) * step, y + math.sin(a) * step
            cd.line([x, y, nx, ny], fill=255, width=max(1, int(w)))
            x, y = nx, ny
            length -= step
            w *= 0.93
            if rnd.random() < 0.20:
                crawl(x, y, a + rnd.choice([-1, 1]) * rnd.uniform(0.6, 1.2), length * 0.55, w * 0.75)
    hits = [(-3.6, 1.6, 7), (4.4, -2.2, 7), (-1.4, -5.0, 6), (2.6, 5.4, 6), (-6.8, -3.4, 5), (7.2, 3.6, 5), (0.4, 2.9, 5), (-5.6, 6.0, 5), (5.4, -7.0, 5), (-9.0, 1.0, 4), (9.2, -1.4, 4), (0.2, -9.2, 5)]
    for hx, hz, n in hits:
        cx, cy = c + hx * k, c + hz * k
        for i in range(n):
            crawl(cx, cy, math.tau * i / n + rnd.uniform(-0.3, 0.3), rnd.uniform(1.0, 2.6) * k, 0.034 * k)
        for i in range(5):                                # 落點附近的小碎塊
            r = rnd.uniform(0.05, 0.22) * k
            a = rnd.random() * math.tau
            cd.line([cx + r * math.cos(a), cy + r * math.sin(a), cx + r * math.cos(a + 0.9), cy + r * math.sin(a + 0.9)], fill=255, width=int(0.02 * k))
    ln = np.maximum(np.asarray(line, float) * 0.85, np.asarray(crack, float))
    # 手刻感：線條微微抖動
    d1, d2 = (fbm(S, S, 260, 3, 3) - 0.5) * 26, (fbm(S, S, 260, 4, 3) - 0.5) * 26
    ln = warp(ln, d1, d2)
    tn = warp(np.asarray(tone, float), d1, d2)
    # 法陣鑲線
    circ = Image.new("L", (S, S), 0)
    g = ImageDraw.Draw(circ)

    def ringl(r, w):
        g.ellipse([c - r * k, c - r * k, c + r * k, c + r * k], outline=255, width=max(2, int(w * k)))
    for r, w in ((2.32, 0.035), (2.12, 0.018), (1.42, 0.022), (0.86, 0.03), (0.74, 0.014)):
        ringl(r, w)
    n = 7
    P = [(c + 1.42 * k * math.cos(math.tau * i / n - math.pi / 2), c + 1.42 * k * math.sin(math.tau * i / n - math.pi / 2)) for i in range(n)]
    for i in range(n):
        g.line([P[i], P[(i + 3) % n]], fill=255, width=int(0.020 * k))
        x, y = P[i]
        r = 0.13 * k
        g.ellipse([x - r, y - r, x + r, y + r], fill=0, outline=255, width=int(0.02 * k))
        r *= 0.35
        g.ellipse([x - r, y - r, x + r, y + r], fill=255)
    for i in range(70):                                   # 刻度
        a = math.tau * i / 70
        r0, r1 = (2.12, 2.32) if i % 5 == 0 else (2.22, 2.32)
        g.line([c + r0 * k * math.cos(a), c + r0 * k * math.sin(a), c + r1 * k * math.cos(a), c + r1 * k * math.sin(a)], fill=255, width=int(0.014 * k))
    for i in range(14):                                   # 外圈與內圈之間的符號
        a = math.tau * (i + 0.5) / 14
        rr = random.Random(i * 7 + 1)
        q = []
        for _ in range(5):
            u, v = rr.uniform(-0.11, 0.11), rr.uniform(-0.17, 0.17)
            q.append((c + ((1.77 + v) * math.cos(a) - u * math.sin(a)) * k, c + ((1.77 + v) * math.sin(a) + u * math.cos(a)) * k))
        g.line(q, fill=255, width=int(0.022 * k), joint="curve")
    ci = np.asarray(circ, float)
    grain = (fbm(S, S, 46, 5, 4) - 0.5) * 60 + (fbm(S, S, 700, 9, 4) - 0.5) * 70
    r = np.clip(tn + grain, 0, 255)
    img = np.stack([r, ln, ci], -1).astype("u1")
    Image.fromarray(img, "RGB").resize((size, size), Image.LANCZOS).save(os.path.join(OUT, "floor.png"))


def noise(size=512):
    """可拼接的雜訊：R 大塊、G 中等、B 細碎"""
    ch = []
    for sc, seed, oc in ((256, 21, 6), (90, 22, 5), (24, 23, 3)):
        n = fbm(size, size, sc, seed, oc)
        n = (n - n.min()) / (n.max() - n.min())
        ch.append(n * 255)
    Image.fromarray(np.stack(ch, -1).astype("u1"), "RGB").save(os.path.join(OUT, "noise.png"))


# ---------------------------------------------------------------- 羊皮紙

def paper(size=1024):
    a = fbm(size, size, 420, 1, 6)
    b = fbm(size, size, 60, 2, 4)
    fib = fbm(size, size, 14, 8, 2)
    v = 1 + (a - 0.5) * 0.16 + (b - 0.5) * 0.07 + (fib - 0.5) * 0.05
    base = np.array(hexrgb(PAPER), float)
    img = base * v[..., None]
    img[..., 2] *= 1 - (a - 0.5) * 0.14
    rnd = random.Random(5)
    im = Image.fromarray(np.clip(img, 0, 255).astype("u1"))
    d = ImageDraw.Draw(im, "RGBA")
    for _ in range(240):                                  # 紙上的雜點與纖維
        x, y = rnd.randrange(size), rnd.randrange(size)
        r = rnd.choice([1, 1, 1, 2])
        d.ellipse([x - r, y - r, x + r, y + r], fill=(96, 70, 36, rnd.randrange(20, 70)))
    for _ in range(140):
        x, y, a2 = rnd.randrange(size), rnd.randrange(size), rnd.random() * math.tau
        l = rnd.uniform(6, 22)
        d.line([x, y, x + math.cos(a2) * l, y + math.sin(a2) * l], fill=(120, 92, 52, 34), width=1)
    im.save(os.path.join(OUT, "paper.png"), optimize=True)


# ---------------------------------------------------------------- 帝國紋章

def crest_shapes(d, cx, cy, s, main, dark, line):
    """帝國紋章（自創）：石堡塔樓上方一顆奧術星，兩側麥穗，底下是攤開的書"""
    def P(pts):
        return [(cx + x * s, cy + y * s) for x, y in pts]
    w = max(1, int(0.022 * s))
    # 麥穗
    for sx in (-1, 1):
        prev = None
        for i in range(9):
            t = i / 8
            a = math.radians(118 - 118 * t * 1.02)
            x, y = 0.80 * math.cos(math.radians(80 - 150 * t)) * sx, 0.80 * math.sin(math.radians(80 - 150 * t))
            if prev:
                d.line(P([prev, (x, y)]), fill=main, width=w)
            prev = (x, y)
            nx, ny = x / 0.80, y / 0.80
            tx, ty = ny * sx, -nx * sx
            for off in (1, -1):
                bx, by = x + nx * 0.075 * off, y + ny * 0.075 * off
                ex, ey = tx * 0.085, ty * 0.085
                d.polygon(P([(x, y), (bx * 0.55 + x * 0.45 + ex * 0.2, by * 0.55 + y * 0.45 + ey * 0.2), (bx * 1.12 - x * 0.12 + ex * 1.9, by * 1.12 - y * 0.12 + ey * 1.9), (x * 0.75 + bx * 0.25 + ex * 1.2, y * 0.75 + by * 0.25 + ey * 1.2)]), fill=main)
    # 塔
    d.polygon(P([(-0.25, 0.42), (-0.20, -0.18), (0.20, -0.18), (0.25, 0.42)]), fill=main)
    d.rectangle(P([(-0.27, -0.28), (0.27, -0.16)]), fill=main)
    for x in (-0.27, -0.09, 0.09):
        d.rectangle(P([(x, -0.40), (x + 0.18 if x > 0 else x + 0.11, -0.26)])[0] + P([(x + (0.18 if x > 0.0 else 0.11), -0.26)])[0], fill=main)
    d.rectangle(P([(-0.055, -0.40)])[0] + P([(0.055, -0.26)])[0], fill=main)
    d.polygon(P([(-0.085, 0.42), (-0.085, 0.20), (-0.05, 0.12), (0, 0.09), (0.05, 0.12), (0.085, 0.20), (0.085, 0.42)]), fill=dark)
    d.rectangle(P([(-0.03, -0.10)])[0] + P([(0.03, 0.02)])[0], fill=dark)
    for y in (0.0, 0.16, 0.30):
        for x0, x1 in ((-0.22, -0.11), (0.11, 0.22)):
            d.line(P([(x0, y), (x1, y)]), fill=dark, width=max(1, w // 2))
    # 書
    d.polygon(P([(0, 0.56), (-0.20, 0.49), (-0.46, 0.52), (-0.46, 0.66), (-0.20, 0.63), (0, 0.70), (0.20, 0.63), (0.46, 0.66), (0.46, 0.52), (0.20, 0.49)]), fill=main)
    d.line(P([(0, 0.55), (0, 0.70)]), fill=dark, width=w)
    # 奧術星
    st = []
    for i in range(16):
        a = math.tau * i / 16 - math.pi / 2
        r = 0.25 if i % 4 == 0 else (0.125 if i % 2 == 0 else 0.058)
        st.append((r * math.cos(a), -0.63 + r * math.sin(a)))
    d.polygon(P(st), fill=line)


def crest(size=512):
    im = Image.new("RGBA", (size * 2, size * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    crest_shapes(d, size, size * 1.03, size * 0.98, hexrgb(GOLD) + (255,), hexrgb(NAVY2) + (255,), hexrgb("#9fdcff") + (255,))
    im.resize((size, size), Image.LANCZOS).save(os.path.join(OUT, "crest.png"), optimize=True)
    im = Image.new("RGBA", (size * 2, size * 2), (0, 0, 0, 0))                                  # 印在紙上的版本
    crest_shapes(ImageDraw.Draw(im), size, size * 1.03, size * 0.98, hexrgb(NAVY) + (255,), hexrgb(PAPER) + (255,), hexrgb("#2f8fd8") + (255,))
    im.resize((size // 2, size // 2), Image.LANCZOS).save(os.path.join(OUT, "crest_ink.png"), optimize=True)


def icon(size=256):
    """視窗與執行檔圖示：深藍皮面書封上的紋章；另存一張開機畫面"""
    k = 4
    im = Image.new("RGBA", (size * k, size * k), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    e = size * k
    d.rounded_rectangle([0, 0, e - 1, e - 1], e * 0.17, fill=hexrgb(INK) + (255,))
    d.rounded_rectangle([e * 0.022] * 2 + [e * 0.978] * 2, e * 0.155, fill=hexrgb(GOLD) + (255,))
    d.rounded_rectangle([e * 0.060] * 2 + [e * 0.940] * 2, e * 0.125, fill=hexrgb(INK) + (255,))
    d.rounded_rectangle([e * 0.074] * 2 + [e * 0.926] * 2, e * 0.115, fill=hexrgb(NAVY) + (255,))
    crest_shapes(d, e / 2, e * 0.52, e * 0.415, hexrgb("#e3b653") + (255,), hexrgb(NAVY2) + (255,), hexrgb("#8fd8ff") + (255,))
    im.resize((size, size), Image.LANCZOS).save(os.path.join(OUT, "..", "..", "icon.png"), optimize=True)
    ink = Image.open(os.path.join(OUT, "crest_ink.png")).convert("RGBA")
    bg = Image.new("RGBA", ink.size, hexrgb(PAPER) + (255,))
    bg.alpha_composite(ink)
    bg.convert("RGB").save(os.path.join(OUT, "splash.png"), optimize=True)


def seal(kind, size=128):
    """單位腳邊的數值蠟封：攻擊（銅盾上的劍）、生命（紅蠟滴）、護盾、裝置次數、靈能（魂火）"""
    S = size * 4
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = S / 2
    main, dark, light = {"atk": ("#c98a2a", "#7d4f14", "#f0c566"), "hp": ("#b02a2a", "#6a1218", "#e2655a"),
                         "shield": ("#2f6fb8", "#173c70", "#86c2f2"), "uses": ("#6a4a9a", "#3a2560", "#b192dc"), "soul": ("#2a8a7c", "#0f3f39", "#8af0d2")}[kind]
    rnd = random.Random(len(kind) * 7)

    def shape(k, dx=0.0, dy=0.0):
        pts = []
        for i in range(120):
            a = math.tau * i / 120
            if kind == "atk":                       # 八角銅牌
                b = (a + math.pi / 8) % (math.pi / 4) - math.pi / 8
                r = 0.43 / math.cos(b)
            elif kind == "shield":                  # 盾形
                x, y = math.cos(a), math.sin(a)
                r = 0.43 / max(abs(x) ** 3 + abs(y) ** 3, 1e-6) ** (1 / 3) * (1.0 if y < 0 else 1.0 - 0.18 * abs(x) * y - 0.0)
                if y > 0:
                    r = 0.46 / (abs(x) * 1.05 + abs(y) * 0.98) ** 0.75
            elif kind == "soul":                    # 一朵往上竄的火
                up = max(0.0, -math.sin(a))
                r = 0.385 + 0.105 * up ** 9 + 0.030 * math.sin(a * 5 + 0.6) * (0.4 + up)
            elif kind == "uses":                    # 六角晶
                b = (a + math.pi / 2) % (math.pi / 3) - math.pi / 6
                r = 0.41 / math.cos(b)
            else:                                   # 蠟滴：不規則的邊
                r = 0.43 + 0.018 * math.sin(a * 5 + 1) + 0.014 * math.sin(a * 9 + 2.2)
            pts.append((c + (math.cos(a) * r * k + dx) * S, c + (math.sin(a) * r * k + dy) * S))
        return pts
    d.polygon(shape(1.09), fill=INK)
    d.polygon(shape(0.99), fill=dark)
    d.polygon(shape(0.95, -0.006, -0.014), fill=main)
    d.polygon(shape(0.80), fill=dark)
    d.polygon(shape(0.77, 0.004, 0.008), fill=main)
    lay = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    l = ImageDraw.Draw(lay)
    l.polygon(shape(0.95, -0.006, -0.014), fill=light)
    l.polygon(shape(0.95, 0.018, 0.026), fill=(0, 0, 0, 0))
    im = Image.alpha_composite(im, lay)
    d = ImageDraw.Draw(im)
    for i in range(9):                               # 右下的刻線
        a = 0.15 + i * 0.16
        r0, r1 = 0.84, 0.93
        p0, p1 = shape(r0)[int((a / math.tau) * 120)], shape(r1)[int((a / math.tau) * 120)]
        d.line([p0, p1], fill=INK, width=int(S * 0.008))
    return im.resize((size, size), Image.LANCZOS)


def banner(w=384, h=1024):
    """掛旗：深藍底、金邊、燕尾。A=形狀"""
    W, H = w * 2, h * 2
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    m, tail = 14, int(W * 0.30)
    out = [(m, 0), (W - m, 0), (W - m, H - m), (W / 2, H - tail), (m, H - m)]
    d.polygon(out, fill=hexrgb(NAVY) + (255,))
    for inset, wd, col in ((22, 26, GOLD), (62, 8, GOLD2)):
        q = [(m + inset, -40), (W - m - inset, -40), (W - m - inset, H - m - inset * 2.1), (W / 2, H - tail - inset * 1.15), (m + inset, H - m - inset * 2.1)]
        d.line(q + [q[0]], fill=hexrgb(col) + (255,), width=wd, joint="curve")
    crest_shapes(d, W / 2, H * 0.40, W * 0.40, hexrgb(GOLD) + (255,), hexrgb(NAVY2) + (255,), hexrgb("#a9dcf2") + (255,))
    for y in (H * 0.12, H * 0.68):                       # 橫帶與菱形
        d.line([(m + 80, y), (W - m - 80, y)], fill=hexrgb(GOLD) + (255,), width=9)
        for i in range(5):
            x = W * (0.26 + 0.12 * i)
            s = 20
            d.polygon([(x, y - s), (x + s, y), (x, y + s), (x - s, y)], fill=hexrgb(GOLD) + (255,))
    a = np.asarray(im).astype(float)
    n = fbm(W, H, 300, 6, 5)
    weave = 1 + 0.05 * np.sin(np.arange(H) * 1.3)[:, None] * np.sin(np.arange(W) * 1.3)[None]
    a[..., :3] *= (0.86 + 0.28 * n[..., None]) * weave[..., None]
    Image.fromarray(np.clip(a, 0, 255).astype("u1"), "RGBA").resize((w, h), Image.LANCZOS).save(os.path.join(OUT, "banner.png"), optimize=True)


def seals():
    for k in ("atk", "hp", "shield", "uses", "soul"):
        seal(k).save(os.path.join(OUT, f"seal_{k}.png"), optimize=True)


ALL = {"seals": seals, "floor": floor, "noise": noise, "paper": paper, "crest": crest, "icon": icon, "banner": banner}

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    a = ap.parse_args()
    os.makedirs(OUT, exist_ok=True)
    import ui_textures                                   # 介面九宮格與卡框
    ALL.update(ui_textures.PARTS)
    for name, fn in ALL.items():
        if not a.only or name in a.only.split(","):
            fn()
            print(name, "完成", flush=True)
