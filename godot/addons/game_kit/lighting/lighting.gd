class_name Lighting
extends Node2D
## Real-time 2D lighting (add one to your main scene, between the world and the actors).
## Harvested from roguelike-s0ftware: see docs/lighting.md. The world sits in the dark
## (`ambient`) and is lit only by what glows, with soft shadows behind walls and racks.
##
## How it works:
##   1. Emitters (LightEmitter blobs, GlowMirror copies of sprites' bright pixels, flash())
##      live under `_emitters` on visibility layer EMIT_LAYER. The game view never draws
##      that layer; the light buffer (a half-resolution SubViewport sharing the world)
##      draws only that layer, so it holds just the glowing things.
##   2. Walls, racks and closed doors carry LightOccluder2D rectangles (occlude_tree()),
##      and side rooms' platforms and props too (SideRoom._cast_shadow()). Godot turns
##      them into a 2D signed distance field (SDF) for every viewport.
##   3. In the light buffer, the GI pass (gi.gdshader, on a CanvasLayer drawn over the
##      emitters) casts rays from each pixel through the SDF: they gather light from the
##      emitters they cross and stop at walls. That's the lightmap. The smoothing pass
##      (smooth.gdshader, next layer) blurs its grain away without crossing wall edges,
##      so the comic tones below cut the light along clean curves.
##   4. Self-lit stand-ins (self_lit_root(), e.g. GlyphFixture's glyphs) are added into
##      the lightmap after that, so whatever they cover is lit to full brightness: glowing
##      art stays vivid in the dark, with a soft halo, and still sorts with the actors.
##      The cap pass (cap.gdshader, last) then caps the lightmap just past the hot tone,
##      so that much light can't blend out of them as a pale rim when it's read smooth.
##   5. The composite (composite.gdshader) is a sprite stretched over the camera view at
##      z 1 that reads the world drawn below it (rooms, actors) and paints it lit, comic
##      book style (see `style`): the smooth light cut into flat tones with halftone dots
##      between them, inked round their edges, inky coloured shadows and vivid lit colours.
##      Things above it (projectiles, strikes, sparks, prompts, barks, damage numbers)
##      stay full brightness, so the action always reads.
##   6. Things that are their own light and lie behind everything (Recursheol's sky and what
##      drifts in it, the landing deck's billboards: draw_unlit()) are drawn a second time on their own, into the unlit
##      view (a SubViewport sharing the world, drawing only UNLIT_LAYER). Where the world
##      pixel matches it, the composite shows it as drawn; where something stands in front,
##      it doesn't match and is lit. (The screen texture can't carry an unlit mark in its
##      alpha: Godot's back-buffer copy sets every alpha to 1.)
## The light buffer moves with the camera in steps of BUFFER_STEP (_sync_to_camera()), so its
## pixels, and the light pass's grain, stay locked to the world as the camera follows.

## The visibility layer emitters draw on (layer 10). Only the light buffer renders it.
const EMIT_LAYER: int = 1 << 9
## The visibility layer unlit things carry besides their own (layer 11), and their
## ancestors too (they draw nothing themselves). Only the unlit view renders it.
const UNLIT_LAYER: int = 1 << 10
const UNLIT_GROUP: StringName = &"unlit"
## The visibility layer of things that cover a window's light (layer 12), and their
## ancestors. Only the cover view renders it (see cover_window_light()).
const COVER_LAYER: int = 1 << 11
const COVER_GROUP: StringName = &"window_covers"
## The light buffer's resolution relative to the screen.
const BUFFER_SCALE: float = 0.5
## Extra screen pixels lit around the view, so lights just off screen still count.
const MARGIN: float = 32.0
## The light buffer moves with the camera in steps of this many world pixels (a multiple
## of every light pixel size, and under MARGIN): steps that big land its pixels, the wall
## distances it shadows with (a quarter of the world's resolution) and the blurred copies
## it gathers far light from all back on the same grid, so the light comes out the same
## and the tones and dots don't shimmer as the camera follows.
const BUFFER_STEP: float = 16.0
const GI_SHADER: Shader = preload("res://addons/game_kit/lighting/gi.gdshader")
const SMOOTH_SHADER: Shader = preload("res://addons/game_kit/lighting/smooth.gdshader")
const CAP_SHADER: Shader = preload("res://addons/game_kit/lighting/cap.gdshader")
const COMPOSITE_SHADER: Shader = preload("res://addons/game_kit/lighting/composite.gdshader")
## Default darkness when a biome doesn't say (cold blue, dim).
const DEFAULT_AMBIENT: Color = Color(0.24, 0.27, 0.36)
## The look: tune it in this file's Inspector (see LightStyle).
const STYLE: LightStyle = preload("res://addons/game_kit/lighting/comic_style.tres")

