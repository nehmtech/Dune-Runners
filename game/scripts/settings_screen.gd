extends Control


func _ready() -> void:
	theme = UI.make_theme()
	add_child(UI.Backdrop.new())
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(c)
	var pnl := UI.panel(Color(App.palette()["ui_bg"], 0.92))
	c.add_child(pnl)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	pnl.add_child(box)
	box.add_child(UI.label("SETTINGS", 48, App.palette()["accent"]))
	for k in [["master", "Master volume"], ["music", "Music"], ["sfx", "Effects"]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 20)
		var l := UI.label(k[1], 26, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
		l.custom_minimum_size = Vector2(260, 0)
		row.add_child(l)
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.05
		s.value = float(App.settings[k[0]])
		s.custom_minimum_size = Vector2(380, 48)
		s.value_changed.connect(func(v: float) -> void: App.set_setting(k[0], v))
		row.add_child(s)
		box.add_child(row)
	for k in [
		["left_handed", "Left-handed touch controls"],
		["shake", "Screen shake"],
		["haptics", "Vibration (mobile)"],
		["colorblind", "Colour-blind safe palette"],
		["touch_always", "Always show touch controls"]
	]:
		var cb := CheckButton.new()
		cb.text = k[1]
		cb.button_pressed = bool(App.settings[k[0]])
		cb.custom_minimum_size = Vector2(0, 56)
		cb.toggled.connect(
			func(on: bool) -> void:
				App.set_setting(k[0], on)
				theme = UI.make_theme()
		)
		box.add_child(cb)
	var tut := UI.button("Replay tutorial hints")
	tut.pressed.connect(
		func() -> void:
			App.profile["tutorial_done"] = false
			App.save()
			tut.text = "Tutorial will show on next run"
	)
	box.add_child(tut)
	var back := UI.button("Back")
	back.pressed.connect(func() -> void: App.change_scene("res://scenes/menu.tscn"))
	box.add_child(back)
	back.grab_focus()
	if App.smoke:
		App.smoke_advance()
