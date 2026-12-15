extends Node2D
## A streak left behind something that flies (virus packets, the mousebot's pings), so
## which way it's going reads at a glance. It keeps where the flier was over its last
## POINTS physics ticks and draws a line back through them that thins from `width` px to
## one and fades out toward the tail, in `color` (the flier may change it: a parried packet
## turns cyan). In world space (top_level), at the flier's z (over the lighting, full
## bright); a sibling of the flier, so when the flier pops it lingers a moment, shrinking
## into the spot where it went, then frees itself. Visual only. Used via preload (no
## class_name): follow(flier, color).

const SELF_PATH: String = "res://addons/game_kit/fx/trail.gd"
## How many past places it keeps (one a physics tick), and how solid the newest part is.
const POINTS: int = 6
const HEAD_ALPHA: float = 0.75

var color: Color = Color.WHITE
## Pixels wide at the head (2 for packets, 1 for small things).
var width: int = 2
var _flier: WeakRef
var _points: PackedVector2Array = PackedVector2Array()


## A trail behind `flier` (added beside it, so it outlives it), in `color`.
static func follow(flier: Node2D, trail_color: Color, head_width: int = 2) -> Node2D:
	var trail: Node2D = load(SELF_PATH).new()
	trail.name = "Trail"
	trail.color = trail_color
	trail.width = head_width
	trail._flier = weakref(flier)
	trail.top_level = true
	trail.z_index = flier.z_index
	trail._place.call_deferred()  # (the flier's parent may be busy: it's often fired mid-physics)
	return trail


## Goes in beside the flier, or away if the flier is already gone.
func _place() -> void:
	var flier: Node2D = _flier.get_ref() as Node2D
	if is_instance_valid(flier) and flier.is_inside_tree() and not flier.is_queued_for_deletion():
		flier.add_sibling(self)
	else:
		queue_free()


func _physics_process(_delta: float) -> void:
	var flier: Node2D = _flier.get_ref() as Node2D if _flier != null else null
	if is_instance_valid(flier) and flier.is_inside_tree():
		_points.append(flier.global_position)
		if _points.size() > POINTS:
			_points.remove_at(0)
	elif _points.size() > 0:
		_points.remove_at(0)  # (gone: the tail catches up with where it went)
	else:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var count: int = _points.size()
	for i in range(1, count):
		var share: float = float(i) / float(POINTS)
		var segment_color: Color = Color(color, HEAD_ALPHA * share)
		var thick: float = float(width) if i >= count - 2 else 1.0
		var from: Vector2 = _points[i - 1].floor() + Vector2(0.5, 0.5)
		var to: Vector2 = _points[i].floor() + Vector2(0.5, 0.5)
		draw_line(from, to, segment_color, -1.0 if thick <= 1.0 else thick)
