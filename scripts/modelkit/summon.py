"""角色召喚的場景道具：攤開來能站人的大課本、肖像的鎏金畫框"""
import numpy as np

from .sdf import box, ell, rgb, torus, tube
from .devices import obj
from .props import GOLD, block, put, scenery

W, D = 0.40, 0.29            # 半開本的寬、半高


def _rise(a, lift=0.0):
    """書頁的弧度：靠書溝處鼓起，往書口落下"""
    return 0.050 * np.sin(np.pi * np.clip(a / W, 0, 1) ** 0.42) + lift


def _sheet(m, x, lo, hi, z0, z1, col, bone):
    """沿 z 拉伸的薄片：上下兩面的高度各是一條曲線。直接做網格，弧面才平滑"""
    x, lo, hi = (np.asarray(v, float) for v in (x, lo, hi))
    n, V, N, F = len(x), [], [], []
    for y, up in ((hi, 1.0), (lo, -1.0)):
        d = np.gradient(y, x)
        nn = np.column_stack([-d, np.ones(n), np.zeros(n)]) * up
        nn /= np.linalg.norm(nn, axis=1, keepdims=True)
        o = len(V)
        for i in range(n):
            for z in (z0, z1):
                V.append((x[i], y[i], z))
                N.append(nn[i])
        for i in range(n - 1):
            q = (o + 2 * i, o + 2 * i + 1, o + 2 * i + 3, o + 2 * i + 2)
            F += [(q[0], q[1], q[2]), (q[0], q[2], q[3])]
    for z, nz in ((z0, -1.0), (z1, 1.0)):                                             # 上下書口
        o = len(V)
        for i in range(n):
            V += [(x[i], lo[i], z), (x[i], hi[i], z)]
            N += [(0, 0, nz)] * 2
        for i in range(n - 1):
            F += [(o + 2 * i, o + 2 * i + 1, o + 2 * i + 3), (o + 2 * i, o + 2 * i + 3, o + 2 * i + 2)]
    for i, nx in ((0, -1.0), (n - 1, 1.0)):
        o, k = len(V), nx * np.sign(x[-1] - x[0])
        V += [(x[i], lo[i], z0), (x[i], hi[i], z0), (x[i], hi[i], z1), (x[i], lo[i], z1)]
        N += [(k, 0, 0)] * 4
        F += [(o, o + 1, o + 2), (o, o + 2, o + 3)]
    V, N, F = np.array(V), np.array(N), np.array(F)
    fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])                   # 三角形一律轉成朝外
    bad = np.einsum("ij,ij->i", fn, N[F].mean(1)) < 0
    F[bad] = F[bad][:, ::-1]
    m.raw(V, F, np.tile(rgb(col), (len(V), 1)), N, bone, "matte", "ink", 0.0)


def _ruled(m, x, y, z, w, col, bone):
    """貼在書頁上的一條墨線（沿 x）"""
    _sheet(m, x, np.asarray(y) - 0.004, np.asarray(y) + 0.0022, z - w, z + w, col, bone)


def grimoire():
    """攤平的《基礎魔導概論》。leaf1..5 是翻動的書頁，靜止時全部躺在右半邊"""
    m = obj("grimoire", 0.16)
    m.bone("cover_r", "body", (0, 0.020, 0))
    m.bone("cover_l", "body", (0, 0.020, 0))
    c = m.piece(0.0125, 0.003, "cloth", "ink", 1600)
    g = m.piece(0.0105, 0.002, "metal", "ink", 1300)
    c.add(box((0, 0.012, 0), (0.030, 0.012, D + 0.020), 0.006), "#1b2c54", "body")
    x = W * np.linspace(0, 1, 26) ** 1.5                                              # 書溝附近彎得急，切得密
    for s, b in ((1, "cover_r"), (-1, "cover_l")):
        c.add(box(((W / 2 + 0.018) * s, 0.012, 0), (W / 2 + 0.006, 0.010, D + 0.022), 0.006), "#22386b", b)
        for z in (-1, 1):
            g.add(box(((W + 0.012) * s, 0.013, z * (D + 0.004)), (0.036, 0.016, 0.036), 0.008), GOLD, b)
        top = lambda a: 0.040 + _rise(np.asarray(a))
        _sheet(m, x * s, np.full(len(x), 0.021), top(x), -D, D, "#d8c8a2", b)
        for i in range(4):                                                            # 書口看得到一疊一疊的紙
            y = 0.026 + i * 0.0045
            _sheet(m, np.array([W - 0.002, W + 0.0025]) * s, [y, y], [y + 0.0012, y + 0.0012], -D - 0.0025, D + 0.0025, "#a08c66", b)
        ink_ = lambda a, z, w, col: _ruled(m, np.asarray(a) * s, top(a), z, w, col, b)
        for z in (-0.250, 0.250):                                                     # 版框
            ink_(np.linspace(0.045, W - 0.030, 16), z, 0.0022, "#7a5a3a")
        for t in (0.045, W - 0.030):
            ink_([t - 0.0022, t + 0.0022], 0.0, 0.250, "#7a5a3a")
        r = np.random.default_rng(3 if s > 0 else 8)
        for i in range(11):                                                           # 一行行咒文，一個字一個字
            z, a = -0.215 + i * 0.043, 0.070
            end = r.uniform(0.26, W - 0.055)
            while a < end:
                w = r.uniform(0.012, 0.034)
                ink_(np.linspace(a, min(a + w, end + 0.01), 3), z, 0.0046, "#54443a")
                a += w + 0.009
    for i in range(5):                                                                # 翻動的書頁
        b = "leaf%d" % (i + 1)
        m.bone(b, "body", (0, 0.034, 0))
        y = 0.040 + _rise(x, 0.003 + i * 0.0014)
        _sheet(m, x, y, y + 0.0022, -D + 0.003, D - 0.003, "#dccda8", b)
        for up in (1, 0):
            r = np.random.default_rng(20 + i * 2 + up)
            for j in range(9):
                a = np.linspace(0.07, r.uniform(0.24, W - 0.06), 10)
                h = 0.040 + _rise(a, 0.003 + i * 0.0014) + (0.0022 if up else -0.0002)
                _sheet(m, a, h - (0.0 if up else 0.0012), h + (0.0012 if up else 0.0), -0.200 + j * 0.050 - 0.0042, -0.200 + j * 0.050 + 0.0042, "#6a5846", b)
    m.bone("tail1", "body", (0.02, 0.05, D))
    t = m.piece(0.0100, 0.0, "cloth", "ink", 300)
    t.add(tube([(0.02, 0.075, 0.18), (0.03, 0.058, D + 0.03), (0.055, 0.010, D + 0.09), (0.05, 0.004, D + 0.17)], [0.011, 0.012, 0.013, 0.010], 5), "#a8302a", "tail1")
    return m


