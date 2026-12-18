extends SceneTree
## End-to-end test against a running backend (see tools/e2e.sh):
##   godot --headless --path game -s tests/net_e2e.gd -- --api=http://127.0.0.1:8765
## Not part of tools/test.sh (needs a server); see tools/e2e.sh.

var _fail := 0


func _initialize() -> void:
	_run()


func _check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		_fail += 1


func _play_to_death(seed_value: int, mod: String, map: int) -> Dictionary:
	var s := Sim.new()
	s.setup(seed_value, mod, map)
	var rec := Recorder.new()
	while not s.finished:
		if s.pending_levels > 0:
			rec.record_choice(s.tick, 0)
			s.choose(0)
			continue
		rec.record_input(s.tick, 0, 0, false)  # stands still and gets overrun
		s.step(0, 0, false)
	return {
		"mode": "daily",
		"date": "",
		"seed": seed_value,
		"mod": mod,
		"map": map,
		"score": s.score(),
		"kills": s.kills,
		"ticks": s.tick,
		"level": s.level,
		"won": s.won,
		"hp_left": s.hp_left(),
		"hash": Recorder.hash_run(seed_value, mod, map, rec.events),
		"replay": Recorder.encode(rec.events),
	}


func _wipe() -> void:
	for f in ["device.json", "score_queue.json", "daily_cache.json"]:
		DirAccess.remove_absolute("user://" + f)


func _run() -> void:
	_wipe()
	var net: Node = root.get_node("Net")
	var app: Node = root.get_node("App")
	await process_frame
	print("api_base = ", app.api_base)
	var info: Dictionary = await net.get_daily()
	_check(not info.is_empty() and info.has("seed"), "daily challenge fetched: %s" % str(info))
	if info.is_empty():
		quit(1)
		return
	var res := _play_to_death(int(info["seed"]), str(info["modifier"]), int(info["map"]))
	res["date"] = info["date"]
	print(
		(
			"  run: score=%d ticks=%d kills=%d level=%d"
			% [res["score"], res["ticks"], res["kills"], res["level"]]
		)
	)
	net.queue_score(res)
	for i in 50:
		await create_timer(0.1).timeout
		if net.queue.is_empty():
			break
	_check(net.queue.is_empty(), "score accepted by server and queue drained")
	var top: Array = await net.get_top(str(info["date"]), 10)
	_check(top.size() >= 1 and top[0]["score"] == res["score"], "leaderboard shows the score")
	var around: Dictionary = await net.get_around(str(info["date"]), 2)
	_check(
		around.get("rank", null) != null, "around-me returns a rank: %s" % str(around.get("rank"))
	)

	# Replay served by the server must decode and re-simulate to exactly the submitted score.
	net.load_replay(str(info["date"]), 1)
	var data: Dictionary = await net.replay_loaded
	_check(data.has("replay") and str(data["replay"]) != "", "replay endpoint returns a replay")
	if data.has("replay"):
		var ev := Recorder.decode(str(data["replay"]))
		var rs := Replay.run(int(data["seed"]), str(data["modifier"]), int(data["map"]), ev)
		_check(
			rs.score() == res["score"],
			"server replay re-simulates to the same score (%d)" % rs.score()
		)

	# Offline queue: unreachable server keeps the score queued, then it syncs when reachable again.
	var good: String = app.api_base
	app.api_base = "http://127.0.0.1:1"
	var res2 := res.duplicate()
	res2["kills"] = int(res["kills"]) + 20
	res2["score"] = int(res["score"]) + 200
	net.queue_score(res2)
	await create_timer(7.0).timeout  # dead port: request times out after ~5 s
	_check(net.queue.size() == 1, "offline: score stays queued")
	app.api_base = good
	net.flush()
	for i in 200:  # the offline attempt on a dead port can take up to the 8 s request timeout
		await create_timer(0.1).timeout
		if net.queue.is_empty():
			break
	# res2 has a different score than the stats imply -> server rejects permanently (422) and drops it
	_check(
		net.queue.is_empty(),
		"online again: queue flushed (invalid entry dropped, not retried forever)"
	)
	_wipe()
	print("E2E_%s" % ("OK" if _fail == 0 else "FAILED"))
	quit(1 if _fail > 0 else 0)
