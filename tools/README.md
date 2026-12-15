# Tools

Python 3 generators. Each writes into `./out/<kind>/` under the folder you run it from,
or wherever its environment variable points.

| Tool | Output | Point it at your game | Needs |
|---|---|---|---|
| `generate_font.py` | BMFont `.fnt` + `.png` pixel fonts | `FONT_OUT=assets/fonts` | Pillow |
| `generate_sfx.py` | `.wav` sound effects | `SFX_OUT=assets/audio/sfx` | nothing |
| `generate_voices.py` | `.wav` speech chirps per character | `VOICE_OUT=assets/audio/voice` | (numpy for `--stats`) |

```sh
SFX_OUT=../my-game/assets/audio/sfx python tools/generate_sfx.py
```

They're recipes as much as programs: the fonts are drawn as ASCII art in the source, and
each sound is a short function. Copy one, change the recipe, regenerate.
