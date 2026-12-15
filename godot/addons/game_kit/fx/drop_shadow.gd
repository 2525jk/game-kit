extends Node2D
## A soft pixel shadow under something that stands or floats in the world (the mousebot,
## viruses, bosses, NPCs, pickups), so it reads as standing on the floor rather than pasted
## over it. Top-down it lies at the owner's feet (its origin). In side view (`side_view`,
## which main.gd sets per room) it falls on whatever is under the owner (the floor, a ledge,
## a crate: a ray down the world and ledge layers), smaller and fainter the higher the owner
## is, so a jump shows where it will land; with nothing under it within DROP_REACH it hides.
## A pixel ellipse (a solid core, a checkered rim), drawn behind its owner's sprite
## (show_behind_parent) and under the lighting, so it shows where light falls and sinks into
## the dark. It fades with a `follow` sprite (spawning in, dying, being cured).
## Visual only. Used via preload (no class_name): attach(owner, width).

## The shadow's colour: a deep blue-black, like the lighting's inky shadow tone.
const COLOR: Color = Color(0.02, 0.02, 0.07)
## How dark the core is (alpha); the rim is a checkerboard of it.
const STRENGTH: float = 0.6
## Height over width: top-down the floor is seen from above at a slant, side view edge-on.
const TOP_DOWN_SQUASH: float = 0.4
const SIDE_SQUASH: float = 0.2
## Side view: how far down it looks for something to fall on (px), and how small and faint
## it gets at that height.
const DROP_REACH: float = 150.0
const FAR_SHARE: float = 0.4
## The physics layers it falls on: the world and the one-way ledges (Player.LEDGE_LAYER).
const GROUND_MASK: int = 1 | 16
const SELF_PATH: String = "res://addons/game_kit/fx/drop_shadow.gd"

## The room on screen is seen side-on (main.gd sets it with the lighting's face_on).
static var side_view: bool = false
## Ellipse textures by size (shared).
static var _textures: Dictionary = {}
## Where each sprite sheet's art stands (feet_of()), by sheet and frame size.
static var _feet: Dictionary = {}

## Its full width (px) on the floor.
var width: float = 16.0
## How dark it is, times STRENGTH.
var strength: float = 1.0
## Fades with this sprite's alpha and hides with it (null: always shown with its owner).
var follow: CanvasItem
## Where it sits under the owner, top-down (px).
var offset: Vector2 = Vector2(0, 1)
var _owner: Node2D
## Side view: the ground found under the owner this tick (null: none in reach), and how
## high over it the owner is.
var _ground_y: float = 0.0
var _height: float = 0.0
var _grounded: bool = true
## What it draws: [size, top-left, alpha], or empty for nothing. It redraws only when this
## changes (most shadows, top-down, never do).
var _drawn: Array = []


## Whether the room on screen is seen side-on (main.gd, per room): shadows fall on the floor
## below in side view.
static func set_side_view(side: bool) -> void:
	side_view = side


## Hangs a shadow `width` px wide under `owner` (a Node2D standing at its feet), fading with
## `follow` if given. Top-down it lies under the feet drawn in `follow`'s art (its first
## frame's lowest pixels: sheets draw their figures standing a few pixels below the
## origin), else at the origin. Returns it.
static func attach(host: Node2D, owner_width: float, follow_sprite: CanvasItem = null, how_dark: float = 1.0) -> Node2D:
	var shadow: Node2D = load(SELF_PATH).new()
	shadow.name = "DropShadow"
	shadow.width = owner_width
	shadow.follow = follow_sprite
	shadow.strength = how_dark
	if follow_sprite is Sprite2D:
		var feet: float = feet_of(follow_sprite)
		if not is_nan(feet):
			shadow.offset = Vector2(0, feet - 1.0)
	host.add_child(shadow)
	return shadow


