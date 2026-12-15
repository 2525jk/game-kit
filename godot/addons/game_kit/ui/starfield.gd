extends Control
## A sky of pixel stars for the title screen. Three layers drift slowly to the right
## (the ship flies left, so the far ones barely move), each star twinkling its own way
## (twinkle(): breathing, wandering, glimmering, eclipsing or steady); the brightest few are little crosses whose arms grow as they brighten and
## whose colour shimmers between their own and a frost, gold or rose tint. A few brighter
## ones are sunstars with diffraction spikes (SUNSTARS): static ones hold long thin spikes
## and twinkle a little; dynamic ones flare, their spikes swelling out and back on a slow
## eased glint with a bead of light running out along them near the peak, and turning
## slowly between + and x. Stars sit on whole pixels. Size it to the screen (used via
## preload, no class_name). The floor title card (ScreenFade) uses one with sunstars only.

## Per layer: [stars, alpha, drift (px/s), twinkle depth (how far they dim), cross].
const LAYERS: Array = [
	[150, 0.35, 1.5, 0.55, false],
	[70, 0.7, 3.0, 0.6, false],
	[18, 1.0, 5.0, 0.5, true],
]
const COLORS: Array[Color] = [Color("f4f4f4"), Color("f4f4f4"), Color("c0cbdc"), Color("94b0c2"),
		Color("ffcd75"), Color("73eff7")]
const TINTS: Array[Color] = [Color("c4fbff"), Color("ffe9b0"), Color("ffd6e0")]
## Shimmer periods (rad/s): the cross stars' colour drifting toward their tint.
const SHIMMER_RATE: Vector2 = Vector2(0.3, 0.8)
## A cross star's arms show once its brightness passes this, growing to full by 1.
const ARMS_FROM: float = 0.7
## Sunstars, drifting with the near layer: [x at time 0, y, colour, tint (toward the
## spikes' tips), spike length in px (a dynamic one's at its peak), dynamic].
const SUNSTARS: Array = [
	[292.0, 38.0, Color("f4f4f4"), Color("c4fbff"), 9.0, false],
	[205.0, 300.0, Color("c4fbff"), Color("f4f4f4"), 7.0, false],
	[470.0, 318.0, Color("ffe9b0"), Color("ffd6e0"), 8.0, false],
	[612.0, 74.0, Color("f4f4f4"), Color("ffe9b0"), 6.0, false],
	[252.0, 178.0, Color("c4fbff"), Color("ffd6e0"), 6.0, false],
	[384.0, 44.0, Color("f4f4f4"), Color("c4fbff"), 14.0, true],
	[566.0, 296.0, Color("c4fbff"), Color("ffd6e0"), 12.0, true],
	[380.0, 306.0, Color("f4f4f4"), Color("ffe9b0"), 13.0, true],
	[104.0, 302.0, Color("ffe9b0"), Color("ffd6e0"), 11.0, true],
]
## A static sunstar's twinkle depth (it barely dims).
const SUN_TWINKLE: float = 0.15
## The short diagonal spikes between a static sunstar's long ones, as a share of them.
const SECONDARY: float = 0.35
## A dynamic sunstar's spikes at rest (px), its glint periods (5 to 9 s, rad/s) and its
## turns between + and x (14 to 20 s, rad/s).
const GLINT_REST: float = 2.0
const GLINT_RATE: Vector2 = Vector2(0.7, 1.25)
const TURN_RATE: Vector2 = Vector2(0.31, 0.45)
## The bead's run out along the spikes (runs per second) and the glint it shows above.
const BEAD_RATE: float = 0.6
const BEAD_FROM: float = 0.5

## What this sky holds (the title's by default; set before it enters the tree for
## another, as the floor title card does: ScreenFade): its layers of plain stars, its
## sunstars, how fast they drift (px/s; the title's with its near layer), the dynamic
## ones' glint and turn rates, and the seed of their timing.
var layers: Array = LAYERS
var sunstars: Array = SUNSTARS
var sun_drift: float = LAYERS[LAYERS.size() - 1][2]
var glint_rate: Vector2 = GLINT_RATE
var turn_rate: Vector2 = TURN_RATE
var sun_seed: int = 2027
## Each star: [layer, x at time 0, y, colour, its twinkle (twinkle()'s `h`), twinkle phase (s),
## shimmer rate, shimmer phase, tint].
var _stars: Array = []
## Each sunstar's [its twinkle (twinkle()'s `h`), twinkle phase (s), glint rate, glint phase,
## turn rate, turn phase].
var _suns: Array = []
var _time: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 1999  # the same sky every time (scenery, not gameplay)
	for layer in layers.size():
		for i in layers[layer][0]:
			_stars.append([layer, rng.randf() * size.x, floorf(rng.randf() * size.y), COLORS[rng.randi() % COLORS.size()],
					rng.randf(), rng.randf() * TAU,
					rng.randf_range(SHIMMER_RATE.x, SHIMMER_RATE.y), rng.randf() * TAU, TINTS[rng.randi() % TINTS.size()]])
	var sun_rng := RandomNumberGenerator.new()
	sun_rng.seed = sun_seed  # (its own seed, so the plain stars stay where they were)
	for sun in sunstars:
		_suns.append([sun_rng.randf(), sun_rng.randf() * TAU,
				sun_rng.randf_range(glint_rate.x, glint_rate.y), sun_rng.randf() * TAU,
				sun_rng.randf_range(turn_rate.x, turn_rate.y), sun_rng.randf() * TAU])


