"""Generates the characters' speech chirps into assets/audio/voice/.

Run from the project root:  python tools/generate_voices.py [bank ...]   (--list, --stats)

The characters speak an imaginary machine language: short synthesized soundbytes, one per
syllable. A voice is a bank of fifteen of them, <bank>_<shape>_<colour>.wav, plus a
<bank>_tick.wav for voices that tick on their consonants:

  shape    what the syllable's first consonant makes of it (SHAPES): a plain boop, a blip
           with a pop of pitch on its front, a zwip that sweeps up into the note, a slow
           murmured hum, a trill stepping between two notes
  colour   which vowel it carries (COLOURS): open, bright or round

The game (DialogueVoice) picks the soundbyte from the letters and pitches it into a
melody, so what's made here is the character's own synthesizer: its waveform, how it
starts a sound, whether it purrs or growls, how clean or broken it is. Gentle voices are
pure tones with consonant partners (a fifth, an octave), soft air and quiet taps; darker
ones are overdriven, crushed or ring modulated, with a tritone or a minor second in them.

Every soundbyte is levelled to the same loudness as the ear hears it (LOUDNESS), so a
voice's volume is set in its .tres, not here. Pure standard library; the noise is seeded
per file, so the output is repeatable. `--stats` prints each file's length, peak,
loudness and brightness (needs numpy; nothing else does).

The gentle voices' home notes (`f0`) all come from one pentatonic key, A C D E G, and
their scales in resources/dialogue/voices/ keep to it, so they stay in tune together; the
darker voices' scales step out of it on purpose.
"""
import math
import os
import random
import struct
import sys
import wave
import zlib
from pathlib import Path

RATE = 44100
OUT = Path(os.environ.get("VOICE_OUT") or "out/voice")  # (game-kit: set VOICE_OUT to write into your game)
## The soundbytes of a bank (kept in step with DialogueVoice.SHAPES / COLOURS).
SHAPES = ("boop", "blip", "zwip", "hum", "trill")
COLOURS = ("a", "i", "u")
## Each colour's formants: (Hz, strength). What makes an "a" an "a" in a harmonic voice.
FORMANTS = {
    "a": ((800, 1.0), (1200, 0.9), (2600, 0.5)),
    "i": ((320, 1.0), (2200, 0.9), (3000, 0.6)),
    "u": ((340, 1.0), (780, 0.8), (2300, 0.3)),
}
## ...and what it does to an FM voice's brightness (its index) and to the harmonics' tilt.
COLOUR_INDEX = {"a": 1.0, "i": 1.6, "u": 0.55}
COLOUR_TILT = {"a": 0.0, "i": -0.15, "u": 0.3}
## Open vowels run a little long, closed ones a little short.
COLOUR_LENGTH = {"a": 1.06, "i": 0.94, "u": 1.0}
## What a harmonic keeps between the formants (so the note itself is always heard).
FORMANT_FLOOR = 0.4
## Harmonic gains are worked out once every this many samples.
CONTROL = 32
## The level every soundbyte is brought to (dB below full scale, as the ear hears it) and
## the highest peak allowed.
LOUDNESS = -20.0
PEAK = 0.9
## A blip's pop of pitch dies away over this long; a zwip's sweep takes this share of it.
POP_TIME = 0.006
SWEEP_SHARE = 0.45
## A hum's murmur: (Hz, semitones).
MURMUR = (14.0, 0.3)

A2, D3, E3, G3, A3, C4, D4, E4, G4, A4, C5, E5, G5 = (
    110.0, 146.83, 164.81, 196.0, 220.0, 261.63, 293.66, 329.63, 392.0, 440.0, 523.25, 659.26, 783.99)

