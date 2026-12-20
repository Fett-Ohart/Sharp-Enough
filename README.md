<p align="center">
  <img src="docs/images/banner.jpg" alt="Sharp Enough: dynamic resolution for Godot 4" width="100%">
</p>

<p align="center">
  <a href="https://godotengine.org"><img alt="Godot 4.8+" src="https://img.shields.io/badge/Godot-4.8%2B-478cbf?logo=godotengine&logoColor=white"></a>
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-2fa3dc"></a>
  <img alt="Renderers" src="https://img.shields.io/badge/renderers-Forward%2B%20%C2%B7%20Mobile%20%C2%B7%20Compatibility-e07a24">
  <img alt="Pure GDScript" src="https://img.shields.io/badge/pure-GDScript-6b7a99">
</p>

**Sharp Enough** keeps your Godot game smooth by drawing the 3D scene slightly
smaller when the GPU is running out of time, then sharpening it back up when
there is room again. Your UI, text and 2D are never touched.

Your players won't notice 85%. They *will* notice a stutter.

## Why another one?

Most dynamic resolution scripts wait for the frame rate to drop, then react.
Sharp Enough does that well, and adds what the others don't:

- **Heads-up before heavy work.** Your game can say "something heavy is about to
  start" (a local AI model, a big spell, a streaming burst) and the resolution
  drops *before* the slowdown instead of after it.
- **Extra room when warned.** During a heads-up it may dip a little further
  (to 65% by default) to soak up the heavy work, then climbs straight back to
  the everyday 75% floor when the work is done.
- **It learns.** Each kind of heads-up remembers how far it had to drop last
  time, so the next one is just right. It also learns how much of your GPU time
  is a fixed upscaler cost that doesn't shrink with resolution (bigger for
  FSR 2 and FSR 3), so its guesses fit your game and your upscaler.
- **Measures the GPU, not just the frame rate.** With vsync on, every frame looks
  like exactly 16.7 ms however busy the GPU is. Sharp Enough reads real GPU time,
  so it knows how much headroom it actually has.
- **Knows when resolution won't help.** If the CPU is the slow part, lowering
  resolution only makes the game blurrier. Sharp Enough sees that and leaves
  your image alone.
- **Glides, never jumps.** Sharpness changes in tiny 2% steps spread over a
  fraction of a second, so players don't see a sudden switch. Going down is
  quick, coming back up is gentle.
- **No see-sawing.** It reacts to the slowest frames rather than the average,
  waits for timings to settle after each change, and ignores one-off hitches
  (shader compiles, loading).
- **Zero setup.** Enable the plugin and it works. Every knob lives in
  Project Settings if you want it.

<p align="center">
  <img src="docs/images/real-gpu-results.png" alt="Measured on an RX 6800 at 4K 120 Hz with a local AI model running. Stuttered frames in 30 seconds, off, on, and on with a heads-up: FSR 1 30, 5, 2; FSR 2 76, 50, 16; FSR 3 42, 35, 26. In a GPU spike every upscaler goes from about 88 fps off to 118 fps on" width="100%">
</p>

