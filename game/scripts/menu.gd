extends Control


func _ready() -> void:
	theme = UI.make_theme()
	add_child(UI.Backdrop.new())
	Sfx.play_music()
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(c)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	c.add_child(box)
	var pal := App.palette()
	box.add_child(UI.label("DUNE RUNNERS", 84, pal["ui_text"]))
	box.add_child(UI.label("Five minutes. One desert. A new seed every day.", 24, pal["accent"]))
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 10)
	box.add_child(spacer)
	var daily := UI.button("Daily Challenge")
	daily.pressed.connect(
		func() -> void:
			Sfx.play("click")
			App.change_scene("res://scenes/daily.tscn")
	)
	box.add_child(daily)
	var free := UI.button("Free Run")
	free.pressed.connect(
		func() -> void:
			Sfx.play("click")
			App.start_run(
				"free", int(Time.get_ticks_usec() & 0x7FFFFFFF), "none", int(App.run_params["map"])
			)
	)
	box.add_child(free)
	var map_btn := UI.button("")
	map_btn.pressed.connect(
		func() -> void:
			var m := (int(App.run_params["map"]) + 1) % Defs.MAPS.size()
			if m == 1 and not App.canyon_unlocked():
				m = 0
			App.run_params["map"] = m
			_map_text(map_btn)
	)
	_map_text(map_btn)
	box.add_child(map_btn)
	if App.has_last_replay():
		var watch := UI.button("Watch last run")
		watch.pressed.connect(
			func() -> void:
				var lr: Dictionary = App.profile["last_run"]
				App.start_replay(int(lr["seed"]), str(lr["mod"]), int(lr["map"]), str(lr["replay"]))
		)
		box.add_child(watch)
	var settings := UI.button("Settings")
	settings.pressed.connect(func() -> void: App.change_scene("res://scenes/settings.tscn"))
	box.add_child(settings)
	if not (OS.has_feature("web") or OS.has_feature("mobile")):
		var quit := UI.button("Quit")
		quit.pressed.connect(func() -> void: get_tree().quit())
		box.add_child(quit)
	var best := int(App.profile["best"].get(str(App.run_params["map"]), 0))
	box.add_child(
		UI.label(
			"Best on this map: %d    Runs: %d" % [best, int(App.profile["runs"])],
			22,
			pal["ui_text"]
		)
	)
	daily.grab_focus()
	print("DUNE_READY engine_ms=%d" % Time.get_ticks_msec())
	if App.smoke:
		App.smoke_advance()


func _map_text(b: Button) -> void:
	var m := int(App.run_params["map"])
	b.text = "Map: " + Defs.MAPS[m]["name"]
	if not App.canyon_unlocked():
		b.tooltip_text = "Reach level 6 or win a run to unlock Ember Canyon"
