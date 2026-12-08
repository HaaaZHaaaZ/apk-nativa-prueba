#!/usr/bin/env python3
"""Genera los sonidos del cerdito por sintesis (sin assets de terceros, sin dependencias).

Modelo fuente-filtro, como una voz: un tren de pulsos glotales con jitter y subarmonico
(lo que da la aspereza del gruñido) pasa por resonadores de formantes nasales. Los
resoplidos y chapoteos son ruido filtrado con modulaciones.

Escribe WAV mono 16 bits / 22050 Hz en app/src/main/res/raw/:
- oink_1, oink_2, oink_3: gruñidos «oink» con distinta entonacion.
- snort: resoplido nasal doble (cuando olisquea o va a donde tocas).
- squeal: chillido alegre con vibrato (al dar vueltas).
- happy: ristra de gruñiditos que suben (barro, globos, pancita llena).
- munch: bocados crujientes con gruñidos de gusto.
- splash: chapoteo en el barro con burbujas.
- drink: sorbos «glu glu» en el bebedero.
- pop: estallido de globo.

Uso: python3 tools/generate_sounds.py
"""
import math
import random
import struct
import wave
from pathlib import Path

SR = 22050
OUT = Path(__file__).resolve().parent.parent / "app/src/main/res/raw"


# ---------------------------------------------------------------- utilidades

def write_wav(name: str, samples: list[float], peak: float = 0.9) -> None:
    # quitar continua, normalizar y fundidos cortos para evitar chasquidos
    mean = sum(samples) / max(1, len(samples))
    samples = [s - mean for s in samples]
    top = max(1e-9, max(abs(s) for s in samples))
    fade = int(0.006 * SR)
    out = []
    n = len(samples)
    for i, s in enumerate(samples):
        g = peak / top
        if i < fade:
            g *= i / fade
        if i > n - fade:
            g *= (n - i) / fade
        out.append(max(-1.0, min(1.0, s * g)))
    path = OUT / f"{name}.wav"
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(SR)
        wav.writeframes(b"".join(struct.pack("<h", int(s * 32767)) for s in out))
    print(f"{path.name}: {n / SR:.2f}s")


def silence(sec: float) -> list[float]:
    return [0.0] * int(sec * SR)


def mix(*tracks: tuple[float, list[float], float]) -> list[float]:
    """mix((inicio_s, muestras, ganancia), ...)"""
    end = max(int(t0 * SR) + len(s) for t0, s, _ in tracks)
    out = [0.0] * end
    for t0, s, g in tracks:
        o = int(t0 * SR)
        for i, v in enumerate(s):
            out[o + i] += v * g
    return out


class Biquad:
    """Filtro paso-banda RBJ (ganancia de pico 0 dB) con frecuencia variable."""

    def __init__(self, q: float):
        self.q = q
        self.x1 = self.x2 = self.y1 = self.y2 = 0.0

    def __call__(self, x: float, f: float) -> float:
        f = max(40.0, min(SR * 0.45, f))
        w0 = 2 * math.pi * f / SR
        alpha = math.sin(w0) / (2 * self.q)
        cw = math.cos(w0)
        a0 = 1 + alpha
        b0 = alpha / a0
        b2 = -alpha / a0
        a1 = -2 * cw / a0
        a2 = (1 - alpha) / a0
        y = b0 * x + b2 * self.x2 - a1 * self.y1 - a2 * self.y2
        self.x2, self.x1 = self.x1, x
        self.y2, self.y1 = self.y1, y
        return y


def lowpass(samples: list[float], k: float) -> list[float]:
    out, last = [], 0.0
    for s in samples:
        last += k * (s - last)
        out.append(last)
    return out


def env_adsr(n: int, a: float, r: float, curve: float = 1.0) -> list[float]:
    na, nr = max(1, int(a * SR)), max(1, int(r * SR))
    env = []
    for i in range(n):
        if i < na:
            e = i / na
        elif i > n - nr:
            e = ((n - i) / nr) ** curve
        else:
            e = 1.0
        env.append(e)
    return env


