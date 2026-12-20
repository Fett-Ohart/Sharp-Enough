# Changelog

All notable changes to Sharp Enough. Every version's notes are kept.

## 0.9.0 (2026-12-20)

First public version. Tested on real hardware (AMD RX 6800, Linux); 1.0 follows wider testing.

- Automatic render scale from real GPU time, using the slow end of recent frames.
- Glides between scales in 2% steps so changes are hard to notice; quick on
  the way down, gentle on the way up, fastest after a heads-up.
- FSR 1, FSR 2 and bilinear upscaling, with safe fallbacks per renderer.
- "FSR 3" option: used on Godot builds that have it, FSR 2 otherwise.
- Heads-up API (`brace`, `brace_for`, `release`) that drops before heavy work and
  recovers faster once it ends.
- Learns a level per heads-up name and remembers it between sessions.
- Leaves the image alone when the CPU, not the GPU, is the slow part.
- Ignores one-off hitches, but still reacts on very slow machines.
- On-screen readout with a frame-time graph (F9), scaled up on 4K screens.
- All options in Project Settings.
- Holds its level while a heads-up is active, so bursty work (an AI writing
  in spurts) doesn't catch it out between bursts. Found on an RX 6800 at 4K.
- Real-hardware test (`run-hardware-test.sh all` runs FSR 1, 2 and 3 back to
  back with cool-down breaks and close-up photos) with heat safety limits.
- Real-hardware results for FSR 1, FSR 2 and FSR 3 (unofficial build) on an
  RX 6800 at 4K 120 Hz, with the raw frame logs.
- A heads-up may dip below the everyday floor (to 65% by default,
  `limits/brace_min_scale`), because the real-GPU logs showed most leftover
  stutters happened while it was already pinned at 75%.
- Learns each upscaler's fixed GPU cost on the player's PC, so FSR 2 and FSR 3
  get better predictions and a quicker return to full sharpness.
- Demo scene and 33 headless tests.
