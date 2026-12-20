## Sharp Enough runtime. Added as the "SharpEnough" autoload by the plugin.
##
## Watches how long the GPU takes to draw each frame and nudges the 3D render
## scale down when it runs out of time, then back up when it has room again.
## 2D and UI are never scaled, so text stays crisp.
##
## Heads-up API, for heavy work you know is coming:
## [codeblock]
## var t := SharpEnough.brace("ai_dm")   # drop a little now
## await run_the_ai()
## SharpEnough.release(t)                # recover gently
##
## SharpEnough.brace_for(3.0, "explosion") # or: brace for a fixed time
## [/codeblock]
extends Node

## Emitted whenever the render scale changes, including each small glide
## step. [param reason] is "load", "headroom", "brace" or "manual".
signal scale_changed(new_scale: float, old_scale: float, reason: String)
## Emitted when the thing holding the frame rate back changes:
## "gpu", "cpu", "none" or "unknown".
signal bottleneck_changed(bottleneck: String)

const Settings := preload("res://addons/sharp_enough/settings.gd")
const Governor := preload("res://addons/sharp_enough/governor.gd")
const Overlay := preload("res://addons/sharp_enough/overlay.gd")
const SAVE_PATH := "user://sharp_enough.cfg"

## Turns automatic scaling on or off. While off, the scale stays where it is.
var enabled := true:
	set(v):
		enabled = v
		if is_node_ready():
			governor.reset_samples(_now())

## Stop measuring while the game window is in the background (on by default,
## since timings from a hidden window are misleading).
var pause_when_unfocused := true

## The viewport being scaled. Defaults to the main window.
var target: Viewport

var governor := Governor.new()

var _last_usec := 0
var _focused := true
var _overlay: CanvasLayer
var _last_bottleneck := ""
var _log := false
var _remember := true
var _fps_setting := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	target = get_tree().root
	_load_settings()
	_apply_upscaler()
	_enable_timing(target)
	governor.snap_to(target.scaling_3d_scale, _now())
	target.scaling_3d_scale = governor.scale
	if _remember:
		_load_learned()
	get_tree().scene_changed.connect(func(): governor.reset_samples(_now()))
	if Settings.get_value("debug/overlay"):
		show_overlay(true)


func _process(_delta: float) -> void:
	var usec := Time.get_ticks_usec()
	var frame_ms := (usec - _last_usec) / 1000.0 if _last_usec > 0 else 0.0
	_last_usec = usec
	if _fps_setting <= 0:
		governor.budget_ms = 1000.0 / _auto_fps()
	if not enabled or (pause_when_unfocused and not _focused) or frame_ms <= 0.0:
		return
	var now := _now()
	var rid := target.get_viewport_rid()
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(rid) \
			+ RenderingServer.get_frame_setup_time_cpu()
	governor.add_sample(frame_ms, gpu, cpu, now)
	var old := governor.scale
	var s := governor.evaluate(now)
	if absf(s - old) > 0.0001:
		_set_scale(s, old, governor.last_reason)
	if governor.bottleneck != _last_bottleneck:
		_last_bottleneck = governor.bottleneck
		bottleneck_changed.emit(_last_bottleneck)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_focused = false
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_focused = true
			governor.reset_samples(_now())
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_PREDELETE:
			if _remember and governor != null:
				_save_learned()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_F9 and Settings.get_value("debug/overlay_hotkey"):
		show_overlay(_overlay == null)


# --- Public API ---------------------------------------------------------------

## Heads-up that heavy work is about to start (the AI thinking, a voice line,
## a big effect). The scale drops right away to [param cap] or lower, before
## the slowdown, and stays capped until [method release].
## Leave [param cap] negative to use what Sharp Enough learned from earlier
## braces with the same [param reason] (starts at 0.85).
func brace(reason := "", cap := -1.0) -> int:
	return governor.brace(reason, cap, -1.0, _now())


