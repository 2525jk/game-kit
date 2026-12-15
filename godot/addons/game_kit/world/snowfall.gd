extends Control
## Snow falling outside a window (the landing deck's view, the town's window strip): the
## ship is venting water, which condenses in the cold of space and its artificial gravity
## brings back down onto it (NARRATIVE.md). Add it as the last child of a clipped window
## Control, sized to it (used via preload, no class_name).
##
## Three layers of pixel flakes: far ones small, faint, slow and a little bluer; near ones
## bigger, brighter and swaying more (some of them little crosses), all slanting in the WIND,
## which gusts (wind_at()). Each flake tumbles: an eased breath of brightness of its own, and
## it sinks a little faster through the middle of each sway, like a leaf. Like the rest of a window's view,
## each layer shifts back as the camera pans (far ones more, so they look further off,
## but all less than the stars: the snow is just outside the glass). Flakes repeat every
## TILE px across the window and only the part on screen is drawn. In a run the flakes
## are also drawn into the lightmap (a self-lit stand-in, see Lighting), so they show
## pale and bright against the dark instead of dimmed like the stars.
##
## Indoors (the town's street, the landing deck: StoryRoom._snow_in_air()) the same flakes
## fall through the room itself, in two of these: INDOOR_BACK behind the mousebot and
## INDOOR_FRONT, a few big near flakes, in front of it (z 3). Set `layers` before adding.
## Those fade in under the ceiling and land: a flake reaching the floor lies there a moment
## (REST), fading, before it starts again from the top.

const TILE: float = 320.0
const COLOR: Color = Color(0.88, 0.94, 1.0)
## Per layer: [flakes per tile, size (px), alpha, fall speed range (px/s), sway (px),
## parallax (0 = moves with the wall, 1 = fixed on screen)].
const LAYERS: Array = [
	[64, 1, 0.6, Vector2(8.0, 14.0), 1.0, 0.7],
	[38, 1, 0.85, Vector2(16.0, 24.0), 2.0, 0.45],
	[18, 2, 1.0, Vector2(28.0, 40.0), 3.0, 0.2],
]
## Snow falling in the room itself: thinner than through a window, moving with the world
## (parallax 0) or a little behind it; the front layer's flakes pass nearer the eye, so
## they slide faster than the world as the camera pans (negative parallax).
const INDOOR_BACK: Array = [
	[48, 1, 0.65, Vector2(10.0, 16.0), 1.5, 0.1],
	[30, 1, 0.9, Vector2(18.0, 26.0), 2.5, 0.0],
	[10, 2, 0.8, Vector2(22.0, 30.0), 2.5, 0.0],
]
const INDOOR_FRONT: Array = [
	[8, 2, 1.0, Vector2(30.0, 42.0), 3.5, -0.25],
]
## Sideways drift (px/s) in still air; gusts swell it up to 1 + GUST_REACH times that and
## ease it back, on slow sines out of step (GUSTS: [share of the reach, radians a second]).
const WIND: float = -3.0
const GUST_REACH: float = 2.4
const GUSTS: Array = [[0.55, 0.23], [0.3, 0.61], [0.15, 1.07]]
## Far layers lean toward this (by FAR_TINT at the first layer of three, none at the last).
const FAR_COLOR: Color = Color(0.62, 0.74, 0.98)
const FAR_TINT: float = 0.55
## A flake's tumble: how much of its brightness it loses at the dimmest, and radians a second
## (times its own 0.6-1.4 rate). And how far it sinks and lifts with each sway (px).
const TUMBLE_DEPTH: float = 0.4
const TUMBLE_RATE: float = 0.9
const FLUTTER: float = 1.5
## The share of 2px flakes drawn as a little cross instead of a square.
const CROSS_SHARE: float = 0.4
## Indoors: flakes fade in over this many px under the ceiling, and lie this many seconds
## where they land, fading.
const FADE_IN: float = 14.0
const REST: float = 0.7
## How far off screen it still redraws (px): past that it keeps time but draws nothing new.
const VIEW_MARGIN: float = 32.0
## Half the screen's width, plus a margin so flakes don't pop in at the edges.
const HALF_VIEW: float = 330.0
## How strongly a flake lights the lightmap (times its alpha, over its size: the
## lightmap is half resolution, so 1px flakes need more to show).
const LIGHT_GAIN: float = 6.0

