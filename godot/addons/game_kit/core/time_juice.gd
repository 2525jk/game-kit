class_name TimeJuice
extends Node
## Hit-stop and slow motion that can never get stuck. Add one to your game (an autoload is
## easiest: Project Settings > Globals, name it e.g. `Juice`), then:
##   Juice.hit_stop(0.08)      # a near-freeze so a blow feels heavy
##   Juice.slow_motion(0.35)   # the beat after the last enemy falls (real seconds)
##
## Both set Engine.time_scale and a watchdog puts it back in *real* time (Time.get_ticks_msec,
## which time_scale can't slow), so a missed timer or a scene change mid-freeze can't leave
## the game crawling. Overlapping calls extend rather than stack; slow motion waits for any
## hit-stop to finish first; and the watchdog only resets a speed it set itself, so another
## system's time_scale is left alone. Harvested from roguelike-s0ftware's Juice autoload.

## Time scale while hit-stop runs (a near-freeze; 0 would stop _process deltas entirely).
@export var hit_stop_scale: float = 0.05
## Time scale during slow motion.
@export var slow_scale: float = 0.3

## Real time (msec) when the current hit-stop / slow motion ends; 0 = none.
var _hit_stop_until: int = 0
var _slow_until: int = 0


## Restores normal speed once the hit-stop (then any slow motion) has passed.
func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_msec()
	if _hit_stop_until > 0 and now >= _hit_stop_until:
		_hit_stop_until = 0
		Engine.time_scale = slow_scale if now < _slow_until else 1.0
	if _slow_until > 0 and now >= _slow_until and _hit_stop_until == 0:
		_slow_until = 0
		if is_equal_approx(Engine.time_scale, slow_scale):  # (unless something else set it since)
			Engine.time_scale = 1.0


## Freezes the game for `duration` real seconds so an impact feels heavy.
func hit_stop(duration: float) -> void:
	_hit_stop_until = maxi(_hit_stop_until, Time.get_ticks_msec() + int(duration * 1000.0))
	Engine.time_scale = hit_stop_scale


## Slows the game to slow_scale for `duration` real seconds, after any hit-stop running.
## Ignored while time runs fast (tests fast-forwarding with time_scale > 1).
func slow_motion(duration: float) -> void:
	if Engine.time_scale > 1.0:
		return
	_slow_until = maxi(_slow_until, Time.get_ticks_msec() + int(duration * 1000.0))
	if _hit_stop_until == 0:
		Engine.time_scale = slow_scale


func is_hit_stopped() -> bool:
	return _hit_stop_until > 0


func is_slowed() -> bool:
	return _slow_until > 0
