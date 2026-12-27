import math
import os
import struct
import wave

os.makedirs("assets", exist_ok=True)
sample_rate = 22050
duration_sec = 2.0
num_samples = int(sample_rate * duration_sec)
fade_samples = int(sample_rate * 0.015)

# Плавная фазовая аккумуляция без щелчков и искажений (880 Гц <-> 1480 Гц, 2 цикла за 2 сек)
phase = 0.0
with wave.open("assets/alarm_siren.wav", "w") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(sample_rate)
    frames = bytearray()
    for i in range(num_samples):
        t = i / sample_rate
        lfo = 0.5 * (1.0 - math.cos(2.0 * math.pi * 1.0 * t))
        freq = 880.0 + 600.0 * lfo
        phase += 2.0 * math.pi * freq / sample_rate
        if phase > 2.0 * math.pi:
            phase -= 2.0 * math.pi

        amp = 28000.0
        if i < fade_samples:
            amp *= i / fade_samples
        elif i >= num_samples - fade_samples:
            amp *= (num_samples - 1 - i) / fade_samples

        # Лёгкая 2-я гармоника для лучшей слышимости на динамике телефона
        raw = 0.85 * math.sin(phase) + 0.15 * math.sin(2.0 * phase)
        sample = int(amp * raw)
        frames.extend(struct.pack('<h', max(-32767, min(32767, sample))))
    w.writeframes(bytes(frames))
