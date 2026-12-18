extends Node
## Autoload "Sfx": all audio is synthesized at boot (no audio files, so nothing to license).
## Bus layout: Master -> Music, SFX. Music generation yields between chunks so a loading bar can show.

signal progress(frac: float)
const RATE := 22050
const MRATE := 11025

var _sounds := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last := {}
var _music: AudioStreamPlayer
var ready_done := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")
	for i in 12:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)
	App.settings_changed.connect(apply_volumes)
	apply_volumes()


func apply_volumes() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, float(App.settings["master"]))))
	AudioServer.set_bus_volume_db(
		AudioServer.get_bus_index("Music"), linear_to_db(maxf(0.0001, float(App.settings["music"])))
	)
	AudioServer.set_bus_volume_db(
		AudioServer.get_bus_index("SFX"), linear_to_db(maxf(0.0001, float(App.settings["sfx"])))
	)


func build() -> void:
	_sounds["shoot"] = _tone(900, 500, 0.08, 1, 0.25)
	_sounds["hit"] = _tone(220, 90, 0.07, 3, 0.35)
	_sounds["kill"] = _tone(420, 120, 0.12, 2, 0.35)
	_sounds["gem"] = _tone(660, 1100, 0.07, 0, 0.3)
	_sounds["dash"] = _tone(700, 120, 0.18, 3, 0.3)
	_sounds["hurt"] = _tone(180, 60, 0.28, 2, 0.5)
	_sounds["pulse"] = _tone(300, 70, 0.3, 0, 0.5)
	_sounds["click"] = _tone(520, 520, 0.05, 1, 0.25)
	_sounds["boss"] = _tone(70, 40, 1.2, 2, 0.6)
	_sounds["level"] = _arp([523, 659, 784, 1046], 0.09, 0.4)
	_sounds["win"] = _arp([392, 523, 659, 784, 1046, 1318], 0.12, 0.45)
	_sounds["lose"] = _arp([330, 262, 220, 165], 0.18, 0.45)
	await _build_music()
	ready_done = true


func play(name: String, pitch_jitter := 0.0) -> void:
	if not _sounds.has(name):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(name, -1000)) < 45:
		return
	_last[name] = now
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _sounds[name]
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()


func play_music() -> void:
	if _music.stream != null and not _music.playing:
		_music.play()


func stop_music() -> void:
	_music.stop()


func _wave(kind: int, ph: float) -> float:
	var f := ph - floorf(ph)
	match kind:
		0:
			return sin(ph * TAU)
		1:
			return 1.0 if f < 0.5 else -1.0
		2:
			return f * 2.0 - 1.0
	return randf() * 2.0 - 1.0


func _to_stream(buf: PackedFloat32Array, rate: int, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.stereo = false
	s.data = bytes
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = buf.size()
	return s


func _tone(f0: float, f1: float, dur: float, kind: int, vol: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / n
		ph += lerpf(f0, f1, t) / RATE
		var env := minf(1.0, float(i) / 120.0) * (1.0 - t) * (1.0 - t)
		buf[i] = _wave(kind, ph) * env * vol
	return _to_stream(buf, RATE)


func _arp(freqs: Array, step: float, vol: float) -> AudioStreamWAV:
	var per := int(step * RATE)
	var buf := PackedFloat32Array()
	buf.resize(per * freqs.size() + per)
	var ph := 0.0
	for k in freqs.size():
		for i in per:
			var t := float(i) / per
			ph += float(freqs[k]) / RATE
			buf[k * per + i] += _wave(1, ph) * (1.0 - t) * vol * 0.6
	return _to_stream(buf, RATE)


func _build_music() -> void:
	# D minor pentatonic, 96 bpm, 4 bars of 4 beats looped.
	var bpm := 96.0
	var beat := int(MRATE * 60.0 / bpm)
	var total := beat * 16
	var buf := PackedFloat32Array()
	buf.resize(total)
	var bass := [73.4, 73.4, 55.0, 65.4, 73.4, 73.4, 82.4, 65.4]  # per 2 beats
	var scale := [293.7, 349.2, 392.0, 440.0, 523.3]
	var pat := [0, 2, 3, 2, 4, 3, 2, 1, 0, 2, 4, 3, 2, 1, 0, 1]  # per half-beat (32 steps use twice)
	var bph := 0.0
	for k in bass.size():
		for i in beat * 2:
			bph += float(bass[k]) / MRATE
			var t := float(i) / (beat * 2)
			buf[k * beat * 2 + i] += _wave(2, bph) * 0.16 * (1.0 - t * 0.6)
		progress.emit(0.1 + 0.4 * float(k + 1) / bass.size())
		await get_tree().process_frame
	var half := beat / 2
	var aph := 0.0
	for k in 32:
		var f: float = scale[pat[k % pat.size()]] * (2.0 if (k / 8) % 2 == 1 else 1.0)
		for i in half:
			aph += f / MRATE
			var t := float(i) / half
			buf[k * half + i] += _wave(1, aph) * 0.07 * (1.0 - t) * minf(1.0, i / 40.0)
		if k % 2 == 1:
			for i in mini(half, 600):
				buf[k * half + i] += (randf() * 2.0 - 1.0) * 0.05 * (1.0 - float(i) / 600.0)
		if k % 4 == 0:
			progress.emit(0.5 + 0.5 * float(k + 1) / 32.0)
			await get_tree().process_frame
	_music.stream = _to_stream(buf, MRATE, true)