## bank -> its recipe.
## The note:
##   f0        the home note, Hz                length   seconds
##   attack    seconds to full (soft starts are longer)
##   hold      share of the rest held at full before it dies away
##   decay     how it dies away (higher = pluckier)
##   glide     the pitch in semitones at the start, middle and end (every soundbyte's bend)
##   vibrato   (Hz, semitones): the pitch wobbling
## The oscillator (a stack of harmonics, an FM pair, or both):
##   tilt      how fast the harmonics fall off (1 = brassy, 3 = nearly a pure tone); none = no stack
##   odd       0..1: how far the even harmonics are taken out (1 = a square or triangle)
##   mouth     the size of the mouth: over 1 a smaller creature (formants move up)
##   vowels    0..1: how strongly the colours' formants shape the stack
##   lean      (colour, share): every colour pulled toward this one
##   body      (Hz, strength): a resonance of its own in every colour
##   top       harmonics fade out above this, Hz
##   fm        (ratio, index, seconds, mix): a sine bent by another at `ratio` times its
##             pitch; the index (brightness) dies away over `seconds`; `mix` of it against
##             the stack. Whole ratios ring like glass and tines.
##   partner   (semitones, amount): a second quiet tone beside it. 7 or 12 is sweet,
##             1 or 6 is sour, a fraction beats like a cheap speaker.
##   strike    (ratio, amount, seconds): a struck partial at the start (a bell, a tine)
## What happens to it:
##   tremolo   (Hz, depth): the loudness fluttering (a purr, a growl)
##   ring      (Hz, depth): ring modulation, a buzz that doesn't follow the note
##   click     how much of a tick is on its front
##   air       how much breath (noise) is in it
##   band      (low Hz, high Hz): heard through a small speaker
##   drive     soft clipping (0 = clean, 2 = warm and pushed)
##   crush     (hold, bits): sample rate and bit depth taken down (a cheap chip)
##   dull      a low-pass over everything at the end, Hz
##   echo      (seconds, gain, semitones): a fainter copy after it, shifted in pitch
## Its soundbytes:
##   pop       a blip's pop of pitch, semitones      sweep   how far below a zwip starts
##   trill     (semitones, seconds): the trill's other note and how long each step lasts
##   tick      (Hz, seconds, noise): its consonant tick, if it has one
BANKS = {
    # --- gentle -------------------------------------------------------------------------
    # Narration and anyone with no voice of their own: a soft tick of text arriving.
    "narrator": dict(f0=A4, length=0.05, attack=0.004, decay=2.6, tilt=1.7, vowels=0.3, top=3600,
                     click=0.06, pop=3.0, sweep=2.0, trill=(2.0, 0.018)),
    # Nine, the cat: a soft purring mrr that turns up, a fifth humming over it, breath in it.
    "cat": dict(f0=D4, length=0.1, attack=0.014, hold=0.15, decay=1.6, glide=(-1.2, 0.3, 0.8),
                tilt=1.35, odd=0.6, mouth=1.3, vowels=0.5, body=(1100.0, 0.5), top=4200,
                partner=(7.0, 0.14), tremolo=(26.0, 0.45), air=0.07, dull=5500.0,
                pop=5.0, sweep=4.0, trill=(3.0, 0.03)),
    # Kravi, the crow: struck glass, dry and falling, with a ghost of itself an octave up.
    "crow": dict(f0=A3, length=0.11, attack=0.005, hold=0.1, decay=1.8, glide=(0.6, 0.0, -1.2),
                 tilt=1.3, odd=0.5, mouth=1.1, vowels=0.4, top=4000, fm=(2.0, 2.4, 0.05, 0.65),
                 strike=(4.0, 0.12, 0.02), air=0.07, dull=6000.0, echo=(0.085, 0.32, 12.0),
                 pop=4.0, sweep=5.0, trill=(5.0, 0.034)),
    # Dally, the sleepy raccoon: a slow warm bubble that swells up and settles.
    "dally": dict(f0=E4, length=0.15, attack=0.026, hold=0.2, decay=1.3, glide=(-4.0, 0.0, -1.0),
                  vibrato=(5.0, 0.15), tilt=1.9, vowels=0.4, lean=("u", 0.3), body=(900.0, 0.5), top=3400,
                  fm=(1.0, 1.0, 0.2, 0.5), partner=(12.0, 0.06), air=0.04,
                  pop=3.0, sweep=7.0, trill=(4.0, 0.045)),
    # Tally, his twin the quartermaster: a bead on an abacus, exact, with ticks between.
    "raccoon": dict(f0=E5, length=0.07, attack=0.002, decay=3.0, tilt=2.2, vowels=0.4, top=5000,
                    fm=(4.0, 1.1, 0.014, 0.6), click=0.14, dull=6500.0,
                    pop=4.0, sweep=3.0, trill=(5.0, 0.02), tick=(2000.0, 0.018, 0.25)),
    # Patch, the dog: an eager little chip yip that jumps up.
    "dog": dict(f0=G4, length=0.09, attack=0.005, hold=0.1, decay=1.7, glide=(-2.5, 0.5, 1.5),
                tilt=1.0, odd=0.9, mouth=1.1, vowels=0.3, top=4600, partner=(12.0, 0.08), dull=5500.0,
                pop=7.0, sweep=7.0, trill=(4.0, 0.025)),
    # Rivet, the mole: a music box tine with a wobble, and a ratchet's clicks.
    "mole": dict(f0=G5, length=0.09, attack=0.003, hold=0.05, decay=2.2, glide=(-0.6, 0.5, -0.3),
                 vibrato=(13.0, 0.3), tilt=2.0, vowels=0.3, top=5500, fm=(3.0, 1.1, 0.025, 0.7),
                 strike=(5.4, 0.12, 0.012), dull=6500.0,
                 pop=5.0, sweep=5.0, trill=(7.0, 0.022), tick=(2600.0, 0.012, 0.3)),
    # --- plain --------------------------------------------------------------------------
    # HOUND'S JOURNAL: the dog before the virabies, clean and measured, a stylus tapping.
    "journal": dict(f0=E3, length=0.08, attack=0.006, hold=0.1, decay=1.9, glide=(0.4, 0.0, -0.6),
                    tilt=1.1, odd=0.7, mouth=0.9, vowels=0.4, body=(800.0, 0.9), top=3600,
                    band=(200.0, 6000.0), click=0.08,
                    pop=4.0, sweep=4.0, trill=(3.0, 0.03), tick=(1300.0, 0.016, 0.6)),
    # SHIP LOG: the ship's computer, a cold square blip, data bursts and relay ticks.
    "terminal": dict(f0=E5, length=0.048, attack=0.002, hold=0.5, decay=1.2, tilt=1.1, odd=1.0, vowels=0.15,
                     top=4600, click=0.08, dull=5500.0,
                     pop=12.0, sweep=12.0, trill=(7.0, 0.012), tick=(2400.0, 0.01, 0.5)),
    # --- darker -------------------------------------------------------------------------
    # THE HOUND: a deep growl, overdriven, a tritone over it.
    "hound": dict(f0=A2, length=0.14, attack=0.018, hold=0.2, decay=1.4, glide=(0.5, 0.0, -1.0),
                  tilt=0.7, mouth=0.82, vowels=0.4, body=(700.0, 1.0), top=3600, band=(250.0, 6000.0),
                  partner=(18.0, 0.1), tremolo=(34.0, 0.5), air=0.06,
                  drive=3.5, dull=4500.0,
                  pop=3.0, sweep=4.0, trill=(1.0, 0.04)),
    # Sheriff Owlbot: a cold hollow hoo with a bell that's slightly off, a two-tone siren
    # for a trill, a relay's clicks.
    "owl": dict(f0=D3, length=0.16, attack=0.03, hold=0.25, decay=1.5, glide=(0.3, 0.1, -0.5),
                tilt=1.05, odd=0.9, mouth=0.9, vowels=0.35, lean=("u", 0.6), body=(700.0, 0.7), top=3000,
                band=(180.0, 6000.0), strike=(2.9, 0.16, 0.08), partner=(13.0, 0.05),
                pop=2.0, sweep=3.0, trill=(6.0, 0.055), tick=(700.0, 0.025, 0.2)),
    # R-4 and R-2, the rats: a dry squeak off a cheap chip, falling away, and a tsk.
    "rat": dict(f0=C5, length=0.06, attack=0.004, decay=2.0, glide=(1.5, 0.0, -2.5),
                tilt=0.85, odd=0.6, mouth=1.5, vowels=0.4, lean=("i", 0.3), body=(1600.0, 0.4), top=4800,
                click=0.1, crush=(5, 5), dull=5200.0,
                pop=5.0, sweep=5.0, trill=(3.0, 0.018), tick=(1500.0, 0.012, 0.7)),
    # Saul R. Burgerberger: a showman's brass through a cheap radio, a little out of tune.
    "saul": dict(f0=G3, length=0.1, attack=0.006, hold=0.2, decay=1.5, glide=(-1.0, 0.8, 0.0),
                 vibrato=(6.5, 0.25), tilt=0.8, vowels=0.6, top=3200, partner=(0.4, 0.4),
                 air=0.06, band=(500.0, 3200.0), drive=2.8, crush=(3, 7), dull=5000.0,
                 pop=5.0, sweep=7.0, trill=(4.0, 0.03)),
    # The Bee (boss): a buzzing drone, its wings beating through every note.
    "bee": dict(f0=A3, length=0.1, attack=0.012, hold=0.3, decay=1.3, glide=(-0.5, 0.3, 0.0),
                tilt=0.7, mouth=1.2, vowels=0.4, body=(900.0, 0.4), top=4200, band=(200.0, 6000.0),
                ring=(110.0, 0.6), drive=2.6, dull=5200.0,
                pop=4.0, sweep=5.0, trill=(1.0, 0.02)),
    # The Rooster (boss): an overdriven crow that leaps up and falls back, a tritone in it.
    "rooster": dict(f0=E4, length=0.095, attack=0.006, hold=0.15, decay=1.6, glide=(-3.0, 2.0, -1.0),
                    vibrato=(9.0, 0.2), tilt=0.8, odd=0.5, mouth=1.15, vowels=0.4, lean=("a", 0.3),
                    body=(1200.0, 0.4), top=4600, drive=2.8, dull=5600.0,
                    pop=6.0, sweep=8.0, trill=(6.0, 0.024)),
}


