## OrbCatalog — orbes de habilidad, desde `data/orbs.json` (ver docs/ORBES.md).
##
## Un orbe se engasta en un hueco de skill y la cambia con un coste (nunca solo mejora). `apply` devuelve una copia
## de la skill con los cambios; la skill del catalogo no se toca. Los numeros de balance viven en el dato.
class_name OrbCatalog
extends RefCounted

const PATH := "res://data/orbs.json"
const NUMERIC_FIELDS := ["damage_mult", "cooldown", "cost", "range", "windup", "recovery", "active", "width", "arc"]

static var _data: Dictionary = {}
static var _loaded: bool = false


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if parsed is Dictionary:
		_data = parsed


static func all_ids() -> Array[String]:
	_ensure_loaded()
	var out: Array[String] = []
	for entry: Variant in _data.get("orbs", []):
		out.append(String((entry as Dictionary)["id"]))
	return out


static func has(id: String) -> bool:
	return not orb(id).is_empty()


static func orb(id: String) -> Dictionary:
	_ensure_loaded()
	for entry: Variant in _data.get("orbs", []):
		if String((entry as Dictionary)["id"]) == id:
			return (entry as Dictionary).duplicate(true)
	return {}


static func display_name(id: String) -> String:
	return String(orb(id).get("name", id))


static func price(id: String) -> int:
	return int(orb(id).get("price", 0))


## Huecos donde se puede engastar un orbe.
static func slots() -> Array:
	_ensure_loaded()
	return (_data.get("slots", []) as Array).duplicate()


## Cuantos orbes iguales se pueden tener sin engastar.
static func stack_limit() -> int:
	_ensure_loaded()
	return int(_data.get("stack_limit", 9))


static func boss_drop_chance() -> float:
	_ensure_loaded()
	return float(_data.get("boss_drop_chance", 0.0))


## Orbes que vende el mercader.
static func shop_ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in all_ids():
		if String(orb(id).get("source", "shop")) in ["shop", "both"]:
			out.append(id)
	return out


## Orbe sorteado para el botin de un jefe (por peso), o "" si `roll` (0..1) no supera la probabilidad.
static func boss_drop(rng: RandomNumberGenerator) -> String:
	if rng.randf() >= boss_drop_chance():
		return ""
	var pool: Array[String] = []
	var total := 0.0
	for id: String in all_ids():
		if String(orb(id).get("source", "shop")) in ["boss", "both"]:
			pool.append(id)
			total += float(orb(id).get("weight", 1))
	if pool.is_empty():
		return ""
	var pick := rng.randf() * total
	for id: String in pool:
		pick -= float(orb(id).get("weight", 1))
		if pick <= 0.0:
			return id
	return pool[pool.size() - 1]


## "" si el orbe cabe en la skill; si no, el motivo: "unknown", "shape", "damage", "projectile", "cost" o "forbid".
static func fit_reason(orb_id: String, skill: Dictionary) -> String:
	var entry := orb(orb_id)
	if entry.is_empty():
		return "unknown"
	var fits: Dictionary = entry.get("fits", {})
	var shapes: Array = fits.get("shapes", [])
	if not shapes.is_empty() and not shapes.has(String(skill.get("shape", "cone"))):
		return "shape"
	if bool(fits.get("needs_damage", false)) and (String(skill.get("shape", "")) == "self" or float(skill.get("damage_mult", 0.0)) < 0.5):
		return "damage"
	if bool(fits.get("needs_projectile", false)) and not skill.has("projectile"):
		return "projectile"
	if bool(fits.get("needs_cost", false)) and float(skill.get("cost", 0.0)) <= 0.0:
		return "cost"
	for field: String in fits.get("forbid", []):
		if skill.has(field):
			return "forbid"
	return ""


## Copia de `skill` con el orbe aplicado (la misma skill si el orbe no cabe).
static func apply(skill: Dictionary, orb_id: String) -> Dictionary:
	if not fit_reason(orb_id, skill).is_empty():
		return skill
	var out: Dictionary = skill.duplicate(true)
	var mods: Dictionary = orb(orb_id).get("mods", {})
	var mult: Dictionary = mods.get("mult", {})
	for field: String in mult:
		if out.has(field):
			out[field] = float(out[field]) * float(mult[field])
	var set_fields: Dictionary = mods.get("set", {})
	for field: String in set_fields:
		out[field] = (set_fields[field] as Variant).duplicate(true) if set_fields[field] is Dictionary else set_fields[field]
	if mods.has("on_hit_add"):
		var on_hit: Array = (out.get("on_hit", []) as Array).duplicate(true)
		for effect: Variant in mods["on_hit_add"]:
			on_hit.append((effect as Dictionary).duplicate(true))
		out["on_hit"] = on_hit
	if mods.has("projectile_add") and out.has("projectile"):
		var projectile: Dictionary = (out["projectile"] as Dictionary).duplicate(true)
		var extra: Dictionary = mods["projectile_add"]
		for field: String in extra:
			projectile[field] = float(projectile.get(field, 0.0)) + float(extra[field])
		projectile["count"] = int(projectile.get("count", 1))
		out["projectile"] = projectile
	out["orb"] = orb_id
	return out


static func errors() -> Array[String]:
	_ensure_loaded()
	var out: Array[String] = []
	var seen: Dictionary = {}
	for id: String in all_ids():
		var entry := orb(id)
		if seen.has(id):
			out.append("orbe duplicado: %s" % id)
		seen[id] = true
		for key: String in ["name", "description", "fits", "mods", "price", "source"]:
			if not entry.has(key):
				out.append("%s: falta '%s'" % [id, key])
		if int(entry.get("price", 0)) <= 0:
			out.append("%s: precio invalido" % id)
		var mods: Dictionary = entry.get("mods", {})
		for field: String in (mods.get("mult", {}) as Dictionary):
			if not NUMERIC_FIELDS.has(field):
				out.append("%s: campo '%s' no se puede multiplicar" % [id, field])
		var worse := false                       # regla: un orbe siempre lleva un coste (algo que empeora)
		for field: String in (mods.get("mult", {}) as Dictionary):
			var factor := float(mods["mult"][field])
			if (field in ["damage_mult"] and factor < 1.0) or (field in ["cooldown", "cost", "windup", "recovery"] and factor > 1.0 and field != "cost") or (field == "cost" and factor < 1.0 and mods["mult"].has("damage_mult")):
				worse = true
		if not worse:
			out.append("%s: un orbe necesita un coste (menos dano o mas enfriamiento)" % id)
	return out
