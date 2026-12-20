## Project Settings for Sharp Enough, shared by the editor plugin (which shows
## them under Project Settings > Sharp Enough) and the runtime (which reads them).
class_name SharpEnoughSettings
extends RefCounted

const PREFIX := "sharp_enough/"

## name, default, type, hint, hint_string, basic (shown without "Advanced")
const DEFS := [
	["general/enabled", true, TYPE_BOOL, PROPERTY_HINT_NONE, "", true],
	["general/upscaler", 0, TYPE_INT, PROPERTY_HINT_ENUM, "Auto,FSR 1,FSR 2,Bilinear,FSR 3 (Godot builds that have it)", true],
	["general/target_fps", 0, TYPE_INT, PROPERTY_HINT_RANGE, "0,360,1,or_greater", true],
	["general/remember_braces", true, TYPE_BOOL, PROPERTY_HINT_NONE, "", false],
	["limits/min_scale", 0.75, TYPE_FLOAT, PROPERTY_HINT_RANGE, "0.25,1.0,0.05", true],
	["limits/brace_min_scale", 0.65, TYPE_FLOAT, PROPERTY_HINT_RANGE, "0.25,1.0,0.05", true],
	["limits/max_scale", 1.0, TYPE_FLOAT, PROPERTY_HINT_RANGE, "0.5,2.0,0.05", true],
	["limits/step", 0.05, TYPE_FLOAT, PROPERTY_HINT_RANGE, "0.01,0.25,0.01", false],
	["limits/max_step_down", 0.15, TYPE_FLOAT, PROPERTY_HINT_RANGE, "0.01,0.5,0.01", false],
	["limits/glide_step", 0.02, TYPE_FLOAT, PROPERTY_HINT_RANGE, "0.005,0.25,0.005", false],
	["tuning/glide_down_interval", 0.06, TYPE_FLOAT, PROPERTY_HINT_RANGE, "0.0,1.0,0.01,suffix:s", false],
	["tuning/glide_up_interval", 0.2, TYPE_FLOAT, PROPERTY_HINT_RANGE, "0.0,2.0,0.01,suffix:s", false],
	["tuning/drop_ratio", 0.95, TYPE_FLOAT, PROPERTY_HINT_RANGE, "0.5,1.5,0.01", false],
	["tuning/raise_ratio", 0.80, TYPE_FLOAT, PROPERTY_HINT_RANGE, "0.3,1.0,0.01", false],
	["tuning/raise_delay", 2.0, TYPE_FLOAT, PROPERTY_HINT_RANGE, "0.0,10.0,0.1,suffix:s", false],
	["tuning/settle_time", 0.35, TYPE_FLOAT, PROPERTY_HINT_RANGE, "0.0,2.0,0.05,suffix:s", false],
	["tuning/window", 30, TYPE_INT, PROPERTY_HINT_RANGE, "10,240,1", false],
	["tuning/percentile", 0.9, TYPE_FLOAT, PROPERTY_HINT_RANGE, "0.5,1.0,0.01", false],
	["tuning/require_gpu_bound", true, TYPE_BOOL, PROPERTY_HINT_NONE, "", false],
	["tuning/learn_fixed_cost", true, TYPE_BOOL, PROPERTY_HINT_NONE, "", false],
	["debug/overlay", false, TYPE_BOOL, PROPERTY_HINT_NONE, "", true],
	["debug/overlay_hotkey", true, TYPE_BOOL, PROPERTY_HINT_NONE, "", false],
	["debug/log_changes", false, TYPE_BOOL, PROPERTY_HINT_NONE, "", false],
]

enum Upscaler { AUTO, FSR1, FSR2, BILINEAR, FSR3 }


static func get_value(key: String) -> Variant:
	for d in DEFS:
		if d[0] == key:
			return ProjectSettings.get_setting(PREFIX + key, d[1])
	push_error("Sharp Enough: unknown setting " + key)
	return null


## Called by the editor plugin so the settings show up and save properly.
static func register() -> void:
	for d in DEFS:
		var path: String = PREFIX + d[0]
		if not ProjectSettings.has_setting(path):
			ProjectSettings.set_setting(path, d[1])
		ProjectSettings.set_initial_value(path, d[1])
		ProjectSettings.add_property_info({
			"name": path, "type": d[2], "hint": d[3], "hint_string": d[4],
		})
		ProjectSettings.set_as_basic(path, d[5])
