## ConsumableCatalog — pociones y comida, desde `data/consumables.json`.
##
## Esquema de cada consumible: id, name, kind ("potion" | "food"), description, price (oro en la
## taberna/mercader, 0 = no se vende), value (oro al venderlo), effect y cook (receta de la
## taberna: {cost: {tipo de material: n}, gold}).
##   effect de pocion: heal_pct (fraccion de la vida maxima) y/o resource_pct (del recurso)
##   effect de comida: {status, duration, strength} (fed, might o haste; ver data/statuses.json)
##   quick (opcional): "health" | "resource" | "food" -> la tecla rapida de ese tipo la usa
class_name ConsumableCatalog
extends RefCounted

const PATH := "res://data/consumables.json"
const KINDS := ["potion", "food", "book", "kit", "recipe"]
const COOLDOWN_GROUPS := ["health", "resource", "elixir", "flask", "kit"]
const FOOD_STATUSES := ["fed", "might", "haste", "mend"]

static var _data: Dictionary = {}
static var _errors: Array[String] = []
static var _loaded: bool = false


static func errors() -> Array[String]:
	_ensure_loaded()
	return _errors.duplicate()


## Enfriamiento (s) de una categoria de pocion: "health", "resource", "elixir" y "flask" (el frasco). Las pociones no se spamean.
static func cooldown(group: String) -> float:
	_ensure_loaded()
	return float((_data.get("cooldowns", {}) as Dictionary).get(group, 0.0))


## Categoria de enfriamiento de un consumible ("" si no tiene).
static func group_of(id: String) -> String:
	return String(item(id).get("group", ""))


## Compatibilidad: enfriamiento de las pociones de vida.
static func potion_cooldown() -> float:
	return cooldown("health")


## Id del consumible de una familia en un tier ("health_potion" es el tier 1; despues "health_potion_t2"...).
static func tiered_id(family: String, tier: int) -> String:
	return family if tier <= 1 else "%s_t%d" % [family, tier]


## Si `class_id` puede usar el consumible (sin lista de clases = todas).
static func usable_by(id: String, class_id: String) -> bool:
	var classes: Variant = item(id).get("classes")
	return classes == null or (classes as Array).has(class_id)


static func max_stack() -> int:
	_ensure_loaded()
	return int(_data.get("max_stack", 20))


## Tope de pila de un consumible: las pociones sueltas tienen un tope bajo (potion_stack); el resto usa max_stack.
static func stack_limit(id: String) -> int:
	_ensure_loaded()
	var kind := String(item(id).get("kind", ""))
	if kind == "potion":
		return int(_data.get("potion_stack", max_stack()))
	if kind == "kit":
		return int(_data.get("kit_stack", max_stack()))
	return max_stack()


## Frasco de vida recargable: cargas maximas y fraccion de vida que cura cada una.
static func flask_charges() -> int:
	_ensure_loaded()
	return maxi(int((_data.get("flask", {}) as Dictionary).get("charges", 0)), 0)


static func flask_heal_pct() -> float:
	_ensure_loaded()
	return float((_data.get("flask", {}) as Dictionary).get("heal_pct", 0.0))


static func ids() -> Array:
	_ensure_loaded()
	return (_data.get("consumables", []) as Array).map(func(c: Dictionary) -> String: return String(c["id"]))


static func has(id: String) -> bool:
	return not item(id).is_empty()


static func item(id: String) -> Dictionary:
	_ensure_loaded()
	for entry: Variant in _data.get("consumables", []):
		if String((entry as Dictionary)["id"]) == id:
			return (entry as Dictionary).duplicate(true)
	return {}


## Consumibles de la tecla rapida `quick` ("health" o "resource"), de mejor a peor (el mejor primero).
static func quick_ids(quick: String, class_id: String = "") -> Array:
	_ensure_loaded()
	var found: Array = []
	for entry: Variant in _data.get("consumables", []):
		if String((entry as Dictionary).get("quick", "")) == quick and (class_id == "" or usable_by(String((entry as Dictionary)["id"]), class_id)):
			found.append(String((entry as Dictionary)["id"]))
	found.reverse()
	return found


static func sold_ids() -> Array:
	return ids().filter(func(id: String) -> bool: return int(item(id)["price"]) > 0)


static func cookable_ids() -> Array:
	return ids().filter(func(id: String) -> bool: return item(id).has("cook"))


