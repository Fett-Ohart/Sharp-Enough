## Headless tests for the Sharp Enough governor.
## Run: godot --headless --path . -s tests/run_tests.gd
extends SceneTree

const Governor := preload("res://addons/sharp_enough/governor.gd")

var _fails := 0
var _count := 0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 1234
	test_light_load_stays_native()
	test_heavy_load_drops_and_settles()
	test_respects_floor()
	test_recovers_when_load_eases()
	test_cpu_bound_does_not_drop()
	test_single_hitch_ignored()
	test_brace_drops_before_spike()
	test_brace_recovers_gradually()
	test_brace_for_expires()
	test_learns_brace_level()
	test_vsync_capped_frame_time()
	test_very_slow_machine_still_reacts()
	test_changes_are_gradual()
	test_holds_level_between_bursts_while_braced()
	test_no_gpu_timing_falls_back()
	test_brace_may_dip_below_floor()
	test_learns_fixed_cost()
	test_fixed_cost_no_see_saw()
	print("\n%d checks, %d failed" % [_count, _fails])
	quit(1 if _fails > 0 else 0)


# A pretend game: GPU cost scales with pixel count (scale squared).
class Sim:
	var g: RefCounted
	var t := 0.0
	var gpu_at_native := 10.0
	## Part of the GPU time that does not shrink with the scale (upscaler).
	var fixed := 0.0
	var cpu := 4.0
	var vsync := true
	var gpu_timing := true
	var changes := 0
	var target_changes := 0
	var biggest_jump := 0.0
	var rng: RandomNumberGenerator

	func run(seconds: float) -> void:
		var budget: float = g.budget_ms
		var n := int(seconds * 60.0)
		for i in n:
			var s: float = g.scale
			var gpu := (fixed + (gpu_at_native - fixed) * s * s) * rng.randf_range(0.93, 1.07)
			var frame := maxf(gpu, cpu)
			if vsync:
				frame = ceilf(frame / budget) * budget
			t += frame / 1000.0
			g.add_sample(frame, gpu if gpu_timing else 0.0, cpu, t)
			var before: float = g.scale
			var before_target: float = g.target_scale
			g.evaluate(t)
			if absf(g.scale - before) > 0.0001:
				changes += 1
				biggest_jump = maxf(biggest_jump, absf(g.scale - before))
			if absf(g.target_scale - before_target) > 0.0001:
				target_changes += 1


func _sim(gpu_native: float) -> Sim:
	var s := Sim.new()
	s.rng = _rng
	s.g = Governor.new()
	s.gpu_at_native = gpu_native
	return s


func check(cond: bool, what: String) -> void:
	_count += 1
	if cond:
		print("  ok   ", what)
	else:
		_fails += 1
		print("  FAIL ", what)


func test_light_load_stays_native() -> void:
	var s := _sim(8.0)
	s.run(10.0)
	check(is_equal_approx(s.g.scale, 1.0), "light load stays at 100%")
	check(s.changes == 0, "light load makes no changes")


func test_heavy_load_drops_and_settles() -> void:
	var s := _sim(19.0) # 114% of a 60 fps budget at native
	s.run(6.0)
	check(s.g.scale < 1.0 and s.g.scale >= 0.75, "heavy load drops scale (now %d%%)" % roundi(s.g.scale * 100))
	var settled: float = s.g.scale
	s.target_changes = 0
	s.run(20.0)
	check(s.target_changes <= 1, "no see-sawing once settled (%d changes in 20 s)" % s.target_changes)
	var gpu: float = 19.0 * s.g.scale * s.g.scale
	check(gpu < s.g.budget_ms, "settled scale fits the budget (%.1f ms)" % gpu)
	check(s.g.scale >= settled - 0.051, "does not keep sinking")


func test_respects_floor() -> void:
	var s := _sim(60.0)
	s.run(10.0)
	check(is_equal_approx(s.g.scale, 0.75), "never goes under the 75% floor")


func test_recovers_when_load_eases() -> void:
	var s := _sim(22.0)
	s.run(6.0)
	var low: float = s.g.scale
	s.gpu_at_native = 7.0
	s.run(30.0)
	check(low < 1.0 and is_equal_approx(s.g.scale, 1.0), "climbs back to 100% when load eases")


func test_cpu_bound_does_not_drop() -> void:
	var s := _sim(9.0)
	s.cpu = 24.0
	s.run(8.0)
	check(is_equal_approx(s.g.scale, 1.0), "CPU-bound game keeps full sharpness")
	check(s.g.bottleneck == "cpu", "reports CPU as the bottleneck")


func test_single_hitch_ignored() -> void:
	var s := _sim(9.0)
	s.run(2.0)
	s.g.add_sample(250.0, 240.0, 5.0, s.t)
	s.g.evaluate(s.t)
	s.run(2.0)
	check(is_equal_approx(s.g.scale, 1.0), "one long hitch does not drop the scale")


func test_brace_drops_before_spike() -> void:
	var s := _sim(9.0)
	s.run(2.0)
	var tok: int = s.g.brace("ai_dm", 0.85, -1.0, s.t)
	s.run(0.5)
	check(is_equal_approx(s.g.scale, 0.85), "brace glides down within half a second")
	s.run(5.0)
	check(s.g.scale <= 0.85 + 0.001, "stays capped while braced")
	s.g.release(tok)


