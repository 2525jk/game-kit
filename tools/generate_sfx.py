"""Generates the game's sound effects into assets/audio/sfx/.

Run from the project root:  python tools/generate_sfx.py   (SFX_OUT=DIR writes elsewhere)
Pure standard library: soft oscillators, pink noise, envelopes and one-pole filters,
written out as 16-bit mono WAV files. Fixed seed, so output is repeatable.

The sound is kept soft and close, for quiet rooms: every recipe below goes through the
same few rules, so change the rules here, not each recipe.
- Pitch: tone() and glitch_cascade() pull high notes down (lower()) and lean every note
  toward the voices' key, A C D E G (in_key()).
- Timbre: square() and saw() are a few rounded harmonics, none above BRIGHT.
- Noise: static() is pink (a soft shh, not a hiss); every noise source uses it.
- save() lays a breath of static and crackle under each sound (textured()), rolls the
  top off (mellow(), CUTOFF) and fades the ends.
"""
import math
import os
import random
import struct
import wave
import zlib
from pathlib import Path

RATE = 22050
OUT = Path(os.environ.get("SFX_OUT") or "out/sfx")
OUT.mkdir(parents=True, exist_ok=True)
## Notes above KNEE are pulled down toward it (lower()), harmonics stop at BRIGHT, and
## save() rolls everything off above CUTOFF (two gentle poles).
KNEE = 600.0
SQUASH = 0.45
BRIGHT = 2600.0
CUTOFF = 4200.0
## The key every pitched sound leans toward: A C D E G (semitones above A), the voices' own.
KEY = (0, 3, 5, 7, 10, 12)
## How much static rides under each sound, against its own level (save()'s `air`): about
## 18 dB under a plain tone. The ambience loops take LOOP_AIR of it, as they never stop.
AIR = 0.18
LOOP_AIR = 0.4
_pink = [0.0, 0.0, 0.0]


class _Rng(random.Random):
    """Reseeding also clears the pink noise's memory, so a batch run alone matches a full run."""

    def seed(self, *args, **kwargs) -> None:
        super().seed(*args, **kwargs)
        _pink[:] = [0.0, 0.0, 0.0]


rng = _Rng(42)


def _pink_step(state: list, white: float) -> float:
    state[0] = 0.99765 * state[0] + white * 0.0990460
    state[1] = 0.96300 * state[1] + white * 0.2965164
    state[2] = 0.57000 * state[2] + white * 1.0526913
    return (state[0] + state[1] + state[2] + white * 0.1848) * 0.3


def static() -> float:
    """One sample of pink noise: as much weight low as high, a soft shh."""
    return _pink_step(_pink, rng.uniform(-1.0, 1.0))


def lower(freq: float) -> float:
    """Pulls a high note down toward KNEE: higher still sounds higher, but nothing shrills."""
    return freq if freq <= KNEE else KNEE * (freq / KNEE) ** SQUASH


def in_key(freq: float, pull: float = 0.8) -> float:
    """Leans a note toward the nearest of KEY (pull 1 lands on it; less keeps some of a
    detune, so two notes set a hair apart still beat, slowly)."""
    within = (12.0 * math.log2(freq / 55.0)) % 12.0
    nearest = min(KEY, key=lambda k: abs(k - within))
    return freq * 2.0 ** ((nearest - within) * pull / 12.0)


def square(phase: float, harmonics: int = 3) -> float:
    """A hollow, rounded tone: a few odd harmonics, falling away fast."""
    turn = 2.0 * math.pi * phase
    return sum(math.sin(turn * n) / n ** 1.5 for n in range(1, 2 * harmonics, 2)) * 0.9


def saw(phase: float, harmonics: int = 5) -> float:
    """A warm, reedy tone: the first few harmonics."""
    turn = 2.0 * math.pi * phase
    return sum(math.sin(turn * n) / n ** 1.3 for n in range(1, harmonics + 1)) * 0.6


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def env(t: float, length: float, attack: float = 0.005, curve: float = 2.0) -> float:
    """Fast attack, then a curved decay to silence at `length`."""
    if t < attack:
        return t / attack
    return max(0.0, 1.0 - (t - attack) / max(length - attack, 1e-6)) ** curve


def lowpass(samples: list, amount: float) -> list:
    """amount 0..1: higher = darker."""
    out, prev = [], 0.0
    for s in samples:
        prev = prev + (s - prev) * (1.0 - amount)
        out.append(prev)
    return out


def bitcrush(samples: list, bits: int) -> list:
    """Grit: coarse steps, two bits finer than asked and smoothed, so it's grain, not fizz."""
    steps = 2 ** (bits + 2)
    return lowpass([round(s * steps) / steps for s in samples], 0.35)


def render(length: float, fn) -> list:
    return [fn(i / RATE) for i in range(int(length * RATE))]


def tone(length: float, f0: float, f1: float, wave_fn=square, curve: float = 2.0, vibrato: float = 0.0) -> list:
    phase, out = 0.0, []
    start = in_key(lower(f0))
    f0, f1 = start, lower(f1) * start / lower(f0)
    soft = wave_fn is square or wave_fn is saw
    for i in range(int(length * RATE)):
        t = i / RATE
        freq = lerp(f0, f1, t / length) * (1.0 + vibrato * math.sin(t * 40.0))
        phase += freq / RATE
        if soft:                                                      # no harmonic above BRIGHT
            room = max(1, int(BRIGHT / freq))
            value = square(phase, min(3, (room + 1) // 2)) if wave_fn is square else saw(phase, min(5, room))
        else:
            value = wave_fn(phase)
        out.append(value * env(t, length, curve=curve))
    return out


def noise(length: float, curve: float = 2.0) -> list:
    return render(length, lambda t: static() * env(t, length, curve=curve))


def mix(*tracks, volumes=None) -> list:
    volumes = volumes or [1.0] * len(tracks)
    n = max(len(t) for t in tracks)
    return [sum(t[i] * v for t, v in zip(tracks, volumes) if i < len(t)) for i in range(n)]


def concat(*parts) -> list:
    out = []
    for p in parts:
        out.extend(p)
    return out


def silence(length: float) -> list:
    return [0.0] * int(length * RATE)


def textured(name: str, samples: list, air: float) -> list:
    """A breath of static and a little crackle under a sound, riding its own level (so
    silence stays silent). Its noise is seeded by the sound's name."""
    local = random.Random(zlib.crc32(name.encode()))
    state = [0.0, 0.0, 0.0]
    release = math.exp(-1.0 / (0.03 * RATE))
    follow, tick, out = 0.0, 0.0, []
    for s in samples:
        follow = max(abs(s), follow * release)
        if local.random() < 24.0 / RATE:
            tick = local.uniform(-2.5, 2.5)
        out.append(s + follow * air * (_pink_step(state, local.uniform(-1.0, 1.0)) + tick))
        tick *= 0.55
    return out


def mellow(samples: list, loop: bool) -> list:
    """The master filter: the top rolled off above CUTOFF, nothing under 30 Hz. A loop's
    filter is warmed up on its own end, so the join stays clean."""
    a = 1.0 - math.exp(-2.0 * math.pi * CUTOFF / RATE)
    b = 1.0 - math.exp(-2.0 * math.pi * 30.0 / RATE)
    one, two, low, out = 0.0, 0.0, 0.0, []
    lead = samples[-4096:] if loop else []
    for i, s in enumerate(lead + samples):
        one += (s - one) * a
        two += (one - two) * a
        low += (two - low) * b
        if i >= len(lead):
            out.append(two - low)
    return out


def save(name: str, samples: list, gain: float = 0.6, air: float = AIR) -> None:
    loop = name.startswith("amb_")
    samples = mellow(textured(name, samples, air * (LOOP_AIR if loop else 1.0)), loop)
    if not loop:                                                      # no click at either end
        n, rise, fall = len(samples), int(0.002 * RATE), int(0.006 * RATE)
        samples = [s * min(1.0, i / rise, (n - 1 - i) / fall) for i, s in enumerate(samples)]
    peak = max(abs(s) for s in samples) or 1.0
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(s / peak * gain * 32767)) for s in samples))
    print("wrote", f"{name}.wav", f"{len(samples) / RATE:.2f}s")


def sweep_noise(length: float, dark_start: float, dark_end: float) -> list:
    """Noise whose brightness sweeps over time (a whoosh)."""
    out, prev = [], 0.0
    for i in range(int(length * RATE)):
        t = i / RATE
        amount = lerp(dark_start, dark_end, t / length)
        prev = prev + (static() - prev) * (1.0 - amount)
        out.append(prev * env(t, length, attack=length * 0.25, curve=1.5))
    return out


def glitch_cascade(length: float, f_start: float, f_end: float, step: float = 0.025) -> list:
    """A hollow tone that jumps between notes of the key along a path: a 'corrupted' sound."""
    out, phase = [], 0.0
    freq = f_start
    for i in range(int(length * RATE)):
        t = i / RATE
        if i % int(step * RATE) == 0:
            base = lerp(f_start, f_end, t / length)
            freq = in_key(lower(base * rng.choice((0.5, 1.0, 1.0, 1.5, 2.0))), 1.0)
        phase += freq / RATE
        out.append(square(phase, 2) * env(t, length, curve=1.2))
    return out


