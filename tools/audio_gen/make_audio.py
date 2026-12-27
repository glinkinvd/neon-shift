#!/usr/bin/env python3
"""Generate office-themed music loops and SFX as 16-bit PCM mono WAV files.

Writes into <repo>/assets/audio/:
    office_calm.wav       24.0 s seamless loop, ~ -18 dBFS RMS
    office_action.wav     16.0 s seamless loop, ~ -14 dBFS RMS
    sfx_unlock.wav        0.45 s card-reader beep-beep + lock release
    sfx_monitor_pop.wav   0.35 s CRT implosion
    sfx_card.wav          0.50 s pickup chime
    sfx_floor.wav         0.60 s floor-change whoosh

Uses numpy when available, otherwise pure-python loops (array module).
Deterministic: all randomness uses fixed seeds.
Run:  python3 tools/audio_gen/make_audio.py
"""

import math
import os
import random
import sys
import wave
from array import array

try:
    import numpy as _np
except ImportError:
    _np = None

SR = 44100
TWO_PI = 2.0 * math.pi
XF = 0.5            # loop crossfade length in seconds
CALM_DUR = 24.0
ACTION_DUR = 16.0

# script lives at <repo>/tools/audio_gen/make_audio.py -> repo root is two levels up
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(ROOT, "assets", "audio")


# --------------------------------------------------------------------------
# tiny DSP core (works with or without numpy)
# --------------------------------------------------------------------------

class Sig:
    """Float sample buffer."""
    __slots__ = ("n", "d")

    def __init__(self, n):
        self.n = int(n)
        if _np is not None:
            self.d = _np.zeros(self.n, dtype=_np.float64)
        else:
            self.d = array("d", [0.0]) * self.n


def copy_sig(s):
    out = Sig(0)
    out.n = s.n
    out.d = s.d.copy() if _np is not None else array("d", s.d)
    return out


def sine(n, f0, f1=None, phase0=0.0):
    """Sine, constant or linearly swept frequency."""
    out = Sig(n)
    if _np is not None:
        t = _np.arange(n, dtype=_np.float64)
        if f1 is None or abs(f1 - f0) < 1e-12:
            out.d = _np.sin(phase0 + TWO_PI * f0 * t / SR)
        else:
            f = f0 + (f1 - f0) * t / n
            out.d = _np.sin(phase0 + TWO_PI * _np.cumsum(f) / SR)
    else:
        d = out.d
        sin = math.sin
        if f1 is None or abs(f1 - f0) < 1e-12:
            w = TWO_PI * f0 / SR
            ph = phase0
            for i in range(n):
                d[i] = sin(ph)
                ph += w
        else:
            w0 = TWO_PI * f0 / SR
            dw = TWO_PI * (f1 - f0) / SR / n
            ph = phase0
            for i in range(n):
                d[i] = sin(ph)
                ph += w0 + dw * i
    return out


def soft_square(n, f0, f1=None):
    """Square-ish wave: fundamental + 3rd + 5th harmonic."""
    s = sine(n, f0, f1)
    add_into(s, sine(n, f0 * 3.0, None if f1 is None else f1 * 3.0), 0.30)
    add_into(s, sine(n, f0 * 5.0, None if f1 is None else f1 * 5.0), 0.12)
    return s


def noise(n, seed):
    """Uniform white noise in [-1, 1), deterministic per seed."""
    out = Sig(n)
    if _np is not None:
        out.d = _np.random.RandomState(seed).uniform(-1.0, 1.0, n)
    else:
        rng = random.Random(seed)
        d = out.d
        uni = rng.uniform
        for i in range(n):
            d[i] = uni(-1.0, 1.0)
    return out


def lfo(n, f, lo, hi, phase0=0.0):
    """Slow sine drift mapped to [lo, hi]."""
    s = sine(n, f, phase0=phase0)
    k = (hi - lo) * 0.5
    c = (hi + lo) * 0.5
    if _np is None:
        d = s.d
        for i in range(n):
            d[i] = d[i] * k + c
    else:
        s.d = s.d * k + c
    return s


def mul(a, b):
    out = Sig(a.n)
    if _np is None:
        da, db, do_ = a.d, b.d, out.d
        for i in range(a.n):
            do_[i] = da[i] * db[i]
    else:
        out.d = a.d * b.d[:a.n]
    return out


def scaled(s, g):
    out = Sig(s.n)
    if _np is None:
        d, o = s.d, out.d
        for i in range(s.n):
            o[i] = d[i] * g
    else:
        out.d = s.d * g
    return out