## The active lighting system (null outside a run). Emitters register through it.
static var instance: Lighting
## The part of the world the camera shows this frame (see is_on_screen()).
static var view_rect: Rect2 = Rect2()

## How bright the dark is (the floor colour multiplier with no light at all).
var ambient: Color = DEFAULT_AMBIENT:
	set(value):
		ambient = value
		if _composite_material != null:
			_composite_material.set_shader_parameter("ambient", Vector3(value.r, value.g, value.b))

## How much the world's dark colours are lifted before it's lit (0 = as drawn; the biome's
## `dark_lift`; composite.gdshader keeps near-black black).
var dark_lift: float = 0.0:
	set(value):
		dark_lift = value
		if _composite_material != null:
			_composite_material.set_shader_parameter("dark_lift", value)

## Whether the room is seen face-on (side view; main sets it per room): then a solid's
## pixels are its front face, lit as the open space before it is, while the solid still
## shadows what's behind it. Top-down, a wall's pixels take their light from its nearest
## face. See gi.gdshader's `face_on`.
var face_on: bool = false:
	set(value):
		face_on = value
		if _gi_material != null:
			_gi_material.set_shader_parameter("face_on", value)
			_composite_material.set_shader_parameter("face_on", value)  # (its contact shadows)

## How the light looks (see LightStyle); changes show at once.
var style: LightStyle = STYLE:
	set(value):
		style = value
		if _composite_material != null:
			style.apply(_composite_material)
			_gi_material.set_shader_parameter("rays", style.rays)
			_gi_material.set_shader_parameter("fade_distance", style.reach * BUFFER_SCALE)
			_gi_material.set_shader_parameter("max_distance", style.reach * BUFFER_SCALE * 2.5)
			_smooth_material.set_shader_parameter("radius", style.smoothing)
			_cap_material.set_shader_parameter("cap", style.light_cap())

var _emitters: Node2D
var _buffer: SubViewport
var _composite: Sprite2D
var _composite_material: ShaderMaterial
var _gi_material: ShaderMaterial
var _smooth_material: ShaderMaterial
var _cap_material: ShaderMaterial
var _self_lit_layer: CanvasLayer
var _self_lit: Node2D
## The unlit things drawn alone, as the screen shows them (see draw_unlit()); only drawn
## while there are any.
var _unlit_view: SubViewport
## What covers a window's light (see cover_window_light()), drawn alone the way the light
## buffer sees the world, so a window's stand-in finds it at its own SCREEN_UV; only drawn
## while there are any.
var _cover_view: SubViewport
static var _blob: GradientTexture2D
static var _ring: GradientTexture2D
static var _additive: CanvasItemMaterial
## Blank white textures by size (blank_texture()).
static var _blanks: Dictionary = {}


func _enter_tree() -> void:
	instance = self


func _exit_tree() -> void:
	if instance == self:
		instance = null
	if RenderingServer.frame_pre_draw.is_connected(_sync_to_camera):
		RenderingServer.frame_pre_draw.disconnect(_sync_to_camera)  # (a scene change can draw a frame before it's freed)