def ambience(length: float, drones: list, rumble: float, drips: int, heartbeat: float, seed: int) -> list:
    """Seamless background loop. drones: (freq, volume) pairs; frequencies should make
    whole cycles over `length` (e.g. multiples of 1/length) so the loop point is clean.
    rumble: low filtered noise level; drips: count of random water drips;
    heartbeat: seconds between faint lub-dub thumps (0 = none)."""
    local = random.Random(seed)
    n = int(length * RATE)
    out = [0.0] * n
    for i in range(n):
        t = i / RATE
        out[i] = sum(math.sin(2 * math.pi * f * t) * v for f, v in drones)
        out[i] *= 0.85 + 0.15 * math.sin(2 * math.pi * t / length * 2)  # slow swell, loops cleanly
    if rumble > 0:
        prev = 0.0
        noise_track = []
        fade = int(0.5 * RATE)  # the noise runs on past the end, and that tail fades out
        for i in range(n + fade):  # under the start, so the loop carries on without a click
            prev += (local.uniform(-1, 1) - prev) * 0.02
            noise_track.append(prev)
        for i in range(fade):
            w = i / fade
            noise_track[i] = noise_track[i] * w + noise_track[n + i] * (1 - w)
        for i in range(n):
            out[i] += noise_track[i] * rumble * 6
    for _ in range(drips):
        start = local.randint(0, n - int(0.2 * RATE))
        f0 = in_key(local.uniform(520, 780), 1.0)
        for j in range(int(0.12 * RATE)):
            t = j / RATE
            out[start + j] += math.sin(2 * math.pi * (f0 - t * 1200) * t) * math.exp(-t * 34) * 0.25
    if heartbeat > 0:
        beat = 0.0
        while beat < length - 0.6:
            for offset, volume in ((0.0, 0.35), (0.22, 0.22)):
                s0 = int((beat + offset) * RATE)
                for j in range(int(0.18 * RATE)):
                    t = j / RATE
                    out[s0 + j] += math.sin(2 * math.pi * 48 * t) * math.exp(-t * 22) * volume
            beat += heartbeat
    return out


def platform_sounds() -> None:
    """Side-view rooms: a jump chirp, a soft landing thud, and the glitch sweep played
    when the view shifts between top-down and side-on."""
    save("jump", mix(tone(0.11, 420, 760, curve=2.2), tone(0.11, 840, 1500, curve=3.0), volumes=[0.6, 0.15]), 0.3)
    save("land", bitcrush(mix(tone(0.08, 140, 70, curve=2.5), noise(0.04, 3.0), volumes=[0.7, 0.4]), 6), 0.35)
    save("perspective", bitcrush(mix(glitch_cascade(0.32, 220, 1400, step=0.02), sweep_noise(0.32, 0.9, 0.3),
                                     volumes=[0.5, 0.6]), 4), 0.4)


def new_sounds() -> None:
    """Item batch + breakables + hazard sounds (also callable on their own)."""
    # Server racks: a dull metal clank when struck, a crunch and glitch spill when they break.
    save("rack_hit", bitcrush(mix(tone(0.07, 180, 140, curve=2.5), tone(0.07, 1240, 1100, curve=3.5),
                                  noise(0.03, 3.0), volumes=[0.7, 0.25, 0.5]), 5), 0.45)
    save("rack_break", bitcrush(mix(noise(0.4, 1.6), glitch_cascade(0.4, 700, 90), tone(0.25, 120, 50),
                                    volumes=[0.6, 0.4, 0.6]), 4), 0.55)
    # Firewall Buffer: a rising shimmer when a shield charges, a glassy crack when it absorbs a hit.
    save("shield_up", concat(tone(0.05, 990, 990, curve=0.6), tone(0.09, 1480, 1500, curve=1.8)), 0.22)
    save("shield_break", mix(tone(0.25, 1800, 700, wave_fn=saw, curve=2.2), noise(0.12, 2.5),
                             tone(0.25, 2600, 1200, curve=3.0), volumes=[0.4, 0.5, 0.2]), 0.5)
    # Echo Ping / Parity Check: a short sonar blip.
    save("ping", mix(tone(0.12, 1320, 1180, curve=2.0), tone(0.12, 2640, 2400, curve=3.0), volumes=[0.6, 0.2]), 0.3)
    # Live grate: a buzzing charge-up, then a harsh crackling zap.
    save("zap_warn", bitcrush(mix(tone(0.5, 120, 180, wave_fn=saw, curve=0.4), noise(0.5, 0.6),
                                  volumes=[0.35, 0.15]), 6), 0.3)
    save("zap", bitcrush(mix(noise(0.3, 1.2), tone(0.3, 90, 60, wave_fn=saw, curve=1.2),
                             tone(0.3, 2400, 1800, wave_fn=square, curve=2.0), volumes=[0.6, 0.6, 0.15]), 3), 0.5)


def solarium_sounds() -> None:
    """The Solarium: a flame jet's gas hissing up as its nozzle glows, the roar of the
    jet, and the chapter's ambience (a deep, slow swell under a soft roar: the red giant
    outside). Reseeds so these come out the same however they're run."""
    rng.seed(271)
    save("flame_warn", mix(sweep_noise(0.9, 0.15, 0.6), tone(0.9, 180, 260, wave_fn=saw, curve=0.5),
                           volumes=[0.8, 0.12]), 0.35)
    save("flame_jet", mix(lowpass(noise(0.8, 0.9), 0.55), sweep_noise(0.8, 0.7, 0.3),
                          tone(0.8, 70, 50, wave_fn=saw, curve=1.0), volumes=[0.9, 0.5, 0.35]), 0.55)
    save("amb_solarium", ambience(8.0, [(36.5, 0.5), (55.0, 0.22), (73.25, 0.1)], 0.45, 0, 0.0, 3), 0.4)


def greenhouse_sounds() -> None:
    """The Greenhouses: a fly trap stirring (a rustle of leaves and a wet creak as its
    lobes unfold), snapping shut (a sharp wet chomp on a low thud), struck (a squelch) and
    wilting (a sigh sinking away), and the chapter's ambience (a warm, soft hum under
    dripping water, a faint slow heartbeat beneath: the flesh is in the roots). Reseeds so
    these come out the same however they're run."""
    rng.seed(281)

    def rustle(length: float, grains: int) -> list:
        out = [0.0] * int(length * RATE)
        for _ in range(grains):
            start = rng.randint(0, len(out) - int(0.05 * RATE))
            for j, s in enumerate(lowpass(noise(0.04, 1.5), 0.25)):
                out[start + j] += s * rng.uniform(0.4, 1.0)
        return [s * env(i / RATE, length, attack=length * 0.3, curve=1.2) for i, s in enumerate(out)]
    creak = lowpass(tone(0.45, 90, 150, wave_fn=saw, curve=0.8, vibrato=0.3), 0.7)
    save("flytrap_stir", mix(rustle(0.5, 22), creak, volumes=[0.8, 0.35]), 0.4)
    chomp = mix(bitcrush(noise(0.05, 3.5), 5), tone(0.22, 130, 45, wave_fn=saw, curve=2.0),
                lowpass(noise(0.25, 2.2), 0.8), volumes=[0.8, 0.7, 0.6])
    save("flytrap_snap", chomp, 0.6)
    save("flytrap_hurt", mix(lowpass(noise(0.14, 2.0), 0.7), tone(0.14, 320, 150, curve=2.0), volumes=[0.8, 0.3]), 0.45)
    save("flytrap_wilt", mix(sweep_noise(0.8, 0.4, 0.9), tone(0.8, 210, 70, wave_fn=saw, curve=1.4, vibrato=0.1),
                             rustle(0.8, 10), volumes=[0.5, 0.3, 0.4]), 0.4)
    save("amb_greenhouse", ambience(8.0, [(55.0, 0.35), (82.5, 0.16), (110.125, 0.05)], 0.16, 9, 4.0, 4), 0.38)


def living_sounds() -> None:
    """The Living quarters: a dormant flesh virus waking (a wet, rising groan), the flesh
    virus grabbing the mousebot (a heavy wet slap), squeezing it (a short wet creak) and
    letting go (flesh tearing loose), a lump withering once its room is cleared (a wet
    sigh sinking away), and the chapter's ambience (a warm, low hum of the
    cabins' air, a slow wet heartbeat close under it and the odd drip). Reseeds so these
    come out the same however they're run."""
    rng.seed(331)
    groan = lowpass(tone(0.55, 70, 125, wave_fn=saw, curve=0.9, vibrato=0.5), 0.75)
    squelch = lowpass(noise(0.4, 1.4), 0.85)
    save("flesh_stir", mix(groan, squelch, volumes=[0.7, 0.45]), 0.5)
    slap = mix(lowpass(noise(0.18, 3.0), 0.7), tone(0.2, 110, 40, wave_fn=saw, curve=2.2),
               lowpass(noise(0.3, 1.8), 0.9), volumes=[0.9, 0.7, 0.4])
    save("flesh_grab", slap, 0.6)
    save("flesh_squeeze", mix(lowpass(tone(0.12, 190, 120, wave_fn=saw, curve=1.5, vibrato=0.4), 0.6),
                              lowpass(noise(0.12, 2.0), 0.8), volumes=[0.6, 0.5]), 0.4)
    save("flesh_release", mix(sweep_noise(0.35, 0.5, 0.85), bitcrush(noise(0.08, 3.0), 5),
                              tone(0.3, 160, 60, wave_fn=saw, curve=1.6), volumes=[0.6, 0.5, 0.35]), 0.5)
    save("flesh_wither", mix(sweep_noise(0.7, 0.45, 0.92), lowpass(tone(0.7, 140, 45, wave_fn=saw, curve=1.3, vibrato=0.2), 0.7),
                             volumes=[0.45, 0.5]), 0.4)
    save("amb_living", ambience(8.0, [(48.0, 0.32), (72.0, 0.14), (96.125, 0.05)], 0.12, 3, 2.0, 5), 0.4)


