extends SceneTree
## Runs every test_* function in tests/test_*.gd and exits with the number of failures.
##   godot --headless --path . --script res://tests/run_tests.gd

var failures := 0
var current := ""


func _init() -> void:
	var passed := 0
	for file in DirAccess.get_files_at("res://tests"):
		if not (file.begins_with("test_") and file.ends_with(".gd")):
			continue
		var script: GDScript = load("res://tests/" + file)
		for method in script.get_script_method_list():
			var name: String = method.name
			if not name.begins_with("test_"):
				continue
			var suite: Object = script.new()
			suite.set("runner", self)
			current = file + " " + name
			var before := failures
			suite.call(name)
			if failures == before:
				passed += 1
				print("  ok    ", current)
	print("%d passed, %d failed" % [passed, failures])
	quit(failures)


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("FAIL  %s: %s" % [current, message])
		print("  FAIL  ", current, ": ", message)
