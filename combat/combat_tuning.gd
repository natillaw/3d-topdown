## CombatTuning — numeros de combate del jugador y del mundo (data/rules.json > combat).
##
## Antes eran constantes en PlayerSim y CombatWorld; ahora son datos (AGENTS.md regla 5).
## Solo lectura: la simulacion consulta, nunca escribe.
class_name CombatTuning
extends RefCounted

const PATH := "res://data/rules.json"

static var _data: Dictionary = {}


static func _load() -> void:
	if not _data.is_empty():
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if parsed is Dictionary:
		var combat: Variant = (parsed as Dictionary).get("combat", {})
		if combat is Dictionary:
			_data = combat as Dictionary


## Ritmo del combate en una partida (`combat.pace`). Los servidores arrancan a 1: quien juega lo aplica.
static func pace() -> float:
	_load()
	return clampf(float(_data.get("pace", 1.0)), 0.5, 1.0)


## Valor numerico de `group` (player | world) / `key`.
static func value(group: String, key: String) -> float:
	_load()
	var section: Variant = _data.get(group, {})
	if section is Dictionary and (section as Dictionary).has(key):
		return float((section as Dictionary)[key])
	push_error("CombatTuning: falta %s.%s en data/rules.json" % [group, key])
	return 0.0
