## EventCatalog — eventos con decision de los pisos (`data/events.json`) y notas de lore (`data/notes.json`).
class_name EventCatalog
extends RefCounted

const EVENTS_PATH := "res://data/events.json"
const NOTES_PATH := "res://data/notes.json"

static var _events: Array = []
static var _notes: Array = []
static var _loaded: bool = false


static func events_for_floor(floor_number: int) -> Array:
	_ensure_loaded()
	return _events.filter(func(e: Dictionary) -> bool: return not bool(e.get("echo", false)) and floor_number >= int(e.get("min_floor", 1)) and floor_number <= int(e.get("max_floor", 99)))


static func event(id: String) -> Dictionary:
	_ensure_loaded()
	for entry: Dictionary in _events:
		if String(entry["id"]) == id:
			return entry.duplicate(true)
	return {}


## Texto de una opcion en un piso: `{pay}` se sustituye por lo que cuesta de verdad en ese piso (el primer efecto `pay`).
static func option_label(option: Dictionary, floor_number: int) -> String:
	var label := String(option.get("label", ""))
	if label.contains("{pay}"):
		for effect: Dictionary in option.get("effects", []):
			if String(effect.get("type", "")) == "pay":
				label = label.replace("{pay}", str(CombatWorld.pay_amount(effect, floor_number)))
				break
	return label


static func notes_for_floor(floor_number: int) -> Array:
	_ensure_loaded()
	return _notes.filter(func(n: Dictionary) -> bool: return int(n["floor"]) == floor_number)


static func note(id: String) -> Dictionary:
	_ensure_loaded()
	for entry: Dictionary in _notes:
		if String(entry["id"]) == id:
			return entry.duplicate(true)
	return {}


static func note_count() -> int:
	_ensure_loaded()
	return _notes.size()


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var events: Variant = JSON.parse_string(FileAccess.get_file_as_string(EVENTS_PATH))
	if events is Dictionary and (events as Dictionary).get("events") is Array:
		_events = (events as Dictionary)["events"]
	var notes: Variant = JSON.parse_string(FileAccess.get_file_as_string(NOTES_PATH))
	if notes is Dictionary and (notes as Dictionary).get("notes") is Array:
		_notes = (notes as Dictionary)["notes"]