def core_sounds() -> None:
    """The Ship's core: a gravity crystal struck (a bright glassy chime over a click), its
    pull swinging the room's gravity (a deep falling whoomp under a rising rush of air), a
    virus it threw slamming into a wall (a dull metal thud), the crystal ready again (a
    soft rising tone), and the chapter's ambience (the deep hum of the gravity drive, the
    computer's soft blips and a slow, heavy heartbeat under it all). Reseeds so these come
    out the same however they're run."""
    rng.seed(611)

    def sine(phase: float) -> float:
        return math.sin(2 * math.pi * phase)

    chime = mix(tone(0.7, 1318, 1312, wave_fn=sine, curve=2.2), tone(0.7, 1977, 1970, wave_fn=sine, curve=2.8),
                tone(0.5, 2637, 2630, wave_fn=sine, curve=3.4), bitcrush(noise(0.02, 3.0), 4),
                volumes=[0.6, 0.35, 0.2, 0.5])
    save("gravity_strike", chime, 0.45)
    whoomp = lowpass(tone(0.7, 110, 32, wave_fn=saw, curve=1.4), 0.85)
    rush = sweep_noise(0.7, 0.95, 0.55)
    save("gravity_surge", mix(whoomp, rush, tone(0.7, 55, 28, wave_fn=sine, curve=1.2), volumes=[0.8, 0.45, 0.7]), 0.6)
    save("gravity_slam", mix(bitcrush(noise(0.06, 3.0), 5), tone(0.18, 140, 55, curve=2.2),
                             lowpass(noise(0.2, 2.0), 0.8), volumes=[0.7, 0.6, 0.5]), 0.5)
    save("gravity_ready", tone(0.3, 660, 990, wave_fn=sine, curve=1.6), 0.18)
    loop = ambience(8.0, [(41.25, 0.42), (55.0, 0.3), (110.0, 0.1), (165.125, 0.04)], 0.1, 0, 4.0, 6)
    local = random.Random(612)
    for _ in range(9):                                               # the computer's soft blips
        start = local.randint(0, len(loop) - int(0.2 * RATE))
        pitch = local.choice((880.0, 1046.5, 1318.5, 1567.98))
        for j, v in enumerate(tone(0.06, pitch, pitch, wave_fn=sine, curve=1.4)):
            loop[start + j] += v * 0.05
    save("amb_core", loop, 0.4)


def recursheol_sounds() -> None:
    """Recursheol (the final floor): falling into a gap (a long glitching
    whoosh dropping away into the dark), coming back up onto the floor (a quick rising
    glitch and a cold chime), a virus falling (shorter and smaller), a steam valve's
    warning (a hiss building under the squeak of its wheel) and its spray (a loud burst of
    steam over a low thump), and the floor's ambience: deep, cold drones a fifth apart,
    beating slowly, a thin glassy whistle like wind through the ruins, and the abyss
    breathing, a slow swell of dark noise every four seconds. Reseeds so these come out the
    same however they're run."""
    rng.seed(1301)

    def sine(phase: float) -> float:
        return math.sin(2 * math.pi * phase)

    fall = mix(lowpass(tone(0.8, 520, 45, wave_fn=saw, curve=1.1, vibrato=0.06), 0.7), sweep_noise(0.8, 0.55, 0.97),
               glitch_cascade(0.8, 700, 90, step=0.04), volumes=[0.6, 0.55, 0.12])
    save("abyss_fall", fall, 0.5)
    save("abyss_return", mix(glitch_cascade(0.25, 300, 1500, step=0.02), concat(silence(0.18), tone(0.35, 1568, 1560, wave_fn=sine, curve=2.4)),
                             concat(silence(0.18), tone(0.3, 2349, 2340, wave_fn=sine, curve=2.8)), volumes=[0.25, 0.5, 0.25]), 0.35)
    save("virus_fall", mix(lowpass(tone(0.5, 420, 60, wave_fn=saw, curve=1.2), 0.75), sweep_noise(0.5, 0.6, 0.96),
                           volumes=[0.5, 0.5]), 0.35)
    hiss = []
    for i in range(int(0.8 * RATE)):                                 # the hiss building toward the spray
        t = i / RATE
        hiss.append(static() * (0.15 + 0.85 * (t / 0.8) ** 1.6))
    squeak = concat(*(concat(tone(0.05, 1800 + k * 140, 2100 + k * 140, wave_fn=sine, curve=1.5), silence(0.12)) for k in range(4)))
    save("steam_hiss", mix(lowpass(hiss, 0.35), squeak, volumes=[0.5, 0.18]), 0.32)
    burst = []
    for i in range(int(1.3 * RATE)):
        t = i / RATE
        burst.append(static() * min(1.0, t / 0.03) * (1.0 - 0.6 * t / 1.3))
    save("steam_spray", mix(lowpass(burst, 0.15), tone(0.25, 90, 40, wave_fn=sine, curve=1.5), volumes=[0.7, 0.6]), 0.5)
    loop = ambience(8.0, [(36.25, 0.45), (54.375, 0.3), (36.875, 0.2), (660.0, 0.012)], 0.0, 0, 0.0, 1302)
    local = random.Random(1303)
    prev = 0.0
    n = len(loop)
    breath = []
    fade = int(0.5 * RATE)
    for i in range(n + fade):                                        # the abyss breathing: dark noise swelling every 4 s
        prev += (local.uniform(-1, 1) - prev) * 0.015
        breath.append(prev)
    for i in range(fade):                                            # (its tail past the end fades out under the start: no click)
        w = i / fade
        breath[i] = breath[i] * w + breath[n + i] * (1 - w)
    for i in range(n):
        t = i / RATE
        swell = 0.5 - 0.5 * math.cos(2 * math.pi * t / 4.0)
        loop[i] += breath[i] * 7.0 * swell ** 2
        loop[i] *= 1.0 + 0.25 * math.sin(2 * math.pi * t / 8.0 * 3)  # the whistle and drones wavering, looping cleanly
    save("amb_recursheol", loop, 0.4)


def story_sounds() -> None:
    """Story rooms: a log terminal waking up, the repair pod's rising hum, and a supply
    cache's latch. Reseeds the noise so these come out the same however they're run."""
    rng.seed(77)
    save("terminal", concat(tone(0.04, 1500, 1500, curve=0.5), silence(0.03), tone(0.04, 1500, 1500, curve=0.5),
                            tone(0.09, 2000, 1950, curve=1.6)), 0.22)
    save("repair", mix(tone(0.9, 260, 780, wave_fn=saw, curve=0.9, vibrato=0.05), lowpass(noise(0.9, 0.7), 0.6),
                       concat(silence(0.7), tone(0.2, 1320, 1320, curve=1.5)),
                       concat(silence(0.75), tone(0.2, 1980, 1980, curve=1.8)), volumes=[0.25, 0.2, 0.5, 0.3]), 0.45)
    save("cache_open", concat(bitcrush(mix(tone(0.06, 160, 90), noise(0.04, 2.5), volumes=[0.8, 0.6]), 5),
                              silence(0.05), tone(0.05, 990, 990, curve=0.5), tone(0.05, 1320, 1320, curve=0.5),
                              tone(0.12, 1660, 1660, curve=1.5)), 0.35)


def lock_sounds() -> None:
    """A boss arena's status lock: a socket lighting (a struck glassy chime over a soft
    thunk) and the door opening (bolts drawing back one after another, then a long
    rising hum as it slides up). Reseeds so these come out the same however they're run."""
    rng.seed(131)
    save("lock_socket", mix(concat(bitcrush(tone(0.04, 180, 110), 5), silence(0.01)),
                            concat(silence(0.02), tone(0.35, 1175, 1170, curve=2.2, vibrato=0.01)),
                            concat(silence(0.02), tone(0.3, 1760, 1755, curve=2.6)), volumes=[0.6, 0.45, 0.2]), 0.4)
    bolts = concat(*[concat(bitcrush(mix(tone(0.05, 220 - i * 20, 120), noise(0.03, 2.5), volumes=[0.8, 0.5]), 5),
                            silence(0.07)) for i in range(3)])
    slide = mix(tone(0.9, 110, 330, wave_fn=saw, curve=0.9, vibrato=0.02), lowpass(noise(0.9, 0.8), 0.7),
                concat(silence(0.75), tone(0.3, 880, 880, curve=1.8)), volumes=[0.3, 0.25, 0.4])
    save("lock_open", concat(bolts, slide), 0.5)

