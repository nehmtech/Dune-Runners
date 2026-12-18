extends Node
## Autoload "App": settings, profile (local high scores/unlocks), scene transitions, palette, safe area.

signal settings_changed

const SAVE_PATH := "user://profile.json"
const DEFAULT_API := "http://127.0.0.1:8000"

var settings := {
	"master": 0.8,
	"music": 0.55,
	"sfx": 0.8,
	"left_handed": false,
	"shake": true,
	"haptics": true,
	"colorblind": false,
	"touch_always": false,
}
var profile := {
	"best": {},
	"best_daily": {},
	"runs": 0,
	"kills": 0,
	"best_level": 0,
	"tutorial_done": false,
	"wins": 0,
	"streak": 0,
	"streak_date": "",
	"last_run": {},
}
## Parameters handed to the run scene.
var run_params := {"mode": "free", "seed": 1, "mod": "none", "map": 0, "date": ""}
var bot_mode := false
var smoke := false
var _smoke_steps := ["res://scenes/settings.tscn", "res://scenes/daily.tscn"]
var api_base := DEFAULT_API
var _fade: ColorRect
var stress := 0
var api_override := ""
var demo_levelup := false
var demo_die := false
var perf_secs := 0.0
var _shot_path := ""
var _shot_after := 5.0
var _ff := 0
var _shot_t := 0.0
var _changing := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input_map()
	_load()
	var args := OS.get_cmdline_user_args()
	smoke = "--smoke" in args
	bot_mode = "--bot" in args
	for a in args:
		if a.begins_with("--shot="):
			_shot_path = a.substr(7)
		elif a.begins_with("--shot-after="):
			_shot_after = float(a.substr(13))
		elif a.begins_with("--api="):
			api_override = a.substr(6)
		elif a == "--levelup":
			demo_levelup = true
		elif a == "--die":
			demo_die = true
		elif a == "--touch":
			settings["touch_always"] = true
		elif a.begins_with("--stress="):
			stress = int(a.substr(9))
		elif a.begins_with("--perf="):
			perf_secs = float(a.substr(7))
		elif a.begins_with("--fast-forward="):
			_ff = int(a.substr(15))
	if smoke:
		profile["tutorial_done"] = false
	api_base = str(ProjectSettings.get_setting("dune/api_base", DEFAULT_API))
	if api_override != "":
		api_base = api_override
	if OS.has_feature("web"):
		var js: Variant = JavaScriptBridge.eval("window.DUNE_API_BASE || ''")
		if typeof(js) == TYPE_STRING and js != "":
			api_base = js
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color("#1d1b3a")
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.modulate.a = 0.0
	layer.add_child(_fade)


func _setup_input_map() -> void:
	var map := {
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP],
		"move_down": [KEY_S, KEY_DOWN],
		"dash": [KEY_SPACE, KEY_SHIFT],
		"pause": [KEY_ESCAPE, KEY_P],
	}
	for action: String in map:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		for k: int in map[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k as Key
			InputMap.action_add_event(action, ev)
	var axes := {
		"move_left": [JOY_AXIS_LEFT_X, -1.0],
		"move_right": [JOY_AXIS_LEFT_X, 1.0],
		"move_up": [JOY_AXIS_LEFT_Y, -1.0],
		"move_down": [JOY_AXIS_LEFT_Y, 1.0]
	}
	for action: String in axes:
		var jm := InputEventJoypadMotion.new()
		jm.axis = axes[action][0] as JoyAxis
		jm.axis_value = axes[action][1]
		InputMap.action_add_event(action, jm)
	var btns := {
		"move_up": JOY_BUTTON_DPAD_UP,
		"move_down": JOY_BUTTON_DPAD_DOWN,
		"move_left": JOY_BUTTON_DPAD_LEFT,
		"move_right": JOY_BUTTON_DPAD_RIGHT,
		"dash": JOY_BUTTON_A,
		"pause": JOY_BUTTON_START
	}
	for action: String in btns:
		var jb := InputEventJoypadButton.new()
		jb.button_index = btns[action] as JoyButton
		InputMap.action_add_event(action, jb)


# ------------------------------------------------------------------ save/load
func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var d: Variant = JSON.parse_string(f.get_as_text())
	if typeof(d) == TYPE_DICTIONARY:
		for k: String in d.get("settings", {}):
			settings[k] = d["settings"][k]
		for k: String in d.get("profile", {}):
			profile[k] = d["profile"][k]


func save() -> void:
	if smoke or _shot_path != "":
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"settings": settings, "profile": profile}))


func set_setting(key: String, value: Variant) -> void:
	settings[key] = value
	save()
	settings_changed.emit()


func palette() -> Dictionary:
	return Defs.PALETTE_CB if settings["colorblind"] else Defs.PALETTE


# ------------------------------------------------------------------ profile
func canyon_unlocked() -> bool:
	return int(profile["best_level"]) >= 6 or int(profile["wins"]) > 0


