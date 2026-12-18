class_name Sim
extends RefCounted
## Deterministic fixed-step simulation. No nodes, no engine RNG, no wall-clock: the same
## (seed, modifier, map, input stream) always yields the same run. Rendering reads its state.

const DT := 1.0 / 60.0
const BOSS_TICK := 18000  # 5:00
const MAX_TICK := 18000 + 5400
const MAX_ENEMIES := 1200
const MAX_PROJ := 600
const MAX_GEMS := 1200
const PLAYER_R := 12.0
const BASE_SPEED := 230.0
const DASH_SPEED := 760.0
const DASH_TIME := 0.16
const DASH_CD := 1.3
const BASE_HP := 100.0
const MAX_EVENTS := 8192

enum Ev { HIT, KILL, HURT, SHOT, DASH, GEM, LEVEL, PULSE, BOSS, WIN, DEAD, SPIT, BLADE }
enum Pk { DART, SPEAR, SPIT, ORB }

# --- config / status
var seed_value := 0
var mod_id := "none"
var map_id := 0
var arena_r := 1800.0
var use_grid := true
var god := false
## Optimization knobs (see docs/optimization-log.md). Defaults are the shipped values.
var cell := 48.0
var stagger := true
var profile := false
var prof := {}
var tick := 0
var finished := false
var won := false
var kills := 0
var level := 1
var xp := 0.0
var xp_need := 14.0
var next_eid := 1

# --- player
var pos := Vector2.ZERO
var facing := Vector2.RIGHT
var hp := BASE_HP
var max_hp := BASE_HP
var invuln := 0.0
var dash_t := 0.0
var dash_cd_t := 0.0
var dash_dir := Vector2.RIGHT
var regen := 0.0
var armor := 0.0
var dmg_mult := 1.0
var rate_mult := 1.0
var speed_mult := 1.0
var pickup_r := 70.0
var xp_mult := 1.0
var dashcd_mult := 1.0
var pierce_bonus := 0
var w_level: Array[int] = [1, 0, 0, 0]
var w_t: Array[float] = [0.3, 0.0, 0.0, 0.0]
var u_level: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
var blade_angle := 0.0

# --- level-up
var pending_levels := 0
var offers: Array[int] = []
var offer_log: Array = []

# --- modifier multipliers
var m_espeed := 1.0
var m_ehp := 1.0
var m_xp := 1.0
var spawn_mult := 1.0

# --- RNG streams (only these two draw randomness)
var rng_spawn: Rng
var rng_up: Rng
var spawn_acc := 0.0
var boss_spawned := false

# --- cached typed defs (hot path)
var d_hp := PackedFloat32Array()
var d_speed := PackedFloat32Array()
var d_rad := PackedFloat32Array()
var d_dmg := PackedFloat32Array()
var d_xp := PackedInt32Array()

# --- enemies (structure of arrays)
var ecount := 0
var epx := PackedFloat32Array()
var epy := PackedFloat32Array()
var ehp := PackedFloat32Array()
var etype := PackedInt32Array()
var erad := PackedFloat32Array()
var eid := PackedInt32Array()
var ekx := PackedFloat32Array()
var eky := PackedFloat32Array()
var et1 := PackedFloat32Array()
var et2 := PackedFloat32Array()
var eblade := PackedFloat32Array()
var eflash := PackedFloat32Array()
var edead := PackedByteArray()

# --- projectiles
var pcount := 0
var prx := PackedFloat32Array()
var pry := PackedFloat32Array()
var pvx := PackedFloat32Array()
var pvy := PackedFloat32Array()
var pdmg := PackedFloat32Array()
var ppierce := PackedInt32Array()
var plife := PackedFloat32Array()
var pkind := PackedInt32Array()
var phit := PackedInt32Array()

# --- gems
var gcount := 0
var gx := PackedFloat32Array()
var gy := PackedFloat32Array()
var gv := PackedInt32Array()

# --- spatial grid
var gw := 1
var gridoff := 0.0
var cell_head := PackedInt32Array()
var next_e := PackedInt32Array()

