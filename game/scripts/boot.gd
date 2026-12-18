extends Control
## Loading screen: synthesizes audio (with a progress bar), then opens the menu.

var _frac := 0.0


func _ready() -> void:
	theme = UI.make_theme()
	var bd := UI.Backdrop.new()
	bd.z_index = -1
	add_child(bd)
	Sfx.progress.connect(
		func(f: float) -> void:
			_frac = f
			queue_redraw()
	)
	await get_tree().process_frame
	var t0 := Time.get_ticks_msec()
	await Sfx.build()
	print("SFX_BUILD_MS ", Time.get_ticks_msec() - t0)
	_frac = 1.0
	queue_redraw()
	await get_tree().process_frame
	App.change_scene("res://scenes/menu.tscn")


func _draw() -> void:
	var vp := get_viewport_rect().size
	var pal := App.palette()
	var font := ThemeDB.fallback_font
	draw_string(
		font,
		Vector2(0, vp.y * 0.3),
		"DUNE RUNNERS",
		HORIZONTAL_ALIGNMENT_CENTER,
		vp.x,
		84,
		pal["ui_text"]
	)
	var w := minf(520.0, vp.x * 0.6)
	var x := (vp.x - w) * 0.5
	draw_rect(Rect2(x, vp.y * 0.45, w, 18), Color(pal["ui_bg"], 0.8))
	draw_rect(Rect2(x, vp.y * 0.45, w * _frac, 18), pal["accent"])
	draw_string(
		font,
		Vector2(0, vp.y * 0.45 + 52),
		"Loading...",
		HORIZONTAL_ALIGNMENT_CENTER,
		vp.x,
		24,
		pal["ui_text"]
	)
