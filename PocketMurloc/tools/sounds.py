# Synthesizes Pocket Murloc's little sounds (retro pet-toy beeps plus a few watery
# ones) and writes them as OGG files into Sounds/. Needs numpy and ffmpeg.
#   python3 tools/sounds.py
import os, subprocess, tempfile, wave
import numpy as np

OUT = os.path.join(os.path.dirname(__file__), "..", "Sounds")
RATE = 44100


def t(d): return np.arange(int(RATE * d)) / RATE


def env(n, a=0.005, r=0.08):
    e = np.ones(n)
    na, nr = max(1, min(n // 2, int(a * RATE))), max(1, min(n // 2, int(r * RATE)))
    e[:na] = np.linspace(0, 1, na)
    e[-nr:] *= np.linspace(1, 0, nr)
    return e


def beep(f, d, kind="square", vol=0.35, slide=0.0):
    x = t(d)
    freq = f * (1 + slide * x / d)
    ph = 2 * np.pi * np.cumsum(freq) / RATE
    if kind == "square":
        # soft square: a few odd harmonics, less harsh than a true square
        w = np.sin(ph) + np.sin(3 * ph) / 3 + np.sin(5 * ph) / 6
    elif kind == "tri":
        w = 2 / np.pi * np.arcsin(np.sin(ph))
    else:
        w = np.sin(ph)
    return w * env(len(x), r=min(0.06, d / 2)) * vol


def seq(notes, gap=0.0, **kw):
    parts = []
    for f, d in notes:
        parts.append(beep(f, d, **kw) if f else np.zeros(int(RATE * d)))
        if gap: parts.append(np.zeros(int(RATE * gap)))
    return np.concatenate(parts)


def noise(d, lo, hi, vol=0.3, a=0.01, r=0.2):
    n = int(RATE * d)
    x = np.random.default_rng(7).standard_normal(n)
    spec = np.fft.rfft(x)
    fr = np.fft.rfftfreq(n, 1 / RATE)
    spec[(fr < lo) | (fr > hi)] = 0
    y = np.fft.irfft(spec, n)
    y /= np.abs(y).max() + 1e-9
    return y * env(n, a, r) * vol


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts: out[:len(p)] += p
    return out


def blub(d=0.12, f0=300, f1=900, vol=0.4):
    x = t(d)
    freq = f0 + (f1 - f0) * (x / d) ** 0.6
    ph = 2 * np.pi * np.cumsum(freq) / RATE
    return np.sin(ph) * np.exp(-x * 18) * vol


def mrgl(d, f0, f1, gurgle=28, vol=0.32, syll=3):
    """A little murloc voice: a buzzy, gurgling vowel whose pitch slides from
    f0 to f1, chopped into syllables ("mrgl-gl-gl")."""
    x = t(d)
    freq = f0 + (f1 - f0) * (x / d) + 25 * np.sin(2 * np.pi * gurgle * x)
    ph = 2 * np.pi * np.cumsum(freq) / RATE
    # buzzy source: a handful of harmonics
    src = sum(np.sin(k * ph) / k ** 0.9 for k in range(1, 9))
    # vowel colour: formant-ish emphasis around 700 Hz and 1200 Hz
    form = 1 + 0.6 * np.sin(2 * np.pi * 700 * x) * 0  # (kept simple)
    syl = 0.55 + 0.45 * np.abs(np.sin(np.pi * syll * x / d))
    y = src * syl * form
    y /= np.abs(y).max() + 1e-9
    return y * env(len(x), a=0.02, r=0.08) * vol


SOUNDS = {
    # murloc voice
    "mrgl_happy": lambda: mrgl(0.42, 330, 520, syll=3),
    "mrgl_call": lambda: mix(mrgl(0.55, 420, 360, gurgle=34, syll=4), noise(0.55, 200, 1200, 0.05)),
    "mrgl_sad": lambda: mrgl(0.5, 380, 230, gurgle=18, syll=2, vol=0.28),
    "mrgl_wow": lambda: mrgl(0.35, 300, 640, gurgle=40, syll=2),
    "tap": lambda: beep(1760, 0.045, vol=0.22),
    "click": lambda: seq([(1320, 0.03), (880, 0.04)], vol=0.25),
    "open": lambda: seq([(988, 0.06), (1319, 0.06), (1976, 0.09)], vol=0.25),
    "nope": lambda: seq([(330, 0.09), (262, 0.16)], gap=0.02, vol=0.3),
    "good": lambda: seq([(1319, 0.06), (1760, 0.1)], vol=0.28),
    "happy": lambda: seq([(1047, 0.06), (1319, 0.06), (1568, 0.1)], vol=0.25, kind="tri"),
    "call": lambda: seq([(2093, 0.07), (0, 0.05), (2093, 0.07), (0, 0.05), (2093, 0.07)], vol=0.3),
    "chomp": lambda: mix(noise(0.07, 300, 2500, 0.35, r=0.05), beep(220, 0.06, vol=0.2)),
    "plop": lambda: mix(blub(0.16, 500, 180, 0.5), noise(0.08, 200, 900, 0.15)),
    "pop": lambda: blub(0.09, 400, 1400, 0.45),
    "wave": lambda: mix(noise(1.3, 150, 3000, 0.4, a=0.35, r=0.7), noise(1.3, 3000, 9000, 0.1, a=0.6, r=0.5)),
    "heal": lambda: seq([(784, 0.07), (988, 0.07), (1175, 0.07), (1568, 0.16)], vol=0.24, kind="sine"),
    "scold": lambda: seq([(587, 0.08), (440, 0.14)], vol=0.3),
    "buy": lambda: seq([(1568, 0.05), (2093, 0.12)], vol=0.25, kind="tri"),
    "start": lambda: seq([(784, 0.08), (0, 0.04), (784, 0.08), (0, 0.04), (1568, 0.16)], vol=0.25),
    "win": lambda: seq([(784, 0.09), (988, 0.09), (1175, 0.09), (1568, 0.25)], vol=0.27, kind="tri"),
    "lose": lambda: seq([(659, 0.12), (587, 0.12), (523, 0.12), (392, 0.3)], vol=0.25, kind="tri"),
    "hatch": lambda: mix(noise(0.15, 1500, 6000, 0.3, r=0.1),
                         np.concatenate([np.zeros(int(RATE * 0.15)), seq([(1047, 0.08), (1319, 0.08), (1568, 0.08), (2093, 0.22)], kind="tri", vol=0.27)])),
    "fanfare": lambda: seq([(523, 0.1), (659, 0.1), (784, 0.1), (1047, 0.18), (784, 0.08), (1047, 0.3)], vol=0.25, kind="tri"),
    "evolve": lambda: mix(beep(400, 1.2, kind="sine", vol=0.2, slide=2.5),
                          np.concatenate([np.zeros(int(RATE * 0.9)), seq([(1568, 0.08), (2093, 0.25)], kind="tri", vol=0.25)])),
    # Mrgl Song: three warbly murloc notes (C, E, G) with a little gurgle.
    "song1": lambda: mix(beep(523, 0.32, kind="sine", vol=0.3, slide=0.06), blub(0.08, 300, 700, 0.2)),
    "song2": lambda: mix(beep(659, 0.32, kind="sine", vol=0.3, slide=0.06), blub(0.08, 380, 880, 0.2)),
    "song3": lambda: mix(beep(784, 0.32, kind="sine", vol=0.3, slide=0.06), blub(0.08, 460, 1050, 0.2)),
    "farewell": lambda: seq([(784, 0.25), (659, 0.25), (523, 0.25), (392, 0.6)], vol=0.22, kind="sine"),
}


def write_ogg(name, y):
    y = np.clip(y, -1, 1)
    pcm = (y * 32767).astype(np.int16)
    with tempfile.TemporaryDirectory() as tmp:
        wav = os.path.join(tmp, "a.wav")
        with wave.open(wav, "wb") as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
            w.writeframes(pcm.tobytes())
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", wav, "-c:a", "libvorbis", "-q:a", "4",
                        os.path.join(OUT, name + ".ogg")], check=True)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name, fn in SOUNDS.items():
        write_ogg(name, fn())
    print(len(SOUNDS), "sounds")
