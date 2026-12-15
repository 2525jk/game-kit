class_name GlitchLabel
extends Label
## A heading that decays: it reads cleanly most of the time, then every few seconds
## it glitches for a split second: the letters switch to the corrupted font (`corrupt_font`), a
## character or two scrambles into junk, the colour tears red or cyan, and (outside
## containers) it jumps a pixel or two sideways. Then it snaps back.

const CORRUPT_FONT: Font = preload("res://addons/game_kit/fonts/s0ft_bold_corrupt.fnt")
## The font a glitch swaps in (any font: the kit ships the s0ft corrupt fonts).
@export var corrupt_font: Font = CORRUPT_FONT

const JUNK: String = "#%&@$*/\\|01<>"
const TEAR_COLORS: Array[Color] = [Color(1.0, 0.3, 0.5), Color(0.45, 0.94, 0.97)]

## Seconds between glitches (picked at random in this range).
@export var interval_min: float = 1.5
@export var interval_max: float = 5.0
## How long one glitch lasts.
@export var burst_time: float = 0.12
## How many characters scramble per glitch (0 = only the font and colour glitch).
@export var max_scrambled: int = 2

var _timer: float = 0.0
var _glitching: bool = false
var _clean_text: String
var _shown_text: String
var _home: Vector2
## The font it was given before a glitch (null: the theme's), put back after it.
var _own_font: Font


func _ready() -> void:
	_timer = randf_range(interval_min, interval_max)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if KitSettings.reduce_flashing:  # (Reduce Flashing: the text holds still)
		if _glitching:
			_end_glitch()
		return
	_timer -= delta
	if _timer > 0.0:
		return
	if _glitching:
		_end_glitch()
		_timer = randf_range(interval_min, interval_max)
	else:
		_start_glitch()
		_timer = burst_time * randf_range(0.6, 1.4)


func _start_glitch() -> void:
	_glitching = true
	_clean_text = text
	_own_font = get_theme_font(&"font") if has_theme_font_override(&"font") else null
	add_theme_font_override(&"font", corrupt_font)
	modulate = TEAR_COLORS.pick_random()
	var chars: PackedStringArray = _clean_text.split("")
	for i in randi_range(0, max_scrambled if chars.size() > 0 else 0):
		var spot: int = randi_range(0, chars.size() - 1)
		if chars[spot] not in [" ", "\n"]:
			chars[spot] = JUNK[randi_range(0, JUNK.length() - 1)]
	_shown_text = "".join(chars)
	text = _shown_text
	if not get_parent() is Container:
		_home = position
		position += Vector2(randi_range(-2, 2), 0)


func _end_glitch() -> void:
	_glitching = false
	if get_theme_font(&"font") in [corrupt_font]:  # (given a new one meanwhile, it keeps that)
		if _own_font != null:
			add_theme_font_override(&"font", _own_font)
		else:
			remove_theme_font_override(&"font")
	modulate = Color.WHITE
	if text == _shown_text:  # someone else may have changed the text meanwhile
		text = _clean_text
	if not get_parent() is Container:
		position = _home