func _ready() -> void:
	# Emitters only show in the light buffer. (A viewport draws an item only if the item
	# and all its parents share a layer with it, so the path down to them gets the bit too.)
	get_viewport().canvas_cull_mask &= ~EMIT_LAYER
	get_parent().visibility_layer |= EMIT_LAYER
	visibility_layer |= EMIT_LAYER
	_emitters = Node2D.new()
	_emitters.name = "Emitters"
	_emitters.visibility_layer = EMIT_LAYER
	add_child(_emitters)

	var screen: Vector2 = get_viewport().get_visible_rect().size
	_buffer = SubViewport.new()
	_buffer.name = "LightBuffer"
	_buffer.size = Vector2i(((screen + Vector2(MARGIN, MARGIN) * 2.0) * BUFFER_SCALE).ceil())
	_buffer.world_2d = get_viewport().world_2d
	_buffer.canvas_cull_mask = EMIT_LAYER
	_buffer.transparent_bg = true
	_buffer.use_hdr_2d = true  # lights can add up past 1.0
	_buffer.sdf_scale = Viewport.SDF_SCALE_50_PERCENT  # soft shadows don't need more
	_buffer.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_buffer)
	# The buffer's passes, each a layer drawn over the one before (the emitters are under
	# them all): the GI pass, the smoothing pass, the self-lit stand-ins, the cap.
	_gi_material = _add_pass("GI", GI_SHADER, 1)
	_smooth_material = _add_pass("Smooth", SMOOTH_SHADER, 2)
	_self_lit_layer = CanvasLayer.new()  # follows the camera (see _sync_to_camera)
	_self_lit_layer.name = "SelfLitLayer"
	_self_lit_layer.layer = 3
	_buffer.add_child(_self_lit_layer)
	_self_lit = Node2D.new()
	_self_lit.name = "SelfLit"
	_self_lit.visibility_layer = EMIT_LAYER
	_self_lit_layer.add_child(_self_lit)
	_cap_material = _add_pass("Cap", CAP_SHADER, 4)

	# The unlit view: the screen as the world viewport draws it (same size, filtering and
	# snapping, so the colours come out the same), but only the unlit things.
	var world_view: Viewport = get_viewport()
	_unlit_view = SubViewport.new()
	_unlit_view.name = "UnlitView"
	_unlit_view.size = Vector2i(screen)
	_unlit_view.world_2d = world_view.world_2d
	_unlit_view.canvas_cull_mask = UNLIT_LAYER
	_unlit_view.transparent_bg = true
	_unlit_view.use_hdr_2d = world_view.use_hdr_2d
	_unlit_view.canvas_item_default_texture_filter = world_view.canvas_item_default_texture_filter
	_unlit_view.canvas_item_default_texture_repeat = world_view.canvas_item_default_texture_repeat
	_unlit_view.snap_2d_transforms_to_pixel = world_view.snap_2d_transforms_to_pixel
	_unlit_view.snap_2d_vertices_to_pixel = world_view.snap_2d_vertices_to_pixel
	_unlit_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_unlit_view)

	# The cover view: the light buffer's size and view, but only what covers windows' light.
	_cover_view = SubViewport.new()
	_cover_view.name = "CoverView"
	_cover_view.size = _buffer.size
	_cover_view.world_2d = world_view.world_2d
	_cover_view.canvas_cull_mask = COVER_LAYER
	_cover_view.transparent_bg = true
	_cover_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_cover_view)

	_composite = Sprite2D.new()
	_composite.name = "Composite"
	_composite.texture = _buffer.get_texture()
	_composite.centered = false
	_composite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_composite.z_index = 1
	_composite.z_as_relative = false
	_composite_material = ShaderMaterial.new()
	_composite_material.shader = COMPOSITE_SHADER
	_composite_material.set_shader_parameter("lightmap", _buffer.get_texture())
	_composite_material.set_shader_parameter("unlit_view", _unlit_view.get_texture())
	_composite.material = _composite_material
	add_child(_composite)
	ambient = ambient  # push it, the look and the view to the shaders
	dark_lift = dark_lift
	style = style
	face_on = face_on

	RenderingServer.frame_pre_draw.connect(_sync_to_camera)


