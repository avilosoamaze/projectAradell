extends SceneTree

## Headless check: godot --headless --path . -s res://scripts/sim/self_test.gd


func _init() -> void:
	var rules = load("res://scripts/sim/rules.gd").new()
	var errors: PackedStringArray = rules.run_tests()
	if errors.is_empty():
		print("SELF_TEST_OK")
		quit(0)
	else:
		for line in errors:
			push_error(line)
		print("SELF_TEST_FAIL ", errors.size())
		quit(1)
