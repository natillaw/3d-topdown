class_name FloorStory
extends RefCounted
## Lo que el pueblo lee de la historia de un piso (data/floors/floor_NN_story.json): qué dicen en Albor al volver y qué
## notas entiende mejor quien habló antes. Los diálogos del propio piso los pasa net/floor_acts.gd.

static var _cache: Dictionary = {}


static func data(floor_number := 1) -> Dictionary:
	if not _cache.has(floor_number):
		var path := "res://data/floors/floor_%02d_story.json" % floor_number
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_cache[floor_number] = parsed if parsed is Dictionary else {}
	return _cache[floor_number]


## Lo que se lee en una nota. Si en el pueblo oíste aquello que la explica, se entiende algo más.
static func note(id: String, flags: Dictionary, floor_number := 1) -> Dictionary:
	var spec: Dictionary = data(floor_number).get("notes", {}).get(id, {})
	if spec.is_empty():
		return {}
	var text := String(spec["text"])
	var knows: Dictionary = spec.get("knows", {})
	var known := not knows.is_empty() and flags.has(String(knows["flag"]))
	if known:
		text += "\n" + String(knows["text"])
	return {"title": spec["title"], "text": text, "known": known}


## [[id de frase, texto]] de lo que dice ese habitante al volver del piso: cada maestro según sea el tuyo o no,
## y quien se haya enterado de lo que hiciste con el capitán.
static func return_lines(town: TownMind, id: String, tower: TowerState) -> Array:
	var out: Array = []
	if not tower.has_flag(TownMind.RESCUE_FLAG) or tower.has_flag("sub_" + id):
		return out
	var back: Dictionary = data().get("return", {})
	var master: Dictionary = back.get("masters", {}).get(id, {})
	if not master.is_empty():
		var side := "own" if id == town.master() else "other"
		out.append(["s1:%s:%s" % [id, side], master[side]])
	var reactions: Dictionary = master if not master.is_empty() else back.get("notice", {}).get(id, {})
	for deed: String in ["spared_captain", "delivered_captain"]:
		if reactions.has(deed) and not town.mind(id).remembers(deed).is_empty():
			out.append(["s1:%s:%s" % [id, deed], reactions[deed]])
	return out
