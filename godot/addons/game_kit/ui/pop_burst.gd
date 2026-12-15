extends Control
## A cartoon burst for the HUD: a four-point glint that snaps shut and a ring of chunky
## sparkles thrown out from a point, each outlined in ink, shrinking as it slows; whole
## pixels. It frees itself when it's over. Set it up with start() before adding it
## (no class_name: preloaded where it's used).

const LIFE: float = 0.45
## The glint is gone after this share of the burst's life.
const GLINT_SHARE: float = 0.35
const INK: Color = Color(0.05, 0.06, 0.1)
const GLINT: Color = Color(1.0, 1.0, 1.0)

## How many bursts have been started (for tests).
static var made: int = 0

var age: float = 0.0
var _color: Color = Color.WHITE
var _reach: float = 12.0
## Each piece: [direction, share of the reach it flies].
var _pieces: Array = []


## A burst at `point` (in the parent's space): `pieces` sparkles in `color` flying `reach` px.
func start(point: Vector2, color: Color, pieces: int = 6, reach: float = 12.0) -> void:
	made += 1
	position = point.round()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_color = color
	_reach = reach
	var turn: float = randf() * TAU  # (looks only)
	for i in pieces:
		var angle: float = turn + TAU * (i + randf_range(-0.25, 0.25)) / pieces
		_pieces.append([Vector2.from_angle(angle), randf_range(0.6, 1.0)])


func _process(delta: float) -> void:
	age += delta
	if age >= LIFE:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t: float = clampf(age / LIFE, 0.0, 1.0)
	var out: float = 1.0 - pow(1.0 - t, 3.0)
	if t < GLINT_SHARE:
		var arm: float = roundf(_reach * 0.6 * (1.0 - t / GLINT_SHARE))
		draw_rect(Rect2(-arm - 1.0, -1.0, arm * 2.0 + 3.0, 3.0), INK)
		draw_rect(Rect2(-1.0, -arm - 1.0, 3.0, arm * 2.0 + 3.0), INK)
		draw_rect(Rect2(-arm, 0.0, arm * 2.0 + 1.0, 1.0), GLINT)
		draw_rect(Rect2(0.0, -arm, 1.0, arm * 2.0 + 1.0), GLINT)
	var side: float = 3.0 if t < 0.4 else (2.0 if t < 0.75 else 1.0)
	for piece: Array in _pieces:
		var at: Vector2 = (piece[0] * _reach * piece[1] * out).round()
		draw_rect(Rect2(at - Vector2.ONE, Vector2(side + 2.0, side + 2.0)), INK)
		draw_rect(Rect2(at, Vector2(side, side)), _color)
		if side >= 3.0:
			draw_rect(Rect2(at + Vector2.ONE, Vector2.ONE), GLINT)  # (a hot middle while it's big)
