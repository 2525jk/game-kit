extends Node2D
## Comic-book impacts, drawn pixel by pixel in code (CPU particles would move and blend
## smoothly, which pixel art can't): what Juice shows on hits, kills, parries and landings.
## One node per effect, freed when its last piece is done. Its pieces:
##   - sparks: 1px streaks along their flight, slowing and shortening (hits fly them away
##     from the attacker);
##   - a star: a white four-pointed glint at the point of impact for a few frames, with
##     shorter diagonals on a big one, shrinking away (a comic "pow" without the word);
##   - speed lines: comic radial lines bursting out round a parry or a big hit, the inner
##     ends racing the outer ones so each line shrinks to nothing as it flies out;
##   - rings: a thin shockwave circle swelling and fading; `anaglyph` ones are the viruses'
##     red/cyan split (red a pixel left, cyan a pixel right), like their glitch borders;
##   - shards: corrupted pixels (squares and torn rows) that hop a few steps a second,
##     shoved sideways and flipping colour (glitch_bits.gd's look), for kills;
##   - dust: pale specks puffing out and settling (landings, jumps, dashes), the only piece
##     drawn under the lighting (`lit`), so it shows where light falls.
## Everything else draws over the lighting (z 2), at full brightness. Reduce Flashing keeps
## the white glints small and dim (`KitSettings.reduce_flashing`). Visual only (plain
## randomness). Used via preload (no class_name): hit(), kill(), parry(), dust(), ring().

const SELF_PATH: String = "res://addons/game_kit/fx/impact_fx.gd"
## The mousebot's cyan (its pings, its parries) and the viruses' anaglyph.
const CYAN: Color = Color(0.45, 0.94, 0.97)
const GLITCH_RED: Color = Color(1.0, 0.1, 0.3)
const GLITCH_CYAN: Color = Color(0.05, 1.0, 0.92)
## Corrupted pixels' colours (glitch_bits.gd's: purple, red, blue).
const SHARD_COLORS: Array[Color] = [Color("a070ff"), Color("ff004d"), Color("3478e6")]
## Seconds between a shard's hops.
const SHARD_STEP: float = 1.0 / 14.0
## How long a spark's streak is: this many seconds of its flight behind it.
const STREAK_TIME: float = 0.022
## How much speed sparks and dust keep each second.
const SPARK_DRAG: float = 0.02
const DUST_DRAG: float = 0.05
## Reduce Flashing: the share of a glint's size and brightness kept.
const CALM_GLINT: float = 0.5

class Spark:
	var at: Vector2
	var velocity: Vector2
	var age: float = 0.0
	var life: float = 0.25
	var head: Color = Color.WHITE
	var tail: Color = CYAN
	var gravity: float = 0.0

class Star:
	var at: Vector2
	var age: float = 0.0
	var life: float = 0.1
	var size: float = 5.0
	var diagonals: bool = false
	var color: Color = CYAN

class Lines:
	var at: Vector2
	var age: float = 0.0
	var life: float = 0.18
	var angles: PackedFloat32Array = PackedFloat32Array()
	var lengths: PackedFloat32Array = PackedFloat32Array()
	var from: float = 10.0
	var to: float = 36.0
	var color: Color = Color.WHITE

class Ring:
	var at: Vector2
	var age: float = 0.0
	var life: float = 0.3
	var from: float = 4.0
	var to: float = 28.0
	var color: Color = Color.WHITE
	var anaglyph: bool = false
	var delay: float = 0.0

class Shard:
	var at: Vector2
	var velocity: Vector2
	var age: float = 0.0
	var life: float = 0.7
	var size: Vector2 = Vector2(2, 2)
	var color: int = 0

class Speck:
	var at: Vector2
	var velocity: Vector2
	var age: float = 0.0
	var life: float = 0.4
	var size: float = 1.0

var _sparks: Array[Spark] = []
var _stars: Array[Star] = []
var _lines: Array[Lines] = []
var _rings: Array[Ring] = []
var _shards: Array[Shard] = []
var _specks: Array[Speck] = []
var _since_hop: float = 0.0
## Dust's colour (under the lighting).
var _dust_color: Color = Color(0.78, 0.8, 0.88)


## A new effect node in `parent` (the current scene), over the lighting unless `lit`.
static func _make(parent: Node, lit: bool = false) -> Node2D:
	var fx: Node2D = load(SELF_PATH).new()
	fx.name = "ImpactFX"
	fx.z_index = 0 if lit else 2
	fx.z_as_relative = false
	parent.add_child(fx)
	return fx