## A pass over the whole light buffer: a rect covering it, drawn with `shader` on its own
## CanvasLayer `layer` (reading what the layers under it drew, through the screen texture).
func _add_pass(pass_name: String, shader: Shader, layer: int) -> ShaderMaterial:
	var pass_layer := CanvasLayer.new()
	pass_layer.name = pass_name + "Layer"
	pass_layer.layer = layer
	_buffer.add_child(pass_layer)
	var rect := ColorRect.new()
	rect.name = pass_name
	rect.size = Vector2(_buffer.size)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.visibility_layer = EMIT_LAYER  # the buffer draws nothing else
	var pass_material := ShaderMaterial.new()
	pass_material.shader = shader
	rect.material = pass_material
	pass_layer.add_child(rect)
	return pass_material


## Light buffer and composite follow the camera (shake included) right before each frame
## is drawn, so the lighting never lags a frame behind the world.
func _sync_to_camera() -> void:
	if not is_inside_tree():
		return
	var view: Transform2D = get_viewport().canvas_transform  # world -> screen
	view_rect = view.affine_inverse() * get_viewport().get_visible_rect()
	# The buffer moves in BUFFER_STEP steps, staying on the world's grid however the camera
	# moves (the margin covers the few pixels it lags behind).
	var grid_view := view
	grid_view.origin = (view.origin / BUFFER_STEP).floor() * BUFFER_STEP
	var margin := Vector2(MARGIN, MARGIN)
	_buffer.canvas_transform = Transform2D().scaled(Vector2.ONE * BUFFER_SCALE) * Transform2D(0.0, margin) * grid_view
	_self_lit_layer.transform = _buffer.canvas_transform
	_composite.global_transform = grid_view.affine_inverse() * Transform2D(0.0, -margin) \
			* Transform2D().scaled(Vector2.ONE / BUFFER_SCALE)
	# The light pass's grain is keyed to world texels, not buffer pixels, so it stays put too.
	_gi_material.set_shader_parameter("world_texel", -(grid_view.origin + margin) * BUFFER_SCALE)
	_sync_unlit(view)
	_sync_covers()


## The unlit view draws only while there are unlit things, with the world viewport's view.
## Their ancestors get UNLIT_LAYER here, as a viewport only draws an item whose parents it
## draws too (and an item may have been marked before it was in the tree).
func _sync_unlit(view: Transform2D) -> void:
	var items: Array[Node] = get_tree().get_nodes_in_group(UNLIT_GROUP)
	var any: bool = not items.is_empty()
	_unlit_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if any else SubViewport.UPDATE_DISABLED
	_composite_material.set_shader_parameter("has_unlit", any)
	if not any:
		return
	_unlit_view.canvas_transform = view
	_unlit_view.global_canvas_transform = get_viewport().global_canvas_transform
	for item in items:
		var node: Node = item.get_parent()
		# Every walk marks up to the root, so an ancestor already marked has the rest above it
		# marked too: most frames this stops at the first parent.
		while node is CanvasItem and node.visibility_layer & UNLIT_LAYER == 0:
			node.visibility_layer |= UNLIT_LAYER
			node = node.get_parent()


## The cover view draws only while there are covers, with the light buffer's view; their
## ancestors get COVER_LAYER as the unlit things' get UNLIT_LAYER.
func _sync_covers() -> void:
	var items: Array[Node] = get_tree().get_nodes_in_group(COVER_GROUP)
	_cover_view.render_target_update_mode = SubViewport.UPDATE_DISABLED if items.is_empty() else SubViewport.UPDATE_ALWAYS
	if items.is_empty():
		return
	_cover_view.canvas_transform = _buffer.canvas_transform
	for item in items:
		var node: Node = item.get_parent()
		while node is CanvasItem and node.visibility_layer & COVER_LAYER == 0:
			node.visibility_layer |= COVER_LAYER
			node = node.get_parent()