def portrait_frame():
    """鎏金畫框：內框 1.571×1，正面朝 -z，中心在原點"""
    m = scenery("portrait_frame", 1.3)
    hw, hh = 176 / 224, 0.5
    dark = "#8a6428"
    for s in (1, -1):
        put(m, block((0, s * (hh + 0.055), 0), (hw + 0.11, 0.055, 0.055), 0.025, GOLD), "metal")
        put(m, block((s * (hw + 0.055), 0, 0), (0.055, hh + 0.11, 0.055), 0.025, GOLD), "metal")
        put(m, block((0, s * (hh + 0.010), -0.045), (hw + 0.02, 0.014, 0.020), 0.008, dark), "metal")
        put(m, block((s * (hw + 0.010), 0, -0.045), (0.014, hh + 0.02, 0.020), 0.008, dark), "metal")
    put(m, block((0, 0, 0.045), (hw + 0.02, hh + 0.02, 0.012), 0.005, "#2a2030"), "wood")
    g = m.piece(0.014, 0.012, "metal", "ink", 1500)
    for sx in (1, -1):
        for sy in (1, -1):                                                            # 四角的葉飾
            x, y = sx * (hw + 0.06), sy * (hh + 0.06)
            g.add(ell((x, y, -0.05), (0.070, 0.070, 0.035)), "#d9b45a")
            g.add(tube([(x, y, -0.05), (x - sx * 0.10, y + sy * 0.035, -0.05), (x - sx * 0.20, y, -0.045)], [0.030, 0.026, 0.008], 4), GOLD)
            g.add(tube([(x, y, -0.05), (x + sx * 0.035, y - sy * 0.10, -0.05), (x, y - sy * 0.20, -0.045)], [0.030, 0.026, 0.008], 4), GOLD)
    y = hh + 0.10                                                                     # 頂上的校徽座
    g.add(ell((0, y + 0.045, -0.03), (0.105, 0.085, 0.040)), GOLD)
    for s in (1, -1):
        g.add(tube([(0, y, -0.03), (0.13 * s, y + 0.055, -0.03), (0.23 * s, y + 0.015, -0.03), (0.30 * s, y + 0.045, -0.03)], [0.034, 0.030, 0.022, 0.010], 5), GOLD)
    h = m.piece(0.014, 0.0, "glow", "ink", 260, param=0.4)
    h.add(ell((0, y + 0.050, -0.066), (0.048, 0.048, 0.026)), "#8fd4ff")
    return m


# ---------------------------------------------------------------- 卡包：封好的課本。書皮是白的，由遊戲染成派系的顏色

BW, BH, BD = 0.50, 0.70, 0.105                                                        # 書的半寬、半高、書頁半厚；正面朝 -z，書脊在 +x


def tome_cover():
    """一片書皮（前後共用）：壓凹的框線留在布面上"""
    m = scenery("tome_cover", BH)
    put(m, block((0, 0, 0), (BW, BH, 0.022), 0.016, "#f2eee6"), "cloth")
    for s in (1, -1):
        put(m, block((0, s * (BH - 0.105), -0.022), (BW - 0.085, 0.008, 0.006), 0.003, "#a9a39a"), "cloth")
        put(m, block((s * (BW - 0.085), 0, -0.022), (0.008, BH - 0.105, 0.006), 0.003, "#a9a39a"), "cloth")
    return m


