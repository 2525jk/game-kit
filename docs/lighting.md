# Lighting guide

The kit's lighting is the 2D GI system from roguelike-s0ftware: soft shadows from real
geometry, light from anything that glows, painted in a comic-book style. This page is how
to set it up, what will trip you, and the tuned numbers the game used.

![Comic-book lighting: halftone dots, soft shadows, a kill ring](images/demo_kill.png)

## Setup

1. Enable the Game Kit plugin (it adds the `game_time` / `calm_flashes` / `high_brightness`
   shader globals and the `KitClock` autoload; the lighting's shaders won't compile without
   the globals).
2. Add a `Lighting` node to your world, **after** the rooms/level (it reads what was drawn
   before it) and before anything that should stay full-bright (UI-like things in the
   world: damage numbers, prompts). Anything at absolute `z_index >= 1` drawn after it is
   unlit.
3. Give solids shadows: `Lighting.occlude_tree(level)` adds a `LightOccluder2D` to every
   rectangular `CollisionShape2D` of every `StaticBody2D` under `level`. Mark a shape with
   the meta `lets_light_through = true` to skip it. Other shapes: add occluders yourself.
4. Add light: `LightEmitter` (child of whatever glows), `GlowMirror` (child of a `Sprite2D`:
   its bright pixels emit), `CookieLight` (patterned light), and one-shots
   `Lighting.flash()` / `Lighting.ring()`.
5. Set `lighting.ambient` (how bright the dark is) and optionally `lighting.style`
   (a `LightStyle`; `comic_style.tres` is the game's, the class defaults are softer).
   Side-view rooms: set `lighting.face_on = true`.

## Gotchas

- **The Lighting's parent must draw nothing itself.** `Lighting` puts its parent on the
  emit layer (a viewport only draws an item whose ancestors it draws), so anything the
  parent draws in `_draw()` becomes a light source and the whole scene washes out to the
  hot, iridescent tone. Draw your level in a child node.
- **Visibility layers 10, 11 and 12 are taken** (`EMIT_LAYER`, `UNLIT_LAYER`,
  `COVER_LAYER`). Don't use them for anything else.
- **Writing a shader that draws into the lightmap** (a self-lit stand-in or a GlowMirror's
  `glow_material`): use `render_mode blend_add`, and never `pow()` a value that can go
  negative (NaN, which spreads into dark patches); square by hand.
- **Animate on `game_time`, not `TIME`,** in world shaders, so pause menus freeze them.
- The screen texture's alpha is always 1 (Godot's back-buffer copy forces it): nothing can
  be marked through alpha. That's why `draw_unlit()` uses a second viewport.
- Renderers: built and tuned on Mobile (Vulkan) and looks the same on Forward+. The
  Compatibility (OpenGL) renderer runs it without errors, but lights read much hotter there
  (its 2D HDR differs), so tune your style on Mobile or Forward+.

## Accessibility

`KitSettings.reduce_flashing` dims flashes to `CALM_FLASH_SHARE` and stretches them to at
least `CALM_FLASH_TIME`; `KitSettings.high_brightness` lifts the darks. Call
`KitSettings.push_globals()` after changing either.

## Recipe: the game's flash palette