def scale_inplace(s, g):
    if _np is None:
        d = s.d
        for i in range(s.n):
            d[i] *= g
    else:
        s.d *= g


def add_into(dst, src, gain=1.0, off=0):
    m = min(src.n, dst.n - off)
    if m <= 0:
        return dst
    if _np is None:
        dd, sd = dst.d, src.d
        for i in range(m):
            dd[off + i] += sd[i] * gain
    else:
        dst.d[off:off + m] += src.d[:m] * gain
    return dst


def place(dst, src, t_s, gain=1.0):
    off = int(round(t_s * SR))
    if off < 0 or off >= dst.n:
        return
    add_into(dst, src, gain, off)


def _loop_filter(s, per_sample_alpha):
    d = s.d if _np is None else s.d.tolist()
    y = 0.0
    for i in range(s.n):
        y += per_sample_alpha(i) * (d[i] - y)
        d[i] = y
    s.d = d if _np is None else _np.array(d, dtype=_np.float64)
    return s


def lowpass(s, fc):
    a = 1.0 - math.exp(-TWO_PI * fc / SR)
    return _loop_filter(s, lambda _i: a)


def lowpass_sweep(s, f0, f1):
    denom = max(1, s.n - 1)
    k = TWO_PI / SR

    def alpha(i):
        f = f0 + (f1 - f0) * i / denom
        return 1.0 - math.exp(-k * f)

    return _loop_filter(s, alpha)


def highpass(s, fc):
    lp = copy_sig(s)
    lowpass(lp, fc)
    if _np is None:
        d, l = s.d, lp.d
        for i in range(s.n):
            d[i] -= l[i]
    else:
        s.d = s.d - lp.d
    return s


def env_ar(n, atk, hold, rel):
    """Piecewise-linear envelope: linear attack, hold, linear release to 0."""
    hold = max(0.0, hold)
    e = Sig(n)
    rs = atk + hold
    if _np is not None:
        t = _np.arange(n, dtype=_np.float64) / SR
        e.d = _np.ones(n)
        if atk > 0:
            e.d = _np.minimum(e.d, t / atk)
        if rel > 0:
            e.d = _np.minimum(e.d, _np.clip((rs + rel - t) / rel, 0.0, 1.0))
    else:
        d = e.d
        for i in range(n):
            t = i / SR
            v = 1.0
            if atk > 0 and t < atk:
                v = t / atk
            if rel > 0:
                r = (rs + rel - t) / rel
                if r < v:
                    v = r
            if v < 0.0:
                v = 0.0
            d[i] = v
    return e


def env_full(n, atk, rel):
    """Flat envelope spanning the whole buffer with attack and release ramps."""
    dur = (n - 1) / SR
    if atk + rel > dur:
        atk = dur * 0.5
        rel = dur - atk
    return env_ar(n, atk, max(0.0, dur - atk - rel), rel)


def env_exp(n, atk, tau, rel=0.005):
    """Linear attack, exponential decay, hard safety fade over the last rel s."""
    e = Sig(n)
    if _np is not None:
        t = _np.arange(n, dtype=_np.float64) / SR
        g = _np.ones(n)
        if atk > 0:
            g = _np.minimum(t / atk, 1.0)
        e.d = g * _np.exp(-_np.maximum(t - atk, 0.0) / (SR * tau))
    else:
        d = e.d
        inv = 1.0 / (SR * tau)
        exp = math.exp
        for i in range(n):
            t = i / SR
            g = t / atk if (atk > 0 and t < atk) else 1.0
            x = t - atk
            d[i] = g * (exp(-x * inv) if x > 0.0 else 1.0)
    win = env_ar(n, 0.0, (n - 1) / SR - rel, rel)
    return mul(e, win)


def sig_peak(s):
    if _np is None:
        p = 0.0
        for v in s.d:
            av = -v if v < 0 else v
            if av > p:
                p = av
        return p
    return float(_np.max(_np.abs(s.d))) if s.n else 0.0


def sig_rms(s):
    if s.n == 0:
        return 0.0
    if _np is None:
        acc = 0.0
        for v in s.d:
            acc += v * v
        return math.sqrt(acc / s.n)
    return float(_np.sqrt(_np.mean(s.d * s.d)))