## A hit landing at `at`, struck from `direction` (the way the blow travelled; zero: from
## all round): a glint, and sparks flying on along the blow. `big`: a heavier hit, with
## more sparks, a bigger glint and speed lines.
static func hit(parent: Node, at: Vector2, direction: Vector2, big: bool = false, color: Color = CYAN) -> Node2D:
	var fx: Node2D = _make(parent)
	var calm: float = CALM_GLINT if KitSettings.reduce_flashing else 1.0
	fx.add_star(at, (8.0 if big else 5.0) * calm, 0.12 if big else 0.08, big, color)
	var spread: float = PI if direction == Vector2.ZERO else 0.9
	var aim: Vector2 = Vector2.RIGHT if direction == Vector2.ZERO else direction.normalized()
	for i in (11 if big else 6):
		var heading: Vector2 = aim.rotated(randf_range(-spread, spread))
		fx.add_spark(at, heading * randf_range(110.0, 240.0 if big else 200.0), randf_range(0.14, 0.3), Color.WHITE, color)
	if big:
		fx.add_lines(at, 12, 9.0, 34.0, 0.16, Color(1, 1, 1, 0.9 * calm))
	return fx


## A virus deleted at `at` (its body's middle), `size` its width: the red/cyan shockwave of
## its glitch border, a burst of corrupted pixels and a few sparks.
static func kill(parent: Node, at: Vector2, size: float = 20.0) -> Node2D:
	var fx: Node2D = _make(parent)
	var reach: float = maxf(size, 12.0)
	fx.add_ring(at, reach * 0.2, reach * 1.4, 0.3, Color.WHITE, true)
	fx.add_shards(at, roundi(clampf(reach * 0.6, 8.0, 40.0)), Vector2(50.0, 150.0) * clampf(reach / 20.0, 1.0, 2.5))
	for i in 6:
		fx.add_spark(at, Vector2.from_angle(randf() * TAU) * randf_range(90.0, 180.0), randf_range(0.15, 0.3),
				Color.WHITE, GLITCH_RED if i % 2 == 0 else GLITCH_CYAN)
	return fx


## A boss deleted at `at`: rings after rings, a storm of corrupted pixels, speed lines.
static func boss_kill(parent: Node, at: Vector2) -> Node2D:
	var fx: Node2D = _make(parent)
	for i in 3:
		var ring_at: Vector2 = at + Vector2(randf_range(-16, 16), randf_range(-24, 8))
		fx.add_ring(ring_at, 8.0, 150.0 + i * 40.0, 0.7, Color.WHITE, true, i * 0.18)
	fx.add_shards(at, 120, Vector2(80.0, 320.0), Vector2(40.0, 40.0))
	fx.add_lines(at, 24, 30.0, 140.0, 0.4, Color.WHITE)
	return fx


## A perfect parry at `at`: comic speed lines bursting out, a ring and a glint.
static func parry(parent: Node, at: Vector2) -> Node2D:
	var fx: Node2D = _make(parent)
	var calm: float = CALM_GLINT if KitSettings.reduce_flashing else 1.0
	fx.add_lines(at, 16, 12.0, 46.0, 0.22, Color(1, 1, 1, calm))
	fx.add_ring(at, 6.0, 52.0, 0.3, CYAN)
	fx.add_star(at, 10.0 * calm, 0.14, true, CYAN)
	return fx


## Dust puffing up at `at` (feet on the floor), blown along `direction` (zero: out to both
## sides), `amount` specks. Drawn under the lighting.
static func dust(parent: Node, at: Vector2, direction: Vector2 = Vector2.ZERO, amount: int = 6, speed: float = 50.0) -> Node2D:
	var fx: Node2D = _make(parent, true)
	for i in amount:
		var heading: Vector2
		if direction == Vector2.ZERO:
			heading = Vector2(-1.0 if i % 2 == 0 else 1.0, randf_range(-0.5, -0.1)).normalized()
		else:
			heading = direction.normalized().rotated(randf_range(-0.6, 0.6))
		fx.add_speck(at + Vector2(randf_range(-3, 3), randf_range(-1, 1)), heading * speed * randf_range(0.5, 1.2),
				randf_range(0.3, 0.55), 2.0 if randf() < 0.35 else 1.0)
	return fx


## A lone ring swelling from `from` to `to` px over `life` seconds.
static func ring(parent: Node, at: Vector2, from: float, to: float, life: float, color: Color, anaglyph: bool = false) -> Node2D:
	var fx: Node2D = _make(parent)
	fx.add_ring(at, from, to, life, color, anaglyph)
	return fx


func add_spark(at: Vector2, velocity: Vector2, life: float, head: Color, tail: Color, gravity: float = 0.0) -> void:
	var spark := Spark.new()
	spark.at = at
	spark.velocity = velocity
	spark.life = life
	spark.head = head
	spark.tail = tail
	spark.gravity = gravity
	_sparks.append(spark)