## A glinting flake's twinkle: radians a second (times the flake's own 0.6-1.4 rate), and
## how lit it must be for the faint cross of light round it, like a star's.
const TWINKLE_RATE: float = 2.2
const SPARKLE_FROM: float = 0.3

## Each flake: [layer, x in its tile, height (0..1) at time 0, fall speed, sway phase, sway rate,
## a number of its own (0..1: its shape, its sway's width)].
var _flakes: Array = []
## The layers this one draws (LAYERS through a window; INDOOR_BACK / INDOOR_FRONT in a room).
var layers: Array = LAYERS
## Keeps the flakes inside its own rect (indoors: nothing clips it, so they'd fall past the walls).
var bounded: bool = false
var _time: float = 0.0
## Draws the same flakes into the lightmap (lives under Lighting.self_lit_root()).
var _stand_in: Node2D
## Pools of light the flakes glint in as they fall through (a lamp's: the landing deck's
## streetlamp), each [middle (in this Control's pixels), reach (px), colour]: nearer the
## middle a flake takes more of the colour and twinkles, an eased breath of brightness each
## at its own pace (never a blink), the brightest with a faint cross of light round them.
var glints: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 7071 if layers == LAYERS else 7071 + int(layers[0][0])  # the same snow every time (scenery)
	for layer in layers.size():
		var spec: Array = layers[layer]
		for i in spec[0]:
			_flakes.append([layer, rng.randf() * TILE, rng.randf(), rng.randf_range(spec[3].x, spec[3].y),
					rng.randf() * TAU, rng.randf_range(0.6, 1.4), rng.randf()])


func _exit_tree() -> void:
	if is_instance_valid(_stand_in):
		_stand_in.queue_free()


func _process(delta: float) -> void:
	_time += delta
	if not is_visible_in_tree():
		return
	var in_view: bool = Lighting.is_in_view(self, Rect2(Vector2.ZERO, size), VIEW_MARGIN)
	if in_view:
		queue_redraw()  # (off screen, e.g. the street's snow while in a building: nothing to draw)
	if not is_instance_valid(_stand_in):
		var root: Node2D = Lighting.self_lit_root()
		if root == null:
			return  # not in a run (no lighting)
		_stand_in = Node2D.new()
		_stand_in.visibility_layer = Lighting.EMIT_LAYER
		_stand_in.material = Lighting.additive_material()
		_stand_in.draw.connect(func() -> void: _draw_flakes(_stand_in, true))
		root.add_child(_stand_in)
	_stand_in.global_position = global_position
	if in_view:
		_stand_in.queue_redraw()


func _draw() -> void:
	_draw_flakes(self, false)


## The wind (px/s) at `time`: WIND, swelling in gusts and easing back.
static func wind_at(time: float) -> float:
	return WIND * (1.0 + GUST_REACH * _gust(time))


## How hard it's gusting at `time` (0..1), and that summed from time 0 (for where flakes are).
static func _gust(time: float) -> float:
	var gust: float = 0.0
	for part: Array in GUSTS:
		gust += part[0] * (0.5 - 0.5 * cos(time * part[1]))
	return gust


## How far the wind has carried a flake by `time` (px): wind_at() summed from time 0.
static func drift_at(time: float) -> float:
	var gusted: float = 0.0
	for part: Array in GUSTS:
		gusted += part[0] * (0.5 * time - 0.5 * sin(time * part[1]) / part[1])
	return WIND * (time + GUST_REACH * gusted)