def _soft_knee_pass(s):
    """Gently compress peaks (tanh knee) to make headroom for RMS normalization."""
    p = sig_peak(s)
    if p <= 1e-9:
        return
    t0 = 0.55 * p
    cap = 0.85 * p
    d = s.d
    if _np is not None:
        a = _np.abs(d)
        over = a > t0
        if bool(_np.any(over)):
            y = d.copy()
            y[over] = _np.sign(d[over]) * (t0 + (cap - t0) * _np.tanh((a[over] - t0) / (cap - t0)))
            s.d = y
    else:
        tanh = math.tanh
        for i in range(s.n):
            v = d[i]
            av = -v if v < 0 else v
            if av > t0:
                av = t0 + (cap - t0) * tanh((av - t0) / (cap - t0))
                d[i] = av if v > 0 else -av


def normalize_rms(s, dbfs, peak_max=0.98):
    """Normalize to target RMS; soft-limit peaks first if they would clip."""
    target = 10.0 ** (dbfs / 20.0)
    for _ in range(10):
        p = sig_peak(s)
        r = sig_rms(s)
        if r <= 1e-9:
            return
        g = target / r
        if p * g <= peak_max:
            scale_inplace(s, g)
            return
        _soft_knee_pass(s)
    p = sig_peak(s)
    r = sig_rms(s)
    g = target / r if r > 1e-9 else 1.0
    if p > 1e-9 and p * g > peak_max:
        g = peak_max / p
    scale_inplace(s, g)


def normalize_peak(s, target):
    p = sig_peak(s)
    if p > 1e-9:
        scale_inplace(s, target / p)


def loopify(x, xf_s=XF):
    """Make a seamless loop, keeping exactly the first (x.n - xf) samples.

    The extra xf-second tail of material generated beyond the loop length is
    mixed into the head with a linear gain ramp, so the wrap
    out[n_out-1] -> out[0] is sample-adjacent in the source stream (no click).
    """
    xf = int(xf_s * SR)
    n_out = x.n - xf
    out = Sig(n_out)
    if _np is not None:
        g = _np.linspace(0.0, 1.0, num=xf, endpoint=False)
        out.d[:xf] = x.d[:xf] * g + x.d[n_out:n_out + xf] * (1.0 - g)
        out.d[xf:] = x.d[xf:n_out]
    else:
        xd, od = x.d, out.d
        for i in range(xf):
            g = i / xf
            od[i] = xd[i] * g + xd[n_out + i] * (1.0 - g)
        for i in range(xf, n_out):
            od[i] = xd[i]
    return out


def write_wav(path, s):
    if _np is not None:
        v = _np.clip(s.d, -1.0, 1.0)
        data = _np.round(v * 32767.0).astype("<i2").tobytes()
    else:
        b = array("h", bytes(2 * s.n))
        d = s.d
        for i in range(s.n):
            v = d[i]
            if v > 1.0:
                v = 1.0
            elif v < -1.0:
                v = -1.0
            b[i] = int(round(v * 32767.0))
        if sys.byteorder == "big":
            b.byteswap()
        data = b.tobytes()
    w = wave.open(path, "wb")
    try:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)
    finally:
        w.close()


# --------------------------------------------------------------------------
# music loops
# --------------------------------------------------------------------------

def gen_office_calm():
    """Dark night-office ambience: low drone, faint air, sparse distant blips."""
    nt = int((CALM_DUR + XF) * SR)
    m = Sig(nt)

    # very low soft drone: two detuned sine pairs with slow amplitude drift
    voices = (
        # f, detuned partner, amp, drift rate, drift lo..hi, drift phase
        (55.0, 55.4, 0.115, 0.041, 0.70, 1.00, 0.0),
        (82.5, 83.1, 0.075, 0.027, 0.62, 1.00, 2.2),
    )
    for f, fd, amp, lf, lo, hi, ph in voices:
        v = sine(nt, f)
        add_into(v, sine(nt, fd))
        v = mul(v, lfo(nt, lf, lo, hi, ph))
        scale_inplace(v, amp)
        add_into(m, v)

    # faint airy filtered noise bed (slow-breathing HVAC rumble + soft hiss)
    bed = noise(nt, 1234567)
    lowpass(bed, 420.0)
    bed = mul(bed, lfo(nt, 0.017, 0.55, 1.00, 1.1))
    scale_inplace(bed, 0.055)
    add_into(m, bed)

    air = noise(nt, 7654321)
    highpass(air, 1400.0)
    lowpass(air, 6500.0)
    air = mul(air, lfo(nt, 0.023, 0.50, 1.00, 4.0))
    scale_inplace(air, 0.014)
    add_into(m, air)

    # sparse distant blips: soft high sine pings, A minor pentatonic
    rng = random.Random(20260101)
    pent = (880.00, 1046.50, 1174.66, 1318.51, 1567.98)  # A5 C6 D6 E6 G6
    t = 1.6
    while t < CALM_DUR + XF - 1.0:
        f = pent[rng.randrange(len(pent))]
        amp = rng.uniform(0.028, 0.050)
        dur = rng.uniform(0.45, 0.80)
        n = int(dur * SR)
        p = sine(n, f)
        add_into(p, sine(n, f * 2.0), 0.18)      # faint glassy octave
        p = mul(p, env_exp(n, 0.005, 0.20, 0.030))
        lowpass(p, 3600.0)                        # distant
        scale_inplace(p, amp)
        place(m, p, t, 1.0)
        place(m, p, t + 0.19, 0.32)               # soft echo -> sense of space
        t += rng.uniform(2.4, 5.2)
    return m


