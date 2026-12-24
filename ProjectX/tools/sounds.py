# Synthesizes every sound effect into Sounds/*.ogg. Needs numpy and ffmpeg.
import os, subprocess, tempfile, wave, sys
import numpy as np
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Sounds")
R = 44100
rng = np.random.default_rng(5)


def T(d): return np.arange(int(R * d)) / R
def pad(x, at): return np.concatenate([np.zeros(int(R * at)), x])


def mix(*p):
    o = np.zeros(max(map(len, p)))
    for x in p: o[:len(x)] += x
    return o


def noise(d, lo, hi, decay=8, attack=.004):
    x = T(d)
    s = np.fft.rfft(rng.standard_normal(len(x)))
    f = np.fft.rfftfreq(len(x), 1 / R)
    s *= np.exp(-((np.log(f + 1) - np.log((lo * hi) ** .5)) / np.log((hi / lo) ** .5)) ** 2)
    y = np.fft.irfft(s, len(x))
    return y / np.abs(y).max() * np.exp(-x * decay) * np.minimum(1, x / attack)


def bell(f, d=1.2, decay=4, parts=((1, 1), (2.01, .5), (2.76, .35), (5.4, .15))):
    x = T(d)
    return sum(a * np.sin(2 * np.pi * f * k * x) * np.exp(-x * decay * k ** .6) for k, a in parts) * np.minimum(1, x / .003) / 2


def sweep(f0, f1, d, decay=6):
    x = T(d)
    f = f0 * (f1 / f0) ** (x / d)
    return np.sin(2 * np.pi * np.cumsum(f) / R) * np.exp(-x * decay) * np.minimum(1, x / .004)


def notes(seq, step, d=.9, decay=4): return mix(*[pad(bell(f, d, decay), i * step) for i, f in enumerate(seq)])


def swish(d, lo, hi):
    x = T(d)
    return noise(d, lo, hi, 0) * np.sin(np.pi * x / d) ** 2


SOUNDS = {
    "click": lambda: mix(bell(1250, .09, 40) * .5, noise(.03, 2000, 6000, 90) * .2),
    "open": lambda: mix(notes([392, 523, 784], .09) * .5, swish(.5, 400, 3000) * .15),
    "pick": lambda: notes([659, 880, 1319], .07) * .55,
    "swing": lambda: swish(.24, 500, 4000) * .5,
    "bow": lambda: mix(sweep(260, 150, .22, 16) * .6, noise(.04, 1500, 6000, 70) * .35, pad(swish(.2, 1200, 6000) * .4, .02)),
    "cast": lambda: mix(swish(.4, 800, 5000) * .2, notes([523, 784], .06, .6, 7) * .4),
    "hit": lambda: mix(sweep(190, 60, .22, 14) * .9, noise(.14, 500, 4000, 28) * .55),
    "hurt": lambda: mix(sweep(140, 45, .3, 11), noise(.2, 200, 1500, 18) * .6),
    "block": lambda: mix(bell(420, .5, 11, ((1, 1), (1.52, .7), (2.7, .5), (4.1, .3))) * .7, noise(.05, 1500, 6000, 60) * .3),
    "ward": lambda: mix(notes([440, 660], .05, .7, 6) * .4, swish(.4, 1500, 6000) * .12),
    "tick": lambda: mix(*[pad(bell(1900 if i % 2 else 1500, .06, 60) * .45, i * .11) for i in range(3)]),
    "boom": lambda: mix(sweep(120, 30, .7, 6), noise(.6, 60, 900, 7) * .9, noise(.2, 800, 6000, 20) * .4),
    "delay": lambda: mix(sweep(900, 300, .35, 6) * .35, pad(bell(1500, .1, 40) * .3, .1)),
    "break": lambda: mix(noise(.35, 2500, 9000, 12) * .5, *[pad(bell(f, .6, 9) * .3, i * .035) for i, f in enumerate([2093, 1568, 2637, 1760, 3136])], sweep(220, 80, .25, 12) * .6),
    "spell": lambda: mix(sweep(160, 420, .45, 3) * .4, swish(.5, 200, 2200) * .5),
    "slain": lambda: mix(sweep(300, 50, .8, 4) * .5, swish(.8, 300, 2500) * .35),
    "rage": lambda: mix(sweep(70, 40, 1.6, 1.8), noise(1.5, 50, 500, 2, .3) * .6, pad(bell(196, 1.4, 2.5) * .5, .1)),
    "win": lambda: notes([392, 494, 587, 784, 988], .13, 1.4, 2.6) * .45,
    "lose": lambda: notes([294, 277, 220, 147], .28, 1.4, 2.4) * .5,
}
os.makedirs(OUT, exist_ok=True)
for name, fn in SOUNDS.items():
    if sys.argv[1:] and name not in sys.argv[1:]: continue
    y = fn()
    n = min(len(y), int(R * .02)); y[-n:] *= np.linspace(1, 0, n)
    y = np.tanh(y * 1.1) * .7
    with tempfile.TemporaryDirectory() as tmp:
        p = os.path.join(tmp, "a.wav")
        with wave.open(p, "wb") as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((y * 32767).astype(np.int16).tobytes())
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", p, "-c:a", "libvorbis", "-q:a", "4", os.path.join(OUT, name + ".ogg")], check=True)
print(len(SOUNDS), "sounds")
