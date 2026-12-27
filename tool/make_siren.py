import math
import os
import shutil
import struct
import wave

os.makedirs("assets/sirens", exist_ok=True)
SAMPLE_RATE = 22050


def write_wav(path: str, samples):
    fade = int(SAMPLE_RATE * 0.012)
    n = len(samples)
    frames = bytearray()
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SAMPLE_RATE)
        for i, val in enumerate(samples):
            amp = 1.0
            if i < fade:
                amp = i / fade
            elif i >= n - fade:
                amp = (n - 1 - i) / fade
            s = int(max(-32767, min(32767, val * amp * 29000.0)))
            frames.extend(struct.pack("<h", s))
        w.writeframes(bytes(frames))


def make_classic(duration=2.0):
    # Классическая двухтональная полиция/скорая 880 <-> 1480 Гц
    n = int(SAMPLE_RATE * duration)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        lfo = 0.5 * (1.0 - math.cos(2.0 * math.pi * 1.0 * t))
        freq = 880.0 + 600.0 * lfo
        phase = (phase + 2.0 * math.pi * freq / SAMPLE_RATE) % (2.0 * math.pi)
        out.append(0.84 * math.sin(phase) + 0.16 * math.sin(2.0 * phase))
    return out


def make_pulsar(duration=2.0):
    # Быстрый тактический радар-пульсар (импульсные пакеты 1100–1750 Гц)
    n = int(SAMPLE_RATE * duration)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        cycle = (t * 4.0) % 1.0
        env = 1.0 if cycle < 0.62 else max(0.0, 1.0 - (cycle - 0.62) / 0.12)
        freq = 1120.0 + 640.0 * cycle
        phase = (phase + 2.0 * math.pi * freq / SAMPLE_RATE) % (2.0 * math.pi)
        raw = 0.78 * math.sin(phase) + 0.22 * math.sin(3.0 * phase)
        out.append(raw * env)
    return out


def make_airraid(duration=3.0):
    # Глубокая воздушная тревога (320 -> 1080 -> 320 Гц)
    n = int(SAMPLE_RATE * duration)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        u = t / duration
        tri = u * 2.0 if u < 0.5 else (1.0 - u) * 2.0
        freq = 320.0 + 760.0 * (tri ** 1.15)
        phase = (phase + 2.0 * math.pi * freq / SAMPLE_RATE) % (2.0 * math.pi)
        out.append(0.75 * math.sin(phase) + 0.18 * math.sin(2.0 * phase) + 0.07 * math.sin(3.0 * phase))
    return out


def make_strobe(duration=1.6):
    # Резкий пронзительный бипер 2250 / 2950 Гц (максимальная слышимость в шумной среде)
    n = int(SAMPLE_RATE * duration)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        step = int(t * 5.0)
        sub = (t * 5.0) % 1.0
        env = 1.0 if sub < 0.72 else 0.08
        freq = 2250.0 if (step % 2 == 0) else 2950.0
        phase = (phase + 2.0 * math.pi * freq / SAMPLE_RATE) % (2.0 * math.pi)
        out.append((0.88 * math.sin(phase) + 0.12 * math.sin(2.0 * phase)) * env)
    return out


def make_combo(duration=2.4):
    # Комбо-удар: чередование низкого горна и острого свиста (лучший вариант для поиска телефона)
    n = int(SAMPLE_RATE * duration)
    out = []
    phase1 = 0.0
    phase2 = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        seg = int(t * 2.5) % 3
        if seg == 0:
            freq1, freq2, gain = 520.0, 1040.0, 1.0
        elif seg == 1:
            freq1, freq2, gain = 1480.0, 2220.0, 0.95
        else:
            sweep = (t * 2.5) % 1.0
            freq1 = 760.0 + 1300.0 * sweep
            freq2 = freq1 * 1.5
            gain = 1.0
        phase1 = (phase1 + 2.0 * math.pi * freq1 / SAMPLE_RATE) % (2.0 * math.pi)
        phase2 = (phase2 + 2.0 * math.pi * freq2 / SAMPLE_RATE) % (2.0 * math.pi)
        out.append((0.68 * math.sin(phase1) + 0.32 * math.sin(phase2)) * gain)
    return out


sirens = {
    "siren_classic.wav": make_classic(),
    "siren_pulsar.wav": make_pulsar(),
    "siren_airraid.wav": make_airraid(),
    "siren_strobe.wav": make_strobe(),
    "siren_combo.wav": make_combo(),
}

for fname, samples in sirens.items():
    write_wav(os.path.join("assets/sirens", fname), samples)

# Дефолтная сирена для обратной совместимости
shutil.copyfile("assets/sirens/siren_classic.wav", "assets/alarm_siren.wav")
print("Generated 5 sirens OK:", list(sirens.keys()))
