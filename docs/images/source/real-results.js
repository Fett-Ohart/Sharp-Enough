// From docs/hardware-results/rx6800-4k-120hz-all-upscalers-tuned/*/summary.txt
// (one `run-hardware-test.sh all` run on an RX 6800, 4K at 120 Hz).
window.REAL = [
  { name: "FSR 1", note: "stock Godot 4.8", spike: [88.5, 117.7], ai: [30, 5, 2] },
  { name: "FSR 2", note: "stock Godot 4.8", spike: [87.4, 117.8], ai: [76, 50, 16] },
  { name: "FSR 3", note: "unofficial Godot 4.8 build", spike: [89.9, 118.2], ai: [42, 35, 26] },
];
