extends SceneTree
## Realistic full-run benchmark: a god-mode kiting bot plays a whole 5:00 run (seed 4242).
## Prints enemy count and mean sim ms/tick per 30-second window.


func _init() -> void:
	var s := Sim.new()
	s.setup(4242, "none", 0)
	s.god = true
	var rec := Recorder.new()
	print("window_s,enemies_end,mean_ms,max_ms,level,kills")
	var t_acc := 0.0
	var t_max := 0.0
	while s.tick < 18000 and not s.finished:
		var t0 := Time.get_ticks_usec()
		Bot.play(s, rec, s.tick + 1)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		s.events.clear()
		t_acc += ms
		t_max = maxf(t_max, ms)
		if s.tick % 1800 == 0:
			print(
				(
					"%d,%d,%.3f,%.3f,%d,%d"
					% [s.tick / 60, s.ecount, t_acc / 1800.0, t_max, s.level, s.kills]
				)
			)
			t_acc = 0.0
			t_max = 0.0
	quit(0)