## Marks `item` as covering windows' light: a window's self-lit stand-in that reads
## window_cover() (the far wall's view, SideWindows) gives way wherever it's drawn, so the
## glass's light never lights it in the window's shape (the town's fronts before the
## street's portholes). The light under it is left as the room's own.
static func cover_window_light(item: CanvasItem) -> void:
	item.visibility_layer |= COVER_LAYER
	item.add_to_group(COVER_GROUP)


## The cover view's picture, for a window stand-in's `window_cover` (null outside a run).
static func window_cover() -> Texture2D:
	return instance._cover_view.get_texture() if is_instance_valid(instance) else null


## Draws `item` unlit: shown exactly as drawn (its own light), while anything drawn over it
## is lit as usual. For things behind everything else: Recursheol's sky and what drifts in
## it, the landing deck's billboards. Its light on the room needs real emitters. (See the class notes, 6.)
static func draw_unlit(item: CanvasItem) -> void:
	item.visibility_layer |= UNLIT_LAYER
	item.add_to_group(UNLIT_GROUP)


## Where emitters' stand-ins go (null outside a run).
static func emitter_root() -> Node2D:
	return instance._emitters if is_instance_valid(instance) else null


## Where self-lit stand-ins go (null outside a run): sprites added here (additive, in
## world coordinates) light up the lightmap where they are, so the real sprite they stand
## in for shows at full brightness. Thin lines need a gain of several times 1, as the
## lightmap is half resolution.
static func self_lit_root() -> Node2D:
	return instance._self_lit if is_instance_valid(instance) else null


## Whether any of `world_rect` is in view (always true outside a run). For skipping
## animation work off screen.
static func is_on_screen(world_rect: Rect2) -> bool:
	return not is_instance_valid(instance) or view_rect.intersects(world_rect)


## Whether `rect` (in `item`'s own coordinates) is within `margin` px of the screen, by the
## canvas transform as it is now: unlike view_rect (set as the last frame drew), it's never a
## frame late on arrival, and it works headless. For skipping off-screen animation.
static func is_in_view(item: CanvasItem, rect: Rect2, margin: float = 0.0) -> bool:
	return item.get_viewport_rect().grow(margin).intersects(item.get_global_transform_with_canvas() * rect)


## A soft round light that fades out: hits, kills, parries, zaps. With Reduce Flashing
## on it's dimmer and fades over at least KitSettings.CALM_FLASH_TIME.
static func flash(at: Vector2, color: Color, radius: float, energy: float, duration: float) -> void:
	var root: Node2D = emitter_root()
	if root == null:
		return
	if KitSettings.reduce_flashing:
		energy *= KitSettings.CALM_FLASH_SHARE
		duration = maxf(duration, KitSettings.CALM_FLASH_TIME)
	var light: Sprite2D = make_blob(color, energy)
	light.global_position = at
	light.scale = Vector2.ONE * radius * 2.0 / blob_texture().get_width()
	root.add_child(light)
	var fade: Tween = light.create_tween()
	fade.tween_property(light, "modulate", Color(0, 0, 0, 1), duration).set_ease(Tween.EASE_OUT)
	fade.tween_callback(light.queue_free)


## A ring of light swelling from `from` to `to` px round `at` over `duration` seconds and
## fading as it goes: an emitter, so walls and racks throw moving shadows behind it as it
## sweeps past them. With Reduce Flashing on it's dimmer (as flash()).
static func ring(at: Vector2, from: float, to: float, color: Color, energy: float, duration: float) -> void:
	var root: Node2D = emitter_root()
	if root == null:
		return
	if KitSettings.reduce_flashing:
		energy *= KitSettings.CALM_FLASH_SHARE
	var light := Sprite2D.new()
	light.texture = ring_texture()
	light.visibility_layer = EMIT_LAYER
	light.material = additive_material()
	light.modulate = Color(color.r * energy, color.g * energy, color.b * energy, 1.0)
	light.global_position = at
	var size: float = ring_texture().get_width()
	light.scale = Vector2.ONE * from * 2.0 / size
	root.add_child(light)
	var sweep: Tween = light.create_tween()
	sweep.tween_property(light, "scale", Vector2.ONE * to * 2.0 / size, duration) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	sweep.parallel().tween_property(light, "modulate", Color(0, 0, 0, 1), duration).set_ease(Tween.EASE_IN)
	sweep.tween_callback(light.queue_free)