func test_brace_recovers_gradually() -> void:
	var s := _sim(9.0)
	var tok: int = s.g.brace("voice", 0.8, -1.0, s.t)
	s.run(1.0)
	s.g.release(tok)
	s.run(0.3)
	check(s.g.scale < 1.0, "does not snap straight back after release")
	s.run(5.0)
	check(is_equal_approx(s.g.scale, 1.0), "recovers to 100% within 5 s of release")


func test_brace_for_expires() -> void:
	var s := _sim(9.0)
	s.g.brace("boom", 0.8, 1.0, s.t)
	s.run(0.5)
	check(s.g.is_braced(), "timed brace is active")
	s.run(1.0)
	check(not s.g.is_braced(), "timed brace ends by itself")


func test_learns_brace_level() -> void:
	var s := _sim(9.0)
	# Heavy work that needs more than the default cap.
	var tok: int = s.g.brace("ai_dm", -1.0, -1.0, s.t)
	s.gpu_at_native = 30.0
	s.run(4.0)
	var reached: float = s.g.scale
	s.g.release(tok)
	s.gpu_at_native = 9.0
	s.run(20.0)
	var learned: float = s.g.get_learned()["ai_dm"]
	check(learned < 0.85 and learned >= reached - 0.001, "learns to brace lower next time (%.2f)" % learned)
	# Light work under a brace relaxes the learned level.
	tok = s.g.brace("ai_dm", -1.0, -1.0, s.t)
	s.run(2.0)
	s.g.release(tok)
	check(s.g.get_learned()["ai_dm"] > learned, "relaxes again when the brace was not needed")


func test_vsync_capped_frame_time() -> void:
	var s := _sim(15.0) # 90% of budget: frame time is always 16.7 ms with vsync
	s.run(8.0)
	check(s.g.scale <= 1.0 and s.g.scale >= 0.9, "near-budget load nudges gently (now %d%%)" % roundi(s.g.scale * 100))


func test_no_gpu_timing_falls_back() -> void:
	var s := _sim(22.0)
	s.vsync = false
	s.gpu_timing = false
	s.run(8.0)
	check(s.g.scale < 1.0, "works from frame time alone when GPU timing is missing")
	check(s.g.bottleneck == "unknown", "says the bottleneck is unknown without GPU timing")


func test_very_slow_machine_still_reacts() -> void:
	var s := _sim(200.0) # 5 fps: every frame looks like a "hitch"
	s.run(20.0)
	check(s.g.scale < 1.0, "a really slow machine still gets scaled down")


func test_changes_are_gradual() -> void:
	var s := _sim(9.0)
	s.run(2.0)
	s.gpu_at_native = 40.0
	s.run(6.0)
	s.gpu_at_native = 9.0
	var tok: int = s.g.brace("x", 0.75, -1.0, s.t)
	s.run(2.0)
	s.g.release(tok)
	s.run(10.0)
	check(s.biggest_jump <= 0.0201, "never jumps more than 2%% at once (biggest %.3f)" % s.biggest_jump)


func test_holds_level_between_bursts_while_braced() -> void:
	var s := _sim(9.0)
	var tok: int = s.g.brace("ai_dm", 0.85, -1.0, s.t)
	for i in 4: # AI bursts with quiet gaps in between
		s.gpu_at_native = 22.0
		s.run(3.0)
		s.gpu_at_native = 9.0
		s.run(4.0)
	var held: float = s.g.scale
	s.g.release(tok)
	check(held <= 0.8, "stays down between AI bursts while braced (%d%%)" % roundi(held * 100))
	s.run(6.0)
	check(s.g.scale > held, "climbs back once the brace is released")


func test_brace_may_dip_below_floor() -> void:
	var s := _sim(9.0)
	s.run(2.0)
	var tok: int = s.g.brace("ai", 0.75, -1.0, s.t)
	s.gpu_at_native = 30.0
	s.run(8.0)
	check(s.g.scale < 0.75 and s.g.scale >= 0.65 - 0.001, "heads-up may dip below 75%% to 65%% (now %d%%)" % roundi(s.g.scale * 100))
	s.g.release(tok)
	s.run(3.0)
	check(s.g.scale >= 0.75 - 0.001, "back to the everyday floor after the heads-up (now %d%%)" % roundi(s.g.scale * 100))
	var plain := _sim(30.0)
	plain.run(8.0)
	check(is_equal_approx(plain.g.scale, 0.75), "without a heads-up the floor stays 75%")


func test_learns_fixed_cost() -> void:
	var s := _sim(24.0)
	s.fixed = 3.0
	s.run(6.0)
	s.gpu_at_native = 10.0
	s.run(40.0)
	check(absf(s.g.fixed_ms - 3.0) < 1.2, "learns the upscaler's fixed cost (%.1f ms, real 3.0)" % s.g.fixed_ms)
	check(is_equal_approx(s.g.scale, 1.0), "still climbs back to 100%")


func test_fixed_cost_no_see_saw() -> void:
	var s := _sim(19.0)
	s.fixed = 4.0
	s.run(10.0)
	s.target_changes = 0
	s.run(20.0)
	check(s.target_changes <= 1, "no see-sawing with a fixed upscaler cost (%d changes)" % s.target_changes)
	var sc: float = s.g.scale
	var gpu: float = 4.0 + 15.0 * sc * sc
	check(gpu < s.g.budget_ms, "settled scale fits the budget with a fixed cost (%.1f ms)" % gpu)
