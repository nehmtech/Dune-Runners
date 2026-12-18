class_name Hud
extends Control
## In-run HUD: bars/timer drawn in one _draw call, plus pause menu, level-up picker, game-over panel.

var view: Node2D
var hint := ""
var picker_open := false
var result := {}
var _sim: Sim
var _pause: Control
var _picker: Control
var _over: Control
var _over_status: Label
var _pause_btn: Button
var _banner := ""
var _banner_t := 0.0
var _accept_t := 0.0
var _picker_buttons: Array[Button] = []


func setup(v: Node2D) -> void:
	view = v
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_btn = UI.button("II", Vector2(72, 72))
	_pause_btn.focus_mode = Control.FOCUS_NONE
	_pause_btn.pressed.connect(open_pause)
	add_child(_pause_btn)
	_place_pause()
	get_viewport().size_changed.connect(_place_pause)


func _place_pause() -> void:
	var m := App.safe_margins()
	var vp := get_viewport_rect().size
	_pause_btn.position = Vector2(vp.x - m["right"] - 72.0, m["top"])


func refresh(sim: Sim) -> void:
	_sim = sim
	_banner_t = maxf(0.0, _banner_t - get_process_delta_time())
	queue_redraw()


func banner(text: String) -> void:
	_banner = text
	_banner_t = 3.0


func _text(
	font: Font, pos: Vector2, text: String, align: int, width: float, size: int, col: Color
) -> void:
	draw_string_outline(font, pos, text, align, width, size, 8, Color(0.1, 0.07, 0.05, 0.9))
	draw_string(font, pos, text, align, width, size, col)


func _fmt_time(ticks: int) -> String:
	var s := ticks / 60
	return "%d:%02d" % [s / 60, s % 60]


func _draw() -> void:
	if _sim == null:
		return
	var pal := App.palette()
	var vp := get_viewport_rect().size
	var m := App.safe_margins()
	var font := ThemeDB.fallback_font
	var w: float = vp.x - m["left"] - m["right"]
	var x0: float = m["left"]
	var y0: float = m["top"]
	var txt: Color = pal["ui_text"]
	var back := Color(pal["ui_bg"], 0.7)
	# XP bar
	draw_rect(Rect2(x0, y0, w - 84.0, 12), back)
	draw_rect(Rect2(x0, y0, (w - 84.0) * clampf(_sim.xp / _sim.xp_need, 0.0, 1.0), 12), pal["xp"])
	# HP bar
	draw_rect(Rect2(x0, y0 + 22, 320, 30), back)
	draw_rect(Rect2(x0, y0 + 22, 320.0 * clampf(_sim.hp / _sim.max_hp, 0.0, 1.0), 30), pal["hp"])
	_text(
		font,
		Vector2(x0 + 10, y0 + 45),
		"HP %d/%d" % [ceil(_sim.hp), int(_sim.max_hp)],
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		22,
		txt
	)
	# Timer (centre)
	var tl := _fmt_time(_sim.tick) if _sim.tick < Sim.BOSS_TICK else "BOSS"
	_text(font, Vector2(0, y0 + 56), tl, HORIZONTAL_ALIGNMENT_CENTER, vp.x, 44, txt)
	# level / kills
	_text(
		font,
		Vector2(x0, y0 + 84),
		"Lv %d   Kills %d" % [_sim.level, _sim.kills],
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		24,
		txt
	)
	# boss bar
	if _sim.boss_spawned and not _sim.finished:
		for i in _sim.ecount:
			if _sim.etype[i] == Defs.E_BOSS:
				var bw := minf(600.0, vp.x * 0.6)
				var bx := (vp.x - bw) * 0.5
				draw_rect(Rect2(bx, y0 + 70, bw, 18), back)
				draw_rect(
					Rect2(
						bx, y0 + 70, bw * clampf(_sim.ehp[i] / Defs.E_HP[Defs.E_BOSS], 0.0, 1.0), 18
					),
					pal["hp"]
				)
				break
	# tutorial hint
	if hint != "":
		var ty: float = vp.y * 0.78
		_text(font, Vector2(0, ty), hint, HORIZONTAL_ALIGNMENT_CENTER, vp.x, 32, txt)
	if _banner_t > 0.0:
		_text(
			font,
			Vector2(0, vp.y * 0.3),
			_banner,
			HORIZONTAL_ALIGNMENT_CENTER,
			vp.x,
			54,
			Color(pal["hp"], clampf(_banner_t, 0.0, 1.0))
		)


# ------------------------------------------------------------------ pause
func open_pause() -> void:
	if _pause != null or _sim == null or _sim.finished:
		return
	get_tree().paused = true
	_pause = _modal("PAUSED")
	var box: VBoxContainer = _pause.get_meta("box")
	var resume := UI.button("Resume")
	resume.pressed.connect(close_pause)
	box.add_child(resume)
	var quit := UI.button("Quit to menu")
	quit.pressed.connect(func() -> void: App.change_scene("res://scenes/menu.tscn"))
	box.add_child(quit)
	var mute := UI.button("Sound: ON" if App.settings["master"] > 0.0 else "Sound: OFF")
	mute.pressed.connect(
		func() -> void:
			App.set_setting("master", 0.0 if App.settings["master"] > 0.0 else 0.8)
			mute.text = "Sound: ON" if App.settings["master"] > 0.0 else "Sound: OFF"
	)
	box.add_child(mute)
	resume.grab_focus()


