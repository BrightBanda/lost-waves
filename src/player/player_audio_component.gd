## Procedural player audio: a looping breathing bed and a warning beep loop.
## No external assets are required. The component binds to the player's
## SuitComponent through the `player_suit` group and reacts to its warnings.
##
## See docs/SUIT_HEALTH.md.
class_name PlayerAudioComponent
extends Node

@export_range(-60.0, 0.0) var breathing_volume_db: float = -18.0
@export_range(-60.0, 0.0) var low_oxygen_volume_db: float = -9.0
@export_range(-60.0, 0.0) var warning_volume_db: float = -10.0

## True while the suit has at least one warning.
var warning_active: bool = false

var _breathing: AudioStreamPlayer
var _warning: AudioStreamPlayer
var _suit: SuitComponent
var _silent: bool = false


func _ready() -> void:
	_silent = DisplayServer.get_name() == "headless"

	_breathing = AudioStreamPlayer.new()
	_breathing.name = "Breathing"
	_breathing.stream = _make_breathing_stream()
	_breathing.volume_db = breathing_volume_db
	add_child(_breathing)

	_warning = AudioStreamPlayer.new()
	_warning.name = "Warning"
	_warning.stream = _make_warning_stream()
	_warning.volume_db = warning_volume_db
	add_child(_warning)

	if not _silent:
		_breathing.play()

	_bind_suit()


func _process(_delta: float) -> void:
	if _suit == null:
		_bind_suit()


func has_streams() -> bool:
	return (
		_breathing != null
		and _breathing.stream != null
		and _warning != null
		and _warning.stream != null
	)


func is_warning_active() -> bool:
	return warning_active


func _bind_suit() -> void:
	var node := get_tree().get_first_node_in_group("player_suit")
	if not node is SuitComponent:
		return
	_suit = node
	if not _suit.suit_changed.is_connected(_on_suit_changed):
		_suit.suit_changed.connect(_on_suit_changed)
	if not _suit.warnings_changed.is_connected(_on_warnings_changed):
		_suit.warnings_changed.connect(_on_warnings_changed)
	_on_suit_changed()
	_on_warnings_changed(_suit.get_warnings())


func _on_suit_changed() -> void:
	if _suit == null or _suit.definition == null or _breathing == null:
		return
	var low := _suit.oxygen <= _suit.definition.low_oxygen_threshold
	_breathing.volume_db = low_oxygen_volume_db if low else breathing_volume_db
	_breathing.pitch_scale = 1.12 if low else 1.0


func _on_warnings_changed(warnings: Array) -> void:
	var next := not warnings.is_empty()
	if next == warning_active:
		return
	warning_active = next
	if _warning == null:
		return
	if warning_active:
		if not _silent and not _warning.playing:
			_warning.play()
	else:
		_warning.stop()


## A soft four-second brown-noise swell, looped.
func _make_breathing_stream() -> AudioStreamWAV:
	const RATE := 22050
	const SECONDS := 4.0
	var frames := int(RATE * SECONDS)
	var data := PackedByteArray()
	data.resize(frames * 2)

	var rng := RandomNumberGenerator.new()
	rng.seed = 0xBEEF
	var brown := 0.0
	for i in frames:
		var t := float(i) / RATE
		var envelope := 0.5 - 0.5 * cos(TAU * t / SECONDS)
		envelope *= envelope
		brown = clampf(brown + rng.randf_range(-1.0, 1.0) * 0.08, -1.0, 1.0)
		brown *= 0.997
		data.encode_s16(i * 2, int(brown * envelope * 0.22 * 32767.0))

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frames
	return stream


## Two short 660 Hz pulses per 0.5 seconds, looped.
func _make_warning_stream() -> AudioStreamWAV:
	const RATE := 22050
	const SECONDS := 1.0
	var frames := int(RATE * SECONDS)
	var data := PackedByteArray()
	data.resize(frames * 2)

	for i in frames:
		var t := float(i) / RATE
		var local := fmod(t, 0.5)
		var sample := 0.0
		if local < 0.14:
			sample = sin(TAU * 660.0 * t) * sin(PI * local / 0.14) * 0.35
		elif local >= 0.25 and local < 0.39:
			sample = sin(TAU * 660.0 * t) * sin(PI * (local - 0.25) / 0.14) * 0.35
		data.encode_s16(i * 2, int(sample * 32767.0))

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frames
	return stream
