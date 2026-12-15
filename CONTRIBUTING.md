# Harvesting into the kit

Something in a game turned out great: a fire effect, a menu wobble, a sound recipe. Here is
how it moves into the kit without the game noticing.

## 0. Is it worth it?

The kit is curated. Bring something over if it's either:
- **a highlight**: something striking enough that the next game would want to show it off
  (the lighting, the impact effects, the CRT glass), or
- **a genuinely useful bit**: plumbing every game needs and nobody wants to rewrite
  (hit-stop, crash-safe saves, a colour blind filter).

Leave it in its game if it only makes sense there, needs half of that game to work, or is
small enough to rewrite in five minutes.

## 1. Copy, never move

Copy the files from the game's repo into the kit. Don't delete or edit them in the game;
the game keeps working from its own copy. (Later, if the game wants the kit's version, it
can switch over on its own schedule.)

Where things go:

| Kind | Kit folder |
|---|---|
| Godot lighting | `godot/addons/game_kit/lighting/` |
| Godot effects (nodes that spawn and fade) | `godot/addons/game_kit/fx/` |
| Godot shaders that stand alone | `godot/addons/game_kit/shaders/` |
| Godot UI behaviour | `godot/addons/game_kit/ui/` |
| Godot world props and weather | `godot/addons/game_kit/world/` |
| Godot fonts | `godot/addons/game_kit/fonts/` |
| Generators and scripts | `tools/` |
| Non-Godot code (C#, etc.) | a folder of its own under its language, e.g. `dotnet/` |

New category? Make a folder; add it to the README table and the catalog.

## 2. Cut the ties

Kit code may not name anything a game owns. Search what you copied for the game's
autoloads, events, classes and paths, then:

- **`res://` paths**: point them inside `res://addons/game_kit/`.
- **Event buses**: delete the `Events.x.connect(...)` wiring and keep the public functions
  it called. If the tuning (colours, sizes, timings) is valuable, save it as a recipe in
  `docs/` (see `docs/lighting.md`'s flash palette).
- **Settings**: use `KitSettings` (`reduce_flashing`, `screen_shake`, `high_brightness`).
  Need another option? Add a static var there.
- **Shader time**: animate on `global uniform float game_time;` (KitClock drives it), not
  `TIME`, so pausing freezes the world. Flash-calming reads `calm_flashes`.
- **Hard-coded fonts or textures**: make them `@export` with the kit's as the default.
- **`class_name`**: keep it if it's generic (`LightEmitter`); otherwise preload by path.
  Godot keeps one global namespace, so avoid names a game is likely to use.

Leave the original comments alone even if they talk about the game: they explain why.

## 3. Prove it

From the repo root, with Godot 4.7 on your PATH as `godot`:

```sh
godot --headless --path godot --import                          # import once
godot --headless --path godot -s res://tests/check_load.gd      # every script and resource loads
godot --headless --path godot -s res://tests/check_core.gd      # the core helpers behave
godot --path godot -s res://tests/compile_shaders.gd            # every shader compiles (needs a display or xvfb-run)
godot --path godot --fixed-fps 60 -s res://tests/render_demo.gd # screenshots of the demo into user://
```

`check_load.gd` and `check_core.gd` exit non-zero on failure; for shaders, look for `SHADER ERROR` in the
output. If your piece is visual, add it to `godot/demo/demo.gd` so people can see it.

Python tools: run them into a scratch folder (`SFX_OUT=/tmp/x python tools/generate_sfx.py`).

## 4. Log it

Add a row to [CATALOG.md](CATALOG.md): kit path, what it does, what it needs, and where it
came from (repo letter + source path). If it's from a repo the catalog hasn't listed, add
the repo and the commit you copied from to the Sources list at the top.

## 5. Commit

One harvest per commit, with a message naming the source: `Harvest snowfall from roguelike-s0ftware@4e2f0d18`.