def envelope(attack: float, hold: float, decay: float, t: float, length: float) -> float:
    """A rounded attack, a hold, then a curved fall to silence at `length`."""
    if t < attack:
        return 0.5 - 0.5 * math.cos(math.pi * t / attack)
    rest = length - attack
    held = hold * rest
    if t < attack + held:
        return 1.0
    return max(0.0, 1.0 - (t - attack - held) / max(rest - held, 1e-6)) ** decay


def glide_at(glide: tuple, u: float) -> float:
    """The curve through the glide's start (u 0), middle (0.5) and end (1)."""
    a, b, c = glide
    return a * 2.0 * (u - 0.5) * (u - 1.0) - b * 4.0 * u * (u - 1.0) + c * 2.0 * u * (u - 0.5)


def formants_for(v: dict, colour: str) -> list:
    """The colour's formants at this mouth's size, leaning toward the voice's own colour."""
    own = FORMANTS[colour]
    lean_colour, share = v.get("lean", (colour, 0.0))
    toward = FORMANTS[lean_colour]
    mouth = v.get("mouth", 1.0)
    shaped = [((f + (g - f) * share) * mouth, a + (b - a) * share) for (f, a), (g, b) in zip(own, toward)]
    return shaped + ([v["body"]] if "body" in v else [])