## Draws the flakes on `canvas` (this window, or the lightmap stand-in, which isn't
## clipped, so it keeps to the window itself).
func _draw_flakes(canvas: CanvasItem, light: bool) -> void:
	var camera: Camera2D = get_viewport().get_camera_2d()
	if camera == null:
		return
	var panned: float = camera.global_position.x - global_position.x
	var inside: bool = light or bounded
	var left: float = maxf(panned - HALF_VIEW, 0.0) if inside else maxf(panned - HALF_VIEW, -TILE)
	var right: float = minf(panned + HALF_VIEW, size.x) if inside else panned + HALF_VIEW
	if right < 0.0 or left > size.x:
		return  # the window isn't on screen
	var fall: float = size.y + 4.0
	var last_layer: float = maxf(layers.size() - 1.0, 1.0)
	for flake in _flakes:
		var spec: Array = layers[flake[0]]
		var cross: bool = spec[1] >= 2 and flake[6] < CROSS_SHARE
		var side: float = 3.0 if cross else float(spec[1])
		# How far it has fallen this time round; indoors the round goes on past the floor
		# for as long as it lies there.
		var round_length: float = fall + (flake[3] * REST if bounded else 0.0)
		var fallen: float = fposmod(flake[2] * round_length + flake[3] * _time, round_length)
		var time: float = _time
		var alpha: float = spec[2]
		var swing: float = _time * flake[5] + flake[4]
		var y: float = fallen - 2.0
		if bounded and fallen > fall - 2.0 - side:
			# Landed: it stays where it came down, fading.
			var lain: float = (fallen - (fall - 2.0 - side)) / flake[3]
			time -= lain
			swing -= lain * flake[5]
			y = size.y - side
			alpha *= 1.0 - smoothstep(0.0, REST, lain)
		else:
			var flutter: float = sin(swing * 2.0) * FLUTTER * spec[4] / 3.0  # (quicker through the middle of a sway)
			if bounded:
				flutter *= smoothstep(0.0, FADE_IN, size.y - side - y)  # (settling as it comes down)
				alpha *= smoothstep(0.0, FADE_IN, y)
			y += flutter
			# A slow tumble: it catches the light and loses it again.
			var tumble: float = 0.5 + 0.5 * sin(_time * flake[5] * TUMBLE_RATE + flake[4] * 3.0)
			alpha *= 1.0 - TUMBLE_DEPTH * tumble * tumble * (3.0 - 2.0 * tumble)
		if inside and (y < 0.0 or y > size.y - side):
			continue
		if alpha < 0.02:
			continue
		var x: float = flake[1] + drift_at(time) + sin(swing) * spec[4] * (0.6 + 0.8 * flake[6]) + panned * spec[5]
		x = fposmod(x - left, TILE) + left  # its first copy on screen, then every TILE px
		var colour := Color(COLOR.lerp(FAR_COLOR, FAR_TINT * (1.0 - flake[0] / last_layer) if layers.size() > 1 else 0.0), alpha)
		if light:
			colour = Color(Color.WHITE * alpha * LIGHT_GAIN / spec[1], 1.0)
		var flake_size: Vector2 = Vector2.ONE * spec[1]
		while x < right - (side if inside else 0.0):
			var at: Vector2 = Vector2(x, y).floor()
			if not glints.is_empty():
				_draw_glinting(canvas, light, at, flake, spec, colour)
			elif cross:
				canvas.draw_rect(Rect2(at + Vector2(0, 1), Vector2(3, 1)), colour)
				canvas.draw_rect(Rect2(at + Vector2(1, 0), Vector2(1, 3)), colour)
			else:
				canvas.draw_rect(Rect2(at, flake_size), colour)
			x += TILE


## A flake at `at` that may be in one of the glints' pools of light.
func _draw_glinting(canvas: CanvasItem, light: bool, at: Vector2, flake: Array, spec: Array, colour: Color) -> void:
	var near: float = 0.0
	var tint: Color = COLOR
	for glint: Array in glints:
		var reach: float = 1.0 - (at - glint[0]).length() / glint[1]
		if reach > near:
			near = reach
			tint = glint[2]
	var flake_size: Vector2 = Vector2.ONE * spec[1]
	if near <= 0.0:
		canvas.draw_rect(Rect2(at, flake_size), colour)
		return
	var twinkle: float = 0.5 + 0.5 * sin(_time * flake[5] * TWINKLE_RATE + flake[4])
	twinkle = twinkle * twinkle * (3.0 - 2.0 * twinkle)
	var shine: float = near * (0.35 + 0.65 * twinkle)
	if light:
		colour = Color(colour.r * (1.0 + shine * 2.0), colour.g * (1.0 + shine * 1.6), colour.b * (1.0 + shine * 1.1), 1.0)
	else:
		colour = Color(Color(colour, 1.0).lerp(tint, near * 0.85), minf(1.0, colour.a * (1.0 + shine / maxf(spec[2], 0.01))))
	canvas.draw_rect(Rect2(at, flake_size), colour)
	if shine < SPARKLE_FROM:
		return
	var arm := Color(colour, (shine - SPARKLE_FROM) * (0.5 if light else 0.9))
	var side: float = spec[1]
	for rect: Rect2 in [Rect2(at + Vector2(-1, 0), Vector2(1, side)), Rect2(at + Vector2(side, 0), Vector2(1, side)),
			Rect2(at + Vector2(0, -1), Vector2(side, 1)), Rect2(at + Vector2(0, side), Vector2(side, 1))]:
		canvas.draw_rect(rect, arm)
