# Image sources

The README pictures are made from these HTML pages with headless Chromium:

```
node render.cjs "$PWD/banner.html" ../banner.png 1280 420 2
node render.cjs "$PWD/compare.html" ../compare.png 1280 500 2
node render.cjs "$PWD/chart.html" ../brace-chart.png 1280 620 2
node render.cjs "$PWD/thumbnail.html" ../store-thumbnail.png 1280 720 1
```

(The banner and thumbnail were then saved as JPG.)

- `../captures/` holds frames from the demo scene. Make new ones with
  `godot --path . -- --compare=/some/folder` and `-- --script-run=/some/folder`.
- `brace-chart-data.js/json` comes from `godot --headless --path . -s tools/brace_chart_data.gd`.
- Fonts: Space Grotesk and Inter (both SIL Open Font License), loaded from
  Google Fonts only while rendering. They are not part of this repo or the add-on.