def harmonic_gain(v: dict, formants: list, tilt: float, k: int, f: float) -> float:
    gain = k ** -tilt
    if k % 2 == 0:
        gain *= 1.0 - v.get("odd", 0.0)
    colour = FORMANT_FLOOR
    for centre, strength in formants:
        width = 110.0 + 0.08 * centre
        colour += strength * math.exp(-0.5 * ((f - centre) / width) ** 2)
    gain *= 1.0 + (colour - 1.0) * v.get("vowels", 1.0)
    gain /= 1.0 + (f / v["top"]) ** 4
    if "band" in v:
        low = (f / v["band"][0]) ** 2
        gain *= low / math.sqrt(1.0 + low * low)
        gain /= math.sqrt(1.0 + (f / v["band"][1]) ** 4)
    return gain


def one_pole(samples: list, cutoff: float, high: bool) -> list:
    """A one-pole low-pass (or, `high`, what it leaves out)."""
    k = 1.0 - math.exp(-2.0 * math.pi * cutoff / RATE)
    out, low = [], 0.0
    for s in samples:
        low += (s - low) * k
        out.append(s - low if high else low)
    return out


def loudness(samples: list) -> float:
    """How loud the ear takes it, in dB: its level through an A-weighting's low end (which
    is what matters for sounds this dark), counted over its loud part only, with a little
    of the plain level mixed back so deep voices aren't pushed too far."""
    def gated(signal: list) -> float:
        block = RATE // 200
        powers = [sum(s * s for s in signal[i:i + block]) / block for i in range(0, len(signal) - block + 1, block)]
        loud = [p for p in powers if p >= max(powers) * 0.25]
        return 10.0 * math.log10(max(sum(loud) / len(loud), 1e-12))
    weighted = one_pole(one_pole(samples, 107.7, True), 737.9, True)
    return 0.7 * (gated(weighted) + 2.0) + 0.3 * gated(samples)


