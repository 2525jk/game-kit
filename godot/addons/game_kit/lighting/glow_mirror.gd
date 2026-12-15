class_name GlowMirror
extends Node
## Makes a sprite's glowing pixels give off light: eyes, screens, LEDs, circuit traces.
## Add it as a child of a Sprite2D; it keeps a copy of the sprite (same frame, flip,
## region, transform) in the light buffer, drawn through glow_key.gdshader so only its
## bright, saturated pixels emit. No separate glow art needed. See Lighting.
## It only copies the sprite while the sprite is on screen (Lighting.is_on_screen).
## With a `glow_texture` (a glow map laid out like the sprite's texture, same frames) it
## copies that instead, so chosen parts glow however the art is coloured. `self_lit` puts
## the copy among the self-lit stand-ins (Lighting.self_lit_root()) instead of the
## emitters: lit straight into the lightmap, filtered smooth, so thin lines (a pixel wide,
## which the half-resolution light pass loses) show bright with a soft halo; `energy` is
## then the gain (thin lines want about 4). A `glow_material` replaces the built-in key
## (glow_key.gdshader) with a shader of its own, which gets `energy` and `threshold` too:
## outline_glow.gdshader lights a band round the silhouette (elemental viruses' borders).
## A sprite can carry more than one mirror: the Hound has one for its eyes and a
## self-lit one for its drool.
##
##   sprite.add_child(GlowMirror.make(1.2))
##   sprite.add_child(GlowMirror.make(4.5, 0.5, model.glow_texture(), true))

const GLOW_SHADER: Shader = preload("res://addons/game_kit/lighting/glow_key.gdshader")

## How strongly the glowing pixels light their surroundings.
@export var energy: float = 1.0:
	set(value):
		energy = value
		_push_shader_params()
## Brightest channel needed to glow (raise it for art where only the brightest bits glow).
@export var threshold: float = 0.55:
	set(value):
		threshold = value
		_push_shader_params()

## A glow map to copy instead of the sprite's own texture (null: the sprite's).
@export var glow_texture: Texture2D
## Drawn straight into the lightmap as a self-lit stand-in (see the class notes). Set
## before it enters the tree.
@export var self_lit: bool = false
## A material to draw the copy with instead of the built-in glow key (null: the key).
## Set before it enters the tree.
@export var glow_material: ShaderMaterial
## Its sprite never moves, fades or animates (a room's floor, a vein overlay): the copy is
## placed once, on screen or not (off screen it costs nothing, as the light buffer only
## draws what's in its view), and it stops processing; a new texture, frame or visibility
## on the sprite syncs it again. Set before it enters the tree.
@export var still: bool = false

var _source: Sprite2D
var _proxy: Sprite2D


static func make(glow_energy: float = 1.0, glow_threshold: float = 0.55, glow_map: Texture2D = null,
		lit_directly: bool = false, holds_still: bool = false) -> GlowMirror:
	var mirror := GlowMirror.new()
	mirror.energy = glow_energy
	mirror.threshold = glow_threshold
	mirror.glow_texture = glow_map
	mirror.self_lit = lit_directly
	mirror.still = holds_still
	return mirror


func _enter_tree() -> void:
	set_process(true)  # (a still one leaving the tree freed its copy: make it again)


func _ready() -> void:
	_source = get_parent() as Sprite2D
	if still and _source != null:
		var wake := func() -> void: set_process(true)
		_source.texture_changed.connect(wake)
		_source.frame_changed.connect(wake)
		_source.visibility_changed.connect(wake)


func _exit_tree() -> void:
	if is_instance_valid(_proxy):
		_proxy.queue_free()
	_proxy = null


func _process(_delta: float) -> void:
	if _source == null:
		return
	if not is_instance_valid(_proxy):
		var root: Node2D = Lighting.self_lit_root() if self_lit else Lighting.emitter_root()
		if root == null:
			return
		_proxy = Sprite2D.new()
		_proxy.visibility_layer = Lighting.EMIT_LAYER
		if self_lit:
			_proxy.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # thin lines still count at half resolution
		var material: ShaderMaterial = glow_material
		if material == null:
			material = ShaderMaterial.new()
			material.shader = GLOW_SHADER
		_proxy.material = material
		root.add_child(_proxy)
		_push_shader_params()
	if not still and not Lighting.is_on_screen((_source.global_transform * _source.get_rect()).grow(Lighting.MARGIN)):
		# Off screen: its light can't reach the view, so don't copy it (and don't leave the
		# copy glowing where it last was).
		_proxy.visible = false
		return
	_proxy.texture = glow_texture if glow_texture != null else _source.texture
	_proxy.hframes = _source.hframes
	_proxy.vframes = _source.vframes
	_proxy.frame = _source.frame
	_proxy.flip_h = _source.flip_h
	_proxy.flip_v = _source.flip_v
	_proxy.centered = _source.centered
	_proxy.offset = _source.offset
	_proxy.region_enabled = _source.region_enabled
	_proxy.region_rect = _source.region_rect
	_proxy.texture_repeat = _source.texture_repeat
	_proxy.global_transform = _source.global_transform
	_proxy.modulate = Color(1, 1, 1, _source.modulate.a)
	_proxy.visible = _source.is_visible_in_tree()
	if still:
		set_process(false)


func _push_shader_params() -> void:
	if is_instance_valid(_proxy):
		_proxy.material.set_shader_parameter("energy", energy)
		_proxy.material.set_shader_parameter("threshold", threshold)
