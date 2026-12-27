## ArenaCatalog — las arenas del Coliseo (PvP), desde `data/arenas.json`.
##
## Esquema:
##   match: {countdown, rest, wins, max_seconds} ritmo del duelo (preparacion, pausa entre rondas, rondas para
##          ganar y duracion maxima de una ronda)
##   default: id de la arena con la que se abre el Coliseo
##   arenas: [{id, name, text, biome (data/biomes.json), size [w, h], wall, spawns [[x, y], [x, y]], pillars [[x, y]...],
##            walls [[x1, y1, x2, y2]...] (solo horizontales o verticales), theme}]
## Las reglas del combate son las del modo `pvp` de data/rules.json.
class_name ArenaCatalog
extends RefCounted

const PATH := "res://data/arenas.json"
## Radio de colision de una columna y de cada tramo de muro (px).
const PILLAR_RADIUS := 26.0
const WALL_RADIUS := 13.0
## Separacion entre los circulos que forman un muro (menor que el diametro del jugador: no se cuela nadie).
const WALL_STEP := 18.0

static var _data: Dictionary = {}
static var _errors: Array[String] = []
static var _loaded: bool = false


static func errors() -> Array[String]:
	_ensure_loaded()
	return _errors.duplicate()


static func ids() -> Array:
	_ensure_loaded()
	return (_data.get("arenas", []) as Array).map(func(entry: Dictionary) -> String: return String(entry["id"]))


static func default_id() -> String:
	_ensure_loaded()
	var wanted := String(_data.get("default", ""))
	var all := ids()
	if all.has(wanted):
		return wanted
	return String(all[0]) if not all.is_empty() else ""


## Copia de la definicion de una arena ({} si no existe).
static func arena(id: String) -> Dictionary:
	_ensure_loaded()
	for entry: Variant in _data.get("arenas", []):
		if String((entry as Dictionary)["id"]) == id:
			return (entry as Dictionary).duplicate(true)
	return {}


## La arena que sigue a `id` en la lista (da la vuelta al llegar al final).
static func next_id(id: String) -> String:
	var all := ids()
	if all.is_empty():
		return ""
	return String(all[(all.find(id) + 1) % all.size()])


## Ritmo del duelo: un valor de `match` (countdown, rest, wins, max_seconds).
static func match_value(key: String, fallback: float) -> float:
	_ensure_loaded()
	return float((_data.get("match", {}) as Dictionary).get(key, fallback))


## Circulos de colision de un muro recto [x1, y1, x2, y2].
static func wall_points(wall: Array) -> Array[Vector2]:
	var from := Vector2(float(wall[0]), float(wall[1]))
	var to := Vector2(float(wall[2]), float(wall[3]))
	var points: Array[Vector2] = []
	var steps := maxi(int(ceil(from.distance_to(to) / WALL_STEP)), 1)
	for i: int in range(steps + 1):
		points.append(from.lerp(to, float(i) / float(steps)))
	return points


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_data = {}
	_errors = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not (parsed is Dictionary) or not ((parsed as Dictionary).get("arenas") is Array):
		_errors.append("%s: JSON invalido o sin lista 'arenas'" % PATH)
		return
	_data = parsed
	var seen: Dictionary = {}
	for raw: Variant in _data["arenas"]:
		if not (raw is Dictionary):
			_errors.append("una arena no es un objeto")
			continue
		var entry: Dictionary = raw
		var id := String(entry.get("id", ""))
		for problem: String in validate(entry):
			_errors.append("arena %s: %s" % [id, problem])
		if seen.has(id):
			_errors.append("arena duplicada '%s'" % id)
		seen[id] = true
	for key: String in ["countdown", "rest", "wins", "max_seconds"]:
		if not _is_number((_data.get("match", {}) as Dictionary).get(key)) or float(_data["match"][key]) <= 0.0:
			_errors.append("match.%s debe ser > 0" % key)


## Problemas del esquema de una arena (vacio si es valida).
static func validate(entry: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	for field: String in ["id", "name", "text"]:
		if not (entry.get(field) is String) or String(entry[field]).is_empty():
			problems.append("falta el texto '%s'" % field)
	if not _is_point(entry.get("size")):
		problems.append("'size' debe ser [ancho, alto]")
		return problems
	if not _is_number(entry.get("wall")) or float(entry["wall"]) < 0.0:
		problems.append("'wall' debe ser >= 0")
		return problems
	var wall := float(entry["wall"])
	var inner := Rect2(wall, wall, float(entry["size"][0]) - wall * 2.0, float(entry["size"][1]) - wall * 2.0)
	var spawns: Variant = entry.get("spawns")
	if not (spawns is Array) or (spawns as Array).size() != 2 or not _is_point(spawns[0]) or not _is_point(spawns[1]):
		problems.append("'spawns' debe ser dos puntos [x, y]")
	else:
		for spawn: Array in spawns:
			if not inner.grow(-20.0).has_point(Vector2(float(spawn[0]), float(spawn[1]))):
				problems.append("una salida queda fuera de la arena")
	for pillar: Variant in entry.get("pillars", []):
		if not _is_point(pillar) or not inner.has_point(Vector2(float(pillar[0]), float(pillar[1]))):
			problems.append("columna fuera de la arena o mal escrita")
	for wall_spec: Variant in entry.get("walls", []):
		if not (wall_spec is Array) or (wall_spec as Array).size() != 4:
			problems.append("un muro debe ser [x1, y1, x2, y2]")
			continue
		if not is_equal_approx(float(wall_spec[0]), float(wall_spec[2])) and not is_equal_approx(float(wall_spec[1]), float(wall_spec[3])):
			problems.append("los muros solo pueden ser horizontales o verticales")
	if not (entry.get("theme") is Dictionary):
		problems.append("falta 'theme'")
	if not (entry.get("biome") is String) or String(entry["biome"]).is_empty():
		problems.append("falta 'biome' (un bioma de data/biomes.json)")
	return problems


static func _is_point(value: Variant) -> bool:
	return value is Array and (value as Array).size() == 2 and _is_number(value[0]) and _is_number(value[1])


static func _is_number(value: Variant) -> bool:
	return value is float or value is int
