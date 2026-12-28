## RecipeCatalog — estaciones de crafting y recetas, desde `data/recipes.json`.
##
## Esquema:
##   stations: [{id, name, class?, master?, verb?}] (los edificios de la ciudad; una sin recetas aun no abre). Con `class` es
##   el taller de esa clase: solo ella fabrica ahí y las demás le encargan a su maestro. `trust` en una receta: confianza
##   que pide el maestro (net/craft_api.gd).
##   gold_per_tier_scale: si el oro de cada receta crece con el tier como los items
##   recipes: [{id, station, item | consumable, cost: {tipo_de_material: unidades}, gold,
##              quality_bonus, classes?}]; `consumable` (pociones, elixires, kit de hoguera) es la familia de un consumible y el tier
##              elegido decide su version (health_potion, health_potion_t2...); `item` es un item base de data/items.json y el
##              tier del resultado lo elige el jugador (hasta el que tenga abierto en
##              la torre); `quality_bonus` empuja la rareza como en el botin
class_name RecipeCatalog
extends RefCounted

const PATH := "res://data/recipes.json"

static var _data: Dictionary = {}
static var _errors: Array[String] = []
static var _loaded: bool = false


static func errors() -> Array[String]:
	_ensure_loaded()
	return _errors.duplicate()


static func station_ids() -> Array:
	_ensure_loaded()
	return (_data.get("stations", []) as Array).map(func(s: Dictionary) -> String: return String(s["id"]))


static func station_name(id: String) -> String:
	_ensure_loaded()
	for entry: Variant in _data.get("stations", []):
		if String((entry as Dictionary)["id"]) == id:
			return String((entry as Dictionary)["name"])
	return id


## Ficha de la estación ({} si no existe): nombre y, en los talleres de clase, `class`, `master` y `verb`.
static func station(id: String) -> Dictionary:
	_ensure_loaded()
	for entry: Variant in _data.get("stations", []):
		if String((entry as Dictionary)["id"]) == id:
			return (entry as Dictionary).duplicate(true)
	return {}


static func recipes_for(station: String) -> Array:
	_ensure_loaded()
	var out: Array = []
	for entry: Variant in _data.get("recipes", []):
		if String((entry as Dictionary)["station"]) == station:
			out.append((entry as Dictionary).duplicate(true))
	return out


static func recipe(id: String) -> Dictionary:
	_ensure_loaded()
	for entry: Variant in _data.get("recipes", []):
		if String((entry as Dictionary)["id"]) == id:
			return (entry as Dictionary).duplicate(true)
	return {}


const LEARN_MODES := ["default", "trainer", "drop", "secret"]
## Maestria maxima de una estacion; el tier t pide maestria 10 x (t - 1) para poder fabricar a ese tier.
const MAX_SKILL := 100
const SKILL_PER_TIER := 10


## Si la receta es un refinado (da un material, no un objeto).
static func is_refine(recipe_data: Dictionary) -> bool:
	return recipe_data.has("material")


## Maestria necesaria para que la receta sea "naranja" en un tier: sube 10 por tier.
static func skill_at(recipe_data: Dictionary, tier: int) -> int:
	return int(recipe_data.get("skill", 1)) + SKILL_PER_TIER * maxi(tier - 1, 0)


## Color de dificultad segun tu maestria (WoW): naranja siempre sube, amarilla casi, verde a veces, gris nunca.
static func difficulty(recipe_data: Dictionary, tier: int, skill: int) -> String:
	var over := skill - skill_at(recipe_data, tier)
	if over < 10:
		return "orange"
	if over < 20:
		return "yellow"
	if over < 30:
		return "green"
	return "gray"


## Oro que cobra el entrenador por ensenar una receta (solo `learn: trainer`).
static func learn_price(recipe_data: Dictionary) -> int:
	return 30 + 4 * int(recipe_data.get("skill", 1))


## Si la receta fabrica un consumible (pocion, elixir, kit) en vez de un objeto de equipo.
static func is_consumable(recipe_data: Dictionary) -> bool:
	return recipe_data.has("consumable")


## Receta de un orbe de habilidad (`orb`: id de data/orbs.json): el producto va a la bolsa de orbes, no a la mochila.
static func is_orb(recipe_data: Dictionary) -> bool:
	return recipe_data.has("orb")


