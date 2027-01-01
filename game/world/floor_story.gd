class_name FloorStory
extends RefCounted
## Lo que el pueblo lee de la historia de un piso (data/floors/floor_NN_story.json): qué dicen en Albor al volver y qué
## notas entiende mejor quien habló antes. Los diálogos del propio piso los pasa net/floor_acts.gd.

## Pisos con historia escrita.
const WRITTEN := 3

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


## [[id de frase, texto, piso]] de lo que dice ese habitante al volver de cada piso escrito: los maestros según sea el tuyo
## o no, lo que se dice de haberlo completado ("done") y de lo que hiciste allí.
static func return_lines(town: TownMind, id: String, tower: TowerState) -> Array:
	var out: Array = []
	if tower.has_flag("sub_" + id):
		return out
	for n in range(1, WRITTEN + 1):
		if not _back_from(n, tower):
			continue
		var back: Dictionary = data(n).get("return", {})
		var master: Dictionary = back.get("masters", {}).get(id, {})
		if not master.is_empty():
			var side := "own" if id == town.master() else "other"
			out.append(["s%d:%s:%s" % [n, id, side], master[side], n])
		var said: Dictionary = master if not master.is_empty() else back.get("notice", {}).get(id, {})
		for key: String in said:
			if key == "own" or key == "other":
				continue
			# "mute": {acto: otro}: lo de `acto` deja de tener sentido si además se hizo `otro`.
			if key == "done" or (_did(tower, key, n) and not _did(tower, String(said.get("mute", {}).get(key, "")), n)):
				out.append(["s%d:%s:%s" % [n, id, key], said[key], n])
	return out


## Las cosas que quedan a la vista en la ciudad: [{kind, at}]. Con "until" se quitan al completar ese piso.
static func return_props(tower: TowerState) -> Array:
	var out: Array = []
	for n in range(1, WRITTEN + 1):
		if not _back_from(n, tower):
			continue
		for prop: Dictionary in data(n).get("return", {}).get("props", []):
			if prop.has("until") and tower.is_completed(int(prop["until"])):
				continue
			if not prop.has("deed") or _did(tower, prop["deed"], n):
				out.append({"kind": prop["kind"], "at": prop["at"]})
	return out


static func _back_from(floor_number: int, tower: TowerState) -> bool:
	return tower.has_flag(TownMind.RESCUE_FLAG) if floor_number == 1 else tower.is_completed(floor_number)


static func _did(tower: TowerState, deed: String, floor_number: int) -> bool:
	return tower.memory.deeds.any(func(d: Dictionary) -> bool: return String(d["id"]) == deed and int(d["floor"]) == floor_number)
