# Game Kit: notes for Claude

A library of reusable game assets harvested from 2525jk's games. Read README.md (what's
here), CATALOG.md (every item, its needs and its source) and CONTRIBUTING.md (how a harvest
is done) before adding anything.

- **Curated, not complete.** Only interesting highlights and genuinely useful bits (the
  bar is CONTRIBUTING.md step 0). Don't bulk-copy a game's folders; propose candidates
  and say what you're leaving out.
- **Never write to a source repo.** Harvesting copies files out of a game; the game's repo
  is read-only to a kit session. No commits, branches or pushes there.
- **Standalone or it doesn't ship.** No kit file may name a game's autoloads, events,
  classes or `res://` paths. Grep for them after copying (`Events`, `GameState`,
  `Settings.` without `Kit`, `Player`, `main`).
- **Every harvest updates CATALOG.md**, with the source repo and commit.
- **Test before committing** (CONTRIBUTING.md step 3). Headless Godot doesn't compile
  shaders; `tests/compile_shaders.gd` under `xvfb-run` does. On Linux without a GPU,
  `mesa-vulkan-drivers` gives software Vulkan (`VK_ICD_FILENAMES=.../lvp_icd.json`).
- Godot 4.7, GDScript, static typing, the official style guide. Commit the `.uid` files
  Godot generates; never commit `.godot/`.
- Files stay LF (`.gitattributes`).