## Id del consumible que da una receta en un tier ("" si fabrica equipo).
static func consumable_at(recipe_data: Dictionary, tier: int) -> String:
	if not recipe_data.has("consumable"):
		return ""
	var family := String(recipe_data["consumable"])
	return ConsumableCatalog.tiered_id(family, tier) if ConsumableCatalog.has(ConsumableCatalog.tiered_id(family, tier)) else family


## Recetas de una estacion que `class_id` puede usar (sin filtro de clase = todas).
static func recipes_for_class(station: String, class_id: String) -> Array:
	return recipes_for(station).filter(func(r: Dictionary) -> bool: return not r.has("classes") or (r["classes"] as Array).has(class_id))


## Cuanta maestria por debajo de su requisito se muestra ya una receta que el entrenador aun no puede ensenar (el resto queda oculto para no abrumar).
const TRAINER_PREVIEW := 15


## Categoria para filtrar la lista de un taller: "refine", "consumable" o el hueco del objeto (weapon, head, chest...).
static func category(recipe_data: Dictionary) -> String:
	if is_refine(recipe_data):
		return "refine"
	if is_consumable(recipe_data):
		return "consumable"
	if is_orb(recipe_data):
		return "orb"
	return String(ItemCatalog.item(String(recipe_data["item"])).get("slot", "other"))


static func category_name(id: String) -> String:
	match id:
		"refine":
			return "Refinar"
		"consumable":
			return "Pociones y kits"
		"orb":
			return "Orbes de habilidad"
	return ItemCatalog.slot_name(id)


## Parametros de tiempo y colas (`timing` en data/recipes.json).
static func timing() -> Dictionary:
	_ensure_loaded()
	return (_data.get("timing", {}) as Dictionary).duplicate(true)


## Segundos que tarda fabricar `recipe_data` en `tier` con esa maestria de la estacion (ver TIMING en tools/gen_materials.py).
static func duration(recipe_data: Dictionary, tier: int, skill: int) -> float:
	var t := timing()
	var kind_name := "refine" if is_refine(recipe_data) else ("consumable" if is_consumable(recipe_data) else "item")
	var seconds: float = float((t["base"] as Dictionary)[kind_name]) * pow(float(t["tier_growth"]), float(tier - 1)) * (1.0 + float(t["skill_factor"]) * float(skill_at(recipe_data, tier)))
	if String(recipe_data.get("learn", "default")) == "secret":
		seconds *= float(t["secret_multiplier"])
	seconds *= 1.0 - float(t["mastery_discount"]) * float(clampi(skill, 0, MAX_SKILL)) / float(MAX_SKILL)
	return clampf(seconds, float(t["min"]), float(t["max"]))


## Cuantas fabricaciones a la vez admite una estacion con esa maestria.
static func queue_slots(skill: int) -> int:
	var slots: Dictionary = timing()["slots"]
	return mini(int(slots["base"]) + skill / int(slots["per_mastery"]), int(slots["max"]))


## "10 s", "4 min 20 s", "1 h".
static func format_time(seconds: float) -> String:
	var total := int(ceil(seconds))
	if total < 60:
		return "%d s" % total
	if total < 3600:
		return "%d min %02d s" % [total / 60, total % 60] if total % 60 != 0 else "%d min" % (total / 60)
	return "%d h %02d min" % [total / 3600, (total % 3600) / 60] if total % 3600 != 0 else "%d h" % (total / 3600)


## Una receta conocida se ve siempre; una del entrenador solo cuando la maestria esta a TRAINER_PREVIEW puntos de poder aprenderla.
static func is_listed(recipe_data: Dictionary, known: bool, skill: int) -> bool:
	return known or (String(recipe_data.get("learn", "default")) == "trainer" and skill >= int(recipe_data.get("skill", 1)) - TRAINER_PREVIEW)


static func recipes() -> Array:
	_ensure_loaded()
	return (_data.get("recipes", []) as Array).duplicate(true)


## Coste concreto de una receta en un tier: {material_id: unidades}.
static func cost_at(recipe_data: Dictionary, tier: int) -> Dictionary:
	var out: Dictionary = {}
	for kind_id: String in recipe_data["cost"]:
		out[MaterialCatalog.material_id(kind_id, tier)] = int(recipe_data["cost"][kind_id])
	return out


