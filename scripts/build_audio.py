#!/usr/bin/env python3
"""以程式合成遊戲音效與配樂（不使用任何外部素材）。

用法：
    pip install numpy
    python3 scripts/build_audio.py

輸出：
    game/assets/audio/sfx/*.wav   短音效（16-bit 單聲道）
    game/assets/audio/music/*.mp3 配樂（需要 ffmpeg；沒有 ffmpeg 時輸出 .wav）
"""

import shutil
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "game" / "assets" / "audio"
SR = 44100
rng = np.random.default_rng(20261222)


# ---------------------------------------------------------------- 基本工具

def t_axis(dur):
    return np.arange(int(SR * dur)) / SR


def env(n, a=0.005, d=0.1, s=0.0, r=0.1, hold=0.0):
    """ADSR 包絡（秒），回傳長度 n 的陣列。"""
    out = np.zeros(n)
    ai, di, hi, ri = (int(SR * x) for x in (a, d, hold, r))
    i = 0
    seg = min(ai, n - i)
    out[i:i + seg] = np.linspace(0, 1, ai, endpoint=False)[:seg]
    i += seg
    seg = min(di, n - i)
    out[i:i + seg] = np.linspace(1, s, di, endpoint=False)[:seg]
    i += seg
    seg = min(hi, n - i)
    out[i:i + seg] = s
    i += seg
    seg = min(ri, n - i)
    out[i:i + seg] = np.linspace(s, 0, ri, endpoint=False)[:seg]
    return out


def exp_env(n, tau):
    return np.exp(-np.arange(n) / (SR * tau))


def sine(freq, dur, phase=0.0):
    t = t_axis(dur)
    if np.ndim(freq) == 0:
        return np.sin(2 * np.pi * freq * t + phase)
    return np.sin(2 * np.pi * np.cumsum(freq) / SR + phase)


def saw(freq, dur):
    t = t_axis(dur)
    ph = (freq * t) % 1.0 if np.ndim(freq) == 0 else (np.cumsum(freq) / SR) % 1.0
    return 2.0 * ph - 1.0


def square(freq, dur, duty=0.5):
    t = t_axis(dur)
    ph = (freq * t) % 1.0 if np.ndim(freq) == 0 else (np.cumsum(freq) / SR) % 1.0
    return np.where(ph < duty, 1.0, -1.0)


def tri(freq, dur):
    return 2.0 * np.abs(saw(freq, dur)) - 1.0


def noise(dur):
    return rng.uniform(-1, 1, int(SR * dur))


