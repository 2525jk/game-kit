class_name CookieLight
extends Node2D
## A light shaped by a cookie (a gobo): a texture that casts a pattern of light on whatever
## is under it. Fan blades sweeping round, slats through blinds or a grate, the panes of a
## window, rippling coolant, a honeycomb, industrial fans' blades behind their guards, a sweeping searchlight, a turning trefoil
## (like the radiation symbol). See Lighting.
##
## Three parts:
##   - the pattern's shadow (`shadow`, light_cookie_shadow.gdshader): the light already in
##     the lightmap is multiplied by the pattern, so its dark parts (fan blades, slats)
##     darken even a fully lit spot (the lighting tops out at full brightness, where more
##     light alone would change nothing);
##   - the pattern's light (`energy`, light_cookie.gdshader), added on top: it shows best in
##     the dark;
##   - a soft LightEmitter spill (`spill`) that lights the surroundings through the normal
##     light pass, shadows and all.
## The first two are drawn crisp into the lightmap after the light pass (like self-lit
## sprites), so they cast no wall shadows: keep them where nothing stands in their way
## (the middle of a room, a back wall).
## Spinning, drifting and shimmering run in the shader, and the stand-in is only updated
## when something changes (like a steady LightEmitter), so a cookie light costs nothing
## per frame.
##
##   var fan := CookieLight.make(CookieLight.FAN, Color(1.0, 0.85, 0.6), 70.0)
##   fan.spin = 40.0
##   add_child(fan)

const SHADER: Shader = preload("res://addons/game_kit/lighting/light_cookie.gdshader")
const SHADOW_SHADER: Shader = preload("res://addons/game_kit/lighting/light_cookie_shadow.gdshader")
const FAN: Texture2D = preload("res://addons/game_kit/lighting/cookies/cookie_fan.png")
const GRATE: Texture2D = preload("res://addons/game_kit/lighting/cookies/cookie_grate.png")
const WINDOW: Texture2D = preload("res://addons/game_kit/lighting/cookies/cookie_window.png")
const CAUSTICS: Texture2D = preload("res://addons/game_kit/lighting/cookies/cookie_caustics.png")
const HEX: Texture2D = preload("res://addons/game_kit/lighting/cookies/cookie_hex.png")
const SEARCHLIGHT: Texture2D = preload("res://addons/game_kit/lighting/cookies/cookie_searchlight.png")
const TREFOIL: Texture2D = preload("res://addons/game_kit/lighting/cookies/cookie_trefoil.png")
## Industrial fans' blade shadows: three broad paddles behind a wire guard, seven straight
## blades in a duct, twelve narrow vanes on a broad hub behind a fine guard. Blades stay
## nearly straight (`FAN_MAX_SWEEP` in tools/art/lighting.py): hooked arms in a ring read
## as a hate symbol.
const FAN_EXHAUST: Texture2D = preload("res://addons/game_kit/lighting/cookies/cookie_fan_exhaust.png")
const FAN_AXIAL: Texture2D = preload("res://addons/game_kit/lighting/cookies/cookie_fan_axial.png")
const FAN_VANE: Texture2D = preload("res://addons/game_kit/lighting/cookies/cookie_fan_vane.png")
## Every cookie by name (Debug Tools' light picker), each with settings that suit it:
## [texture, colour, energy, shadow, radius, spin (degrees/s), scroll, shimmer, softness,
## spill]. (The light lands in the half-resolution lightmap, so it needs an energy of 2
## or more to read, and thin patterns like caustics more still. The lightmap holds light
## brighter than full, which still shows as full, so a shadow needs to be near 1 to show
## under a strong lamp.)
const PRESETS: Dictionary = {
	"Fan": [FAN, Color(1.0, 0.85, 0.6), 1.8, 0.92, 60.0, 20.0, Vector2.ZERO, false, 0.35, 0.15],
	"Grate": [GRATE, Color(0.75, 0.85, 1.0), 2.2, 0.94, 48.0, 0.0, Vector2.ZERO, false, 0.4, 0.15],
	"Window": [WINDOW, Color(0.7, 0.85, 1.0), 3.0, 0.6, 44.0, 0.0, Vector2.ZERO, false, 0.3, 0.15],
	"Caustics": [CAUSTICS, Color(0.45, 0.95, 0.85), 5.5, 0.35, 64.0, 0.0, Vector2(0.03, 0.02), true, 0.6, 0.1],
	"Hex": [HEX, Color(1.0, 0.47, 0.75), 2.2, 0.9, 56.0, 12.0, Vector2.ZERO, false, 0.5, 0.12],
	"Searchlight": [SEARCHLIGHT, Color(1.0, 0.2, 0.25), 5.0, 0.0, 90.0, 45.0, Vector2.ZERO, false, 0.15, 0.0],
	"Trefoil": [TREFOIL, Color(1.0, 0.2, 0.25), 3.5, 0.3, 90.0, 30.0, Vector2.ZERO, false, 0.2, 0.1],
	"Exhaust Fan": [FAN_EXHAUST, Color(1.0, 0.82, 0.55), 2.0, 0.9, 56.0, 25.0, Vector2.ZERO, false, 0.4, 0.15],
	"Axial Fan": [FAN_AXIAL, Color(1.0, 0.82, 0.55), 2.0, 0.9, 56.0, -40.0, Vector2.ZERO, false, 0.4, 0.15],
	"Vane Fan": [FAN_VANE, Color(1.0, 0.82, 0.55), 2.0, 0.9, 56.0, 60.0, Vector2.ZERO, false, 0.4, 0.15],
}