def warp_sounds() -> None:
    """Teleporter circles: one waking up (a rising, slightly foreign chime), the warp map
    opening (two glassy notes) and the jump itself (a rising glitchy whoosh). Reseeds
    so these come out the same however they're run."""
    rng.seed(103)
    chime = concat(tone(0.07, 554, 554, curve=0.8), tone(0.07, 740, 740, curve=0.8),
                   tone(0.07, 831, 831, curve=0.8), tone(0.45, 1109, 1100, curve=2.2, vibrato=0.01))
    save("warp_wake", mix(chime, tone(0.66, 277, 280, wave_fn=saw, curve=1.4, vibrato=0.02),
                          lowpass(noise(0.66, 1.5), 0.85), volumes=[0.55, 0.2, 0.12]), 0.4)
    save("warp_open", mix(concat(tone(0.05, 988, 988, curve=0.6), tone(0.22, 1480, 1470, curve=2.0)),
                          tone(0.27, 247, 247, curve=1.5), volumes=[0.6, 0.25]), 0.3)
    save("warp", lowpass(mix(tone(0.55, 180, 1500, curve=0.9, vibrato=0.04), glitch_cascade(0.55, 300, 1900, step=0.02),
                             sweep_noise(0.55, 0.95, 0.35), volumes=[0.45, 0.25, 0.5]), 0.25), 0.5)


def feedback_sounds() -> None:
    """Low-health heartbeat: a soft, low lub-dub (played on every pulse of the red
    screen edges). Reseeds so it comes out the same however it's run."""
    rng.seed(91)
    beat = concat(lowpass(mix(tone(0.09, 72, 44, wave_fn=saw, curve=2.4), noise(0.04, 3.0), volumes=[0.9, 0.25]), 0.75),
                  silence(0.07),
                  lowpass(mix(tone(0.12, 60, 36, wave_fn=saw, curve=2.6), noise(0.04, 3.0), volumes=[0.8, 0.2]), 0.75))
    save("heartbeat", beat, 0.7)


def laser_sounds() -> None:
    """hatemail.txt's laser: a 1.5s charge that swells and tightens, a bright snap when
    it's full, the heavy 1s beam, and a sputter when it's let go too early. Reseeds so
    these come out the same however they're run."""
    rng.seed(131)

    def charge(t: float) -> float:
        k = t / 1.5
        freq = 90.0 + 260.0 * k * k
        wobble = 1.0 + (0.02 + 0.08 * k) * math.sin(t * (30.0 + 60.0 * k))
        level = 0.15 + 0.85 * k
        return level * (0.6 * saw(t * freq * wobble) + 0.3 * square(t * freq * 0.5)
                        + 0.25 * k * static())
    save("laser_charge", lowpass(render(1.5, charge), 0.35), 0.4)
    save("laser_ready", mix(concat(tone(0.04, 1760, 1760, curve=0.4), tone(0.18, 2640, 2600, wave_fn=saw, curve=2.0)),
                            bitcrush(noise(0.12, 2.5), 4), volumes=[0.5, 0.35]), 0.35)

    def beam(t: float) -> float:
        fade = min(1.0, (1.1 - t) / 0.2) if t > 0.9 else 1.0
        throb = 0.75 + 0.25 * math.sin(t * TAU_BEAM)
        return fade * throb * (0.55 * saw(t * 62.0) + 0.35 * square(t * 124.5)
                               + 0.2 * saw(t * 251.0) + 0.35 * static())
    blast = mix(tone(0.3, 220, 40, wave_fn=saw, curve=1.6), noise(0.2, 1.8), volumes=[0.8, 0.9])
    save("laser_fire", bitcrush(mix(lowpass(render(1.1, beam), 0.3), blast, volumes=[0.7, 0.8]), 5), 0.6)
    save("laser_fizzle", bitcrush(mix(glitch_cascade(0.25, 700, 120, step=0.02), noise(0.2, 2.0),
                                      volumes=[0.5, 0.4]), 4), 0.35)


TAU_BEAM = 2.0 * math.pi * 24.0


def elevator_sounds() -> None:
    """Cargo Lift 07: the scissor gate rattling shut/open, the car's long grinding hum
    with a clanking cable, the heavy stop, and the console's two-tone chime. Reseeds so
    these come out the same however they're run."""
    rng.seed(171)
    rattle = concat(*[bitcrush(mix(noise(0.035, 2.5), tone(0.035, 900 + 80 * (i % 3), 700, curve=2.5),
                                   volumes=[0.6, 0.3]), 5) for i in range(9)])
    save("lift_gate", mix(rattle, tone(0.32, 140, 110, wave_fn=saw, curve=1.4), volumes=[0.8, 0.25]), 0.45)

    def hum(t: float) -> float:
        rise = min(1.0, t / 0.3) * min(1.0, (1.6 - t) / 0.25)
        wobble = 1.0 + 0.04 * math.sin(t * 9.0)
        clank = 0.6 if (t * 7.0) % 1.0 < 0.06 else 0.0
        return rise * (0.5 * saw(t * 48.0 * wobble) + 0.3 * square(t * 97.0) + 0.25 * static()
                       + clank * static())
    save("lift_move", lowpass(render(1.6, hum), 0.55), 0.5)
    save("lift_stop", bitcrush(mix(tone(0.3, 90, 40, wave_fn=saw, curve=1.8), noise(0.12, 2.0),
                                   tone(0.25, 1300, 1150, curve=3.0), volumes=[0.9, 0.7, 0.15]), 5), 0.6)
    save("lift_chime", concat(tone(0.12, 784, 784, curve=1.2), tone(0.22, 523, 523, curve=1.8)), 0.3)


def ui_sounds() -> None:
    """The loadout screen's CRT warming up (a static crackle, the deflection thunk and a
    thin rising whine) and switching off (a softer crackle, a lower thunk and the whine
    falling away). Reseeds so they come out the same however they're run."""
    rng.seed(211)
    save("crt_on", mix(bitcrush(noise(0.18, 2.2), 4), tone(0.12, 90, 50, wave_fn=saw, curve=2.0),
                       tone(0.35, 7000, 9000, curve=1.6), volumes=[0.45, 0.6, 0.05]), 0.4)
    save("crt_off", mix(bitcrush(noise(0.1, 3.0), 4), tone(0.1, 70, 40, wave_fn=saw, curve=2.5),
                        tone(0.22, 8000, 2500, curve=2.0), volumes=[0.35, 0.5, 0.05]), 0.4)


def landing_sounds() -> None:
    """The run's opening: the shuttle's thrusters easing it down (a roar that settles), the
    touchdown (a heavy thud and the hiss of the landing legs) and the hatch unlocking.
    Reseeds so these come out the same however they're run."""
    rng.seed(223)

    def thrust(t: float) -> float:
        level = min(1.0, t / 0.2) * (1.0 - 0.55 * (t / 2.6))
        return level * (0.6 * static() + 0.35 * saw(t * (58.0 - 10.0 * t / 2.6)))
    save("shuttle_thrust", lowpass(render(2.6, thrust), 0.7), 0.55)
    save("shuttle_land", mix(tone(0.4, 70, 35, wave_fn=saw, curve=1.6), lowpass(noise(0.35, 1.8), 0.5),
                             concat(silence(0.15), sweep_noise(0.5, 0.2, 0.7)), volumes=[0.9, 0.7, 0.3]), 0.6)
    save("hatch", concat(bitcrush(mix(tone(0.06, 180, 120), noise(0.04, 2.5), volumes=[0.8, 0.5]), 5),
                         sweep_noise(0.3, 0.2, 0.8)), 0.4)


def status_sounds() -> None:
    """Statuses: Steam Vent's hiss, Frayed Wire's crackle, a fire put out (or
    ice thawed), the oil + fire whoomp, the wet + shock zap, freezing, and shattering.
    Reseeds so these come out the same however they're run."""
    rng.seed(191)
    save("steam", mix(sweep_noise(0.4, 0.2, 0.75), tone(0.4, 2400, 1800, curve=1.5), volumes=[1.0, 0.04]), 0.45)
    save("wire", bitcrush(mix(noise(0.25, 1.6), tone(0.25, 60, 60, wave_fn=saw, curve=1.0),
                              glitch_cascade(0.25, 3000, 1500, step=0.012), volumes=[0.6, 0.5, 0.2]), 3), 0.4)
    save("douse", lowpass(mix(sweep_noise(0.3, 0.1, 0.8), noise(0.08, 3.0), volumes=[0.9, 0.3]), 0.2), 0.35)
    save("fire_burst", mix(lowpass(noise(0.6, 1.3), 0.6), tone(0.45, 140, 45, wave_fn=saw, curve=1.4),
                           sweep_noise(0.6, 0.5, 0.9), volumes=[0.9, 0.7, 0.5]), 0.6)
    save("shock_burst", bitcrush(mix(noise(0.35, 1.5), tone(0.35, 2600, 700, wave_fn=square, curve=1.6),
                                     tone(0.35, 55, 55, wave_fn=saw, curve=1.2), volumes=[0.6, 0.35, 0.6]), 3), 0.55)
    save("freeze", mix(tone(0.35, 3200, 2400, curve=2.0, vibrato=0.05), noise(0.35, 2.5),
                       tone(0.35, 4200, 3900, curve=2.5), volumes=[0.35, 0.4, 0.15]), 0.35)
    save("shatter", mix(noise(0.3, 2.2), tone(0.25, 3600, 1800, wave_fn=saw, curve=2.4),
                        tone(0.2, 5200, 4400, curve=3.0), volumes=[0.7, 0.35, 0.2]), 0.5)


