@tool
extends EditorPlugin
## Enabling the plugin sets up what the kit's shaders and scripts expect:
## - the shader globals `game_time`, `calm_flashes` and `high_brightness` (Project Settings >
##   Shader Globals), which every kit shader may read;
## - the `KitClock` autoload, which advances `game_time` while the game isn't paused.
## Disabling it removes the autoload but leaves the globals (shaders would fail without them).

const GLOBALS: Dictionary = {
	"game_time": 0.0,
	"calm_flashes": 0.0,
	"high_brightness": 0.0,
}
const CLOCK_PATH: String = "res://addons/game_kit/core/kit_clock.gd"


func _enable_plugin() -> void:
	for global_name in GLOBALS:
		var key: String = "shader_globals/" + global_name
		if not ProjectSettings.has_setting(key):
			ProjectSettings.set_setting(key, {"type": "float", "value": GLOBALS[global_name]})
	ProjectSettings.save()
	add_autoload_singleton("KitClock", CLOCK_PATH)


func _disable_plugin() -> void:
	remove_autoload_singleton("KitClock")