# ---------------------------------------------------------------- voz porcina

def grunt(dur: float, f0s: list[float], seed: int, formants=None, rough: float = 0.45,
          breath: float = 0.12, attack: float = 0.012, release: float = 0.09) -> list[float]:
    """Gruñido: pulso glotal con contorno de f0 (lista de puntos), jitter y subarmonico."""
    rng = random.Random(seed)
    formants = formants or [(260, 5, 0.9), (520, 6, 1.0), (1150, 7, 0.55), (2400, 8, 0.25)]
    filters = [(Biquad(q), f, g) for f, q, g in formants]
    n = int(dur * SR)
    env = env_adsr(n, attack, release, 1.6)
    out = []
    phase = 0.0
    jitter = 0.0
    for i in range(n):
        frac = i / n
        # interpolar f0 por tramos
        pos = frac * (len(f0s) - 1)
        k = min(len(f0s) - 2, int(pos))
        f0 = f0s[k] + (f0s[k + 1] - f0s[k]) * (pos - k)
        jitter += (rng.uniform(-1, 1) * 0.06 - jitter) * 0.02
        phase += f0 * (1 + jitter) / SR
        cyc = phase - math.floor(phase)
        # pulso glotal (subida lenta, cierre brusco) y subarmonico cada dos ciclos
        pulse = (cyc / 0.7) if cyc < 0.7 else 0.0
        pulse = pulse * pulse - 0.33
        sub = rough * (1 if int(phase) % 2 == 0 else -1) * pulse
        src = pulse + sub + rng.uniform(-1, 1) * breath
        y = sum(filt(src, f) * g for filt, f, g in filters)
        out.append(y * env[i])
    return out


def oink(seed: int, length: float, contour: list[float]) -> list[float]:
    # «oi» con el hocico (formantes que se abren) + cierre nasal «nk»
    body = grunt(length, contour, seed, rough=0.55, breath=0.10)
    tail = grunt(0.07, [contour[-1] * 0.9, contour[-1] * 0.8], seed + 1,
                 formants=[(250, 6, 1.0), (900, 6, 0.4)], rough=0.6, breath=0.05,
                 attack=0.005, release=0.05)
    return body + tail


def snort(seed: int) -> list[float]:
    rng = random.Random(seed)

    def one(dur: float, center: float) -> list[float]:
        n = int(dur * SR)
        bp1, bp2 = Biquad(3.0), Biquad(4.0)
        env = env_adsr(n, 0.01, dur * 0.6, 2.0)
        out = []
        for i in range(n):
            t = i / SR
            flutter = 0.55 + 0.45 * math.sin(2 * math.pi * 33 * t)  # velo del paladar vibrando
            x = rng.uniform(-1, 1)
            y = bp1(x, center * (1 - 0.25 * i / n)) + 0.6 * bp2(x, center * 2.4)
            out.append(y * env[i] * flutter)
        return out

    return mix((0.0, one(0.20, 850), 1.0), (0.24, one(0.26, 720), 1.0),
               (0.24, grunt(0.22, [120, 95], seed, rough=0.7, breath=0.2), 0.35))


def squeal() -> list[float]:
    n = int(0.75 * SR)
    rng = random.Random(3)
    filters = [(Biquad(5), 1100, 1.0), (Biquad(6), 2300, 0.7), (Biquad(7), 3500, 0.35)]
    env = env_adsr(n, 0.03, 0.25, 1.4)
    out, phase = [], 0.0
    for i in range(n):
        frac, t = i / n, i / SR
        f0 = 620 + 520 * math.sin(frac * math.pi) ** 0.8 + 35 * math.sin(2 * math.pi * 7.5 * t)
        phase += f0 / SR
        cyc = phase - math.floor(phase)
        src = (2 * cyc - 1) + rng.uniform(-1, 1) * 0.15
        y = sum(f(src, fr * (0.9 + 0.2 * frac)) * g for f, fr, g in filters)
        out.append(y * env[i])
    return out