## A thin bright band round the edge of a disc fading out on both sides, shared by every ring.
static func ring_texture() -> GradientTexture2D:
	if _ring == null:
		_ring = GradientTexture2D.new()
		_ring.width = 128
		_ring.height = 128
		_ring.fill = GradientTexture2D.FILL_RADIAL
		_ring.fill_from = Vector2(0.5, 0.5)
		_ring.fill_to = Vector2(1.0, 0.5)
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 0.35), Color.WHITE, Color(1, 1, 1, 0)])
		gradient.offsets = PackedFloat32Array([0.0, 0.6, 0.85, 0.94, 1.0])
		_ring.gradient = gradient
	return _ring


## A sprite drawing a soft additive disc of light (for the light buffer).
static func make_blob(color: Color, energy: float) -> Sprite2D:
	var light := Sprite2D.new()
	light.texture = blob_texture()
	light.visibility_layer = EMIT_LAYER
	light.modulate = Color(color.r * energy, color.g * energy, color.b * energy, 1.0)
	light.material = additive_material()
	return light


## One additive material shared by every light drawn into the light buffer (their colours
## go in `modulate`, so they never need one of their own, and shared they batch).
static func additive_material() -> CanvasItemMaterial:
	if _additive == null:
		_additive = CanvasItemMaterial.new()
		_additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _additive


## A plain white texture of `size`, shared: for quads a shader draws all of (sun shafts,
## the town gate's rift), where the texture only gives the sprite its size.
static func blank_texture(size: Vector2i) -> ImageTexture:
	if not _blanks.has(size):
		var image := Image.create_empty(maxi(size.x, 1), maxi(size.y, 1), false, Image.FORMAT_L8)
		image.fill(Color.WHITE)
		_blanks[size] = ImageTexture.create_from_image(image)
	return _blanks[size]


## White in the middle fading to nothing at the edge, shared by every light.
static func blob_texture() -> GradientTexture2D:
	if _blob == null:
		_blob = GradientTexture2D.new()
		_blob.width = 64
		_blob.height = 64
		_blob.fill = GradientTexture2D.FILL_RADIAL
		_blob.fill_from = Vector2(0.5, 0.5)
		_blob.fill_to = Vector2(1.0, 0.5)
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		_blob.gradient = gradient
	return _blob


## Gives every rectangular solid under `root` (walls, racks, platforms, door plugs) a
## matching LightOccluder2D, so it blocks light and casts shadows. The occluders are
## children of their bodies, so they go when the body goes (a smashed rack). Shapes
## with the "lets_light_through" meta are skipped (the thin climbing ledges along side
## rooms' art, hanging lamps' hitboxes).
static func occlude_tree(root: Node) -> void:
	for body in root.find_children("*", "StaticBody2D", true, false):
		for shape in body.get_children():
			if shape is CollisionShape2D and shape.shape is RectangleShape2D \
					and not shape.get_meta(&"lets_light_through", false):
				var half: Vector2 = shape.shape.size / 2.0
				var polygon := OccluderPolygon2D.new()
				polygon.polygon = PackedVector2Array([-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)])
				var occluder := LightOccluder2D.new()
				occluder.occluder = polygon
				occluder.position = shape.position
				occluder.rotation = shape.rotation
				occluder.visible = not shape.disabled
				body.add_child(occluder)
				shape.set_meta(&"occluder", occluder)
