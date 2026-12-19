// From docs/hardware-results/rx6800-4k-120hz-all-upscalers/*/summary.txt
// (one `run-hardware-test.sh all` run on an RX 6800, 4K at 120 Hz).
window.REAL = [
  { name: "FSR 1", note: "stock Godot 4.8", spike: [88.4, 117.6], ai: [47, 12, 13] },
  { name: "FSR 2", note: "stock Godot 4.8", spike: [90.7, 118.1], ai: [130, 48, 47] },
  { name: "FSR 3", note: "unofficial Godot 4.8 build", spike: [87.4, 117.9], ai: [131, 69, 64] },
];
