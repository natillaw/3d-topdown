## SfxEvents — sonido de los eventos del mundo, de `data/sfx_events.json` (pack Ninja Adventure, CC0).
##
## Es presentacion pura: el arena llama a `play` desde `play_event`. Los sonidos se cargan una vez y se reutilizan.
class_name SfxEvents
extends RefCounted

const PATH := "res://data/sfx_events.json"
const DIR := "res://assets/audio/sfx/ninja/"

static var _data: Dictionary = {}
static var _loaded: bool = false
static var _streams: Dictionary = {}


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file != null:
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if parsed is Dictionary:
			_data = parsed


static func event_names() -> Array:
	_ensure_loaded()
	return (_data.get("events", {}) as Dictionary).keys()


static func spec(name: String) -> Dictionary:
	_ensure_loaded()
	return ((_data.get("events", {}) as Dictionary).get(name, {}) as Dictionary).duplicate(true)


static func stream(file: String) -> AudioStream:
	if not _streams.has(file):
		_streams[file] = load(DIR + file) as AudioStream
	return _streams[file]


## Reproduce el sonido del evento `name` (si tiene) con una variacion de tono al azar.
static func play(arena: Arena, name: String) -> void:
	var entry := spec(name)
	if entry.is_empty() or arena == null:
		return
	var files: Array = entry["files"]
	var chosen := String(files[randi() % files.size()])
	var jitter := float(entry.get("pitch_jitter", 0.0))
	arena.play_sfx(stream(chosen), float(entry.get("volume", -6.0)), 1.0 + randf_range(-jitter, jitter))
