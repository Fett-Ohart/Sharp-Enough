# Sharp Enough

Dynamic resolution for Godot 4. Lowers the 3D render scale a little when the GPU
is struggling and raises it again when there is room. UI is never scaled.

Enable it in Project Settings > Plugins. A `SharpEnough` autoload is added.

```gdscript
var token := SharpEnough.brace("ai_dm")  # heads-up before heavy work
# ... heavy work ...
SharpEnough.release(token)
```

Settings: Project Settings > Sharp Enough. Toggle the readout with F9.

Full docs, pictures and the demo: https://github.com/Fett-Ohart/Sharp-Enough

MIT license, see LICENSE in this folder. Copyright (c) 2026 Joshua C.
