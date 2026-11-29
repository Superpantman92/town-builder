"""Procedural SFX for Lumbria. Everything here is synthesised from scratch (no samples)."""
import numpy as np, soundfile as sf, subprocess, os, sys
from scipy import signal
SR = 44100
OUT = sys.argv[1]
rng = np.random.default_rng(1234)

def t_(d): return np.arange(int(d * SR)) / SR
def env_exp(d, tau, attack=0.002):
    t = t_(d); e = np.exp(-t / tau)
    a = int(attack * SR)
    if a > 0: e[:a] *= np.linspace(0, 1, a)
    return e
def noise(d): return rng.standard_normal(int(d * SR))
def bp(x, lo, hi, order=2): return signal.sosfilt(signal.butter(order, [lo, hi], "bandpass", fs=SR, output="sos"), x)
def lp(x, f, order=2): return signal.sosfilt(signal.butter(order, f, "lowpass", fs=SR, output="sos"), x)
def hp(x, f, order=2): return signal.sosfilt(signal.butter(order, f, "highpass", fs=SR, output="sos"), x)
def mix(*parts):
    n = max(len(p) for p in parts); out = np.zeros(n)
    for p in parts: out[: len(p)] += p
    return out
def place(x, at, total):
    out = np.zeros(int(total * SR)); s = int(at * SR); n = min(len(x), len(out) - s); out[s:s + n] += x[:n]; return out
def modal(d, freqs, amps, taus):
    t = t_(d); return sum(a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-t / tau) for f, a, tau in zip(freqs, amps, taus))
def reverb(x, size=0.35, wet=0.18, damp=4000):
    ir = noise(size) * np.exp(-t_(size) / (size / 5)); ir = lp(ir, damp); ir /= np.sqrt(np.sum(ir ** 2))
    x = np.concatenate([x, np.zeros(int(size * SR))])
    return x + wet * signal.fftconvolve(x, ir)[: len(x)]
def save(name, x, peak_db=-3.0, tail=0.05, fade=True):
    x = np.concatenate([x, np.zeros(int(tail * SR))])
    if fade:
        f = int(min(0.35, 0.4 * len(x) / SR) * SR); x[-f:] *= np.cos(np.linspace(0, np.pi / 2, f)) ** 2
    else:
        f = int(0.004 * SR); x[-f:] *= np.linspace(1, 0, f)
    x = x / (np.max(np.abs(x)) + 1e-9) * 10 ** (peak_db / 20)
    wav = f"{OUT}/{name}.wav"; sf.write(wav, x.astype(np.float32), SR)
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", wav, "-c:a", "libvorbis", "-q:a", "5", f"{OUT}/{name}.ogg"], check=True)
    os.remove(wav)

# ---------- UI ----------
def wood_knock(pitch=1.0, d=0.18):
    body = modal(d, np.array([420, 1180, 2350]) * pitch, [1, 0.45, 0.2], [0.03, 0.015, 0.008])
    click = bp(noise(d), 1500 * pitch, 6000) * env_exp(d, 0.004)
    return body + 0.35 * click

def ui_select():
    return reverb(wood_knock(1.25, 0.12), 0.2, 0.08)

def ui_confirm():
    knock = wood_knock(1.0, 0.2)
    def chime(f, d=1.0):
        return modal(d, [f, f * 2.0, f * 3.01, f * 4.2], [1, 0.35, 0.15, 0.06], [0.28, 0.16, 0.09, 0.05])
    c = place(0.45 * chime(784), 0.035, 1.15) + place(0.5 * chime(1175), 0.11, 1.15)  # G5 then D6
    return reverb(mix(knock, c), 0.35, 0.15)

def ui_deny():
    thud = lambda: lp(modal(0.3, [140, 230, 410], [1, 0.5, 0.2], [0.05, 0.03, 0.015]) + 0.3 * lp(noise(0.3), 600) * env_exp(0.3, 0.02), 1200)
    return reverb(place(thud(), 0, 0.45) + place(0.8 * thud(), 0.12, 0.45), 0.2, 0.08)