def virus_sounds() -> None:
    """The [virus] status: an infected virus exploding (a wet crushed thump with data
    falling apart after it), Quine's copy jumping across (a quick climbing chatter),
    Sneakernet's dash (a swish torn into steps) and Broadcast Storm's loop (a low buzz
    chattering with packets, flat with short fades so it repeats without a click).
    Reseeds so these come out the same however they're run."""
    rng.seed(613)

    def held(samples: list, fade: float = 0.04) -> list:
        n = len(samples)
        k = int(fade * RATE)
        return [s * min(1.0, i / k, (n - 1 - i) / k) for i, s in enumerate(samples)]
    save("virus_burst", bitcrush(mix(lowpass(noise(0.5, 1.6), 0.55), tone(0.4, 150, 38, wave_fn=saw, curve=1.4),
                                     glitch_cascade(0.45, 1100, 140, step=0.02), volumes=[0.8, 0.7, 0.35]), 4), 0.55)
    save("virus_copy", bitcrush(glitch_cascade(0.16, 500, 1500, step=0.018), 4), 0.28)
    save("virus_dash", bitcrush(mix(sweep_noise(0.24, 0.4, 0.85), glitch_cascade(0.24, 800, 300, step=0.03),
                                    volumes=[0.9, 0.35]), 4), 0.4)
    save("virus_storm", lowpass(held(mix(tone(1.0, 92, 92, wave_fn=saw, curve=0.0, vibrato=0.04),
                                         glitch_cascade(1.0, 420, 420, step=0.04), noise(1.0, 0.0),
                                         volumes=[0.5, 0.25, 0.12])), 0.5), 0.32)


def gravity_status_sounds() -> None:
    """The [gravity] abilities: Sinkhole's well opening (a tone sinking away under a rush of
    air), Mass Driver's swing (a heavy low whump) and Event Horizon's loop (a deep beating
    hum, flat with short fades so it repeats without a click). Reseeds so these come out the
    same however they're run."""
    rng.seed(727)

    def sine(phase: float) -> float:
        return math.sin(phase * 2.0 * math.pi)

    def held(samples: list, fade: float = 0.04) -> list:
        n = len(samples)
        k = int(fade * RATE)
        return [s * min(1.0, i / k, (n - 1 - i) / k) for i, s in enumerate(samples)]
    save("sinkhole", mix(tone(0.5, 320, 46, wave_fn=sine, curve=1.2, vibrato=0.04), sweep_noise(0.45, 0.4, 0.9),
                         volumes=[0.8, 0.4]), 0.45)
    save("mass_driver", lowpass(mix(tone(0.26, 130, 42, wave_fn=sine, curve=1.8), sweep_noise(0.2, 0.5, 0.9), noise(0.03, 3.0),
                                    volumes=[0.9, 0.5, 0.3]), 0.35), 0.5)
    save("event_horizon", lowpass(held(mix(tone(1.0, 55, 55, wave_fn=sine, curve=0.0), tone(1.0, 58, 58, wave_fn=sine, curve=0.0),
                                           tone(1.0, 110, 110, wave_fn=saw, curve=0.0, vibrato=0.03), noise(1.0, 0.0),
                                           volumes=[0.7, 0.6, 0.15, 0.08])), 0.5), 0.36)


def guard_sounds() -> None:
    """The defensive abilities: Firewall going up, Liquid Cooling's bubble and its burst,
    Grease Trap spreading, Surge Protector's shell and its zap, Cold Storage setting, a hit
    off the ice and it breaking, Honeypot set down and bitten, Packet Capture opening, a packet
    caught and them all flung. Reseeds so these come out the same however they're run."""
    rng.seed(839)

    def sine(phase: float) -> float:
        return math.sin(phase * 2.0 * math.pi)
    save("firewall", lowpass(mix(sweep_noise(0.5, 0.85, 0.35), tone(0.45, 60, 130, wave_fn=saw, curve=1.2), volumes=[0.9, 0.4]), 0.3), 0.45)
    save("bubble", mix(tone(0.28, 260, 620, wave_fn=sine, curve=1.4, vibrato=0.05), lowpass(noise(0.2, 2.0), 0.7), volumes=[0.7, 0.2]), 0.32)
    save("bubble_pop", mix(tone(0.07, 900, 300, wave_fn=sine, curve=2.0), sweep_noise(0.35, 0.3, 0.8), volumes=[0.6, 0.9]), 0.45)
    save("grease", lowpass(mix(sweep_noise(0.4, 0.5, 0.92), tone(0.4, 190, 70, wave_fn=sine, curve=1.2, vibrato=0.08), volumes=[0.7, 0.6]), 0.4), 0.42)
    save("surge", bitcrush(mix(tone(0.35, 110, 440, wave_fn=saw, curve=1.0), noise(0.35, 1.5), volumes=[0.5, 0.3]), 4), 0.34)
    save("surge_zap", bitcrush(mix(noise(0.18, 2.0), tone(0.18, 1900, 400, wave_fn=square, curve=1.8), volumes=[0.7, 0.35]), 3), 0.42)
    save("ice_seal", mix(tone(0.3, 1400, 2300, wave_fn=sine, curve=1.8), lowpass(noise(0.3, 2.2), 0.3), tone(0.2, 300, 150, curve=2.0), volumes=[0.35, 0.5, 0.3]), 0.4)
    save("ice_tink", tone(0.12, 2100, 1950, wave_fn=sine, curve=2.6), 0.26)
    save("ice_break", mix(noise(0.35, 2.0), tone(0.25, 2500, 1300, wave_fn=saw, curve=2.4), tone(0.2, 170, 70, curve=2.0), volumes=[0.7, 0.2, 0.5]), 0.48)
    save("honeypot", bitcrush(concat(tone(0.07, 520, 520, wave_fn=sine, curve=0.6), tone(0.07, 660, 660, wave_fn=sine, curve=0.6),
                                     tone(0.16, 820, 800, wave_fn=sine, curve=1.6)), 5), 0.28)
    save("honeypot_bite", bitcrush(mix(tone(0.1, 240, 130, curve=2.0), glitch_cascade(0.1, 700, 1100, step=0.02), volumes=[0.7, 0.3]), 4), 0.32)
    save("capture", mix(tone(0.4, 90, 260, wave_fn=sine, curve=1.0, vibrato=0.06), sweep_noise(0.4, 0.9, 0.5), volumes=[0.8, 0.3]), 0.36)
    save("capture_catch", tone(0.14, 700, 360, wave_fn=sine, curve=1.8), 0.26)
    save("capture_fling", mix(sweep_noise(0.28, 0.4, 0.85), tone(0.28, 420, 1100, wave_fn=sine, curve=1.4), volumes=[0.8, 0.4]), 0.42)


def weapon_sounds() -> None:
    """The status weapons: Fuel Redirect's squirt, Spark Plug's snap, Leaky Coolant's
    cough of frost, the Accelerant Sprayer's and Flamethrower's loops (flat, with short
    fades so they repeat without a click), an ice needle's tink and its break on a wall,
    and the hollow click of a weapon run dry. Reseeds so these come out the same however
    they're run."""
    rng.seed(307)

    def sine(phase: float) -> float:
        return math.sin(phase * 2.0 * math.pi)

    def held(samples: list, fade: float = 0.04) -> list:
        n = len(samples)
        k = int(fade * RATE)
        return [s * min(1.0, i / k, (n - 1 - i) / k) for i, s in enumerate(samples)]
    save("squirt", lowpass(mix(sweep_noise(0.22, 0.6, 0.85), tone(0.22, 180, 90, wave_fn=sine, curve=1.4),
                               volumes=[0.9, 0.5]), 0.3), 0.45)
    save("spark", bitcrush(mix(noise(0.16, 3.0), tone(0.12, 3000, 1400, wave_fn=square, curve=2.5),
                               concat(silence(0.04), noise(0.08, 3.5)), volumes=[0.6, 0.25, 0.4]), 4), 0.45)
    save("coolant", mix(sweep_noise(0.45, 0.3, 0.6), tone(0.45, 3600, 3000, wave_fn=sine, curve=2.0, vibrato=0.04),
                        volumes=[0.9, 0.08]), 0.4)
    spray = held(lowpass(render(1.0, lambda t: static() * (0.8 + 0.2 * math.sin(t * 2 * math.pi * 7))), 0.45))
    save("oil_spray", mix(spray, held(tone(1.0, 140, 140, wave_fn=sine, curve=0.0, vibrato=0.05)),
                          volumes=[0.9, 0.15]), 0.35)
    roar = held(lowpass(render(1.0, lambda t: static() * (0.75 + 0.25 * math.sin(t * 2 * math.pi * 11))), 0.7))
    save("flame_spray", mix(roar, held(tone(1.0, 70, 70, wave_fn=saw, curve=0.0, vibrato=0.08)),
                            held(noise(1.0, 0.0)), volumes=[0.9, 0.3, 0.12]), 0.4)
    save("needle", mix(tone(0.07, 4200, 3600, wave_fn=sine, curve=2.5), noise(0.02, 3.0),
                       sweep_noise(0.06, 0.5, 0.9), volumes=[0.5, 0.5, 0.3]), 0.3)
    save("needle_break", mix(noise(0.08, 3.0), tone(0.1, 5200, 4400, wave_fn=sine, curve=3.0),
                             volumes=[0.6, 0.3]), 0.35)
    save("dry", concat(bitcrush(mix(tone(0.03, 900, 700), noise(0.02, 3.0), volumes=[0.6, 0.5]), 5),
                       silence(0.05), sweep_noise(0.2, 0.2, 0.7)), 0.35)


