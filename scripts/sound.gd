extends AudioStreamPlayer

const RATE := 22050.0
var enabled := false
var in_game := false
var stage := 0
var _samples := 0
var _voices: Array[Vector3] = []


func _ready() -> void:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = RATE
	generator.buffer_length = .085
	stream = generator
	volume_db = -12.0


func toggle(value: bool) -> void:
	enabled = value
	if enabled:
		play()
	else:
		stop()
		_voices.clear()


func effect(name: String) -> void:
	if not enabled:
		return
	var voices := {
		"fire": Vector3(295, 64, .13), "hit": Vector3(147, 42, .20),
		"pickup": Vector3(449, 769, .16), "start": Vector3(190, 522, .22),
		"fail": Vector3(114, 28, .40), "clear": Vector3(260, 730, .31),
	}
	if voices.has(name):
		var shape: Vector3 = voices[name]
		_voices.append(Vector3(float(_samples), shape.x, shape.y))
		_voices.append(Vector3(float(_samples) + shape.z * RATE, 0, 0))


func _process(_delta: float) -> void:
	if not enabled:
		return
	var playback := get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	var frames := PackedVector2Array()
	var count := playback.get_frames_available()
	frames.resize(count)
	var beat_seconds := .57 - stage * .025
	for index in count:
		var time := _samples / RATE
		var beat := int(time / beat_seconds)
		var position := fposmod(time, beat_seconds)
		var value := 0.0
		if in_game:
			var bass := float([49.0, 58.27, 46.25, 41.2][floori(beat / 4.0) % 4])
			var note := fposmod(position, beat_seconds / 4)
			value += sin(time * bass * TAU) * exp(-note * 10.0) * .17
			value += sin(TAU * position * (49.0 + 80.0 * exp(-position * 20.0))) * exp(-position * 25.0) * .25
			value += sin(time * 880.0 * TAU) * exp(-fposmod(position + beat_seconds / 8, beat_seconds / 4) * 145.0) * .035
		for voice in range(0, _voices.size(), 2):
			var shape := _voices[voice]
			var end := _voices[voice + 1].x
			if _samples >= end:
				continue
			var progress := (_samples - shape.x) / (end - shape.x)
			var hz := lerpf(shape.y, shape.z, progress / 2.0)
			value += sin(TAU * hz * (_samples - shape.x) / RATE) * (1.0 - progress) * .24
		frames[index] = Vector2(value, value)
		_samples += 1
	for voice in range(_voices.size() - 2, -1, -2):
		if _samples >= _voices[voice + 1].x:
			_voices.remove_at(voice + 1)
			_voices.remove_at(voice)
	playback.push_buffer(frames)
