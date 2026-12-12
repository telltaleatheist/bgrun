extends Node
# Test scene: asks for fullscreen, plays a tone, quits after 8 s.
func _ready():
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	DisplayServer.window_move_to_foreground()
	var gen := AudioStreamGenerator.new()
	var pl := AudioStreamPlayer.new()
	pl.stream = gen
	add_child(pl)
	pl.play()
	var pb: AudioStreamGeneratorPlayback = pl.get_stream_playback()
	for i in 22050:
		var v := sin(i * 440.0 * TAU / gen.mix_rate) * 0.3
		pb.push_frame(Vector2(v, v))
	print("godot test scene: mode=", DisplayServer.window_get_mode(), " driver=", AudioServer.get_driver_name())
	await get_tree().create_timer(8.0).timeout
	get_tree().quit()