func add_star(at: Vector2, size: float, life: float, diagonals: bool, color: Color) -> void:
	var star := Star.new()
	star.at = at
	star.size = size
	star.life = life
	star.diagonals = diagonals
	star.color = color
	_stars.append(star)


func add_lines(at: Vector2, count: int, from: float, to: float, life: float, color: Color) -> void:
	var lines := Lines.new()
	lines.at = at
	lines.from = from
	lines.to = to
	lines.life = life
	lines.color = color
	for i in count:
		lines.angles.append((i + randf_range(-0.35, 0.35)) * TAU / count)
		lines.lengths.append(randf_range(0.55, 1.0))
	_lines.append(lines)


func add_ring(at: Vector2, from: float, to: float, life: float, color: Color, anaglyph: bool = false, delay: float = 0.0) -> void:
	var circle := Ring.new()
	circle.at = at
	circle.from = from
	circle.to = to
	circle.life = life
	circle.color = color
	circle.anaglyph = anaglyph
	circle.delay = delay
	_rings.append(circle)


## `count` corrupted pixels thrown out from `at` (within `spread` of it) at `speed` (from, to).
func add_shards(at: Vector2, count: int, speed: Vector2, spread: Vector2 = Vector2(4, 4)) -> void:
	for i in count:
		var shard := Shard.new()
		shard.at = at + Vector2(randf_range(-spread.x, spread.x), randf_range(-spread.y, spread.y))
		shard.velocity = Vector2.from_angle(randf() * TAU) * randf_range(speed.x, speed.y)
		shard.life = randf_range(0.35, 0.85)
		_reshape(shard)
		_shards.append(shard)


func add_speck(at: Vector2, velocity: Vector2, life: float, size: float) -> void:
	var speck := Speck.new()
	speck.at = at
	speck.velocity = velocity
	speck.life = life
	speck.size = size
	_specks.append(speck)


## How many pieces are still going.
func pieces() -> int:
	return _sparks.size() + _stars.size() + _lines.size() + _rings.size() + _shards.size() + _specks.size()


func _process(delta: float) -> void:
	var drag: float = pow(SPARK_DRAG, delta)
	for spark in _sparks:
		spark.age += delta
		spark.velocity = spark.velocity * drag + Vector2(0.0, spark.gravity * delta)
		spark.at += spark.velocity * delta
	var dust_drag: float = pow(DUST_DRAG, delta)
	for speck in _specks:
		speck.age += delta
		speck.velocity = speck.velocity * dust_drag + Vector2(0.0, -6.0 * delta)
		speck.at += speck.velocity * delta
	for star in _stars:
		star.age += delta
	for burst in _lines:
		burst.age += delta
	for circle in _rings:
		circle.age += delta
	_hop_shards(delta)
	if not _sparks.is_empty():
		_sparks = _sparks.filter(func(spark: Spark) -> bool: return spark.age < spark.life)
	if not _specks.is_empty():
		_specks = _specks.filter(func(speck: Speck) -> bool: return speck.age < speck.life)
	if not _stars.is_empty():
		_stars = _stars.filter(func(star: Star) -> bool: return star.age < star.life)
	if not _lines.is_empty():
		_lines = _lines.filter(func(burst: Lines) -> bool: return burst.age < burst.life)
	if not _rings.is_empty():
		_rings = _rings.filter(func(circle: Ring) -> bool: return circle.age < circle.delay + circle.life)
	if not _shards.is_empty():
		_shards = _shards.filter(func(shard: Shard) -> bool: return shard.age < shard.life)
	if pieces() == 0:
		queue_free()
	else:
		queue_redraw()


## Shards hop a few times a second (the glitch shader's beat), not smoothly.
func _hop_shards(delta: float) -> void:
	if _shards.is_empty():
		return
	_since_hop += delta
	if _since_hop < SHARD_STEP:
		return
	var drag: float = pow(0.04, _since_hop)
	for shard in _shards:
		shard.age += _since_hop
		shard.velocity = shard.velocity * drag + Vector2(0.0, 40.0 * _since_hop)
		shard.at += shard.velocity * _since_hop
		if randf() < 0.3:
			shard.at.x += randf_range(-6.0, 6.0)
		if randf() < 0.25:
			_reshape(shard)
	_since_hop = 0.0


## A new colour, and a block of 2px or 3px or a torn-off row, a pixel or two thick.
func _reshape(shard: Shard) -> void:
	shard.color = randi() % SHARD_COLORS.size()
	match randi() % 3:
		0:
			shard.size = Vector2.ONE * 2.0
		1:
			shard.size = Vector2(3.0, randi_range(2, 3))
		2:
			shard.size = Vector2(randi_range(4, 11), randi_range(1, 2))


