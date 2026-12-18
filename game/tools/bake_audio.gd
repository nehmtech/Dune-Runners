extends SceneTree
## Dev tool: regenerates assets/audio/*.wav from the procedural synth.
##   godot --headless --path game -s tools/bake_audio.gd && godot --headless --path game --import


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("res://assets/audio")
	var sounds := SfxSynth.all_sounds()
	for n: String in sounds:
		var stream: AudioStreamWAV = sounds[n]
		var err := stream.save_to_wav("res://assets/audio/%s.wav" % n)
		print("baked %s (%d bytes) err=%d" % [n, stream.data.size(), err])
	quit(0)