# --- events for the view: flat records of 4 floats [kind, x, y, value]
var events := PackedFloat32Array()


func setup(p_seed: int, p_mod: String = "none", p_map: int = 0) -> void:
	seed_value = p_seed
	mod_id = p_mod if Defs.MODS.has(p_mod) else "none"
	map_id = clampi(p_map, 0, Defs.MAPS.size() - 1)
	var m: Dictionary = Defs.MODS[mod_id]
	var mp: Dictionary = Defs.MAPS[map_id]
	arena_r = mp["radius"]
	m_espeed = m["enemy_speed"]
	m_ehp = m["enemy_hp"]
	m_xp = m["xp"]
	spawn_mult = float(m["spawn"]) * float(mp["spawn"])
	max_hp = BASE_HP * float(m["player_hp"])
	hp = max_hp
	dmg_mult = m["dmg"]
	rng_spawn = Rng.new(p_seed ^ 0x5DEECE66D)
	rng_up = Rng.new(p_seed * 31 + 7)
	d_hp = PackedFloat32Array(Defs.E_HP)
	d_speed = PackedFloat32Array(Defs.E_SPEED)
	d_rad = PackedFloat32Array(Defs.E_RADIUS)
	d_dmg = PackedFloat32Array(Defs.E_DMG)
	d_xp = PackedInt32Array(Defs.E_XP)
	epx.resize(MAX_ENEMIES)
	epy.resize(MAX_ENEMIES)
	ehp.resize(MAX_ENEMIES)
	ekx.resize(MAX_ENEMIES)
	eky.resize(MAX_ENEMIES)
	et1.resize(MAX_ENEMIES)
	et2.resize(MAX_ENEMIES)
	eblade.resize(MAX_ENEMIES)
	eflash.resize(MAX_ENEMIES)
	etype.resize(MAX_ENEMIES)
	erad.resize(MAX_ENEMIES)
	eid.resize(MAX_ENEMIES)
	edead.resize(MAX_ENEMIES)
	next_e.resize(MAX_ENEMIES)
	prx.resize(MAX_PROJ)
	pry.resize(MAX_PROJ)
	pvx.resize(MAX_PROJ)
	pvy.resize(MAX_PROJ)
	pdmg.resize(MAX_PROJ)
	plife.resize(MAX_PROJ)
	ppierce.resize(MAX_PROJ)
	pkind.resize(MAX_PROJ)
	phit.resize(MAX_PROJ * 3)
	gx.resize(MAX_GEMS)
	gy.resize(MAX_GEMS)
	gv.resize(MAX_GEMS)
	gw = int(2.0 * (arena_r + 200.0) / cell) + 2
	gridoff = arena_r + 200.0
	cell_head.resize(gw * gw)
	cell_head.fill(-1)
	xp_need = _xp_need(1)


func _xp_need(lv: int) -> float:
	return 8.0 + 6.0 * lv + 0.6 * lv * lv


func _emit(kind: int, x: float, y: float, v: float = 0.0) -> void:
	if events.size() < MAX_EVENTS * 4:
		events.append(float(kind))
		events.append(x)
		events.append(y)
		events.append(v)


# ---------------------------------------------------------------- step
func step(mx: int, my: int, dash: bool) -> void:
	if finished or pending_levels > 0:
		return
	tick += 1
	if profile:
		_step_profiled(mx, my, dash)
	else:
		_update_player(mx, my, dash)
		_director()
		_build_grid()
		_update_enemies()
		_update_weapons()
		_update_projectiles()
		_compact_enemies()
		_update_gems()
	if tick >= MAX_TICK and not finished:
		finished = true


func _step_profiled(mx: int, my: int, dash: bool) -> void:
	var t := Time.get_ticks_usec()
	_update_player(mx, my, dash)
	t = _lap("player", t)
	_director()
	t = _lap("director", t)
	_build_grid()
	t = _lap("grid", t)
	_update_enemies()
	t = _lap("enemies", t)
	_update_weapons()
	t = _lap("weapons", t)
	_update_projectiles()
	t = _lap("projectiles", t)
	_compact_enemies()
	_update_gems()
	_lap("compact+gems", t)


