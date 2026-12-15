extends Node2D
## A menu button's light, added over its face by CircuitFx (every themed Button in an
## attached menu: CircuitFx.light_buttons()), drawn additively in whole pixels and clipped
## to the chip's cut corners (CHAMFER):
##   - a sheen: when the pointer or the focus arrives, a slanted band of light sweeps once
##     across the face, left to right;
##   - the pointer's glow: a soft round light in a few flat rings that follows the mouse
##     over the face, easing in and out with the hover;
##   - a press: the face flashes and a pulse of current runs out both ways from where it
##     was pressed (the middle, from the keyboard or a pad).
## Disabled buttons stay dark. It sleeps (no processing) while nothing moves.

## The menus' cyan (CircuitFx.COLOR; not named here, as CircuitFx preloads this script).
const COLOR: Color = Color(0.45, 0.937, 0.969)
## The theme button's corner cuts (top-left, top-right, bottom-right, bottom-left); keep in
## sync with generate_art.BUTTON_CHAMFER.
const CHAMFER: Array[float] = [3.0, 0.0, 3.0, 0.0]
const SHEEN_TIME: float = 0.45
## The sheen band's width (px), its lean (px further left per row down) and brightness.
const SHEEN_WIDTH: float = 6.0
const SHEEN_SLANT: float = 0.5
const SHEEN_ALPHA: float = 0.14
## The pointer's glow: its rings' radii (px) and each one's alpha (they add up inward).
const GLOW_RADII: Array[float] = [4.0, 8.0, 13.0]
const GLOW_ALPHA: Array[float] = [0.05, 0.035, 0.025]
## Seconds the hover takes to ease in and out.
const HOVER_RISE: float = 0.1
const HOVER_FALL: float = 0.2
const PRESS_TIME: float = 0.3
const PRESS_FLASH: float = 0.12
## The press's pulse: speed (px/s), width (px), brightness.
const PRESS_SPEED: float = 220.0
const PRESS_WIDTH: float = 3.0
const PRESS_ALPHA: float = 0.35

static var _material: CanvasItemMaterial

var _button: BaseButton
## 0..1, easing toward 1 while the pointer is over the button (the glow's strength).
var _hover: float = 0.0
## Hovered or focused (the sheen sweeps when it turns on).
var _hot: bool = false
var _age: float = 0.0
## When (in _age) the sheen and the press started, -1 = not running; where the press was.
var _sheen_at: float = -1.0
var _press_at: float = -1.0
var _press_x: float = 0.0
## Where the pointer's glow is (px on the face), kept while it fades out.
var _glow_at: Vector2 = Vector2.ZERO


func _ready() -> void:
	name = "ButtonLight"
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _material == null:
		_material = CanvasItemMaterial.new()
		_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = _material
	_button = get_parent()
	for wake in [_button.mouse_entered, _button.mouse_exited, _button.focus_entered, _button.focus_exited]:
		wake.connect(_wake)
	_button.button_down.connect(_on_pressed)
	set_process(false)


## The button's hover or focus may have changed: run until things settle.
func _wake() -> void:
	set_process(true)


func _on_pressed() -> void:
	if _button.disabled:
		return
	_press_at = _age
	var mouse: Vector2 = get_local_mouse_position()
	var pointed: bool = _button.is_hovered() and Rect2(Vector2.ZERO, _button.size).has_point(mouse)
	_press_x = floorf(mouse.x) if pointed else floorf(_button.size.x / 2.0)
	set_process(true)


func _process(delta: float) -> void:
	_age += delta
	var hot: bool = not _button.disabled and _button.is_visible_in_tree() and (_button.is_hovered() or _button.has_focus())
	if hot and not _hot:
		_sheen_at = _age
	_hot = hot
	var pointed: bool = hot and _button.is_hovered()
	var target: float = 1.0 if pointed else 0.0
	_hover = move_toward(_hover, target, delta / (HOVER_RISE if pointed else HOVER_FALL))
	if pointed:
		_glow_at = get_local_mouse_position().floor()
	if _sheen_at >= 0.0 and _age - _sheen_at > SHEEN_TIME:
		_sheen_at = -1.0
	if _press_at >= 0.0 and _age - _press_at > PRESS_TIME:
		_press_at = -1.0
	queue_redraw()
	# Asleep once settled (a hovered button keeps running: its glow follows the pointer).
	if _hover == target and _sheen_at < 0.0 and _press_at < 0.0 and not _button.is_hovered():
		set_process(false)


func _draw() -> void:
	var size: Vector2i = Vector2i(_button.size)
	if size.x <= 0 or size.y <= 0:
		return
	if _sheen_at >= 0.0:
		var t: float = ease((_age - _sheen_at) / SHEEN_TIME, 0.7)
		var head: float = lerpf(-SHEEN_WIDTH, size.x + size.y * SHEEN_SLANT + SHEEN_WIDTH, t)
		var fade: float = sin(PI * t)  # in and out, so it never pops
		for y in size.y:
			var x0: float = head - y * SHEEN_SLANT
			_span(y, x0 - SHEEN_WIDTH, x0, Color(COLOR, SHEEN_ALPHA * fade * 0.5))
			_span(y, x0 - SHEEN_WIDTH * 0.75, x0 - SHEEN_WIDTH * 0.25, Color(COLOR, SHEEN_ALPHA * fade * 0.5))
	if _hover > 0.0:
		var glow: float = ease(_hover, 0.6)
		for ring in GLOW_RADII.size():
			var radius: float = GLOW_RADII[ring]
			var colour := Color(COLOR, GLOW_ALPHA[ring] * glow)
			for y in range(maxi(0, int(_glow_at.y - radius)), mini(size.y, int(_glow_at.y + radius) + 1)):
				var dy: float = y + 0.5 - (_glow_at.y + 0.5)
				var reach: float = sqrt(maxf(radius * radius - dy * dy, 0.0))
				_span(y, _glow_at.x - reach, _glow_at.x + reach, colour)
	if _press_at >= 0.0:
		var age: float = _age - _press_at
		var flash: float = PRESS_FLASH * (1.0 - age / PRESS_TIME)
		var reach: float = age * PRESS_SPEED
		var fade: float = 1.0 - age / PRESS_TIME
		for y in size.y:
			_span(y, 0.0, size.x, Color(COLOR, flash))
			for side in [-1.0, 1.0]:
				var front: float = _press_x + side * reach
				_span(y, minf(front, front - side * PRESS_WIDTH), maxf(front, front - side * PRESS_WIDTH), Color(COLOR, PRESS_ALPHA * fade))


## Row `y` of the face from x `from` to `to` (px), whole pixels, inside the cut corners.
func _span(y: int, from: float, to: float, colour: Color) -> void:
	var size: Vector2 = _button.size
	var cuts: Array[float] = CHAMFER
	var bottom: float = size.y - 1.0 - y
	var left: float = maxf(maxf(cuts[0] - y, cuts[3] - bottom), 0.0)
	var right: float = size.x - maxf(maxf(cuts[1] - y, cuts[2] - bottom), 0.0)
	var x0: float = maxf(floorf(from), left)
	var x1: float = minf(ceilf(to), right)
	if x1 > x0:
		draw_rect(Rect2(x0, y, x1 - x0, 1.0), colour)
