#!/usr/bin/env python3
"""循时（CycleClock）内置铃声程序化合成脚本。

使用 Python 标准库（math、wave、struct）合成 5 款无版权、可平滑循环、
时长不超过 28 秒（满足 iOS UNNotificationSound ≤ 30 秒规范）的闹钟铃声，
并输出 Android（res/raw/*.wav）与 iOS（Runner/Sounds/*.caf）双端原生资源。
"""

from __future__ import annotations

import math
import shutil
import struct
import subprocess
import wave
from pathlib import Path
from typing import Callable

# 采样率与单声道 16-bit PCM 参数
SAMPLE_RATE = 22050
MAX_AMP = 28000


def _envelope(t: float, duration: float, attack: float = 0.015, release: float = 0.25) -> float:
    """计算音符包络（平滑起音与衰减，避免爆音）。"""
    if t < 0.0 or t > duration:
        return 0.0
    if t < attack:
        return t / attack
    if t > duration - release:
        return max(0.0, (duration - t) / release)
    # 自然指数衰减
    decay = math.exp(-2.2 * (t - attack) / max(duration, 0.05))
    return 0.35 + 0.65 * decay


def _render_pattern(
    total_seconds: float,
    cycle_seconds: float,
    sample_fn: Callable[[float], float],
) -> list[int]:
    """按周期渲染完整波形样本，并在首尾施加淡入淡出确保无缝循环。"""
    total_samples = int(total_seconds * SAMPLE_RATE)
    samples: list[int] = []
    fade_samples = int(0.05 * SAMPLE_RATE)

    for i in range(total_samples):
        t = (i / SAMPLE_RATE) % cycle_seconds
        val = sample_fn(t)
        # 首尾微小淡入淡出防止循环接缝爆音
        if i < fade_samples:
            val *= i / fade_samples
        elif i > total_samples - fade_samples:
            val *= (total_samples - i) / fade_samples
        clamped = max(-1.0, min(1.0, val))
        samples.append(int(clamped * MAX_AMP))
    return samples


def _morning_chime(t: float) -> float:
    """清晨钟声：C 大调五声音阶清脆泛音琶音。"""
    notes = [
        (0.00, 523.25, 0.90),  # C5
        (0.30, 659.25, 0.90),  # E5
        (0.60, 783.99, 0.90),  # G5
        (0.90, 1046.50, 1.35),  # C6
        (2.10, 783.99, 0.85),  # G5
        (2.40, 1046.50, 1.35),  # C6
    ]
    out = 0.0
    for start, freq, dur in notes:
        dt = t - start
        if 0.0 <= dt <= dur:
            env = _envelope(dt, dur, attack=0.01, release=0.35)
            tone = (
                0.70 * math.sin(2.0 * math.pi * freq * dt)
                + 0.22 * math.sin(2.0 * math.pi * freq * 2.0 * dt)
                + 0.08 * math.sin(2.0 * math.pi * freq * 3.0 * dt)
            )
            out += tone * env * 0.45
    return out


def _soft_chord(t: float) -> float:
    """柔和和弦：温暖缓慢的呼吸式垫音和弦。"""
    chords = [
        (0.0, [261.63, 329.63, 392.00, 493.88], 2.2),  # Cmaj7
        (2.2, [220.00, 261.63, 329.63, 392.00], 2.2),  # Am7
    ]
    out = 0.0
    for start, freqs, dur in chords:
        dt = t - start
        if 0.0 <= dt <= dur:
            env = math.sin(math.pi * dt / dur) ** 1.4
            chord_sum = sum(math.sin(2.0 * math.pi * f * dt) for f in freqs) / len(freqs)
            out += chord_sum * env * 0.65
    return out


def _classic_bell(t: float) -> float:
    """经典双铃：模拟传统机械闹钟的清脆双敲击节奏。"""
    strikes = [0.00, 0.14, 0.28, 0.42, 0.56, 1.35, 1.49, 1.63, 1.77, 1.91]
    out = 0.0
    for start in strikes:
        dt = t - start
        if 0.0 <= dt <= 0.13:
            env = math.exp(-26.0 * dt)
            # 金属双频叠加
            tone = (
                0.60 * math.sin(2.0 * math.pi * 1318.5 * dt)
                + 0.40 * math.sin(2.0 * math.pi * 2637.0 * dt)
            )
            out += tone * env * 0.60
    return out


