#!/usr/bin/env python3
"""Efectos y música originales del juego, sintetizados (sin samples de terceros). Necesita numpy.

- Efectos: animales, muelles, burbujas, agua, notas de marimba, tractor, etc.
- Música: dos melodías propias en bucle (día: marimba y ukelele alegres; noche: nana de caja de música).

Todo suave y sin sustos: ataques redondeados, agudos recortados y pico limitado.
Uso: python3 tools/generate_audio.py
"""
import wave
from pathlib import Path

import numpy as np

SR = 32000
OUT = Path(__file__).resolve().parent.parent / "godot/sounds"
rng = np.random.default_rng(12)


def T(d):
    return np.arange(int(d * SR)) / SR


def save(name, x, peak=0.7, fade=0.006):
    x = np.asarray(x, float)
    x = x - x.mean()
    n = int(fade * SR)
    if n:
        x[:n] *= np.linspace(0, 1, n)
        x[-n:] *= np.linspace(1, 0, n)
    x = x / max(1e-9, np.abs(x).max()) * peak
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1), w.setsampwidth(2), w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    print(f"{name}: {len(x) / SR:.2f}s")


def mix(*tr):
    out = np.zeros(max(int(t * SR) + len(s) for t, s, _ in tr))
    for t, s, g in tr:
        o = int(t * SR)
        out[o:o + len(s)] += s * g
    return out


def curve(pts, n):
    x = np.linspace(0, len(pts) - 1, n)
    i = np.minimum(x.astype(int), len(pts) - 2)
    f = x - i
    f = f * f * (3 - 2 * f)
    p = np.array(pts, float)
    return p[i] * (1 - f) + p[i + 1] * f


def env(n, a, r):
    e = np.ones(n)
    na, nr = max(1, int(a * SR)), max(1, int(r * SR))
    e[:na] = np.sin(np.linspace(0, np.pi / 2, na)) ** 2
    e[-nr:] *= np.cos(np.linspace(0, np.pi / 2, nr)) ** 2
    return e


def bp(x, lo, hi):
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / (1 + (np.maximum(lo, 1) / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4)
    return np.fft.irfft(X * g, len(x))


def voice(d, f0, formants, vib=0.02, vr=6.5, breath=0.02, harm=14, tilt=1.1, a=0.015, r=0.07, trem=0.0, tr=20):
    """Voz: suma de armónicos pesada por formantes [(frecuencias a lo largo del tiempo, ancho, ganancia)]."""
    t = T(d)
    n = len(t)
    f = curve(f0, n) * (1 + vib * np.sin(2 * np.pi * vr * t))
    ph = 2 * np.pi * np.cumsum(f) / SR
    F = [(curve(p, n), w, g) for p, w, g in formants]
    x = np.zeros(n)
    for k in range(1, harm + 1):
        fk = f * k
        amp = sum(g * np.exp(-((fk - c) / w) ** 2) for c, w, g in F) + 0.05
        x += np.sin(ph * k) * amp / k ** tilt * (fk < SR * 0.42)
    x += breath * bp(rng.normal(size=n), 900, 5000)
    return x * env(n, a, r) * (1 - trem + trem * np.sin(2 * np.pi * tr * t))


def mallet(f, d=0.9, bright=0.35, decay=5.0):
    t = T(d)
    x = np.sin(2 * np.pi * f * t) * np.exp(-t * decay) + bright * np.sin(2 * np.pi * f * 3.93 * t) * np.exp(-t * decay * 3.2)
    return x * np.minimum(1, t / 0.003)


def musicbox(f, d=1.8):
    t = T(d)
    x = np.sin(2 * np.pi * f * t) * np.exp(-t * 2.6) + .28 * np.sin(2 * np.pi * f * 2.0 * t) * np.exp(-t * 3.8) + .10 * np.sin(2 * np.pi * f * 5.4 * t) * np.exp(-t * 9)
    return x * np.minimum(1, t / 0.004)


def pluck(f, d=0.7):
    t = T(d)
    x = sum(np.sin(2 * np.pi * f * k * t) * np.exp(-t * (4 + 2.2 * k)) / k ** 1.3 for k in range(1, 7))
    return x * np.minimum(1, t / 0.003)


def bub(f1, f2, d):
    t = T(d)
    f = f1 + (f2 - f1) * (t / d) ** 0.6
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * t / d)


def midi(n):
    return 440 * 2 ** ((n - 69) / 12)