func _process(delta: float) -> void:
	_time += delta
	if is_visible_in_tree():
		queue_redraw()


## Where star `index` is drawn right now (whole pixels).
func star_position(index: int) -> Vector2:
	var star: Array = _stars[index]
	return Vector2(floorf(fposmod(star[1] + layers[star[0]][2] * _time, maxf(size.x, 1.0))), star[2])


## How bright star `index` is right now, 1 - its layer's twinkle depth .. 1.
func star_brightness(index: int) -> float:
	var star: Array = _stars[index]
	return 1.0 - layers[star[0]][3] * (1.0 - twinkle(star[4], _time + star[5]))


## How a star twinkles: brightness 0..1 for a star whose hash is `h` (0..1) at `t` s. Its
## personality from `h`: breathing (two slow sines out of step), wandering (smooth noise
## in two octaves), glimmering (steady, now and then swelling to full), eclipsing (fading
## almost out and back every 12 to 24 s) or steady. Calm: every change eased, about a
## second or slower. scripts/world/twinkle.gdshaderinc is the same for the sky shaders.
static func twinkle(h: float, t: float) -> float:
	var kind: float = fposmod(h * 91.7, 1.0)
	var a: float = fposmod(h * 13.37, 1.0)
	var b: float = fposmod(h * 57.91, 1.0)
	var phase: float = h * 40.0
	if kind < 0.35:
		var w: float = 0.35 + a * 0.9
		var s: float = 0.6 * sin(t * w + phase) + 0.4 * sin(t * w * 2.37 + phase * 1.7)
		return 0.68 + 0.32 * s * (0.6 + 0.4 * b)
	if kind < 0.65:
		var r: float = 0.18 + b * 0.27
		var n: float = 0.7 * _twinkle_noise(t * r + phase) + 0.3 * _twinkle_noise(t * r * 1.9 + phase * 3.1)
		return lerpf(0.3 + 0.3 * a, 1.0, smoothstep(0.1, 0.9, n))
	if kind < 0.85:
		var period: float = 4.0 + a * 6.0
		var clock: float = t / period + phase
		var k: float = floorf(clock)
		var shows: float = 1.0 if _twinkle_hash(k + h * 17.0) >= 0.4 else 0.0  # (some periods only)
		var centre: float = 0.25 + 0.5 * _twinkle_hash(k * 3.7 + h * 5.0)
		var swell: float = _twinkle_bump(clock - k, centre, 0.18) * shows
		return 0.62 + 0.06 * sin(t * (0.3 + b * 0.4) + phase) + 0.32 * swell
	if kind < 0.95:
		var period: float = 12.0 + a * 12.0
		return 1.0 - 0.85 * _twinkle_bump(fposmod(t / period + phase, 1.0), 0.5, 2.6 / period)
	return 0.94 + 0.06 * sin(t * 0.3 + phase)


static func _twinkle_hash(x: float) -> float:
	return fposmod(sin(x * 127.1 + 311.7) * 43758.5453, 1.0)


## Smooth 1D value noise, 0..1.
static func _twinkle_noise(x: float) -> float:
	var i: float = floorf(x)
	var f: float = x - i
	return lerpf(_twinkle_hash(i), _twinkle_hash(i + 1.0), f * f * (3.0 - 2.0 * f))


## An eased bump: 0 away from `centre`, 1 on it, `half_width` either side.
static func _twinkle_bump(u: float, centre: float, half_width: float) -> float:
	var bump: float = clampf(1.0 - absf(u - centre) / half_width, 0.0, 1.0)
	return bump * bump * (3.0 - 2.0 * bump)


## Where sunstar `index` is drawn right now (whole pixels, drifting with the near layer).
func sunstar_position(index: int) -> Vector2:
	return Vector2(floorf(fposmod(sunstars[index][0] + sun_drift * _time, maxf(size.x, 1.0))), sunstars[index][1])