def levelled(samples: list) -> list:
    """No DC, no click at either end, and LOUDNESS loud (under PEAK)."""
    n = len(samples)
    mean = sum(samples) / n
    out = [s - mean for s in samples]
    fade = min(int(0.003 * RATE), n // 4)
    quick = max(int(0.0005 * RATE), 1)
    for i in range(fade):
        out[i] *= min(1.0, (i + 1) / quick)
        out[n - 1 - i] *= i / fade
    gain = 10.0 ** ((LOUDNESS - loudness(out)) / 20.0)
    gain = min(gain, PEAK / max(abs(s) for s in out))
    return [s * gain for s in out]


def finish(v: dict, samples: list) -> list:
    """What happens to a voice's sound after it's made: pushed, crushed, dulled, echoed."""
    out = samples
    if v.get("drive", 0.0) > 0.0:
        peak = max(abs(s) for s in out) or 1.0
        out = [math.tanh(s / peak * v["drive"]) / math.tanh(v["drive"]) for s in out]
    if "crush" in v:
        hold, bits = v["crush"]
        peak = max(abs(s) for s in out) or 1.0
        steps = 2 ** (bits - 1)
        out = [round(out[i - i % hold] / peak * steps) / steps for i in range(len(out))]
    if "dull" in v:
        out = one_pole(one_pole(out, v["dull"], False), v["dull"], False)
    if "echo" in v:
        delay, gain, semitones = v["echo"]
        step = 2.0 ** (semitones / 12.0)
        ghost = []
        position = 0.0
        while position < len(out) - 1:
            i = int(position)
            ghost.append(out[i] + (out[i + 1] - out[i]) * (position - i))
            position += step
        ghost = one_pole(ghost, 3500.0, False)
        start = int(delay * RATE)
        out = out + [0.0] * max(0, start + len(ghost) - len(out))
        for i, s in enumerate(ghost):
            out[start + i] += s * gain
    return out


def syllable(name: str, shape: str, colour: str) -> list:
    v = BANKS[name]
    rng = random.Random(zlib.crc32(f"{name}_{shape}_{colour}".encode()))
    length = v["length"] * COLOUR_LENGTH[colour]
    attack = v["attack"]
    hold = v.get("hold", 0.0)
    decay = v.get("decay", 2.0)
    tilt = v.get("tilt", 0.0) + COLOUR_TILT[colour]
    click = v.get("click", 0.0)
    brightness = COLOUR_INDEX[colour]
    pop = sweep = hiss = murmur = 0.0
    trill, trill_time = 0.0, 1.0
    if shape == "blip":
        length *= 0.8
        attack = max(attack * 0.4, 0.002)
        decay += 0.5
        pop = v.get("pop", 6.0)
        click = click * 1.5 + 0.04
    elif shape == "zwip":
        attack *= 1.2
        sweep = v.get("sweep", 5.0)
        hiss = 0.05 + v.get("air", 0.0)
    elif shape == "hum":
        length *= 1.25
        attack = min(attack * 2.5, length * 0.4)
        tilt += 0.4
        brightness *= 0.6
        murmur = MURMUR[1]
    elif shape == "trill":
        length *= 1.15
        hold = max(hold, 0.4)
        trill, trill_time = v.get("trill", (4.0, 0.028))
    n = int(length * RATE)
    glide = v.get("glide", (0.0, 0.0, 0.0))
    vibrato_rate, vibrato = v.get("vibrato", (0.0, 0.0))
    tremolo_rate, tremolo = v.get("tremolo", (0.0, 0.0))
    ratio, index, index_time, fm_mix = v.get("fm", (1.0, 0.0, 1.0, 0.0))
    if "tilt" not in v:
        fm_mix = 1.0
    partner_st, partner = v.get("partner", (0.0, 0.0))
    ring_hz, ring = v.get("ring", (0.0, 0.0))
    formants = formants_for(v, colour)
    lowest = v["f0"] * 2.0 ** ((min(glide) - sweep) / 12.0)
    count = max(1, int(min(v.get("top", 4000) * 2.0, RATE * 0.45) / lowest)) if fm_mix < 1.0 else 0
    gains = [0.0] * (count + 1)
    stack, bent, beside, amps = [], [], [], []
    phase = partner_phase = 0.0
    for i in range(n):
        t = i / RATE
        semitones = (glide_at(glide, i / max(n - 1, 1)) + pop * math.exp(-t / POP_TIME)
                     - sweep * max(0.0, 1.0 - t / (SWEEP_SHARE * length)) ** 2
                     + (trill if int(t / trill_time) % 2 == 1 else 0.0)
                     + murmur * math.sin(2.0 * math.pi * MURMUR[0] * t)
                     + vibrato * math.sin(2.0 * math.pi * vibrato_rate * t))
        f = v["f0"] * 2.0 ** (semitones / 12.0)
        phase += f / RATE
        partner_phase += f * 2.0 ** (partner_st / 12.0) / RATE
        x = 2.0 * math.pi * phase
        if count > 0:
            if i % CONTROL == 0:
                for k in range(1, count + 1):
                    gains[k] = harmonic_gain(v, formants, tilt, k, k * f) if k * f < RATE * 0.45 else 0.0
            # sin(k x) for every k from two multiplies each (Chebyshev's recurrence).
            twice_cos = 2.0 * math.cos(x)
            before, now, total = 0.0, math.sin(x), 0.0
            for k in range(1, count + 1):
                total += gains[k] * now
                before, now = now, twice_cos * now - before
            stack.append(total)
        if fm_mix > 0.0:
            # (a zwip starts brighter, like the hiss on its front)
            depth = index * brightness * (0.3 + 0.7 * math.exp(-t / index_time)) * (1.0 + 8.0 * hiss * math.exp(-t / 0.02))
            bent.append(math.sin(x + depth * math.sin(ratio * x)))
        beside.append(math.sin(2.0 * math.pi * partner_phase))
        amp = envelope(attack, hold, decay, t, length)
        if tremolo > 0.0:
            amp *= 1.0 - tremolo * (0.5 - 0.5 * math.cos(2.0 * math.pi * tremolo_rate * t))
        if ring > 0.0:
            amp *= 1.0 - ring + ring * math.sin(2.0 * math.pi * ring_hz * t)
        amps.append(amp)
    peak = max((abs(s) for s in stack), default=1.0) or 1.0
    out = []
    for i in range(n):
        tone = (stack[i] / peak * (1.0 - fm_mix) if count > 0 else 0.0) + (bent[i] * fm_mix if fm_mix > 0.0 else 0.0)
        out.append((tone + partner * beside[i]) * amps[i])
    if "strike" in v:
        strike_ratio, amount, strike_time = v["strike"]
        out = [s + amount * math.sin(2.0 * math.pi * v["f0"] * strike_ratio * i / RATE) * math.exp(-i / RATE / strike_time)
               * min(1.0, i / RATE / 0.002) * envelope(attack, hold, decay, i / RATE, length) ** 0.5 for i, s in enumerate(out)]
    if click > 0.0:
        snap = one_pole(one_pole([rng.uniform(-1.0, 1.0) for _ in range(n)], 6000.0, False), 1500.0, True)
        out = [s + click * 2.0 * c * math.exp(-i / RATE / 0.0012) for i, (s, c) in enumerate(zip(out, snap))]
    if v.get("air", 0.0) > 0.0 or hiss > 0.0:
        air = one_pole(one_pole([rng.uniform(-1.0, 1.0) for _ in range(n)], 3500.0, False), 900.0, True)
        out = [s + a * (v.get("air", 0.0) * amps[i] * (1.0 + 2.0 * math.exp(-i / RATE / 0.012))
                        + hiss * math.exp(-i / RATE / 0.015) * min(1.0, i / RATE / 0.002))
               for i, (s, a) in enumerate(zip(out, air))]
    return levelled(finish(v, out))


def tick(name: str) -> list:
    """The bank's consonant tick: a tiny struck tone with a snap of noise on it."""
    v = BANKS[name]
    hz, length, noise = v["tick"]
    rng = random.Random(zlib.crc32(f"{name}_tick".encode()))
    n = int(length * RATE)
    snap = one_pole(one_pole([rng.uniform(-1.0, 1.0) for _ in range(n)], hz * 2.0, False), hz * 0.5, True)
    out, phase = [], 0.0
    for i in range(n):
        t = i / RATE
        phase += hz * 2.0 ** math.exp(-t / 0.002) / RATE
        struck = math.sin(2.0 * math.pi * phase) * math.exp(-t / (length / 3.0))
        out.append(struck * (1.0 - noise) + snap[i] * noise * 3.0 * math.exp(-t / (length / 4.0)))
    return levelled(finish({key: v[key] for key in ("dull",) if key in v}, out))


def save(name: str, samples: list) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(round(s * 32767))) for s in samples))


