## Prints JSON for the README chart: the same AI spike handled with and
## without a heads-up (brace). Uses the real governor and a pretend GPU.
## Run: godot --headless --path . -s tools/brace_chart_data.gd
extends SceneTree

const Governor := preload("res://addons/sharp_enough/governor.gd")


func _init() -> void:
	var out := {"plain": _run(false), "braced": _run(true)}
	print(JSON.stringify(out))
	quit()


func _run(use_brace: bool) -> Array:
	var g := Governor.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var t := 0.0
	var pts := []
	var token := -1
	var budget: float = g.budget_ms
	while t < 20.0:
		# Scene costs 12 ms at full size; the AI adds 9 ms from 3 s to 8 s.
		var ai := t >= 3.0 and t < 8.0
		if use_brace and t >= 2.8 and token < 0 and t < 3.0:
			token = g.brace("ai_dm", 0.8, -1.0, t)
		if use_brace and t >= 8.0 and token >= 0:
			g.release(token)
			token = -2
		var native := 12.0 + (9.0 if ai else 0.0)
		var gpu := native * g.scale * g.scale * rng.randf_range(0.95, 1.05)
		var frame := ceilf(gpu / budget) * budget
		g.add_sample(frame, gpu, 3.0, t)
		g.evaluate(t)
		pts.append([snappedf(t, 0.01), snappedf(1000.0 / frame, 0.1), g.scale])
		t += frame / 1000.0
	return pts
