@tool
extends EditorPlugin

const AUTOLOAD := "SharpEnough"
const Settings := preload("res://addons/sharp_enough/settings.gd")


func _enable_plugin() -> void:
	add_autoload_singleton(AUTOLOAD, "res://addons/sharp_enough/sharp_enough.gd")


func _disable_plugin() -> void:
	remove_autoload_singleton(AUTOLOAD)


func _enter_tree() -> void:
	Settings.register()
