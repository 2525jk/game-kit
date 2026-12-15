extends RefCounted
## The menus' selection glitch, shared by the DOS look's [ ] brackets (title_menu.gd
## bracket_parts()) and the pause menu's focus ornament (CircuitFx FOCUS): every so often
## the selection tears for TIME s, split into GlitchLabel's red and cyan, jumping every
## STEP s (calmer with Reduce Flashing). Glitches come on a loose beat: the nth starts at
## n * SLOT, nudged by up to JITTER either way, so they're 30 to 60 s apart. The nudge is a
## hash of n, so nothing is stored. On real time (`clock()`): menus run while paused.
## A `stream` other than 0 (the title tree's dir braces) runs half a SLOT out of step with
## nudges of its own, so its glitches never come with stream 0's (7.5 s apart or more).

const SLOT: float = 45.0
const JITTER: float = 7.5
const TIME: float = 2.0
const STEP: float = 0.06
## How far (px) a selection's parts jump at full strength (Reduce Flashing: CALM_REACH).
const REACH: float = 3.0
const CALM_REACH: float = 1.0

## A restless selection (the title's quit.exe) never calms: its strength swells between
## RESTLESS_LOW and 1 every RESTLESS_PERIOD s (restless()).
const RESTLESS_LOW: float = 0.55
const RESTLESS_PERIOD: float = 1.6

## Seconds added to the clock (tests: a glitch on demand).
static var clock_shift: float = 0.0


static func clock() -> float:
	return Time.get_ticks_msec() / 1000.0 + clock_shift


## When the nth glitch of `stream` starts (s on the clock).
static func start_of(n: int, stream: int = 0) -> float:
	return (n + 0.5 * stream) * SLOT + unit(hash_of(n * 2 + stream)) * JITTER


## When the first glitch of `stream` after `time` starts.
static func next_start(time: float, stream: int = 0) -> float:
	var n: int = floori(time / SLOT) - 1
	while start_of(n, stream) <= time:
		n += 1
	return start_of(n, stream)


## How hard `stream`'s selection glitches at `time` (0 calm, 1 torn), eased in and out.
static func strength(time: float, stream: int = 0) -> float:
	var n: int = floori(time / SLOT)
	for k in [n - 1, n, n + 1]:
		var t: float = time - start_of(k, stream)
		if t >= 0.0 and t < TIME:
			return smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(TIME - 0.5, TIME, t))
	return 0.0


## A restless selection's strength at `time`: always glitching, swelling and easing.
static func restless(time: float) -> float:
	return lerpf(RESTLESS_LOW, 1.0, 0.5 + 0.5 * sin(TAU * time / RESTLESS_PERIOD))


## How side `side` (0 left, 1 right) of a selection is torn at `time`, on `stream`'s
## timing: [jolt (px, whole), split (px between its red and cyan copies, either way), tear
## (px its upper half slips sideways)]. All zero while calm. `glitch` (0..1) overrides the
## timing's strength (a restless selection's).
static func shake(side: int, time: float, stream: int = 0, glitch: float = -1.0) -> Array:
	if glitch < 0.0:
		glitch = strength(time, stream)
	if glitch <= 0.0:
		return [Vector2.ZERO, 0.0, 0.0]
	var calm: bool = KitSettings.reduce_flashing
	var step: int = int(time / (STEP * (3.0 if calm else 1.0)))
	var reach: float = (CALM_REACH if calm else REACH) * glitch
	var roll: int = hash_of(step * 4 + stream * 2 + side)
	var jolt := Vector2(roundf(unit(roll) * reach), 0.0)
	if not calm and roll % 7 == 0:
		jolt.y = 1.0 if roll % 2 == 0 else -1.0
	var split: float = maxf(1.0, roundf(reach * (0.5 + 0.5 * absf(unit(roll >> 8)))))
	var tear: float = 0.0 if calm or roll % 3 != 0 else signf(unit(roll >> 4)) * ceilf(reach * 0.7)
	return [jolt, split, tear]


## A PCG hash of `n` (32 bits).
static func hash_of(n: int) -> int:
	var h: int = (n * 747796405 + 2891336453) & 0xFFFFFFFF
	h = (((h >> ((h >> 28) + 4)) ^ h) * 277803737) & 0xFFFFFFFF
	return (h >> 22) ^ h


## -1..1 from a hash.
static func unit(roll: int) -> float:
	return float(roll % 2001) / 1000.0 - 1.0