def tome_spine():
    m = scenery("tome_spine", BH)
    put(m, block((0, 0, 0), (0.030, BH, BD + 0.036), 0.024, "#d6d0c6"), "cloth")
    for y in (-0.46, -0.16, 0.16, 0.46):                                              # 書脊的竹節
        put(m, block((0.012, y, 0), (0.030, 0.022, BD + 0.040), 0.014, "#f2eee6"), "cloth")
    return m


def tome_pages():
    m = scenery("tome_pages", BH)
    n = 9
    for i in range(n):                                                                # 一疊疊的紙，深淺相間
        z = (i - (n - 1) / 2) * 2 * BD / n
        k = 0.010 if i % 2 else 0.0
        put(m, block((0.012, 0, z), (BW - 0.030 - k, BH - 0.030 - k, BD / n + 0.001), 0.003, "#efe3c4" if i % 2 == 0 else "#c9b488"), "matte")
    return m


def tome_gilt():
    """封面的金工：四角包片、圓形星盤與中央的寶石"""
    m = scenery("tome_gilt", BH)
    for sx in (1, -1):
        for sy in (1, -1):
            x, y = sx * (BW - 0.055), sy * (BH - 0.055)
            put(m, block((x, y, -0.004), (0.066, 0.066, 0.030), 0.014, GOLD), "metal")
            put(m, block((x - sx * 0.075, y + sy * 0.030, -0.018), (0.040, 0.022, 0.012), 0.010, GOLD), "metal")
            put(m, block((x + sx * 0.030, y - sy * 0.075, -0.018), (0.022, 0.040, 0.012), 0.010, GOLD), "metal")
    g = m.piece(0.0085, 0.004, "metal", "ink", 2600)
    for r, w in ((0.255, 0.014), (0.205, 0.007)):
        g.add(torus((0, 0.06, -0.026), r, w, (90, 0, 0)), GOLD)
    for i in range(8):                                                                # 八芒的光
        a = np.pi * i / 4 + np.pi / 2
        r0, r1 = 0.095, 0.245 if i % 2 == 0 else 0.185
        g.add(tube([(np.cos(a) * r0, 0.06 + np.sin(a) * r0, -0.028), (np.cos(a) * r1, 0.06 + np.sin(a) * r1, -0.026)], [0.020, 0.004], 2), "#e2bd62")
    g.add(torus((0, 0.06, -0.030), 0.092, 0.013, (90, 0, 0)), "#e2bd62")
    h = m.piece(0.0085, 0.0, "glow", "mana", 700, soft=0.0)
    h.add(ell((0, 0.06, -0.034), (0.078, 0.078, 0.040)), (0.85, 0.30, 0.4))
    return m


def tome_band():
    """緞帶與封蠟"""
    m = scenery("tome_band", BH)
    d = BD + 0.050
    r, r2 = "#f1e2b8", "#c9a24a"
    for z in (-d, d):
        put(m, block((0, -0.36, z), (BW + 0.012, 0.045, 0.006), 0.004, r), "cloth")
        put(m, block((-0.27, 0, z * 1.01), (0.045, BH + 0.012, 0.006), 0.004, r), "cloth")
        for s in (1, -1):
            put(m, block((0, -0.36 + s * 0.036, z * 1.03), (BW + 0.012, 0.004, 0.005), 0.002, r2), "cloth")
            put(m, block((-0.27 + s * 0.036, 0, z * 1.04), (0.004, BH + 0.012, 0.005), 0.002, r2), "cloth")
    for s in (1, -1):
        put(m, block((s * (BW + 0.010 + (0.020 if s > 0 else 0)), -0.36, 0), (0.006, 0.045, d), 0.004, r), "cloth")
        put(m, block((-0.27, s * (BH + 0.010), 0), (0.045, 0.006, d), 0.004, r), "cloth")
    w = m.piece(0.0085, 0.010, "gloss", "ink", 1200)
    c = (-0.27, -0.36, -d - 0.022)
    rnd = np.random.default_rng(5)
    for i in range(9):
        a = 2 * np.pi * i / 9
        w.add(ell((c[0] + np.cos(a) * 0.082, c[1] + np.sin(a) * 0.082, c[2] + 0.004), (0.046 + rnd.uniform(-0.010, 0.012), 0.046 + rnd.uniform(-0.010, 0.012), 0.020)), "#a3231f")
    w.add(ell(c, (0.108, 0.108, 0.022)), "#a3231f")
    w.add(torus((c[0], c[1], c[2] - 0.018), 0.070, 0.008, (90, 0, 0)), "#c8443a")
    for i in range(5):
        a = np.pi / 2 + 2 * np.pi * i / 5
        w.add(tube([(c[0], c[1], c[2] - 0.022), (c[0] + np.cos(a) * 0.052, c[1] + np.sin(a) * 0.052, c[2] - 0.018)], [0.017, 0.004], 2), "#e0685a")
    return m


ALL = {f.__name__: f for f in (grimoire, portrait_frame, tome_cover, tome_spine, tome_pages, tome_gilt, tome_band)}
