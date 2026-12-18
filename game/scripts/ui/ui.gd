class_name UI
extends RefCounted
## Code-built UI helpers: one consistent theme (savanna palette, large hit targets).


static func make_theme() -> Theme:
	var pal := App.palette()
	var t := Theme.new()
	var bg: Color = pal["ui_bg"]
	var txt: Color = pal["ui_text"]
	var acc: Color = pal["accent"]
	t.default_font_size = 26
	var mk := func(col: Color, border: Color) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color = col
		s.border_color = border
		s.set_border_width_all(3)
		s.set_corner_radius_all(14)
		s.content_margin_left = 24
		s.content_margin_right = 24
		s.content_margin_top = 14
		s.content_margin_bottom = 14
		return s
	t.set_stylebox("normal", "Button", mk.call(bg, acc.darkened(0.3)))
	t.set_stylebox("hover", "Button", mk.call(bg.lightened(0.12), acc))
	t.set_stylebox("pressed", "Button", mk.call(acc.darkened(0.2), txt))
	t.set_stylebox("focus", "Button", mk.call(bg.lightened(0.08), txt))
	t.set_stylebox("disabled", "Button", mk.call(bg.darkened(0.3), bg))
	t.set_color("font_color", "Button", txt)
	t.set_color("font_hover_color", "Button", txt)
	t.set_color("font_disabled_color", "Button", txt.darkened(0.5))
	t.set_color("font_color", "Label", txt)
	t.set_color("font_color", "CheckButton", txt)
	t.set_font_size("font_size", "CheckButton", 26)
	return t


static func button(text: String, min_size := Vector2(360, 72)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_ALL
	return b


static func label(
	text: String, size := 26, color := Color.WHITE, align := HORIZONTAL_ALIGNMENT_CENTER
) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	return l


static func panel(color: Color, radius := 18) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(20)
	p.add_theme_stylebox_override("panel", s)
	return p


## Full-screen desert backdrop with silhouette dunes; shared by menus.
class Backdrop:
	extends Control

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		get_viewport().size_changed.connect(queue_redraw)
		App.settings_changed.connect(queue_redraw)

	func _draw() -> void:
		var pal := App.palette()
		var sz := get_viewport_rect().size
		var top: Color = pal["night"]
		var bot: Color = pal["canyon"]
		var steps := 24
		for i in steps:
			var f := float(i) / steps
			draw_rect(Rect2(0, sz.y * f, sz.x, sz.y / steps + 1.0), top.lerp(bot, f * f))
		draw_circle(
			Vector2(sz.x * 0.86, sz.y * 0.42), minf(70.0, sz.y * 0.1), Color(pal["accent"], 0.9)
		)
		var layers := [
			[0.62, "canyon_dark", 0.0], [0.74, "silhouette", 2.0], [0.88, "silhouette", 5.0]
		]
		for l in layers:
			var pts := PackedVector2Array()
			var base := sz.y * float(l[0])
			for xi in range(0, int(sz.x) + 40, 40):
				var y := (
					base
					+ sin(xi * 0.006 + float(l[2])) * 38.0
					+ sin(xi * 0.017 + float(l[2]) * 2.0) * 14.0
				)
				pts.append(Vector2(xi, y))
			pts.append(Vector2(sz.x + 40, sz.y))
			pts.append(Vector2(0, sz.y))
			draw_colored_polygon(
				pts, pal[l[1]] if l[1] != "silhouette" else Color(pal["silhouette"], 0.92)
			)