func _lap(name: String, t0: int) -> int:
	var now := Time.get_ticks_usec()
	prof[name] = float(prof.get(name, 0.0)) + (now - t0) / 1000.0
	return now


func _update_player(mx: int, my: int, dash: bool) -> void:
	var dir := Vector2(mx, my) / 100.0
	if dir.length_squared() > 1.0:
		dir = dir.normalized()
	if dir.length_squared() > 0.01:
		facing = dir.normalized()
	if dash and dash_cd_t <= 0.0 and dash_t <= 0.0 and dir.length_squared() > 0.01:
		dash_t = DASH_TIME
		dash_dir = facing
		dash_cd_t = DASH_CD * dashcd_mult
		invuln = maxf(invuln, DASH_TIME + 0.06)
		_emit(Ev.DASH, pos.x, pos.y)
	if dash_t > 0.0:
		pos += dash_dir * DASH_SPEED * DT
		dash_t -= DT
	else:
		pos += dir * BASE_SPEED * speed_mult * DT
	dash_cd_t = maxf(0.0, dash_cd_t - DT)
	invuln = maxf(0.0, invuln - DT)
	var lim := arena_r - 20.0
	if pos.length_squared() > lim * lim:
		pos = pos.normalized() * lim
	if regen > 0.0:
		hp = minf(max_hp, hp + regen * DT)
	if god:
		hp = max_hp


func _director() -> void:
	var t := tick * DT
	var post_boss := tick > BOSS_TICK
	var rate := (0.8 + t * 0.035) * spawn_mult
	if post_boss:
		rate *= 0.3
	spawn_acc += rate * DT
	while spawn_acc >= 1.0:
		spawn_acc -= 1.0
		_spawn_one(t)
	if tick % 3600 == 0 and tick > 0 and tick < BOSS_TICK:
		for k in int(14 * spawn_mult):
			_spawn_one(t)
	if tick == BOSS_TICK and not boss_spawned:
		boss_spawned = true
		var a := rng_spawn.randf() * TAU
		_add_enemy(Defs.E_BOSS, pos.x + cos(a) * 520.0, pos.y + sin(a) * 520.0)
		_emit(Ev.BOSS, pos.x, pos.y)


func _spawn_one(t: float) -> void:
	# Always draws exactly 3 values so the stream never depends on caps or position.
	var roll := rng_spawn.randf()
	var ang := rng_spawn.randf() * TAU
	var dist := 540.0 + rng_spawn.randf() * 80.0
	var w0 := 10.0
	var w1 := 6.0 if t >= 30.0 else 0.0
	var w3 := 3.0 if t >= 90.0 else 0.0
	var w2 := 2.5 if t >= 150.0 else 0.0
	var r := roll * (w0 + w1 + w2 + w3)
	var type := Defs.E_SCARAB
	if r >= w0 + w1 + w2:
		type = Defs.E_SPITTER
	elif r >= w0 + w1:
		type = Defs.E_BRUTE
	elif r >= w0:
		type = Defs.E_JACKAL
	var x := pos.x + cos(ang) * dist
	var y := pos.y + sin(ang) * dist
	var v := Vector2(x, y)
	var lim := arena_r - 30.0
	if v.length_squared() > lim * lim:
		v = v.normalized() * lim
	_add_enemy(type, v.x, v.y)


func _add_enemy(type: int, x: float, y: float) -> int:
	if ecount >= MAX_ENEMIES:
		return -1
	var i := ecount
	ecount += 1
	epx[i] = x
	epy[i] = y
	ehp[i] = d_hp[type] * m_ehp * (1.0 + tick * DT / 120.0) if type != Defs.E_BOSS else d_hp[type]
	etype[i] = type
	erad[i] = d_rad[type]
	eid[i] = next_eid
	next_eid += 1
	ekx[i] = 0.0
	eky[i] = 0.0
	et1[i] = 3.0 if type == Defs.E_BOSS else 1.0 + float(i % 7) * 0.2
	et2[i] = 2.0
	eblade[i] = 0.0
	eflash[i] = 0.0
	edead[i] = 0
	return i


