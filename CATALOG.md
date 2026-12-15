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

## Core

| Kit | What | From |
|---|---|---|
| `core/time_juice.gd` (`TimeJuice`) | Hit-stop and slow motion on `Engine.time_scale` with a real-time watchdog, so the game can never get stuck slow; overlapping calls extend, and it leaves alone a speed it didn't set | RL `scripts/autoload/juice.gd` |
| `core/atomic_json.gd` (`AtomicJson`) | Crash-safe JSON saves: write to `.tmp`, then rename; reads recover an orphaned `.tmp` | RL `scripts/autoload/save_manager.gd` |
| `core/kit_settings.gd` (`KitSettings`), `core/kit_clock.gd` | The kit's own: accessibility toggles, and the pausable `game_time` shader clock | (new) |

## Lighting

| Kit | What | Needs | From |
|---|---|---|---|
| `lighting/lighting.gd` (`Lighting`) | Real-time 2D GI: rays through Godot's SDF, soft shadows from `LightOccluder2D`s, a half-res light buffer that tracks the camera on a 16 px grid, then a comic-book composite (flat tones, Ben-Day halftone dots, hatching, ink lines, iridescent hot cores, contact shadows, vignette). `flash()`, `ring()`, `occlude_tree()`, `draw_unlit()`, `self_lit_root()` | clock, bright | RL `scripts/lighting/` |
| `lighting/light_emitter.gd` (`LightEmitter`) | A soft disc/oval light; pulse and flicker (calm, never strobing); sleeps when steady | Lighting | RL |
| `lighting/glow_mirror.gd` (`GlowMirror`) | Makes a sprite's bright, saturated pixels emit light: eyes, screens, LEDs light the room with no extra art | Lighting | RL |
| `lighting/cookie_light.gd` (`CookieLight`) | Light shaped by a texture (fans, grates, windows, caustics...): spin, scroll, shimmer. `PRESETS`, `from_preset()` | Lighting, clock | RL |
| `lighting/light_style.gd` (`LightStyle`) + `comic_style.tres` | Every knob of the look as an Inspector resource; `comic_style.tres` is the roguelike's tuned style | | RL `resources/lighting/` |
| `lighting/cookies/*.png` | 10 cookie textures (white = light) | | RL `assets/sprites/lighting/` |
| `lighting/*.gdshader(inc)` | The passes: `gi`, `smooth`, `cap`, `composite`; `glow_key`, `outline_glow` (glow mirrors), `light_cookie(_shadow)`, `dark_lift` | | RL |

Guide and gotchas: [docs/lighting.md](docs/lighting.md).

## Effects

| Kit | What | Needs | From |
|---|---|---|---|
| `fx/impact_fx.gd` | Comic impacts drawn pixel by pixel: `hit()` (glint, sparks, speed lines), `kill()` (red/cyan glitch ring, corrupted pixels), `boss_kill()`, `parry()`, `dust()`, `ring()` | | RL `scenes/fx/` |
| `fx/screen_fx.gd` + `.gdshader` | Screen shockwaves (`wave()`, up to 4 at once) and a hurt glitch (`glitch()`: RGB split, torn rows) | clock, calm | RL |
| `fx/trail.gd` | A streak behind anything that flies; shrinks into place when the flier dies | | RL |
| `fx/air_motes.gd` | Dust, pollen, embers drifting through a room, tiled across the view | (Lighting for dust) | RL |
| `fx/drop_shadow.gd` | Pixel ellipse shadows that sit at a sprite's feet; in side view they raycast to the ground and shrink with height | | RL |

## Shaders (`shaders/`)

All `canvas_item`. Most read their uniforms' doc comments at the top of the file.

| Kit | What | Needs | From (RL) |
|---|---|---|---|
| `vector_crt` | An old monochrome monitor's glass: fisheye, scanlines, magnetic waves, static | calm | `scenes/minigames/` |
| `crt_overlay` | CRT glass over the whole screen | | `scenes/ui/` |
| `glitch_wipe` | Screen transition: tears into bands that slide apart | calm | `scenes/ui/` |
| `colour_blind` | Daltonization filter for protan/deutan/tritan players | | `scenes/ui/` |
| `glitch` + `outline_lean.gdshaderinc` | A sprite glitching: sliced rows jumping, red/cyan anaglyph border | clock, calm | `scenes/enemies/` |
| `thin_film.gdshaderinc` | Thin-film iridescence (soap-bubble rainbow), used by `vector_crt` | | `scenes/ui/` |
| `twinkle.gdshaderinc` | How a star twinkles (used by `ui/starfield.gd`) | | `scripts/world/` |
| `rift` | A rip in the air with ragged shifting edges | clock | `scripts/world/` |
| `sun_shaft` | Additive haze of sunlight through a window | clock | `scripts/world/` |
| `steam`, `flame_jet`, `fire_tornado` | Hazards in whole world pixels: billowing steam, a jet of fire, a fire funnel | clock | `scenes/rooms/hazards/`, `scenes/enemies/` |

## UI

| Kit | What | Needs | From (RL) |
|---|---|---|---|
| `ui/glitch_label.gd` (`GlitchLabel`) | A label that decays: every few seconds it flickers into a corrupt font, scrambles a letter, tears red or cyan | | `scripts/ui/` |
| `ui/hud_pop.gd` | Squash-and-stretch for HUD controls | | `scripts/ui/` |
| `ui/pop_burst.gd` | A four-point glint and a ring of chunky bits for HUD moments | | `scripts/ui/` |
| `ui/starfield.gd` | Three layers of drifting pixel stars, with spiky sun-stars | | `scripts/ui/` |
| `ui/text_wrap.gd` | Even line wrapping (no lonely last word) | | `scripts/ui/` |

## World

| Kit | What | Needs | From (RL) |
|---|---|---|---|
| `world/snowfall.gd` | Pixel snow in layers with gusting wind and leaf-like sway; outdoors through a window or falling through a room | (Lighting optional) | `scripts/world/` |

## Fonts (`fonts/`)

BMFont pixel fonts made by `tools/generate_font.py` (it regenerates them pixel for pixel, and
makes the slim sign letters and other corrupt twins too, which aren't shipped here).
Use sizes that are whole multiples (the bold one: 10, 20, 30).

| Font | What |
|---|---|
| `s0ft_bold` | Chunky UI capitals, rounded corners, 8 px tall |
| `s0ft_bold_key` | Keycap letters for naming keys and buttons |
| `s0ft_tiny` | 3x5 capitals |
| `s0ft_bold_corrupt` | The bold font's glitched twin (`GlitchLabel`'s default) |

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

The kit is curated: highlights and genuinely reusable bits only, not everything a game
has. Candidates that clear that bar, each needing its game ties cut first:
- **The dialogue box with typed voice chirps** (roguelike `Dialogue`, `DialogueVoice`): the
  chirp generator is already here; the player that pitches chirps from letters is not.
- **The vector-monitor minigame pop-up** (roguelike `scenes/minigames/`): the window, CRT
  glass and worn frame as one reusable "game inside a game" shell.

Looked at and left out: plain CPU particles, title-screen-only snow and sky shaders,
minigame-specific frame shaders, small scanline/blur shaders, menu pieces that need the
game's menu system, niche hazard shaders, and most of the font variants.