def lowpass(x, cutoff):
    """一階低通；cutoff 可為常數或逐樣本陣列。"""
    cutoff = np.broadcast_to(np.asarray(cutoff, dtype=float), x.shape)
    alpha = 1.0 - np.exp(-2 * np.pi * cutoff / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += alpha[i] * (x[i] - acc)
        y[i] = acc
    return y


def lowpass_fast(x, cutoff):
    """常數截止頻率的一階低通（向量化近似：多次移動平均）。"""
    k = max(1, int(SR / (cutoff * 2.5)))
    kernel = np.ones(k) / k
    y = np.convolve(x, kernel, mode="same")
    return np.convolve(y, kernel, mode="same")


def highpass_fast(x, cutoff):
    return x - lowpass_fast(x, cutoff)


def bandpass(x, lo, hi):
    return highpass_fast(lowpass_fast(x, hi), lo)


def add_at(x, sig, start):
    """把 sig 疊加到 x 的 start 位置（超出部分截掉）。"""
    start = int(start)
    if start >= len(x):
        return
    end = min(len(x), start + len(sig))
    x[start:end] += sig[: end - start]


def pad(x, dur):
    n = int(SR * dur)
    if len(x) >= n:
        return x[:n]
    return np.concatenate([x, np.zeros(n - len(x))])


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def delay(x, dt, n=0):
    return np.concatenate([np.zeros(int(SR * dt)), x])[: len(x) + int(SR * dt) if n == 0 else n]


def reverb(x, size=0.35, wet=0.3, tail=1.2):
    """簡易殘響：多個衰減延遲的疊加。"""
    out = np.concatenate([x, np.zeros(int(SR * tail))])
    taps = [(0.029, 0.6), (0.037, 0.55), (0.043, 0.5), (0.051, 0.45), (0.067, 0.4), (0.083, 0.33)]
    wetsig = np.zeros_like(out)
    for dt, g in taps:
        d = int(SR * dt * (0.5 + size))
        fb = g * (0.75 + size * 0.2)
        buf = np.zeros_like(out)
        buf[d:] = out[:-d] * g
        # 回授
        for k in range(1, 6):
            dd = d * (k + 1)
            if dd >= len(out):
                break
            buf[dd:] += out[:-dd] * g * fb ** k
        wetsig += buf
    wetsig = lowpass_fast(wetsig, 5000)
    return out * (1 - wet) + wetsig * wet / len(taps) * 2.5


def norm(x, peak=0.9):
    m = np.max(np.abs(x))
    return x if m < 1e-9 else x / m * peak


def fade(x, fin=0.002, fout=0.02):
    n = len(x)
    a = min(int(SR * fin), n)
    b = min(int(SR * fout), n)
    x = x.copy()
    x[:a] *= np.linspace(0, 1, a)
    x[n - b:] *= np.linspace(1, 0, b)
    return x


def write_wav(path, x, stereo=False):
    path.parent.mkdir(parents=True, exist_ok=True)
    x = np.clip(x, -1, 1)
    if stereo:
        data = (x * 32767).astype("<i2").reshape(-1)
        ch = 2
    else:
        data = (x * 32767).astype("<i2")
        ch = 1
    with wave.open(str(path), "wb") as w:
        w.setnchannels(ch)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def note_freq(n):
    """MIDI 音高轉頻率。"""
    return 440.0 * 2 ** ((n - 69) / 12)


# ---------------------------------------------------------------- 音效

def sfx_ui_click():
    d = 0.08
    x = sine(1800, d) * exp_env(int(SR * d), 0.012) + sine(900, d) * exp_env(int(SR * d), 0.02) * 0.5
    return fade(x) * 0.6


def sfx_ui_hover():
    d = 0.06
    f = np.linspace(1200, 1600, int(SR * d))
    return fade(sine(f, d) * exp_env(int(SR * d), 0.015)) * 0.25


def sfx_ui_back():
    d = 0.12
    f = np.linspace(900, 500, int(SR * d))
    return fade(sine(f, d) * exp_env(int(SR * d), 0.03)) * 0.5


def sfx_error():
    d = 0.25
    x = square(160, d, 0.3) * env(int(SR * d), 0.005, 0.05, 0.6, 0.1, 0.08)
    return fade(lowpass_fast(x, 1500)) * 0.4


def sfx_card_draw():
    d = 0.22
    n = noise(d)
    f = np.linspace(2000, 6000, len(n))
    x = bandpass(n, 1500, 7000) * env(len(n), 0.01, 0.18, 0, 0.02)
    x += sine(f, d) * 0.05 * exp_env(len(n), 0.05)
    return fade(x) * 0.8


def sfx_card_play():
    d = 0.35
    n = noise(d)
    whoosh = bandpass(n, 400, 3000) * env(len(n), 0.04, 0.25, 0, 0.05)
    thump = sine(np.linspace(180, 70, len(n)), d) * exp_env(len(n), 0.06)
    return fade(norm(whoosh * 0.7 + thump, 0.85))


def sfx_summon():
    d = 1.4
    n = int(SR * d)
    t = t_axis(d)
    chord = sum(sine(note_freq(m), d) for m in (57, 64, 69, 73, 76)) / 5
    shimmer = sine(note_freq(88) * (1 + 0.003 * np.sin(2 * np.pi * 6 * t)), d) * 0.3
    rise = bandpass(noise(d), 600, 5000) * np.linspace(0, 1, n) ** 2 * 0.5
    boom = sine(np.linspace(110, 45, n), d) * exp_env(n, 0.25)
    e = env(n, 0.3, 0.6, 0.4, 0.5)
    x = (chord + shimmer) * e + rise * env(n, 0.5, 0.3, 0, 0.1) + boom * np.concatenate([np.zeros(int(SR * 0.45)), np.ones(n - int(SR * 0.45))])
    return fade(norm(reverb(x, 0.5, 0.35, 0.8), 0.85))


def sfx_attack():
    d = 0.32
    n = noise(d)
    f = np.linspace(800, 3000, len(n))
    x = bandpass(n, 500, 4000) * env(len(n), 0.06, 0.2, 0, 0.05)
    x += sine(f, d) * 0.08 * env(len(n), 0.06, 0.2, 0, 0.05)
    return fade(norm(x, 0.8))


def sfx_hit():
    d = 0.3
    n = int(SR * d)
    body = sine(np.linspace(220, 60, n), d) * exp_env(n, 0.06)
    crack = highpass_fast(noise(d), 1500) * exp_env(n, 0.02)
    return fade(norm(body + crack * 0.7, 0.9))


def sfx_hit_heavy():
    d = 0.6
    n = int(SR * d)
    body = sine(np.linspace(160, 35, n), d) * exp_env(n, 0.15)
    crunch = lowpass_fast(noise(d), 2500) * exp_env(n, 0.08)
    x = norm(body * 1.2 + crunch * 0.8, 0.95)
    return fade(np.tanh(x * 2.0) * 0.8)


def sfx_death():
    d = 1.1
    n = int(SR * d)
    f = np.linspace(400, 60, n)
    groan = saw(f, d) * exp_env(n, 0.35)
    groan = lowpass_fast(groan, 1200)
    dust = bandpass(noise(d), 300, 3000) * env(n, 0.1, 0.9, 0, 0.1) * 0.4
    return fade(norm(reverb(groan + dust, 0.4, 0.3, 0.6), 0.8))


def sfx_heal():
    d = 1.2
    n = int(SR * d)
    notes = [72, 76, 79, 84, 88]
    x = np.zeros(n)
    for i, m in enumerate(notes):
        st = int(SR * 0.08 * i)
        dd = d - 0.08 * i
        s = sine(note_freq(m), dd) * exp_env(int(SR * dd), 0.35) + sine(note_freq(m) * 2, dd) * 0.2 * exp_env(int(SR * dd), 0.15)
        add_at(x, s, st)
    return fade(norm(reverb(x, 0.6, 0.4, 0.8), 0.7))


def sfx_shield():
    d = 0.8
    n = int(SR * d)
    t = t_axis(d)
    x = sine(note_freq(67), d) + sine(note_freq(74), d) * 0.7 + sine(note_freq(79) * (1 + 0.004 * np.sin(2 * np.pi * 9 * t)), d) * 0.5
    x *= env(n, 0.02, 0.2, 0.3, 0.5)
    ring = sine(2400, d) * exp_env(n, 0.1) * 0.2
    return fade(norm(reverb(x + ring, 0.5, 0.35, 0.6), 0.7))


def sfx_fire():
    d = 1.0
    n = int(SR * d)
    roar = lowpass(noise(d), np.linspace(4000, 600, n)) * env(n, 0.03, 0.4, 0.4, 0.5)
    crackle = np.zeros(n)
    for _ in range(40):
        p = rng.integers(0, n - 400)
        crackle[p:p + 300] += highpass_fast(noise(300 / SR), 2000) * exp_env(300, 0.002) * rng.uniform(0.3, 1)
    boom = sine(np.linspace(120, 40, n), d) * exp_env(n, 0.15)
    return fade(norm(roar * 1.2 + crackle * 0.5 + boom * 0.8, 0.9))


def sfx_water():
    d = 1.1
    n = int(SR * d)
    wave_ = lowpass(noise(d), 800 + 600 * np.sin(np.linspace(0, 3 * np.pi, n)) ** 2) * env(n, 0.15, 0.5, 0.3, 0.4)
    bubbles = np.zeros(n)
    for _ in range(18):
        p = rng.integers(0, n - 4000)
        bd = 0.06
        f0 = rng.uniform(500, 1400)
        b = sine(np.linspace(f0, f0 * 1.8, int(SR * bd)), bd) * exp_env(int(SR * bd), 0.02)
        add_at(bubbles, b * 0.35, p)
    return fade(norm(wave_ * 1.4 + bubbles, 0.85))


def sfx_nature():
    d = 1.2
    n = int(SR * d)
    rustle = bandpass(noise(d), 1500, 6000) * (0.5 + 0.5 * np.sin(np.linspace(0, 14 * np.pi, n)) ** 2) * env(n, 0.2, 0.6, 0.2, 0.4)
    chime = np.zeros(n)
    for i, m in enumerate((79, 83, 86, 91)):
        st = int(SR * (0.1 + 0.12 * i))
        s = sine(note_freq(m), 0.6) * exp_env(int(SR * 0.6), 0.15)
        add_at(chime, s * 0.4, st)
    creak = lowpass_fast(saw(np.linspace(90, 130, n), d), 600) * env(n, 0.2, 0.6, 0, 0.3) * 0.3
    return fade(norm(reverb(rustle * 0.6 + chime + creak, 0.4, 0.3, 0.5), 0.75))


def sfx_wind():
    d = 1.3
    n = int(SR * d)
    cutoff = 600 + 2200 * np.sin(np.linspace(0, np.pi, n)) ** 2
    gust = lowpass(noise(d), cutoff) * env(n, 0.3, 0.5, 0.5, 0.5)
    whistle = sine(cutoff * 0.9, d) * 0.06 * env(n, 0.3, 0.5, 0.5, 0.5)
    return fade(norm(gust * 1.5 + whistle, 0.85))


def sfx_earth():
    d = 1.2
    n = int(SR * d)
    rumble = lowpass_fast(noise(d), 200) * env(n, 0.05, 0.6, 0.3, 0.5) * 3
    crash = np.zeros(n)
    for _ in range(10):
        p = rng.integers(0, n // 2)
        cd = 0.25
        c = lowpass_fast(noise(cd), rng.uniform(800, 2500)) * exp_env(int(SR * cd), 0.05)
        add_at(crash, c * rng.uniform(0.4, 1), p)
    boom = sine(np.linspace(80, 30, n), d) * exp_env(n, 0.3)
    return fade(np.tanh(norm(rumble + crash + boom * 1.2, 1.0) * 1.8) * 0.85)


def sfx_dark():
    d = 1.4
    n = int(SR * d)
    t = t_axis(d)
    drone = sum(saw(note_freq(m) * (1 + 0.006 * np.sin(2 * np.pi * (0.7 + i) * t)), d) for i, m in enumerate((38, 45, 50)))
    drone = lowpass(drone, np.linspace(300, 1800, n)) * env(n, 0.2, 0.6, 0.4, 0.5) / 3
    whisper = bandpass(noise(d), 2000, 6000) * (0.5 + 0.5 * np.sin(2 * np.pi * 5 * t)) * env(n, 0.4, 0.5, 0.2, 0.4) * 0.3
    return fade(norm(reverb(drone + whisper, 0.7, 0.45, 1.0), 0.85))


def sfx_holy():
    d = 1.8
    n = int(SR * d)
    t = t_axis(d)
    voices = [60, 64, 67, 72, 76, 79]
    choir = np.zeros(n)
    for i, m in enumerate(voices):
        f = note_freq(m) * (1 + 0.004 * np.sin(2 * np.pi * (5 + i * 0.3) * t))
        v = saw(f, d)
        choir += lowpass_fast(v, 2500)
    choir = choir / len(voices) * env(n, 0.35, 0.5, 0.6, 0.8)
    bell = sum(sine(note_freq(84) * k, d) * exp_env(n, 0.6 / k) / k for k in (1, 2.76, 5.4))
    return fade(norm(reverb(choir + bell * 0.4, 0.8, 0.5, 1.2), 0.75))


def sfx_arcane():
    d = 1.0
    n = int(SR * d)
    t = t_axis(d)
    f = 600 * 2 ** (np.sin(2 * np.pi * 3 * t) * 0.5 + t * 1.5)
    zap = sine(f, d) * env(n, 0.01, 0.3, 0.4, 0.5) * 0.5
    sparkle = np.zeros(n)
    for _ in range(25):
        p = rng.integers(0, n - 3000)
        sd = 0.05
        s = sine(rng.uniform(2500, 6000), sd) * exp_env(int(SR * sd), 0.01)
        add_at(sparkle, s * 0.4, p)
    hum = square(note_freq(45), d, 0.25) * 0.15 * env(n, 0.05, 0.3, 0.5, 0.5)
    hum = lowpass_fast(hum, 900)
    return fade(norm(reverb(zap + sparkle + hum, 0.4, 0.3, 0.6), 0.8))


def sfx_plague():
    d = 1.4
    n = int(SR * d)
    t = t_axis(d)
    hiss = bandpass(noise(d), 1500, 7000) * env(n, 0.2, 0.5, 0.5, 0.6) * 0.6
    bub = np.zeros(n)
    for _ in range(30):
        p = rng.integers(0, n - 5000)
        bd = 0.08
        f0 = rng.uniform(150, 400)
        b = sine(np.linspace(f0, f0 * 2.2, int(SR * bd)), bd) * exp_env(int(SR * bd), 0.025)
        add_at(bub, b * 0.4, p)
    drone = lowpass_fast(saw(note_freq(37) * (1 + 0.01 * np.sin(2 * np.pi * 2 * t)), d), 500) * env(n, 0.3, 0.5, 0.4, 0.5) * 0.4
    return fade(norm(hiss + bub + drone, 0.8))


def sfx_counter():
    d = 0.9
    n = int(SR * d)
    shatter = np.zeros(n)
    for _ in range(35):
        p = rng.integers(0, n // 2)
        sd = 0.12
        s = sine(rng.uniform(2000, 7000), sd) * exp_env(int(SR * sd), rng.uniform(0.01, 0.05))
        add_at(shatter, s * rng.uniform(0.2, 0.6), p)
    burst = highpass_fast(noise(d), 2500) * exp_env(n, 0.06)
    sweep = saw(np.linspace(1200, 150, n), d) * exp_env(n, 0.25) * 0.3
    return fade(norm(reverb(shatter + burst + lowpass_fast(sweep, 3000), 0.4, 0.3, 0.5), 0.85))


def sfx_turn():
    d = 1.4
    n = int(SR * d)
    x = np.zeros(n)
    for i, m in enumerate((62, 69, 74)):
        st = int(SR * 0.12 * i)
        dd = d - 0.12 * i
        tone = saw(note_freq(m), dd)
        tone = lowpass_fast(tone, 2200) * env(int(SR * dd), 0.02, 0.25, 0.5, 0.6)
        add_at(x, tone, st)
    return fade(norm(reverb(x, 0.6, 0.35, 0.8), 0.6))


def sfx_victory():
    d = 3.2
    n = int(SR * d)
    seq = [(0.0, [60, 64, 67]), (0.35, [62, 65, 69]), (0.7, [64, 67, 72]), (1.1, [65, 69, 72, 77])]
    x = np.zeros(n)
    for st, chord in seq:
        dd = d - st
        nn = int(SR * dd)
        c = sum(lowpass_fast(saw(note_freq(m), dd), 3000) + sine(note_freq(m + 12), dd) * 0.4 for m in chord) / len(chord)
        e = env(nn, 0.02, 0.3, 0.6, 1.2, 0.15 if st < 1.0 else 1.0)
        x[int(SR * st):int(SR * st) + nn] += c * e
    timp = sine(np.linspace(90, 60, n), d) * exp_env(n, 0.4) * 0.8
    return fade(norm(reverb(x + timp, 0.7, 0.4, 1.2), 0.85))


def sfx_defeat():
    d = 3.0
    n = int(SR * d)
    seq = [(0.0, [57, 60, 64]), (0.6, [55, 58, 62]), (1.2, [53, 56, 60]), (1.8, [52, 55, 59])]
    x = np.zeros(n)
    for st, chord in seq:
        dd = d - st
        nn = int(SR * dd)
        c = sum(lowpass_fast(saw(note_freq(m - 12), dd), 1500) for m in chord) / len(chord)
        e = env(nn, 0.1, 0.4, 0.5, 1.0, 0.3 if st < 1.8 else 0.8)
        x[int(SR * st):int(SR * st) + nn] += c * e
    return fade(norm(reverb(x, 0.8, 0.5, 1.2), 0.8))


def sfx_pack_open():
    d = 1.2
    n = int(SR * d)
    tear = bandpass(noise(0.35), 1500, 8000) * env(int(SR * 0.35), 0.01, 0.3, 0, 0.04)
    sweep = sine(np.geomspace(300, 2400, n), d) * env(n, 0.3, 0.5, 0.3, 0.4) * 0.4
    burst = highpass_fast(noise(d), 3000) * np.concatenate([np.zeros(int(SR * 0.7)), exp_env(n - int(SR * 0.7), 0.1)]) * 0.5
    return fade(norm(reverb(mix(tear, sweep + burst), 0.5, 0.35, 0.6), 0.85))


def sfx_reveal_rare():
    d = 1.2
    n = int(SR * d)
    x = np.zeros(n)
    for i, m in enumerate((76, 81, 88)):
        st = int(SR * 0.07 * i)
        dd = d - 0.07 * i
        s = sine(note_freq(m), dd) * exp_env(int(SR * dd), 0.3)
        add_at(x, s, st)
    return fade(norm(reverb(x, 0.6, 0.4, 0.8), 0.75))


def sfx_reveal_legendary():
    d = 2.4
    n = int(SR * d)
    x = np.zeros(n)
    for i, m in enumerate((64, 71, 76, 83, 88, 95)):
        st = int(SR * 0.09 * i)
        dd = d - 0.09 * i
        s = (sine(note_freq(m), dd) + 0.3 * sine(note_freq(m) * 2.01, dd)) * exp_env(int(SR * dd), 0.6)
        add_at(x, s, st)
    choir = sum(lowpass_fast(saw(note_freq(m), d), 2000) for m in (52, 59, 64, 68)) / 4 * env(n, 0.4, 0.6, 0.5, 1.0) * 0.6
    boom = sine(np.linspace(100, 35, n), d) * exp_env(n, 0.4)
    return fade(norm(reverb(x + choir + boom, 0.8, 0.5, 1.4), 0.85))


def sfx_coin():
    d = 0.5
    n = int(SR * d)
    a = sine(note_freq(88), 0.1) * exp_env(int(SR * 0.1), 0.04)
    b = sine(note_freq(93), d - 0.07) * exp_env(int(SR * (d - 0.07)), 0.15)
    x = np.zeros(n)
    x[:len(a)] += a
    add_at(x, b, int(SR * 0.07))
    return fade(x * 0.5)


def sfx_sacrifice():
    d = 1.2
    n = int(SR * d)
    f = np.geomspace(800, 90, n)
    suck = sine(f, d) * env(n, 0.05, 0.9, 0, 0.2) * 0.6
    breath = bandpass(noise(d), 300, 2500) * env(n, 0.3, 0.6, 0, 0.3) * np.linspace(1, 0.2, n)
    return fade(norm(reverb(suck + breath, 0.6, 0.45, 0.9), 0.8))


def sfx_plague_pass():
    d = 1.2
    n = int(SR * d)
    whoosh = lowpass(noise(d), np.linspace(300, 2500, n) * np.linspace(1, 0.3, n)) * env(n, 0.3, 0.6, 0.2, 0.3)
    cough = np.zeros(n)
    for st in (0.3, 0.55):
        cd = 0.15
        c = bandpass(noise(cd), 300, 1500) * exp_env(int(SR * cd), 0.04)
        add_at(cough, c * 0.6, int(SR * st))
    return fade(norm(whoosh * 1.3 + cough, 0.8))


def sfx_device():
    d = 0.6
    n = int(SR * d)
    clunk = lowpass_fast(noise(0.08), 1500) * exp_env(int(SR * 0.08), 0.02)
    hum = sine(note_freq(57), d) * env(n, 0.05, 0.2, 0.3, 0.3) * 0.5 + sine(note_freq(64), d) * env(n, 0.1, 0.2, 0.3, 0.3) * 0.3
    return fade(norm(mix(clunk, hum), 0.7))


def sfx_quest():
    d = 1.5
    n = int(SR * d)
    x = np.zeros(n)
    for i, m in enumerate((67, 72, 76, 79, 84)):
        st = int(SR * 0.1 * i)
        dd = d - 0.1 * i
        s = (sine(note_freq(m), dd) + 0.3 * tri(note_freq(m) * 2, dd)) * exp_env(int(SR * dd), 0.4)
        add_at(x, s, st)
    return fade(norm(reverb(x, 0.6, 0.4, 0.9), 0.7))


def sfx_rps():
    d = 0.45
    n = int(SR * d)
    x = np.zeros(n)
    for st in (0.0, 0.15, 0.3):
        dd = 0.12
        k = lowpass_fast(noise(dd), 900) * exp_env(int(SR * dd), 0.03) + sine(110, dd) * exp_env(int(SR * dd), 0.04)
        add_at(x, k, int(SR * st))
    return fade(norm(x, 0.7))


def sfx_steal():
    """順手牽羊：袖口掠過的風聲、一聲輕彈、錢幣在指縫間滑過"""
    d = 0.62
    n = int(SR * d)
    x = np.zeros(n)
    w = bandpass(noise(0.26), 900, 6500) * env(int(SR * 0.26), 0.12, 0.10, 0.1, 0.03)
    add_at(x, w * 0.9, 0)
    add_at(x, highpass_fast(noise(0.03), 2500) * exp_env(int(SR * 0.03), 0.006) * 0.9, int(SR * 0.24))
    for i, m in enumerate((86, 91, 95)):
        add_at(x, sine(note_freq(m), 0.22) * exp_env(int(SR * 0.22), 0.045) * 0.28, int(SR * (0.27 + 0.055 * i)))
    return fade(norm(reverb(x, 0.25, 0.18, 0.3), 0.75))


def sfx_bluff():
    """吹牛：把牌面朝下按在桌上，再來一小段屏息的撥弦"""
    d = 1.15
    n = int(SR * d)
    x = np.zeros(n)
    slap = lowpass_fast(noise(0.12), 1600) * exp_env(int(SR * 0.12), 0.018) + sine(120, 0.12) * exp_env(int(SR * 0.12), 0.03)
    add_at(x, slap * 0.9, 0)
    for i, m in enumerate((57, 60, 63, 66, 63)):
        k = int(SR * 0.42)
        f = note_freq(m)
        p = (tri(f, 0.42) + 0.4 * sine(f * 2.01, 0.42)) * exp_env(k, 0.075)
        add_at(x, p * (0.34 + 0.05 * i), int(SR * (0.20 + 0.125 * i)))
    return fade(norm(reverb(x, 0.35, 0.25, 0.5), 0.75))


def sfx_dream():
    """入夢：音樂盒倒著轉，慢慢沉下去"""
    d = 1.9
    n = int(SR * d)
    t = t_axis(d)
    x = np.zeros(n)
    for i, m in enumerate((88, 84, 81, 76, 79, 72)):
        l = 0.8
        k = int(SR * l)
        f = note_freq(m) * (1 - 0.018 * np.linspace(0, 1, k))
        b = (sine(f, l) + 0.35 * sine(f * 3.0, l) * exp_env(k, 0.05)) * exp_env(k, 0.26)
        add_at(x, b * 0.32, int(SR * 0.17 * i))
    pad_ = sum(sine(note_freq(m) * (1 + 0.004 * np.sin(2 * np.pi * (0.6 + 0.2 * j) * t)), d) for j, m in enumerate((52, 59, 64, 68))) / 4
    x += pad_ * env(n, 0.5, 0.5, 0.6, 0.7) * 0.45
    x += bandpass(noise(d), 500, 2600) * env(n, 0.7, 0.4, 0.3, 0.6) * 0.06
    return fade(norm(reverb(x, 0.8, 0.5, 1.2), 0.75))


def sfx_soul():
    """魂火：一口從鐵盔裡吐出來的氣，後面跟著很遠的和聲"""
    d = 1.25
    n = int(SR * d)
    t = t_axis(d)
    x = bandpass(noise(d), 300, 1700) * env(n, 0.10, 0.30, 0.25, 0.7) * 0.55
    for j, (m, g) in enumerate(((57, 0.5), (64, 0.4), (69, 0.3), (72, 0.22))):
        vib = 1 + 0.006 * np.sin(2 * np.pi * (4.2 + 0.5 * j) * t + j)
        x += sine(note_freq(m) * vib * (1 + 0.05 * np.exp(-t * 7)), d) * env(n, 0.16 + 0.05 * j, 0.3, 0.45, 0.6) * g * 0.6
    return fade(norm(reverb(x, 0.7, 0.45, 1.0), 0.72))


def sfx_crack():
    """破綻：鐵甲崩開一道口子"""
    d = 0.55
    n = int(SR * d)
    x = np.zeros(n)
    for st, f, g in ((0.0, 1900, 1.0), (0.035, 2650, 0.6), (0.075, 1450, 0.7)):
        k = int(SR * 0.28)
        r = sum(sine(f * m, 0.28) * exp_env(k, 0.05 / m ** 0.5) / m for m in (1.0, 1.47, 2.09, 2.83))
        add_at(x, r * 0.35 * g, int(SR * st))
        add_at(x, highpass_fast(noise(0.05), 1800) * exp_env(int(SR * 0.05), 0.010) * g, int(SR * st))
    return fade(norm(reverb(x, 0.25, 0.2, 0.35), 0.75))


def sfx_march():
    """集結：戰鼓三響，號角在遠處應聲"""
    d = 1.9
    n = int(SR * d)
    x = np.zeros(n)
    for st, g in ((0.0, 1.0), (0.26, 0.7), (0.52, 1.0)):
        k = int(SR * 0.4)
        f = 88 * (1 + 0.5 * np.exp(-np.linspace(0, 0.4, k) * 34))
        add_at(x, (sine(f, 0.4) * exp_env(k, 0.10) + lowpass_fast(noise(0.4), 700) * exp_env(k, 0.03) * 0.6) * g, int(SR * st))
    for st, m, l in ((0.50, 52, 0.28), (0.76, 59, 1.05)):
        k = int(SR * l)
        e = env(k, 0.05, 0.1, 0.8, 0.22 if l < 0.5 else 0.5)
        f = note_freq(m)
        b = sum(sine(f * h * (1 + 0.002 * np.sin(2 * np.pi * 5 * np.linspace(0, l, k))), l) / h ** 1.1 for h in range(1, 8))
        add_at(x, lowpass_fast(b, 1500) * e * 0.30, int(SR * st))
    return fade(norm(reverb(x, 0.5, 0.35, 0.9), 0.78))


def sfx_summon_rise():
    """召喚蓄力：書頁越翻越快，豎琴一路往上爬，和聲漸漸漲滿"""
    r = np.random.default_rng(31)
    d = 2.0
    n = int(SR * d)
    x = np.zeros(n)
    st = 0.0
    while st < d - 0.12:                                   # 翻頁聲
        k = st / d
        w = 0.075 - 0.035 * k
        c = bandpass(r.uniform(-1, 1, int(SR * w)), 900 + 1400 * k, 5200) * env(int(SR * w), w * 0.5, w * 0.4, 0.0, 0.01)
        add_at(x, c * (0.30 + 0.35 * k), int(SR * st))
        st += 0.15 - 0.105 * k
    scale = (57, 60, 64, 67, 69, 72, 76, 79, 81, 84, 88, 91)
    for i, m in enumerate(scale):
        t0 = d * 0.92 * (i / len(scale)) ** 0.82
        l = 0.7
        add_at(x, (sine(note_freq(m), l) + 0.35 * sine(note_freq(m) * 2.0, l)) * exp_env(int(SR * l), 0.20) * (0.16 + 0.018 * i), int(SR * t0))
    swell = np.linspace(0, 1, n) ** 2.2
    x += sum(lowpass_fast(saw(note_freq(m) * (1 + 0.003 * j), d), 1500) for j, m in enumerate((45, 52, 57, 64))) / 4 * swell * 0.55
    x += bandpass(r.uniform(-1, 1, n), 1200, 7000) * swell ** 1.6 * 0.22
    return fade(norm(reverb(x, 0.6, 0.35, 0.8), 0.78))


def sfx_page():
    """翻一頁厚紙：掀起時沙沙一聲，劃過空中，落下時輕輕一拍"""
    r = np.random.default_rng(41)
    d = 0.42
    n = int(SR * d)
    t = t_axis(d)
    w = r.uniform(-1, 1, n)
    x = bandpass(w, 1800, 7500) * np.exp(-((t - 0.05) / 0.028) ** 2) * 0.8                 # 掀起
    crackle = (r.uniform(0, 1, n) > 0.990) * r.uniform(-1, 1, n)
    x += bandpass(crackle, 1500, 6500) * np.exp(-((t - 0.10) / 0.07) ** 2) * 2.2           # 紙的脆聲
    x += bandpass(w, 500, 2600) * np.exp(-((t - 0.17) / 0.070) ** 2) * 0.42                # 劃過空中
    m = int(SR * 0.27)
    k = n - m
    x[m:] += (lowpass_fast(r.uniform(-1, 1, k), 1300) * exp_env(k, 0.020) * 0.9 + bandpass(r.uniform(-1, 1, k), 1200, 5000) * exp_env(k, 0.012) * 0.5)      # 落下
    return fade(norm(x, 0.7))


def sfx_summon_land():
    """召喚降臨：重重一擊砸進書頁，鐘聲與碎光散開"""
    r = np.random.default_rng(32)
    d = 2.2
    n = int(SR * d)
    t = t_axis(d)
    x = sine(46 + 90 * np.exp(-t * 16), d) * exp_env(n, 0.34) * 1.0
    x += lowpass_fast(r.uniform(-1, 1, n), 900) * exp_env(n, 0.09) * 0.8
    for m, g in ((57, 0.5), (64, 0.38), (69, 0.34), (76, 0.24)):          # 鐘：帶一點不諧和的泛音
        f = note_freq(m)
        x += (sine(f, d) + 0.5 * sine(f * 2.76, d) * exp_env(n, 0.25) + 0.25 * sine(f * 5.4, d) * exp_env(n, 0.10)) * exp_env(n, 0.75) * g * 0.5
    for i in range(16):
        l = 0.35
        add_at(x, sine(note_freq(r.choice((81, 84, 88, 91, 93, 96))), l) * exp_env(int(SR * l), 0.07) * 0.10, int(SR * r.uniform(0.08, 1.2)))
    return fade(norm(reverb(x, 0.8, 0.40, 1.2), 0.85))


SFX = {
    "ui_click": sfx_ui_click, "ui_hover": sfx_ui_hover, "ui_back": sfx_ui_back, "error": sfx_error,
    "card_draw": sfx_card_draw, "card_play": sfx_card_play, "summon": sfx_summon,
    "attack": sfx_attack, "hit": sfx_hit, "hit_heavy": sfx_hit_heavy, "death": sfx_death,
    "heal": sfx_heal, "shield": sfx_shield, "fire": sfx_fire, "water": sfx_water,
    "nature": sfx_nature, "wind": sfx_wind, "earth": sfx_earth, "dark": sfx_dark,
    "holy": sfx_holy, "arcane": sfx_arcane, "plague": sfx_plague, "counter": sfx_counter,
    "turn": sfx_turn, "victory": sfx_victory, "defeat": sfx_defeat, "pack_open": sfx_pack_open,
    "reveal_rare": sfx_reveal_rare, "reveal_legendary": sfx_reveal_legendary, "coin": sfx_coin,
    "sacrifice": sfx_sacrifice, "plague_pass": sfx_plague_pass, "device": sfx_device,
    "quest": sfx_quest, "rps": sfx_rps, "steal": sfx_steal, "bluff": sfx_bluff, "dream": sfx_dream,
    "soul": sfx_soul, "crack": sfx_crack, "march": sfx_march,
    "summon_rise": sfx_summon_rise, "summon_land": sfx_summon_land, "page": sfx_page,
}


# ---------------------------------------------------------------- 配樂

def pluck(freq, dur, bright=0.5):
    """Karplus-Strong 撥弦。"""
    n = int(SR * dur)
    period = max(2, int(SR / freq))
    buf = rng.uniform(-1, 1, period)
    out = np.empty(n)
    decay = 0.996 - (1 - bright) * 0.006
    idx = 0
    for i in range(n):
        out[i] = buf[idx]
        nxt = (idx + 1) % period
        buf[idx] = decay * 0.5 * (buf[idx] + buf[nxt])
        idx = nxt
    return out


def pad_voice(freq, dur, detune=0.004, cutoff=1600):
    t = t_axis(dur)
    v = saw(freq * (1 + detune * np.sin(2 * np.pi * 0.3 * t)), dur) + saw(freq * (1 - detune), dur)
    return lowpass_fast(v, cutoff) * 0.5


def render_progression(bpm, bars, chords, melody, style):
    beat = 60.0 / bpm
    bar = beat * 4
    total = bar * bars
    n = int(SR * total)
    left = np.zeros(n + SR * 2)
    right = np.zeros(n + SR * 2)

    def put(sig, start, pan=0.0, gain=1.0):
        i = int(SR * start)
        L = sig * gain * np.sqrt(0.5 * (1 - pan))
        R = sig * gain * np.sqrt(0.5 * (1 + pan))
        end = min(i + len(sig), len(left))
        left[i:end] += L[: end - i]
        right[i:end] += R[: end - i]

    for b in range(bars):
        chord = chords[b % len(chords)]
        t0 = b * bar
        # 和弦鋪底
        for m in chord:
            v = pad_voice(note_freq(m), bar + 0.4, cutoff=1400 if style == "menu" else 1100)
            put(v * env(len(v), 0.4, 0.3, 0.8, 0.5, bar - 0.8), t0, pan=rng.uniform(-0.5, 0.5), gain=0.11)
        bass = chord[0] - 12
        if style == "menu":
            # 撥弦琶音
            pattern = [0, 1, 2, 3, 2, 1, 2, 3]
            notes = sorted(chord) + [chord[0] + 12]
            for k, pi in enumerate(pattern):
                f = note_freq(notes[pi % len(notes)] + 12)
                put(pluck(f, beat * 1.5, 0.6) * 0.5, t0 + k * beat / 2, pan=0.4 * np.sin(k), gain=0.35)
            put(sine(note_freq(bass), bar) * env(int(SR * bar), 0.05, 0.4, 0.6, 0.4, bar - 1.0), t0, gain=0.35)
        else:
            # 戰鬥：定音鼓與低音推進
            for k in range(8):
                st = t0 + k * beat / 2
                f = note_freq(bass + (7 if k in (3, 7) else 0))
                tone = saw(f, beat / 2) * exp_env(int(SR * beat / 2), 0.12)
                put(lowpass_fast(tone, 700), st, gain=0.3)
            for k in range(4):
                st = t0 + k * beat
                kick = sine(np.linspace(120, 45, int(SR * 0.3)), 0.3) * exp_env(int(SR * 0.3), 0.08)
                put(kick, st, gain=0.55 if k % 2 == 0 else 0.35)
                if k % 2 == 1:
                    snare = bandpass(noise(0.18), 800, 6000) * exp_env(int(SR * 0.18), 0.04)
                    put(snare, st, gain=0.25)
            for k in range(8):
                hat = highpass_fast(noise(0.05), 6000) * exp_env(int(SR * 0.05), 0.01)
                put(hat, t0 + k * beat / 2 + beat / 4, pan=0.3, gain=0.08)
            if b % 4 == 3:
                for k in range(6):
                    st = t0 + bar - beat * 1.5 + k * beat / 4
                    tom = sine(np.linspace(200 - k * 15, 80, int(SR * 0.2)), 0.2) * exp_env(int(SR * 0.2), 0.06)
                    put(tom, st, pan=-0.6 + k * 0.24, gain=0.3)

    # 主旋律
    for start_beat, m, length in melody:
        st = start_beat * beat
        dur = length * beat
        f = note_freq(m)
        nn = int(SR * (dur + 0.3))
        t = np.arange(nn) / SR
        vib = 1 + 0.005 * np.sin(2 * np.pi * 5.5 * t) * np.clip(t / 0.3, 0, 1)
        if style == "menu":
            v = sine(f * vib, dur + 0.3) + 0.3 * sine(2 * f * vib, dur + 0.3) + 0.15 * sine(3 * f * vib, dur + 0.3)
            gain = 0.18
        else:
            v = lowpass_fast(saw(f * vib, dur + 0.3) + square(f * vib * 0.5, dur + 0.3, 0.3) * 0.3, 2600)
            gain = 0.13
        v *= env(nn, 0.04, 0.15, 0.7, 0.3, max(dur - 0.19, 0))
        put(v, st, pan=0.1, gain=gain)

    stereo = np.stack([left, right], axis=1)
    # 殘響
    for ch in range(2):
        stereo[:, ch] = reverb(stereo[:, ch], 0.7, 0.3, 0)[: len(stereo)]
    # 把超出循環長度的尾巴疊回開頭，讓循環無縫
    tail = stereo[n:]
    stereo = stereo[:n].copy()
    stereo[: len(tail)] += tail
    return norm(stereo, 0.8)


def music_menu():
    chords = [[57, 60, 64], [53, 57, 60], [55, 59, 62], [52, 55, 59],
              [57, 60, 64], [50, 53, 57], [52, 56, 59], [52, 56, 59]]
    mel = []
    phrase = [(0, 76, 1.5), (1.5, 74, 0.5), (2, 72, 1), (3, 71, 1), (4, 72, 3), (7, 69, 1),
              (8, 71, 1.5), (9.5, 72, 0.5), (10, 74, 1), (11, 76, 1), (12, 71, 4),
              (16, 76, 1.5), (17.5, 77, 0.5), (18, 76, 1), (19, 74, 1), (20, 72, 3), (23, 74, 1),
              (24, 72, 1), (25, 71, 1), (26, 69, 2), (28, 68, 4)]
    for rep in range(2):
        for b, m, ln in phrase:
            mel.append((b + rep * 32, m, ln))
    return render_progression(76, 16, chords, mel, "menu")


def music_battle():
    chords = [[50, 53, 57], [50, 53, 57], [46, 50, 53], [48, 52, 55],
              [50, 53, 57], [55, 58, 62], [52, 55, 58], [45, 49, 52]]
    phrase = [(0, 74, 0.5), (0.5, 74, 0.5), (1, 77, 1), (2, 76, 0.5), (2.5, 74, 0.5), (3, 72, 1),
              (4, 74, 2), (6, 69, 2),
              (8, 70, 0.5), (8.5, 70, 0.5), (9, 72, 1), (10, 74, 1), (11, 77, 1), (12, 76, 4),
              (16, 74, 0.5), (16.5, 74, 0.5), (17, 79, 1), (18, 77, 0.5), (18.5, 76, 0.5), (19, 74, 1),
              (20, 77, 2), (22, 74, 2),
              (24, 79, 1), (25, 77, 1), (26, 76, 1), (27, 73, 1), (28, 74, 4)]
    mel = []
    for rep in range(2):
        for b, m, ln in phrase:
            mel.append((b + rep * 32, m, ln))
    return render_progression(118, 16, chords, mel, "battle")


def write_music(name, stereo):
    wav = OUT / "music" / f"{name}.wav"
    write_wav(wav, stereo, stereo=True)
    if shutil.which("ffmpeg"):
        mp3 = wav.with_suffix(".mp3")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(wav), "-codec:a", "libmp3lame", "-b:a", "128k", str(mp3)], check=True)
        wav.unlink()
        return mp3
    return wav


def main():
    only = set(sys.argv[1:])
    for name, fn in SFX.items():
        if only and name not in only:
            continue
        x = fn()
        write_wav(OUT / "sfx" / f"{name}.wav", x)
        print(f"sfx/{name}.wav  {len(x) / SR:.2f}s")
    if not only or "music" in only:
        for name, fn in (("menu", music_menu), ("battle", music_battle)):
            out = write_music(name, fn())
            print(f"music/{out.name}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
