"""Synthesizes the Hold'em sound effects and encodes them to Ogg Vorbis.

Every sound is original: built from filtered noise and decaying resonances,
placed in a little stereo space and given a short room reverb so they sit
together like one card room.

    python3 tools/sounds.py        # writes Sounds/*.ogg (needs numpy + ffmpeg)
"""
import os
import subprocess
import tempfile
import wave

import numpy as np

SR = 48000
OUT = os.path.join(os.path.dirname(__file__), "..", "Sounds")
rng = np.random.default_rng(11)


# ---------------------------------------------------------------- helpers

def secs(n):
    return np.arange(int(n * SR)) / SR


def band(x, lo, hi, soft=0.15):
    """Band-pass through the FFT with soft edges (no scipy needed)."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    lo_w = 1 / (1 + np.exp(-(f - lo) / (lo * soft + 1)))
    hi_w = 1 / (1 + np.exp((f - hi) / (hi * soft + 1)))
    return np.fft.irfft(spec * lo_w * hi_w, len(x))


def norm(x):
    return x / (np.abs(x).max() + 1e-9)


class Mix:
    """A stereo buffer that events are placed into at a time and pan."""

    def __init__(self, dur):
        self.buf = np.zeros((int(dur * SR), 2))

    def put(self, sig, at, gain=1.0, pan=0.0):
        i = int(at * SR)
        j = min(len(self.buf), i + len(sig))
        if j <= i:
            return
        left, right = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        self.buf[i:j, 0] += sig[: j - i] * gain * left * 1.41
        self.buf[i:j, 1] += sig[: j - i] * gain * right * 1.41


def room(stereo, wet=0.14, decay=0.11, length=0.45):
    """Short, warm room reverb: convolution with decaying filtered noise."""
    t = secs(length)
    out = stereo.copy()
    pad = len(stereo) + len(t)
    for ch in range(2):
        ir = band(rng.standard_normal(len(t)), 200, 5000) * np.exp(-t / decay)
        ir[: int(0.008 * SR)] *= np.linspace(0, 1, int(0.008 * SR))   # pre-delay ramp
        ir = ir / np.sqrt((ir ** 2).sum())
        wetsig = np.fft.irfft(np.fft.rfft(stereo[:, ch], pad) * np.fft.rfft(ir, pad), pad)[: len(stereo)]
        out[:, ch] += wet * wetsig
    return out


# ---------------------------------------------------------------- sources

def clack(pitch=1.0, bright=1.0):
    """Two clay chips striking: short inharmonic modes plus a contact click."""
    t = secs(0.07)
    out = np.zeros(len(t))
    modes = ((1150, 0.006, 0.35), (2650, 0.011, 1.0), (4300, 0.008, 0.75),
             (6100, 0.005, 0.5 * bright), (8600, 0.0035, 0.3 * bright))
    for f, d, a in modes:
        f *= pitch * rng.uniform(0.97, 1.03)
        out += a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-t / d)
    click = band(rng.standard_normal(len(t)), 1800, 12000) * np.exp(-t / 0.0012)
    return norm(out + 0.7 * norm(click))


def felt_thud(weight=1.0):
    """Something landing on the padded felt."""
    t = secs(0.09)
    body = band(rng.standard_normal(len(t)), 70, 450) * np.exp(-t / (0.018 * weight))
    tone = np.sin(2 * np.pi * 120 * t) * np.exp(-t / 0.02)
    return norm(norm(body) + 0.5 * tone)


def rustle(dur, lo=1800, hi=8000):
    t = secs(dur)
    env = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 1.3
    return norm(band(rng.standard_normal(len(t)), lo, hi)) * env


def swish(dur=0.16, lo=(900, 3500), hi=(3500, 9000)):
    """Card sliding over felt: the band rises as it speeds up, then fades."""
    t = secs(dur)
    noise = rng.standard_normal(len(t))
    a, b = norm(band(noise, *lo)), norm(band(noise, *hi))
    mix = np.clip(t / dur, 0, 1)
    env = np.clip(t / (dur * 0.2), 0, 1) * np.exp(-np.clip(t - dur * 0.2, 0, None) / (dur * 0.3))
    return (a * (1 - mix) + b * mix) * env


def bell(freq, dur=1.2, bright=1.0):
    """A soft struck bell (inharmonic partials, the high ones die first)."""
    t = secs(dur)
    out = np.zeros(len(t))
    for ratio, a, d in ((1.0, 1.0, 0.9), (2.0, 0.45, 0.5), (2.76, 0.3 * bright, 0.32),
                        (5.4, 0.12 * bright, 0.14), (8.93, 0.05 * bright, 0.07)):
        out += a * np.sin(2 * np.pi * freq * ratio * t) * np.exp(-t / (d * dur))
    attack = np.clip(t / 0.004, 0, 1)
    return norm(out * attack)


def knock():
    """A knuckle rap on the padded wooden rail."""
    t = secs(0.12)
    body = (np.sin(2 * np.pi * 170 * t) + 0.5 * np.sin(2 * np.pi * 340 * t)) * np.exp(-t / 0.028)
    wood = band(rng.standard_normal(len(t)), 500, 2600) * np.exp(-t / 0.007)
    return norm(norm(body) + 0.6 * norm(wood))


# ---------------------------------------------------------------- sounds

def chip_throw():
    m = Mix(0.6)
    m.put(felt_thud(0.8), 0.0, 0.5)
    times = sorted([0.0] + list(rng.uniform(0.006, 0.17, 7)))
    for i, at in enumerate(times):
        m.put(clack(rng.uniform(0.93, 1.08)), at, rng.uniform(0.5, 1.0) * (1 - i * 0.07), rng.uniform(-0.3, 0.3))
    m.put(clack(1.04, 0.7), 0.215, 0.32, 0.1)
    m.put(clack(1.07, 0.6), 0.26, 0.16, -0.1)
    return m.buf


def chip_sweep():
    m = Mix(0.9)
    m.put(rustle(0.65), 0.02, 0.35)
    for at in rng.uniform(0.03, 0.6, 16):
        m.put(clack(rng.uniform(0.9, 1.12), 0.7), at, rng.uniform(0.15, 0.5), rng.uniform(-0.5, 0.5))
    return m.buf


def allin():
    """A whole stack shoved in: long slide, clatter and a heavy thud."""
    m = Mix(1.1)
    m.put(rustle(0.55, 900, 6000), 0.0, 0.5, -0.1)
    for at in sorted(rng.uniform(0.05, 0.55, 22)):
        m.put(clack(rng.uniform(0.88, 1.1)), at, rng.uniform(0.3, 0.8), rng.uniform(-0.4, 0.4))
    m.put(felt_thud(1.6), 0.5, 0.9)
    return m.buf


def pot_win():
    m = Mix(1.9)
    m.put(rustle(0.9), 0.0, 0.35)
    for at in sorted(rng.uniform(0.0, 0.85, 34)):
        m.put(clack(rng.uniform(0.88, 1.15)), at, rng.uniform(0.25, 0.8), rng.uniform(-0.6, 0.6))
    # a little sparkle on top: a rising major arpeggio of soft bells
    for k, f in enumerate((1047, 1319, 1568, 2093)):
        m.put(bell(f, 0.9, 0.6), 0.55 + k * 0.09, 0.22, -0.4 + k * 0.27)
    return m.buf


def card_deal():
    m = Mix(0.28)
    m.put(swish(0.16), 0.0, 1.0, 0.1)
    t = secs(0.03)
    tap = band(rng.standard_normal(len(t)), 300, 2800) * np.exp(-t / 0.004)
    m.put(norm(tap), 0.12, 0.55)
    return m.buf


def card_flip():
    m = Mix(0.16)
    t = secs(0.1)
    snap = norm(band(rng.standard_normal(len(t)), 1300, 10000) * np.exp(-t / 0.005))
    flap = norm(band(rng.standard_normal(len(t)), 450, 3000) * np.exp(-t / 0.014))
    m.put(snap, 0.0, 0.9)
    m.put(flap, 0.022, 0.5)
    return m.buf


def fold():
    """Cards tossed face down towards the muck."""
    m = Mix(0.42)
    m.put(swish(0.22, (700, 2800), (2800, 7000)), 0.0, 0.9)
    t = secs(0.05)
    slap = norm(band(rng.standard_normal(len(t)), 250, 2200) * np.exp(-t / 0.008))
    m.put(slap, 0.19, 0.5)
    m.put(slap, 0.215, 0.3, 0.2)
    return m.buf


def check():
    m = Mix(0.4)
    m.put(knock(), 0.0, 1.0, -0.05)
    m.put(knock(), 0.13, 0.85, 0.05)
    return m.buf


def shuffle():
    """A riffle: card edges ticking together, speeding up, then the bridge."""
    m = Mix(1.15)
    k = np.linspace(0, 1, 52)
    times = 0.05 + 0.72 * (1 - (1 - k) ** 1.4)
    t = secs(0.012)
    for i, at in enumerate(times):
        tick = norm(band(rng.standard_normal(len(t)), 1500, 8000) * np.exp(-t / 0.002))
        pan = -0.35 + 0.7 * (i % 2)          # the two halves of the deck
        m.put(tick, at + rng.uniform(-0.003, 0.003), rng.uniform(0.3, 0.6), pan)
    m.put(rustle(0.25, 600, 5000), 0.78, 0.45)
    m.put(felt_thud(0.6), 1.0, 0.4)
    return m.buf


def your_turn():
    m = Mix(1.4)
    m.put(bell(784, 1.1), 0.0, 0.55, -0.15)
    m.put(bell(1175, 1.2), 0.13, 0.6, 0.15)
    return m.buf


def notify():
    m = Mix(1.2)
    m.put(bell(988, 1.0, 0.8), 0.0, 0.5)
    m.put(bell(1319, 1.1, 0.8), 0.11, 0.45)
    return m.buf


def tick():
    m = Mix(0.12)
    t = secs(0.05)
    sig = np.sin(2 * np.pi * 1800 * t) * np.exp(-t / 0.006) + 0.4 * norm(band(rng.standard_normal(len(t)), 2000, 7000)) * np.exp(-t / 0.002)
    m.put(norm(sig), 0.0, 0.7)
    return m.buf


def emote():
    """A soft pop: a quick upward blip with a breath of air."""
    m = Mix(0.3)
    t = secs(0.09)
    freq = 520 + 520 * (t / t[-1]) ** 0.6
    blip = np.sin(2 * np.pi * np.cumsum(freq) / SR) * np.exp(-t / 0.03) * np.minimum(1, t / 0.004)
    air = norm(band(rng.standard_normal(len(t)), 1500, 6000)) * np.exp(-t / 0.012) * 0.25
    m.put(norm(blip + air), 0.0, 0.7)
    return m.buf


def throw():
    """Something thrown across the table: a short rising whoosh."""
    m = Mix(0.4)
    m.put(swish(0.3, lo=(300, 1400), hi=(1400, 5200)), 0.0, 0.8, -0.2)
    return m.buf


def splat():
    """A tomato or a pie arriving: a wet slap with a soft body."""
    m = Mix(0.5)
    t = secs(0.16)
    wet = norm(band(rng.standard_normal(len(t)), 500, 4200)) * np.exp(-t / 0.03)
    wet *= 1 + 0.6 * np.sin(2 * np.pi * 34 * t)
    m.put(felt_thud(1.5), 0.0, 0.9)
    m.put(norm(wet), 0.004, 0.75)
    for at in (0.07, 0.11, 0.16):                       # a few drips
        d = secs(0.03)
        f = rng.uniform(700, 1300)
        m.put(np.sin(2 * np.pi * (f + 900 * d / d[-1]) * d) * np.exp(-d / 0.008), at, 0.18, rng.uniform(-0.5, 0.5))
    return m.buf


def poof():
    """A snowball or a handful of petals: a soft airy burst."""
    m = Mix(0.45)
    t = secs(0.26)
    air = norm(band(rng.standard_normal(len(t)), 900, 7000)) * np.clip(t / 0.006, 0, 1) * np.exp(-t / 0.06)
    m.put(felt_thud(0.9), 0.0, 0.45)
    m.put(air, 0.0, 0.8)
    return m.buf


def clink():
    """Mugs or coins: two bright rings, close together."""
    m = Mix(0.9)
    m.put(bell(1850, 0.5, 1.3), 0.0, 0.7, -0.25)
    m.put(bell(2320, 0.45, 1.4), 0.035, 0.6, 0.25)
    m.put(clack(1.3, 1.2), 0.0, 0.35)
    return m.buf


def boom():
    """A small firework: a thump, then a crackle that scatters."""
    m = Mix(1.1)
    t = secs(0.35)
    thump = np.sin(2 * np.pi * (150 - 90 * t / t[-1]) * t) * np.exp(-t / 0.07)
    burst = norm(band(rng.standard_normal(len(t)), 300, 6000)) * np.exp(-t / 0.05)
    m.put(norm(thump + 0.6 * burst), 0.0, 0.9)
    for at in sorted(rng.uniform(0.12, 0.75, 22)):
        c = secs(0.012)
        m.put(norm(band(rng.standard_normal(len(c)), 2500, 11000)) * np.exp(-c / 0.003), at,
              rng.uniform(0.1, 0.35) * (1 - at), rng.uniform(-0.8, 0.8))
    return m.buf


# ---------------------------------------------------------------- output

def write(name, stereo, peak_db=-3.0, wet=0.14):
    sig = room(stereo, wet)
    sig = sig / (np.abs(sig).max() + 1e-9) * 10 ** (peak_db / 20)
    fade = int(0.01 * SR)
    sig[-fade:] *= np.linspace(1, 0, fade)[:, None]
    pcm = (sig * 32767).astype("<i2")
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        tmp = f.name
    with wave.open(tmp, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    os.makedirs(OUT, exist_ok=True)
    dst = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "6", dst], check=True)
    os.remove(tmp)
    print("wrote", dst)


if __name__ == "__main__":
    # Peak levels are set by ear-relative loudness: busy sounds lower, single
    # events higher, so nothing jumps out of the mix.
    write("chip_throw", chip_throw(), -4)
    write("chip_sweep", chip_sweep(), -6)
    write("allin", allin(), -4)
    write("pot_win", pot_win(), -4)
    write("card_deal", card_deal(), -8)
    write("card_flip", card_flip(), -8)
    write("fold", fold(), -8)
    write("check", check(), -6)
    write("shuffle", shuffle(), -6)
    write("your_turn", your_turn(), -11, wet=0.2)
    write("notify", notify(), -12, wet=0.2)
    write("tick", tick(), -14, wet=0.05)
    write("emote", emote(), -13, wet=0.1)
    write("throw", throw(), -14, wet=0.08)
    write("splat", splat(), -9, wet=0.1)
    write("poof", poof(), -11, wet=0.12)
    write("clink", clink(), -12, wet=0.18)
    write("boom", boom(), -9, wet=0.22)