static func gold_at(recipe_data: Dictionary, tier: int) -> int:
	_ensure_loaded()
	var base := float(recipe_data["gold"])
	if bool(_data.get("gold_per_tier_scale", true)):
		base *= ItemCatalog.tier_multiplier(tier)
	return int(round(base))


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_data = {}
	_errors = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not (parsed is Dictionary):
		_errors.append("%s: JSON invalido" % PATH)
		return
	var problems := validate(parsed)
	for problem: String in problems:
		_errors.append(problem)
	if problems.is_empty():
		_data = parsed


static func validate(data: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var stations: Array = []
	for entry: Variant in data.get("stations", []):
		if entry is Dictionary and not String((entry as Dictionary).get("id", "")).is_empty() and not String((entry as Dictionary).get("name", "")).is_empty():
			stations.append(String((entry as Dictionary)["id"]))
		else:
			problems.append("una estacion necesita id y name")
	if stations.is_empty():
		problems.append("falta la lista 'stations'")
	var timing_data: Variant = data.get("timing")
	if not (timing_data is Dictionary):
		problems.append("falta 'timing'")
	else:
		for key: String in ["base", "tier_growth", "skill_factor", "secret_multiplier", "mastery_discount", "min", "max", "slots", "refund"]:
			if not (timing_data as Dictionary).has(key):
				problems.append("timing: falta '%s'" % key)
		if (timing_data as Dictionary).has("max") and (timing_data as Dictionary).has("min") and float(timing_data["min"]) > float(timing_data["max"]):
			problems.append("timing: min mayor que max")
	var seen: Array = []
	for entry: Variant in data.get("recipes", []):
		if not (entry is Dictionary):
			problems.append("una receta no es un objeto")
			continue
		var spec: Dictionary = entry
		var id := String(spec.get("id", ""))
		if id.is_empty() or seen.has(id):
			problems.append("receta sin id o duplicada: '%s'" % id)
		seen.append(id)
		if not stations.has(String(spec.get("station", ""))):
			problems.append("%s: estacion desconocida" % id)
		if spec.has("material"):
			if not MaterialCatalog.kind_ids().has(String(spec["material"])):
				problems.append("%s: material desconocido '%s'" % [id, str(spec["material"])])
		elif spec.has("consumable"):
			if not ConsumableCatalog.has(String(spec["consumable"])):
				problems.append("%s: consumible desconocido '%s'" % [id, str(spec["consumable"])])
		elif spec.has("orb"):
			if not OrbCatalog.has(String(spec["orb"])):
				problems.append("%s: orbe desconocido '%s'" % [id, str(spec["orb"])])
		elif not ItemCatalog.has_item(String(spec.get("item", ""))):
			problems.append("%s: item desconocido '%s'" % [id, str(spec.get("item", ""))])
		if spec.has("classes") and (not (spec["classes"] is Array) or (spec["classes"] as Array).is_empty()):
			problems.append("%s: classes debe ser una lista no vacia" % id)
		if spec.has("skill") and (not _is_number(spec["skill"]) or int(spec["skill"]) < 1 or int(spec["skill"]) > MAX_SKILL):
			problems.append("%s: skill debe ir de 1 a %d" % [id, MAX_SKILL])
		if spec.has("learn") and not LEARN_MODES.has(String(spec["learn"])):
			problems.append("%s: learn debe ser default, trainer o drop" % id)
		var cost: Variant = spec.get("cost")
		if not (cost is Dictionary) or (cost as Dictionary).is_empty():
			problems.append("%s: falta cost" % id)
		else:
			for kind_id: Variant in cost:
				if not MaterialCatalog.kind_ids().has(String(kind_id)) or not _is_number((cost as Dictionary)[kind_id]) or int((cost as Dictionary)[kind_id]) < 1:
					problems.append("%s: coste invalido '%s'" % [id, str(kind_id)])
		if not _is_number(spec.get("gold")) or float(spec["gold"]) < 0.0:
			problems.append("%s: gold debe ser >= 0" % id)
		if not spec.has("consumable") and not spec.has("material") and not spec.has("orb") and (not _is_number(spec.get("quality_bonus")) or float(spec["quality_bonus"]) < 0.0):
			problems.append("%s: quality_bonus debe ser >= 0" % id)
	if (data.get("recipes", []) as Array).is_empty():
		problems.append("falta la lista 'recipes'")
	return problems


static func _is_number(value: Variant) -> bool:
	return value is float or value is int
