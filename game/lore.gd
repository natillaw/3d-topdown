class_name Lore
extends RefCounted
## Textos del mundo, de data/lore.json. Sin estado ni azar.

const PATH := "res://data/lore.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			_data = parsed
	return _data


## Ficha de un piso: {floor, name, tone, entry, clue...}; {} si no está escrita.
static func floor_info(number: int) -> Dictionary:
	for entry: Variant in data().get("floors", []):
		if int((entry as Dictionary)["floor"]) == number:
			return entry
	return {}


## Título del piso: "Piso 1 · La Linde", o "Piso 30" si aún no tiene nombre.
static func floor_title(number: int) -> String:
	var name := String(floor_info(number).get("name", ""))
	return "Piso %d" % number if name.is_empty() else "Piso %d · %s" % [number, name]
