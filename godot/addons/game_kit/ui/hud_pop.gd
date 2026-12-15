extends RefCounted
## Cartoon motion for the HUD: squash and stretch. Each call sets a control off from a
## bent shape and lets it spring back to rest (scale one, no turn), round its middle. A
## control keeps its running pop in a meta, so a new one replaces it instead of fighting
## it. Preloaded where it's used (no class_name).

const TWEEN_META: StringName = &"hud_pop_tween"


## Springs back to rest from `from` (a scale) over `time` seconds.
static func spring(control: Control, from: Vector2, time: float = 0.4,
		transition: Tween.TransitionType = Tween.TRANS_ELASTIC) -> Tween:
	var tween: Tween = _fresh(control)
	control.scale = from
	tween.tween_property(control, "scale", Vector2.ONE, time).set_trans(transition).set_ease(Tween.EASE_OUT)
	return tween


## Tall and thin, then back: something gained, something ready.
static func stretch(control: Control, amount: float = 0.4, time: float = 0.4) -> void:
	spring(control, Vector2(1.0 - amount * 0.5, 1.0 + amount), time)


## Wide and flat, then back: something pressed or spent.
static func squash(control: Control, amount: float = 0.3, time: float = 0.4) -> void:
	spring(control, Vector2(1.0 + amount, 1.0 - amount * 0.6), time)


## Squashed and knocked askew, wobbling back: something hit.
static func jolt(control: Control, amount: float = 0.4, degrees: float = 18.0, time: float = 0.5) -> void:
	var tween: Tween = spring(control, Vector2(1.0 + amount, 1.0 - amount * 0.6), time)
	control.rotation = deg_to_rad(degrees)
	tween.parallel().tween_property(control, "rotation", 0.0, time).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Grows in from nothing with a little overshoot, `delay` seconds from now.
static func appear(control: Control, delay: float = 0.0, time: float = 0.3) -> void:
	var tween: Tween = _fresh(control)
	control.scale = Vector2.ZERO
	if delay > 0.0:
		tween.tween_interval(delay)
	tween.tween_property(control, "scale", Vector2.ONE, time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## True while a pop is still running on it.
static func is_popping(control: Control) -> bool:
	var tween: Variant = control.get_meta(TWEEN_META) if control.has_meta(TWEEN_META) else null
	return tween is Tween and tween.is_valid() and tween.is_running()


## Stops the control's last pop, puts it at rest and starts a tween for the next one.
static func _fresh(control: Control) -> Tween:
	var old: Variant = control.get_meta(TWEEN_META) if control.has_meta(TWEEN_META) else null
	if old is Tween and old.is_valid():
		old.kill()
	var box: Vector2 = control.size if control.size != Vector2.ZERO else control.get_combined_minimum_size()
	control.pivot_offset = (box / 2.0).floor()
	control.scale = Vector2.ONE
	control.rotation = 0.0
	var tween: Tween = control.create_tween()
	control.set_meta(TWEEN_META, tween)
	return tween
