extends Node
## The world's clock for shaders: advances the `game_time` shader global every frame the
## game isn't paused (and slows with Engine.time_scale, so hit-stop and slow motion slow
## the shaders too). Kit shaders animate on `game_time`, never `TIME`, so a pause menu
## freezes the world, effects included. Menus that should keep moving under a pause can
## use `TIME` instead. Added as the `KitClock` autoload by the plugin.

## Seconds of unpaused game time since start (wraps every hour to keep float precision).
var game_time: float = 0.0

const WRAP: float = 3600.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	KitSettings.push_globals()


func _process(delta: float) -> void:
	game_time = fmod(game_time + delta, WRAP)
	RenderingServer.global_shader_parameter_set(&"game_time", game_time)