# --------------------------------------------------------------------------- efectos
def effects():
    quack = [([900, 1250, 950], 260, 1.0), ([2300, 2500, 2200], 420, .55)]
    save("quack", mix((0, voice(.17, [310, 350, 270], quack, .0, breath=.03, tilt=.55), 1), (.21, voice(.20, [300, 330, 240], quack, .0, tilt=.55), .9)), .55)
    cl = [([1000, 1400, 1100], 300, 1), ([2500, 2700], 500, .4)]
    save("cluck", mix((0, voice(.08, [430, 520, 400], cl, 0, tilt=.7, r=.04), .7), (.13, voice(.08, [430, 530, 410], cl, 0, tilt=.7, r=.04), .8), (.27, voice(.24, [480, 760, 700, 520], cl, .02, tilt=.7), 1)), .5)
    ar = [([600, 1050, 700], 260, 1), ([1500, 1900, 1500], 420, .5)]
    save("bark", mix((0, voice(.13, [430, 600, 380], ar, 0, breath=.06, tilt=.8, a=.006), 1), (.20, voice(.15, [450, 640, 390], ar, 0, breath=.06, tilt=.8, a=.006), 1)), .6)
    save("bunny", mix((0, voice(.09, [1150, 1450, 1250], [([1400], 700, 1)], .02), 1), (.12, voice(.12, [1250, 1650, 1400], [([1500], 700, 1)], .02), 1)), .42)
    gg = [([700, 950, 800], 260, 1), ([1700, 2100, 1800], 380, .5)]
    save("giggle", mix(*[(i * .115, voice(.095, [430 + i * 28, 570 + i * 30, 450 + i * 20], gg, .01, a=.008, r=.045), 1 - .06 * i) for i in range(6)]), .55)
    save("wee", voice(.95, [480, 820, 1050, 980, 760, 560], [([500, 420, 450], 260, 1), ([2300, 2600, 2300], 500, .5)], .035, r=.25), .5)
    save("yawn", voice(1.1, [360, 480, 420, 300, 240], [([500, 900, 800, 450], 260, 1), ([1300, 1500, 1200], 350, .35)], .015, breath=.10, r=.45, a=.12), .42)
    save("kiss", mix((0, bp(rng.normal(size=int(.05 * SR)), 1800, 5200) * env(int(.05 * SR), .03, .01), .5), (.045, bub(700, 1900, .05), 1)), .5)
    t = T(.55)
    save("boing", np.sin(2 * np.pi * np.cumsum(210 + 160 * np.exp(-t * 3) * np.sin(2 * np.pi * 9 * t) + 190 * t) / SR) * np.exp(-t * 4.5) * np.minimum(1, t / .006), .6)
    save("pop_bubble", mix((0, bub(500, 1700, .055), 1), (.02, bub(900, 2100, .04), .4)), .5)
    save("pick", bub(380, 900, .13), .45)
    save("drop", mix((0, bub(620, 240, .12), 1), (.05, bp(rng.normal(size=int(.08 * SR)), 150, 700) * np.exp(-T(.08) * 45), .8)), .5)
    s = bp(rng.normal(size=int(.6 * SR)), 500, 3200) * np.exp(-T(.6) * 7) * np.minimum(1, T(.6) / .012)
    save("water", mix((0, s, .55), *[(.05 + rng.random() * .4, bub(380 + rng.random() * 300, 900 + rng.random() * 600, .06 + rng.random() * .04), .35) for _ in range(9)]), .55)
    save("whoosh", bp(rng.normal(size=int(.38 * SR)), 350, 2200) * np.sin(np.pi * T(.38) / .38) ** 2, .3)
    save("leaves", bp(rng.normal(size=int(.7 * SR)), 1800, 6500) * np.sin(np.pi * T(.7) / .7) * (.55 + .45 * np.sin(2 * np.pi * 11 * T(.7))), .3)
    save("horn", mix((0, voice(.16, [392, 392], [([800], 500, 1)], .0, tilt=.9), 1), (.21, voice(.36, [392, 392], [([800], 500, 1)], .0, tilt=.9), 1)), .45)
    save("sparkle", mix(*[(i * .055, musicbox(midi(n), .7), .8) for i, n in enumerate([84, 88, 91, 96])]), .45)
    save("fanfare", mix(*[(tt, mallet(midi(n), .9) + pluck(midi(n - 12), .9) * .6, 1) for tt, n in [(0, 72), (.13, 76), (.26, 79), (.42, 84), (.42, 76), (.60, 83), (.74, 84), (.74, 79)]]), .55)
    save("sleep", mix(*[(i * .22, musicbox(midi(n), 1.4), .8) for i, n in enumerate([79, 76, 72, 67])]), .42)
    save("wake", mix(*[(i * .13, mallet(midi(n), .9), .9) for i, n in enumerate([67, 72, 76, 79, 84])]), .5)
    save("door", mix((0, bub(180, 330, .16), .7), (.13, mallet(300, .25, .5, 16), .8)), .45)
    # nota de marimba: una por flor, el juego la afina en escala pentatónica
    save("note", mallet(midi(72), 1.1), .6)
    # motor de juguete en bucle exacto
    d = 1.0
    t = T(d)
    p = np.exp(-((t * 8) % 1) * 7)
    save("engine", p * (np.sin(2 * np.pi * 96 * t) + .5 * np.sin(2 * np.pi * 192 * t)), .35, 0)
    # lluvia suave en bucle (extremos cruzados)
    d, x = 4.0, .35
    r = bp(rng.normal(size=int((d + x) * SR)), 700, 4200) * .35
    for _ in range(110):
        o = int(rng.random() * (d + x - .1) * SR)
        b_ = bub(900 + rng.random() * 900, 1800 + rng.random() * 1200, .025)
        r[o:o + len(b_)] += b_ * rng.random() * .5
    k = int(x * SR)
    f = np.linspace(0, 1, k)
    r[:k] = r[:k] * np.sqrt(f) + r[-k:] * np.sqrt(1 - f)
    save("rain", r[:-k], .30, 0)