## The middle of the pixel holding `at` (lines drawn through pixel middles stay crisp).
static func _px(at: Vector2) -> Vector2:
	return at.floor() + Vector2(0.5, 0.5)


func _draw() -> void:
	for speck in _specks:
		var fade: float = 1.0 - speck.age / speck.life
		if fade < 0.4 and (int(speck.at.x) + int(speck.at.y)) % 2 == 0:
			continue  # (thinning out, a checkerboard at a time)
		draw_rect(Rect2(speck.at.floor(), Vector2.ONE * speck.size), Color(_dust_color, 0.85))
	for circle in _rings:
		_draw_ring(circle)
	for burst in _lines:
		_draw_lines(burst)
	for spark in _sparks:
		var t: float = spark.age / spark.life
		var tail: Vector2 = spark.at - spark.velocity * STREAK_TIME
		var color: Color = spark.head.lerp(spark.tail, minf(t * 2.0, 1.0))
		color.a = 1.0 - t * t
		draw_line(_px(tail), _px(spark.at), color)
	for shard in _shards:
		if shard.age > shard.life * 0.65 and randf() < 0.5:
			continue  # flickering out
		var at: Vector2 = shard.at.floor()
		draw_rect(Rect2(at + Vector2(-1, 0), shard.size), Color(SHARD_COLORS[(shard.color + 1) % SHARD_COLORS.size()], 0.55))
		draw_rect(Rect2(at, shard.size), SHARD_COLORS[shard.color])
	for star in _stars:
		_draw_star(star)


func _draw_ring(circle: Ring) -> void:
	var age: float = circle.age - circle.delay
	if age < 0.0:
		return
	var t: float = age / circle.life
	var radius: float = roundf(lerpf(circle.from, circle.to, 1.0 - pow(1.0 - t, 3.0)))
	var alpha: float = 1.0 - t
	var points: int = clampi(roundi(radius * 1.2), 16, 128)
	var centre: Vector2 = circle.at.floor() + Vector2(0.5, 0.5)
	if circle.anaglyph:
		draw_arc(centre + Vector2(-1, 0), radius, 0.0, TAU, points, Color(GLITCH_RED, alpha * 0.9))
		draw_arc(centre + Vector2(1, 0), radius, 0.0, TAU, points, Color(GLITCH_CYAN, alpha * 0.9))
		if t < 0.4:
			draw_arc(centre, radius, 0.0, TAU, points, Color(circle.color, alpha * (1.0 - t / 0.4)))
	else:
		draw_arc(centre, radius, 0.0, TAU, points, Color(circle.color, alpha))


func _draw_lines(burst: Lines) -> void:
	var t: float = burst.age / burst.life
	var outer: float = lerpf(burst.from, burst.to, 1.0 - pow(1.0 - t, 2.0))
	var inner: float = lerpf(burst.from * 0.6, burst.to, t * t)
	var color: Color = Color(burst.color, burst.color.a * (1.0 - t * 0.5))
	for i in burst.angles.size():
		var way: Vector2 = Vector2.from_angle(burst.angles[i])
		var reach: float = lerpf(inner, outer, burst.lengths[i])
		if reach - inner < 1.0:
			continue
		draw_line(_px(burst.at + way * inner), _px(burst.at + way * reach), color)


## A four-pointed glint: a white middle, arms of `color`, diagonals on a big one, shrinking.
func _draw_star(star: Star) -> void:
	var t: float = star.age / star.life
	var arm: int = maxi(roundi(star.size * (1.0 - t)), 1)
	var at: Vector2 = star.at.floor()
	var tip: Color = Color(star.color, 1.0 - t * 0.5)
	draw_rect(Rect2(at - Vector2(arm, 0), Vector2(arm * 2 + 1, 1)), tip)
	draw_rect(Rect2(at - Vector2(0, arm), Vector2(1, arm * 2 + 1)), tip)
	@warning_ignore("integer_division")
	var core: int = maxi(arm / 3, 1)
	draw_rect(Rect2(at - Vector2(core, 0), Vector2(core * 2 + 1, 1)), Color.WHITE)
	draw_rect(Rect2(at - Vector2(0, core), Vector2(1, core * 2 + 1)), Color.WHITE)
	if star.diagonals and arm >= 3:
		@warning_ignore("integer_division")
		var diagonal: int = arm / 2
		for d in range(1, diagonal + 1):
			for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				draw_rect(Rect2(at + corner * d, Vector2.ONE), Color(tip, tip.a * 0.8))