## Benchmark helper: fills the arena with n enemies in a ring around the player.
func stress_fill(n: int) -> void:
	for k in n:
		var a := float(k) * 2.399963
		var d := 120.0 + 380.0 * fmod(float(k) * 0.618034, 1.0)
		_add_enemy(k % 3, pos.x + cos(a) * d, pos.y + sin(a) * d)
		if k % 9 == 0:
			etype[ecount - 1] = Defs.E_BRUTE
			ehp[ecount - 1] = 1.0e9


func _cell_of(x: float, y: float) -> int:
	var cx := clampi(int((x + arena_r + 200.0) / cell), 0, gw - 1)
	var cy := clampi(int((y + arena_r + 200.0) / cell), 0, gw - 1)
	return cy * gw + cx


func _build_grid() -> void:
	if not use_grid:
		return
	cell_head.fill(-1)
	for i in ecount:
		if edead[i] == 0:
			var c := _cell_of(epx[i], epy[i])
			next_e[i] = cell_head[c]
			cell_head[c] = i


func _update_enemies() -> void:
	var px := pos.x
	var py := pos.y
	for i in ecount:
		if edead[i] == 1:
			continue
		var type := etype[i]
		var x := epx[i]
		var y := epy[i]
		var dx := px - x
		var dy := py - y
		var d := sqrt(dx * dx + dy * dy)
		var inv := 1.0 / maxf(d, 0.001)
		var nx := dx * inv
		var ny := dy * inv
		var sp := d_speed[type] * m_espeed
		var mvx := nx * sp
		var mvy := ny * sp
		if type == Defs.E_SPITTER:
			if d < 220.0:
				mvx = -nx * sp * 0.8
				mvy = -ny * sp * 0.8
			elif d < 300.0:
				mvx = -ny * sp * 0.6
				mvy = nx * sp * 0.6
			et1[i] -= DT
			if et1[i] <= 0.0 and d < 560.0:
				et1[i] = 2.4
				_add_proj(Pk.SPIT, x, y, nx * 250.0, ny * 250.0, 6.0, 0, 3.0)
				_emit(Ev.SPIT, x, y)
		elif type == Defs.E_BOSS:
			et1[i] -= DT
			et2[i] -= DT
			if et1[i] <= 0.0:
				et1[i] = 7.0
				for k in 8:
					var a := TAU * k / 8.0
					_add_enemy(Defs.E_SCARAB, x + cos(a) * 70.0, y + sin(a) * 70.0)
			if et2[i] <= 0.0:
				et2[i] = 4.5
				var off := float(tick) * 0.013
				for k in 14:
					var a2 := off + TAU * k / 14.0
					_add_proj(Pk.ORB, x, y, cos(a2) * 210.0, sin(a2) * 210.0, 10.0, 0, 4.0)
		x += (mvx + ekx[i]) * DT
		y += (mvy + eky[i]) * DT
		ekx[i] *= 0.88
		eky[i] *= 0.88
		eflash[i] = maxf(0.0, eflash[i] - DT)
		eblade[i] = maxf(0.0, eblade[i] - DT)
		# separation (staggered: each enemy resolves overlaps every other tick, at double strength)
		var ri := d_rad[type]
		var sep_k := 0.25
		if stagger:
			sep_k = 0.5
		if stagger and (i + tick) % 2 == 1:
			pass
		elif use_grid:
			var cx := int((x + gridoff) / cell)
			var cy := int((y + gridoff) / cell)
			if cx < 1:
				cx = 1
			elif cx > gw - 2:
				cx = gw - 2
			if cy < 1:
				cy = 1
			elif cy > gw - 2:
				cy = gw - 2
			var base := (cy - 1) * gw + cx - 1
			for row in 3:
				var rb := base + row * gw
				for col in 3:
					var j := cell_head[rb + col]
					while j != -1:
						if j != i:
							var ddx := x - epx[j]
							var ddy := y - epy[j]
							var rs := ri + erad[j]
							var dd2 := ddx * ddx + ddy * ddy
							if dd2 < rs * rs and dd2 > 0.0001:
								var dd := sqrt(dd2)
								var push := (rs - dd) * sep_k / dd
								x += ddx * push
								y += ddy * push
						j = next_e[j]
		else:
			for j in ecount:
				if j != i and edead[j] == 0:
					var ddx2 := x - epx[j]
					var ddy2 := y - epy[j]
					var rs2 := ri + erad[j]
					var dd22 := ddx2 * ddx2 + ddy2 * ddy2
					if dd22 < rs2 * rs2 and dd22 > 0.0001:
						var dd2r := sqrt(dd22)
						var push2 := (rs2 - dd2r) * sep_k / dd2r
						x += ddx2 * push2
						y += ddy2 * push2
		epx[i] = x
		epy[i] = y
		if d < ri + PLAYER_R:
			_hurt_player(d_dmg[type])