## Like [method brace], but ends by itself after [param seconds].
func brace_for(seconds: float, reason := "", cap := -1.0) -> int:
	return governor.brace(reason, cap, seconds, _now())


## Ends a brace started with [method brace] or [method brace_for].
func release(token: int) -> void:
	governor.release(token)


## Ends every active brace.
func release_all() -> void:
	governor.release_all()


## Current 3D render scale (1.0 = native).
func get_scale() -> float:
	return governor.scale


## Sets the scale by hand. Automatic scaling keeps going from there unless
## [member enabled] is false.
func set_scale(value: float) -> void:
	var old := governor.scale
	governor.snap_to(value, _now())
	_set_scale(governor.scale, old, "manual")


## Sets the lowest and highest scale allowed. Handy for a player-facing
## "sharpness" option in your settings menu.
## [param brace_min_scale] is the floor while the game has given a heads-up;
## negative keeps the current one.
func set_limits(min_scale: float, max_scale: float, brace_min_scale := -1.0) -> void:
	governor.min_scale = clampf(min_scale, 0.1, 2.0)
	governor.max_scale = clampf(max_scale, governor.min_scale, 2.0)
	if brace_min_scale >= 0.0:
		governor.brace_min_scale = clampf(brace_min_scale, 0.1, governor.min_scale)
	set_scale(governor.scale)


## Frame rate to aim for. 0 means "match the monitor" (or Engine.max_fps).
func set_target_fps(fps: int) -> void:
	_fps_setting = fps
	governor.budget_ms = 1000.0 / (fps if fps > 0 else _auto_fps())


## Points Sharp Enough at another viewport, such as a SubViewport.
func set_target(viewport: Viewport) -> void:
	target = viewport
	_enable_timing(viewport)
	_apply_upscaler()
	set_scale(viewport.scaling_3d_scale)


## Recent timings and state, as a dictionary.
func get_stats() -> Dictionary:
	var s := governor.stats()
	s["target_fps"] = roundi(1000.0 / governor.budget_ms)
	s["fps"] = Engine.get_frames_per_second()
	s["braces"] = governor.brace_reasons()
	s["upscaler"] = _upscaler_name()
	s["enabled"] = enabled
	return s


## Shows or hides the small on-screen readout (F9 toggles it too).
func show_overlay(on: bool) -> void:
	if on and _overlay == null:
		_overlay = Overlay.new()
		add_child(_overlay)
	elif not on and _overlay != null:
		_overlay.queue_free()
		_overlay = null


# --- Internals ----------------------------------------------------------------

func _set_scale(s: float, old: float, reason: String) -> void:
	target.scaling_3d_scale = s
	if _log:
		print("Sharp Enough: %d%% -> %d%% (%s)" % [roundi(old * 100), roundi(s * 100), reason])
	scale_changed.emit(s, old, reason)


func _load_settings() -> void:
	enabled = Settings.get_value("general/enabled")
	governor.min_scale = Settings.get_value("limits/min_scale")
	governor.brace_min_scale = Settings.get_value("limits/brace_min_scale")
	governor.max_scale = maxf(Settings.get_value("limits/max_scale"), governor.min_scale)
	governor.step = Settings.get_value("limits/step")
	governor.max_step_down = Settings.get_value("limits/max_step_down")
	governor.glide_step = Settings.get_value("limits/glide_step")
	governor.glide_down_interval = Settings.get_value("tuning/glide_down_interval")
	governor.glide_up_interval = Settings.get_value("tuning/glide_up_interval")
	governor.drop_ratio = Settings.get_value("tuning/drop_ratio")
	governor.raise_ratio = Settings.get_value("tuning/raise_ratio")
	governor.raise_delay = Settings.get_value("tuning/raise_delay")
	governor.settle_time = Settings.get_value("tuning/settle_time")
	governor.window = Settings.get_value("tuning/window")
	governor.percentile = Settings.get_value("tuning/percentile")
	governor.require_gpu_bound = Settings.get_value("tuning/require_gpu_bound")
	governor.learn_fixed_cost = Settings.get_value("tuning/learn_fixed_cost")
	_log = Settings.get_value("debug/log_changes")
	_remember = Settings.get_value("general/remember_braces")
	set_target_fps(Settings.get_value("general/target_fps"))


