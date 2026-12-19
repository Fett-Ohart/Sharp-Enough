## Sharp Enough demo: a scene you can make heavier on purpose to watch the
## render scale react. UI text stays crisp the whole time.
extends Node3D

const HeavyShader := preload("res://demo/heavy.gdshader")

var _mats: Array[ShaderMaterial] = []
var _work := 20
var _status: Label
var _pivot: Node3D
var _brace_token := -1


func _ready() -> void:
	_build_world()
	_build_ui()
	SharpEnough.show_overlay(true)
	SharpEnough.scale_changed.connect(_on_scale_changed)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--script-run="):
			_script_run(arg.trim_prefix("--script-run="))
		elif arg.begins_with("--hardware-test="):
			var t: Node = preload("res://tools/hardware_test/hardware_test.gd").new()
			t.out_dir = arg.trim_prefix("--hardware-test=")
			add_child(t)
		elif arg.begins_with("--compare="):
			_compare(arg.trim_prefix("--compare="))


## Saves the same frame at several fixed scales, for side-by-side images.
func _compare(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	SharpEnough.enabled = false
	SharpEnough.show_overlay(false)
	set_process(false)
	_pivot.rotation.y = 0.6
	for sc in [1.0, 0.75, 0.5]:
		SharpEnough.set_limits(0.25, 1.0)
		SharpEnough.set_scale(sc)
		_status.text = "Render scale: %d%%" % roundi(sc * 100.0)
		for i in 4:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/scale_%d.png" % [dir, roundi(sc * 100.0)])
	_status.get_parent().visible = false
	for sc in [1.0, 0.5]:
		SharpEnough.set_scale(sc)
		for i in 4:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/clean_%d.png" % [dir, roundi(sc * 100.0)])
	get_tree().quit()


## Used to make the screenshots: walks through a fixed sequence, saves frames
## to the given folder, then quits. Run with: -- --script-run=/tmp/shots
func _script_run(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	# The screenshot machine has no real GPU, so aim for a slow frame rate
	# that it can actually reach, with a shorter window to match.
	SharpEnough.set_target_fps(3)
	SharpEnough.governor.window = 8
	SharpEnough.governor.raise_delay = 3.0
	var steps := [[6.0, 6, "1_light"], [16.0, 160, "2_heavy"], [30.0, 6, "3_recovered"]]
	for st in steps:
		_set_work(st[1])
		await get_tree().create_timer(st[0]).timeout
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, st[2]])
		print("snapshot ", st[2], " stats ", SharpEnough.get_stats())
	_simulate_ai()
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/4_braced.png")
	print("snapshot braced stats ", SharpEnough.get_stats())
	await get_tree().create_timer(4.0).timeout
	get_tree().quit()


func _process(delta: float) -> void:
	_pivot.rotate_y(delta * 0.25)
	_status.text = "Load: %d   Render scale: %d%%" % [_work, roundi(SharpEnough.get_scale() * 100.0)]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_up"):
		_set_work(_work + 10)
	elif event.is_action_pressed("ui_down"):
		_set_work(_work - 10)
	elif event.is_action_pressed("ui_accept"):
		_simulate_ai()


func _set_work(v: int) -> void:
	_work = clampi(v, 0, 400)
	for m in _mats:
		m.set_shader_parameter("work", _work)


## What a game would do before running its AI: brace, work, release.
func _simulate_ai() -> void:
	if _brace_token >= 0:
		return
	_brace_token = SharpEnough.brace("ai_dm")
	var old := _work
	await get_tree().create_timer(0.3).timeout
	_set_work(old + 80) # the "AI" starts eating GPU time
	await get_tree().create_timer(4.0).timeout
	_set_work(old)
	SharpEnough.release(_brace_token)
	_brace_token = -1


func _on_scale_changed(new_scale: float, old_scale: float, reason: String) -> void:
	print("scale %d%% -> %d%% (%s)" % [roundi(old_scale * 100), roundi(new_scale * 100), reason])


func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.16, 0.2, 0.32)
	sm.sky_horizon_color = Color(0.75, 0.6, 0.5)
	sm.ground_bottom_color = Color(0.1, 0.08, 0.08)
	sm.ground_horizon_color = Color(0.6, 0.45, 0.4)
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.ssao_enabled = true
	e.glow_enabled = true
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	sun.light_color = Color(1.0, 0.86, 0.7)
	sun.shadow_enabled = true
	add_child(sun)

	var cam := Camera3D.new()
	cam.position = Vector3(0, 4.5, 11)
	cam.rotation_degrees = Vector3(-20, 0, 0)
	cam.fov = 50
	add_child(cam)

	var floor_mesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	floor_mesh.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.22, 0.2, 0.22)
	fm.roughness = 0.6
	floor_mesh.material_override = fm
	add_child(floor_mesh)

	_pivot = Node3D.new()
	add_child(_pivot)
	var tints := [Color(0.95, 0.55, 0.3), Color(0.35, 0.7, 0.95), Color(0.6, 0.85, 0.45), Color(0.9, 0.4, 0.6)]
	for i in 24:
		var mi := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.6 + 0.25 * (i % 3)
		sphere.height = sphere.radius * 2.0
		mi.mesh = sphere
		var m := ShaderMaterial.new()
		m.shader = HeavyShader
		m.set_shader_parameter("work", _work)
		_mats.append(m)
		m.set_shader_parameter("tint", tints[i % tints.size()])
		mi.material_override = m
		var a := TAU * i / 24.0
		var r := 3.0 + 2.5 * (i % 2)
		mi.position = Vector3(cos(a) * r, sphere.radius, sin(a) * r)
		_pivot.add_child(mi)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var box := VBoxContainer.new()
	box.anchor_left = 1.0
	box.anchor_right = 1.0
	box.offset_left = -330
	box.offset_top = 12
	box.offset_right = -12
	layer.add_child(box)
	var title := Label.new()
	title.text = "Sharp Enough demo"
	title.add_theme_font_size_override("font_size", 22)
	box.add_child(title)
	var help := Label.new()
	help.text = "Up / Down: more or less GPU load\nEnter: pretend the AI is about to think\n(braces first, then the load spikes)\nF9: hide or show the readout"
	box.add_child(help)
	_status = Label.new()
	box.add_child(_status)
