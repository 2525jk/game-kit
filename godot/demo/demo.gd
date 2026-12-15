extends Node2D
## The kit's showroom: a dark room lit by the comic-book GI lighting, with walls casting
## shadows, a pulsing lamp, a flickering one, a fan cookie light, drifting embers, and a
## light you steer with the mouse (it leaves a trail).
##   Left click:  a hit (impact sparks + a light flash + a shockwave + hit-stop)
##   Right click: a kill (glitch ring + a light ring + a screen glitch + slow motion)
##   1 / 2 / 3:   cycle the cookie preset, toggle Reduce Flashing, toggle High Brightness
## Everything is built in code so it reads top to bottom as a usage example.

const IMPACT_FX: GDScript = preload("res://addons/game_kit/fx/impact_fx.gd")
const TRAIL: GDScript = preload("res://addons/game_kit/fx/trail.gd")
const SCREEN_FX: GDScript = preload("res://addons/game_kit/fx/screen_fx.gd")
const AIR_MOTES: GDScript = preload("res://addons/game_kit/fx/air_motes.gd")
const FONT: Font = preload("res://addons/game_kit/fonts/s0ft_bold.fnt")

const VIEW := Vector2(640, 360)
const FLOOR_COLOR := Color(0.36, 0.4, 0.5)
const WALL_COLOR := Color(0.16, 0.18, 0.24)
## Wall rectangles (x, y, w, h): the outer shell and a few pillars to throw shadows.
const WALLS: Array[Rect2] = [
	Rect2(0, 0, 640, 24), Rect2(0, 336, 640, 24), Rect2(0, 0, 24, 360), Rect2(616, 0, 24, 360),
	Rect2(180, 110, 40, 40), Rect2(420, 210, 40, 40), Rect2(300, 60, 16, 90), Rect2(120, 240, 90, 16),
]

var _cursor_light: Node2D
var _cookie: CookieLight
var _cookie_index: int = 0
var _screen_fx: Node2D
var _juice: TimeJuice
var _status: Label


func _ready() -> void:
	# 1. The world: floor and walls (StaticBody2D rectangles; occlude_tree gives them shadows).
	# The room draws in a child node: the Lighting's parent (this node) is put on the light
	# buffer's layer, so anything it draws itself would count as a light source.
	var room := Node2D.new()
	room.name = "Room"
	room.draw.connect(_draw_room.bind(room))
	add_child(room)
	for rect in WALLS:
		var body := StaticBody2D.new()
		body.position = rect.get_center()
		var shape := CollisionShape2D.new()
		shape.shape = RectangleShape2D.new()
		shape.shape.size = rect.size
		body.add_child(shape)
		add_child(body)
	Lighting.occlude_tree(self)

	# 2. The lighting itself. It must sit in the world (it shares the viewport's World2D).
	var lighting := Lighting.new()
	lighting.ambient = Color(0.22, 0.25, 0.36)
	add_child(lighting)

	# 3. Light sources: emitters are children of whatever they light from.
	_add_lamp(Vector2(90, 80), Color(1.0, 0.75, 0.4), 70.0, 1.6).pulse_speed = 1.2
	_add_lamp(Vector2(540, 290), Color(0.45, 0.9, 1.0), 80.0, 1.8).flicker = 0.6
	_add_lamp(Vector2(520, 70), Color(1.0, 0.35, 0.5), 50.0, 1.4)
	_cookie = CookieLight.from_preset(CookieLight.PRESETS.keys()[_cookie_index])
	_cookie.position = Vector2(330, 250)
	add_child(_cookie)

	# 4. The mouse light, with a trail behind it.
	_cursor_light = Node2D.new()
	_cursor_light.position = VIEW / 2.0
	_cursor_light.add_child(LightEmitter.make(Color(0.8, 0.95, 1.0), 46.0, 1.3))
	add_child(_cursor_light)
	TRAIL.follow(_cursor_light, Color(0.45, 0.94, 0.97), 3)

	# 5. Air: embers that glow on their own (glow = true draws them over the lighting).
	var motes: Node2D = AIR_MOTES.new()
	add_child(motes)
	motes.configure(40, Color(1.0, 0.6, 0.3), Vector2(3, -6), true)

	# 6. Screen effects (shockwaves and glitch), over the lit world.
	_screen_fx = SCREEN_FX.new()
	add_child(_screen_fx)
	_juice = TimeJuice.new()  # (in a game, make it an autoload)
	add_child(_juice)

	# 7. UI on its own layer: a glitching title and the controls.
	var ui := CanvasLayer.new()
	add_child(ui)
	var title := GlitchLabel.new()
	title.text = "GAME KIT"
	title.position = Vector2(32, 30)
	title.add_theme_font_override(&"font", FONT)
	title.add_theme_font_size_override(&"font_size", 20)
	ui.add_child(title)
	_status = Label.new()
	_status.position = Vector2(32, 312)
	_status.add_theme_font_override(&"font", FONT)
	_status.add_theme_font_size_override(&"font_size", 10)
	ui.add_child(_status)
	_refresh_status()