def gen_office_action():
    """Tense combat pulse at 132 BPM: sub pluck bass, hats, dark arp, stabs."""
    nt = int((ACTION_DUR + XF) * SR)
    m = Sig(nt)
    step = 60.0 / 132.0 / 2.0  # eighth note at 132 BPM

    bass_bars = (
        (55.00, 55.00, 55.00, 55.00, 55.00, 55.00, 65.41, 55.00),
        (55.00, 55.00, 55.00, 55.00, 55.00, 55.00, 55.00, 65.41),
        (55.00, 55.00, 55.00, 49.00, 55.00, 55.00, 55.00, 55.00),
        (55.00, 55.00, 65.41, 55.00, 55.00, 49.00, 55.00, 55.00),
    )
    arp_bars = (
        (220.00, 261.63, 329.63, 220.00, 261.63, 329.63, 392.00, 329.63),
        (220.00, 261.63, 329.63, 440.00, 392.00, 329.63, 261.63, 246.94),
    )

    k = 0
    while k * step <= ACTION_DUR + XF - 0.05:
        t = k * step
        bar = k // 8
        pos = k % 8

        # sub bass pluck on every eighth (A1 root, touches of C2/G1)
        f = bass_bars[bar % 4][pos]
        ln = int(0.24 * SR)
        b = sine(ln, f)
        add_into(b, sine(ln, f * 2.0), 0.15)
        b = mul(b, env_exp(ln, 0.003, 0.110, 0.012))
        scale_inplace(b, 0.50 if pos in (0, 4) else 0.38)
        place(m, b, t)

        # closed-hat tick on every eighth (dark, band-limited noise burst)
        ln = int(0.05 * SR)
        h = noise(ln, 41000 + k)
        highpass(h, 5200.0)
        lowpass(h, 9000.0)
        h = mul(h, env_exp(ln, 0.003, 0.011, 0.005))
        scale_inplace(h, 0.075 if pos % 2 else 0.050)
        place(m, h, t)

        # quiet dark minor arpeggio, square-ish
        f = arp_bars[bar % 2][pos]
        ln = int(0.20 * SR)
        a = soft_square(ln, f)
        lowpass(a, 2400.0)
        a = mul(a, env_exp(ln, 0.004, 0.10, 0.02))
        scale_inplace(a, 0.050)
        place(m, a, t)

        # occasional accent stab (A minor triad) on bars 1/3/5/7
        if pos == 0 and bar in (1, 3, 5, 7):
            for cf in (220.00, 261.63, 329.63):
                ln = int(0.30 * SR)
                s = soft_square(ln, cf)
                lowpass(s, 1700.0)
                s = mul(s, env_exp(ln, 0.003, 0.060, 0.03))
                place(m, s, t, 0.085)
        k += 1
    return m


# --------------------------------------------------------------------------
# SFX one-shots
# --------------------------------------------------------------------------

def gen_sfx_unlock():
    """Card reader: two square beeps, then a chunky low lock release."""
    m = Sig(int(0.45 * SR))
    for t0 in (0.020, 0.115):
        ln = int(0.070 * SR)
        b = soft_square(ln, 1200.0)
        b = mul(b, env_full(ln, 0.003, 0.010))
        place(m, b, t0, 0.30)
    ln = int(0.19 * SR)
    th = sine(ln, 130.0, 92.0)
    th = mul(th, env_exp(ln, 0.002, 0.045, 0.020))
    place(m, th, 0.26, 0.42)
    ln2 = int(0.016 * SR)
    tick = noise(ln2, 60601)
    lowpass(tick, 1100.0)
    tick = mul(tick, env_exp(ln2, 0.002, 0.006, 0.004))
    place(m, tick, 0.262, 0.25)
    return m


