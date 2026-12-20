## Real-hardware test for Sharp Enough. Added by the demo when it is started
## with  -- --hardware-test=<results folder>  [--ai-folder=<ai-dm-test folder>]
##
## Runs a fixed sequence on the real graphics card and writes:
##   summary.txt  short results, one block per phase
##   frames.csv   every frame: time, phase, frame ms, GPU ms, render scale
##   *.png        a screenshot in the middle of each phase
##
## With an AI folder, the "AI" phases run the real local AI model next to the
## game, exactly like the dungeon master would. Without one, they are skipped.
##
## Press Esc to end early (results so far are kept).
## Safety: honours the STOP and PAUSE files that tools/safe_run.sh creates when
## the GPU gets hot or Ctrl+C is pressed, and keeps the load moderate.
extends Node

var out_dir := ""
var ai_folder := ""
var photos_only := false
var ai_model := ""

var _demo: Node
var _csv: FileAccess
var _phase := ""
var _phase_t := 0.0
var _clock := 0.0
var _last_usec := 0
var _results: Array[Dictionary] = []
var _rows: Array = []
var _ai_pid := -1
var _ctl := ""
var _paused := false
var _stop := false
var _base_work := 0
var _root_dir := ""
var _budget := 16.67
var _spike_work := 0
var _work_before_pause := 0
var _think_before_pause := false


func _ready() -> void:
	process_priority = 2000
	_demo = get_parent()
	_root_dir = ProjectSettings.globalize_path("res://")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ai-folder="):
			ai_folder = arg.trim_prefix("--ai-folder=")
		elif arg.begins_with("--ai-model="):
			ai_model = arg.trim_prefix("--ai-model=")
		elif arg == "--photos-only":
			photos_only = true
		elif arg == "--upscaler=fsr2":
			get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		elif arg == "--upscaler=fsr3":
			var m: int = SharpEnough.find_scaling_mode("FSR3")
			if m >= 0:
				get_viewport().scaling_3d_mode = m
			else:
				_say("This Godot build has no FSR 3, so this run uses FSR 2.")
				get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		elif arg == "--upscaler=fsr1":
			get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	DirAccess.make_dir_recursive_absolute(out_dir)
	_csv = FileAccess.open(out_dir.path_join("frames.csv"), FileAccess.WRITE)
	_csv.store_line("time_s,phase,frame_ms,gpu_ms,render_scale")
	SharpEnough.pause_when_unfocused = false
	SharpEnough.governor.set_learned({})
	_budget = SharpEnough.governor.budget_ms
	_run.call_deferred()


func _process(_delta: float) -> void:
	var usec := Time.get_ticks_usec()
	var frame_ms := (usec - _last_usec) / 1000.0 if _last_usec > 0 else 0.0
	_last_usec = usec
	_check_safety_files()
	if _paused or frame_ms <= 0.0:
		return
	_clock += frame_ms / 1000.0
	_phase_t += frame_ms / 1000.0
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	var sc := SharpEnough.get_scale()
	if _phase != "":
		_rows.append([frame_ms, gpu, sc])
		_csv.store_line("%.3f,\"%s\",%.2f,%.2f,%.3f" % [_clock, _phase, frame_ms, gpu, sc])


func _run() -> void:
	_say("Sharp Enough hardware test")
	_say("GPU: %s (%s)" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version()])
	var hz := DisplayServer.screen_get_refresh_rate()
	var size := get_viewport().get_visible_rect().size
	_say("Screen: %dx%d at %s, aiming for %d fps" % [size.x, size.y,
		("%d Hz" % roundi(hz)) if hz > 0.0 else "unknown Hz", roundi(1000.0 / _budget)])
	_say("Upscaler: " + SharpEnough.get_stats().upscaler)
	if photos_only:
		await _photos()
		_finish()
		return
	var have_ai := _ai_ready()
	if ai_model != "":
		_say("AI model: " + ai_model.get_file())
	_say("Real AI phases: " + ("yes, using " + ai_folder if have_ai else "skipped (AI test folder not found)"))

	await _calibrate()
	if _stop:
		_finish()
		return

	await _phase_run("1 steady load, Sharp Enough on", true, _base_work, 15.0)
	await _phase_run("2 sudden spike, Sharp Enough OFF", false, _spike_work, 12.0)
	await _rest(4.0)
	await _phase_run("3 sudden spike, Sharp Enough on", true, _spike_work, 12.0)
	await _phase_run("3b recovery after spike", true, _base_work, 12.0)
	if have_ai:
		have_ai = await _load_ai()
	if have_ai and not _stop:
		await _rest(4.0)
		await _phase_run("4 real AI, Sharp Enough OFF", false, _base_work, 30.0, "ai")
		await _rest(6.0)
		await _phase_run("5 real AI, Sharp Enough on, no heads-up", true, _base_work, 30.0, "ai")
		await _phase_run("5b recovery after AI", true, _base_work, 10.0)
		await _rest(6.0)
		await _phase_run("6 real AI, Sharp Enough on, with heads-up", true, _base_work, 30.0, "ai_brace")
		await _phase_run("6b recovery after AI", true, _base_work, 10.0)
	if not _stop:
		await _photos()
	_finish()


