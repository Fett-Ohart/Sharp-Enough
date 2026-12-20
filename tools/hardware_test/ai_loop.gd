## Keeps the real AI dungeon master loaded for the whole hardware test, so the
## model loads once (like in a real game) instead of once per phase.
## Started by hardware_test.gd inside the ai-dm-test folder:
##   godot --headless --path <ai-dm-test> -s <this file> -- --control=<dir>
## Control files in <dir>: ai_ready (we write it after warm-up), ai_think
## (while it exists, play turns back to back), ai_quit (exit).
extends SceneTree

const LINES := [
	"I buy Old Fen an ale and ask what he knows about the thumping.",
	"I hand the ale to Fen.",
	"I look around the tavern for anyone acting strangely.",
	"I ask the barkeep about rooms for the night.",
]

var _dir := ""
var _model := "res://models/dm-model.gguf"


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--control="):
			_dir = a.trim_prefix("--control=")
		elif a.begins_with("--model="):
			_model = a.trim_prefix("--model=")
	_run.call_deferred()


func _has(name: String) -> bool:
	return FileAccess.file_exists(_dir.path_join(name))


func _run() -> void:
	var game_state = load("res://scripts/game_state.gd").new()
	var resolver = load("res://scripts/resolver.gd").new(game_state, load("res://scripts/rules.gd").new(1))
	var team = load("res://scripts/dm_team.gd").new()
	root.add_child(team)
	team.setup(game_state, _model)
	await team.warm_up()
	FileAccess.open(_dir.path_join("ai_ready"), FileAccess.WRITE).store_string("ready")
	print("AI ready")
	var i := 0
	while not _has("ai_quit"):
		if _has("ai_think"):
			var line: String = LINES[i % LINES.size()]
			i += 1
			var move = await team.interpret(line)
			var out = resolver.resolve(move, line)
			var text: String = await team.narrate(line, out)
			game_state.story.append(text)
			print("AI turn %d done" % i)
		else:
			await create_timer(0.1).timeout
	quit()