func close_pause() -> void:
	if _pause:
		_pause.queue_free()
		_pause = null
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if _pause != null and event.is_action_pressed("pause"):
		close_pause()
		get_viewport().set_input_as_handled()
	elif picker_open and event is InputEventKey and event.pressed and not event.echo:
		var idx: int = int(event.keycode) - KEY_1
		if idx >= 0 and idx < 3:
			_pick(idx)


func _modal(title: String) -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(c)
	var pnl := UI.panel(Color(App.palette()["ui_bg"], 0.96))
	c.add_child(pnl)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	pnl.add_child(box)
	box.add_child(UI.label(title, 44, App.palette()["accent"]))
	root.set_meta("box", box)
	add_child(root)
	return root


# ------------------------------------------------------------------ level-up picker
func open_picker(sim: Sim) -> void:
	picker_open = true
	_accept_t = Time.get_ticks_msec() + 450.0
	_picker = _modal("LEVEL UP!  Pick one")
	var box: VBoxContainer = _picker.get_meta("box")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	_picker_buttons.clear()
	for i in sim.offers.size():
		var id := sim.offers[i]
		var b := UI.button(
			"%d. %s\n%s" % [i + 1, sim.offer_title(id), sim.offer_desc(id)], Vector2(300, 170)
		)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.pressed.connect(_pick.bind(i))
		row.add_child(b)
		_picker_buttons.append(b)
	_picker_buttons[0].grab_focus()


func _pick(idx: int) -> void:
	if Time.get_ticks_msec() < _accept_t or not picker_open:
		return
	picker_open = false
	if _picker:
		_picker.queue_free()
		_picker = null
	view.on_choice(idx)


# ------------------------------------------------------------------ game over
func show_game_over(r: Dictionary, new_best: bool) -> void:
	result = r
	_over = _modal("COLOSSUS DEFEATED!" if r["won"] else "YOU FELL")
	var box: VBoxContainer = _over.get_meta("box")
	var t := "%s   Kills %d   Level %d" % [_fmt_time(int(r["ticks"])), r["kills"], r["level"]]
	box.add_child(UI.label("Score  %d" % r["score"], 56, App.palette()["ui_text"]))
	box.add_child(UI.label(t, 26, App.palette()["ui_text"]))
	if new_best:
		box.add_child(UI.label("NEW BEST!", 32, App.palette()["accent"]))
	if r["mode"] == "daily":
		_over_status = UI.label("", 22, App.palette()["ui_text"])
		box.add_child(_over_status)
		_update_status()
		Net.queue_changed.connect(_update_status)
	if r["mode"] == "daily" and int(App.profile["streak"]) > 0:
		box.add_child(
			UI.label("Daily streak: %d" % int(App.profile["streak"]), 24, App.palette()["accent"])
		)
	var share := UI.button("Copy result")
	share.pressed.connect(
		func() -> void:
			DisplayServer.clipboard_set(_share_text(r))
			share.text = "Copied!"
	)
	box.add_child(share)
	var again := UI.button("Run again")
	again.pressed.connect(_again)
	box.add_child(again)
	var menu := UI.button("Menu")
	menu.pressed.connect(func() -> void: App.change_scene("res://scenes/menu.tscn"))
	box.add_child(menu)
	_accept_t = Time.get_ticks_msec() + 600.0
	again.grab_focus()


func show_replay_over(score_value: int, won: bool) -> void:
	_over = _modal("REPLAY ENDED")
	var box: VBoxContainer = _over.get_meta("box")
	box.add_child(
		UI.label(
			"Final score  %d%s" % [score_value, "  (won)" if won else ""],
			34,
			App.palette()["ui_text"]
		)
	)
	var back := UI.button("Back")
	back.pressed.connect(func() -> void: App.change_scene("res://scenes/menu.tscn"))
	box.add_child(back)
	back.grab_focus()


func _update_status() -> void:
	if _over_status == null:
		return
	_over_status.text = (
		"Daily score submitted"
		if Net.queue.is_empty()
		else ("Saved - will upload when online" if not Net.online else "Uploading...")
	)


func _share_text(r: Dictionary) -> String:
	var kind := "Free run"
	if r["mode"] == "daily":
		kind = "Daily %s" % r["date"]
	var t := _fmt_time(int(r["ticks"]))
	var won_txt := " (boss defeated!)" if r["won"] else ""
	return (
		"Dune Runners %s: %d pts, %d kills, Lv%d, %s%s #DuneRunners"
		% [kind, r["score"], r["kills"], r["level"], t, won_txt]
	)


func _again() -> void:
	if Time.get_ticks_msec() < _accept_t:
		return
	var rp: Dictionary = App.run_params
	if rp["mode"] == "daily":
		App.start_run("daily", rp["seed"], rp["mod"], rp["map"], rp["date"])
	else:
		App.start_run("free", int(Time.get_ticks_usec() & 0x7FFFFFFF), "none", rp["map"])
