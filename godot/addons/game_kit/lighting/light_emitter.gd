class_name LightEmitter
extends Node2D
## A light: a soft glowing disc (or oval) that lights the area around it, with soft
## shadows from walls. Add one as a child of whatever glows; it follows its parent and
## disappears with it. Invisible in the game itself: it only draws into the light
## buffer (see Lighting), through a stand-in sprite under the lighting system.
##
##   var lamp := LightEmitter.make(Color.RED, 30.0, 1.2)
##   add_child(lamp)
##
## Cheap when it can be: a steady light updates its stand-in once and then stops running
## every frame, waking only when something changes (colour, energy, size, visibility, or
## it moves, parent included). A pulsing or flickering light animates only while its glow
## reaches the screen (Lighting.is_on_screen).

@export var color: Color = Color.WHITE:
	set(value):
		if value == color:
			return  # (setting the same value every frame mustn't keep it awake)
		color = value
		_wake()
## Size of the glow in world pixels (half-width, half-height).
@export var size: Vector2 = Vector2(24, 24):
	set(value):
		if value == size:
			return  # (setting the same value every frame mustn't keep it awake)
		size = value
		_wake()
## Brightness (1 = normal; lights add up where they overlap).
@export var energy: float = 1.0:
	set(value):
		if value == energy:
			return  # (setting the same value every frame mustn't keep it awake)
		energy = value
		_wake()
## > 0: breathes in and out this many times per second.
@export var pulse_speed: float = 0.0:
	set(value):
		if value == pulse_speed:
			return  # (setting the same value every frame mustn't keep it awake)
		pulse_speed = value
		_wake()
## 0..1: a failing lamp's unsteadiness: now and then it sags and recovers (eased, never
## a hard strobe).
@export var flicker: float = 0.0:
	set(value):
		if value == flicker:
			return  # (setting the same value every frame mustn't keep it awake)
		flicker = value
		_wake()
## How dim a pulse gets at its lowest (0..1).
@export var pulse_depth: float = 0.5

## The share of a pulse's or flicker's dimming that actually reaches the light: the comic
## lighting's hard tone edges turn small brightness changes into big changes in a light
## circle's size, so lights only breathe a little.
const BREATH: float = 0.4

var _proxy: Sprite2D
var _age: float = 0.0
var _flicker_level: float = 1.0
var _flicker_target: float = 1.0
var _flicker_timer: float = 0.0
## The stand-in's place, size or visibility needs updating.
var _dirty: bool = true
## Where the stand-in was last put (a transform change that leaves the light here, like a
## body standing still re-setting its transform every physics tick, doesn't wake it).
var _placed_at: Vector2 = Vector2.INF


static func make(light_color: Color, radius: float, light_energy: float = 1.0) -> LightEmitter:
	var light := LightEmitter.new()
	light.color = light_color
	light.size = Vector2(radius, radius)
	light.energy = light_energy
	return light


func _ready() -> void:
	_age = randf() * 10.0  # lamps don't all pulse in step
	set_notify_transform(true)


func _exit_tree() -> void:
	if is_instance_valid(_proxy):
		_proxy.queue_free()
	_proxy = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		if not global_position.is_equal_approx(_placed_at):
			_wake()
	elif what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_ENTER_TREE:
		_wake()  # (leaving the tree freed the stand-in)


## Something changed: update the stand-in on the next frame.
func _wake() -> void:
	_dirty = true
	set_process(true)


func _process(delta: float) -> void:
	if not is_instance_valid(_proxy):
		var root: Node2D = Lighting.emitter_root()
		if root == null:
			return
		_proxy = Lighting.make_blob(color, energy)
		root.add_child(_proxy)
		_dirty = true
	var animated: bool = pulse_speed > 0.0 or flicker > 0.0
	var level: float = 1.0
	if animated:
		_age += delta
		if not _dirty and not Lighting.is_on_screen(Rect2(global_position - size, size * 2.0).grow(Lighting.MARGIN)):
			return  # its glow can't reach the screen: no need to animate it
		if pulse_speed > 0.0:
			level *= lerpf(1.0 - pulse_depth, 1.0, 0.5 + 0.5 * sin(_age * TAU * pulse_speed))
		if flicker > 0.0:
			_flicker_timer -= delta
			if _flicker_timer <= 0.0:
				_flicker_timer = randf_range(0.35, 1.1)
				_flicker_target = 1.0 - flicker * (0.65 if randf() < 0.2 else randf() * 0.25)
			_flicker_level = move_toward(_flicker_level, _flicker_target, delta * 2.5)
			level *= _flicker_level
		level = lerpf(1.0, level, BREATH)
	var lit: float = energy * level
	_proxy.modulate = Color(color.r * lit, color.g * lit, color.b * lit, 1.0)
	if _dirty:
		_dirty = false
		_proxy.global_position = global_position
		_placed_at = global_position
		_proxy.scale = size * 2.0 / Lighting.blob_texture().get_width()
		_proxy.visible = is_visible_in_tree() and energy > 0.0
	if not animated:
		set_process(false)  # steady: nothing to do until something changes (_wake)
