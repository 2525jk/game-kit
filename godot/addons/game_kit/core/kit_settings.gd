class_name KitSettings
extends RefCounted
## The few player options the kit reacts to. Set them from your own settings menu; call
## push_globals() after changing any (the shader globals follow). All static: no autoload.
##
##   KitSettings.reduce_flashing = true
##   KitSettings.push_globals()

## Accessibility: dim and slow flashes, still glitch text, calm screen tearing.
static var reduce_flashing: bool = false
## Screen shockwaves (ScreenFx.wave()) on or off.
static var screen_shake: bool = true
## Accessibility: lighting lifts dark colours (Lighting's composite reads `high_brightness`).
static var high_brightness: bool = false

## With reduce_flashing on: light flashes keep this share of their energy...
const CALM_FLASH_SHARE: float = 0.35
## ...and fade over at least this many seconds.
const CALM_FLASH_TIME: float = 0.45


static func push_globals() -> void:
	RenderingServer.global_shader_parameter_set(&"calm_flashes", 1.0 if reduce_flashing else 0.0)
	RenderingServer.global_shader_parameter_set(&"high_brightness", 1.0 if high_brightness else 0.0)
