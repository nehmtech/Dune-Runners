class_name Replay
extends RefCounted
## Re-simulates a recorded run headlessly and returns the finished Sim.


static func run(
	seed_value: int,
	mod_id: String,
	map_id: int,
	ev: PackedInt32Array,
	max_ticks: int = Sim.MAX_TICK + 10
) -> Sim:
	var s := Sim.new()
	s.setup(seed_value, mod_id, map_id)
	var i := 0
	var n := ev.size() / 5
	var mx := 0
	var my := 0
	var dash := false
	while not s.finished and s.tick < max_ticks:
		while i < n and ev[i * 5] <= s.tick:
			var kind := ev[i * 5 + 1]
			if kind == 0:
				mx = ev[i * 5 + 2]
				my = ev[i * 5 + 3]
				dash = ev[i * 5 + 4] == 1
			else:
				s.choose(ev[i * 5 + 2])
			i += 1
		if s.pending_levels > 0:
			break  # recording ended while waiting for a choice
		s.step(mx, my, dash)
	return s