def stats(name: str, samples: list) -> str:
    import numpy
    spectrum = numpy.abs(numpy.fft.rfft(numpy.array(samples) * numpy.hanning(len(samples)))) ** 2
    freqs = numpy.fft.rfftfreq(len(samples), 1.0 / RATE)
    centroid = float((spectrum * freqs).sum() / spectrum.sum())
    body = float(spectrum[(freqs > 700) & (freqs <= 2000)].sum() / spectrum.sum())
    harsh = float(spectrum[(freqs > 2000) & (freqs <= 5000)].sum() / spectrum.sum())
    fizz = float(spectrum[freqs > 5000].sum() / spectrum.sum())
    peak = max(abs(s) for s in samples)
    return (f"{name:16s} {len(samples) / RATE * 1000:4.0f} ms  peak {20 * math.log10(peak):6.1f} dB  "
            f"loudness {loudness(samples):6.1f}  centre {centroid:5.0f} Hz  0.7-2 kHz {body * 100:4.1f}%  "
            f"2-5 kHz {harsh * 100:4.1f}%  over 5 kHz {fizz * 100:4.1f}%")


def files(name: str) -> dict:
    """Every file of a bank: its name -> how to make it."""
    made = {f"{name}_{shape}_{colour}": (lambda s=shape, c=colour: syllable(name, s, c))
            for shape in SHAPES for colour in COLOURS}
    if "tick" in BANKS[name]:
        made[f"{name}_tick"] = lambda: tick(name)
    return made


def main() -> None:
    args = sys.argv[1:]
    if "--list" in args:
        print("\n".join(BANKS))
        return
    names = [a for a in args if not a.startswith("--")] or list(BANKS)
    for name in names:
        if name not in BANKS:
            sys.exit(f"no such voice: {name} (--list shows them)")
        for file_name, make in files(name).items():
            samples = make()
            save(file_name, samples)
            print(stats(file_name, samples) if "--stats" in args else f"wrote {file_name}.wav")


if __name__ == "__main__":
    main()
