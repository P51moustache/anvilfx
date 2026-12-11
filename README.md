# AnvilFX

Painted 2D effects for Godot 4, and an editor tab to find them, preview them and drop them into your scene.

![Pulse Laser, Shell Impact, Command Ping and Repair Beam](media/catalogue.png)

AnvilFX adds a tab to the bottom panel of the Godot editor. It shows every effect in your project as an animated
card. Click one to preview it at its real game size, then add it to the selected node with one button, or drag it
straight into the 2D view. This repository holds the plugin and four starter effects to try it with.

## What you get

- **An AnvilFX tab** in the bottom panel. Browse by pack or kind, search, and keep favourites.
- **Preview at game size** over a floor colour you pick. Step through frames and choose a single sheet (muzzle,
  flight, hit) or the whole effect.
- **Add to the selected node**, double-click a card, or drag it into the 2D or 3D view. Each add is one undo step.
- **A speed control** from 0.25x to 3x that knows each effect's frame rate and warns you when motion will step.
- **A Pieces panel** to toggle, scale, retime, offset or remix each sheet and layer, or split an effect into child nodes.
- **Import your own sprite sheet** (a PNG of frames in a grid) and animate it like the included effects.
- **One line of code** to play an effect from your game. It aims, mirrors, attaches to a marker and frees itself.
- **Hit-stop and camera shake**, built in, with effects that keep playing through the freeze.
- **Effects in 3D games** as camera-facing billboards, from the same packs and the same line of code.
- **Works with AI coding assistants.** A short guide in the plugin tells Claude, Cursor or Codex your effect ids
  and the right line of code, so "add an explosion where the shell lands" comes out correct the first time.
- **Four starter scenes** (top-down, isometric, side view, 3D) with a camera, a floor and stand-in units to try things on.
- **Install effect packs from their zip.** Drop the zip on the editor, no unzipping.
- **Try a paid pack in your own scene before buying.** The tab shows a low-resolution copy of a paid pack as trial
  cards. Preview them, add them to your scene and press Play; they wear a small "AnvilFX trial" mark and stay out of
  exported games. **Buy pack** opens its store page, and installing the real zip replaces the trial.

Effects play without the plugin too: each one is a single `AnvilFXEffect` node, or a ready-made scene you can
instance anywhere.

## The four starter effects

| | |
|---|---|
| ![Pulse Laser](media/pulse-laser.gif) | ![Shell Impact](media/shell-impact.gif) |
| **Pulse Laser**: muzzle, flight and hit | **Shell Impact**: dust, sparks and a ground scuff |
| ![Command Ping](media/command-ping.gif) | ![Repair Beam](media/repair-beam.gif) |
| **Command Ping**: move and attack markers | **Repair Beam**: start, loop and stop |

## Install

You need Godot 4.3 or later.

