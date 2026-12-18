extends Node2D
## Drives the Sim at a fixed 60 Hz, renders it, and turns sim events into juice
## (hit-stop, screen shake, particles, damage numbers, squash/stretch, audio).

const MAX_PART := 700
const MAX_DMGNUM := 40
const ZOOM := 1.3

var sim: Sim
var rec: Recorder
var input: InputSource
var hud: Hud
var cam: Camera2D
var touch: TouchControls
var pal: Dictionary
var acc := 0.0
var hitstop := 0
var shake := 0.0
var finished_shown := false
var bot_ticks_left := -1
var time_vis := 0.0
var squash := Vector2.ONE
var moved_total := 0.0
var tut_stage := 0
var tut_dashed := false
var _last_pos := Vector2.ZERO
var replay_mode := false
var replay_ev := PackedInt32Array()
var rp_i := 0
var rp_mx := 0
var rp_my := 0
var rp_dash := false
var sim_us := 0
var sim_steps := 0
var _frames := PackedFloat64Array()
var _perf_t := 0.0

# visual-only particle pool (ring buffer)
var pn := 0
var p_x := PackedFloat32Array()
var p_y := PackedFloat32Array()
var p_vx := PackedFloat32Array()
var p_vy := PackedFloat32Array()
var p_life := PackedFloat32Array()
var p_col := PackedColorArray()
var p_sz := PackedFloat32Array()
# damage numbers
var dn := 0
var dn_x := PackedFloat32Array()
var dn_y := PackedFloat32Array()
var dn_life := PackedFloat32Array()
var dn_txt := PackedStringArray()
# rings (pulse)
var ring_x := PackedFloat32Array([0, 0, 0, 0])
var ring_y := PackedFloat32Array([0, 0, 0, 0])
var ring_r := PackedFloat32Array([0, 0, 0, 0])
var ring_t := PackedFloat32Array([0, 0, 0, 0])
var ring_n := 0

var shapes_fill: Array[PackedVector2Array] = []
var shapes_line: Array[PackedVector2Array] = []
var _stripe := PackedVector2Array()
var overlay: Overlay
var mm_fill: Array[MultiMesh] = []
var mm_rim: Array[MultiMesh] = []
var buf_fill: Array[PackedFloat32Array] = []
var buf_rim: Array[PackedFloat32Array] = []
var mm_gem: MultiMesh
var buf_gem := PackedFloat32Array()
const MM_STRIDE := 12
const MM_CAP := 1200
const MM_CAP_BOSS := 4


class Overlay:
	extends Node2D
	var view: Node2D

	func _draw() -> void:
		view._draw_overlay(self)


func _ready() -> void:
	pal = App.palette()
	var rp: Dictionary = App.run_params
	sim = Sim.new()
	sim.setup(int(rp["seed"]), str(rp["mod"]), int(rp["map"]))
	rec = Recorder.new()
	if str(rp.get("mode", "")) == "replay":
		replay_mode = true
		replay_ev = Recorder.decode(str(rp.get("replay", "")))
	if App.bot_mode:
		var b := BotInput.new()
		b.sim = sim
		input = b
	else:
		input = InputSource.new()
	for a in [p_x, p_y, p_vx, p_vy, p_life, p_sz]:
		pass
	p_x.resize(MAX_PART)
	p_y.resize(MAX_PART)
	p_vx.resize(MAX_PART)
	p_vy.resize(MAX_PART)
	p_life.resize(MAX_PART)
	p_sz.resize(MAX_PART)
	p_col.resize(MAX_PART)
	dn_x.resize(MAX_DMGNUM)
	dn_y.resize(MAX_DMGNUM)
	dn_life.resize(MAX_DMGNUM)
	dn_txt.resize(MAX_DMGNUM)
	_stripe.resize(17)
	_build_shapes()
	_build_multimeshes()
	overlay = Overlay.new()
	overlay.view = self
	add_child(overlay)
	cam = Camera2D.new()
	cam.zoom = Vector2(ZOOM, ZOOM)
	add_child(cam)
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	hud = Hud.new()
	hud.theme = UI.make_theme()
	layer.add_child(hud)
	hud.setup(self)
	if App.is_touch_ui() and not App.bot_mode:
		touch = TouchControls.new()
		layer.add_child(touch)
		input.touch = touch
	Sfx.play_music()
	_last_pos = sim.pos
	if App.stress > 0:
		sim.god = true
		sim.stress_fill(App.stress)
	if App.demo_levelup:
		sim._gain_xp(sim.xp_need)
	if App.demo_die:
		sim.hp = 0.0
		sim.finished = true
	if App.perf_secs > 0.0:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		sim.profile = true
	tut_stage = 0 if (not App.profile["tutorial_done"] and not replay_mode) else 99
	if replay_mode:
		hud.banner("REPLAY")
	if App.smoke:
		_smoke()