func _hurt_player(amount: float) -> void:
	if invuln > 0.0 or finished:
		return
	var amt := maxf(1.0, amount - armor)
	hp -= amt
	invuln = 0.7
	_emit(Ev.HURT, pos.x, pos.y, amt)
	if hp <= 0.0 and not god:
		hp = 0.0
		finished = true
		_emit(Ev.DEAD, pos.x, pos.y)


func _add_proj(
	kind: int, x: float, y: float, vx: float, vy: float, dmg: float, pierce: int, life: float
) -> void:
	if pcount >= MAX_PROJ:
		return
	var i := pcount
	pcount += 1
	prx[i] = x
	pry[i] = y
	pvx[i] = vx
	pvy[i] = vy
	pdmg[i] = dmg
	ppierce[i] = pierce
	plife[i] = life
	pkind[i] = kind
	phit[i * 3] = 0
	phit[i * 3 + 1] = 0
	phit[i * 3 + 2] = 0


func _nearest_enemy() -> int:
	var best := -1
	var bd := 1.0e12
	for i in ecount:
		if edead[i] == 0:
			var dx := epx[i] - pos.x
			var dy := epy[i] - pos.y
			var d2 := dx * dx + dy * dy
			if d2 < bd:
				bd = d2
				best = i
	return best


func _damage_enemy(j: int, dmg: float, dirx: float, diry: float, knock: float) -> void:
	if edead[j] == 1:
		return
	ehp[j] -= dmg
	eflash[j] = 0.1
	if etype[j] != Defs.E_BOSS:
		ekx[j] += dirx * knock
		eky[j] += diry * knock
	_emit(Ev.HIT, epx[j], epy[j], dmg)
	if ehp[j] <= 0.0:
		_kill(j)


func _kill(j: int) -> void:
	edead[j] = 1
	kills += 1
	var type := etype[j]
	_emit(Ev.KILL, epx[j], epy[j], float(type))
	if type == Defs.E_BOSS:
		won = true
		finished = true
		_emit(Ev.WIN, epx[j], epy[j])
		return
	if gcount < MAX_GEMS:
		gx[gcount] = epx[j]
		gy[gcount] = epy[j]
		gv[gcount] = d_xp[type]
		gcount += 1
	else:
		_gain_xp(float(d_xp[type]))