**From the [Godot Asset Library](https://godotengine.org/asset-library/asset/5595)**

1. Open the **AssetLib** tab in the editor and search for "AnvilFX".
2. Download it, keep everything ticked and press **Install**. That adds `addons/anvilfx/` and
   `effects/anvilfx-starter/` to your project.
3. Open **Project > Project Settings > Plugins** and switch **AnvilFX** on.
4. Open the **AnvilFX** tab at the bottom of the editor.

**From GitHub**

Copy the `addons/anvilfx` folder, and the `effects` folder if you want the starter effects, into your project.
Then enable the plugin as in step 3 above. You can also open this repository itself as a Godot project:
`main.tscn` plays all four effects on a dark floor.

## Use an effect

Pick an effect in the tab and press **Add to selected node**. To play one from code, use its id (the folder name):

```gdscript
AnvilFX.spawn("shell-impact", hit_point)
AnvilFX.spawn("pulse-laser/muzzle", $Muzzle.global_position, {"attach": $Muzzle})
AnvilFX.spawn("shell-impact", hit_point, {"hit_stop": 0.06, "shake": 6})
```

The **Copy code** button in the tab writes the line for whatever you have chosen. `AnvilFX.spawn` takes options for
direction, scale, speed, tint, layer visibility, hit-stop, shake, sound and more. They are listed at the top of
[`addons/anvilfx/anvilfx.gd`](addons/anvilfx/anvilfx.gd).

### With a coding agent (Claude Code, Cursor, Codex)

The plugin ships `[`addons/anvilfx/AGENTS.md`](addons/anvilfx/AGENTS.md)`, a short guide for coding agents: how to find the project's effect ids, the
line that plays one, the main options and the pitfalls (looping and pooled effects). Claude Code and Cursor pick it
up when they open the plugin's folder; to be sure every agent reads it, add one line to your project's own
`AGENTS.md` or `CLAUDE.md`:

```
Effects: use AnvilFX; read addons/anvilfx/AGENTS.md before adding one.
```

An agent (or you) can list the project's effects without opening the editor:

```sh
godot --headless --path . -s addons/anvilfx/list_effects.gd            # add -- --json for JSON
```

It prints each id with whether it plays once or loops until freed, its size, length and named events.

### Sync to the impact

An effect can name its frames in `effect.json`, such as `"impact"` on the frame a hit lands (the starter
`shell-impact` and `pulse-laser/hit` have one). The node fires `event(name)` when playback reaches it, at any speed,
trim or piece delay, so damage, sound and hit-stop land on that frame instead of after a guessed delay. The dock
marks these frames on its preview's timeline.

```gdscript
AnvilFX.spawn("shell-impact", hit_point, {"hit_stop": 0.06, "juice_on": "impact",
	"on_event": func(name): if name == "impact": target.take_damage(10)})
```

`juice_on` holds the hit-stop and shake until that event; `on_event` is called with each event's name.

### Heavy fire

For hundreds of effects a second (a minigun, a swarm's hits), pass `"pool": true`. The effect node comes from a
pool and goes back to it when it ends, so nothing is built or freed during the fight. Fill the pool first, and end
a pooled looping effect with `AnvilFX.release(node)` instead of `queue_free()`:

```gdscript
AnvilFX.warm(["pulse-laser/muzzle", "shell-impact"], 64)   # 64 idle nodes of each, made now
AnvilFX.spawn("pulse-laser/muzzle", $Muzzle.global_position, {"attach": $Muzzle, "pool": true})
```

A pooled node is reused by a later spawn, so don't keep it after it finishes.

For thousands at once (a bullet hell's hits, a swarm's sparks), make one batch per effect. Every copy is drawn
together on the graphics card, one draw per layer, each with its own place, angle, size, tint, speed and frame:

```gdscript
var hits := AnvilFX.batch("shell-impact")              # once, e.g. in _ready
hits.spawn(contact, {"direction": normal, "modulate": Color.ORANGE})
var bolt := bolts.spawn(muzzle, {"facing": -1.0})      # a looping effect plays until bolts.release(bolt)
bolts.move(bolt, bolt_position)                        # carry a live copy along
```

On an M5 Max a batch held 8,000 shell-impacts on screen at 60 fps where pooled nodes held 250
(`tests/bench_batch.gd`). A batch leaves out what needs a node per copy: signals, frame events, spawn sounds,
pieces, sustain, and copies attached to a moving node.

The game finds its effects through `res://anvilfx_packs.json`, a short list of the project's packs that the AnvilFX
plugin rewrites whenever files change, so the first spawn never walks the project's folders. Commit it with the
game. `AnvilFX.warm()` with no ids reads that list on a loading screen.

### In a 3D game

The same packs play in 3D as billboards: `AnvilFX.spawn3d` takes the same ids and options, with a `Vector3` point
and direction. Light layers add, smoke and soot layers darken, and each effect faces the camera (or stands upright,
or lies flat on a floor or wall):

```gdscript
AnvilFX.spawn3d("shell-impact", hit_point)
AnvilFX.spawn3d("pulse-laser/hit", contact, {"direction": bolt_velocity, "pool": true})
```

`pixel_size` sets how big a sheet's pixel is in the world (0.02 m by default: a 64 px impact is 1.28 m across). In a
3D scene the tab adds an `AnvilFXEffect3D` node, a card dropped in the 3D view lands where it meets the ground,
the preview plays the effect as a billboard on a 3D floor, and **Copy code** writes `spawn3d`. Effect events
(`on_event`, `juice_on`) and sounds work in 3D as in 2D. The 3D starter scene (`addons/anvilfx/starters/three_d.tscn`) has a muzzle flash,
a hit, an aura and a ground impact to look at from any angle.

### Sound

Pass `"sound"` to play a positional sound where the effect plays, on a small pool of reused
`AudioStreamPlayer2D` voices (`AudioStreamPlayer3D` ones with `spawn3d`, heard from the current camera and fading
with distance). A Dictionary adds volume and pitch jitter (so repeated hits don't sound like one sample on a loop),
a bus, and `"on"` to time it to a signal or event the effect fires instead of its start:

```gdscript
AnvilFX.spawn("shell-impact", hit_point, {"sound": preload("res://sfx/thud.ogg")})
AnvilFX.spawn("shell-impact", hit_point, {"sound": {"stream": thud, "volume_jitter": 2.0, "pitch_jitter": 0.1,
		"bus": "SFX", "on": "finished"}})
AnvilFX.spawn3d("shell-impact", hit.position, {"sound": {"stream": thud, "pitch_jitter": 0.1, "on": "impact"}})
```

### Match your game's colours

Drop a screenshot of your game on the AnvilFX tab (from the FileSystem or your desktop), or press **Choose...** in
the strip above the cards. AnvilFX picks the screenshot's main colours, plus its most vivid small ones (a team
colour, a button), and recolours every effect toward them: each painted pixel keeps its lightness and turns to the
game colour nearest its own hue, so the glow stays as painted. It shows at once in every card and the preview.
**Strength** sets how far (75% to start), **Before** shows the effects as made to compare, and the close button
clears it. Multiply holdouts (the dark scuffs under impacts) are never recoloured.

The palette is kept in Project Settings (`anvilfx/game_palette/colours` and `anvilfx/game_palette/strength`), so the
exported game plays its effects in the same colours. Set `match_game_colours = false` on an effect to keep its own.
From code, `GamePalette.store(colours, strength)` (`res://addons/anvilfx/game_palette.gd`) changes it for every effect
while the game runs, for example per level.

### Tune while the game runs

![A shell impact tuned live: scale, speed, hit-stop, shake and tint, then Keep writes them into the spawn line, in 9.3 seconds](media/live-tune.gif)

Run your game from Godot (F5) and open the **AnvilFX** tab: its **Live** panel lists every effect the game spawns,
by the line of code that spawned it (`shell-impact   player.gd:42   ×12`). Pick one and drag **Speed**,
**Scale**, **Light**, **Holdout**, **Hit-stop**, **Shake**, **Sustain** or **Trim**, or pick a **Tint**: that line's
next spawns play with the new values, and its effects still playing (a looping flame, an aura) change at once
(hit-stop and shake land on the next spawns). **Reset** goes back to what the code says; **Keep** writes the values
into that spawn call's options (`AnvilFX.spawn("shell-impact", p, {"speed": 1.4, "shake": 6})`), in the script editor
when the script is open there (save it to keep it), else straight to the file. Values not kept last until the game
stops. A game run without Godot's debugger (an export) skips all of it.

## Effect format

Each effect folder holds an `effect.json` and its sprite-sheet atlases. Frames run left to right, then top to
bottom, and every sheet lists its frame rate, pivot, cell size and blend mode (additive or multiply). A sheet may
name frames for game code: `"events": [{"name": "impact", "frame": 3}]` (0 is its first frame). The player in
`addons/anvilfx/` reads them for you; the JSON is plain, so any engine can read it too.

## More effects

More AnvilFX effect packs: [thepixelgoblin.itch.io](https://thepixelgoblin.itch.io/?utm_source=github&utm_medium=plugin&utm_campaign=anvilfx)

The addon ships a trial of one paid pack in `addons/anvilfx/trials/`: about 1 MB of quarter-resolution sheets,
for the editor only (never exported). Delete the folder if you don't want the trial cards.

## License

MIT. See [LICENSE](LICENSE). It covers the plugin and the four starter effects. The trial pack in `addons/anvilfx/trials/` is not MIT: it is all rights reserved, for trying the pack in the editor only (see its `LICENSE.md`).
