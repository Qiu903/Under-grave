"""程序化生成全部音效，纯标准库，不依赖任何素材包。
运行：python tools/gen_sfx.py
输出：audio/*.wav（22050Hz 单声道 16bit）
"""
import math
import os
import random
import struct
import wave

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "audio")


def write(name, samples):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".wav")
    peak = max(1e-6, max(abs(s) for s in samples))
    norm = 0.55 / peak
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        frames = b"".join(
            struct.pack("<h", int(max(-1.0, min(1.0, s * norm)) * 32767)) for s in samples
        )
        w.writeframes(frames)
    print("wrote", path, len(samples), "samples")


def env_exp(n, decay):
    return [math.exp(-i / SR / decay) for i in range(n)]


def tone(freq_start, freq_end, dur, decay=0.08, wave_type="sine", noise=0.0):
    n = int(SR * dur)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / n
        f = freq_start + (freq_end - freq_start) * t
        phase += 2 * math.pi * f / SR
        if wave_type == "sine":
            v = math.sin(phase)
        elif wave_type == "square":
            v = 1.0 if math.sin(phase) > 0 else -1.0
        else:  # saw
            v = 2.0 * ((phase / (2 * math.pi)) % 1.0) - 1.0
        if noise > 0:
            v = v * (1 - noise) + random.uniform(-1, 1) * noise
        out.append(v * math.exp(-i / SR / decay))
    return out


def noise_burst(dur, decay=0.06, lowpass=0.5, rise=0.002):
    n = int(SR * dur)
    out = []
    prev = 0.0
    for i in range(n):
        white = random.uniform(-1, 1)
        prev = prev * (1 - lowpass) + white * lowpass
        a = min(1.0, (i / SR) / max(1e-6, rise)) * math.exp(-i / SR / decay)
        out.append(prev * a)
    return out


def mix(*tracks):
    n = max(len(t) for t in tracks)
    out = [0.0] * n
    for t in tracks:
        for i, v in enumerate(t):
            out[i] += v
    return out


def seq(*parts):
    out = []
    for p in parts:
        out.extend(p)
    return out


random.seed(7)

# 开火：三种性格
write("shoot_pistol", mix(tone(880, 320, 0.09, 0.035, "square", 0.25),
                          noise_burst(0.09, 0.03, 0.7, 0.001)))
write("shoot_heavy", mix(tone(220, 70, 0.16, 0.06, "saw", 0.3),
                         noise_burst(0.16, 0.05, 0.45, 0.002)))
write("shoot_laser", mix(tone(420, 1800, 0.11, 0.05, "sine", 0.05),
                         tone(840, 3600, 0.11, 0.04, "sine", 0.0)))

# 命中
write("hit", mix(tone(1400, 700, 0.05, 0.018, "square", 0.4),
                 noise_burst(0.05, 0.018, 0.8, 0.0005)))

# 爆炸
write("explode", mix(noise_burst(0.42, 0.13, 0.22, 0.003),
                     tone(140, 40, 0.42, 0.16, "saw", 0.2)))

# 受伤
write("hurt", mix(tone(300, 90, 0.22, 0.09, "saw", 0.15),
                  noise_burst(0.22, 0.07, 0.3, 0.002)))

# 拾取
write("pickup", seq(tone(660, 660, 0.07, 0.05, "sine"),
                    tone(990, 990, 0.09, 0.05, "sine")))

# 升级
write("levelup", seq(tone(523, 523, 0.09, 0.06, "sine"),
                     tone(659, 659, 0.09, 0.06, "sine"),
                     tone(784, 784, 0.09, 0.06, "sine"),
                     tone(1046, 1046, 0.20, 0.10, "sine")))

# 开门
write("door", mix(noise_burst(0.30, 0.10, 0.18, 0.02),
                  tone(180, 420, 0.30, 0.12, "sine", 0.1)))

# 死亡
write("death", seq(tone(440, 200, 0.22, 0.12, "saw", 0.15),
                   tone(220, 80, 0.35, 0.16, "saw", 0.15),
                   tone(110, 45, 0.5, 0.2, "sine", 0.1)))

# 首领登场
write("boss", mix(tone(70, 45, 0.9, 0.35, "saw", 0.25),
                  noise_burst(0.9, 0.3, 0.08, 0.05)))

# UI 点击
write("ui", tone(1200, 900, 0.04, 0.02, "square", 0.1))

# 技能
write("skill", mix(tone(300, 1200, 0.18, 0.08, "sine", 0.05),
                   noise_burst(0.18, 0.06, 0.5, 0.004)))

print("done")