def gen_sfx_monitor_pop():
    """CRT implosion: descending sweep + initial noise burst, glassy edge."""
    m = Sig(int(0.35 * SR))
    ln = int(0.26 * SR)
    sw = sine(ln, 900.0, 120.0)
    add_into(sw, sine(ln, 1800.0, 240.0), 0.12)
    sw = mul(sw, env_exp(ln, 0.003, 0.085, 0.015))
    place(m, sw, 0.0, 0.42)
    ln2 = int(0.030 * SR)
    bu = noise(ln2, 31337)
    lowpass(bu, 2600.0)
    bu = mul(bu, env_exp(ln2, 0.003, 0.008, 0.005))
    place(m, bu, 0.0, 0.22)
    ln3 = int(0.09 * SR)
    sp = sine(ln3, 2300.0)
    sp = mul(sp, env_exp(ln3, 0.003, 0.020, 0.010))
    place(m, sp, 0.012, 0.06)
    return m


def gen_sfx_card():
    """Bright pickup chime: rising E5 -> A5 sine tones with shimmer."""
    m = Sig(int(0.50 * SR))

    def chime(f, t0, dur, amp, tau):
        ln = int(dur * SR)
        c = sine(ln, f)
        add_into(c, sine(ln, f * 1.004), 0.30)   # detune shimmer
        add_into(c, sine(ln, f * 2.0), 0.12)
        add_into(c, sine(ln, f * 3.0), 0.045)
        c = mul(c, env_exp(ln, 0.004, tau, 0.012))
        place(m, c, t0, amp)

    chime(659.26, 0.020, 0.18, 0.30, 0.060)  # E5
    chime(880.00, 0.130, 0.32, 0.34, 0.110)  # A5
    ln = int(0.10 * SR)
    sp = sine(ln, 1760.0)
    sp = mul(sp, env_exp(ln, 0.004, 0.030, 0.010))
    place(m, sp, 0.135, 0.05)                 # A6 sparkle
    return m


def gen_sfx_floor():
    """Soft whoosh: noise through a rising filter, rising low sine beneath."""
    m = Sig(int(0.60 * SR))
    ln = int(0.58 * SR)
    w = noise(ln, 246810)
    lowpass_sweep(w, 250.0, 2400.0)
    w = mul(w, env_full(ln, 0.22, 0.20))
    place(m, w, 0.0, 0.55)
    r = sine(ln, 75.0, 165.0)
    r = mul(r, env_full(ln, 0.18, 0.18))
    place(m, r, 0.0, 0.16)
    return m


# --------------------------------------------------------------------------
# driver
# --------------------------------------------------------------------------

def verify(paths):
    n_ok = 0
    for p in paths:
        with wave.open(p, "rb") as w:
            ch = w.getnchannels()
            sw = w.getsampwidth()
            fr = w.getframerate()
            nf = w.getnframes()
        if not (ch == 1 and sw == 2 and fr == SR and nf > 0):
            raise SystemExit("VERIFY FAILED: %s" % p)
        print("%s rate=%d mono seconds=%.1f OK" % (os.path.basename(p), fr, nf / fr))
        n_ok += 1
    print("AUDIO OK n=%d" % n_ok)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    jobs = [
        ("office_calm.wav", lambda: loopify(gen_office_calm(), XF), ("rms", -18.0)),
        ("office_action.wav", lambda: loopify(gen_office_action(), XF), ("rms", -14.0)),
        ("sfx_unlock.wav", gen_sfx_unlock, ("peak", 0.48)),
        ("sfx_monitor_pop.wav", gen_sfx_monitor_pop, ("peak", 0.45)),
        ("sfx_card.wav", gen_sfx_card, ("peak", 0.45)),
        ("sfx_floor.wav", gen_sfx_floor, ("peak", 0.40)),
    ]
    paths = []
    for name, gen, norm in jobs:
        s = gen()
        if norm[0] == "rms":
            normalize_rms(s, norm[1], peak_max=0.98)
        else:
            normalize_peak(s, norm[1])
        p = os.path.join(OUT_DIR, name)
        write_wav(p, s)
        r = sig_rms(s)
        print("wrote %-22s rms=%6.1f dBFS peak=%.3f" % (
            name, 20.0 * math.log10(max(r, 1e-12)), sig_peak(s)))
        paths.append(p)
    verify(paths)


if __name__ == "__main__":
    main()