## Where `sprite`'s art stands, in its parent's coordinates: the lowest drawn row of its
## first frame (cached per sheet). NAN for art that isn't a plain texture (a 3D model's
## picture stands on the origin already).
static func feet_of(sprite: Sprite2D) -> float:
	var texture: Texture2D = sprite.texture
	if texture == null or texture is ViewportTexture or sprite.region_enabled:
		return NAN
	@warning_ignore("integer_division")
	var frame: Vector2i = Vector2i(texture.get_width() / maxi(sprite.hframes, 1), texture.get_height() / maxi(sprite.vframes, 1))
	var key: String = "%s:%d:%d" % [texture.resource_path if not texture.resource_path.is_empty() else str(texture.get_rid()), frame.x, frame.y]
	if not _feet.has(key):
		var image: Image = texture.get_image()
		if image == null or image.is_empty():
			_feet[key] = NAN
		else:
			if image.is_compressed():
				image.decompress()
			var used: Rect2i = image.get_region(Rect2i(Vector2i.ZERO, frame)).get_used_rect()
			_feet[key] = NAN if used.size == Vector2i.ZERO else float(used.end.y)
	var bottom: float = _feet[key]
	if is_nan(bottom):
		return NAN
	var top: float = sprite.offset.y - (frame.y / 2.0 if sprite.centered else 0.0)
	return sprite.position.y + (top + bottom) * sprite.scale.y


## A width that suits a body's collision shape: a circle's diameter or a box's width, and a
## little more.
static func width_for(shape: Shape2D, fallback: float = 16.0) -> float:
	if shape is CircleShape2D:
		return shape.radius * 2.0 + 4.0
	if shape is RectangleShape2D:
		return shape.size.x + 2.0
	if shape is CapsuleShape2D:
		return shape.radius * 2.0 + 4.0
	return fallback


func _ready() -> void:
	_owner = get_parent() as Node2D
	show_behind_parent = true  # (under the owner's own sprite, whatever their order)


func _physics_process(_delta: float) -> void:
	_grounded = true
	_height = 0.0
	if side_view and _owner != null:
		_find_ground()
	var look: Array = _look()
	if look != _drawn:
		_drawn = look
		queue_redraw()


## Side view: the first thing under the owner on the world or ledge layers, skipping talkable
## NPCs' bodies (they're on the world layer, but nobody stands on them).
func _find_ground() -> void:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var from: Vector2 = _owner.global_position + Vector2(0, -2)
	var exclude: Array[RID] = []
	if _owner is CollisionObject2D:
		exclude.append(_owner.get_rid())
	for attempt in 3:
		var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, DROP_REACH), GROUND_MASK, exclude)
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			_grounded = false
			return
		var collider: Object = hit.collider
		if collider is Node and (collider as Node).is_in_group(&"interactables"):
			exclude.append(hit.rid)
			continue
		_ground_y = hit.position.y
		_height = maxf(_ground_y - _owner.global_position.y, 0.0)
		return
	_grounded = false


func _draw() -> void:
	if not _drawn.is_empty():
		draw_texture(_texture(_drawn[0]), _drawn[1], Color(1, 1, 1, _drawn[2]))


## What it shows now: [size, top-left, alpha], or empty when it shows nothing.
func _look() -> Array:
	var alpha: float = strength
	if follow != null:
		alpha *= follow.modulate.a * follow.self_modulate.a if follow.is_visible_in_tree() else 0.0
		if follow is Node2D:  # (shrinking away: down the teleporter's hole, into a rift)
			var scale_now: Vector2 = (follow as Node2D).scale.abs()
			alpha *= clampf(minf(scale_now.x, scale_now.y), 0.0, 1.0)
	var size: Vector2i
	var at: Vector2 = offset
	if side_view:
		if not _grounded:
			return []
		var near: float = 1.0 - clampf(_height / DROP_REACH, 0.0, 1.0) * (1.0 - FAR_SHARE)
		var wide: int = maxi(roundi(width * near / 2.0) * 2, 4)
		size = Vector2i(wide, maxi(roundi(wide * SIDE_SQUASH), 2))
		alpha *= near
		at = Vector2(0, _height + 1.0)
	else:
		var wide: int = maxi(roundi(width / 2.0) * 2, 4)
		size = Vector2i(wide, maxi(roundi(wide * TOP_DOWN_SQUASH), 2))
	if alpha <= 0.01:
		return []
	return [size, (at - Vector2(size) / 2.0).round(), alpha]


## A pixel ellipse `size` big: the shadow colour, solid in the middle and checkered at its rim.
static func _texture(size: Vector2i) -> ImageTexture:
	if _textures.has(size):
		return _textures[size]
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var half: Vector2 = Vector2(size) / 2.0
	for y in size.y:
		for x in size.x:
			var d: Vector2 = (Vector2(x, y) + Vector2(0.5, 0.5) - half) / half
			var reach: float = d.length_squared()
			if reach < 0.5 or (reach < 1.0 and (x + y) % 2 == 0):
				image.set_pixel(x, y, Color(COLOR, STRENGTH))
	var texture := ImageTexture.create_from_image(image)
	_textures[size] = texture
	return texture