# --------------------------------------------------------------------------- música
def loop(notes, beats, bpm, name, peak):
    """notes: (pulso, función, nota midi, ganancia). Las colas dan la vuelta: bucle sin costuras."""
    n = int(beats * 60 / bpm * SR)
    x = np.zeros(n)
    for b, fn, m, g in notes:
        s = fn(m) * g
        i = (int(b * 60 / bpm * SR) + np.arange(len(s))) % n
        np.add.at(x, i, s)
    save(name, bp(np.tile(x, 3), 60, 7000)[n:2 * n], peak, 0)


def music():
    M, P = (lambda m: mallet(midi(m), 1.0, .22, 4.5)), (lambda m: pluck(midi(m), .6))

    def bass(m):
        t = T(.55)
        return (np.sin(2 * np.pi * midi(m) * t) + .25 * np.sin(4 * np.pi * midi(m) * t)) * np.exp(-t * 5) * np.minimum(1, t / .008)

    def shk(_):
        return bp(rng.normal(size=int(.06 * SR)), 4500, 9000) * np.exp(-T(.06) * 60)
    ch = {"C": (48, [60, 64, 67]), "F": (41, [60, 65, 69]), "G": (43, [59, 62, 67]), "Am": (45, [60, 64, 69]), "Dm": (50, [62, 65, 69])}
    N = []
    prog = ["C", "Am", "F", "G", "C", "F", "G", "C", "F", "C", "Dm", "G", "Am", "F", "G", "C"]
    for i, c in enumerate(prog):
        b0 = i * 4
        rt, tr = ch[c]
        N += [(b0, bass, rt, .55), (b0 + 2, bass, rt + 7 if c != "F" else rt + 12, .42)]
        for off in (1, 3):
            N += [(b0 + off + k * .02, P, n, .20) for k, n in enumerate(tr)]
        N += [(b0 + 2.5 + k * .02, P, n, .12) for k, n in enumerate(tr)]
        N += [(b0 + k * .5, shk, 0, .05 if k % 2 else .025) for k in range(8)]
    mel = [(0, 79), (1, 76), (1.5, 77), (2, 79), (4, 81), (5, 79), (6, 76), (8, 77), (8.5, 79), (9, 81), (10, 84), (11, 81), (12, 79), (13, 74), (14, 74.0),
           (16, 76), (16.5, 79), (17, 84), (18, 83), (19, 84), (20, 81), (21, 77), (22, 81), (24, 79), (24.5, 77), (25, 74), (26, 71), (27, 74), (28, 72), (30, 67), (31, 72),
           (32, 81), (33, 84), (34, 81), (34.5, 79), (35, 77), (36, 79), (37, 76), (38, 72), (40, 74), (41, 77), (42, 81), (43, 77), (44, 79), (45, 83), (46, 86),
           (48, 84), (49, 81), (50, 76), (51, 81), (52, 77), (52.5, 79), (53, 81), (54, 84), (56, 83), (56.5, 81), (57, 79), (58, 74), (59, 77), (60, 72), (61, 76), (62, 84)]
    N += [(b, M, int(n), .50) for b, n in mel]
    loop(N, 64, 112, "music_day", .5)

    B = lambda m: musicbox(midi(m), 2.6)

    def pad(m):
        t = T(3.6)
        return np.sin(2 * np.pi * midi(m) * t + .3 * np.sin(2 * np.pi * .7 * t)) * np.sin(np.pi * t / 3.6) ** 1.5
    N = []
    for i, c in enumerate(["C", "Am", "F", "G", "C", "F", "G", "C"]):
        b0 = i * 3
        rt, tr = ch[c]
        N += [(b0, pad, rt + 12, .22), (b0, B, tr[0], .20), (b0 + 1, B, tr[1], .16), (b0 + 2, B, tr[2], .16)]
        N += [(b0, pad, n, .10) for n in tr]
    N += [(b, B, n, .42) for b, n in [(0, 76), (2, 79), (3, 84), (5, 83), (6, 81), (8, 79), (9, 74), (12, 76), (14, 77), (15, 81), (17, 79), (18, 77), (19, 76), (20, 74), (21, 72)]]
    loop(N, 24, 66, "music_night", .42)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    effects()
    music()