In the game, `Lighting` and `ScreenFx` listened to a global `Events` bus. The kit cuts that
wiring out (it named the game's own events), but the numbers were tuned by eye over months,
so here they are as a starting palette. `flash(at, color, radius, energy, duration)`;
`ring(at, from, to, color, energy, duration)`.

| Game event | Color | radius / energy / duration (ring: from / to / color / energy / duration) |
|---|---|---|
| `enemy_hit` | `Color(1.0, 0.95, 0.9)` | 22.0 / 1.4 / 0.12 |
| `enemy_killed` | `Color(1.0, 0.25, 0.35)` | 40.0 / 1.6 / 0.35 |
| `parry_success` | `Color(0.7, 0.95, 1.0)` | 110.0 / 2.2 / 0.35 |
| `hazard_zapped` | `Color(0.6, 0.9, 1.0)` | 48.0 / 1.8 / 0.2 |
| `flesh_virus_grabbed` | `Color(1.0, 0.25, 0.35)` | 48.0 / 1.3 / 0.25 |
| `flytrap_snapped` | `Color(1.0, 0.4, 0.55)` | 52.0 / 1.4 / 0.2 |
| `gravity_crystal_struck` | `Color(0.7, 0.62, 1.0)` | 64.0 / 1.6 / 0.3 |
| `flame_jet_fired` | `Color(1.0, 0.6, 0.25)` | 56.0 / 1.8 / 0.25 |
| `hound_bite_snapped` | `Color(1.0, 0.6, 0.25)` | 52.0 / 1.4 / 0.2 |
| `hound_final_bite_snapped` | `Color(1.0, 0.6, 0.25)` | 80.0 / 1.5 / 0.3 |
| `hound_laser_fired` | `Color(0.63, 0.44, 1.0)` | 72.0 / 1.4 / 0.3 |
| `sunbeam_struck` | `Color(1.0, 0.8, 0.42)` | 46.0 / 1.1 / 0.25 |
| `fire_tornado_rising` | `Color(1.0, 0.5, 0.2)` | 60.0 / 1.2 / 0.4 |
| `solar_beam_fired` | `Color(1.0, 0.8, 0.45)` | 90.0 / 1.4 / 0.35 |
| `solar_wave_thrown` | `Color(1.0, 0.62, 0.26)` | 76.0 / 1.3 / 0.3 |
| `rooster_flared` | `Color(1.0, 0.8, 0.42)` | 64.0 / 1.3 / 0.3 |
| `rooster_landed` | `Color(1.0, 0.7, 0.35)` | 64.0 / 1.5 / 0.3 |
| `bee_stuck` | `Color(1.0, 0.45, 0.5)` | 52.0 / 1.3 / 0.25 |
| `bee_laser_fired` | `Color(1.0, 0.4, 0.5)` | 60.0 / 1.3 / 0.25 |
| `bee_drain_broken` | `Color(0.6, 0.9, 0.5)` | 56.0 / 1.3 / 0.3 |
| `breakable_broken` | `Color(0.6, 0.85, 1.0)` | 40.0 / 1.4 / 0.25 |
| `lamp_broken` | `Color(?)` | at / color.lightened(0.3) / 70.0 / 1.8 / 0.3 |
| `player_burned` | `Color(1.0, 0.55, 0.2)` | 30.0 / 1.2 / 0.2 |
| `player_stunned` | `Color(1.0, 0.95, 0.5)` | 50.0 / 1.6 / 0.25 |
| `wire_zapped` | `Color(?)` | at / Status.COLORS[Status.Kind.SHOCK] / 60.0 / 2.0 / 0.2 |
| `element_arced` | `Color(?)` | at / Status.COLORS[kind] / 34.0 / 1.5 / 0.15 |
| `player_blinked` | `Color(?)` | from + Vector2(0 / -8) / Status.COLORS[Status.Kind.SHOCK] / 36.0 / 1.2 / 0.15 |
| `movement_burst` | `Color(?)` | at / Status.COLORS[kind] / radius * 2.2 / 1.6 / 0.25 |
| `shuttle_landed` | `Color(0.55, 0.85, 1.0)` | 120.0 / 1.6 / 0.5 |
| `lift_stopped` | `Color(1.0, 0.75, 0.4)` | 70.0 / 1.2 / 0.4 |
| `daemon_started` | `Color(0.5, 0.95, 1.0)` | 50.0 / 1.4 / 0.3 |
| `daemon_ended` | `Color(0.5, 0.95, 1.0)` | 26.0 / 1.2 / 0.2 |
| `bomb_exploded` | `Color(1.0, 0.65, 0.3)` | radius * 2.0 / 2.6 / 0.45 |
| `lightning_arced` | `Color(0.75, 0.95, 1.0)` | 36.0 / 2.0 / 0.15 |
| `cooldown_refunded` | `Color(1.0, 0.85, 0.5)` | 24.0 / 1.0 / 0.15 |
| `death_prevented` | `Color(0.65, 1.0, 0.7)` | 140.0 / 2.8 / 0.8 |
| `laser_charged` | `Color(1.0, 0.3, 0.4)` | 44.0 / 1.8 / 0.25 |
| `laser_fired` | `Color(1.0, 0.75, 0.75)` | 110.0 / 2.6 / 0.35 |
| `laser_fizzled` | `Color(0.8, 0.3, 0.7)` | 24.0 / 0.9 / 0.15 |
| `warp_awakened` | `Color(0.75, 1.0, 0.95)` | 90.0 / 2.0 / 0.6 |
| `warp_departed` | `Color(0.8, 1.0, 1.0)` | 70.0 / 2.4 / 0.3 |
| `warp_arrived` | `Color(0.8, 1.0, 1.0)` | 70.0 / 2.4 / 0.5 |
| `boss_defeated` | `Color(1.0, 0.85, 0.6)` | 1.6 / 1.4 |

To wire your own, connect your signals to the static calls:

```gdscript
func _ready() -> void:
	MyEvents.enemy_hit.connect(func(enemy: Node2D, _damage: float) -> void:
		Lighting.flash(enemy.global_position + Vector2(0, -10), Color(1.0, 0.95, 0.9), 22.0, 1.4, 0.12))
```

The original wiring, verbatim (roguelike-s0ftware `scripts/lighting/lighting.gd` @ `4e2f0d18`):

```gdscript
	Events.enemy_hit.connect(func(enemy: Node2D, _damage: float) -> void:
		flash(enemy.global_position + Vector2(0, -10), Color(1.0, 0.95, 0.9), 22.0, 1.4, 0.12))
	Events.enemy_killed.connect(func(enemy: Node2D) -> void:
		flash(enemy.global_position + Vector2(0, -10), Color(1.0, 0.25, 0.35), 40.0, 1.6, 0.35))
	Events.parry_success.connect(func(at: Vector2) -> void:
		flash(at + Vector2(0, -10), Color(0.7, 0.95, 1.0), 110.0, 2.2, 0.35))
	Events.hazard_zapped.connect(func(at: Vector2) -> void:
		flash(at, Color(0.6, 0.9, 1.0), 48.0, 1.8, 0.2))
	Events.flesh_virus_grabbed.connect(func(at: Vector2) -> void:
		flash(at, Color(1.0, 0.25, 0.35), 48.0, 1.3, 0.25))
	Events.flytrap_snapped.connect(func(at: Vector2) -> void:
		flash(at, Color(1.0, 0.4, 0.55), 52.0, 1.4, 0.2))
	Events.gravity_crystal_struck.connect(func(at: Vector2, _direction: Vector2) -> void:
		flash(at + Vector2(0, -24), Color(0.7, 0.62, 1.0), 64.0, 1.6, 0.3))
	Events.flame_jet_fired.connect(func(at: Vector2) -> void:
		flash(at, Color(1.0, 0.6, 0.25), 56.0, 1.8, 0.25))
	Events.hound_bite_snapped.connect(func(at: Vector2) -> void:
		flash(at, Color(1.0, 0.6, 0.25), 52.0, 1.4, 0.2))
	Events.hound_final_bite_snapped.connect(func(at: Vector2) -> void:
		flash(at, Color(1.0, 0.6, 0.25), 80.0, 1.5, 0.3))
	Events.hound_laser_fired.connect(func(at: Vector2) -> void:
		flash(at, Color(0.63, 0.44, 1.0), 72.0, 1.4, 0.3))
	Events.sunbeam_struck.connect(func(at: Vector2) -> void:
		flash(at + Vector2(0, -8), Color(1.0, 0.8, 0.42), 46.0, 1.1, 0.25))
	Events.fire_tornado_rising.connect(func(at: Vector2) -> void:
		flash(at + Vector2(0, -24), Color(1.0, 0.5, 0.2), 60.0, 1.2, 0.4))
	Events.solar_beam_fired.connect(func(at: Vector2) -> void:
		flash(at, Color(1.0, 0.8, 0.45), 90.0, 1.4, 0.35))
	Events.solar_wave_thrown.connect(func(at: Vector2) -> void:
		flash(at + Vector2(0, -12), Color(1.0, 0.62, 0.26), 76.0, 1.3, 0.3))
	Events.rooster_flared.connect(func(at: Vector2) -> void:
		flash(at + Vector2(0, -30), Color(1.0, 0.8, 0.42), 64.0, 1.3, 0.3))
	Events.rooster_landed.connect(func(at: Vector2) -> void:
		flash(at + Vector2(0, -6), Color(1.0, 0.7, 0.35), 64.0, 1.5, 0.3))
	Events.bee_stuck.connect(func(at: Vector2) -> void:
		flash(at + Vector2(0, -12), Color(1.0, 0.45, 0.5), 52.0, 1.3, 0.25))
	Events.bee_laser_fired.connect(func(at: Vector2) -> void:
		flash(at, Color(1.0, 0.4, 0.5), 60.0, 1.3, 0.25))
	Events.bee_drain_broken.connect(func(at: Vector2) -> void:
		flash(at + Vector2(0, -24), Color(0.6, 0.9, 0.5), 56.0, 1.3, 0.3))
	Events.breakable_broken.connect(func(at: Vector2) -> void:
		flash(at, Color(0.6, 0.85, 1.0), 40.0, 1.4, 0.25))
	Events.lamp_broken.connect(func(at: Vector2, color: Color) -> void:
		flash(at, color.lightened(0.3), 70.0, 1.8, 0.3))
	Events.player_swung.connect(_flash_swing)
	Events.status_reaction.connect(_on_status_reaction)
	Events.player_burned.connect(func(at: Vector2) -> void:
		flash(at + Vector2(0, -10), Color(1.0, 0.55, 0.2), 30.0, 1.2, 0.2))
	Events.player_stunned.connect(func(at: Vector2) -> void:
		flash(at + Vector2(0, -10), Color(1.0, 0.95, 0.5), 50.0, 1.6, 0.25))
	Events.wire_zapped.connect(func(at: Vector2) -> void:
		flash(at, Status.COLORS[Status.Kind.SHOCK], 60.0, 2.0, 0.2))
	Events.element_arced.connect(func(kind: int, at: Vector2) -> void:
		flash(at, Status.COLORS[kind], 34.0, 1.5, 0.15))
	Events.player_blinked.connect(func(from: Vector2, _to: Vector2) -> void:
		flash(from + Vector2(0, -8), Status.COLORS[Status.Kind.SHOCK], 36.0, 1.2, 0.15))
	Events.guard_worked.connect(func(id: StringName, kind: int, at: Vector2) -> void:
		var big: bool = id == &"liquid_cooling" or id == &"cold_break" or id == &"packet_fling"
		flash(at, Status.COLORS[kind], 70.0 if big else 30.0, 1.8 if big else 1.0, 0.25))
	Events.movement_burst.connect(func(kind: int, at: Vector2, radius: float) -> void:
		flash(at, Status.COLORS[kind], radius * 2.2, 1.6, 0.25))
	Events.shuttle_landed.connect(func(at: Vector2) -> void:
		flash(at + Vector2(0, -10), Color(0.55, 0.85, 1.0), 120.0, 1.6, 0.5))
	Events.lift_stopped.connect(func(at: Vector2) -> void:
		flash(at + Vector2(0, 6), Color(1.0, 0.75, 0.4), 70.0, 1.2, 0.4))
	Events.daemon_started.connect(func(at: Vector2) -> void:
		flash(at, Color(0.5, 0.95, 1.0), 50.0, 1.4, 0.3))
	Events.daemon_ended.connect(func(at: Vector2) -> void:
		flash(at, Color(0.5, 0.95, 1.0), 26.0, 1.2, 0.2))
	Events.bomb_exploded.connect(func(at: Vector2, radius: float) -> void:
		flash(at, Color(1.0, 0.65, 0.3), radius * 2.0, 2.6, 0.45))
	Events.lightning_arced.connect(func(at: Vector2) -> void:
		flash(at, Color(0.75, 0.95, 1.0), 36.0, 2.0, 0.15))
	Events.cooldown_refunded.connect(func(at: Vector2) -> void:
		flash(at + Vector2(0, -10), Color(1.0, 0.85, 0.5), 24.0, 1.0, 0.15))
	Events.death_prevented.connect(func(at: Vector2) -> void:
		flash(at + Vector2(0, -10), Color(0.65, 1.0, 0.7), 140.0, 2.8, 0.8))
	Events.laser_charged.connect(func(at: Vector2) -> void:
		flash(at, Color(1.0, 0.3, 0.4), 44.0, 1.8, 0.25))
	Events.laser_fired.connect(func(at: Vector2) -> void:
		flash(at, Color(1.0, 0.75, 0.75), 110.0, 2.6, 0.35))
	Events.laser_fizzled.connect(func(at: Vector2) -> void:
		flash(at, Color(0.8, 0.3, 0.7), 24.0, 0.9, 0.15))
	Events.warp_awakened.connect(func(at: Vector2) -> void:
		flash(at, Color(0.75, 1.0, 0.95), 90.0, 2.0, 0.6))
	Events.warp_departed.connect(func(at: Vector2) -> void:
		flash(at + Vector2(0, -8), Color(0.8, 1.0, 1.0), 70.0, 2.4, 0.3))
	Events.warp_arrived.connect(func(at: Vector2) -> void:
		flash(at + Vector2(0, -8), Color(0.8, 1.0, 1.0), 70.0, 2.4, 0.5))
	Events.room_cleared.connect(_sweep_cleared)
	Events.boss_defeated.connect(func(boss: Node2D) -> void:
		ring(boss.global_position + Vector2(0, -30), 20.0, 520.0, Color(1.0, 0.85, 0.6), 1.6, 1.4))
## A cleared room's all-clear: a pale ring of light sweeps out across it from the mousebot
## (the antivirus's scan finishing), the racks' shadows wheeling round as it passes.
func _sweep_cleared(_room: Node2D) -> void:
func _sweep_cleared(_room: Node2D) -> void:
	var player: Node2D = get_tree().get_first_node_in_group(&"player")
	var player: Node2D = get_tree().get_first_node_in_group(&"player")
	if player != null:
	if player != null:
		ring(player.global_position + Vector2(0, -10), 12.0, 460.0, Color(0.6, 0.95, 1.0), 1.2, 1.1)
		ring(player.global_position + Vector2(0, -10), 12.0, 460.0, Color(0.6, 0.95, 1.0), 1.2, 1.1)


## Status combos light the room: fire bursts orange, shock bursts electric yellow, ice pale.
func _on_status_reaction(reaction: StringName, at: Vector2, radius: float) -> void:
	match reaction:
		&"fire_burst":
			flash(at, Color(1.0, 0.6, 0.25), radius * 2.2, 2.4, 0.45)
		&"shock_burst":
			flash(at, Status.COLORS[Status.Kind.SHOCK], radius * 2.2, 2.2, 0.3)
		&"virus_burst":
			flash(at, Color(0.55, 1.0, 0.4), radius * 2.2, 2.2, 0.4)
		&"freeze":
			flash(at, Color(0.7, 0.9, 1.0), 40.0, 1.4, 0.3)
		&"shatter":
			flash(at, Color(0.85, 0.95, 1.0), 50.0, 1.8, 0.2)


## The claw's swing lights the space in front of the mousebot for an instant.
func _flash_swing() -> void:
```

And `ScreenFx`'s (`scenes/fx/screen_fx.gd`): shockwaves are `wave(at, push, reach, life)`,
the glitch `glitch(strength, seconds)`.

```gdscript
	Events.player_hurt.connect(func(_amount: float) -> void: glitch(0.8, HURT_GLITCH))
	Events.player_died.connect(func() -> void: glitch(1.0, DEATH_GLITCH))
	Events.parry_success.connect(func(at: Vector2) -> void: wave(at + Vector2(0, -10), 3.0, 170.0, 0.45))
	Events.bomb_exploded.connect(func(at: Vector2, radius: float) -> void: wave(at, 4.0, radius * 4.0, 0.5))
	Events.death_prevented.connect(func(at: Vector2) -> void: wave(at + Vector2(0, -10), 5.0, 300.0, 0.8))
	Events.boss_phase_changed.connect(func(boss: Node2D, _phase: int) -> void:
		wave(boss.global_position + Vector2(0, -30), 5.0, 360.0, 0.8))
	Events.boss_defeated.connect(func(boss: Node2D) -> void:
		wave(boss.global_position + Vector2(0, -30), 6.0, 480.0, 1.1))
	Events.room_cleared.connect(_on_room_cleared)
	Events.status_reaction.connect(func(reaction: StringName, at: Vector2, radius: float) -> void:
		if reaction == &"fire_burst" or reaction == &"shock_burst":
			wave(at, 2.5, radius * 3.0, 0.4))
	Events.rooster_landed.connect(func(at: Vector2) -> void: wave(at, 3.5, 260.0, 0.6))
	Events.hound_final_bite_snapped.connect(func(at: Vector2) -> void: wave(at, 3.0, 220.0, 0.5))
	Events.laser_fired.connect(func(at: Vector2) -> void: wave(at, 2.5, 140.0, 0.35))
	Events.wire_zapped.connect(func(at: Vector2) -> void: wave(at, 1.1, 80.0, 0.25))
	Events.movement_burst.connect(func(kind: int, at: Vector2, radius: float) -> void:
		if kind == Status.Kind.SHOCK:
			wave(at, 2.0, radius * 3.5, 0.3))
```
