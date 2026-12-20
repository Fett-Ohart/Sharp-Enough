# FSR 1, FSR 2 and FSR 3, after tuning (current version)

Same PC, scene and test as `rx6800-4k-120hz-all-upscalers/`, run with the
tuned governor: a heads-up may dip to 65%, and it learns each upscaler's fixed
GPU cost (about 1.2 ms for FSR 1 and 2.8 ms for FSR 2 and FSR 3 here).

- AMD Radeon RX 6800, 4K at 120 Hz, SteamOS (RADV), Godot 4.8, stock 227 W.
- The AI phases used a frozen copy of the AI test and the original
  Qwen3-4B Q4_K_M model, the same as the earlier run.
- `fsr3-custom-build/` uses an unofficial community Godot 4.8 build with
  FSR 3.1.4 (SemiRealProductions, `fsr3-builtin-2026-10-28`).
- No heat-safety pauses this time (the earlier run had many), so the "off"
  counts differ between the two runs. Compare each run's on/off ratio.