func _update_weapons() -> void:
	var dt := DT
	# Sun Darts
	w_t[0] -= dt
	if w_t[0] <= 0.0 and ecount > 0:
		var tgt := _nearest_enemy()
		if tgt >= 0:
			var lv := w_level[0]
			w_t[0] = 0.62 * (1.0 - 0.07 * (lv - 1)) / rate_mult
			var dir := Vector2(epx[tgt] - pos.x, epy[tgt] - pos.y).normalized()
			var n := 1 + (1 if lv >= 3 else 0) + (1 if lv >= 5 else 0)
			var dmg := (7.0 + 2.5 * lv) * dmg_mult
			for k in n:
				var spread := (k - (n - 1) * 0.5) * 0.16
				var v := dir.rotated(spread) * 520.0
				_add_proj(Pk.DART, pos.x, pos.y, v.x, v.y, dmg, pierce_bonus, 1.1)
			_emit(Ev.SHOT, pos.x, pos.y)
	elif w_t[0] <= 0.0:
		w_t[0] = 0.1
	# Whirling Blades
	if w_level[1] > 0:
		var lv1 := w_level[1]
		blade_angle += dt * (3.0 + 0.4 * lv1) * (0.6 + 0.4 * rate_mult)
		var n1 := 1 + lv1
		var rad := 78.0 + 3.0 * lv1
		var bdmg := (4.0 + 2.0 * lv1) * dmg_mult
		for k in n1:
			var a := blade_angle + TAU * k / n1
			_blade_hit(pos.x + cos(a) * rad, pos.y + sin(a) * rad, cos(a), sin(a), bdmg)
	# Dune Pulse
	if w_level[2] > 0:
		w_t[2] -= dt
		if w_t[2] <= 0.0:
			var lv2 := w_level[2]
			w_t[2] = maxf(1.2, 3.4 - 0.25 * lv2) / rate_mult
			var pr := 120.0 + 18.0 * lv2
			var pd := (10.0 + 4.0 * lv2) * dmg_mult
			for j in ecount:
				if edead[j] == 0:
					var dx := epx[j] - pos.x
					var dy := epy[j] - pos.y
					var d2 := dx * dx + dy * dy
					if d2 < (pr + d_rad[etype[j]]) * (pr + d_rad[etype[j]]):
						var d := maxf(sqrt(d2), 0.001)
						_damage_enemy(j, pd, dx / d, dy / d, 420.0)
			_emit(Ev.PULSE, pos.x, pos.y, pr)
	# Heat Spear
	if w_level[3] > 0:
		w_t[3] -= dt
		if w_t[3] <= 0.0:
			var lv3 := w_level[3]
			w_t[3] = 1.6 / rate_mult
			var sd := (22.0 + 8.0 * lv3) * dmg_mult
			_add_proj(Pk.SPEAR, pos.x, pos.y, facing.x * 800.0, facing.y * 800.0, sd, 99, 0.7)
			if lv3 >= 3:
				_add_proj(Pk.SPEAR, pos.x, pos.y, -facing.x * 800.0, -facing.y * 800.0, sd, 99, 0.7)
			_emit(Ev.SHOT, pos.x, pos.y)


func _blade_hit(bx: float, by: float, dirx: float, diry: float, dmg: float) -> void:
	if use_grid:
		var cx := clampi(int((bx + arena_r + 200.0) / cell), 0, gw - 1)
		var cy := clampi(int((by + arena_r + 200.0) / cell), 0, gw - 1)
		for gyy in range(maxi(cy - 1, 0), mini(cy + 2, gw)):
			for gxx in range(maxi(cx - 1, 0), mini(cx + 2, gw)):
				var j := cell_head[gyy * gw + gxx]
				while j != -1:
					if edead[j] == 0 and eblade[j] <= 0.0:
						var dx := epx[j] - bx
						var dy := epy[j] - by
						var rr := d_rad[etype[j]] + 14.0
						if dx * dx + dy * dy < rr * rr:
							eblade[j] = 0.3
							_damage_enemy(j, dmg, dirx, diry, 160.0)
					j = next_e[j]
	else:
		for j in ecount:
			if edead[j] == 0 and eblade[j] <= 0.0:
				var dx2 := epx[j] - bx
				var dy2 := epy[j] - by
				var rr2 := d_rad[etype[j]] + 14.0
				if dx2 * dx2 + dy2 * dy2 < rr2 * rr2:
					eblade[j] = 0.3
					_damage_enemy(j, dmg, dirx, diry, 160.0)


