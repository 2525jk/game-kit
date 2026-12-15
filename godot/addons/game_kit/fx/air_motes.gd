extends Node2D
## Motes drifting in the air of the rooms (main.gd makes one and sets it per floor from the
## biome: Biome.mote_count, mote_color, mote_drift, mote_glow). Dust, pollen and ash are
## drawn under the lighting (z 0), so they're only specks in the dark and catch the light
## where it falls: dust in a lamp's pool, motes in a window's shaft. Embers and sparks
## (`glow`) are their own light, drawn over it (z 2), fainter. Each mote drifts at its own
## pace along `drift`, wandering a little either side, and breathes slowly in and out
## (eased: never a blink). They're laid out in a TILE of the world repeated over the view,
## so one field runs on through every room and the camera's scroll between them; only the
## copies on screen are drawn. Its clock is the world's: it stops while the game is paused.
## Visual only (plain randomness). Used via preload (no class_name).

## The world is tiled with this much air (a screen); `count` motes in each tile.
const TILE: Vector2 = Vector2(640, 360)
## How far a mote wanders either side of its drift (px), and how quickly.
const WANDER: float = 6.0
const WANDER_SPEED: Vector2 = Vector2(0.3, 0.9)
## How quickly motes breathe in and out (cycles a second, from, to), and how solid at most.
const BREATH: Vector2 = Vector2(0.08, 0.25)
const LIT_ALPHA: float = 0.8
const GLOW_ALPHA: float = 1.0
## A glowing 2px mote's halo: a pixel round it on each side, this share as solid.
const HALO: float = 0.3

class Mote:
	var home: Vector2
	var pace: float = 1.0
	var phase: float = 0.0
	var wander: float = 0.0
	var breath: float = 0.1
	var size: float = 1.0

var color: Color = Color(0.78, 0.82, 0.92)
var drift: Vector2 = Vector2(2, 4)
var glow: bool = false
var _motes: Array[Mote] = []
var _time: float = 0.0


## Fills the air with `count` motes a screen of `mote_color`, drifting at `mote_drift` px/s,
## glowing by themselves or not. 0 empties it.
func configure(count: int, mote_color: Color, mote_drift: Vector2, mote_glow: bool) -> void:
	color = mote_color
	drift = mote_drift
	glow = mote_glow
	z_index = 2 if glow else 0
	z_as_relative = false
	_motes.clear()
	for i in count:
		var mote := Mote.new()
		mote.home = Vector2(randf() * TILE.x, randf() * TILE.y)
		mote.pace = randf_range(0.5, 1.5)
		mote.phase = randf() * TAU
		mote.wander = randf_range(WANDER_SPEED.x, WANDER_SPEED.y)
		mote.breath = randf_range(BREATH.x, BREATH.y)
		mote.size = 2.0 if randf() < (0.3 if mote_glow else 0.18) else 1.0
		_motes.append(mote)
	visible = count > 0
	set_process(count > 0)
	queue_redraw()


## How many motes a screen.
func count() -> int:
	return _motes.size()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	if _motes.is_empty():
		return
	var view: Rect2 = get_viewport().canvas_transform.affine_inverse() * get_viewport().get_visible_rect()
	var first: Vector2 = (view.position / TILE).floor()
	var last: Vector2 = (view.end / TILE).floor()
	var top_alpha: float = GLOW_ALPHA if glow else LIT_ALPHA
	for mote in _motes:
		var wobble: float = sin(_time * mote.wander + mote.phase)
		var at: Vector2 = mote.home + drift * mote.pace * _time + Vector2(wobble * WANDER, wobble * WANDER * 0.3)
		at = Vector2(fposmod(at.x, TILE.x), fposmod(at.y, TILE.y))
		var breath: float = 0.5 - 0.5 * cos(TAU * (_time * mote.breath) + mote.phase)
		var shade: Color = Color(color, top_alpha * (0.25 + 0.75 * breath))
		var halo: bool = glow and mote.size >= 2.0
		for ty in range(int(first.y), int(last.y) + 1):
			for tx in range(int(first.x), int(last.x) + 1):
				var spot: Vector2 = (Vector2(tx, ty) * TILE + at).floor()
				if view.has_point(spot):
					draw_rect(Rect2(spot, Vector2.ONE * mote.size), shade)
					if halo:  # (a dim pixel-wide plus round it)
						var dim: Color = Color(shade, shade.a * HALO)
						draw_rect(Rect2(spot + Vector2(-1, 0), Vector2(1, 2)), dim)
						draw_rect(Rect2(spot + Vector2(2, 0), Vector2(1, 2)), dim)
						draw_rect(Rect2(spot + Vector2(0, -1), Vector2(2, 1)), dim)
						draw_rect(Rect2(spot + Vector2(0, 2), Vector2(2, 1)), dim)
