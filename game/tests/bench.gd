extends SceneTree
## Sim benchmark: godot --headless --path game -s tests/bench.gd [-- N ticks]
## Prints mean/p95/max ms per sim tick for naive O(n^2) vs spatial-grid collision.


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var ticks := 300
	var reps := 5
	var prof := false
	for a in args:
		if a == "prof":
			prof = true
	var sizes: Array[int] = [250, 500, 1000]
	if args.size() > 0 and args[0].is_valid_int():
		sizes = [int(args[0])]
	var cfgs := [
		["naive", false, 64.0, false],
		["grid64", true, 64.0, false],
		["grid48", true, 48.0, false],
		["grid48+stagger", true, 48.0, true]
	]
	if "nonaive" in args:
		cfgs = cfgs.slice(2)
	print("N,mode,mean_ms,p95_ms,max_ms,ticks")
	for n in sizes:
		for cfg in cfgs:
			var grid: bool = cfg[1]
			var runs: Array[float] = []
			var p95s: Array[float] = []
			var maxes: Array[float] = []
			for rep in reps:
				var r := _run(n, cfg, ticks)
				runs.append(r[0])
				p95s.append(r[1])
				maxes.append(r[2])
			runs.sort()
			p95s.sort()
			maxes.sort()
			print(
				(
					"%d,%s,%.3f,%.3f,%.3f,%d,min=%.3f"
					% [
						n,
						cfg[0],
						runs[runs.size() / 2],
						p95s[p95s.size() / 2],
						maxes[maxes.size() / 2],
						ticks,
						runs[0]
					]
				)
			)
		continue
		for _unused in 1:
			var s := Sim.new()
			s.cell = cfg[2]
			s.stagger = cfg[3]
			s.setup(1, "none", 0)
			s.use_grid = grid
			s.god = true
			s.profile = prof
			s.stress_fill(n)
			var times := PackedFloat64Array()
			for t in ticks:
				var t0 := Time.get_ticks_usec()
				s.step(60, 40, false)
				times.append((Time.get_ticks_usec() - t0) / 1000.0)
				s.events.clear()
			var sorted := times.duplicate()
			sorted.sort()
			var mean := 0.0
			for v in times:
				mean += v
			mean /= times.size()
			if prof:
				var parts := []
				for k in s.prof:
					parts.append("%s=%.2f" % [k, s.prof[k] / ticks])
				print("  phases(ms/tick): " + ", ".join(parts))
			print(
				(
					"%d,%s,%.3f,%.3f,%.3f,%d"
					% [
						n,
						cfg[0],
						mean,
						sorted[int(sorted.size() * 0.95)],
						sorted[sorted.size() - 1],
						ticks
					]
				)
			)
	quit(0)


func _run(n: int, cfg: Array, ticks: int) -> Array[float]:
	var s := Sim.new()
	s.cell = cfg[2]
	s.stagger = cfg[3]
	s.setup(1, "none", 0)
	s.use_grid = cfg[1]
	s.god = true
	s.stress_fill(n)
	var times := PackedFloat64Array()
	for t in ticks:
		var t0 := Time.get_ticks_usec()
		s.step(60, 40, false)
		times.append((Time.get_ticks_usec() - t0) / 1000.0)
		s.events.clear()
	var sorted := times.duplicate()
	sorted.sort()
	var mean := 0.0
	for v in times:
		mean += v
	mean /= times.size()
	return [mean, sorted[int(sorted.size() * 0.95)], sorted[sorted.size() - 1]]