def variety_sounds() -> None:
    """Item variety batch: Daemon Blade spinning up, Return Address thrown and caught,
    Logic Bomb beeps and blast, Static Discharge's arc, Recursive Call's refund tick and
    Backup Battery's revive. Reseeds so these come out the same however they're run."""
    rng.seed(157)
    save("daemon", mix(tone(0.4, 180, 900, wave_fn=saw, curve=1.2, vibrato=0.12), sweep_noise(0.4, 0.9, 0.5),
                       volumes=[0.45, 0.5]), 0.4)
    save("throw", mix(sweep_noise(0.2, 0.5, 0.9), tone(0.2, 520, 260, curve=1.6, vibrato=0.2),
                      volumes=[0.9, 0.25]), 0.4)
    save("catch", bitcrush(mix(tone(0.06, 900, 700, curve=2.0), noise(0.03, 3.0), volumes=[0.6, 0.5]), 6), 0.35)
    save("bomb_beep", tone(0.05, 1760, 1760, curve=0.4), 0.25)
    save("explode", bitcrush(mix(noise(0.6, 1.4), tone(0.5, 120, 30, wave_fn=saw, curve=1.3),
                                 glitch_cascade(0.4, 600, 80), volumes=[0.8, 0.8, 0.3]), 4), 0.65)
    save("arc", bitcrush(mix(noise(0.14, 2.0), tone(0.14, 2400, 900, wave_fn=square, curve=1.8),
                             volumes=[0.6, 0.35]), 3), 0.4)
    save("refund", concat(tone(0.04, 1320, 1320, curve=0.5), tone(0.08, 1980, 1980, curve=1.5)), 0.25)
    save("revive", mix(concat(tone(0.08, 440, 440, curve=0.5), tone(0.08, 660, 660, curve=0.5),
                              tone(0.4, 880, 900, curve=2.0, vibrato=0.02)),
                       tone(0.56, 110, 220, wave_fn=saw, curve=1.2), lowpass(noise(0.56, 1.5), 0.8),
                       volumes=[0.55, 0.3, 0.2]), 0.5)


def lamp_sounds() -> None:
    """A hanging lamp knocked (a soft tink of its steel shade and a short creak of the
    cord) and smashed (a burst of glass with bright tinkles and the pop of the bulb).
    Reseeds so they come out the same however they're run."""
    rng.seed(241)

    def sine(phase: float) -> float:
        return math.sin(phase * 2.0 * math.pi)
    tink = mix(tone(0.4, 1870, 1862, wave_fn=sine, curve=2.6), tone(0.3, 2930, 2915, wave_fn=sine, curve=3.2),
               noise(0.015, 3.0), volumes=[0.5, 0.25, 0.3])
    creak = concat(silence(0.05), lowpass(tone(0.25, 210, 160, wave_fn=saw, curve=1.2, vibrato=0.25), 0.6))
    save("lamp_clink", mix(tink, creak, volumes=[0.8, 0.25]), 0.35)
    tinkles = [concat(silence(0.025 * i), tone(0.14, f, f * 0.98, wave_fn=sine, curve=3.0))
               for i, f in enumerate((3400, 4700, 2900, 5600, 3900, 5100))]
    shatter = mix(bitcrush(noise(0.09, 4.0), 5), *tinkles, volumes=[0.7, 0.2, 0.18, 0.16, 0.14, 0.12, 0.1])
    pop = tone(0.05, 240, 90, wave_fn=saw, curve=3.0)
    save("lamp_break", mix(shatter, pop, volumes=[1.0, 0.45]), 0.45)


def rooster_sounds() -> None:
    """The Rooster (boss 2): its crow (a buzzy synth cock-a-doodle-doo, four notes bending
    up and sliding down, crushed), a sunbeam gathering (a bright shimmer rising under a
    soft whoosh) and striking (a hot blast of noise on a falling chord); a fire tornado
    spinning up (whirling, throbbing noise over a low growl), a solar beam charging (a
    chord climbing to a whine) and firing (a long roaring blaze), a flare wave (a low boom
    with a sizzle running off it) and a dive's spurs hitting the floor (metal on metal).
    Reseeds so these come out the same however they're run."""
    rng.seed(301)
    notes = ((0.12, 520, 640), (0.1, 660, 700), (0.14, 760, 820), (0.42, 820, 520))
    call = concat(*[tone(length, f0, f1, wave_fn=saw, curve=0.6 if k < 3 else 1.4, vibrato=0.05)
                    for k, (length, f0, f1) in enumerate(notes)])
    rasp = mix(call, [s * 0.5 for s in concat(*[tone(length, f0 * 1.5, f1 * 1.5, curve=0.8) for length, f0, f1 in notes])],
               volumes=[0.8, 0.3])
    save("crow", bitcrush(lowpass(rasp, 0.25), 5), 0.5)
    shimmer = mix(*[tone(0.8, f, f * 1.6, wave_fn=saw, curve=0.3, vibrato=0.02) for f in (880, 1320, 1760)],
                  volumes=[0.3, 0.2, 0.15])
    save("sun_warn", mix(lowpass(shimmer, 0.5), sweep_noise(0.8, 0.8, 0.3), volumes=[0.6, 0.5]), 0.3)
    blast = mix(lowpass(noise(0.6, 1.4), 0.3), sweep_noise(0.6, 0.2, 0.8),
                *[tone(0.6, f, f * 0.6, wave_fn=saw, curve=1.6) for f in (440, 660, 880)],
                volumes=[0.8, 0.5, 0.3, 0.2, 0.15])
    save("sunbeam", bitcrush(blast, 6), 0.5)
    whirl = sweep_noise(1.5, 0.82, 0.5)
    whirl = [s * (0.6 + 0.4 * math.sin(i / RATE * 9.0 * math.tau)) for i, s in enumerate(whirl)]
    growl = tone(1.5, 65, 120, wave_fn=saw, curve=0.8, vibrato=0.12)
    save("fire_tornado", bitcrush(mix(whirl, lowpass(growl, 0.6), lowpass(noise(1.5, 1.0), 0.9), volumes=[0.9, 0.35, 0.5]), 6), 0.45)
    climb = mix(*[tone(1.1, f, f * 2.2, wave_fn=saw, curve=0.15, vibrato=0.02) for f in (220, 330, 495)],
                sweep_noise(1.1, 0.9, 0.4), volumes=[0.3, 0.22, 0.16, 0.5])
    save("solar_charge", lowpass(climb, 0.4), 0.35)
    blaze = mix(lowpass(noise(1.1, 0.5), 0.55), sweep_noise(1.1, 0.35, 0.7),
                *[tone(1.1, f, f * 0.8, wave_fn=saw, curve=0.7, vibrato=0.03) for f in (110, 165, 330)],
                volumes=[0.8, 0.55, 0.3, 0.22, 0.14])
    save("solar_beam", bitcrush(blaze, 6), 0.5)
    boom = mix(tone(0.8, 120, 36, wave_fn=saw, curve=1.4), lowpass(noise(0.8, 1.6), 0.8), sweep_noise(0.8, 0.3, 0.75),
               volumes=[0.8, 0.7, 0.35])
    save("solar_wave", bitcrush(boom, 6), 0.55)
    clang = mix(tone(0.22, 1250, 1150, wave_fn=saw, curve=3.0), tone(0.22, 1870, 1760, curve=3.5),
                tone(0.3, 95, 45, curve=1.6), noise(0.08, 3.0), volumes=[0.3, 0.2, 0.8, 0.6])
    save("spur_slam", bitcrush(clang, 5), 0.55)


def hound_sounds() -> None:
    """The Hound's bite: its glowing jaw forming (a low growl climbing under a hot, rising
    hiss), the teeth meeting (a steel trap: a crushed crack and a ringing clang on a low
    thud) and the last bite of its frenzy (the same trap, heavier: a deeper clang and a long
    boom); and its laser gathering (a buzzing whine climbing, stuttering faster as it fills)
    and firing (a heavy, broken-up buzz for as long as the beam runs). Reseeds so these come
    out the same however they're run."""
    rng.seed(311)
    growl = tone(0.6, 70, 130, wave_fn=saw, curve=0.5, vibrato=0.18)
    growl = [s * (0.65 + 0.35 * math.sin(i / RATE * 26.0 * math.tau)) for i, s in enumerate(growl)]
    save("hound_growl", mix(lowpass(growl, 0.5), sweep_noise(0.6, 0.85, 0.35), volumes=[0.9, 0.4]), 0.4)
    trap = mix(noise(0.04, 4.0), tone(0.16, 1480, 1320, wave_fn=saw, curve=3.5), tone(0.14, 2210, 1980, curve=4.0),
               tone(0.2, 140, 50, wave_fn=saw, curve=2.0), volumes=[0.9, 0.3, 0.2, 0.8])
    save("hound_snap", bitcrush(trap, 6), 0.6)
    final = mix(noise(0.07, 3.0), tone(0.3, 880, 760, wave_fn=saw, curve=2.5), tone(0.26, 1320, 1180, curve=3.0),
                tone(0.55, 110, 32, wave_fn=saw, curve=1.6), lowpass(noise(0.45, 1.8), 0.8), volumes=[0.9, 0.3, 0.2, 0.9, 0.5])
    save("hound_snap_final", bitcrush(final, 6), 0.65)

    def gather(t: float) -> float:
        k = t / 1.3
        freq = 60.0 + 200.0 * k * k
        stutter = 1.0 if int(t * (8.0 + 22.0 * k)) % 3 else 0.35
        return stutter * (0.2 + 0.8 * k) * (0.6 * saw(t * freq) + 0.3 * square(t * freq * 1.5)
                                            + 0.3 * k * static())
    save("hound_laser_charge", lowpass(render(1.3, gather), 0.4), 0.4)

    def buzz(t: float) -> float:
        fade = min(1.0, (2.3 - t) / 0.2)
        stutter = 0.55 if int(t * 13.0) % 4 == 3 else 1.0
        wobble = 1.0 + 0.04 * math.sin(t * 40.0)
        return fade * stutter * (0.5 * saw(t * 73.0 * wobble) + 0.35 * square(t * 146.5)
                                 + 0.2 * saw(t * 311.0 * wobble) + 0.3 * static())
    blast = mix(tone(0.35, 260, 40, wave_fn=saw, curve=1.6), noise(0.25, 1.8), volumes=[0.8, 0.9])
    save("hound_laser", bitcrush(mix(lowpass(render(2.3, buzz), 0.3), blast, volumes=[0.7, 0.8]), 5), 0.55)


