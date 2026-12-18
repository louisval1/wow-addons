"""Synthesizes the Hold'em sound effects (original, made from noise and
decaying resonances) and encodes them to Ogg Vorbis with ffmpeg.

    python3 tools/sounds.py        # writes Sounds/*.ogg
"""
import os
import subprocess
import tempfile
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "Sounds")
rng = np.random.default_rng(7)


def band(x, lo, hi):
    """Band-pass by zeroing FFT bins (no scipy needed)."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    spec[(f < lo) | (f > hi)] = 0
    return np.fft.irfft(spec, len(x))


def clack(strength=1.0, pitch=1.0):
    """One clay chip striking another: a few short inharmonic modes plus a click."""
    n = int(0.06 * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for f, d, a in ((2650, 0.010, 1.0), (4300, 0.007, 0.7), (6100, 0.005, 0.5), (8400, 0.004, 0.3)):
        f = f * pitch * rng.uniform(0.96, 1.04)
        out += a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-t / d)
    click = band(rng.standard_normal(n), 1500, 12000) * np.exp(-t / 0.0015)
    out += 0.8 * click / (np.abs(click).max() + 1e-9)
    return strength * out


def put(buf, sig, at):
    i = int(at * SR)
    j = min(len(buf), i + len(sig))
    buf[i:j] += sig[: j - i]


def chip_throw():
    """A small stack tossed onto the felt: a soft thud, then chips clattering."""
    buf = np.zeros(int(0.45 * SR))
    thud_t = np.arange(int(0.05 * SR)) / SR
    put(buf, 0.35 * np.sin(2 * np.pi * 140 * thud_t) * np.exp(-thud_t / 0.012), 0.0)
    times = sorted([0.0] + list(rng.uniform(0.005, 0.16, 7)))
    for i, at in enumerate(times):
        put(buf, clack(rng.uniform(0.5, 1.0) * (1 - i * 0.07), rng.uniform(0.92, 1.1)), at)
    # a last chip settling
    put(buf, clack(0.35, 1.05), 0.21)
    put(buf, clack(0.18, 1.08), 0.25)
    return buf


def chip_single():
    buf = np.zeros(int(0.15 * SR))
    put(buf, clack(1.0), 0.0)
    put(buf, clack(0.4, 1.06), 0.035)
    return buf


def chip_sweep():
    """Chips raked into the pot: a sliding rustle with clicks."""
    n = int(0.6 * SR)
    t = np.arange(n) / SR
    env = np.sin(np.pi * np.clip(t / 0.5, 0, 1)) ** 1.5
    buf = 0.25 * band(rng.standard_normal(n), 2000, 9000) * env
    for at in rng.uniform(0.03, 0.5, 14):
        put(buf, clack(rng.uniform(0.2, 0.6), rng.uniform(0.9, 1.15)), at)
    return buf


def pot_win():
    """A big pile pushed to the winner: long clatter."""
    buf = np.zeros(int(1.0 * SR))
    n = int(0.8 * SR)
    t = np.arange(n) / SR
    env = np.sin(np.pi * np.clip(t / 0.75, 0, 1))
    put(buf, 0.3 * band(rng.standard_normal(n), 1800, 9000) * env, 0.0)
    for at in sorted(rng.uniform(0.0, 0.75, 30)):
        put(buf, clack(rng.uniform(0.3, 0.9), rng.uniform(0.88, 1.15)), at)
    return buf


def card_deal():
    """A card sliding across felt: short swish with a rising then falling band."""
    n = int(0.16 * SR)
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    a = band(noise, 900, 3500)
    b = band(noise, 3500, 9000)
    mix = np.clip(t / 0.16, 0, 1)
    sig = a * (1 - mix) + b * mix
    env = (t / 0.03).clip(0, 1) * np.exp(-np.clip(t - 0.03, 0, None) / 0.04)
    sig = sig * env
    tap = band(rng.standard_normal(int(0.02 * SR)), 300, 2500) * np.exp(-np.arange(int(0.02 * SR)) / SR / 0.004)
    buf = np.zeros(n + int(0.05 * SR))
    put(buf, sig / np.abs(sig).max(), 0)
    put(buf, 0.6 * tap / np.abs(tap).max(), 0.115)
    return buf


def card_flip():
    """A card turned face up: a papery snap."""
    n = int(0.09 * SR)
    t = np.arange(n) / SR
    snap = band(rng.standard_normal(n), 1200, 10000) * np.exp(-t / 0.006)
    flap = band(rng.standard_normal(n), 500, 3000) * np.exp(-np.clip(t - 0.02, 0, None) / 0.015) * (t > 0.02)
    sig = snap / np.abs(snap).max() + 0.5 * flap / (np.abs(flap).max() + 1e-9)
    return sig


def shuffle():
    """A riffle: dozens of card edges ticking together, speeding up."""
    dur = 0.9
    buf = np.zeros(int(dur * SR))
    k = np.linspace(0, 1, 52)
    times = 0.05 + 0.7 * (1 - (1 - k) ** 1.4)
    for at in times:
        m = int(0.012 * SR)
        tt = np.arange(m) / SR
        tick = band(rng.standard_normal(m), 1500, 8000) * np.exp(-tt / 0.002)
        put(buf, rng.uniform(0.3, 0.6) * tick / np.abs(tick).max(), at + rng.uniform(-0.003, 0.003))
    n = int(0.12 * SR)
    tt = np.arange(n) / SR
    put(buf, 0.5 * band(rng.standard_normal(n), 300, 3000) * np.exp(-tt / 0.03), 0.78)
    return buf


def write(name, sig, gain_db=-3.0):
    sig = sig / (np.abs(sig).max() + 1e-9) * 10 ** (gain_db / 20)
    fade = int(0.005 * SR)
    sig[-fade:] *= np.linspace(1, 0, fade)
    pcm = (sig * 32767).astype("<i2")
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        tmp = f.name
    with wave.open(tmp, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    os.makedirs(OUT, exist_ok=True)
    dst = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "5", dst], check=True)
    os.remove(tmp)
    print("wrote", dst)


if __name__ == "__main__":
    write("chip_throw", chip_throw())
    write("chip_single", chip_single(), -5)
    write("chip_sweep", chip_sweep(), -4)
    write("pot_win", pot_win())
    write("card_deal", card_deal(), -6)
    write("card_flip", card_flip(), -6)
    write("shuffle", shuffle(), -4)