def ui_build_place():
    total = 0.75; out = np.zeros(int(total * SR))
    for i, (at, p) in enumerate([(0.0, 0.85), (0.22, 0.9), (0.44, 0.82)]):
        hammer = modal(0.25, np.array([900, 2600, 5200]) * p, [0.5, 0.35, 0.2], [0.02, 0.01, 0.006])
        timber = wood_knock(0.6 * p, 0.25)
        out += place(timber + 0.6 * hammer, at, total)
    return reverb(out, 0.4, 0.15)

def ui_upgrade_complete():
    notes = [523.25, 659.25, 783.99, 1046.5]  # C E G C
    total = 2.0; out = np.zeros(int(total * SR))
    for i, f in enumerate(notes):
        bell = modal(1.6, [f, f * 2.0, f * 2.76, f * 5.4], [1, 0.5, 0.3, 0.1], [0.5, 0.3, 0.2, 0.08])
        out += place(0.8 * bell, i * 0.09, total)
    return reverb(out, 0.6, 0.25)

def ui_coins():
    total = 0.7; out = np.zeros(int(total * SR))
    for i in range(7):
        f = rng.uniform(2600, 4200)
        clink = modal(0.25, [f, f * 1.48, f * 2.3], [1, 0.6, 0.3], [0.06, 0.04, 0.02])
        out += place(clink * rng.uniform(0.4, 1.0), 0.02 + i * rng.uniform(0.04, 0.09), total)
    return reverb(out, 0.25, 0.1)

# ---------- Battle ----------
def sword_clash(seed):
    r = np.random.default_rng(seed); d = 1.4
    base = r.uniform(1400, 2200)
    ring = modal(d, base * np.array([1, 1.53, 2.27, 3.1, 4.6]), [1, 0.7, 0.5, 0.3, 0.2], [0.25, 0.18, 0.12, 0.08, 0.05])
    scrape = hp(noise(d), 3000) * env_exp(d, 0.03)
    hit = bp(noise(d), 800, 5000) * env_exp(d, 0.006)
    return reverb(ring * 0.6 + scrape * 0.25 + hit * 0.8, 0.3, 0.12)

def arrow_whoosh(seed):
    r = np.random.default_rng(seed); d = 0.45; t = t_(d)
    n = noise(d); sweep = np.exp(-((t - 0.22) / 0.09) ** 2)
    centre = 900 + 2200 * t / d
    out = np.zeros_like(n)
    for i in range(0, len(n), 512):  # time-varying bandpass by blocks
        seg = n[i:i + 1024]; c = centre[min(i, len(centre) - 1)] * r.uniform(0.9, 1.1)
        out[i:i + len(seg)] += bp(seg, c * 0.6, c * 1.6)[: len(out) - i] * np.hanning(len(seg))[: len(out) - i] * 0.5
    return out * sweep

def arrow_hit(seed):
    r = np.random.default_rng(seed); d = 0.5
    thunk = lp(modal(d, [r.uniform(180, 260), 520, 900], [1, 0.4, 0.2], [0.04, 0.02, 0.01]), 2000)
    twang = modal(d, [r.uniform(320, 420)], [0.25], [0.12]) * (1 + 0.3 * np.sin(2 * np.pi * 22 * t_(d)))
    crack = bp(noise(d), 1000, 5000) * env_exp(d, 0.005)
    return thunk + twang + 0.4 * crack

def melee_thud(seed):
    r = np.random.default_rng(seed); d = 0.5
    body = lp(noise(d), r.uniform(500, 800)) * env_exp(d, 0.04)
    low = modal(d, [r.uniform(70, 110)], [1.2], [0.08])
    cloth = bp(noise(d), 1500, 4000) * env_exp(d, 0.015) * 0.3
    return reverb(body + low + cloth, 0.25, 0.1)

