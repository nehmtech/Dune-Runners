class_name TouchControls
extends Control
## Floating virtual joystick (one side) + a large dash button (other side). Safe-area aware,
## swaps sides for left-handed mode. Mouse clicks also drive it when touch_always is on.

var move := Vector2.ZERO
var dash_pressed := false
var _stick_id := -1
var _origin := Vector2.ZERO
var _knob := Vector2.ZERO
var _dash_id := -1
var _dash_center := Vector2.ZERO
const STICK_R := 90.0
const DASH_R := 74.0
var _cd := 0.0  # 0..1 remaining cooldown, set by the view


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout()
	App.settings_changed.connect(_layout)
	get_viewport().size_changed.connect(_layout)


func set_cooldown(frac: float) -> void:
	if absf(frac - _cd) > 0.01:
		_cd = frac
		queue_redraw()


func _layout() -> void:
	var vp := get_viewport_rect().size
	var m := App.safe_margins()
	var left_handed: bool = App.settings["left_handed"]
	var x: float = (
		(m["left"] + DASH_R + 30.0) if left_handed else (vp.x - m["right"] - DASH_R - 30.0)
	)
	_dash_center = Vector2(x, vp.y - m["bottom"] - DASH_R - 40.0)
	queue_redraw()


func _in_stick_zone(p: Vector2) -> bool:
	var half := get_viewport_rect().size.x * 0.5
	return p.x > half if App.settings["left_handed"] else p.x < half


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_press(event.index, event.position, event.pressed)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif (
		event is InputEventMouseButton
		and App.settings["touch_always"]
		and event.button_index == MOUSE_BUTTON_LEFT
	):
		_press(99, event.position, event.pressed)
	elif event is InputEventMouseMotion and App.settings["touch_always"] and _stick_id == 99:
		_drag(99, event.position)


func _press(idx: int, pos: Vector2, down: bool) -> void:
	if down:
		if pos.distance_to(_dash_center) <= DASH_R * 1.25 and _dash_id == -1:
			_dash_id = idx
			dash_pressed = true
		elif _stick_id == -1 and _in_stick_zone(pos):
			_stick_id = idx
			_origin = pos
			_knob = Vector2.ZERO
	else:
		if idx == _stick_id:
			_stick_id = -1
			move = Vector2.ZERO
		elif idx == _dash_id:
			_dash_id = -1
	queue_redraw()


func _drag(idx: int, pos: Vector2) -> void:
	if idx == _stick_id:
		_knob = (pos - _origin).limit_length(STICK_R)
		move = _knob / STICK_R
		if move.length() < 0.12:
			move = Vector2.ZERO
		queue_redraw()


func _draw() -> void:
	var pal := App.palette()
	var base: Color = pal["player"]
	if _stick_id != -1:
		draw_circle(_origin, STICK_R, Color(base, 0.14))
		draw_arc(_origin, STICK_R, 0.0, TAU, 40, Color(base, 0.5), 3.0)
		draw_circle(_origin + _knob, 38.0, Color(base, 0.6))
	var c: Color = pal["accent"]
	draw_circle(_dash_center, DASH_R, Color(c, 0.35 if _cd > 0.0 else 0.6))
	draw_arc(_dash_center, DASH_R, 0.0, TAU, 40, Color(c, 0.9), 4.0)
	if _cd > 0.0:
		draw_arc(
			_dash_center, DASH_R - 8.0, -PI / 2.0, -PI / 2.0 + TAU * _cd, 32, Color(base, 0.9), 6.0
		)
	draw_string(
		ThemeDB.fallback_font,
		_dash_center + Vector2(-34, 9),
		"DASH",
		HORIZONTAL_ALIGNMENT_CENTER,
		68,
		22,
		Color(base, 0.95)
	)
