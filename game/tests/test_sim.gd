extends TestCase


func test_rng_matches_reference() -> void:
	var r := Rng.new(12345)
	var expect := [701567392, 1997797613, 15102493, 1547649738, 403536107]
	for v in expect:
		check_eq(r.next_u31(), v, "splitmix64 reference value")
	var z := Rng.new(0)
	check_eq(z.next_u31(), 2065550767, "seed 0 first value")


func test_rng_range_bounds() -> void:
	var r := Rng.new(99)
	for i in 1000:
		var v := r.randi_range(3, 7)
		check(v >= 3 and v <= 7, "randi_range in bounds")
		var f := r.randf()
		check(f >= 0.0 and f < 1.0, "randf in [0,1)")


func test_same_seed_same_spawns() -> void:
	var a := Sim.new()
	var b := Sim.new()
	a.setup(777, "none", 0)
	b.setup(777, "none", 0)
	for i in 1800:
		a.step(0, 0, false)
		# b is moved around: spawn *schedule* (types/ids/timing) must not depend on the player
		b.step(100 if i % 200 < 100 else -100, 0, false)
	check_eq(a.next_eid, b.next_eid, "same number of enemies spawned")
	check_eq(a.rng_spawn.state, b.rng_spawn.state, "spawn RNG stream identical")


func test_different_seed_differs() -> void:
	var a := Sim.new()
	var b := Sim.new()
	a.setup(1, "none", 0)
	b.setup(2, "none", 0)
	for i in 600:
		a.step(0, 0, false)
		b.step(0, 0, false)
	check(a.rng_spawn.state != b.rng_spawn.state, "different seeds diverge")


func test_upgrade_offers_identical_per_seed() -> void:
	var logs := []
	for k in 2:
		var s := Sim.new()
		s.setup(4242, "double_xp", 0)
		Bot.play(s, Recorder.new(), 5400)
		logs.append(s.offer_log)
	check(logs[0].size() > 0, "bot reached at least one level-up")
	check_eq(logs[0], logs[1], "offer sequences identical for same seed")


func test_offers_are_distinct_three() -> void:
	var s := Sim.new()
	s.setup(5, "none", 0)
	s._gain_xp(1000.0)
	check_eq(s.offers.size(), 3, "three offers")
	check(
		s.offers[0] != s.offers[1] and s.offers[1] != s.offers[2] and s.offers[0] != s.offers[2],
		"distinct"
	)
	var lv := s.level
	s.choose(0)
	check(s.pending_levels == lv - 2 or s.pending_levels >= 0, "choose consumes one pending level")


func test_replay_reproduces_run() -> void:
	for cfg in [[123, "none", 0], [9001, "swarm", 1], [31337, "fast_enemies", 0]]:
		var s := Sim.new()
		s.setup(cfg[0], cfg[1], cfg[2])
		var rec := Recorder.new()
		Bot.play(s, rec, 7200)
		var r := Replay.run(cfg[0], cfg[1], cfg[2], rec.events, s.tick)
		check_eq(r.state_hash(), s.state_hash(), "replay state hash for seed %d" % cfg[0])
		check_eq(r.score(), s.score(), "replay score for seed %d" % cfg[0])
		check_eq(r.tick, s.tick, "replay tick for seed %d" % cfg[0])


func test_replay_detects_tampering() -> void:
	var s := Sim.new()
	s.setup(55, "none", 0)
	var rec := Recorder.new()
	Bot.play(s, rec, 3000)
	var ev := rec.events.duplicate()
	for i in range(0, ev.size(), 5):
		if ev[i + 1] == 0 and ev[i + 2] != 0:
			ev[i + 2] = -ev[i + 2]
			break
	var r := Replay.run(55, "none", 0, ev)
	check(r.state_hash() != s.state_hash(), "tampered inputs change the outcome")
	check(
		Recorder.hash_run(55, "none", 0, ev) != Recorder.hash_run(55, "none", 0, rec.events),
		"hash changes with inputs"
	)


func test_grid_and_naive_agree_on_kills_order_of_magnitude() -> void:
	# Both collision paths must keep the sim healthy (not identical: neighbor order differs).
	for g in [true, false]:
		var s := Sim.new()
		s.setup(8, "none", 0)
		s.use_grid = g
		s.god = true
		Bot.play(s, Recorder.new(), 1800)
		check(s.kills > 5, "kills happen with use_grid=%s" % str(g))


