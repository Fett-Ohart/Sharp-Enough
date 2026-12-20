# FSR 1, FSR 2 and FSR 3, back to back (before tuning)

One run of `run-hardware-test.sh all` on the same PC, same scene and same AI
model, with a cool-down break between each upscaler: AMD Radeon RX 6800, 4K at
120 Hz, SteamOS (RADV), Godot 4.8.

- `fsr1/` and `fsr2/` use stock Godot 4.8.
- `fsr3-custom-build/` uses an unofficial community build of Godot 4.8 with
  FSR 3.1.4 built in (SemiRealProductions, release `fsr3-builtin-2026-10-28`).
  Stock Godot has no FSR 3 yet, so treat these as reference numbers.

The GPU reached the test's 85 °C safety pause several times during the AI
phases. Paused time is not counted, but the frames just after a pause can be a
little rough, so compare the size of each improvement rather than single counts.

The current version was re-tested in `../rx6800-4k-120hz-all-upscalers-tuned/`.