def bee_sounds() -> None:
    """The Bee (boss 3): its buzz (a thick, beating drone of detuned saws, swelling: rearing
    to sting, and louder calling its drones), a dart (a rising whine with a whoosh), its
    stinger going in (a hard thunk and a short ring), honey lobbed (a wet glug) and splashing
    down (a soft splat), seeds shaken loose (a dry rattle), drinking a planter (a slurping
    gurgle) and being knocked off it (a buzzing yelp over a crack), its stinger laser charging
    (a whine climbing) and firing (a hot, wobbling buzz). Reseeds so these come out
    the same however they're run."""
    rng.seed(321)
    drone = mix(*[tone(0.7, f, f * 1.08, wave_fn=saw, curve=0.5, vibrato=0.06) for f in (180, 184, 362)],
                volumes=[0.5, 0.5, 0.25])
    drone = [s * (0.55 + 0.45 * math.sin(i / RATE * 31.0 * math.tau)) for i, s in enumerate(drone)]
    save("bee_buzz", bitcrush(lowpass(drone, 0.35), 6), 0.4)
    whine = mix(tone(0.32, 300, 900, wave_fn=saw, curve=0.8, vibrato=0.04), sweep_noise(0.32, 0.7, 0.2), volumes=[0.5, 0.7])
    save("bee_sting", bitcrush(whine, 6), 0.45)
    thunk = mix(tone(0.18, 160, 50, wave_fn=saw, curve=2.2), noise(0.05, 3.0), tone(0.25, 1400, 1300, curve=3.5),
                volumes=[0.9, 0.7, 0.2])
    save("bee_stuck", bitcrush(thunk, 5), 0.55)
    glug = concat(tone(0.08, 220, 140, curve=1.4), tone(0.1, 260, 120, curve=1.6))
    save("honey_lob", lowpass(mix(glug, lowpass(noise(0.18, 2.0), 0.6), volumes=[0.8, 0.3]), 0.4), 0.4)
    splat = mix(lowpass(noise(0.16, 2.6), 0.55), tone(0.12, 140, 70, curve=2.0), volumes=[0.8, 0.5])
    save("honey_splat", splat, 0.35)
    rattle = concat(*[mix(noise(0.02, 4.0), tone(0.02, 2000 + k * 300, 1800, curve=3.0), volumes=[0.7, 0.2])
                      + silence(0.02 + 0.01 * (k % 2)) for k in range(7)])
    save("seed_scatter", bitcrush(rattle, 6), 0.35)

    def slurp(t: float) -> float:
        k = t / 1.2
        gurgle = math.sin(t * 9.0 * math.tau) * 0.5 + 0.5
        freq = 90.0 + 60.0 * gurgle
        return (0.4 + 0.6 * gurgle) * min(1.0, (1.2 - t) / 0.2) * (0.6 * saw(t * freq) + 0.25 * static()) * (0.6 + 0.4 * k)
    save("bee_drain", lowpass(render(1.2, slurp), 0.3), 0.4)
    yelp = mix(tone(0.3, 700, 260, wave_fn=saw, curve=1.2, vibrato=0.08), noise(0.06, 3.0), tone(0.2, 120, 50, curve=2.0),
               volumes=[0.5, 0.7, 0.6])
    save("bee_drain_break", bitcrush(yelp, 5), 0.5)

    def whine(t: float) -> float:
        k = t / 1.0
        freq = 165.0 + 300.0 * k * k
        return (0.2 + 0.8 * k) * (0.55 * saw(t * freq) + 0.3 * square(t * freq * 0.5) + 0.15 * k * static())
    save("bee_laser_charge", lowpass(render(1.0, whine), 0.45), 0.35)

    def beam(t: float) -> float:
        fade = min(1.0, (0.9 - t) / 0.15)
        wobble = 1.0 + 0.05 * math.sin(t * 44.0)
        return fade * (0.45 * saw(t * 330.0 * wobble) + 0.3 * square(t * 165.0) + 0.25 * static())
    blast = mix(tone(0.2, 900, 300, wave_fn=saw, curve=1.6), noise(0.12, 2.5), volumes=[0.6, 0.7])
    save("bee_laser", bitcrush(mix(lowpass(render(0.9, beam), 0.35), blast, volumes=[0.7, 0.7]), 6), 0.5)


def monkey_sounds() -> None:
    """The Monkey (boss 4): a pillow flung (a soft whoosh) and its thump (a muffled poof),
    furniture hauled up (a strained creak) and crashing down (splintering wood over a thud),
    its yawn (a long, low groan sinking, breathy), rolling (a rumbling tumble), bumping the
    wall (a heavy thud), a snore (a slow, buzzy purr), woken in a temper (a gruff bark), and
    its blankets wrapping (a wet squelch) and letting go (a sticky peel). Reseeds so these
    come out the same however they're run."""
    rng.seed(4404)
    save("monkey_whoosh", lowpass(sweep_noise(0.28, 0.25, 0.7), 0.5), 0.35)
    save("monkey_poof", lowpass(mix(noise(0.16, 2.2), tone(0.14, 150, 80, curve=2.0), volumes=[0.6, 0.5]), 0.3), 0.4)
    creak = mix(tone(0.5, 90, 70, wave_fn=saw, curve=0.7, vibrato=0.3), lowpass(noise(0.5, 0.8), 0.4), volumes=[0.5, 0.3])
    save("monkey_heave", bitcrush(lowpass(creak, 0.5), 6), 0.4)
    crack = concat(*[mix(noise(0.03, 3.5), tone(0.04, 900 - k * 120, 300, curve=2.5), volumes=[0.8, 0.3]) + silence(0.01 * (k % 3))
                     for k in range(6)])
    save("monkey_crash", bitcrush(mix(crack, tone(0.35, 110, 40, wave_fn=saw, curve=2.0), lowpass(noise(0.4, 1.6), 0.5),
                                      volumes=[0.7, 0.8, 0.4]), 5), 0.6)

    def groan(t: float) -> float:
        k = t / 1.6
        freq = 150.0 - 70.0 * k
        fade = min(1.0, t / 0.2) * min(1.0, (1.6 - t) / 0.3)
        return fade * (0.55 * saw(t * freq) + 0.25 * square(t * freq * 0.5) + 0.3 * static() * (0.3 + 0.7 * k))
    save("monkey_yawn", lowpass(render(1.6, groan), 0.3), 0.45)

    def tumble(t: float) -> float:
        bump = 0.5 + 0.5 * math.sin(t * 7.0 * math.tau)
        return min(1.0, (0.9 - t) / 0.2) * bump * (0.6 * saw(t * 55.0) + 0.4 * static())
    save("monkey_roll", lowpass(render(0.9, tumble), 0.25), 0.45)
    save("monkey_bump", mix(tone(0.3, 80, 35, wave_fn=saw, curve=2.4), noise(0.08, 3.0), volumes=[0.9, 0.5]), 0.6)

    def purr(t: float) -> float:
        k = t / 1.2
        breath = math.sin(k * math.pi)
        buzz = 0.5 + 0.5 * math.sin(t * 26.0 * math.tau)
        return breath * buzz * (0.6 * saw(t * 70.0) + 0.3 * static())
    save("monkey_snore", lowpass(render(1.2, purr), 0.25), 0.35)
    bark = mix(tone(0.25, 210, 120, wave_fn=saw, curve=1.4, vibrato=0.15), tone(0.25, 105, 60, wave_fn=square, curve=1.4),
               noise(0.05, 3.0), volumes=[0.6, 0.4, 0.4])
    save("monkey_grumble", bitcrush(bark, 5), 0.5)
    squelch = mix(lowpass(noise(0.3, 1.8), 0.35), tone(0.3, 120, 60, curve=1.2, vibrato=0.4), volumes=[0.7, 0.5])
    save("blanket_wrap", squelch, 0.45)
    save("blanket_peel", lowpass(mix(sweep_noise(0.2, 0.3, 0.6), tone(0.12, 300, 500, curve=1.0), volumes=[0.6, 0.3]), 0.5), 0.35)


