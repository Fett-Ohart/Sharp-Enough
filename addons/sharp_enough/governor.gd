## The decision-making brain of Sharp Enough.
##
## It has no knowledge of nodes, viewports or the scene tree. You feed it
## frame timings with [method add_sample] and ask it what the render scale
## should be with [method evaluate]. That keeps it easy to unit test and easy
## to reuse (for example, to drive a SubViewport of your own).
class_name SharpEnoughGovernor
extends RefCounted

## Lowest render scale the governor may pick (0.75 = 75% of native per axis).
var min_scale := 0.75
## Lowest render scale while the game has given a heads-up (a brace). Heavy
## work such as a local AI model can need more room than everyday play, so a
## heads-up may dip a little below [member min_scale]. Set it equal to
## [member min_scale] to turn this off.
var brace_min_scale := 0.65
## Highest render scale the governor may pick. Values above 1.0 supersample.
var max_scale := 1.0
## Every scale the governor picks is a multiple of this. Fewer distinct sizes
## means fewer render-buffer rebuilds, and each rebuild can cost a frame.
var step := 0.05
## Largest single drop, so a bad frame never crashes the image quality at once.
var max_step_down := 0.15
## Frame budget in milliseconds (16.67 for 60 fps).
var budget_ms := 1000.0 / 60.0
## Drop when the slow end of recent GPU frames goes above this share of budget.
var drop_ratio := 0.95
## Raise only when the next step up is predicted to stay below this share.
var raise_ratio := 0.80
## How many recent frames the governor looks at.
var window := 30
## Which percentile of the window counts as "recent load". 0.9 means it reacts
## to the slowest 10% of frames instead of the average, which hides stutter.
var percentile := 0.9
## Seconds after any change before the governor trusts new timings again.
var settle_time := 0.35
## Seconds the load must stay comfortably low before stepping up.
var raise_delay := 2.0
## A frame slower than this many budgets is treated as a one-off hitch
## (shader compile, loading) and ignored, unless several come in a row:
## then the game really is that slow and the frames count.
var hitch_ratio := 4.0
## How many hitch-sized frames in a row before they count as real load.
var hitch_run := 3
## When GPU timings are available, only lower the resolution if the GPU is the
## part that is slow. Lowering resolution does nothing for a CPU-bound game.
var require_gpu_bound := true

## How far the scale moves in one go while gliding. Changes are spread over
## many tiny steps so players don't see a sudden jump in sharpness.
var glide_step := 0.02
## Seconds between glide steps on the way down (load is too high).
var glide_down_interval := 0.06
## Seconds between glide steps on the way up (there is room again).
var glide_up_interval := 0.2
## Seconds between glide steps when the game gave a heads-up (brace).
## A heads-up is the moment to move quickly, before the heavy work lands.
var glide_brace_interval := 0.02
## When the GPU is this far over budget, glide down twice as fast.
var urgent_ratio := 1.3

## Learn how much of the GPU time is a fixed cost that does not shrink with
## the render scale (the upscaler itself, post effects, UI). FSR 2 and FSR 3
## have a bigger fixed cost than FSR 1, so assuming "half the pixels, half the
## time" would make the governor too careful and slow to sharpen back up.
var learn_fixed_cost := true

## The render scale the viewport is using right now.
var scale := 1.0
## Where the scale is gliding to.
var target_scale := 1.0
## "gpu", "cpu", "none" or "unknown": what is holding the frame rate back.
var bottleneck := "unknown"
## Why the last change happened.
var last_reason := ""

var _frame: PackedFloat32Array = []
var _gpu: PackedFloat32Array = []
var _cpu: PackedFloat32Array = []
var _settle_until := 0.0
var _calm_since := -1.0
var _braces := {}
var _next_token := 1
var _learned := {}
var _hitches := 0
var _recover_to := 0.0
## After a brace ends the game has told us the heavy work is over, so climbing
## back to where we were before it goes this many times faster.
var release_speedup := 4.0
var _next_glide := 0.0
var _urgent := false
## Learned fixed GPU cost in milliseconds (see learn_fixed_cost).
var fixed_ms := 0.0
var _fixed_samples := 0
var _probe_scale := -1.0
var _probe_load := 0.0


## Records one frame. Pass 0 for gpu_ms or cpu_ms when they are unknown.
func add_sample(frame_ms: float, gpu_ms: float, cpu_ms: float, now: float) -> void:
	if now < _settle_until or is_gliding():
		return
	if frame_ms > budget_ms * hitch_ratio:
		_hitches += 1
		if _hitches < hitch_run:
			return
	else:
		_hitches = 0
	_push(_frame, frame_ms)
	_push(_gpu, gpu_ms)
	_push(_cpu, cpu_ms)
	if _probe_scale > 0.0 and _gpu.size() >= mini(window, 20):
		_learn_fixed(_probe_scale, _probe_load, scale, _median(_gpu))
		_probe_scale = -1.0


## Returns the scale the viewport should use now. Call once per frame.
func evaluate(now: float) -> float:
	_expire_braces(now)
	var ceiling := _ceiling()
	# A brace (a heads-up from the game) lowers the target right away.
	if target_scale > ceiling + 0.001:
		_change(ceiling, now, "brace")
	elif not is_gliding():
		_decide(now, ceiling)
	_glide(now)
	return scale


