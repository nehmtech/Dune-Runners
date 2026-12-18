extends SceneTree
## Headless runner: godot --headless --path game -s tests/run_tests.gd


func _init() -> void:
	var total_checks := 0
	var failed := 0
	var dir := DirAccess.open("res://tests")
	var files: Array[String] = []
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_case.gd":
			files.append(f)
	files.sort()
	for f in files:
		var script: GDScript = load("res://tests/" + f)
		var inst: TestCase = script.new()
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			inst.failures.clear()
			var before := inst.checks
			inst.call(name)
			var n := inst.checks - before
			total_checks += n
			if inst.failures.is_empty():
				print("  PASS  %s::%s (%d checks)" % [f, name, n])
			else:
				failed += 1
				print("  FAIL  %s::%s" % [f, name])
				for msg in inst.failures:
					print("        - " + msg)
	print("RESULT: %d failed, %d checks" % [failed, total_checks])
	quit(1 if failed > 0 else 0)