## Materiales concretos (tier elegido) de la receta de cocina: {"herb_t1": 3}.
static func cook_cost(id: String, tier: int) -> Dictionary:
	var out: Dictionary = {}
	var cook: Dictionary = item(id).get("cook", {})
	for kind_id: String in cook.get("cost", {}):
		out[MaterialCatalog.material_id(kind_id, tier)] = int(cook["cost"][kind_id])
	return out


static func validate(entry: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	for field: String in ["id", "name", "description"]:
		if not (entry.get(field) is String) or String(entry[field]).is_empty():
			problems.append("falta el texto '%s'" % field)
	if not KINDS.has(entry.get("kind")):
		problems.append("kind debe ser potion o food")
	if entry.has("icon") and not ResourceLoader.exists("res://assets/pixel/icons/consumables/%s.png" % String(entry["icon"])):
		problems.append("el icono no existe")
	for field: String in ["price", "value"]:
		if not _is_number(entry.get(field)) or float(entry[field]) < 0.0:
			problems.append("%s debe ser >= 0" % field)
	var effect: Variant = entry.get("effect")
	if not (effect is Dictionary) or (effect as Dictionary).is_empty():
		problems.append("falta 'effect'")
	elif entry.get("kind") == "food":
		var spec: Dictionary = effect
		if not FOOD_STATUSES.has(String(spec.get("status", ""))) or not StatusCatalog.has_status(String(spec.get("status", ""))):
			problems.append("la comida necesita un status valido (fed, might o haste)")
		if not _is_number(spec.get("duration")) or float(spec["duration"]) <= 0.0 or not _is_number(spec.get("strength")) or float(spec["strength"]) <= 0.0:
			problems.append("la comida necesita duration y strength > 0")
	elif entry.get("kind") == "book":
		var learn := String((effect as Dictionary).get("learn", ""))
		if learn != "world_skill" and not (SkillCatalog.has_skill(StringName(learn)) and bool(SkillCatalog.skill(StringName(learn)).get("world", false))):
			problems.append("el libro necesita effect.learn = world_skill o el id de una skill de mundo")
	elif entry.get("kind") == "recipe":
		if not (effect as Dictionary).has("learn"):
			problems.append("el pergamino necesita effect.learn")
	elif entry.get("kind") == "kit":
		if String((effect as Dictionary).get("place", "")) != "campfire":
			problems.append("el kit necesita effect.place = campfire")
	elif entry.get("kind") == "potion":
		var spec: Dictionary = effect
		if not (spec.has("heal") or spec.has("heal_pct") or spec.has("resource_flat") or spec.has("resource_pct") or spec.has("elixir")):
			problems.append("la pocion necesita heal, heal_pct, resource_flat, resource_pct o elixir")
		if spec.has("elixir") and (not StatusCatalog.has_status("elixir_" + String(spec["elixir"])) or not _is_number(spec.get("amount")) or not _is_number(spec.get("duration"))):
			problems.append("el elixir necesita un atributo conocido, amount y duration")
	if entry.has("group") and not COOLDOWN_GROUPS.has(String(entry["group"])):
		problems.append("group de enfriamiento desconocido")
	if entry.has("cook"):
		var cook: Variant = entry["cook"]
		if not (cook is Dictionary) or not ((cook as Dictionary).get("cost") is Dictionary) or ((cook as Dictionary)["cost"] as Dictionary).is_empty() or not _is_number((cook as Dictionary).get("gold")):
			problems.append("cook necesita cost y gold")
		else:
			for kind_id: String in (cook as Dictionary)["cost"]:
				if not MaterialCatalog.kind_ids().has(kind_id):
					problems.append("cook usa un material desconocido '%s'" % kind_id)
	return problems


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not (parsed is Dictionary) or not ((parsed as Dictionary).get("consumables") is Array):
		_errors.append("%s: JSON invalido" % PATH)
		return
	_data = parsed
	var seen := {}
	for raw: Variant in _data["consumables"]:
		if not (raw is Dictionary):
			_errors.append("entrada que no es un objeto")
			continue
		for problem: String in validate(raw):
			_errors.append("[%s]: %s" % [str((raw as Dictionary).get("id", "?")), problem])
		if seen.has((raw as Dictionary).get("id")):
			_errors.append("id duplicado '%s'" % str((raw as Dictionary).get("id")))
		seen[(raw as Dictionary).get("id")] = true


static func _is_number(value: Variant) -> bool:
	return value is int or value is float