func _build_shapes() -> void:
	var defs: Array[PackedVector2Array] = [
		_star(6, 1.0, 0.72),
		PackedVector2Array(
			[Vector2(1.35, 0), Vector2(-0.7, 0.9), Vector2(-0.25, 0), Vector2(-0.7, -0.9)]
		),
		_star(8, 1.0, 0.86),
		PackedVector2Array([Vector2(1, 0), Vector2(0, 0.85), Vector2(-1, 0), Vector2(0, -0.85)]),
		_star(14, 1.0, 0.72),
	]
	for d in defs:
		shapes_fill.append(d)
		var l := d.duplicate()
		l.append(d[0])
		shapes_line.append(l)


func _poly_mesh(poly: PackedVector2Array, scale: float) -> ArrayMesh:
	var pts := PackedVector2Array()
	for p in poly:
		pts.append(p * scale)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pts
	arr[Mesh.ARRAY_INDEX] = Geometry2D.triangulate_polygon(pts)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _new_mm(mesh: Mesh, cap: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = cap
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance2D.new()
	mmi.multimesh = mm
	add_child(mmi)
	return mm


func _build_multimeshes() -> void:
	mm_gem = _new_mm(
		_poly_mesh(
			PackedVector2Array([Vector2(0, -7), Vector2(5, 0), Vector2(0, 7), Vector2(-5, 0)]), 1.0
		),
		Sim.MAX_GEMS
	)
	buf_gem.resize(Sim.MAX_GEMS * MM_STRIDE)
	for t in 5:
		var cap := MM_CAP_BOSS if t == Defs.E_BOSS else MM_CAP
		mm_rim.append(_new_mm(_poly_mesh(shapes_fill[t], 1.2), cap))
		mm_fill.append(_new_mm(_poly_mesh(shapes_fill[t], 1.0), cap))
		var b := PackedFloat32Array()
		b.resize(cap * MM_STRIDE)
		buf_fill.append(b)
		buf_rim.append(b.duplicate())


func _put(
	buf: PackedFloat32Array, n: int, x: float, y: float, c: float, sn: float, sc: float, col: Color
) -> void:
	var o := n * MM_STRIDE
	buf[o] = c * sc
	buf[o + 1] = -sn * sc
	buf[o + 2] = 0.0
	buf[o + 3] = x
	buf[o + 4] = sn * sc
	buf[o + 5] = c * sc
	buf[o + 6] = 0.0
	buf[o + 7] = y
	buf[o + 8] = col.r
	buf[o + 9] = col.g
	buf[o + 10] = col.b
	buf[o + 11] = col.a


func _update_multimeshes(view: Rect2) -> void:
	var sil: Color = pal["silhouette"]
	var rims: Array = pal["rim"]
	var counts := [0, 0, 0, 0, 0]
	var px := sim.pos.x
	var py := sim.pos.y
	for i in sim.ecount:
		var ex := sim.epx[i]
		var ey := sim.epy[i]
		if ex < view.position.x or ex > view.end.x or ey < view.position.y or ey > view.end.y:
			continue
		var t := sim.etype[i]
		var n: int = counts[t]
		if n >= (MM_CAP_BOSS if t == Defs.E_BOSS else MM_CAP):
			continue
		counts[t] = n + 1
		var dx := px - ex
		var dy := py - ey
		var inv := 1.0 / maxf(sqrt(dx * dx + dy * dy), 0.001)
		var r: float = Defs.E_RADIUS[t] * (1.0 + sin(time_vis * 9.0 + i) * 0.06)
		_put(buf_rim[t], n, ex, ey, dx * inv, dy * inv, r, rims[t])
		_put(
			buf_fill[t],
			n,
			ex,
			ey,
			dx * inv,
			dy * inv,
			r,
			Color.WHITE if sim.eflash[i] > 0.0 else sil
		)
	for t in 5:
		mm_rim[t].visible_instance_count = counts[t]
		mm_fill[t].visible_instance_count = counts[t]
		if counts[t] > 0:
			mm_rim[t].buffer = buf_rim[t]
			mm_fill[t].buffer = buf_fill[t]
	var gn := 0
	var gcol: Color = pal["gem"]
	for i in sim.gcount:
		var gxp := sim.gx[i]
		var gyp := sim.gy[i]
		if gxp < view.position.x or gxp > view.end.x or gyp < view.position.y or gyp > view.end.y:
			continue
		_put(buf_gem, gn, gxp, gyp + sin(time_vis * 6.0 + i) * 2.0, 1.0, 0.0, 1.0, gcol)
		gn += 1
	mm_gem.visible_instance_count = gn
	if gn > 0:
		mm_gem.buffer = buf_gem


func _star(n: int, ro: float, ri: float) -> PackedVector2Array:
	var a := PackedVector2Array()
	for k in n * 2:
		var ang := TAU * k / (n * 2)
		var r := ro if k % 2 == 0 else ri
		a.append(Vector2(cos(ang), sin(ang)) * r)
	return a


# ---------------------------------------------------------------- loop
func _process(delta: float) -> void:
	time_vis += delta
	if App.perf_secs > 0.0:
		_perf_frame(delta)
	if get_tree().paused:
		return
	input.frame_poll()
	if Input.is_action_just_pressed("pause") and not sim.finished and sim.pending_levels == 0:
		hud.open_pause()
		return
	if hitstop > 0:
		hitstop -= 1
	elif not sim.finished and sim.pending_levels == 0:
		acc += minf(delta, 0.1)
		var steps := 0
		while acc >= Sim.DT and steps < 4:
			var q := InputSource.quantize(input.get_move())
			var dash := input.consume_dash()
			if replay_mode:
				_replay_events()
				q = Vector2i(rp_mx, rp_my)
				dash = rp_dash
			if dash:
				tut_dashed = true
			if not replay_mode:
				rec.record_input(sim.tick, q.x, q.y, dash)
			var t0 := Time.get_ticks_usec()
			if App.stress > 0 and sim.ecount < App.stress - 20:
				sim.stress_fill(20)
			sim.step(q.x, q.y, dash)
			sim_us += Time.get_ticks_usec() - t0
			sim_steps += 1
			acc -= Sim.DT
			steps += 1
			if sim.pending_levels > 0 or sim.finished:
				break
		if steps == 4:
			acc = 0.0
	_consume_events()
	_update_fx(delta)
	_update_squash(delta)
	_tutorial()
	if replay_mode and sim.pending_levels > 0:
		_replay_events()
		if sim.pending_levels > 0:
			sim.finished = true  # recording ended while waiting for a choice
	elif sim.pending_levels > 0 and not hud.picker_open:
		hud.open_picker(sim)
	if sim.finished and not finished_shown:
		_finish()
	cam.position = sim.pos
	var sh := Vector2.ZERO
	if shake > 0.1 and App.settings["shake"]:
		sh = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake
	cam.offset = sh
	shake = maxf(0.0, shake - delta * 40.0)
	if touch:
		touch.set_cooldown(
			clampf(sim.dash_cd_t / maxf(0.01, Sim.DASH_CD * sim.dashcd_mult), 0.0, 1.0)
		)
	hud.refresh(sim)
	queue_redraw()


func _tutorial() -> void:
	if tut_stage >= 99:
		return
	moved_total += sim.pos.distance_to(_last_pos)
	_last_pos = sim.pos
	var touch_ui := touch != null
	match tut_stage:
		0:
			hud.hint = "Drag to move" if touch_ui else "Move: WASD / arrows / left stick"
			if moved_total > 150.0:
				tut_stage = 1
		1:
			hud.hint = (
				"Tap DASH to dodge (you can't be hit mid-dash)"
				if touch_ui
				else "Dash: SPACE (can't be hit mid-dash)"
			)
			if tut_dashed:
				tut_stage = 2
		2:
			hud.hint = "Your weapon fires itself. Grab teal gems to level up!"
			if sim.level >= 2:
				tut_stage = 99
				hud.hint = ""
				App.profile["tutorial_done"] = true
				App.save()


func _consume_events() -> void:
	var ev := sim.events
	var n := ev.size()
	var i := 0
	while i < n:
		var kind := int(ev[i])
		var x := ev[i + 1]
		var y := ev[i + 2]
		var v := ev[i + 3]
		match kind:
			Sim.Ev.HIT:
				_burst(x, y, pal["accent"], 3, 90.0)
				_dmgnum(x, y, v)
				Sfx.play("hit", 0.15)
			Sim.Ev.KILL:
				var t := int(v)
				_burst(
					x,
					y,
					pal["rim"][t],
					10 if t != Defs.E_BOSS else 80,
					160.0 if t != Defs.E_BOSS else 420.0
				)
				Sfx.play("kill", 0.12)
				if t == Defs.E_BRUTE:
					hitstop = maxi(hitstop, 2)
					shake = maxf(shake, 5.0)
				elif t == Defs.E_BOSS:
					hitstop = 12
					App.vibrate(120)
					shake = 24.0
			Sim.Ev.HURT:
				App.vibrate(40)
				hitstop = maxi(hitstop, 4)
				shake = maxf(shake, 12.0)
				_burst(x, y, pal["hp"], 14, 200.0)
				squash = Vector2(0.7, 1.3)
				Sfx.play("hurt")
			Sim.Ev.SHOT:
				Sfx.play("shoot", 0.1)
			Sim.Ev.DASH:
				squash = Vector2(1.5, 0.6)
				_burst(x, y, pal["sand_dark"], 8, 120.0)
				Sfx.play("dash")
			Sim.Ev.GEM:
				Sfx.play("gem", 0.1)
				_burst(x, y, pal["gem"], 4, 70.0)
			Sim.Ev.LEVEL:
				Sfx.play("level")
				_burst(x, y, pal["gem"], 30, 260.0)
				shake = maxf(shake, 4.0)
			Sim.Ev.PULSE:
				_ring(x, y, v)
				Sfx.play("pulse")
				shake = maxf(shake, 3.0)
			Sim.Ev.BOSS:
				Sfx.play("boss")
				shake = 18.0
				hud.banner("THE SAND COLOSSUS RISES")
			Sim.Ev.WIN:
				Sfx.play("win")
			Sim.Ev.DEAD:
				Sfx.play("lose")
				hitstop = 10
		i += 4
	ev.clear()


func _replay_events() -> void:
	var n := replay_ev.size() / 5
	while rp_i < n and replay_ev[rp_i * 5] <= sim.tick:
		if replay_ev[rp_i * 5 + 1] == 0:
			rp_mx = replay_ev[rp_i * 5 + 2]
			rp_my = replay_ev[rp_i * 5 + 3]
			rp_dash = replay_ev[rp_i * 5 + 4] == 1
		else:
			sim.choose(replay_ev[rp_i * 5 + 2])
		rp_i += 1
	if (
		rp_i >= n
		and sim.pending_levels == 0
		and rp_i > 0
		and sim.tick > replay_ev[(n - 1) * 5] + 600
	):
		sim.finished = true  # inputs exhausted (e.g. recording of an unfinished run)


func _finish() -> void:
	finished_shown = true
	if replay_mode:
		hud.show_replay_over(sim.score(), sim.won)
		return
	var rp: Dictionary = App.run_params
	var result := {
		"mode": rp["mode"],
		"date": rp["date"],
		"seed": sim.seed_value,
		"mod": sim.mod_id,
		"map": sim.map_id,
		"score": sim.score(),
		"kills": sim.kills,
		"ticks": sim.tick,
		"level": sim.level,
		"won": sim.won,
		"hp_left": sim.hp_left(),
		"hash": Recorder.hash_run(sim.seed_value, sim.mod_id, sim.map_id, rec.events),
		"replay": Recorder.encode(rec.events),
	}
	if App.bot_mode:
		hud.result = result
		return
	var info := App.record_run(result)
	if rp["mode"] == "daily":
		Net.queue_score(result)
	hud.show_game_over(result, info["new_best"])


func on_choice(idx: int) -> void:
	rec.record_choice(sim.tick, idx)
	sim.choose(idx)
	Sfx.play("click")


## Advance the sim without rendering (used by the smoke test).
func debug_advance(ticks: int) -> void:
	for k in ticks:
		if sim.finished:
			break
		if sim.pending_levels > 0:
			on_choice(0)
			continue
		var q := InputSource.quantize(input.get_move())
		var dash := input.consume_dash()
		if replay_mode:
			_replay_events()
			q = Vector2i(rp_mx, rp_my)
			dash = rp_dash
		else:
			rec.record_input(sim.tick, q.x, q.y, dash)
		sim.step(q.x, q.y, dash)
		_consume_events()
	if sim.finished and not finished_shown:
		_finish()


# ---------------------------------------------------------------- fx
func _burst(x: float, y: float, col: Color, n: int, speed: float) -> void:
	for k in n:
		var i := pn % MAX_PART
		pn += 1
		var a := randf() * TAU
		var s := speed * (0.3 + randf() * 0.7)
		p_x[i] = x
		p_y[i] = y
		p_vx[i] = cos(a) * s
		p_vy[i] = sin(a) * s
		p_life[i] = 0.25 + randf() * 0.35
		p_col[i] = col
		p_sz[i] = 2.0 + randf() * 3.0


func _dmgnum(x: float, y: float, v: float) -> void:
	var i := dn % MAX_DMGNUM
	dn += 1
	dn_x[i] = x + randf_range(-8, 8)
	dn_y[i] = y - 14.0
	dn_life[i] = 0.6
	dn_txt[i] = str(int(round(v)))


func _ring(x: float, y: float, r: float) -> void:
	var i := ring_n % 4
	ring_n += 1
	ring_x[i] = x
	ring_y[i] = y
	ring_r[i] = r
	ring_t[i] = 0.35


func _update_fx(delta: float) -> void:
	for i in MAX_PART:
		if p_life[i] > 0.0:
			p_life[i] -= delta
			p_x[i] += p_vx[i] * delta
			p_y[i] += p_vy[i] * delta
			p_vx[i] *= 0.92
			p_vy[i] *= 0.92
	for i in MAX_DMGNUM:
		if dn_life[i] > 0.0:
			dn_life[i] -= delta
			dn_y[i] -= 40.0 * delta
	for i in 4:
		ring_t[i] = maxf(0.0, ring_t[i] - delta)


func _update_squash(delta: float) -> void:
	squash = squash.lerp(Vector2.ONE, minf(1.0, delta * 12.0))


# ---------------------------------------------------------------- drawing
func _draw() -> void:
	var vp := get_viewport_rect().size
	var c := cam.position
	var half := vp * 0.5 / ZOOM + Vector2(80, 80)
	var x0 := c.x - half.x
	var x1 := c.x + half.x
	var y0 := c.y - half.y
	var y1 := c.y + half.y
	var canyon := sim.map_id == 1
	var sand: Color = pal["canyon"] if canyon else pal["sand"]
	var dark: Color = pal["canyon_dark"] if canyon else pal["sand_dark"]
	draw_rect(Rect2(x0, y0, x1 - x0, y1 - y0), sand)
	# dune ripples (reused polyline buffer: no allocation)
	var sy := floorf(y0 / 90.0) * 90.0
	while sy < y1:
		for k in 17:
			var px := x0 + (x1 - x0) * k / 16.0
			_stripe[k] = Vector2(px, sy + sin(px * 0.011 + sy * 0.37) * 14.0)
		draw_polyline(_stripe, dark, 3.0)
		sy += 90.0
	# scattered rocks / cacti from a cell hash (stable, no RNG)
	var gx0 := int(floorf(x0 / 200.0))
	var gy0 := int(floorf(y0 / 200.0))
	for gx in range(gx0, int(x1 / 200.0) + 1):
		for gy in range(gy0, int(y1 / 200.0) + 1):
			var h := (gx * 73856093) ^ (gy * 19349663)
			h = (h ^ (h >> 13)) & 0xFFFF
			if h % 5 == 0:
				var p := Vector2(gx * 200.0 + (h % 160), gy * 200.0 + ((h >> 4) % 160))
				draw_circle(p, 6.0 + (h % 7), Color(pal["silhouette"], 0.35))
				if h % 10 == 0:
					draw_rect(Rect2(p.x - 2, p.y - 20, 4, 20), Color(pal["silhouette"], 0.45))
	# outside the arena
	var arena := sim.arena_r
	draw_arc(Vector2.ZERO, arena + 900.0, 0.0, TAU, 128, pal["night"], 1800.0)
	draw_arc(Vector2.ZERO, arena, 0.0, TAU, 128, pal["accent"], 6.0)
	_update_multimeshes(Rect2(x0 - 20, y0 - 20, x1 - x0 + 40, y1 - y0 + 40))
	overlay.queue_redraw()


func _draw_overlay(ci: CanvasItem) -> void:
	var sil: Color = pal["silhouette"]
	# projectiles
	for i in sim.pcount:
		var pp := Vector2(sim.prx[i], sim.pry[i])
		match sim.pkind[i]:
			Sim.Pk.DART:
				ci.draw_circle(pp, 5.0, pal["accent"])
			Sim.Pk.SPEAR:
				var d := Vector2(sim.pvx[i], sim.pvy[i]).normalized()
				ci.draw_line(pp - d * 26.0, pp + d * 26.0, pal["accent"], 6.0)
			Sim.Pk.SPIT:
				ci.draw_circle(pp, 6.0, pal["hp"])
			Sim.Pk.ORB:
				ci.draw_circle(pp, 9.0, pal["hp"])
				ci.draw_arc(pp, 9.0, 0.0, TAU, 12, sil, 2.0)
	# blades
	if sim.w_level[1] > 0:
		var n1 := 1 + sim.w_level[1]
		for k in n1:
			var a := sim.blade_angle + TAU * k / n1
			var bp := sim.pos + Vector2(cos(a), sin(a)) * (78.0 + 3.0 * sim.w_level[1])
			ci.draw_set_transform(bp, a, Vector2.ONE)
			ci.draw_colored_polygon(
				PackedVector2Array([Vector2(14, 0), Vector2(0, 7), Vector2(-8, 0), Vector2(0, -7)]),
				pal["player"]
			)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# pulse rings
	for i in 4:
		if ring_t[i] > 0.0:
			var f := 1.0 - ring_t[i] / 0.35
			ci.draw_arc(
				Vector2(ring_x[i], ring_y[i]),
				ring_r[i] * f,
				0.0,
				TAU,
				40,
				Color(pal["accent"], 1.0 - f),
				6.0
			)
	# player
	if not (sim.invuln > 0.0 and sim.dash_t <= 0.0 and int(time_vis * 20.0) % 2 == 0):
		var fa := sim.facing.angle()
		ci.draw_set_transform(sim.pos, fa, squash)
		ci.draw_colored_polygon(
			PackedVector2Array([Vector2(-16, 0), Vector2(-4, -6), Vector2(-4, 6)]), pal["scarf"]
		)
		ci.draw_circle(Vector2.ZERO, 12.0, pal["player"])
		ci.draw_circle(Vector2(5, 0), 4.0, sil)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# particles
	for i in MAX_PART:
		if p_life[i] > 0.0:
			var s := p_sz[i]
			ci.draw_rect(Rect2(p_x[i] - s * 0.5, p_y[i] - s * 0.5, s, s), p_col[i])
	# damage numbers
	var font := ThemeDB.fallback_font
	for i in MAX_DMGNUM:
		if dn_life[i] > 0.0:
			ci.draw_string(
				font,
				Vector2(dn_x[i], dn_y[i]),
				dn_txt[i],
				HORIZONTAL_ALIGNMENT_CENTER,
				-1,
				18,
				Color(1, 1, 1, clampf(dn_life[i] * 3.0, 0.0, 1.0))
			)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if (
			hud
			and not sim.finished
			and sim.pending_levels == 0
			and not get_tree().paused
			and not App.bot_mode
		):
			hud.open_pause()


func _smoke() -> void:
	for i in 40:
		await get_tree().process_frame
	if replay_mode:
		# Second phase: the replay played through the real scene must reproduce the recorded run.
		debug_advance(3000)
		var ref := Replay.run(sim.seed_value, sim.mod_id, sim.map_id, replay_ev, sim.tick)
		var ok: bool = sim.tick > 3000 and ref.state_hash() == sim.state_hash()
		print("REPLAY_SMOKE_%s ticks=%d" % ["OK" if ok else "MISMATCH", sim.tick])
		Sfx.shutdown()
		for i in 15:
			await get_tree().process_frame
		get_tree().quit(0 if ok else 1)
		return
	debug_advance(3600)  # 60 seconds of simulated bot input
	for i in 20:
		await get_tree().process_frame
	print(
		(
			"SMOKE_OK ticks=%d kills=%d level=%d hp=%d ecount=%d"
			% [sim.tick, sim.kills, sim.level, int(sim.hp), sim.ecount]
		)
	)
	App.start_replay(sim.seed_value, sim.mod_id, sim.map_id, Recorder.encode(rec.events))


## `-- --perf=SECONDS --stress=N`: measures frame times in a real window and prints a summary.
func _perf_frame(delta: float) -> void:
	_perf_t += delta
	if _perf_t < 2.0:  # warm-up
		sim_us = 0
		sim_steps = 0
		return
	_frames.append(delta * 1000.0)
	if _perf_t >= 2.0 + App.perf_secs:
		var sorted := _frames.duplicate()
		sorted.sort()
		var mean := 0.0
		for v in _frames:
			mean += v
		mean /= _frames.size()
		print(
			(
				(
					"PERF frames=%d fps_mean=%.1f frame_ms_mean=%.2f frame_ms_p95=%.2f frame_ms_max=%.2f "
					+ "sim_ms_per_tick=%.3f enemies_end=%d renderer=%s gpu=%s"
				)
				% [
					_frames.size(),
					1000.0 / mean,
					mean,
					sorted[int(sorted.size() * 0.95)],
					sorted[sorted.size() - 1],
					float(sim_us) / 1000.0 / maxf(1.0, sim_steps),
					sim.ecount,
					str(ProjectSettings.get_setting("rendering/renderer/rendering_method")),
					RenderingServer.get_video_adapter_name()
				]
			)
		)
		var parts := []
		for k in sim.prof:
			parts.append("%s=%.2f" % [k, sim.prof[k] / maxf(1.0, sim_steps)])
		print(
			(
				"PHASES(ms/tick incl. warmup) "
				+ ", ".join(parts)
				+ " gems=%d proj=%d" % [sim.gcount, sim.pcount]
			)
		)
		get_tree().quit()