## Returns {"new_best": bool}. key = "free_<map>" or daily date.
func record_run(result: Dictionary) -> Dictionary:
	profile["runs"] = int(profile["runs"]) + 1
	profile["kills"] = int(profile["kills"]) + int(result["kills"])
	profile["best_level"] = maxi(int(profile["best_level"]), int(result["level"]))
	if result["won"]:
		profile["wins"] = int(profile["wins"]) + 1
	profile["last_run"] = {
		"seed": result["seed"],
		"mod": result["mod"],
		"map": result["map"],
		"mode": result["mode"],
		"date": result["date"],
		"score": result["score"],
		"replay": result.get("replay", ""),
	}
	var streak_up := false
	if result["mode"] == "daily" and str(result["date"]) != "":
		streak_up = _update_streak(str(result["date"]))
	var table: Dictionary = profile["best_daily"] if result["mode"] == "daily" else profile["best"]
	var key: String = str(result["date"]) if result["mode"] == "daily" else str(result["map"])
	var prev := int(table.get(key, 0))
	var nb: bool = int(result["score"]) > prev
	if nb:
		table[key] = int(result["score"])
	save()
	return {"new_best": nb, "prev": prev, "streak": int(profile["streak"]), "streak_up": streak_up}


func _update_streak(date: String) -> bool:
	var last := str(profile["streak_date"])
	if date == last:
		return false
	var d: float = Time.get_unix_time_from_datetime_string(date)
	var l: float = Time.get_unix_time_from_datetime_string(last) if last != "" else -1.0
	if l >= 0.0 and absf(d - l - 86400.0) < 1.0:
		profile["streak"] = int(profile["streak"]) + 1
	else:
		profile["streak"] = 1
	profile["streak_date"] = date
	return true


func has_last_replay() -> bool:
	var lr: Dictionary = profile["last_run"]
	return lr.has("replay") and str(lr["replay"]) != ""


func start_replay(seed_value: int, mod: String, map: int, replay_b64: String) -> void:
	run_params = {
		"mode": "replay",
		"seed": seed_value,
		"mod": mod,
		"map": map,
		"date": "",
		"replay": replay_b64
	}
	change_scene("res://scenes/run.tscn")


func vibrate(ms: int) -> void:
	if settings["haptics"] and (OS.has_feature("mobile")):
		Input.vibrate_handheld(ms)


# ------------------------------------------------------------------ layout
func is_touch_ui() -> bool:
	return (
		settings["touch_always"]
		or DisplayServer.is_touchscreen_available()
		or OS.has_feature("mobile")
	)


## Safe-area insets in viewport units (left, top, right, bottom). Zero on desktop.
func safe_margins() -> Dictionary:
	var m := {"left": 16.0, "top": 12.0, "right": 16.0, "bottom": 12.0}
	if not (OS.has_feature("mobile") or OS.has_feature("web")):
		return m
	var win := Vector2(DisplayServer.window_get_size())
	var vp := get_viewport().get_visible_rect().size
	if win.x <= 0.0 or win.y <= 0.0:
		return m
	var s := vp / win
	var sa := DisplayServer.get_display_safe_area()
	var scr := DisplayServer.screen_get_size()
	if sa.size.x <= 0 or scr.x <= 0:
		return m
	# safe area is in screen pixels; assume the window fills the screen on mobile
	m["left"] += float(sa.position.x) * s.x
	m["top"] += float(sa.position.y) * s.y
	m["right"] += float(scr.x - sa.end.x) * s.x
	m["bottom"] += float(scr.y - sa.end.y) * s.y
	return m


# ------------------------------------------------------------------ scenes
func change_scene(path: String) -> void:
	if _changing:
		return
	_changing = true
	var tw := create_tween()
	tw.tween_property(_fade, "modulate:a", 1.0, 0.18)
	await tw.finished
	get_tree().paused = false
	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	var tw2 := create_tween()
	tw2.tween_property(_fade, "modulate:a", 0.0, 0.22)
	await tw2.finished
	_changing = false


func start_run(mode: String, seed_value: int, mod: String, map: int, date: String = "") -> void:
	run_params = {"mode": mode, "seed": seed_value, "mod": mod, "map": map, "date": date}
	change_scene("res://scenes/run.tscn")


## Smoke test driver: menu -> settings -> daily (offline) -> bot-driven run.
func smoke_advance() -> void:
	await get_tree().create_timer(0.6).timeout
	if _smoke_steps.is_empty():
		bot_mode = true
		start_run("free", 4242, "none", 0)
	else:
		change_scene(_smoke_steps.pop_front())


## Dev/CI tooling: `-- --shot=out.png --shot-after=6` saves a screenshot and quits.
func _process(delta: float) -> void:
	if _shot_path == "":
		return
	_shot_t += delta
	if (
		_ff > 0
		and get_tree().current_scene
		and get_tree().current_scene.has_method("debug_advance")
	):
		get_tree().current_scene.debug_advance(_ff)
		_ff = 0
	if _shot_t >= _shot_after:
		get_viewport().get_texture().get_image().save_png(_shot_path)
		print("SHOT_SAVED ", _shot_path)
		get_tree().quit()