## How far a dynamic sunstar has flared right now, 0 (at rest) .. 1 (its peak), eased so
## it lingers at rest and swells smoothly; a static one is always 1.
func glint(index: int) -> float:
	if not sunstars[index][5]:
		return 1.0
	var wave: float = 0.5 + 0.5 * sin(_time * _suns[index][2] + _suns[index][3])
	return wave * wave * (3.0 - 2.0 * wave) * wave  # (smoothstep, then weighted toward rest)


## How long sunstar `index`'s long spikes are right now (px).
func spike_length(index: int) -> float:
	return lerpf(GLINT_REST, sunstars[index][4], glint(index))


## How far a dynamic sunstar has turned from + (0) to x (1); a static one stays at 0.
func spike_turn(index: int) -> float:
	if not sunstars[index][5]:
		return 0.0
	return 0.5 + 0.5 * sin(_time * _suns[index][4] + _suns[index][5])


func _draw() -> void:
	for i in _stars.size():
		var star: Array = _stars[i]
		var spec: Array = layers[star[0]]
		var at: Vector2 = star_position(i)
		var brightness: float = star_brightness(i)
		var col: Color = star[3]
		if spec[4]:
			col = col.lerp(star[8], 0.5 + 0.5 * sin(_time * star[6] + star[7]))
		col.a = spec[1] * brightness
		draw_rect(Rect2(at, Vector2.ONE), col)
		if spec[4] and brightness > ARMS_FROM:
			var arms: Color = col
			arms.a *= (brightness - ARMS_FROM) / (1.0 - ARMS_FROM) * 0.8
			for side in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				draw_rect(Rect2(at + side, Vector2.ONE), arms)
	for i in sunstars.size():
		_draw_sunstar(i)


func _draw_sunstar(index: int) -> void:
	var sun: Array = sunstars[index]
	var at: Vector2 = sunstar_position(index)
	var depth: float = SUN_TWINKLE if not sun[5] else SUN_TWINKLE * 0.5
	var bright: float = 1.0 - depth * (1.0 - twinkle(_suns[index][0], _time + _suns[index][1]))
	var g: float = glint(index)
	var core: Color = sun[2]
	core.a = bright
	# A soft round core: the pixel, its four neighbours, then the corners.
	draw_rect(Rect2(at, Vector2.ONE), core)
	for side in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_rect(Rect2(at + side, Vector2.ONE), Color(core, bright * lerpf(0.45, 0.7, g)))
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		draw_rect(Rect2(at + corner, Vector2.ONE), Color(core, bright * lerpf(0.12, 0.3, g)))
	var length: float = spike_length(index)
	var turn: float = spike_turn(index)
	var straight: Array = [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]
	var diagonal: Array = [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
	# The long spikes on + turning toward x (a crossfade, so the lines stay on the pixel
	# grid), the short ones on the other pair. Diagonal steps reach further, so they're
	# shortened to the same reach.
	for dir in straight:
		_spike(at, dir, lerpf(length, length * SECONDARY, turn), sun[2], sun[3], bright * 0.85)
	for dir in diagonal:
		_spike(at, dir, lerpf(length * SECONDARY, length, turn) * 0.72, sun[2], sun[3], bright * 0.85)
	if not sun[5] or g < BEAD_FROM:
		return
	# Near the peak a bead of light runs out along the long spikes and fades at the tips.
	var run: float = fposmod(_time * BEAD_RATE + _suns[index][3], 1.0)
	var bead_alpha: float = bright * (g - BEAD_FROM) / (1.0 - BEAD_FROM) * (1.0 - run)
	var bead: Color = Color(sun[2].lerp(sun[3], run), bead_alpha)
	var long_arms: Array = straight if turn < 0.5 else diagonal
	var reach: float = length * (1.0 if turn < 0.5 else 0.72)
	for dir in long_arms:
		draw_rect(Rect2(at + dir * roundf(1.0 + run * (reach - 1.0)), Vector2.ONE), bead)


## One spike: a line of pixels from beside the core out along `dir` for `length` px,
## fading toward its tip and tinting from `col` toward `tint`.
func _spike(at: Vector2, dir: Vector2, length: float, col: Color, tint: Color, alpha: float) -> void:
	for d in range(2, int(ceilf(length)) + 1):
		var along: float = float(d) / (length + 1.0)
		var fade: float = clampf(1.0 - along, 0.0, 1.0)
		var a: float = alpha * fade * fade
		if a < 0.03:
			return
		draw_rect(Rect2(at + dir * d, Vector2.ONE), Color(col.lerp(tint, along), a))
