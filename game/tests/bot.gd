class_name Bot
extends RefCounted
## Deterministic test bot: kites away from the nearest enemy, dashes periodically, picks offer 0.


static func play(s: Sim, rec: Recorder, ticks: int) -> void:
	while not s.finished and s.tick < ticks:
		if s.pending_levels > 0:
			var idx := s.tick % 3
			rec.record_choice(s.tick, idx)
			s.choose(idx)
			continue
		var mv := Vector2.ZERO
		var best := 1.0e12
		for i in s.ecount:
			var d := Vector2(s.epx[i] - s.pos.x, s.epy[i] - s.pos.y)
			var l := d.length_squared()
			if l < best:
				best = l
				mv = -d.normalized()
		if best > 360.0 * 360.0:
			mv = Vector2.from_angle(s.tick * 0.01)
		mv += -s.pos.normalized() * clampf(s.pos.length() / s.arena_r - 0.6, 0.0, 2.0) * 2.0
		var mx := int(round(clampf(mv.x, -1.0, 1.0) * 4.0)) * 25
		var my := int(round(clampf(mv.y, -1.0, 1.0) * 4.0)) * 25
		var dash := s.tick % 150 == 0 and best < 200.0 * 200.0
		rec.record_input(s.tick, mx, my, dash)
		s.step(mx, my, dash)
