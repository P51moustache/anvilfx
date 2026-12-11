# Changelog

## 1.8

- **Paid packs play right on the public plugin.** A sample track's `clipX` keys cut the effect at a wall or edge
  as it moves (a hard cut in the 2D and 3D layer shaders; `SheetPlayer.set_clip_x()` / `clear_clip_x()`), a pack's
  authored `sample.gameScale` sets the in-game size instead of a guess from the largest sheet, and an effect found
  twice (a pack copied into the project twice, or beside its trial) lists once, with the All count to match.
  Paid packs no longer need their own forked copy of the addon.
- **A guide for coding agents.** `addons/anvilfx/AGENTS.md` (and a `CLAUDE.md` pointing to it) tells Claude,
  Cursor or Codex how to find the project's effect ids, the line that plays one, the main options and the
  pitfalls of looping and pooled effects. `godot --headless --path . -s addons/anvilfx/list_effects.gd` lists
  every effect id (one-shot or looping, size, length, events) without opening the editor; `-- --json` for JSON.
- **Links say where they came from.** The dock's Get more packs, Send feedback and Request an effect links, and the
  shop link in both READMEs, carry fixed `utm_` tags (source `dock`, `github` or `readme`, campaign `anvilfx`), so the
  store can count plugin visits apart; a trial's Buy pack does too. Nothing about the person or their project is sent; the editor tracks nothing.
- **Try paid packs before buying.** A quarter-resolution copy of Fantasy Melee Combat (21 sword effects) ships in
  `addons/anvilfx/trials/` and shows in the dock as trial cards with a lock tag and the price. Try in scene adds one
  like any effect; it wears a small "AnvilFX trial" mark (2D and 3D), stays out of exports and out of
  `AnvilFX.spawn`. Buy pack opens the store page; installing the real pack hides its trial.
  The trial's sheets are all rights reserved, not MIT
  (`addons/anvilfx/trials/LICENSE.md`): for trying the pack in the editor only.
- **Match your game's colours.** Drop a screenshot of your game on the AnvilFX tab: its main and most vivid colours
  become a palette every effect is recoloured toward (in OKLab, keeping each pixel's lightness), live in every card
  and the preview, with a Strength slider and a Before view. Kept in Project Settings, so the exported game matches;
  `match_game_colours = false` keeps an effect's own colours. Multiply holdouts are never recoloured.
- **Tune effects while the game runs.** Run the game from the editor and the AnvilFX tab's **Live** panel lists
  each effect it spawns, by the code line that spawned it and how often; its Speed, Scale, Light, Holdout,
  Hit-stop, Shake, Sustain and Trim sliders and its Tint swatch change that line's next spawns, and its effects
  still playing, in the running game. Reset goes back to the code's values; Keep writes the tuned values into that
  spawn call's options (a literal dictionary; added when the call has none).
  Carried over Godot's debugger, so an exported game sends and checks nothing.
- **Sounds with spawned effects.** `AnvilFX.spawn(..., {"sound": stream})` plays a positional sound where the
  effect plays, on a small pool of reused `AudioStreamPlayer2D` voices. A Dictionary adds volume and pitch jitter,
  a bus, and `"on"` to time it to a signal the effect emits. `spawn3d` takes the same option and plays it on
  `AudioStreamPlayer3D` voices, so 3D hits sound where they land.
- **Effect events in 3D.** `AnvilFXEffect3D` fires `event(name)` like `AnvilFXEffect`, so `spawn3d` takes
  `"on_event"`, `"juice_on"` and `"sound": {"on": "impact"}`, and the dock's 3D Copy code wires them.
- **Effects in 3D games.** `AnvilFXEffect3D` plays the same `effect.json` sheets as billboards in a 3D scene, with
  the additive and multiply blends (camera-facing, upright or fixed; aimed along a world direction).
  `AnvilFX.spawn3d()` and `AnvilFX.warm3d()` take the same ids and options as `spawn()`, pooling, hit-stop and shake
  on a Camera3D included. The dock previews effects in 3D when a 3D node is selected, adds 3D nodes to 3D scenes and copies `spawn3d` code; a 3D starter scene joins
  the other three.
- **Fix:** a pooled effect reused after a spawn that muted a layer (`{"layers": {"light": false}}`) could keep that
  layer hidden on some of its sheets.
- **Effect events**: a sheet can name frames in `effect.json` (`"events": [{"name": "impact", "frame": 3}]`) and
  `AnvilFXEffect` fires `event(name)` when playback reaches one, following speed, trims, piece delays, loops and
  pooled reuse. `AnvilFX.spawn` takes `"on_event"` (a callback) and `"juice_on"` (start the hit-stop and shake on
  that event). The dock marks events on the preview's timeline and Copy code wires the first one. The starter
  `shell-impact` and `pulse-laser/hit` name their impact frame.
- **No first-spawn hitch from finding packs.** The plugin keeps `res://anvilfx_packs.json`, the list of the
  project's packs, and the first `AnvilFX.spawn` reads it instead of walking every folder under `res://` (362 ms
  to 0.45 ms with ~14,000 files in the project; `tests/bench_library.gd`). `AnvilFX.warm()` with no ids loads the
  list ahead of play. Without the file, or for an id it doesn't name, AnvilFX walks the project as before.
- **Send feedback** in the AnvilFX dock now opens https://zlce.io/feedback, a private form only the AnvilFX team
  reads. A smaller **Request an effect (public board)** link beside it still opens the community board on itch.

## 1.7

- Pooling for heavy fire: `AnvilFX.spawn(..., {"pool": true})`, `AnvilFX.warm(ids, n)`, `AnvilFX.release(node)`.