func _update_projectiles() -> void:
	var i := pcount - 1
	while i >= 0:
		var x := prx[i] + pvx[i] * DT
		var y := pry[i] + pvy[i] * DT
		prx[i] = x
		pry[i] = y
		plife[i] -= DT
		var remove := plife[i] <= 0.0
		var kind := pkind[i]
		if not remove:
			if kind == Pk.SPIT or kind == Pk.ORB:
				var dx := pos.x - x
				var dy := pos.y - y
				var rr := PLAYER_R + (6.0 if kind == Pk.SPIT else 9.0)
				if dx * dx + dy * dy < rr * rr:
					_hurt_player(pdmg[i])
					remove = true
			else:
				remove = _proj_vs_enemies(i, x, y, 5.0 if kind == Pk.DART else 12.0)
		if remove:
			var last := pcount - 1
			if i != last:
				prx[i] = prx[last]
				pry[i] = pry[last]
				pvx[i] = pvx[last]
				pvy[i] = pvy[last]
				pdmg[i] = pdmg[last]
				ppierce[i] = ppierce[last]
				plife[i] = plife[last]
				pkind[i] = pkind[last]
				phit[i * 3] = phit[last * 3]
				phit[i * 3 + 1] = phit[last * 3 + 1]
				phit[i * 3 + 2] = phit[last * 3 + 2]
			pcount -= 1
		i -= 1


## Returns true if the projectile should be removed.
func _proj_vs_enemies(pi: int, x: float, y: float, pr: float) -> bool:
	var h0 := phit[pi * 3]
	var h1 := phit[pi * 3 + 1]
	var h2 := phit[pi * 3 + 2]
	var vl := maxf(sqrt(pvx[pi] * pvx[pi] + pvy[pi] * pvy[pi]), 0.001)
	var dirx := pvx[pi] / vl
	var diry := pvy[pi] / vl
	var knock := 90.0
	if use_grid:
		var cx := clampi(int((x + arena_r + 200.0) / cell), 0, gw - 1)
		var cy := clampi(int((y + arena_r + 200.0) / cell), 0, gw - 1)
		for gyy in range(maxi(cy - 1, 0), mini(cy + 2, gw)):
			for gxx in range(maxi(cx - 1, 0), mini(cx + 2, gw)):
				var j := cell_head[gyy * gw + gxx]
				while j != -1:
					if edead[j] == 0:
						var id := eid[j]
						if id != h0 and id != h1 and id != h2:
							var dx := epx[j] - x
							var dy := epy[j] - y
							var rr := d_rad[etype[j]] + pr
							if dx * dx + dy * dy < rr * rr:
								_damage_enemy(j, pdmg[pi], dirx, diry, knock)
								h2 = h1
								h1 = h0
								h0 = id
								ppierce[pi] -= 1
								if ppierce[pi] < 0:
									phit[pi * 3] = h0
									return true
					j = next_e[j]
	else:
		for j in ecount:
			if edead[j] == 0:
				var id2 := eid[j]
				if id2 != h0 and id2 != h1 and id2 != h2:
					var dx2 := epx[j] - x
					var dy2 := epy[j] - y
					var rr2 := d_rad[etype[j]] + pr
					if dx2 * dx2 + dy2 * dy2 < rr2 * rr2:
						_damage_enemy(j, pdmg[pi], dirx, diry, knock)
						h2 = h1
						h1 = h0
						h0 = id2
						ppierce[pi] -= 1
						if ppierce[pi] < 0:
							phit[pi * 3] = h0
							return true
	phit[pi * 3] = h0
	phit[pi * 3 + 1] = h1
	phit[pi * 3 + 2] = h2
	return false


func _compact_enemies() -> void:
	var w := 0
	for i in ecount:
		if edead[i] == 0:
			if w != i:
				epx[w] = epx[i]
				epy[w] = epy[i]
				ehp[w] = ehp[i]
				etype[w] = etype[i]
				erad[w] = erad[i]
				eid[w] = eid[i]
				ekx[w] = ekx[i]
				eky[w] = eky[i]
				et1[w] = et1[i]
				et2[w] = et2[i]
				eblade[w] = eblade[i]
				eflash[w] = eflash[i]
			edead[w] = 0
			w += 1
	ecount = w