## Finds a load that keeps the GPU around 70% busy at full sharpness, so every
## PC and screen gets a fair test without running flat out.
func _calibrate() -> void:
	_say("Calibrating the load for this PC (about 30 seconds)...")
	SharpEnough.enabled = false
	SharpEnough.set_scale(1.0)
	var work := 0
	while work <= 400 and not _stop:
		_demo._set_work(work)
		var gpu := await _measure_gpu(0.6)
		if gpu >= _budget * 0.7:
			break
		work += 10 if gpu < _budget * 0.5 else 4
	_base_work = maxi(work - 4, 0)
	# Then a "spike" load: about 30% more than the frame budget at full size.
	while work <= 400 and not _stop:
		_demo._set_work(work)
		var gpu := await _measure_gpu(0.5)
		if gpu >= _budget * 1.3:
			break
		work += 10
	_spike_work = work
	_demo._set_work(_base_work)
	_say("Calibrated: normal load %d, spike load %d" % [_base_work, _spike_work])


func _measure_gpu(seconds: float) -> float:
	var vals: Array[float] = []
	var end := _clock + seconds
	while _clock < end and not _stop:
		await get_tree().process_frame
		vals.append(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
	if vals.size() < 3:
		return 0.0
	vals.sort()
	return vals[vals.size() / 2]


func _phase_run(name: String, sharp_on: bool, work: int, seconds: float, ai := "") -> void:
	if _stop: return
	_say("Phase " + name + "...")
	SharpEnough.release_all()
	if not name.ends_with("recovery after spike") and not name.ends_with("recovery after AI"):
		SharpEnough.set_scale(1.0)
	SharpEnough.enabled = sharp_on
	_demo._set_work(work)
	var token := -1
	if ai == "ai_brace":
		token = SharpEnough.brace("ai_dm")
		await _wait(0.5)
	if ai != "":
		_set_thinking(true)
	_rows.clear()
	_phase = name
	_phase_t = 0.0
	while _phase_t < seconds and not _stop:
		await get_tree().process_frame
	_results.append(_summarise(name, sharp_on))
	_phase = ""
	# Screenshot after measuring: saving a 4K image takes about a second, and
	# that pause must not count against the add-on.
	if not _stop:
		var img := get_viewport().get_texture().get_image()
		img.save_jpg(out_dir.path_join(name.get_slice(" ", 0) + ".jpg"), 0.9)
		_last_usec = 0
	_set_thinking(false)
	if token >= 0:
		SharpEnough.release(token)


func _rest(seconds: float) -> void:
	_demo._set_work(0)
	await _wait(seconds)


func _wait(seconds: float) -> void:
	var end := _clock + seconds
	while _clock < end and not _stop:
		await get_tree().process_frame


func _summarise(name: String, sharp_on: bool) -> Dictionary:
	var frames: Array[float] = []
	var gpus: Array[float] = []
	var scales: Array[float] = []
	for r in _rows:
		frames.append(r[0])
		gpus.append(r[1])
		scales.append(r[2])
	var n := frames.size()
	var d := {"name": name, "frames": n}
	if n == 0:
		return d
	var total := 0.0
	var stutters := 0
	for f in frames:
		total += f
		if f > _budget * 1.5:
			stutters += 1
	var sorted := frames.duplicate()
	sorted.sort()
	var avg_scale := 0.0
	for s in scales:
		avg_scale += s
	var avg_gpu := 0.0
	for g in gpus:
		avg_gpu += g
	d["avg_fps"] = n / (total / 1000.0)
	d["stutters"] = stutters
	d["stutter_pct"] = 100.0 * stutters / n
	d["p99_ms"] = sorted[mini(int(n * 0.99), n - 1)]
	d["avg_gpu_ms"] = avg_gpu / n
	d["avg_scale"] = avg_scale / n
	d["min_scale"] = scales.min()
	var line := "  %s: %.1f fps avg, %d stuttered frames (%.1f%%), slowest 1%% %.1f ms, GPU %.1f ms, sharpness avg %d%% (lowest %d%%), learned upscaler cost %.1f ms" % [
		name, d.avg_fps, stutters, d.stutter_pct, d.p99_ms, d.avg_gpu_ms,
		roundi(d.avg_scale * 100.0), roundi(d.min_scale * 100.0), SharpEnough.governor.fixed_ms]
	_say(line)
	return d


## Same camera, same scene, same load for every upscaler, so close-ups can be
## compared fairly. Saved as PNG (no compression blur). Not part of the timings.
func _photos() -> void:
	_say("Taking comparison photos (about 15 seconds)...")
	SharpEnough.enabled = false
	SharpEnough.show_overlay(false)
	_demo.set_process(false)
	_demo._pivot.rotation.y = 0.6
	_demo._set_work(20)
	var tag: String = SharpEnough.get_stats().upscaler.replace(" ", "").to_lower()
	for sc in [1.0, 0.75, 0.5]:
		SharpEnough.set_limits(0.25, 1.0)
		SharpEnough.set_scale(sc)
		# Temporal upscalers (FSR 2 and 3) need a moment to build up detail.
		await _wait(1.5)
		get_viewport().get_texture().get_image().save_png(
			out_dir.path_join("photo_%s_%d.png" % [tag, roundi(sc * 100.0)]))
	SharpEnough.set_limits(SharpEnough.governor.min_scale, 1.0)
	_demo.set_process(true)
	SharpEnough.show_overlay(true)


func _finish() -> void:
	_stop_ai()
	var f := FileAccess.open(out_dir.path_join("summary.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log_lines) + "\n")
	f.close()
	_csv.close()
	_say("Done. Results are in " + out_dir)
	get_tree().quit()


func _ai_ready() -> bool:
	if ai_folder == "":
		return false
	return FileAccess.file_exists(ai_folder.path_join("addons/nobodywho/nobodywho.gdextension")) \
			and FileAccess.file_exists(ai_folder.path_join("models/dm-model.gguf")) \
			and FileAccess.file_exists(ai_folder.path_join("tools/speed.gd"))


## Starts the AI once and waits for its model to load (like a game's loading
## screen). Returns false if it does not come up in time.
func _load_ai() -> bool:
	_say("Loading the AI model (once, like a loading screen; can take a minute)...")
	_ctl = out_dir.path_join("ai_control")
	DirAccess.make_dir_recursive_absolute(_ctl)
	for f in ["ai_ready", "ai_think", "ai_quit"]:
		DirAccess.remove_absolute(_ctl.path_join(f))
	_ai_pid = OS.create_process(OS.get_executable_path(), ["--headless", "--path", ai_folder,
			"-s", ProjectSettings.globalize_path("res://tools/hardware_test/ai_loop.gd"),
			"--", "--control=" + _ctl] + (["--model=" + ai_model] if ai_model != "" else []))
	_demo._set_work(0)
	var end := _clock + 240.0
	while _clock < end and not _stop:
		await get_tree().process_frame
		if FileAccess.file_exists(_ctl.path_join("ai_ready")):
			_say("AI model loaded")
			return true
		if _ai_pid > 0 and not OS.is_process_running(_ai_pid):
			break
	_say("The AI didn't start, so the AI phases are skipped")
	_stop_ai()
	return false


func _set_thinking(on: bool) -> void:
	if _ctl == "":
		return
	var f := _ctl.path_join("ai_think")
	if on:
		FileAccess.open(f, FileAccess.WRITE).store_string("go")
	else:
		DirAccess.remove_absolute(f)


func _stop_ai() -> void:
	_set_thinking(false)
	if _ai_pid > 0 and OS.is_process_running(_ai_pid):
		FileAccess.open(_ctl.path_join("ai_quit"), FileAccess.WRITE).store_string("quit")
		var t := Time.get_ticks_msec()
		while OS.is_process_running(_ai_pid) and Time.get_ticks_msec() - t < 3000:
			OS.delay_msec(50)
		if OS.is_process_running(_ai_pid):
			OS.kill(_ai_pid)
	_ai_pid = -1


func _unhandled_input(event: InputEvent) -> void:
	# Esc (or B on a controller) ends the test early and keeps the results.
	if event.is_action_pressed("ui_cancel") and not _stop:
		_say("Stopped early with Esc, saving results so far")
		_stop = true
		_set_thinking(false)


func _check_safety_files() -> void:
	if FileAccess.file_exists(_root_dir.path_join("STOP")) and not _stop:
		_say("SAFETY: stop requested, saving results so far")
		_stop = true
		_set_thinking(false)
	var want_pause := FileAccess.file_exists(_root_dir.path_join("PAUSE"))
	if want_pause and not _paused:
		_say("SAFETY: pausing so the GPU can cool")
		_paused = true
		_think_before_pause = FileAccess.file_exists(_ctl.path_join("ai_think")) if _ctl != "" else false
		_set_thinking(false)
		_work_before_pause = _demo._work
		_demo._set_work(0)
	elif not want_pause and _paused:
		_say("SAFETY: carrying on")
		_paused = false
		_demo._set_work(_work_before_pause)
		if _think_before_pause:
			_set_thinking(true)


var _log_lines: PackedStringArray = []


func _say(text: String) -> void:
	print(text)
	_log_lines.append(text)
