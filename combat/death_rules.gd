## DeathRules — que se pierde al morir en un piso de la torre (data/death.json).
##
## Solo datos: fracciones de XP y oro que caen en forma de alma. El equipo y la mochila nunca se pierden.
class_name DeathRules
extends RefCounted

const PATH := "res://data/death.json"

static var _data: Dictionary = {}


static func _load() -> void:
	if not _data.is_empty():
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if parsed is Dictionary:
		_data = parsed as Dictionary


static func xp_loss() -> float:
	_load()
	return clampf(float(_data.get("xp_loss", 0.0)), 0.0, 1.0)


static func gold_loss() -> float:
	_load()
	return clampf(float(_data.get("gold_loss", 0.0)), 0.0, 1.0)


static func channel_seconds() -> float:
	_load()
	return maxf(float(_data.get("channel_seconds", 1.0)), 0.1)


## Errores del archivo de datos (vacio = valido).
static func errors() -> Array[String]:
	_load()
	var out: Array[String] = []
	for key: String in ["xp_loss", "gold_loss", "channel_seconds"]:
		var value: Variant = _data.get(key)
		if not (value is float or value is int):
			out.append("death.json: %s debe ser un numero" % key)
	if xp_loss() != float(_data.get("xp_loss", 0.0)) or gold_loss() != float(_data.get("gold_loss", 0.0)):
		out.append("death.json: las fracciones van de 0 a 1")
	return out
