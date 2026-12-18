class_name TestCase
extends RefCounted
## Minimal assertion base class used by tests/run_tests.gd.

var failures: Array[String] = []
var checks := 0


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures.append(msg)


func check_eq(a: Variant, b: Variant, msg: String) -> void:
	checks += 1
	if a != b:
		failures.append("%s (got %s, expected %s)" % [msg, str(a), str(b)])