def _marimba_pulse(t: float) -> float:
    """清脆木琴：轻快有节奏的四连音脉冲。"""
    notes = [
        (0.00, 587.33, 0.25),  # D5
        (0.22, 739.99, 0.25),  # F#5
        (0.44, 880.00, 0.25),  # A5
        (0.66, 1174.66, 0.45),  # D6
        (1.30, 880.00, 0.25),  # A5
        (1.52, 739.99, 0.25),  # F#5
        (1.74, 880.00, 0.45),  # A5
    ]
    out = 0.0
    for start, freq, dur in notes:
        dt = t - start
        if 0.0 <= dt <= dur:
            env = math.exp(-10.0 * dt) * min(1.0, dt / 0.006)
            tone = (
                0.82 * math.sin(2.0 * math.pi * freq * dt)
                + 0.18 * math.sin(2.0 * math.pi * freq * 4.0 * dt) * math.exp(-18.0 * dt)
            )
            out += tone * env * 0.65
    return out


def _bright_beacon(t: float) -> float:
    """活力脉冲：高辨识度现代电子唤醒提示音。"""
    pulses = [
        (0.00, 880.0, 0.16),
        (0.20, 1108.73, 0.16),
        (0.40, 1318.51, 0.24),
        (1.10, 880.0, 0.16),
        (1.30, 1108.73, 0.16),
        (1.50, 1318.51, 0.24),
    ]
    out = 0.0
    for start, freq, dur in pulses:
        dt = t - start
        if 0.0 <= dt <= dur:
            env = _envelope(dt, dur, attack=0.008, release=0.05)
            tone = (
                0.75 * math.sin(2.0 * math.pi * freq * dt)
                + 0.25 * math.sin(2.0 * math.pi * freq * 2.0 * dt)
            )
            out += tone * env * 0.55
    return out


def _write_wav(path: Path, samples: list[int]) -> None:
    """将 16-bit 单声道 PCM 样本写入 WAV 文件。"""
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        packed = struct.pack(f"<{len(samples)}h", *samples)
        wf.writeframes(packed)


def _convert_to_caf(wav_path: Path, caf_path: Path) -> None:
    """在 macOS 上调用系统 afconvert 将 WAV 转换为 iOS 原生 CAF 格式。"""
    caf_path.parent.mkdir(parents=True, exist_ok=True)
    afconvert = shutil.which("afconvert")
    if afconvert:
        subprocess.run(
            [afconvert, "-f", "caff", "-d", "LEI16", str(wav_path), str(caf_path)],
            check=True,
        )
    else:
        # 非 macOS 环境回退为复制 WAV（iOS 同样支持 ≤30s 的 WAV 通知铃声）
        shutil.copyfile(wav_path, caf_path.with_suffix(".wav"))


def main() -> None:
    """生成全部 5 首双端内置铃声。"""
    root = Path(__file__).resolve().parent.parent
    android_raw_dir = root / "android" / "app" / "src" / "main" / "res" / "raw"
    ios_sounds_dir = root / "ios" / "Runner" / "Sounds"

    # 每首铃声总长控制在 24 秒以内，既保证 iOS 通知响铃充足，又严格小于 30 秒上限
    specs = [
        ("morning_chime", 24.0, 4.0, _morning_chime),
        ("soft_chord", 22.0, 4.4, _soft_chord),
        ("classic_bell", 22.0, 2.75, _classic_bell),
        ("marimba_pulse", 22.5, 2.5, _marimba_pulse),
        ("bright_beacon", 22.0, 2.2, _bright_beacon),
    ]

    for name, total_sec, cycle_sec, fn in specs:
        samples = _render_pattern(total_sec, cycle_sec, fn)
        wav_path = android_raw_dir / f"{name}.wav"
        caf_path = ios_sounds_dir / f"{name}.caf"
        _write_wav(wav_path, samples)
        _convert_to_caf(wav_path, caf_path)
        print(f"已生成内置铃声: {name} -> {wav_path.name}, {caf_path.name}")


if __name__ == "__main__":
    main()
