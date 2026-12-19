## Small on-screen readout: frame rate, GPU and CPU time, render scale and a
## frame-time graph. Toggle with F9 (if enabled in Project Settings) or
## SharpEnough.show_overlay(true).
extends CanvasLayer

const HISTORY := 120

var _panel: PanelContainer
var _label: Label
var _graph: Control
var _gpu_hist: PackedFloat32Array = []
var _scale_hist: PackedFloat32Array = []


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()
	_panel.position = Vector2(12, 12)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.09, 0.82)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(box)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", Color(0.92, 0.94, 0.97))
	box.add_child(_label)
	_graph = Control.new()
	_graph.custom_minimum_size = Vector2(240, 54)
	_graph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_graph.draw.connect(_draw_graph)
	box.add_child(_graph)


func _process(_delta: float) -> void:
	# Stay readable on big screens: 1x at 1080p, 2x at 4K.
	var k := maxf(1.0, get_viewport().get_visible_rect().size.y / 1080.0)
	_panel.scale = Vector2(k, k)
	var s: Dictionary = get_parent().get_stats()
	_push(_gpu_hist, s.gpu_ms if s.gpu_ms > 0.0 else s.frame_ms)
	_push(_scale_hist, s.scale)
	var braces: PackedStringArray = s.braces
	_label.text = "Sharp Enough  %s\n%d fps (target %d)\nGPU %.1f ms  CPU %.1f ms\nScale %d%%  %s  limit: %s%s" % [
		"" if s.enabled else "(paused)",
		s.fps, s.target_fps, s.gpu_ms, s.cpu_ms,
		roundi(s.scale * 100.0), s.upscaler, s.bottleneck,
		("\nBraced: " + ", ".join(braces)) if braces.size() > 0 else "",
	]
	_graph.queue_redraw()


func _draw_graph() -> void:
	var s: Dictionary = get_parent().get_stats()
	var size := _graph.size
	var budget: float = s.budget_ms
	var top := budget * 2.0
	_graph.draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.05))
	var by := size.y * (1.0 - budget / top)
	_graph.draw_line(Vector2(0, by), Vector2(size.x, by), Color(1, 1, 1, 0.35), 1.0)
	_line(_gpu_hist, top, Color(1.0, 0.62, 0.25), size)
	_line(_scale_hist, 1.0, Color(0.35, 0.8, 1.0), size, 0.5)


func _line(h: PackedFloat32Array, top: float, c: Color, size: Vector2, bottom := 0.0) -> void:
	if h.size() < 2:
		return
	var pts := PackedVector2Array()
	var dx := size.x / float(HISTORY - 1)
	var x0 := size.x - dx * (h.size() - 1)
	for i in h.size():
		var t := clampf((h[i] - bottom) / (top - bottom), 0.0, 1.0)
		pts.append(Vector2(x0 + dx * i, size.y * (1.0 - t)))
	_graph.draw_polyline(pts, c, 1.5, true)


func _push(a: PackedFloat32Array, v: float) -> void:
	a.append(v)
	if a.size() > HISTORY:
		a.remove_at(0)
