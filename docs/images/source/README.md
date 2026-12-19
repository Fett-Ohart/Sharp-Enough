# Image sources

The README pictures are made from these HTML pages with headless Chromium:

```
node render.cjs "$PWD/banner.html" ../banner.png 1280 420 2
node render.cjs "$PWD/compare.html" ../compare.png 1280 500 2
node render.cjs "$PWD/real-chart.html" ../real-gpu-results.png 1280 640 2
node render.cjs "$PWD/thumbnail.html" ../store-thumbnail.png 1280 720 1
```

(The banner and thumbnail were then saved as JPG.)

- `../captures/` holds frames from the demo scene. Make new ones with
  `godot --path . -- --compare=/some/folder` and `-- --script-run=/some/folder`.
- `real-results.js` is summarised from `docs/hardware-results/rx6800-4k-120hz/frames.csv`
  (fps in 0.25 s buckets for the spike phases, stutter counts per phase).
- `../captures/rx6800-*` are frames saved by the hardware test on the RX 6800.
- Fonts: Space Grotesk and Inter (both SIL Open Font License), loaded from
  Google Fonts only while rendering. They are not part of this repo or the add-on.
