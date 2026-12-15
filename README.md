# Game Kit

**The good stuff, kept.** When a game grows a great fire effect, a lighting system, a font
or a sound, it lands here so the next game starts with it instead of from nothing.
Curated, not complete: only the highlights and the bits every game wants.

![The kit's demo: comic-book lighting, a hit spark and a light flash](docs/images/demo_hit.png)

## What's inside

| Folder | What | Use it by |
|---|---|---|
| [`godot/addons/game_kit/`](godot/addons/game_kit) | Godot 4.7 addon: comic-book 2D GI **lighting**, impact **FX**, screen shockwaves and glitch, trails, drifting motes, **hit-stop and slow motion**, crash-safe **saves**, **shaders** (CRT monitor, glitch, glitch wipe, colour blind filter, rift, steam, flame…), UI juice, snowfall, pixel **fonts** | copying the folder into your game's `addons/` and enabling the plugin |
| [`godot/demo/`](godot/demo) | A showroom scene that uses the lighting and FX | opening `godot/` in Godot and pressing Play |
| [`tools/`](tools) | Python generators: pixel fonts (BMFont), sound effects, character voice chirps | running them, pointing the output at your game |
| [`dotnet/joycon2/`](dotnet/joycon2) | C# Bluetooth LE driver for Switch 2 Joy-Con / Pro Controller 2, gyro aim, virtual gamepad bus | dropping the files into a Windows C# project |

Every item, where it came from and what it needs: **[CATALOG.md](CATALOG.md)**.

## Quick start (Godot)

1. Copy `godot/addons/game_kit/` into your project's `addons/`.
2. **Project → Project Settings → Plugins → Game Kit → Enable.** That registers the shader
   globals (`game_time`, `calm_flashes`, `high_brightness`) and the `KitClock` autoload.
3. Light a scene:

```gdscript
var lighting := Lighting.new()          # one per world, after your rooms
add_child(lighting)
Lighting.occlude_tree(level)            # rectangular StaticBody2Ds now cast shadows
var lamp := LightEmitter.make(Color(1, 0.75, 0.4), 70.0, 1.6)
torch.add_child(lamp)                   # emitters follow what they're attached to
Lighting.flash(hit_point, Color.WHITE, 40.0, 2.0, 0.2)   # one-shot light
```

The lighting has one rule that will bite you: **the node you add `Lighting` under must not
draw anything itself** (its children can). See [docs/lighting.md](docs/lighting.md).

## Principles

- **Curate.** Bring over the interesting highlights and the genuinely useful bits, not
  everything. If it only makes sense in its own game, it stays there.
- **Harvest, don't move.** Things are *copied* from a game into the kit; the game keeps its
  own. The kit never reaches back into a game's repository.
- **Standalone or it doesn't ship.** Nothing here may depend on a game's autoloads, events
  or names. Game-specific wiring is cut out and kept as a recipe in the docs instead.
- **Proven.** `godot/tests/` loads every script, compiles every shader and checks the core helpers' behaviour; run them before
  you push (see [CONTRIBUTING.md](CONTRIBUTING.md)).
- **Remember where it came from.** Each entry in the catalog names its source repo and commit.

## Contributing

Made something worth keeping? [CONTRIBUTING.md](CONTRIBUTING.md) walks through harvesting
it from your game: what to copy, how to cut the ties, how to test, and how to log it.

## License

MIT (see [LICENSE](LICENSE)). `dotnet/joycon2/` carries its own MIT notice from JoyCon2Compat.
