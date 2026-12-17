extends SceneTree

## Headless check: godot --headless --path . -s res://scripts/sim/self_test.gd


func _init() -> void:
	var rules = load("res://scripts/sim/rules.gd").new()
	var errors: PackedStringArray = rules.run_tests()
	var field = load("res://scripts/game.gd").new()
	var regen := str(field.test_walk_regen())
	var save := str(field.test_save_roundtrip())
	field.free()
	if regen != "":
		errors.append("walk regen: %s" % regen)
	if save != "":
		errors.append("save: %s" % save)
	if errors.is_empty():
		print("SELF_TEST_OK")
		quit(0)
	else:
		for line in errors:
			push_error(line)
		print("SELF_TEST_FAIL ", errors.size())
		quit(1)