## The pattern (white = light).
@export var cookie: Texture2D:
	set(value):
		cookie = value
		_wake()
@export var color: Color = Color.WHITE:
	set(value):
		color = value
		_wake()
@export var energy: float = 1.0:
	set(value):
		energy = value
		_wake()
## How dark the pattern's dark parts make the light already there (0 = no shadow).
@export_range(0.0, 1.0) var shadow: float = 0.0:
	set(value):
		shadow = value
		_wake()
## How far the pattern reaches, in world pixels.
@export var radius: float = 48.0:
	set(value):
		radius = value
		_wake()
## Degrees per second the pattern turns (fans, searchlights).
@export var spin: float = 0.0:
	set(value):
		spin = value
		_wake()
## How far the pattern drifts per second, in pattern widths (water, smoke).
@export var scroll: Vector2 = Vector2.ZERO:
	set(value):
		scroll = value
		_wake()
## A second copy drifting the other way, multiplied in (caustics shimmer).
@export var shimmer: bool = false:
	set(value):
		shimmer = value
		_wake()
## 0 = a hard-edged disc, 1 = fades all the way from the middle.
@export_range(0.0, 1.0) var softness: float = 0.5:
	set(value):
		softness = value
		_wake()
## Strength of the soft light round it, as a share of `energy` (0 = the pattern only).
@export var spill: float = 0.3:
	set(value):
		spill = value
		_wake()

## The pattern's light and its shadow in the lightmap (shadow drawn first).
var _stand_in: Sprite2D
var _shade: Sprite2D
var _spill: LightEmitter
var _dirty: bool = true


## A cookie light with the settings of one of PRESETS ("Fan", "Grate", ...).
static func from_preset(preset_name: String) -> CookieLight:
	var preset: Array = PRESETS[preset_name]
	var light := CookieLight.new()
	light.cookie = preset[0]
	light.color = preset[1]
	light.energy = preset[2]
	light.shadow = preset[3]
	light.radius = preset[4]
	light.spin = preset[5]
	light.scroll = preset[6]
	light.shimmer = preset[7]
	light.softness = preset[8]
	light.spill = preset[9]
	return light


static func make(texture: Texture2D, light_color: Color, light_radius: float, light_energy: float = 1.0) -> CookieLight:
	var light := CookieLight.new()
	light.cookie = texture
	light.color = light_color
	light.radius = light_radius
	light.energy = light_energy
	return light


func _ready() -> void:
	set_notify_transform(true)


func _exit_tree() -> void:
	for sprite in [_shade, _stand_in]:
		if is_instance_valid(sprite):
			sprite.queue_free()
	_stand_in = null
	_shade = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED or what == NOTIFICATION_VISIBILITY_CHANGED \
			or what == NOTIFICATION_ENTER_TREE:
		_wake()


func _wake() -> void:
	_dirty = true
	set_process(true)


func _process(_delta: float) -> void:
	if not is_instance_valid(_stand_in):
		var root: Node2D = Lighting.self_lit_root()
		if root == null:
			return  # not in a run (no lighting)
		var phase: float = randf() * 10.0  # (lights of a kind don't turn in step)
		_shade = _make_sprite(SHADOW_SHADER, phase)
		root.add_child(_shade)  # first, so the shadow darkens before the light adds
		_stand_in = _make_sprite(SHADER, phase)
		root.add_child(_stand_in)
	if not _dirty:
		set_process(false)
		return
	_dirty = false
	_sync_spill()
	var shown: bool = is_visible_in_tree() and cookie != null
	for sprite in [_shade, _stand_in]:
		sprite.texture = cookie
		sprite.global_position = global_position
		sprite.global_rotation = global_rotation
		if cookie != null:
			sprite.scale = Vector2.ONE * radius * 2.0 / cookie.get_width()
		var cookie_material := sprite.material as ShaderMaterial
		cookie_material.set_shader_parameter(&"spin", deg_to_rad(spin))
		cookie_material.set_shader_parameter(&"scroll", scroll)
		cookie_material.set_shader_parameter(&"shimmer", shimmer)
		cookie_material.set_shader_parameter(&"softness", softness)
	_stand_in.visible = shown and energy > 0.0
	_shade.visible = shown and shadow > 0.0
	(_stand_in.material as ShaderMaterial).set_shader_parameter(&"tint", Vector3(color.r, color.g, color.b) * energy)
	(_shade.material as ShaderMaterial).set_shader_parameter(&"shadow", shadow)
	set_process(false)


func _make_sprite(shader: Shader, phase: float) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.visibility_layer = Lighting.EMIT_LAYER
	sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED  # (scrolling cookies tile)
	var sprite_material := ShaderMaterial.new()
	sprite_material.shader = shader
	sprite_material.set_shader_parameter(&"phase", phase)
	sprite.material = sprite_material
	return sprite


func _sync_spill() -> void:
	if spill <= 0.0:
		if is_instance_valid(_spill):
			_spill.queue_free()
			_spill = null
		return
	if not is_instance_valid(_spill):
		_spill = LightEmitter.new()
		add_child(_spill)
	_spill.color = color
	_spill.size = Vector2.ONE * radius * 1.4
	_spill.energy = energy * spill
