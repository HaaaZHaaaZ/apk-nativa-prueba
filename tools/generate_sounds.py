#!/usr/bin/env python3
"""Genera los sonidos TIERNOS del cerdito por sintesis (sin assets de terceros, sin dependencias).

Estilo «cerdito bebe de dibujos»: voces agudas (350-900 Hz), cortas, suaves y redondas.
Nada de graves ni aspereza (eso sonaba a cerdo grande y daba miedo).

Modelo: fuente armonica suave (pocos armonicos que caen rapido) con vibrato ligero,
pasada por formantes nasales altos («oink» de hocico pequeño) y mezclada con algo de
la fuente directa para que suene redonda. Volumen final moderado.

Escribe WAV mono 16 bits / 22050 Hz en app/src/main/res/raw/:
- oink_1: «oink» cortito.          - oink_2: «oink-oink» doble.
- oink_3: «¿oink?» que sube, curioso.
- snort: olisqueo «snif-snif» suave.
- squeal: «¡uiii!» de alegria al dar vueltas.
- happy: risita de gruñiditos que suben.
- munch: «ñam ñam» con mordisquitos.
- splash: chapoteo blandito en el barro.
- drink: «glu glu» con burbujitas.
- pop: «bup» de globo (sin estallido fuerte).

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

def write_wav(name: str, samples: list[float], peak: float = 0.7) -> None:
    mean = sum(samples) / max(1, len(samples))
    samples = [s - mean for s in samples]
    top = max(1e-9, max(abs(s) for s in samples))
    fade = int(0.004 * SR)
    n = len(samples)
    out = []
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
    """Paso-banda RBJ (pico 0 dB) con frecuencia variable muestra a muestra."""

    def __init__(self, q: float):
        self.q = q
        self.x1 = self.x2 = self.y1 = self.y2 = 0.0

    def __call__(self, x: float, f: float) -> float:
        f = max(40.0, min(SR * 0.45, f))
        w0 = 2 * math.pi * f / SR
        alpha = math.sin(w0) / (2 * self.q)
        a0 = 1 + alpha
        y = (alpha * x - alpha * self.x2 + 2 * math.cos(w0) * self.y1 - (1 - alpha) * self.y2) / a0
        self.x2, self.x1 = self.x1, x
        self.y2, self.y1 = self.y1, y
        return y


def lowpass(samples: list[float], k: float) -> list[float]:
    out, last = [], 0.0
    for s in samples:
        last += k * (s - last)
        out.append(last)
    return out


def smooth_env(n: int, attack: float, release: float) -> list[float]:
    """Envolvente con curvas de seno (sin esquinas: suena blandito)."""
    na, nr = max(1, int(attack * SR)), max(1, int(release * SR))
    env = []
    for i in range(n):
        e = 1.0
        if i < na:
            e = math.sin(0.5 * math.pi * i / na) ** 2
        if i > n - nr:
            e *= math.sin(0.5 * math.pi * (n - i) / nr) ** 2
        env.append(e)
    return env


def contour(points: list[float], frac: float) -> float:
    pos = frac * (len(points) - 1)
    k = min(len(points) - 2, int(pos))
    t = pos - k
    t = t * t * (3 - 2 * t)  # suavizado
    return points[k] + (points[k + 1] - points[k]) * t


# ---------------------------------------------------------------- voz de cerdito bebe

def piggy(dur: float, f0s: list[float], seed: int = 1, vowel: list[tuple[float, float]] | None = None,
          vib: float = 0.025, breath: float = 0.02, attack: float = 0.012, release: float = 0.06,
          nasal: float = 1.0) -> list[float]:
    """Vocalizacion aguda y suave. `vowel` = contorno de (F1, F2) a lo largo del sonido."""
    rng = random.Random(seed)
    vowel = vowel or [(700, 1500), (900, 1900), (650, 1300)]  # «o-i-n»
    f1s = [v[0] for v in vowel]
    f2s = [v[1] for v in vowel]
    bp1, bp2, bp3, bpn = Biquad(4.0), Biquad(5.0), Biquad(6.0), Biquad(3.0)
    n = int(dur * SR)
    env = smooth_env(n, attack, release)
    out, phase = [], 0.0
    for i in range(n):
        frac, t = i / n, i / SR
        f0 = contour(f0s, frac) * (1 + vib * math.sin(2 * math.pi * 6.5 * t))
        phase += 2 * math.pi * f0 / SR
        # fuente suave: pocos armonicos con caida rapida (nada de dientes de sierra)
        src = (math.sin(phase) + 0.5 * math.sin(2 * phase) + 0.25 * math.sin(3 * phase)
               + 0.12 * math.sin(4 * phase) + 0.06 * math.sin(5 * phase))
        src += rng.uniform(-1, 1) * breath
        y = (bp1(src, contour(f1s, frac)) * 1.0
             + bp2(src, contour(f2s, frac)) * 0.55
             + bp3(src, 3000) * 0.15
             + bpn(src, 420) * 0.35 * nasal      # toque nasal de hocico
             + src * 0.18)
        out.append(y * env[i])
    return lowpass(out, 0.55)


def oink_short(seed: int, base: float) -> list[float]:
    return piggy(0.17, [base, base * 1.3, base * 1.1, base * 0.85], seed)


def oink_curious() -> list[float]:
    # «¿oink?» que sube al final
    return piggy(0.24, [430, 470, 520, 640, 720], 7,
                 vowel=[(650, 1300), (800, 1800), (900, 2100)], vib=0.03)


def sniff(seed: int, dur: float, center: float) -> list[float]:
    rng = random.Random(seed)
    n = int(dur * SR)
    bp = Biquad(2.5)
    env = smooth_env(n, 0.015, dur * 0.6)
    out = []
    for i in range(n):
        out.append(bp(rng.uniform(-1, 1), center * (1 + 0.3 * i / n)) * env[i])
    return out


def snort() -> list[float]:
    # dos olisqueos suaves y un gruñidito agudo de «¡anda!»
    return mix((0.00, sniff(3, 0.09, 2400), 0.7),
               (0.13, sniff(4, 0.09, 2600), 0.7),
               (0.26, piggy(0.12, [520, 600, 480], 8), 0.8))


def squeal() -> list[float]:
    # «¡uiii!»: sube y se queda arriba con vibrato, como un cerdito contento
    return piggy(0.55, [600, 820, 950, 930, 860], 12,
                 vowel=[(500, 2200), (450, 2500), (450, 2500), (500, 2300)],
                 vib=0.035, release=0.18, nasal=0.4)


def happy() -> list[float]:
    # risita: cinco gruñiditos que suben
    tracks = []
    for k, base in enumerate([420, 470, 530, 600, 680]):
        tracks.append((k * 0.11, piggy(0.085, [base, base * 1.25, base], 20 + k,
                                       attack=0.006, release=0.035), 1.0))
    return mix(*tracks)


def nibble(seed: int) -> list[float]:
    # mordisquito suave (ruido filtrado en agudo, corto y bajito)
    rng = random.Random(seed)
    n = int(0.045 * SR)
    bp = Biquad(1.5)
    return [bp(rng.uniform(-1, 1), 3200) * math.sin(math.pi * i / n) for i in range(n)]


def munch() -> list[float]:
    # «ñam ñam ñam» con boca cerrada (F1 bajo) + mordisquitos + «mmm» feliz
    tracks = []
    for k in range(3):
        t = k * 0.2
        tracks.append((t, piggy(0.11, [480, 540, 450], 30 + k, vowel=[(420, 1100), (650, 1300), (400, 1000)],
                                attack=0.01, release=0.05), 1.0))
        tracks.append((t + 0.06, nibble(40 + k), 0.35))
    tracks.append((0.64, piggy(0.26, [520, 600, 700, 640], 50, vowel=[(380, 1000), (420, 1200), (400, 1100)],
                               vib=0.04, release=0.1), 0.9))
    return mix(*tracks)


def bubble(f_start: float, f_end: float, dur: float) -> list[float]:
    n = int(dur * SR)
    out, phase = [], 0.0
    for i in range(n):
        frac = i / n
        phase += 2 * math.pi * (f_start + (f_end - f_start) * frac ** 0.6) / SR
        out.append(math.sin(phase) * math.sin(math.pi * frac))
    return out


def splash() -> list[float]:
    rng = random.Random(9)
    n = int(0.4 * SR)
    bp = Biquad(1.2)
    body = [bp(rng.uniform(-1, 1), 1400 - 700 * (i / n)) * math.exp(-i / n * 5) * (1 - math.exp(-i / 120))
            for i in range(n)]
    body = lowpass(lowpass(body, 0.35), 0.35)
    tracks = [(0.0, body, 0.6)]
    for k in range(6):
        tracks.append((0.04 + rng.random() * 0.35, bubble(500 + rng.random() * 300, 1000 + rng.random() * 400,
                                                        0.05 + rng.random() * 0.03), 0.45))
    tracks.append((0.42, piggy(0.14, [560, 700, 620], 60), 0.8))  # «¡oink!» de gusto
    return mix(*tracks)


def drink() -> list[float]:
    tracks = []
    for k in range(4):
        tracks.append((k * 0.17, bubble(380, 820 + k * 40, 0.09), 1.0))
    tracks.append((0.72, piggy(0.12, [560, 650, 560], 70), 0.7))
    return mix(*tracks)


def pop() -> list[float]:
    # «bup» redondo: seno que baja + un pelin de aire
    rng = random.Random(5)
    n = int(0.16 * SR)
    out, phase = [], 0.0
    for i in range(n):
        frac = i / n
        phase += 2 * math.pi * (700 * (1 - frac) ** 1.5 + 180) / SR
        air = rng.uniform(-1, 1) * 0.15 * math.exp(-frac * 30)
        out.append((math.sin(phase) + air) * math.exp(-frac * 6))
    return lowpass(out, 0.6)


def main() -> None:
    write_wav("oink_1", oink_short(1, 460))
    write_wav("oink_2", mix((0.0, oink_short(2, 500), 1.0), (0.19, oink_short(3, 440), 0.9)))
    write_wav("oink_3", oink_curious())
    write_wav("snort", snort(), peak=0.55)
    write_wav("squeal", squeal(), peak=0.6)
    write_wav("happy", happy(), peak=0.65)
    write_wav("munch", munch(), peak=0.65)
    write_wav("splash", splash(), peak=0.6)
    write_wav("drink", drink(), peak=0.6)
    write_wav("pop", pop(), peak=0.65)


if __name__ == "__main__":
    main()