def war_horn():
    d = 2.2; t = t_(d); f0 = 146.8  # D3
    vib = 1 + 0.004 * np.sin(2 * np.pi * 5.2 * t)
    bend = np.minimum(1.0, 0.94 + 0.06 * t / 0.25)
    ph = 2 * np.pi * np.cumsum(f0 * vib * bend) / SR
    tone = sum((1 / k ** 1.1) * np.sin(k * ph) for k in range(1, 12))
    breath = bp(noise(d), 400, 2500) * 0.05
    e = np.minimum(1, t / 0.18) * np.minimum(1, np.maximum(0, (d - t) / 0.6))
    x = lp((tone + breath) * e, 2400)
    return reverb(x, 1.2, 0.35, 3000)

# ---------- Destruction ----------
def building_collapse(seed=7):
    r = np.random.default_rng(seed); d = 3.2; t = t_(d)
    rumble = lp(noise(d), 160, 4) * np.exp(-t / 0.9) * np.minimum(1, t / 0.05) * 3
    crack = place(hp(noise(0.25), 800) * env_exp(0.25, 0.03), 0.0, d) * 0.8
    debris = np.zeros_like(t)
    for _ in range(70):
        at = abs(r.normal(0.5, 0.45)); s = r.uniform(0.3, 1.0) * np.exp(-at / 1.2)
        f = r.uniform(300, 2500)
        chunk = bp(noise(0.12), f * 0.7, f * 1.4) * env_exp(0.12, r.uniform(0.01, 0.04))
        debris += place(chunk * s, at, d)
    timber = place(modal(0.8, [95, 210, 330], [1, 0.6, 0.3], [0.25, 0.15, 0.08]), 0.15, d)
    return reverb(rumble + crack + debris * 0.7 + timber * 0.6, 0.9, 0.3, 2500)

def wall_breach():
    d = 2.4; t = t_(d)
    boom = lp(noise(d), 120, 4) * np.exp(-t / 0.5) * 4
    crack = hp(noise(d), 1200) * env_exp(d, 0.05) * 0.8
    stones = np.zeros_like(t)
    for _ in range(40):
        at = rng.uniform(0.05, 1.0); f = rng.uniform(500, 2200)
        stones += place(bp(noise(0.08), f * 0.8, f * 1.3) * env_exp(0.08, 0.015) * rng.uniform(0.3, 1), at, d)
    return reverb(boom + crack + stones * 0.6, 1.0, 0.3, 2500)

def fire_loop():
    d = 6.0
    roar = lp(noise(d), 500) * (0.6 + 0.4 * lp(np.abs(noise(d)), 3))
    crackles = np.zeros(int(d * SR))
    for _ in range(140):
        at = rng.uniform(0, d - 0.05)
        crackles += place(bp(noise(0.02), 1500, 6000) * env_exp(0.02, 0.003) * rng.uniform(0.15, 0.7), at, d)
    x = roar * 0.6 + crackles * 0.35
    k = int(0.5 * SR); xf = np.linspace(0, 1, k)   # loopable: crossfade end into start
    x[:k] = x[:k] * xf + x[-k:] * (1 - xf)
    return x[:-k]

jobs = {
    "ui_select": ui_select, "ui_confirm": ui_confirm, "ui_deny": ui_deny, "ui_build_place": ui_build_place,
    "ui_upgrade_complete": ui_upgrade_complete, "ui_coins": ui_coins, "war_horn": war_horn,
    "building_collapse": building_collapse, "wall_breach": wall_breach,
}
for name, fn in jobs.items():
    save(name, fn(), -3.0 if "ui_" not in name else -6.0)
for i in range(3):
    save(f"sword_clash_{i+1}", sword_clash(10 + i), -4.0)
    save(f"arrow_whoosh_{i+1}", arrow_whoosh(20 + i), -8.0)
    save(f"arrow_hit_{i+1}", arrow_hit(30 + i), -5.0)
    save(f"melee_thud_{i+1}", melee_thud(40 + i), -4.0)
save("fire_loop", fire_loop(), -9.0, tail=0.0, fade=False)
print("done", len(os.listdir(OUT)))