def happy() -> list[float]:
    tracks = []
    t = 0.0
    for k, base in enumerate([150, 170, 195, 230]):
        tracks.append((t, grunt(0.13, [base, base * 1.25, base * 0.9], 40 + k, rough=0.4,
                                attack=0.006, release=0.05), 1.0))
        t += 0.16
    tracks.append((t + 0.02, squeal()[: int(0.3 * SR)], 0.35))
    return mix(*tracks)


def crunch(seed: int, dur: float = 0.09) -> list[float]:
    rng = random.Random(seed)
    n = int(dur * SR)
    hp = Biquad(1.2)
    out = []
    for i in range(n):
        click = rng.uniform(-1, 1) if rng.random() < 0.25 else 0.0
        out.append(hp(click + rng.uniform(-1, 1) * 0.3, 2600) * math.exp(-i / n * 4.5))
    return out


def munch() -> list[float]:
    tracks = []
    for k in range(5):
        tracks.append((k * 0.17, crunch(70 + k), 1.0))
        tracks.append((k * 0.17 + 0.03, grunt(0.08, [110, 95], 90 + k, rough=0.7, breath=0.25,
                                               attack=0.005, release=0.04), 0.35))
    tracks.append((0.9, grunt(0.25, [140, 170, 120], 99, rough=0.5), 0.8))  # «mmm» de gusto
    return mix(*tracks)


def bubble(f_start: float, f_end: float, dur: float) -> list[float]:
    n = int(dur * SR)
    out, phase = [], 0.0
    for i in range(n):
        frac = i / n
        phase += 2 * math.pi * (f_start + (f_end - f_start) * frac ** 0.5) / SR
        out.append(math.sin(phase) * math.sin(math.pi * frac) * math.exp(-frac * 2))
    return out


def splash() -> list[float]:
    rng = random.Random(9)
    n = int(0.55 * SR)
    bp = Biquad(1.4)
    body = []
    for i in range(n):
        frac = i / n
        body.append(bp(rng.uniform(-1, 1), 2200 - 1500 * frac) * math.exp(-frac * 5) * (1 - math.exp(-i / 60)))
    body = lowpass(body, 0.5)
    tracks = [(0.0, body, 1.0)]
    for k in range(7):
        tracks.append((0.06 + rng.random() * 0.45, bubble(250 + rng.random() * 200, 700 + rng.random() * 500,
                                                        0.04 + rng.random() * 0.04), 0.35))
    return mix(*tracks)


def drink() -> list[float]:
    tracks = []
    rng = random.Random(21)
    for k in range(4):
        t = k * 0.2
        tracks.append((t, bubble(220, 520 + rng.random() * 120, 0.11), 0.9))
        tracks.append((t + 0.05, crunch(200 + k, 0.05), 0.25))
    tracks.append((0.82, snort(77)[: int(0.2 * SR)], 0.5))
    return mix(*tracks)


def pop() -> list[float]:
    rng = random.Random(5)
    n = int(0.2 * SR)
    out, phase = [], 0.0
    for i in range(n):
        frac = i / n
        phase += 2 * math.pi * (420 * (1 - frac) + 70) / SR
        burst = rng.uniform(-1, 1) * math.exp(-frac * 25)
        out.append((0.7 * math.sin(phase) + burst) * math.exp(-frac * 8))
    return out


def main() -> None:
    write_wav("oink_1", oink(11, 0.30, [170, 205, 150, 115]))
    write_wav("oink_2", oink(23, 0.36, [150, 185, 175, 120, 100]))
    write_wav("oink_3", mix((0.0, oink(31, 0.22, [190, 220, 150]), 1.0),
                            (0.30, oink(37, 0.26, [175, 200, 140, 110]), 1.0)))
    write_wav("snort", snort(5), peak=0.8)
    write_wav("squeal", squeal(), peak=0.75)
    write_wav("happy", happy())
    write_wav("munch", munch(), peak=0.85)
    write_wav("splash", splash(), peak=0.85)
    write_wav("drink", drink(), peak=0.8)
    write_wav("pop", pop())


if __name__ == "__main__":
    main()
