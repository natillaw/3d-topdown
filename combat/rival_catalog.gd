## RivalCatalog — heroes rivales (data/rivals.json): otros Despiertos que suben la Torre y se enfrentan como un
## jugador (ver RivalDirector). Solo datos y validacion; no toca la simulacion.
class_name RivalCatalog
extends RefCounted

const PATH := "res://data/rivals.json"
const SLOTS := ["M1", "M2", "S1", "S2", "S3", "S4", "S5", "SPECIAL", "ULTIMATE"]
const DIALOGUE_KEYS := ["enter", "phase", "death"]

static var _data: Dictionary = {}


static func _ensure_loaded() -> void:
	if not _data.is_empty():
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	_data = parsed if parsed is Dictionary else {"rivals": []}


static func all() -> Array:
	_ensure_loaded()
	return (_data["rivals"] as Array).duplicate(true)


static func has_rival(id: String) -> bool:
	return not rival(id).is_empty()


static func rival(id: String) -> Dictionary:
	_ensure_loaded()
	for entry: Variant in _data["rivals"]:
		if String((entry as Dictionary).get("id", "")) == id:
			return (entry as Dictionary).duplicate(true)
	return {}


## Solo laboratorio de balance: cambia campos de una ficha en memoria (no toca el archivo).
static func patch(id: String, changes: Dictionary) -> void:
	_ensure_loaded()
	for entry: Variant in _data["rivals"]:
		if String((entry as Dictionary).get("id", "")) == id:
			for key: String in changes:
				(entry as Dictionary)[key] = changes[key]


## Errores de forma de los datos (vacio = bien).
static func validate(data: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var list: Variant = data.get("rivals")
	if not (list is Array) or (list as Array).is_empty():
		problems.append("falta la lista 'rivals'")
		return problems
	var ids: Array = []
	for entry: Variant in list:
		if not (entry is Dictionary):
			problems.append("un rival no es un objeto")
			continue
		var spec: Dictionary = entry
		var id := String(spec.get("id", ""))
		if id.is_empty() or ids.has(id):
			problems.append("rival sin id o duplicado: '%s'" % id)
		ids.append(id)
		for field: String in ["name", "title"]:
			if String(spec.get(field, "")).is_empty():
				problems.append("%s: falta '%s'" % [id, field])
		var class_id := String(spec.get("class", ""))
		if not ClassCatalog.all_ids().has(class_id):
			problems.append("%s: clase desconocida '%s'" % [id, class_id])
		if int(spec.get("level", 0)) < 1:
			problems.append("%s: level debe ser >= 1" % id)
		if ItemCatalog.rarity(String(spec.get("gear_rarity", ""))).is_empty():
			problems.append("%s: gear_rarity desconocida '%s'" % [id, String(spec.get("gear_rarity", ""))])
		var tuning: Variant = spec.get("tuning")
		if not (tuning is Dictionary) or float((tuning as Dictionary).get("health", 0.0)) <= 0.0 or float((tuning as Dictionary).get("damage", 0.0)) <= 0.0:
			problems.append("%s: tuning necesita health y damage > 0" % id)
		if not (spec.get("appearance") is Dictionary):
			problems.append("%s: falta appearance" % id)
		var loadout: Variant = spec.get("loadout")
		if not (loadout is Dictionary) or not (loadout as Dictionary).has("M1") or not (loadout as Dictionary).has("M2"):
			problems.append("%s: el loadout necesita al menos M1 y M2" % id)
		else:
			for slot: String in loadout:
				if not SLOTS.has(slot):
					problems.append("%s: hueco desconocido '%s'" % [id, slot])
				var skill: Dictionary = SkillCatalog.skill(StringName(String(loadout[slot])))
				if skill.is_empty():
					problems.append("%s: skill desconocida '%s'" % [id, String(loadout[slot])])
				elif String(skill.get("class", "")) != class_id:
					problems.append("%s: la skill '%s' no es de la clase %s" % [id, String(loadout[slot]), class_id])
		var ai: Variant = spec.get("ai")
		if not (ai is Dictionary) or float((ai as Dictionary).get("aggro", 0.0)) <= 0.0 or float((ai as Dictionary).get("leash", 0.0)) <= float((ai as Dictionary).get("aggro", 0.0)):
			problems.append("%s: ai necesita aggro > 0 y leash > aggro" % id)
		var dialogue: Variant = spec.get("dialogue")
		for key: String in DIALOGUE_KEYS:
			if not (dialogue is Dictionary) or String((dialogue as Dictionary).get(key, "")).is_empty():
				problems.append("%s: falta el dialogo '%s'" % [id, key])
		var reward: Variant = spec.get("reward")
		if not (reward is Dictionary) or String((reward as Dictionary).get("flag", "")).is_empty() or float((reward as Dictionary).get("xp_mult", -1.0)) < 0.0:
			problems.append("%s: reward necesita xp_mult >= 0 y flag" % id)
		elif ItemCatalog.rarity(String((reward as Dictionary).get("item_rarity", ""))).is_empty() and String((reward as Dictionary).get("item_rarity", "")) != "":
			problems.append("%s: item_rarity desconocida" % id)
	return problems
