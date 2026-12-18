class_name BotInput
extends InputSource
## Scripted input for the headless smoke test: kites away from enemies and dashes now and then.

var sim: Sim


func get_move() -> Vector2:
	var mv := Vector2.from_angle(sim.tick * 0.02)
	var best := 1.0e12
	for i in sim.ecount:
		var d := Vector2(sim.epx[i] - sim.pos.x, sim.epy[i] - sim.pos.y)
		var l := d.length_squared()
		if l < best:
			best = l
			if l < 300.0 * 300.0:
				mv = -d.normalized()
	mv += -sim.pos.normalized() * clampf(sim.pos.length() / sim.arena_r - 0.6, 0.0, 2.0) * 2.0
	return mv.limit_length(1.0)


func consume_dash() -> bool:
	return sim.tick % 120 == 0
