# AnvilFX: guide for coding agents

AnvilFX plays painted 2D sprite-sheet effects (explosions, hits, muzzle flashes, beams, markers) in Godot 4.3+.
Play one from game code with one line. Don't build particles, AnimatedSprite2D or new scenes for an effect the
project already has.

## Which effects this project has

Run from the project folder (works without opening the editor; `-- --json` for JSON):

```sh
godot --headless --path . -s addons/anvilfx/list_effects.gd
```

It prints each id with `one-shot` or `LOOPS`, its size, length and named events. Without Godot on the command line,
read `res://anvilfx_packs.json` (the packs), each pack's `index.json` (`effects`: the ids) and each effect's
`effect.json` (`sheets[].name`, `loop`, `events`). The starter pack has `shell-impact`, `pulse-laser`,
`command-ping` and `repair-beam`. Pick the closest id; never invent one.

- **An id** is the effect's folder name (`shell-impact`), not its title ("Shell Impact").
- **`id/sheet`** plays one sheet of a multi-sheet effect: `pulse-laser/muzzle`, `pulse-laser/hit`.

## Play one

```gdscript
AnvilFX.spawn("shell-impact", global_position)                       # an explosion where this shell lands
AnvilFX.spawn("pulse-laser/muzzle", $Muzzle.global_position, {"attach": $Muzzle})
AnvilFX.spawn("pulse-laser/hit", hit_point, {"direction": velocity})  # drawn pointing right (+x)
AnvilFX.spawn("shell-impact", hit_point, {"hit_stop": 0.06, "shake": 6})
AnvilFX.spawn3d("shell-impact", hit.position)                         # 3D games: a Vector3, same ids and options
```

`AnvilFX` is a global class (no autoload, no preload). `spawn` returns the `AnvilFXEffect` node (a Node2D), or
null with an error if the id is unknown. The effect goes under the current scene, not under the caller, so
spawning it just before `queue_free()` on a dying enemy or a landing shell is correct.

## Main options (a Dictionary, third argument)

| Option | Type | Does |
|---|---|---|
| `attach` | Node2D | follow this node (a muzzle, a hand); `at` stays a global point |
| `direction` / `rotation` | Vector2 / float | aim it; effects are drawn pointing right |
| `facing` | float | below 0 mirrors it (side-view character facing left) |
| `scale`, `speed`, `modulate` | float, float, Color | size, playback speed, tint |
| `z_index` | int | absolute draw order, to sit above y-sorted units |
| `hit_stop`, `shake` | float, float | freeze the game this many seconds (keep it 0.03 to 0.1); shake the camera by px |
| `juice_on`, `on_event` | String, Callable | hold hit-stop and shake until a named frame (`"impact"`); call back on each named frame |
| `sound` | AudioStream or Dictionary | play a positional sound with it (2D only) |
| `loop` | bool | replay until you free it |
| `pool` | bool | reuse nodes, for hundreds of spawns a second |

The full list, with sustain, trims, layers and pieces, is at the top of `addons/anvilfx/anvilfx.gd`. An unknown
option is an error.

Damage on the frame the hit lands (only effects whose list shows `events: impact`):

```gdscript
AnvilFX.spawn("shell-impact", hit_point, {"juice_on": "impact", "hit_stop": 0.05,
	"on_event": func(name): if name == "impact": target.take_damage(10)})
```

## Pitfalls

- **Looping effects never end by themselves.** An id shown as `LOOPS` (such as `pulse-laser/flight`,
  `repair-beam/beam`) or any spawn with `"loop": true` plays until freed. Keep the returned node and end it when
  its source stops: `AnvilFX.release(node)` (works pooled or not). One-shots free themselves: don't free them,
  and check `is_instance_valid(node)` before touching one later.
- **Pooled effects** (`"pool": true`): call `AnvilFX.warm(["id", ...], 64)` once before the fight (a `_ready` or
  loading screen). Never `queue_free()` a pooled node: use `AnvilFX.release(node)`. Don't keep a reference after
  it finishes; the next spawn reuses it. Not worth it for a few spawns a second.
- **Thousands on screen at once** (a bullet hell's hits, a swarm's sparks): make one batch per effect, once, and
  spawn on it; it draws every copy together with no node per copy. `var hits := AnvilFX.batch("shell-impact")`
  then `hits.spawn(hit_point, {"direction": normal})`. A batch has no per-copy events, sound, attach or hit-stop
  (see `batch/effect_batch.gd`); use `spawn` with `"pool": true` when you need those.
- **Live tuning is saved only by Keep.** Values set in the AnvilFX tab's Live panel (game run with F5) last until
  the game stops unless the user presses Keep, which writes them into that spawn call's options (an open script shows
  the edit unsaved). When the user says they tuned a line but didn't keep it, write the values into that spawn's
  options, by these names: speed, scale, modulate (the Tint), light, holdout, hit_stop, shake, sustain, trim_start,
  trim_end: `AnvilFX.spawn("shell-impact", hit_point, {"speed": 1.4, "scale": 0.8, "shake": 6.0, "modulate": Color(1, 0.6, 0.3)})`.
- **Points are global.** Pass `global_position`, never `position` of a child.
- **2D vs 3D.** `spawn` takes a Vector2 in a 2D scene; a 3D game uses `spawn3d` with a Vector3, where `attach` is a
  Node3D and `sound`, `z_index` and `split_pieces` don't apply.
- **A new pack added without the editor** is still found (spawn walks `res://` for an unknown id), but open the
  project in the editor once so `res://anvilfx_packs.json` is rewritten, and commit that file.
- **"AnvilFX" not found** when running a script headless in a never-opened project: import it first,
  `godot --headless --path . --import`.