These numbers come from a real AMD Radeon RX 6800 at 4K and 120 Hz, with a
real local AI model (the kind that runs a game's dungeon master) working next
to the game. All three upscalers ran back to back on the same PC. FSR 3 comes
from an unofficial Godot 4.8 build, since stock Godot doesn't have it yet, so
treat that column as a preview. The full frame-by-frame logs are in
[`docs/hardware-results`](docs/hardware-results), and you can
run the same test on your own PC (see [Try the demo](#try-the-demo)).
## What it looks like

<p align="center">
  <img src="docs/images/compare.png" alt="Zoomed crops of the same frame at 100%, 75% and 50% render scale, plus UI text that stays crisp" width="100%">
</p>

The default floor is **75%**, which is 44% fewer pixels for the GPU to shade.
With FSR 1 upscaling most players will never spot it, and the UI stays pin sharp.

<p align="center">
  <img src="docs/images/upscalers-closeup.png" alt="Zoomed crops of the same 4K frame from the RX 6800 test with FSR 1, FSR 2 and FSR 3 at 100%, 75% and 50% render scale" width="100%">
</p>

Here is one edge from the real-GPU test, zoomed in, with each upscaler.
FSR 1 gets a little jagged at low scales; FSR 2 and FSR 3 stay smoother but
cost more GPU time per frame.

## Install

1. Copy the `addons/sharp_enough` folder into your project's `addons` folder
   (or install **Sharp Enough** from the Godot Asset Store once it's listed).
2. Open **Project > Project Settings > Plugins** and enable **Sharp Enough**.

That's it. A `SharpEnough` autoload is added and starts working on the main
window right away.

## Give it a heads-up

```gdscript
# Before something heavy starts (an AI model, a voice line, a huge effect):
# Tip: brace as early as you can, e.g. when the player opens the chat box.
var token := SharpEnough.brace("ai_dm")
await run_the_dungeon_master()
SharpEnough.release(token)   # tells Sharp Enough the work is over

# Or for a fixed amount of time:
SharpEnough.brace_for(2.5, "fireball")
```

Give each kind of heavy work its own name. Sharp Enough starts each new name at
85% and learns from there. You can also pass a cap yourself:
`SharpEnough.brace("cutscene", 0.8)`.

## API

| Call | What it does |
|---|---|
| `brace(reason, cap)` | Drop now and stay capped until `release()`. Returns a token. |
| `brace_for(seconds, reason, cap)` | Same, but ends by itself. |
| `release(token)` / `release_all()` | End braces; recovery is quicker afterwards. |
| `get_scale()` / `set_scale(v)` | Read or set the current render scale. |
| `set_limits(min, max, brace_min)` | Lowest and highest scale, plus the floor during a heads-up (optional). Great for a player "sharpness" option. |
| `set_target_fps(fps)` | Frame rate to aim for. `0` follows the monitor or `Engine.max_fps`. |
| `set_target(viewport)` | Scale a SubViewport instead of the main window. |
| `get_stats()` | Frame, GPU and CPU time, scale, bottleneck, active braces, learned fixed cost. |
| `show_overlay(on)` | The on-screen readout. F9 toggles it too. |
| `enabled` | Pause or resume automatic scaling. |

Signals: `scale_changed(new_scale, old_scale, reason)` and
`bottleneck_changed(bottleneck)`.

Want the brain without the node? `SharpEnoughGovernor` is a plain class you can
feed timings to yourself.

## Settings

Everything lives under **Project Settings > Sharp Enough** (turn on
**Advanced Settings** to see the tuning knobs).

| Setting | Default | Meaning |
|---|---|---|
| `general/enabled` | on | Start scaling automatically. |
| `general/upscaler` | Auto | Auto, FSR 1, FSR 2, Bilinear or FSR 3. Auto keeps your project's choice, else FSR 1. |
| `general/target_fps` | 0 | 0 = match the monitor. |
| `general/remember_braces` | on | Save learned heads-up levels between sessions. |
| `limits/min_scale` | 0.75 | Never go below this in everyday play. |
| `limits/brace_min_scale` | 0.65 | Floor during a heads-up. Set it to `min_scale` to turn the extra room off. |
| `limits/max_scale` | 1.0 | Never go above this. Above 1.0 supersamples. |
| `limits/step` | 0.05 | Size of each decision (the scale levels it settles on). |
| `limits/glide_step` | 0.02 | Biggest change in a single frame while gliding. |
| `tuning/glide_down_interval` | 0.06 s | Time between glide steps going down. |
| `tuning/glide_up_interval` | 0.2 s | Time between glide steps going up. |
| `tuning/drop_ratio` | 0.95 | Drop when the slow frames pass this share of the budget. |
| `tuning/raise_ratio` | 0.80 | Raise only if the next step stays under this share. |
| `tuning/raise_delay` | 2.0 s | Calm time needed before each step up. |
| `tuning/require_gpu_bound` | on | Don't blur a CPU-bound game. |
| `tuning/learn_fixed_cost` | on | Learn the upscaler's fixed cost for better predictions. |
| `debug/overlay` | off | Show the readout at startup. |

<p align="center">
  <img src="docs/images/captures/rx6800-readout.png" alt="The on-screen readout on an RX 6800 during the AI test: 120 fps, GPU 7.1 ms, scale 75%, braced for ai_dm" width="45%">
  <br><sub>The readout (F9), captured on the RX 6800 while the AI was running.</sub>
</p>
## Good to know

- **FSR 1 or FSR 2?** FSR 1 is the default: cheap, and fast particles never
  smear. FSR 2 looks sharper on still scenes but can leave faint trails behind
  sparks and spells. Try both.
- **FSR 3 is ready and waiting.** Pick "FSR 3" and Sharp Enough uses it on
  any Godot build that has it (some custom builds already do), and falls back
  to FSR 2 with a warning on builds that don't. When official Godot adds FSR 3,
  it's one setting.
- **Renderers.** Forward+ gets FSR 1 and 2, Mobile gets FSR 1, Compatibility
  falls back to bilinear (Godot's limits, not ours).
- **Smooth vs instant.** Each change makes Godot rebuild its render buffers, so
  Sharp Enough glides in small steps a few frames apart rather than every frame.
  Gliding means a sudden spike gets a few slow frames while it catches up,
  which is exactly what a heads-up avoids. Prefer instant jumps? Set
  `limits/glide_step` to 0.25.
- **Nothing runs when your game isn't running.** No threads, no background
  work, one small config file in `user://` for the learned levels.

## Try the demo

Clone this repo and open it in Godot 4.8. The demo scene lets you crank the
GPU load up and down (Up/Down) and fake an AI heads-up (Enter) while watching
the readout.

Tests: `godot --headless --path . -s tests/run_tests.gd`

Real-hardware test (Linux): `bash run-hardware-test.sh all` runs FSR 1,
FSR 2 and (if it finds a Godot build that has it) FSR 3 back to back, with
cool-down breaks. Use `fsr1`, `fsr2` or `fsr3` to test just one. It calibrates
a load for your GPU, then measures sudden spikes and a real local AI model
running next to the game, with Sharp Enough off, on, and on with a heads-up,
and takes close-up photos at the end. Results land in `results-<upscaler>/`.
It pauses or stops itself if the GPU gets hot. Options are listed at the top
of the script.

## Roadmap

- **1.0** after wider testing: Windows, NVIDIA and Intel cards, a mid-range
  card, and use inside a shipping game. Reports from your hardware help.
- Official **FSR 3.1** support as soon as Godot ships it (the "FSR 3" setting
  already works on builds that have it; we'll follow Godot's upscaler work in
  [godot#114670](https://github.com/godotengine/godot/pull/114670)).
- Optional extra levers besides resolution (shadow and effect quality).
- An editor dock with live graphs while you play-test.

Ideas and bug reports are welcome in the issues.

## License

MIT, free for any project, commercial included. See [LICENSE](LICENSE).
Copyright (c) 2026 Joshua C.