## True while the scale is still on its way to the target.
func is_gliding() -> bool:
	return absf(scale - target_scale) > 0.0005


func _glide(now: float) -> void:
	if not is_gliding() or now < _next_glide:
		return
	var down := target_scale < scale
	var interval := glide_down_interval if down else glide_up_interval
	if down and last_reason == "brace":
		interval = glide_brace_interval
	elif down and _urgent:
		interval *= 0.5
	if scale < _recover_to - 0.001 and not down:
		interval /= release_speedup
	scale = move_toward(scale, target_scale, glide_step)
	if is_gliding():
		_next_glide = now + interval
	else:
		scale = target_scale
		reset_samples(now)


func _decide(now: float, ceiling: float) -> void:
	var level := target_scale

	if _frame.size() < mini(window, 10):
		return

	var frame_p := _pct(_frame)
	var gpu_p := _pct(_gpu)
	var cpu_p := _pct(_cpu)
	var has_gpu := gpu_p > 0.0
	# With vsync on, frame time sits at the refresh interval however busy the
	# GPU is, so GPU time is the honest measure of load when we have it.
	var load_ms := gpu_p if has_gpu else frame_p
	var over := load_ms > budget_ms * drop_ratio or frame_p > budget_ms * 1.25

	bottleneck = _classify(frame_p, gpu_p, cpu_p, has_gpu)

	if over:
		_calm_since = -1.0
		if require_gpu_bound and has_gpu and bottleneck == "cpu":
			return
		if level <= floor_scale() + 0.001:
			return
		var wanted := _scale_for(budget_ms * raise_ratio, load_ms, level)
		var lowest := level - max_step_down
		var target := clampf(_snap_down(wanted), lowest, level - step)
		_urgent = load_ms > budget_ms * urgent_ratio
		_change(maxf(target, floor_scale()), now, "load")
		return

	# A brace that let the scale dip below the everyday floor has ended:
	# come back up to the floor without waiting for a calm spell.
	if level < min_scale - 0.001 and not is_braced():
		_change(minf(min_scale, ceiling), now, "headroom")
		return

	if level >= ceiling - 0.001:
		_calm_since = -1.0
		return

	# While braced, heavy work comes in bursts (an AI writes a reply, pauses,
	# writes again). Climbing back up in the pauses would only make the next
	# burst stutter, so hold the level until the brace is released.
	if is_braced():
		_calm_since = -1.0
		return

	var up := minf(_snap_down(level + step + 0.0001), ceiling)
	var predicted := predict(load_ms, level, up)
	if predicted < budget_ms * raise_ratio:
		if _calm_since < 0.0:
			_calm_since = now
		elif now - _calm_since >= _raise_wait():
			_change(up, now, "headroom")
	else:
		_calm_since = -1.0
	return


## Gives a heads-up that heavy work is about to start, so the resolution can
## drop before the slowdown instead of after it.
## [param cap] is the highest scale allowed while braced; pass a negative value
## to use what the governor learned from earlier braces with the same reason.
## [param seconds] ends the brace automatically; negative means "until released".
## Returns a token for [method release].
func brace(reason: String, cap: float, seconds: float, now: float) -> int:
	if cap < 0.0:
		cap = _learned.get(reason, 0.85)
	var token := _next_token
	_next_token += 1
	_braces[token] = {
		"reason": reason,
		"cap": clampf(cap, brace_floor(), max_scale),
		"until": now + seconds if seconds >= 0.0 else INF,
		"lowest": target_scale,
		"before": target_scale,
		"dropped": false,
	}
	return token


## Ends a brace. Recovery afterwards is gradual, like any other step up.
func release(token: int) -> void:
	if not _braces.has(token):
		return
	_learn(_braces[token])
	_recover_to = maxf(_recover_to, _braces[token].before)
	_braces.erase(token)


## Ends every brace at once.
func release_all() -> void:
	for t in _braces.keys():
		release(t)


func is_braced() -> bool:
	return not _braces.is_empty()


func brace_reasons() -> PackedStringArray:
	var out := PackedStringArray()
	for b in _braces.values():
		out.append(b.reason)
	return out


## What the governor has learned about each brace reason: reason -> scale.
func get_learned() -> Dictionary:
	return _learned.duplicate()


func set_learned(data: Dictionary) -> void:
	_learned = {}
	for k in data:
		_learned[str(k)] = clampf(float(data[k]), brace_floor(), max_scale)


## Jumps straight to a scale, with no glide (for settings menus and tests).
func snap_to(value: float, now: float) -> void:
	scale = clampf(value, min_scale, max_scale)
	target_scale = scale
	reset_samples(now)


## Forgets recent timings, for example after a scene change or a pause.
func reset_samples(now: float) -> void:
	_frame.clear()
	_gpu.clear()
	_cpu.clear()
	_calm_since = -1.0
	_settle_until = now + settle_time


