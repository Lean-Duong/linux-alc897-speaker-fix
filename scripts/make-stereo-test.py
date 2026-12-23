#!/usr/bin/env python3
"""Create a stereo test WAV: 2s low tone (440Hz) on LEFT channel only,
then 2s high tone (880Hz) on RIGHT channel only, repeated 5 times.

Usage:
    python3 scripts/make-stereo-test.py /tmp/stereo-test.wav
    pw-play /tmp/stereo-test.wav
"""
import math
import struct
import sys
import wave

SR = 48000


def seg(freq, left, right, dur):
    n = int(SR * dur)
    out = []
    for i in range(n):
        t = i / SR
        fade = min(1.0, i / (SR * 0.02), (n - i) / (SR * 0.02))
        v = int(0.4 * 32767 * fade * math.sin(2 * math.pi * freq * t)) if (left or right) else 0
        out.append((v if left else 0, v if right else 0))
    return out


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else "stereo-test.wav"
    frames = []
    for _ in range(5):
        frames += seg(440, True, False, 2.0)
        frames += seg(0, False, False, 0.5)
        frames += seg(880, False, True, 2.0)
        frames += seg(0, False, False, 0.5)
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<hh", l, r) for l, r in frames))
    print(f"Created {path} ({len(frames) / SR:.1f}s)")


if __name__ == "__main__":
    main()