func _apply_upscaler() -> void:
	governor.reset_cost_model()
	var method := RenderingServer.get_current_rendering_method()
	var choice: int = Settings.get_value("general/upscaler")
	var mode := target.scaling_3d_mode
	match choice:
		Settings.Upscaler.FSR1: mode = Viewport.SCALING_3D_MODE_FSR
		Settings.Upscaler.FSR2: mode = Viewport.SCALING_3D_MODE_FSR2
		Settings.Upscaler.BILINEAR: mode = Viewport.SCALING_3D_MODE_BILINEAR
		Settings.Upscaler.FSR3:
			# Stock Godot 4.8 has no FSR 3. Some custom builds add it as an
			# extra scaling mode; use it if this build has one.
			var fsr3 := find_scaling_mode("FSR3")
			if fsr3 >= 0:
				mode = fsr3
			else:
				push_warning("Sharp Enough: this Godot build has no FSR 3, using FSR 2.")
				mode = Viewport.SCALING_3D_MODE_FSR2
		_:
			# Auto: respect a project that already picked an upscaler,
			# otherwise use FSR 1, which is cheap and never smears motion.
			if mode == Viewport.SCALING_3D_MODE_BILINEAR:
				mode = Viewport.SCALING_3D_MODE_FSR
	# FSR 2 needs Forward+. FSR 1 needs Forward+ or Mobile.
	if method == "gl_compatibility":
		mode = Viewport.SCALING_3D_MODE_BILINEAR
	elif method == "mobile" and mode != Viewport.SCALING_3D_MODE_BILINEAR:
		mode = Viewport.SCALING_3D_MODE_FSR
	target.scaling_3d_mode = mode


## Returns the value of a scaling mode whose name contains [param tag]
## (for example "FSR3"), or -1 if this Godot build has none.
static func find_scaling_mode(tag: String) -> int:
	for n in ClassDB.class_get_enum_constants("Viewport", "Scaling3DMode"):
		if tag in n.replace("_", ""):
			return ClassDB.class_get_integer_constant("Viewport", n)
	return -1


func _upscaler_name() -> String:
	match target.scaling_3d_mode:
		Viewport.SCALING_3D_MODE_FSR: return "FSR 1"
		Viewport.SCALING_3D_MODE_FSR2: return "FSR 2"
		Viewport.SCALING_3D_MODE_BILINEAR: return "Bilinear"
		Viewport.SCALING_3D_MODE_NEAREST: return "Nearest"
	# Anything else (MetalFX, or FSR 3 in custom builds): use the engine's name.
	for n in ClassDB.class_get_enum_constants("Viewport", "Scaling3DMode"):
		if ClassDB.class_get_integer_constant("Viewport", n) == target.scaling_3d_mode:
			return n.trim_prefix("SCALING_3D_MODE_").replace("_", " ")
	return "mode %d" % target.scaling_3d_mode


func _enable_timing(vp: Viewport) -> void:
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)


func _auto_fps() -> float:
	if Engine.max_fps > 0:
		return Engine.max_fps
	var hz := DisplayServer.screen_get_refresh_rate()
	return hz if hz >= 20.0 else 60.0


func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0


func _load_learned() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	var data := {}
	for k in cfg.get_section_keys("braces") if cfg.has_section("braces") else []:
		data[k] = cfg.get_value("braces", k)
	governor.set_learned(data)


func _save_learned() -> void:
	var learned := governor.get_learned()
	if learned.is_empty():
		return
	var cfg := ConfigFile.new()
	for k in learned:
		cfg.set_value("braces", k, snappedf(learned[k], 0.01))
	cfg.save(SAVE_PATH)