## Recent load as a dictionary, for overlays and logs.
func stats() -> Dictionary:
	return {
		"scale": scale,
		"target_scale": target_scale,
		"budget_ms": budget_ms,
		"frame_ms": _pct(_frame),
		"gpu_ms": _pct(_gpu),
		"cpu_ms": _pct(_cpu),
		"bottleneck": bottleneck,
		"braced": is_braced(),
		"reason": last_reason,
		"fixed_ms": fixed_ms,
	}


## The lowest scale allowed right now: [member brace_min_scale] while braced,
## [member min_scale] otherwise.
func floor_scale() -> float:
	return brace_floor() if is_braced() else min_scale


func brace_floor() -> float:
	return minf(brace_min_scale, min_scale)


## Predicted GPU time at [param to_scale], given [param load_ms] measured at
## [param at_scale]. Only the part above the learned fixed cost scales with
## pixel count (scale squared).
func predict(load_ms: float, at_scale: float, to_scale: float) -> float:
	var fixed := minf(fixed_ms, load_ms * 0.6)
	return fixed + (load_ms - fixed) * (to_scale * to_scale) / (at_scale * at_scale)


## Forgets the learned fixed cost, for example after switching upscaler.
func reset_cost_model() -> void:
	fixed_ms = 0.0
	_fixed_samples = 0
	_probe_scale = -1.0


func _scale_for(goal_ms: float, load_ms: float, level: float) -> float:
	var fixed := minf(fixed_ms, load_ms * 0.6)
	var room := goal_ms - fixed
	if room <= 0.0:
		return 0.0
	return level * sqrt(room / maxf(load_ms - fixed, 0.001))


func _change(to: float, now: float, reason: String) -> void:
	to = clampf(to, floor_scale(), max_scale)
	if absf(to - target_scale) < 0.001:
		return
	# Remember the load before the change, to learn the fixed cost afterwards.
	# Only calm steps up count: a drop is usually caused by the load itself
	# changing, and a heads-up means bursty work, so both would skew it.
	if learn_fixed_cost and reason == "headroom" and not is_braced() \
			and _gpu.size() >= 10 and not is_gliding():
		_probe_scale = scale
		_probe_load = _median(_gpu)
	if reason != "load":
		_urgent = false
	target_scale = to
	last_reason = reason
	_calm_since = -1.0
	for b in _braces.values():
		b.lowest = minf(b.lowest, target_scale)
		if reason == "load":
			b.dropped = true
	_next_glide = minf(_next_glide, now)


func _raise_wait() -> float:
	if target_scale < _recover_to - 0.001 and not is_braced():
		return raise_delay / release_speedup
	_recover_to = 0.0
	return raise_delay


func _ceiling() -> float:
	var c := max_scale
	for b in _braces.values():
		c = minf(c, b.cap)
	return maxf(c, floor_scale())


func _expire_braces(now: float) -> void:
	for t in _braces.keys():
		if now >= _braces[t].until:
			release(t)


func _learn(b: Dictionary) -> void:
	if b.reason == "":
		return
	# If the heavy work still pushed the scale down, remember how low it went.
	# If it never needed to, relax a step so the next brace costs less sharpness.
	var seen: float = b.lowest if b.dropped else b.cap + step
	var old: float = _learned.get(b.reason, seen)
	var blended := roundf(lerpf(old, seen, 0.5) / step) * step
	_learned[b.reason] = clampf(blended, brace_floor(), max_scale)


## Two loads measured at two scales, close together in time, tell us how much
## of the GPU time did not shrink with the picture: load = fixed + k * scale^2.
func _learn_fixed(a: float, load_a: float, b: float, load_b: float) -> void:
	if load_a <= 0.0 or load_b <= 0.0 or absf(a * a - b * b) < 0.04:
		return
	var est := (load_b * a * a - load_a * b * b) / (a * a - b * b)
	# Timings are noisy (other programs share the GPU), so ignore wild guesses
	# and average the rest.
	est = clampf(est, 0.0, minf(load_a, load_b) * 0.5)
	_fixed_samples += 1
	var weight := maxf(1.0 / _fixed_samples, 0.25)
	fixed_ms = lerpf(fixed_ms, est, weight)


func _classify(frame_p: float, gpu_p: float, cpu_p: float, has_gpu: bool) -> String:
	if not has_gpu:
		return "unknown"
	if gpu_p < budget_ms * 0.7 and frame_p < budget_ms * 1.1:
		return "none"
	if cpu_p > gpu_p * 1.15 and gpu_p < budget_ms * drop_ratio:
		return "cpu"
	return "gpu"


func _snap_down(v: float) -> float:
	return floorf(v / step + 0.0001) * step


func _push(arr: PackedFloat32Array, v: float) -> void:
	arr.append(v)
	while arr.size() > window:
		arr.remove_at(0)


func _median(arr: PackedFloat32Array) -> float:
	var s := arr.duplicate()
	s.sort()
	return s[s.size() / 2]


func _pct(arr: PackedFloat32Array) -> float:
	if arr.is_empty():
		return 0.0
	var s := arr.duplicate()
	s.sort()
	return s[clampi(int(round((s.size() - 1) * percentile)), 0, s.size() - 1)]
