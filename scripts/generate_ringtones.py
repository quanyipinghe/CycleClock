#!/usr/bin/env python3
"""循时（CycleClock）内置铃声程序化合成脚本。

使用 Python 标准库（math、wave、struct）合成 5 款悦耳、可平滑循环、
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
SAMPLE_RATE = 44100
MAX_AMP = 29000


def _envelope(
    t: float,
    duration: float,
    attack: float = 0.015,
    release: float = 0.25,
) -> float:
    """计算音符包络（平滑起音与衰减，避免爆音）。"""
    if t < 0.0 or t > duration:
        return 0.0
    if t < attack:
        return t / attack
    if t > duration - release:
        return max(0.0, (duration - t) / release)
    decay = math.exp(-2.2 * (t - attack) / max(duration, 0.05))
    return 0.35 + 0.65 * decay


def _apply_reverb(
    buffer: list[float],
    taps_ms_gain: list[tuple[float, float]],
    wet: float = 0.32,
) -> list[float]:
    """施加多抽头循环延迟混响，模拟自然空间空气感并保持首尾无缝循环。"""
    n = len(buffer)
    out = list(buffer)
    for delay_ms, gain in taps_ms_gain:
        delay_samples = int(delay_ms * SAMPLE_RATE / 1000.0)
        if delay_samples <= 0 or delay_samples >= n:
            continue
        weight = wet * gain
        for i in range(n):
            # 取模回绕，使混响尾音自然衔接循环起点，避免接缝断层
            out[i] += buffer[(i - delay_samples) % n] * weight
    return out


def _normalize_and_quantize(
    buffer: list[float],
    target_peak: float = 0.88,
) -> list[int]:
    """归一化波形峰值并施加软削波保护与首尾淡入淡出，转为 16-bit PCM。"""
    n = len(buffer)
    peak = max((abs(x) for x in buffer), default=1.0)
    scale = target_peak / peak if peak > 1e-6 else 1.0
    fade_samples = int(0.04 * SAMPLE_RATE)

    samples: list[int] = []
    for i, val in enumerate(buffer):
        scaled = val * scale
        # 温和 tanh 软饱和，保证听感顺滑不破音
        shaped = math.tanh(scaled * 1.1) / math.tanh(1.1)
        if i < fade_samples:
            shaped *= i / fade_samples
        elif i > n - fade_samples:
            shaped *= (n - i) / fade_samples
        clamped = max(-1.0, min(1.0, shaped))
        samples.append(int(clamped * MAX_AMP))
    return samples


def _render_pattern(
    total_seconds: float,
    cycle_seconds: float,
    sample_fn: Callable[[float], float],
) -> list[int]:
    """按周期渲染简单波形样本，并在首尾施加淡入淡出确保无缝循环。"""
    total_samples = int(total_seconds * SAMPLE_RATE)
    buffer = [
        sample_fn((i / SAMPLE_RATE) % cycle_seconds)
        for i in range(total_samples)
    ]
    return _normalize_and_quantize(buffer, target_peak=0.86)


def _add_harp_note(
    buffer: list[float],
    start_sec: float,
    freq: float,
    dur_sec: float,
    amp: float,
) -> None:
    """向缓冲区叠加一颗物理建模风格拨弦竖琴音符（高次谐波更快衰减）。"""
    n = len(buffer)
    start_idx = int(start_sec * SAMPLE_RATE)
    count = int(dur_sec * SAMPLE_RATE)
    two_pi = 2.0 * math.pi

    for k in range(count):
        dt = k / SAMPLE_RATE
        # 快速平滑起音 + 温润自然拨弦衰减
        attack = min(1.0, dt / 0.008)
        fade_out = 1.0 if dt < dur_sec - 0.12 else max(0.0, (dur_sec - dt) / 0.12)
        h1 = 0.62 * math.exp(-1.85 * dt) * math.sin(two_pi * freq * dt)
        h2 = 0.24 * math.exp(-3.40 * dt) * math.sin(two_pi * freq * 2.0 * dt)
        h3 = 0.10 * math.exp(-5.60 * dt) * math.sin(two_pi * freq * 3.0 * dt)
        h4 = 0.04 * math.exp(-9.00 * dt) * math.sin(two_pi * freq * 4.0 * dt)
        sample = (h1 + h2 + h3 + h4) * attack * fade_out * amp
        buffer[(start_idx + k) % n] += sample


def _add_rhodes_chord(
    buffer: list[float],
    start_sec: float,
    freqs: list[float],
    dur_sec: float,
    amp: float,
) -> None:
    """向缓冲区叠加温暖的电钢琴（Rhodes 风格）和弦铺底，带柔和颤音。"""
    n = len(buffer)
    start_idx = int(start_sec * SAMPLE_RATE)
    count = int(dur_sec * SAMPLE_RATE)
    two_pi = 2.0 * math.pi
    inv_len = 1.0 / max(1, len(freqs))

    for k in range(count):
        dt = k / SAMPLE_RATE
        # 呼吸式包络与轻微 2.2Hz 颤音
        attack = min(1.0, dt / 0.18)
        release = 1.0 if dt < dur_sec - 0.45 else max(0.0, (dur_sec - dt) / 0.45)
        decay = 0.48 + 0.52 * math.exp(-0.95 * dt)
        tremolo = 0.92 + 0.08 * math.sin(two_pi * 2.2 * dt)
        env = attack * release * decay * tremolo

        chord_val = 0.0
        for f in freqs:
            # 基频为主 + 少量温润二次泛音 + 极短音槌起音泛音
            chord_val += (
                0.78 * math.sin(two_pi * f * dt)
                + 0.16 * math.sin(two_pi * f * 2.0 * dt) * math.exp(-1.6 * dt)
                + 0.06 * math.sin(two_pi * f * 3.0 * dt) * math.exp(-9.0 * dt)
            )
        buffer[(start_idx + k) % n] += chord_val * inv_len * env * amp


def _add_music_box_note(
    buffer: list[float],
    start_sec: float,
    freq: float,
    dur_sec: float,
    amp: float,
) -> None:
    """向缓冲区叠加空灵清澈的八音盒/钢片琴（Celesta）音符。"""
    n = len(buffer)
    start_idx = int(start_sec * SAMPLE_RATE)
    count = int(dur_sec * SAMPLE_RATE)
    two_pi = 2.0 * math.pi

    for k in range(count):
        dt = k / SAMPLE_RATE
        attack = min(1.0, dt / 0.004)
        fade_out = 1.0 if dt < dur_sec - 0.15 else max(0.0, (dur_sec - dt) / 0.15)
        # 纯净基频 + 八度泛音 + 极短金属音梳非谐波泛音（2.756x）模拟真实拨片感
        body = (
            0.70 * math.exp(-1.75 * dt) * math.sin(two_pi * freq * dt)
            + 0.20 * math.exp(-3.80 * dt) * math.sin(two_pi * freq * 2.0 * dt)
            + 0.07 * math.exp(-7.50 * dt) * math.sin(two_pi * freq * 3.0 * dt)
            + 0.06 * math.exp(-26.0 * dt) * math.sin(two_pi * freq * 2.756 * dt)
        )
        buffer[(start_idx + k) % n] += body * attack * fade_out * amp


def _render_dawn_harp() -> list[int]:
    """晨光竖琴：Fmaj9 -> G6 -> Em7 -> Am9 温暖晨间竖琴与电钢琴和弦。"""
    cycle_sec = 8.0
    cycle_samples = int(cycle_sec * SAMPLE_RATE)
    cycle_buf = [0.0] * cycle_samples

    # 1. 温暖电钢琴铺底（每 2 秒一个七/九和弦）
    chords = [
        (0.00, [174.61, 261.63, 329.63, 392.00, 440.00], 2.25),  # Fmaj9
        (2.00, [196.00, 293.66, 329.63, 440.00, 493.88], 2.25),  # G6/9
        (4.00, [164.81, 246.94, 293.66, 392.00, 493.88], 2.25),  # Em7
        (6.00, [220.00, 261.63, 329.63, 392.00, 493.88], 2.25),  # Am9
    ]
    for start, freqs, dur in chords:
        _add_rhodes_chord(cycle_buf, start, freqs, dur, amp=0.34)

    # 2. 晶莹竖琴分解琶音与主旋律（温柔舒展，晨间唤醒不刺耳）
    arp_notes = [
        # 小节 1: Fmaj9
        (0.00, 523.25, 1.35, 0.30),  # C5
        (0.25, 659.25, 1.35, 0.32),  # E5
        (0.50, 783.99, 1.45, 0.34),  # G5
        (0.75, 880.00, 1.55, 0.38),  # A5
        (1.25, 783.99, 1.25, 0.30),  # G5
        (1.50, 659.25, 1.25, 0.28),  # E5
        # 小节 2: G6/9
        (2.00, 587.33, 1.35, 0.30),  # D5
        (2.25, 659.25, 1.35, 0.32),  # E5
        (2.50, 880.00, 1.45, 0.35),  # A5
        (2.75, 987.77, 1.65, 0.38),  # B5
        (3.25, 880.00, 1.25, 0.30),  # A5
        (3.50, 783.99, 1.25, 0.28),  # G5
        # 小节 3: Em7
        (4.00, 493.88, 1.35, 0.30),  # B4
        (4.25, 587.33, 1.35, 0.32),  # D5
        (4.50, 783.99, 1.45, 0.35),  # G5
        (4.75, 987.77, 1.55, 0.36),  # B5
        (5.25, 880.00, 1.30, 0.32),  # A5
        (5.50, 783.99, 1.30, 0.30),  # G5
        # 小节 4: Am9（柔和回落，自然衔接下一次循环）
        (6.00, 523.25, 1.35, 0.30),  # C5
        (6.25, 659.25, 1.40, 0.33),  # E5
        (6.50, 783.99, 1.50, 0.35),  # G5
        (6.75, 1046.50, 1.75, 0.36),  # C6
        (7.25, 987.77, 1.35, 0.28),  # B5
        (7.50, 783.99, 1.35, 0.26),  # G5
    ]
    for start, freq, dur, amp in arp_notes:
        _add_harp_note(cycle_buf, start, freq, dur, amp)

    # 3. 多抽头厅堂空间混响
    wet_cycle = _apply_reverb(
        cycle_buf,
        taps_ms_gain=[
            (68.0, 0.42),
            (137.0, 0.32),
            (229.0, 0.24),
            (353.0, 0.16),
            (491.0, 0.10),
        ],
        wet=0.45,
    )

    # 重复 3 次共 24.0 秒（满足 iOS ≤ 30 秒本地通知铃声规范）
    full_buf = wet_cycle * 3
    return _normalize_and_quantize(full_buf, target_peak=0.88)


def _render_starlight_box() -> list[int]:
    """星光八音盒：D 大调双声部空灵八音盒与钢片琴梦幻旋律。"""
    cycle_sec = 8.0
    cycle_samples = int(cycle_sec * SAMPLE_RATE)
    cycle_buf = [0.0] * cycle_samples

    # 1. 轻柔低音铺底（避免高音八音盒单薄）
    chords = [
        (0.00, [146.83, 220.00, 277.18, 369.99], 2.20),  # Dmaj7
        (2.00, [123.47, 185.00, 220.00, 293.66], 2.20),  # Bm7
        (4.00, [196.00, 246.94, 293.66, 369.99], 2.20),  # Gmaj7
        (6.00, [220.00, 277.18, 329.63, 392.00], 2.20),  # A7
    ]
    for start, freqs, dur in chords:
        _add_rhodes_chord(cycle_buf, start, freqs, dur, amp=0.22)

    # 2. 伴奏内声部（轻盈八分音符流动）
    inner_notes = [
        (0.00, 587.33, 1.2, 0.18),  # D5
        (0.50, 739.99, 1.2, 0.18),  # F#5
        (1.00, 587.33, 1.2, 0.16),  # D5
        (1.50, 659.25, 1.2, 0.18),  # E5
        (2.00, 493.88, 1.2, 0.18),  # B4
        (2.50, 587.33, 1.2, 0.18),  # D5
        (3.00, 493.88, 1.2, 0.16),  # B4
        (3.50, 587.33, 1.2, 0.18),  # D5
        (4.00, 392.00, 1.2, 0.18),  # G4
        (4.50, 493.88, 1.2, 0.18),  # B4
        (5.00, 587.33, 1.2, 0.18),  # D5
        (5.50, 493.88, 1.2, 0.16),  # B4
        (6.00, 440.00, 1.2, 0.18),  # A4
        (6.50, 554.37, 1.2, 0.18),  # C#5
        (7.00, 659.25, 1.2, 0.18),  # E5
        (7.50, 554.37, 1.2, 0.16),  # C#5
    ]
    for start, freq, dur, amp in inner_notes:
        _add_music_box_note(cycle_buf, start, freq, dur, amp)

    # 3. 八音盒晶莹主旋律
    melody = [
        # 小节 1: Dmaj7
        (0.00, 880.00, 1.45, 0.34),  # A5
        (0.50, 1108.73, 1.45, 0.32),  # C#6
        (1.00, 1174.66, 1.55, 0.36),  # D6
        (1.50, 880.00, 1.35, 0.30),  # A5
        # 小节 2: Bm7
        (2.00, 739.99, 1.45, 0.33),  # F#5
        (2.50, 880.00, 1.45, 0.34),  # A5
        (3.00, 987.77, 1.60, 0.35),  # B5
        (3.50, 739.99, 1.30, 0.28),  # F#5
        # 小节 3: Gmaj7
        (4.00, 659.25, 1.40, 0.32),  # E5
        (4.50, 739.99, 1.40, 0.34),  # F#5
        (5.00, 880.00, 1.55, 0.36),  # A5
        (5.50, 987.77, 1.45, 0.34),  # B5
        # 小节 4: A7（温柔收束）
        (6.00, 880.00, 1.45, 0.33),  # A5
        (6.50, 739.99, 1.40, 0.32),  # F#5
        (7.00, 659.25, 1.55, 0.34),  # E5
        (7.50, 587.33, 1.50, 0.30),  # D5
    ]
    for start, freq, dur, amp in melody:
        _add_music_box_note(cycle_buf, start, freq, dur, amp)

    # 4. 空灵延迟混响
    wet_cycle = _apply_reverb(
        cycle_buf,
        taps_ms_gain=[
            (83.0, 0.45),
            (173.0, 0.35),
            (281.0, 0.26),
            (419.0, 0.18),
            (587.0, 0.11),
        ],
        wet=0.50,
    )

    full_buf = wet_cycle * 3
    return _normalize_and_quantize(full_buf, target_peak=0.86)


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
    """生成全部 5 首双端内置铃声，并清理已下线的旧铃声文件。"""
    root = Path(__file__).resolve().parent.parent
    android_raw_dir = root / "android" / "app" / "src" / "main" / "res" / "raw"
    ios_sounds_dir = root / "ios" / "Runner" / "Sounds"

    # 清理已移除的旧内置铃声资源
    for deprecated in ("morning_chime", "bright_beacon"):
        for old_file in (
            android_raw_dir / f"{deprecated}.wav",
            ios_sounds_dir / f"{deprecated}.caf",
        ):
            if old_file.exists():
                old_file.unlink()
                print(f"已移除旧铃声: {old_file.name}")

    # 每首铃声总长控制在 24 秒以内，既保证 iOS 通知响铃充足，又严格小于 30 秒上限
    rendered_specs: list[tuple[str, Callable[[], list[int]]]] = [
        ("dawn_harp", _render_dawn_harp),
        ("starlight_box", _render_starlight_box),
        ("soft_chord", lambda: _render_pattern(22.0, 4.4, _soft_chord)),
        ("classic_bell", lambda: _render_pattern(22.0, 2.75, _classic_bell)),
        ("marimba_pulse", lambda: _render_pattern(22.5, 2.5, _marimba_pulse)),
    ]

    for name, generator in rendered_specs:
        samples = generator()
        wav_path = android_raw_dir / f"{name}.wav"
        caf_path = ios_sounds_dir / f"{name}.caf"
        _write_wav(wav_path, samples)
        _convert_to_caf(wav_path, caf_path)
        print(f"已生成内置铃声: {name} -> {wav_path.name}, {caf_path.name}")


if __name__ == "__main__":
    main()
