#!/usr/bin/env python3
"""Genera los sonidos del cerdito de forma sintetica (sin assets externos).

Escribe WAV mono 16 bits / 22050 Hz en app/src/main/res/raw/:
- oink_1.wav / oink_2.wav: gruñidos cortos con dos pulsos.
- squeal.wav: chillido alegre con subida de tono.
- munch.wav: bocados (ruido filtrado en rafagas).

Uso: python3 tools/generate_sounds.py
"""
import math
import random
import struct
import wave
from pathlib import Path

SR = 22050
OUT = Path(__file__).resolve().parent.parent / "app/src/main/res/raw"


def clamp(x: float) -> float:
    return max(-1.0, min(1.0, x))


def write_wav(path: Path, samples: list[float]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    frames = b"".join(struct.pack("<h", int(clamp(s) * 32767)) for s in samples)
    with wave.open(str(path), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(SR)
        wav.writeframes(frames)
    print(f"{path.name}: {len(samples) / SR:.2f}s")


def oink(duration: float, f0: float, f1: float, pulses: int, seed: int) -> list[float]:
    rng = random.Random(seed)
    total = int(duration * SR)
    out = []
    phase = 0.0
    for i in range(total):
        t = i / SR
        frac = i / total
        freq = f0 + (f1 - f0) * frac
        phase += 2 * math.pi * freq / SR
        # envolvente: pulsos separados con ataques bruscos y caida rapida
        pos = (t / duration) * pulses
        pulse_frac = pos - math.floor(pos)
        env = math.exp(-pulse_frac * 5.0) * (1.0 - math.exp(-pulse_frac * 40.0))
        env *= 1.0 - 0.25 * frac
        voice = (
            math.sin(phase)
            + 0.55 * math.sin(2 * phase)
            + 0.28 * math.sin(3 * phase)
            + 0.12 * math.sin(4 * phase)
        ) / 2.0
        noise = rng.uniform(-1.0, 1.0) * 0.05
        out.append(clamp((voice + noise) * env * 0.9))
    return out


def squeal(duration: float) -> list[float]:
    total = int(duration * SR)
    out = []
    phase = 0.0
    for i in range(total):
        frac = i / total
        freq = 650 + 550 * math.sin(frac * math.pi)  # sube y baja
        phase += 2 * math.pi * freq / SR
        env = math.sin(frac * math.pi) ** 0.7
        voice = (math.sin(phase) + 0.35 * math.sin(2 * phase)) / 1.35
        out.append(clamp(voice * env * 0.8))
    return out


def pop(duration: float = 0.18, seed: int = 5) -> list[float]:
    """Estallido de globo: rafaga de ruido que decae + impulso grave."""
    rng = random.Random(seed)
    total = int(duration * SR)
    out = []
    phase = 0.0
    for i in range(total):
        frac = i / total
        freq = 420 * (1.0 - frac) + 80
        phase += 2 * math.pi * freq / SR
        env = math.exp(-frac * 9.0)
        burst = rng.uniform(-1.0, 1.0) * math.exp(-frac * 22.0)
        out.append(clamp((0.7 * math.sin(phase) + burst) * env))
    return out


def munch(duration: float, seed: int) -> list[float]:
    rng = random.Random(seed)
    total = int(duration * SR)
    out = []
    last = 0.0
    for i in range(total):
        t = i / SR
        # 4 bocados cortos
        pos = (t / duration) * 4
        pulse_frac = pos - math.floor(pos)
        env = math.exp(-pulse_frac * 6.0)
        # ruido suavizado (paso-bajo simple) para que suene a crunch, no a estatica
        last = 0.65 * last + 0.35 * rng.uniform(-1.0, 1.0)
        out.append(clamp(last * env * 1.4))
    return out


def main() -> None:
    write_wav(OUT / "oink_1.wav", oink(0.42, 240, 120, pulses=2, seed=11))
    write_wav(OUT / "oink_2.wav", oink(0.55, 300, 150, pulses=3, seed=23))
    write_wav(OUT / "squeal.wav", squeal(0.45))
    write_wav(OUT / "munch.wav", munch(0.50, seed=7))
    write_wav(OUT / "pop.wav", pop())


if __name__ == "__main__":
    main()
