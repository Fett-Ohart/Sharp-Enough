# Publishing checklist

Steps for a real release. Nothing here happens automatically, and the Godot
Asset Store has no upload API, so a person does the steps marked **(Josh)**.

## Before release

1. Merge the release work into `main`, bump `version` in
   `addons/sharp_enough/plugin.cfg`, and move the "unreleased" notes in
   `CHANGELOG.md` under the new version number (keep every older version's notes).
2. Run the tests: `godot --headless --path . -s tests/run_tests.gd`.
3. Check the add-on in a fresh project on Linux and Windows.

## Make the repo public (Josh)

GitHub > Sharp-Enough > Settings > General > Danger Zone > Change visibility >
Public. Then add these topics on the repo's front page (the gear next to
"About"): `godot`, `godot-plugin`, `godot-addon`, `godot4`, `dynamic-resolution`,
`fsr`, `performance`, `upscaling`.

## Godot Asset Store (Josh)

1. Make a free account at https://store.godotengine.org and log in.
2. Press **Upload Asset**. Publisher name: your choice (for example "Joshua C").
   Asset name: **Sharp Enough: Dynamic Resolution for Godot**. Asset URL: `sharp-enough`.
3. **Settings** tab: paste the texts below. Asset type: **Addon**. License: **MIT**.
   Source code link: https://github.com/Fett-Ohart/Sharp-Enough
4. **AI usage disclosure (required):** tick that AI was used and paste the AI note below.
5. **Media** tab: thumbnail `docs/images/store-thumbnail.jpg`; screenshots
   `docs/images/real-gpu-results.png`, `docs/images/upscalers-closeup.png`, `docs/images/compare.png`,
   `docs/images/captures/rx6800-4k-ai-braced.jpg`.
6. **Versions** tab: upload the zip (GitHub > Code > Download ZIP gives only the
   `addons` folder, thanks to `.gitattributes`). Version name `0.9.0`, minimum
   Godot `4.8`, changelog from `CHANGELOG.md`.
7. **Overview** tab: press **Submit**. Godot staff review it and email back.

### Summary (one line)

Dynamic resolution for Godot 4: keeps your frame rate steady by trading just enough sharpness, and never touches your UI.

### Description

Sharp Enough watches how long the GPU takes to draw each frame. When it runs out of time, the 3D scene is drawn slightly smaller and upscaled with FSR 1, FSR 2 or bilinear (or FSR 3 on Godot builds that have it). When there is room again, it sharpens back up. Text, menus and 2D always stay at full resolution.

What makes it different:

- Your game can give it a heads-up before heavy work (a local AI model, a big effect), so the resolution drops before the slowdown instead of after it, with a little extra room while the heavy work runs.
- It glides in small 2% steps, so players don't see the sharpness jump.
- It learns: how far each kind of heavy work needs it to drop (remembered between sessions), and how much of the GPU time is a fixed upscaler cost on the player's PC, so its guesses fit your game.
- It measures real GPU time, so it still knows its headroom with vsync on.
- It leaves the image alone when the CPU is the bottleneck, because lower resolution would not help.
- It reacts to the slowest recent frames and ignores one-off hitches, so it does not see-saw.

Tested on real hardware (AMD RX 6800, 4K at 120 Hz) with a local AI model running beside the game: with a heads-up, stuttered frames dropped by up to 93%. The raw logs and the test itself are in the repository.

Enable the plugin and it works. Every option is in Project Settings, and an on-screen readout (F9) shows what it is doing. Pure GDScript, MIT licensed.

### Tags

performance, rendering, resolution, upscaling, fsr, optimization, 3d

### AI note

Code, documentation and images were written with help from Anthropic's Claude, then reviewed and tested by the author. The add-on contains no AI models and makes no network calls.