func _draw_room(room: Node2D) -> void:
	room.draw_rect(Rect2(Vector2.ZERO, VIEW), FLOOR_COLOR)
	for x in range(0, 640, 32):  # floor tiles, so the light has something to fall on
		room.draw_line(Vector2(x, 0), Vector2(x, 360), FLOOR_COLOR.darkened(0.15))
	for y in range(0, 360, 32):
		room.draw_line(Vector2(0, y), Vector2(640, y), FLOOR_COLOR.darkened(0.15))
	for rect in WALLS:
		room.draw_rect(rect, WALL_COLOR)
		room.draw_rect(Rect2(rect.position, Vector2(rect.size.x, 3)), WALL_COLOR.lightened(0.3))


func _add_lamp(at: Vector2, color: Color, radius: float, energy: float) -> LightEmitter:
	var lamp := LightEmitter.make(color, radius, energy)
	lamp.position = at
	add_child(lamp)
	return lamp


func _process(_delta: float) -> void:
	_cursor_light.position = _cursor_light.position.lerp(get_global_mouse_position(), 0.25)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var at: Vector2 = make_input_local(event).position
		if event.button_index == MOUSE_BUTTON_LEFT:
			var direction: Vector2 = (at - VIEW / 2.0).normalized()
			IMPACT_FX.hit(self, at, direction, true)
			Lighting.flash(at, Color(1.0, 0.95, 0.9), 40.0, 2.0, 0.2)
			_screen_fx.wave(at, 3.0, 170.0, 0.45)
			_juice.hit_stop(0.06)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			IMPACT_FX.kill(self, at, 24.0)
			Lighting.ring(at, 12.0, 300.0, Color(0.6, 0.95, 1.0), 1.4, 1.0)
			_screen_fx.glitch(0.8, 0.3)
			_juice.slow_motion(0.35)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				_cookie_index = (_cookie_index + 1) % CookieLight.PRESETS.size()
				var next := CookieLight.from_preset(CookieLight.PRESETS.keys()[_cookie_index])
				next.position = _cookie.position
				_cookie.queue_free()
				_cookie = next
				add_child(_cookie)
			KEY_2:
				KitSettings.reduce_flashing = not KitSettings.reduce_flashing
			KEY_3:
				KitSettings.high_brightness = not KitSettings.high_brightness
		KitSettings.push_globals()
		_refresh_status()


func _refresh_status() -> void:
	_status.text = "CLICK: HIT  RIGHT CLICK: KILL  1: COOKIE (%s)  2: CALM %s  3: BRIGHT %s" % [
		CookieLight.PRESETS.keys()[_cookie_index].to_upper(),
		"ON" if KitSettings.reduce_flashing else "OFF",
		"ON" if KitSettings.high_brightness else "OFF"]
