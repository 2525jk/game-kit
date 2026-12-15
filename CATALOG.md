# Catalog

Everything in the kit, what it's for, and where it came from. Paths in **Kit** are under
`godot/addons/game_kit/` unless they start with `tools/` or `dotnet/`.

**Sources** (the commit each was copied from):
- `RL` = [2525jk/roguelike-s0ftware](https://github.com/2525jk/roguelike-s0ftware) @ `4e2f0d18`
- `JC` = [2525jk/JoyCon2Compat](https://github.com/2525jk/JoyCon2Compat) @ `15ad044d`

The comments inside harvested files still speak their game's language (the mousebot,
viruses, `main.gd`, rooms): read those as the example they were written for.

**Needs** says what an item expects besides Godot: `clock` = the `game_time` shader
global (the plugin and `KitClock` provide it), `calm` = the `calm_flashes` global,
`bright` = `high_brightness`, `Lighting` = a `Lighting` node in the scene.

## Lighting

| Kit | What | Needs | From |
|---|---|---|---|
| `lighting/lighting.gd` (`Lighting`) | Real-time 2D GI: rays through Godot's SDF, soft shadows from `LightOccluder2D`s, a half-res light buffer that tracks the camera on a 16 px grid, then a comic-book composite (flat tones, Ben-Day halftone dots, hatching, ink lines, iridescent hot cores, contact shadows, vignette). `flash()`, `ring()`, `occlude_tree()`, `draw_unlit()`, `self_lit_root()` | clock, bright | RL `scripts/lighting/` |
| `lighting/light_emitter.gd` (`LightEmitter`) | A soft disc/oval light; pulse and flicker (calm, never strobing); sleeps when steady | Lighting | RL |
| `lighting/glow_mirror.gd` (`GlowMirror`) | Makes a sprite's bright, saturated pixels emit light: eyes, screens, LEDs light the room with no extra art | Lighting | RL |
| `lighting/cookie_light.gd` (`CookieLight`) | Light shaped by a texture (fans, grates, windows, caustics...): spin, scroll, shimmer. `PRESETS`, `from_preset()` | Lighting, clock | RL |
| `lighting/light_style.gd` (`LightStyle`) + `comic_style.tres` | Every knob of the look as an Inspector resource; `comic_style.tres` is the roguelike's tuned style | | RL `resources/lighting/` |
| `lighting/cookies/*.png` | 10 cookie textures (white = light) | | RL `assets/sprites/lighting/` |
| `lighting/*.gdshader(inc)` | The passes: `gi`, `smooth`, `cap`, `composite`; `glow_key`, `outline_glow` (glow mirrors), `light_cookie(_shadow)`, `lamp_cone`, `dark_lift` | | RL |

Guide and gotchas: [docs/lighting.md](docs/lighting.md).

## Effects

| Kit | What | Needs | From |
|---|---|---|---|
| `fx/impact_fx.gd` | Comic impacts drawn pixel by pixel: `hit()` (glint, sparks, speed lines), `kill()` (red/cyan glitch ring, corrupted pixels), `boss_kill()`, `parry()`, `dust()`, `ring()` | | RL `scenes/fx/` |
| `fx/screen_fx.gd` + `.gdshader` | Screen shockwaves (`wave()`, up to 4 at once) and a hurt glitch (`glitch()`: RGB split, torn rows) | clock, calm | RL |
| `fx/trail.gd` | A streak behind anything that flies; shrinks into place when the flier dies | | RL |
| `fx/air_motes.gd` | Dust, pollen, embers drifting through a room, tiled across the view | (Lighting for dust) | RL |
| `fx/drop_shadow.gd` | Pixel ellipse shadows that sit at a sprite's feet; in side view they raycast to the ground and shrink with height | | RL |
| `fx/one_shot_particles.gd`, `hit_spark.tscn`, `death_burst.tscn` | Simple CPU particle bursts that free themselves | | RL |

## Shaders (`shaders/`)

All `canvas_item`. Most read their uniforms' doc comments at the top of the file.

| Kit | What | Needs | From (RL) |
|---|---|---|---|
| `vector_crt` | An old monochrome monitor's glass: fisheye, scanlines, magnetic waves, static | calm | `scenes/minigames/` |
| `popup_grit`, `popup_glow` | A worn window frame (grain, dust, dead pixels) and a coloured glow leaking round it | calm | `scenes/minigames/` |
| `crt_overlay` | CRT glass over the whole screen | | `scenes/ui/` |
| `dialogue_scanlines` | Faint scanlines drifting down a box | | `scenes/ui/` |
| `glitch_wipe` | Screen transition: tears into bands that slide apart | calm | `scenes/ui/` |
| `screen_blur` | Light full-screen blur | | `scenes/ui/` |
| `colour_blind` | Daltonization filter for protan/deutan/tritan players | | `scenes/ui/` |
| `glitch` + `outline_lean.gdshaderinc` | A sprite glitching: sliced rows jumping, red/cyan anaglyph border | clock, calm | `scenes/enemies/` |
| `aurora` | A sky's aurora curtains and a star's corona | | `scenes/ui/` |
| `circuit_traces` | Glowing circuit traces round the screen's edges (needs a trace map texture) | | `scenes/ui/` |
| `snow_fall`, `snow_sparkle`, `orbit_snow` + `snow_flake.gdshaderinc` | Iridescent snowflakes on MultiMeshes; glints on lying snow | | `scenes/ui/` |
| `thin_film.gdshaderinc` | Thin-film iridescence (soap-bubble rainbow), shared by several | | `scenes/ui/` |
| `twinkle.gdshaderinc` | How a star twinkles | | `scripts/world/` |
| `rift` | A rip in the air with ragged shifting edges | clock | `scripts/world/` |
| `sun_shaft` | Additive haze of sunlight through a window | clock | `scripts/world/` |
| `steam`, `flame_jet`, `flame_light`, `gravity_surge`, `fire_tornado` | Hazards in whole world pixels: billowing steam, a jet of fire and its light, streaks of pull, a fire funnel | clock | `scenes/rooms/hazards/`, `scenes/enemies/` |

## UI

| Kit | What | Needs | From (RL) |
|---|---|---|---|
| `ui/glitch_label.gd` (`GlitchLabel`) | A label that decays: every few seconds it flickers into a corrupt font, scrambles a letter, tears red or cyan | | `scripts/ui/` |
| `ui/menu_glitch.gd` | A selection cursor's glitch | | `scripts/ui/` |
| `ui/hud_pop.gd` | Squash-and-stretch for HUD controls | | `scripts/ui/` |
| `ui/pop_burst.gd` | A four-point glint and a ring of chunky bits for HUD moments | | `scripts/ui/` |
| `ui/button_light.gd` | A light sweeping over a button's face | | `scripts/ui/` |
| `ui/starfield.gd` | Three layers of drifting pixel stars, with spiky sun-stars | | `scripts/ui/` |
| `ui/text_wrap.gd` | Even line wrapping (no lonely last word) | | `scripts/ui/` |

## World

| Kit | What | Needs | From (RL) |
|---|---|---|---|
| `world/snowfall.gd` | Pixel snow in layers with gusting wind and leaf-like sway; outdoors through a window or falling through a room | (Lighting optional) | `scripts/world/` |

## Fonts (`fonts/`)

BMFont pixel fonts made by `tools/generate_font.py` (it regenerates them pixel for pixel).
Use sizes that are whole multiples (the bold one: 10, 20, 30).

| Font | What |
|---|---|
| `s0ft_bold` | Chunky UI capitals, rounded corners, 8 px tall |
| `s0ft_bold_key` | Keycap letters for naming keys and buttons |
| `s0ft` / `s0ft_key` | Slim letters for signs painted in the world |
| `s0ft_tiny` | 3x5 capitals |
| `*_corrupt` | Each one's glitched twin (for `GlitchLabel`) |

## Tools (`tools/`)

| Tool | What | From (RL) |
|---|---|---|
| `generate_font.py` | Draws pixel fonts from ASCII art into BMFont `.fnt` + `.png` (needs Pillow). `FONT_OUT=dir` | `tools/` |
| `generate_sfx.py` | ~170 soft, synthesized sound effects from pure standard library Python. `SFX_OUT=dir` | `tools/` |
| `generate_voices.py` | Characters' speech chirps (an imaginary machine language, in one pentatonic key). `VOICE_OUT=dir` (numpy optional) | `tools/` |

## .NET (`dotnet/joycon2/`)

Windows, C#, WinRT Bluetooth LE. Not compiled in this repo's checks (Windows only).

| File | What | From |
|---|---|---|
| `JoyCon.cs` | Bluetooth LE connection to Switch 2 Joy-Con 2 L/R and Pro Controller 2: init, input reports, sticks with calibration, IMU, rumble, player lights, pairing | JC `src/` |
| `GyroAim.cs` | Gyro to aim: smoothing, acceleration, recentering | JC |
| `ViGEmBus.cs` | Talks to the ViGEmBus driver directly (no DLL) to make virtual Xbox 360 / DS4 pads; XInput reads | JC |
| `GamepadMapper.cs` | Joy-Con state to Xbox / DS4 reports | JC |
| `WinRt.cs` | `await` and `IBuffer` helpers so WinRT compiles with the in-box `csc.exe` | JC |

## Worth harvesting next

Spotted in the source repos but not yet cut loose (each needs its game ties removed first):
the vector-monitor minigame pop-up (`scenes/minigames/`), the dialogue system with typed
voice chirps (`Dialogue`, `DialogueVoice`), `MenuNav` + `CircuitFx` menus, the code-drawn
art pipeline's palette helpers (`tools/art/`), hanging lamps (`scripts/world/hanging_lamp.gd`),
`Juice` (hit-stop and slow motion), the save manager's atomic JSON writes, and `collab.py`
(several Claude sessions sharing one checkout).
