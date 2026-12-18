class_name Recorder
extends RefCounted
## Records the input stream of a run (run-length encoded: only changes are stored).
## Event record = 5 ints: [tick, kind, a, b, c]. kind 0 = input (mx, my, dash); kind 1 = upgrade choice (idx).

var events := PackedInt32Array()
var _first := true
var _mx := 0
var _my := 0
var _dash := 0


func record_input(tick: int, mx: int, my: int, dash: bool) -> void:
	var d := 1 if dash else 0
	if _first or mx != _mx or my != _my or d != _dash:
		_first = false
		_mx = mx
		_my = my
		_dash = d
		events.append(tick)
		events.append(0)
		events.append(mx)
		events.append(my)
		events.append(d)


func record_choice(tick: int, idx: int) -> void:
	events.append(tick)
	events.append(1)
	events.append(idx)
	events.append(0)
	events.append(0)


static func hash_run(seed_value: int, mod_id: String, map_id: int, ev: PackedInt32Array) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(("%d|%s|%d|" % [seed_value, mod_id, map_id]).to_utf8_buffer())
	if not ev.is_empty():
		ctx.update(ev.to_byte_array())
	return ctx.finish().hex_encode()


## Compact transport format: gzip of the little-endian int32 event stream, base64 encoded.
static func encode(ev: PackedInt32Array) -> String:
	if ev.is_empty():
		return ""
	return Marshalls.raw_to_base64(ev.to_byte_array().compress(FileAccess.COMPRESSION_GZIP))


static func decode(text: String) -> PackedInt32Array:
	if text == "":
		return PackedInt32Array()
	var valid := RegEx.create_from_string("^[A-Za-z0-9+/]+={0,2}$")
	if valid.search(text) == null or text.length() % 4 != 0:
		return PackedInt32Array()
	var raw := Marshalls.base64_to_raw(text)
	if raw.size() < 18 or raw[0] != 0x1f or raw[1] != 0x8b:  # not a gzip stream
		return PackedInt32Array()
	var bytes := raw.decompress_dynamic(8 * 1024 * 1024, FileAccess.COMPRESSION_GZIP)
	return bytes.to_int32_array()
