"""程序化生成两轨背景音乐（无外部素材）。

设计原则：
- 所有频率都取 1/循环长度 的整数倍，保证首尾相接无爆音，不需要淡入淡出；
- 全部用正弦/指数包络/循环噪声段拼，不做旋律，只做“氛围”；
- 峰值压到 0.32，游戏里再过一道 -14dB，属于垫底不抢戏的音量。

用法：python tools/gen_bgm.py
"""
import math
import os
import random
import struct
import wave

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")
TAU = math.pi * 2.0


def write_wav(name, samples):
    path = os.path.join(OUT, name)
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        frames = bytearray()
        for s in samples:
            v = max(-1.0, min(1.0, s))
            frames += struct.pack("<h", int(round(v * 32767)))
        w.writeframes(bytes(frames))
    print("%s  %.2fs  %d bytes" % (name, len(samples) / SR, os.path.getsize(path)))


def normalize(buf, peak):
    m = max(1e-9, max(abs(x) for x in buf))
    k = peak / m
    return [math.tanh(x * k * 1.15) / 1.15 for x in buf]


# ---------------------------------------------------------------- 地牢
def dungeon():
    dur = 32.0
    n = int(SR * dur)
    out = []
    for i in range(n):
        t = i / SR
        # 三层低音铺底，各自以 8s / 16s 为周期呼吸
        drone = (
            0.34 * math.sin(TAU * 55.0 * t) * (0.55 + 0.45 * math.sin(TAU * t / 8.0))
            + 0.20 * math.sin(TAU * 82.5 * t + 0.7) * (0.5 + 0.5 * math.sin(TAU * t / 16.0 + 1.2))
            + 0.10 * math.sin(TAU * 110.0 * t + 2.1)
        )
        # 每 2 秒一记闷鼓
        ph = t % 2.0
        pulse = 0.0
        if ph < 0.4:
            pulse = 0.32 * math.exp(-ph * 15.0) * math.sin(TAU * 55.0 * ph)
        # 每 16 秒一声远处铁铃
        bh = t % 16.0
        bell = 0.0
        if bh < 3.2:
            bell = 0.09 * math.exp(-bh * 1.5) * (
                math.sin(TAU * 440.0 * bh) + 0.55 * math.sin(TAU * 659.25 * bh)
            )
        out.append(drone * 0.8 + pulse + bell)
    return normalize(out, 0.32)


# ---------------------------------------------------------------- 首领
def boss():
    dur = 16.0
    n = int(SR * dur)
    # 0.25s 的循环噪声段做踩镲，段尾包络已衰减到 0，接缝听不见
    seg_len = int(SR * 0.25)
    rnd = random.Random(20261206)
    seg = [rnd.uniform(-1.0, 1.0) for _ in range(seg_len)]
    out = []
    for i in range(n):
        t = i / SR
        # 55 与 58.25 相差 3.25Hz，产生慢拍频 → 天然紧张感
        drone = 0.26 * math.sin(TAU * 55.0 * t) + 0.16 * math.sin(TAU * 58.25 * t)
        drone += 0.09 * math.sin(TAU * 110.0 * t + 1.0)

        # 2Hz 的低频推进
        ph = t % 0.5
        kick = 0.55 * math.exp(-ph * 20.0) * math.sin(TAU * 55.0 * ph)

        # 4Hz 踩镲
        hph = t % 0.25
        hat = 0.11 * math.exp(-hph * 46.0) * seg[int(hph * SR) % seg_len]

        out.append(drone * 0.85 + kick + hat)
    return normalize(out, 0.32)


if __name__ == "__main__":
    if not os.path.isdir(OUT):
        os.makedirs(OUT)
    write_wav("bgm_dungeon.wav", dungeon())
    write_wav("bgm_boss.wav", boss())