def worm_sounds() -> None:
    """The Worm: the floor heaving where it's about to come up (a low grinding rumble of
    plating under a rising, crackling buzz), bursting out to leap (a crunch of metal and a
    chittering glitch whoosh), and digging back in (a quick falling scrape and a dull
    thud). Reseeds so these come out the same however they're run."""
    rng.seed(733)
    grind = lowpass(mix(tone(0.7, 48, 70, wave_fn=saw, curve=0.9, vibrato=0.2), noise(0.7, 0.9),
                        volumes=[0.7, 0.5]), 0.8)
    buzz = bitcrush(tone(0.7, 180, 420, curve=0.6, vibrato=0.1), 4)
    save("worm_rumble", mix(grind, buzz, volumes=[0.9, 0.18]), 0.45)
    crunch = bitcrush(mix(noise(0.12, 2.5), tone(0.12, 160, 60, curve=2.0), volumes=[0.8, 0.6]), 5)
    chitter = glitch_cascade(0.3, 700, 1500, step=0.02)
    save("worm_burst", mix(crunch, chitter, sweep_noise(0.3, 0.8, 0.4), volumes=[0.8, 0.25, 0.5]), 0.5)
    scrape = mix(sweep_noise(0.22, 0.4, 0.9), tone(0.22, 300, 90, wave_fn=saw, curve=1.4), volumes=[0.7, 0.3])
    save("worm_dig", concat(scrape, mix(tone(0.1, 90, 50, curve=2.0), lowpass(noise(0.1, 2.5), 0.7),
                                        volumes=[0.7, 0.5])), 0.45)


def minigame_sounds() -> None:
    """Bosses' minigames (scenes/minigames/): the virus's pop-up opening (an old computer's
    error honk: a crushed click, a note and a lower one), and the vector screen's blips:
    something forming (a short rising chirp), striking (a click and a falling zap), the
    minigame lost (a harsh buzz sinking away) and won (three quick rising notes). Reseeds so
    they come out the same however they're run."""
    rng.seed(733)
    save("popup", bitcrush(concat(mix(tone(0.07, 620, 620, curve=0.4), noise(0.02, 3.0), volumes=[0.8, 0.5]),
                                  tone(0.16, 440, 430, curve=0.9)), 4), 0.4)
    save("vector_warn", tone(0.09, 520, 1040, curve=1.2), 0.25)
    save("vector_snap", bitcrush(mix(noise(0.03, 4.0), tone(0.09, 1400, 300, wave_fn=saw, curve=2.0),
                                     volumes=[0.7, 0.6]), 5), 0.4)
    save("vector_lost", bitcrush(mix(tone(0.42, 300, 55, wave_fn=saw, curve=1.2, vibrato=0.1), noise(0.12, 2.0),
                                     volumes=[0.8, 0.5]), 4), 0.5)
    save("vector_won", concat(tone(0.06, 660, 660, curve=0.5), tone(0.06, 880, 880, curve=0.5),
                              tone(0.14, 1320, 1320, curve=1.5)), 0.3)
    # A point scored in a game room (a crumb eaten): one tiny high pip.
    save("vector_blip", tone(0.04, 1240, 1560, curve=0.8), 0.2)
    # A shot fired in a game room (the airlock's shooters): a short falling zap.
    save("vector_zap", tone(0.06, 1500, 420, wave_fn=saw, curve=1.6), 0.2)


def owl_pelle_sounds() -> None:
    """Owl Pellê Productions' intro (scenes/ui/owl_pelle_intro.gd): a letter of the name landing
    (a square blip with a tick of noise, pitched up a scale by the intro), PRODUCTIONS' letters (a
    tiny high pip), the circumflex (a little two-note ting), a bone landing (a crushed woodblock
    clack), the skull (a deeper thock), the jaw shutting (clack-clack) and the owl's hoot at the end
    (two soft triangle notes, the second long and sagging). Reseeds so they come out the same
    however they're run."""
    rng.seed(2525)

    def triangle(phase: float) -> float:
        return 4.0 * abs((phase % 1.0) - 0.5) - 1.0

    def clack(pitch: float, length: float = 0.05) -> list:
        return lowpass(bitcrush(mix(lowpass(noise(0.012, 4.0), 0.6), tone(length, pitch, pitch * 0.62, wave_fn=triangle, curve=3.0),
                                    tone(length, pitch, pitch * 0.62, curve=3.0),
                                    volumes=[0.5, 0.6, 0.25]), 5), 0.55)

    # (all kept soft above a few kHz: the intro climbs these up to two octaves)
    save("intro_letter", lowpass(mix(lowpass(noise(0.015, 4.0), 0.7),
                                     concat(tone(0.025, 784, 784, curve=0.3), tone(0.1, 392, 390, curve=1.4)),
                                     volumes=[0.3, 0.8]), 0.6), 0.32)
    save("intro_letter_small", lowpass(tone(0.05, 784, 800, wave_fn=triangle, curve=1.6), 0.4), 0.18)
    save("intro_accent", lowpass(concat(tone(0.04, 1047, 1047, wave_fn=triangle, curve=0.5),
                                        tone(0.16, 1568, 1568, wave_fn=triangle, curve=1.8)), 0.4), 0.25)
    save("intro_bone", clack(620.0), 0.3)
    save("intro_skull", lowpass(bitcrush(mix(tone(0.16, 260, 110, curve=2.0), lowpass(noise(0.05, 3.0), 0.6), clack(420.0, 0.08),
                                             volumes=[0.7, 0.4, 0.6]), 5), 0.55), 0.45)
    save("intro_jaw", concat(clack(820.0, 0.04), silence(0.05), clack(860.0, 0.06)), 0.3)
    save("intro_hoot", lowpass(concat(tone(0.2, 415, 392, wave_fn=triangle, curve=0.7, vibrato=0.015), silence(0.13),
                                      tone(0.6, 415, 349, wave_fn=triangle, curve=0.9, vibrato=0.025)), 0.5), 0.4)


if __name__ == "__main__":
    save("swing", mix(sweep_noise(0.14, 0.3, 0.85), tone(0.14, 900, 300, saw), volumes=[1.0, 0.15]), 0.45)
    save("hit", bitcrush(mix(tone(0.09, 240, 90), noise(0.03, 3.0), volumes=[0.8, 0.6]), 5), 0.6)
    save("enemy_die", bitcrush(mix(glitch_cascade(0.35, 900, 120), noise(0.35, 2.5), volumes=[0.7, 0.35]), 4), 0.55)
    save("player_hurt", mix(tone(0.3, 330, 80, vibrato=0.08, curve=1.5), noise(0.06), volumes=[0.8, 0.5]), 0.6)
    save("dash", mix(sweep_noise(0.16, 0.9, 0.4), tone(0.16, 220, 620, curve=1.5), volumes=[1.0, 0.12]), 0.45)
    save("door_lock", bitcrush(concat(
        mix(tone(0.05, 110, 80), noise(0.02), volumes=[0.9, 0.5]), silence(0.06),
        mix(tone(0.08, 85, 55), noise(0.03), volumes=[0.9, 0.5])), 5), 0.6)
    save("door_open", concat(tone(0.09, 440, 440, curve=0.6), tone(0.16, 660, 680, curve=1.5)), 0.35)
    save("teleport", lowpass(mix(tone(1.0, 620, 50, vibrato=0.15, curve=0.8), sweep_noise(1.0, 0.6, 0.97),
                                 volumes=[0.7, 0.5]), 0.3), 0.55)
    save("ui_move", tone(0.03, 1200, 1100, curve=1.0), 0.18)
    # (The characters' speech chirps come from tools/generate_voices.py.)
    # Biome ambience loops (8s). Mechanical: soft machine hum. Corroded: lower,
    # detuned (beating) drone, rumble, coolant drips and a faint heartbeat underneath.
    save("amb_mechanical", ambience(8.0, [(60.0, 0.5), (120.0, 0.18), (240.25, 0.05)], 0.12, 0, 0.0, 1), 0.35)
    save("amb_corroded", ambience(8.0, [(41.25, 0.55), (41.875, 0.45), (82.5, 0.12)], 0.3, 6, 2.0, 2), 0.4)
    save("buy", concat(tone(0.05, 880, 880, curve=0.4), tone(0.05, 1320, 1320, curve=0.4),
                        tone(0.12, 1760, 1760, curve=1.5)), 0.3)
    save("deny", bitcrush(tone(0.22, 140, 120, curve=0.5), 4), 0.35)
    save("spit", bitcrush(mix(tone(0.13, 520, 160, curve=1.6), noise(0.08, 2.0), volumes=[0.7, 0.5]), 5), 0.4)
    save("parry", mix(tone(0.18, 2400, 2600, wave_fn=saw, curve=2.5), tone(0.18, 3600, 3900, curve=3.0),
                      volumes=[0.5, 0.25]), 0.25)
    save("parry_success", mix(tone(0.35, 620, 600, curve=2.2), tone(0.35, 930, 900, curve=2.4),
                              tone(0.35, 1550, 1500, wave_fn=saw, curve=3.0), noise(0.04, 3.0),
                              volumes=[0.5, 0.4, 0.3, 0.6]), 0.6)
    save("ui_select", concat(tone(0.04, 660, 660, curve=0.5), tone(0.06, 990, 990)), 0.3)
    new_sounds()
    platform_sounds()
    story_sounds()
    lock_sounds()
    feedback_sounds()
    warp_sounds()
    laser_sounds()
    variety_sounds()
    elevator_sounds()
    status_sounds()
    virus_sounds()
    gravity_status_sounds()
    guard_sounds()
    weapon_sounds()
    ui_sounds()
    landing_sounds()
    lamp_sounds()
    solarium_sounds()
    greenhouse_sounds()
    living_sounds()
    core_sounds()
    recursheol_sounds()
    rooster_sounds()
    hound_sounds()
    bee_sounds()
    monkey_sounds()
    worm_sounds()
    minigame_sounds()
    owl_pelle_sounds()
