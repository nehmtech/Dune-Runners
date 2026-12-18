extends Control
## Daily challenge: today's seed/modifier from the server (cached for offline play) + leaderboards.

var _info := {}
var _status: Label
var _play: Button
var _details: Label
var _board: VBoxContainer
var _watch: Button


func _ready() -> void:
	theme = UI.make_theme()
	add_child(UI.Backdrop.new())
	var pal := App.palette()
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(c)
	var pnl := UI.panel(Color(pal["ui_bg"], 0.93))
	c.add_child(pnl)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 40)
	pnl.add_child(row)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 12)
	left.custom_minimum_size = Vector2(400, 0)
	row.add_child(left)
	left.add_child(UI.label("DAILY CHALLENGE", 40, pal["accent"]))
	_details = UI.label("Contacting server...", 26, pal["ui_text"])
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_details)
	_status = UI.label("", 20, pal["ui_text"])
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_status)
	_play = UI.button("Play today's run")
	_play.disabled = true
	_play.pressed.connect(_start)
	left.add_child(_play)
	_watch = UI.button("Watch #1 replay")
	_watch.disabled = true
	_watch.pressed.connect(
		func() -> void:
			_watch.text = "Loading replay..."
			Net.load_replay(str(_info["date"]), 1)
	)
	left.add_child(_watch)
	Net.replay_loaded.connect(_on_replay)
	var refresh := UI.button("Refresh")
	refresh.pressed.connect(_load)
	left.add_child(refresh)
	var back := UI.button("Back")
	back.pressed.connect(func() -> void: App.change_scene("res://scenes/menu.tscn"))
	left.add_child(back)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(420, 0)
	row.add_child(right)
	right.add_child(UI.label("LEADERBOARD", 32, pal["ui_text"]))
	_board = VBoxContainer.new()
	right.add_child(_board)
	back.grab_focus()
	Net.daily_loaded.connect(_on_daily)
	Net.boards_loaded.connect(_render)
	_load()
	if App.smoke:
		App.smoke_advance()


func _load() -> void:
	_play.disabled = true
	_details.text = "Contacting server..."
	_status.text = ""
	for ch in _board.get_children():
		ch.queue_free()
	Net.load_daily_screen()


func _on_daily(info: Dictionary) -> void:
	_info = info
	for ch in _board.get_children():
		ch.queue_free()
	if _info.is_empty():
		_details.text = "Offline: no daily challenge available.\nYou can still play Free Run."
		_status.text = "Scores from daily runs are queued and uploaded when you're back online."
		_board.add_child(UI.label("Leaderboard unavailable offline", 22, Color.WHITE))
		return
	var m: Dictionary = Defs.MODS.get(str(_info["modifier"]), Defs.MODS["none"])
	var map_name: String = Defs.MAPS[clampi(int(_info["map"]), 0, Defs.MAPS.size() - 1)]["name"]
	var best := int(App.profile["best_daily"].get(str(_info["date"]), 0))
	_details.text = (
		"%s\nModifier: %s\n%s\nMap: %s\nYour best today: %d\nDaily streak: %d"
		% [_info["date"], m["name"], m["desc"], map_name, best, int(App.profile["streak"])]
	)
	_status.text = (
		"Everyone plays the same seed today." + ("" if Net.online else "  (cached - offline)")
	)
	_play.disabled = false
	_watch.disabled = not Net.online
	if not Net.online:
		_board.add_child(UI.label("Leaderboard unavailable offline", 22, Color.WHITE))


func _on_replay(data: Dictionary) -> void:
	_watch.text = "Watch #1 replay"
	if data.is_empty() or str(data.get("replay", "")) == "":
		_watch.text = "No replay available"
		return
	App.start_replay(
		int(data["seed"]), str(data["modifier"]), int(data["map"]), str(data["replay"])
	)


func _render(top: Array, around: Dictionary) -> void:
	for ch in _board.get_children():
		ch.queue_free()
	if top.is_empty():
		_board.add_child(UI.label("No scores yet - be the first!", 22, Color.WHITE))
	for e in top:
		_board.add_child(_row(e))
	var arr: Array = around.get("results", [])
	if around.get("rank") != null and int(around["rank"]) > 10 and not arr.is_empty():
		_board.add_child(UI.label("...", 22, Color.WHITE))
		for e in arr:
			_board.add_child(_row(e))


func _row(e: Dictionary) -> Label:
	var me: bool = e.get("me", false)
	var l := UI.label(
		(
			"#%d  %s  %d%s"
			% [e["rank"], e["handle"], e["score"], "  WIN" if e.get("won", false) else ""]
		),
		22,
		App.palette()["accent"] if me else Color.WHITE,
		HORIZONTAL_ALIGNMENT_LEFT
	)
	return l


func _start() -> void:
	Sfx.play("click")
	App.start_run(
		"daily", int(_info["seed"]), str(_info["modifier"]), int(_info["map"]), str(_info["date"])
	)
