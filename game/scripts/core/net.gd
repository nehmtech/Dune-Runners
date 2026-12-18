extends Node
## Autoload "Net": HTTP client for the leaderboard backend. The game is fully playable offline:
## scores are queued in user:// and synced when the backend is reachable.

signal queue_changed
signal daily_loaded(info: Dictionary)
signal replay_loaded(data: Dictionary)
signal boards_loaded(top: Array, around: Dictionary)
const QUEUE_PATH := "user://score_queue.json"
const DEVICE_PATH := "user://device.json"
const CACHE_PATH := "user://daily_cache.json"
const CLIENT_KEY := "dune-runners-client-v1"  # integrity tag key; public by design (see docs)

var device_id := ""
var token := ""
var queue: Array = []
var daily_cache := {}
var online := false
var last_code := 0
var _flushing := false
var _retry_scheduled := false


func _ready() -> void:
	queue = _read(QUEUE_PATH, [])
	daily_cache = _read(CACHE_PATH, {})
	var d: Dictionary = _read(DEVICE_PATH, {})
	device_id = str(d.get("device_id", ""))
	token = str(d.get("token", ""))
	if not queue.is_empty():
		flush.call_deferred()


func _read(path: String, fallback: Variant) -> Variant:
	if not FileAccess.file_exists(path):
		return fallback
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return v if v != null else fallback


func _write(path: String, data: Variant) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


func _req(method: int, path: String, body: Variant = null, auth := false) -> Dictionary:
	var r := HTTPRequest.new()
	r.timeout = 5.0
	add_child(r)
	var headers := PackedStringArray(["Content-Type: application/json"])
	if auth and token != "":
		headers.append("Authorization: Device " + token)
	var err := r.request(
		App.api_base + path, headers, method, "" if body == null else JSON.stringify(body)
	)
	if err != OK:
		r.queue_free()
		online = false
		return {"ok": false, "code": 0, "data": null}
	var res: Array = await r.request_completed
	r.queue_free()
	last_code = int(res[1])
	if res[0] != HTTPRequest.RESULT_SUCCESS:
		online = false
		return {"ok": false, "code": 0, "data": null}
	online = true
	var txt: String = (res[3] as PackedByteArray).get_string_from_utf8()
	return {
		"ok": res[1] >= 200 and res[1] < 300,
		"code": res[1],
		"data": JSON.parse_string(txt) if txt != "" else null
	}


func ensure_registered() -> bool:
	if token != "":
		return true
	var r := await _req(HTTPClient.METHOD_POST, "/api/v1/register/", {})
	if r["ok"] and typeof(r["data"]) == TYPE_DICTIONARY:
		device_id = str(r["data"]["device_id"])
		token = str(r["data"]["token"])
		_write(DEVICE_PATH, {"device_id": device_id, "token": token})
		return true
	return false


## Returns today's challenge {date, seed, modifier, map} or the cached one if still today's, else {}.
func get_daily() -> Dictionary:
	var r := await _req(HTTPClient.METHOD_GET, "/api/v1/daily/")
	if r["ok"] and typeof(r["data"]) == TYPE_DICTIONARY:
		daily_cache = r["data"]
		_write(CACHE_PATH, daily_cache)
		return daily_cache
	if daily_cache.get("date", "") == Time.get_date_string_from_system(true):
		return daily_cache
	return {}


func get_top(date: String, limit := 10) -> Array:
	var r := await _req(
		HTTPClient.METHOD_GET, "/api/v1/leaderboard/?date=%s&limit=%d" % [date, limit]
	)
	return r["data"]["results"] if r["ok"] and typeof(r["data"]) == TYPE_DICTIONARY else []


func get_around(date: String, span := 3) -> Dictionary:
	if not await ensure_registered():
		return {}
	var r := await _req(
		HTTPClient.METHOD_GET,
		"/api/v1/leaderboard/around-me/?date=%s&span=%d" % [date, span],
		null,
		true
	)
	return r["data"] if r["ok"] and typeof(r["data"]) == TYPE_DICTIONARY else {}


## UI entry point: results arrive via signals so a screen freed mid-request never resumes.
func load_daily_screen() -> void:
	flush()
	if daily_cache.get("date", "") == Time.get_date_string_from_system(true):
		daily_loaded.emit(daily_cache)  # instant: cached copy of today's challenge (works offline)
	var info := await get_daily()
	daily_loaded.emit(info)
	if not info.is_empty() and online:
		var top := await get_top(str(info["date"]), 10)
		var around := await get_around(str(info["date"]), 2)
		boards_loaded.emit(top, around)


func load_replay(date: String, rank: int) -> void:
	var r := await _req(HTTPClient.METHOD_GET, "/api/v1/replay/?date=%s&rank=%d" % [date, rank])
	replay_loaded.emit(r["data"] if r["ok"] and typeof(r["data"]) == TYPE_DICTIONARY else {})


func queue_score(result: Dictionary) -> void:
	(
		queue
		. append(
			{
				"date": result["date"],
				"seed": result["seed"],
				"modifier": result["mod"],
				"map": result["map"],
				"score": result["score"],
				"kills": result["kills"],
				"ticks": result["ticks"],
				"level": result["level"],
				"won": result["won"],
				"hp_left": result["hp_left"],
				"replay_hash": result["hash"],
				"replay": result.get("replay", ""),
			}
		)
	)
	_write(QUEUE_PATH, queue)
	queue_changed.emit()
	flush()


func _tag(p: Dictionary) -> String:
	var s := (
		"%s|%s|%d|%d|%d|%d|%d|%s|%s"
		% [
			device_id,
			p["date"],
			p["seed"],
			p["score"],
			p["kills"],
			p["ticks"],
			p["level"],
			p["replay_hash"],
			CLIENT_KEY
		]
	)
	return s.sha256_text()


## Sends queued scores. Permanent rejections (4xx) are dropped; network/5xx errors keep the entry.
func flush() -> void:
	if _flushing or queue.is_empty():
		return
	_flushing = true
	if await ensure_registered():
		while not queue.is_empty():
			var p: Dictionary = queue[0].duplicate()
			p["tag"] = _tag(p)
			var r := await _req(HTTPClient.METHOD_POST, "/api/v1/scores/", p, true)
			if (
				r["ok"]
				or (r["code"] >= 400 and r["code"] < 500 and r["code"] != 401 and r["code"] != 429)
			):
				queue.pop_front()
				_write(QUEUE_PATH, queue)
				queue_changed.emit()
			elif r["code"] == 401:
				token = ""
				device_id = ""
				_write(DEVICE_PATH, {})
				break
			else:
				break
	_flushing = false
	if not queue.is_empty() and not _retry_scheduled:
		_retry_scheduled = true
		get_tree().create_timer(30.0).timeout.connect(_retry_flush)


func _retry_flush() -> void:
	_retry_scheduled = false
	flush()