func _update_gems() -> void:
	var i := gcount - 1
	var pr2 := pickup_r * pickup_r
	while i >= 0:
		var dx := pos.x - gx[i]
		var dy := pos.y - gy[i]
		var d2 := dx * dx + dy * dy
		if d2 < 256.0:
			_gain_xp(float(gv[i]))
			_emit(Ev.GEM, gx[i], gy[i])
			var last := gcount - 1
			gx[i] = gx[last]
			gy[i] = gy[last]
			gv[i] = gv[last]
			gcount -= 1
		elif d2 < pr2:
			var d := sqrt(d2)
			var sp := 380.0 + (pickup_r - d) * 3.0
			gx[i] += dx / d * sp * DT
			gy[i] += dy / d * sp * DT
		i -= 1


func _gain_xp(v: float) -> void:
	xp += v * xp_mult * m_xp
	while xp >= xp_need:
		xp -= xp_need
		level += 1
		xp_need = _xp_need(level)
		pending_levels += 1
		hp = minf(max_hp, hp + max_hp * 0.1)
		_emit(Ev.LEVEL, pos.x, pos.y, float(level))
	if pending_levels > 0 and offers.is_empty():
		_roll_offers()


func _roll_offers() -> void:
	var cand: Array[int] = []
	for id in 10:
		if u_level[id] < Defs.U_MAX:
			cand.append(id)
	for w in 4:
		if w_level[w] < Defs.W_MAX:
			cand.append(10 + w)
	offers.clear()
	for k in 3:
		if cand.is_empty():
			offers.append(Defs.OFFER_HEAL)
		else:
			var idx := rng_up.randi_range(0, cand.size() - 1)
			offers.append(cand[idx])
			cand.remove_at(idx)
	offer_log.append(offers.duplicate())


func choose(idx: int) -> void:
	if pending_levels <= 0 or idx < 0 or idx >= offers.size():
		return
	_apply_offer(offers[idx])
	pending_levels -= 1
	offers.clear()
	if pending_levels > 0:
		_roll_offers()


func _apply_offer(id: int) -> void:
	if id >= 10 and id < 14:
		w_level[id - 10] = mini(w_level[id - 10] + 1, Defs.W_MAX)
		return
	if id == Defs.OFFER_HEAL:
		hp = minf(max_hp, hp + 40.0)
		return
	u_level[id] += 1
	match id:
		0:
			dmg_mult += 0.15
		1:
			rate_mult += 0.12
		2:
			speed_mult += 0.10
		3:
			max_hp += 25.0
			hp = minf(max_hp, hp + 25.0)
		4:
			pickup_r *= 1.3
		5:
			xp_mult += 0.15
		6:
			dashcd_mult *= 0.88
		7:
			pierce_bonus += 1
		8:
			regen += 0.6
		9:
			armor += 1.0


func offer_title(id: int) -> String:
	if id >= 10 and id < 14:
		var w := id - 10
		return ("New: " if w_level[w] == 0 else "Upgrade: ") + Defs.W_NAME[w]
	if id == Defs.OFFER_HEAL:
		return "Second Wind"
	return Defs.U_NAME[id]


func offer_desc(id: int) -> String:
	if id >= 10 and id < 14:
		return Defs.W_DESC[id - 10]
	if id == Defs.OFFER_HEAL:
		return "Restore 40 HP"
	return Defs.U_DESC[id]


func hp_left() -> int:
	return int(ceil(hp))


func score() -> int:
	return Defs.score_formula(kills, tick, level, won, hp_left())


func state_hash() -> String:
	var a := PackedFloat64Array(
		[
			tick,
			pos.x,
			pos.y,
			hp,
			kills,
			level,
			ecount,
			xp,
			gcount,
			pcount,
			rng_spawn.state,
			rng_up.state,
			dmg_mult,
			next_eid
		]
	)
	var sx := 0.0
	for i in ecount:
		sx += epx[i] * 3.0 + epy[i] * 7.0 + ehp[i]
	a.append(sx)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(a.to_byte_array())
	return ctx.finish().hex_encode()
