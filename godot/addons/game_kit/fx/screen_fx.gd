extends Node2D
## Screen effects over the lit world, under the HUD (add one to your world; call wave() and glitch()):
## shockwaves rippling out from where something big happened, and a glitch (red and blue
## split apart, rows torn sideways) when the mousebot is hurt or dies. Drawn by
## screen_fx.gdshader on a rect over the view, at z DRAW_Z (over every world effect), after a
## BackBufferCopy of the whole view: the lighting's composite took the frame's first copy of
## the screen, and a second reader would get that one, unlit. Both only show while something
## is running. Screen Shake off (KitSettings.screen_shake) stills the shockwaves; Reduce
## Flashing calms the glitch (in the shader). Its clock is the world's: it pauses with the
## game. Used via preload (no class_name).

const SHADER: Shader = preload("res://addons/game_kit/fx/screen_fx.gdshader")
## Over everything in the world (damage numbers are at 50), under the HUD (a CanvasLayer).
const DRAW_Z: int = 100
## The shader's wave count (WAVES there).
const MAX_WAVES: int = 4
## Seconds the glitch lasts when the mousebot is hurt, and when it dies.
const HURT_GLITCH: float = 0.3
const DEATH_GLITCH: float = 0.9

class Wave:
	var at: Vector2  # (world)
	var push: float = 3.0
	var reach: float = 220.0
	var life: float = 0.6
	var age: float = 0.0

	func radius() -> float:
		return reach * (1.0 - pow(1.0 - minf(age / life, 1.0), 2.0))

	func strength() -> float:
		return push * (1.0 - minf(age / life, 1.0))


var _waves: Array[Wave] = []
var _glitch_left: float = 0.0
var _glitch_time: float = 1.0
var _glitch_strength: float = 0.0
var _copy: BackBufferCopy
var _rect: ColorRect
var _material: ShaderMaterial


func _ready() -> void:
	z_index = DRAW_Z
	z_as_relative = false
	_copy = BackBufferCopy.new()
	_copy.name = "Copy"
	_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(_copy)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_rect = ColorRect.new()
	_rect.name = "Effects"
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _material
	add_child(_rect)
	_show(false)
	RenderingServer.frame_pre_draw.connect(_sync_to_camera)


func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_sync_to_camera):
		RenderingServer.frame_pre_draw.disconnect(_sync_to_camera)


## A shockwave from `at` (world): its ring swells to `reach` px over `life` seconds, pushing
## the picture `push` px at first, less as it goes. Nothing with Screen Shake off.
func wave(at: Vector2, push: float, reach: float, life: float) -> void:
	if not KitSettings.screen_shake:
		return
	var ripple := Wave.new()
	ripple.at = at
	ripple.push = push
	ripple.reach = reach
	ripple.life = life
	_waves.append(ripple)
	if _waves.size() > MAX_WAVES:
		_waves.pop_front()
	_show(true)


## The screen glitches at `strength` (0..1), fading out over `time` seconds. A stronger or
## longer one already running isn't cut short.
func glitch(strength: float, time: float) -> void:
	if _glitch_left > 0.0 and _glitch_strength * _glitch_left / _glitch_time > strength:
		return
	_glitch_strength = strength
	_glitch_time = time
	_glitch_left = time
	_show(true)


## Whether anything is showing.
func is_active() -> bool:
	return _rect.visible


## Waves running.
func wave_count() -> int:
	return _waves.size()


func _process(delta: float) -> void:
	if not _rect.visible:
		return
	for ripple in _waves:
		ripple.age += delta
	_waves = _waves.filter(func(ripple: Wave) -> bool: return ripple.age < ripple.life)
	_glitch_left = maxf(_glitch_left - delta, 0.0)
	if _waves.is_empty() and _glitch_left <= 0.0:
		_show(false)


func _show(shown: bool) -> void:
	_copy.visible = shown
	_rect.visible = shown


## Covers the view and hands the shader where the waves are on screen, right before each
## frame is drawn (so it never lags the camera, shake included).
func _sync_to_camera() -> void:
	if not is_inside_tree() or not _rect.visible:
		return
	var view: Transform2D = get_viewport().canvas_transform  # world -> screen
	var size: Vector2 = get_viewport().get_visible_rect().size
	global_transform = view.affine_inverse()
	_rect.size = size
	_copy.rect = Rect2(Vector2.ZERO, size)
	var packed: Array[Vector4] = []
	for i in MAX_WAVES:
		if i < _waves.size():
			var ripple: Wave = _waves[i]
			var on_screen: Vector2 = view * ripple.at
			packed.append(Vector4(on_screen.x, on_screen.y, ripple.radius(), ripple.strength()))
		else:
			packed.append(Vector4.ZERO)
	_material.set_shader_parameter("waves", packed)
	_material.set_shader_parameter("screen_size", size)
	var fade: float = _glitch_left / maxf(_glitch_time, 0.001)
	_material.set_shader_parameter("glitch", _glitch_strength * fade * fade)