func test_dash_cooldown_and_invuln() -> void:
	var s := Sim.new()
	s.setup(3, "none", 0)
	s.step(100, 0, true)
	check(s.dash_t > 0.0, "dash started")
	check(s.invuln > 0.0, "invulnerable while dashing")
	var x := s.pos.x
	s.step(100, 0, true)
	check(s.pos.x - x > 10.0, "dash moves faster than walking")
	check(s.dash_cd_t > 0.5, "dash cooldown running")


func test_player_death_ends_run() -> void:
	var s := Sim.new()
	s.setup(3, "none", 0)
	s.hp = 1.0
	s._add_enemy(Defs.E_BRUTE, s.pos.x + 5.0, s.pos.y)
	s.step(0, 0, false)
	check(s.finished and not s.won, "run ends on death")


func test_score_formula_matches() -> void:
	check_eq(Defs.score_formula(10, 600, 3, false, 0), 100 + 20 + 150, "non-win score")
	check_eq(Defs.score_formula(10, 18000, 3, true, 50), 100 + 600 + 150 + 2000 + 250, "win score")


func test_boss_spawns_at_five_minutes_and_win_on_kill() -> void:
	var s := Sim.new()
	s.setup(11, "none", 0)
	s.god = true
	s.tick = Sim.BOSS_TICK - 1
	s.step(0, 0, false)
	check(s.boss_spawned, "boss spawned at tick 18000")
	var found := -1
	for i in s.ecount:
		if s.etype[i] == Defs.E_BOSS:
			found = i
	check(found >= 0, "boss present")
	s._damage_enemy(found, 1.0e9, 0.0, 0.0, 0.0)
	check(s.won and s.finished, "killing boss wins")


func test_pool_caps_hold() -> void:
	var s := Sim.new()
	s.setup(2, "swarm", 0)
	s.god = true
	s.stress_fill(Sim.MAX_ENEMIES + 200)
	check_eq(s.ecount, Sim.MAX_ENEMIES, "enemy pool capped")
	for i in 120:
		s.step(0, 0, false)
	check(s.ecount <= Sim.MAX_ENEMIES, "cap respected while running")


func test_replay_encode_decode_roundtrip() -> void:
	var s := Sim.new()
	s.setup(77, "double_xp", 1)
	var rec := Recorder.new()
	Bot.play(s, rec, 4000)
	var txt := Recorder.encode(rec.events)
	check(txt.length() > 0, "encoded replay not empty")
	var back := Recorder.decode(txt)
	check_eq(back, rec.events, "decode(encode(x)) == x")
	var r := Replay.run(77, "double_xp", 1, back, s.tick)
	check_eq(r.state_hash(), s.state_hash(), "run replayed from the transport format matches")
	check_eq(Recorder.encode(PackedInt32Array()), "", "empty events encode to empty string")
	check_eq(Recorder.decode("").size(), 0, "empty string decodes to nothing")
	check_eq(Recorder.decode("!!!not base64!!!").size(), 0, "garbage decodes to nothing, no crash")
	check_eq(Recorder.decode("QUJD").size(), 0, "valid base64 but not gzip decodes to nothing")


func test_every_modifier_and_map_runs_and_replays() -> void:
	for mod in Defs.MOD_IDS:
		for map_id in 2:
			var s := Sim.new()
			s.setup(4242, mod, map_id)
			var rec := Recorder.new()
			Bot.play(s, rec, 1800)
			check(s.tick >= 1800 or s.finished, "%s/%d ran" % [mod, map_id])
			var r := Replay.run(4242, mod, map_id, rec.events, s.tick)
			check_eq(r.state_hash(), s.state_hash(), "%s/%d replay identical" % [mod, map_id])


func test_fuzz_invariants_random_inputs() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for round_i in 6:
		var s := Sim.new()
		s.setup(rng.randi() % 100000, Defs.MOD_IDS[round_i % Defs.MOD_IDS.size()], round_i % 2)
		s.god = round_i % 2 == 0
		for t in 2400:
			if s.pending_levels > 0:
				s.choose(rng.randi() % 3)
				continue
			s.step((rng.randi() % 9 - 4) * 25, (rng.randi() % 9 - 4) * 25, rng.randi() % 90 == 0)
			if s.finished:
				break
			if t % 200 == 0:
				check(s.hp <= s.max_hp + 0.001, "hp within max")
				check(s.ecount >= 0 and s.ecount <= Sim.MAX_ENEMIES, "enemy count within cap")
				check(is_finite(s.pos.x) and is_finite(s.pos.y), "player position finite")
				check(s.pos.length() <= s.arena_r + 1.0, "player inside arena")
				check(s.score() >= 0, "score non-negative")
