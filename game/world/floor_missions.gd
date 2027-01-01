class_name FloorMissions
extends RefCounted
## Las misiones al azar de un piso hecho a mano: sorteo, montador y revisión de datos. Solo funciones estáticas y sin
## escribir en disco. `data/floors/floor_NN_missions.json` trae el reparto (pool), los anchors, los giros, las
## secundarias y la secreta; `data/floors/floor_NN/<id>.json`, cada misión ("mission") con sus textos.
## La misión "clasico" es floor_NN.json tal cual (no se sortea a quien ya empezó el piso). Los guiones bajos son
## funciones internas que reciben los datos ya leídos (las usan las pruebas); los datos leídos nunca se modifican.

const DIR := "res://data/floors/"
const CLASSIC := "clasico"
const CLASSES := ["warrior", "rogue", "mage", "archer"]
const TYPES := ["talk", "collect", "search", "reach", "defend", "boss", "choice", "escort", "sequence"]
const LOOKS := ["npc", "cart", "cloth", "embers", "cage", "tools", "planks", "stash", "cage_open", "footprints", "rope", "horn",
	"waterskin", "medicine", "herbs", "smelter", "note", "whistle", "keys", "pouch", "trap", "deer", "grave", "reins", "marker",
	"compass", "captain", "captain_hanging", "sick_tent", "letter"]
const WHO := ["guide", "brann", "lena", "tomas", "mira", "captain", "hero", "boy", "messenger", "liar_1", "liar_2", "dealer",
	"deserter", "soldier"]
const IVO_DEEDS := {"spared_captain": "mercy", "delivered_captain": "justice"}
const TEXT_SECTIONS := ["who", "acts", "objectives", "dialogs", "clues", "notes", "choices", "notices"]
const EXIT_AT := [151, 11]
const EXIT_RADIUS := 3
const MAX_XP_STEP := 0.15
const MAX_XP := 0.3
const MIN_GAP := 1.5
const AT_PATTERN := "^@([A-Za-z_]\\w*)(?:\\+?(-?\\d+),\\s*\\+?(-?\\d+))?$"

static var _cache: Dictionary = {}   # piso -> datos leídos
static var _at_regex: RegEx


# ------------------------------------------------------------------ Sorteo

static func roll(floor_number: int, player_seed: int, force := "") -> Dictionary:
	return _roll(_load(floor_number), floor_number, player_seed, force)


## La misión que tiene la partida en ese piso; si no tiene, la sortea (o "clasico" si el piso ya está empezado o
## completado) y la deja puesta en `tower.missions` (salvo si el piso aún no tiene misiones). Devuelve el mismo Dictionary guardado: sus `flags` se pueden
## cambiar ahí. Guardar la torre es cosa de quien llama.
static func ensure(tower: TowerState, floor_number: int, saved_floor: Dictionary) -> Dictionary:
	var key := str(floor_number)
	if tower.missions.has(key):
		return tower.missions[key]
	if _d(_load(floor_number).get("missions")).is_empty():
		return _classic()  # sin apuntarlo: cuando el piso tenga misiones, se sorteará
	var started := tower.is_completed(floor_number) or not saved_floor.is_empty()
	tower.missions[key] = _classic() if started else roll(floor_number, tower.player_seed)
	return tower.missions[key]


static func assemble(floor_number: int, mission: Dictionary) -> Dictionary:
	return _assemble(_load(floor_number), mission)


## Errores de datos del piso (todas las variantes). Vacío = todo bien, o el piso no tiene misiones. En `notices` se
## apuntan los avisos que no son errores.
static func check(floor_number: int, notices: Array = []) -> PackedStringArray:
	return _check(_load(floor_number), floor_number, notices)


static func _classic() -> Dictionary:
	return {"id": CLASSIC, "version": 1, "picks": {}, "flags": {}}


static func _roll(data: Dictionary, floor_number: int, player_seed: int, force := "") -> Dictionary:
	var table := _d(data.get("missions"))
	if table.is_empty() or force == CLASSIC:
		return _classic()
	var ids: Array = []
	var weights: Array = []
	var total := 0.0
	for raw: Variant in ([force] if not force.is_empty() else _a(table.get("pool"))):
		var id := String(raw)
		var mission := _mission_of(data, id)
		if id != CLASSIC and (_a(mission.get("places")).size() != 3 or _a(mission.get("twists")).is_empty()):
			continue  # sin datos no se sortea
		var weight := maxf(_f(mission.get("weight", 1)), 0.0)
		ids.append(id)
		weights.append(weight)
		total += weight
	if total <= 0.0:
		return _classic()
	var target := SeedManager.rng([player_seed, floor_number, "mission"]).randf() * total
	var chosen := String(ids[-1])
	for i in ids.size():
		target -= float(weights[i])
		if target < 0.0:
			chosen = ids[i]
			break
	if chosen == CLASSIC:
		return _classic()
	var def := _mission_of(data, chosen)
	var places := _a(def.get("places"))
	var twists := _a(def.get("twists"))
	var answer: Variant = places[SeedManager.rng([player_seed, floor_number, "site"]).randi_range(0, 2)]
	var sides: Array = _d(table.get("sides")).keys()
	sides.sort()
	var rng := SeedManager.rng([player_seed, floor_number, "sides"])
	while sides.size() > 2:
		sides.remove_at(rng.randi_range(0, sides.size() - 1))
	var orders := _a(_d(table.get("secret")).get("orders"))
	var order := SeedManager.rng([player_seed, floor_number, "order"]).randi_range(0, maxi(orders.size() - 1, 0))
	return {"id": chosen, "version": int(_f(table.get("version", 1))), "flags": {}, "picks": {
		"twist": String(twists[SeedManager.rng([player_seed, floor_number, "twist"]).randi_range(0, twists.size() - 1)]),
		"answer": String(answer), "wrong": places.filter(func(p: Variant) -> bool: return p != answer),
		"sides": sides, "order": order}}


# ------------------------------------------------------------------ Montador

## {id, acts, groups, sides, secret, extras, story}; {} para clasico o si algo no cuadra. `groups` trae ya todos
## (los que se quedan de floor_NN.json, los de la misión, el giro, las secundarias y la secreta).
static func _assemble(data: Dictionary, mission: Dictionary, errors: Array = []) -> Dictionary:
	var id := String(mission.get("id", ""))
	if id == CLASSIC:
		return {}
	var table := _d(data.get("missions"))
	var def := _mission_of(data, id)
	var picks := _d(mission.get("picks"))
	var anchors := _d(table.get("anchors"))
	var twist := _d(_d(table.get("twists")).get(picks.get("twist", "")))
	var answer := String(picks.get("answer", ""))
	var wrong := _a(picks.get("wrong"))
	if def.is_empty() or twist.is_empty() or wrong.size() != 2:
		errors.append("faltan la misión, el giro o los sitios")
		return {}
	var names := {"answer": answer, "wrong_1": String(wrong[0]), "wrong_2": String(wrong[1])}
	for place: String in names.values():
		if not anchors.has(place):
			errors.append("no existe el anchor «%s»" % place)
			return {}

	var acts: Array = []
	for act: Variant in _a(def.get("acts")):
		if act is String and act == "@twist":
			var pieces := _a(twist.get("acts"))
			if pieces.size() != 1:
				errors.append("el giro «%s» debe traer un solo acto" % picks["twist"])
				return {}
			acts.append(pieces[0])
		else:
			acts.append(act)

	var base := _a(def.get("base_groups"))
	var groups: Array = _a(_d(data.get("floor")).get("groups")).filter(func(g: Variant) -> bool: return _d(g).get("id") in base)
	groups.append_array(_a(def.get("groups")))
	groups.append_array(_a(twist.get("groups")))
	var sides: Array = []
	for side_id: Variant in _a(picks.get("sides")):
		var side := _d(_d(table.get("sides")).get(side_id)).duplicate()
		if side.is_empty():
			errors.append("no existe la secundaria «%s»" % side_id)
			return {}
		groups.append_array(_a(side.get("groups")))
		side.erase("groups")
		side["id"] = side_id
		sides.append(side)
	var secret := _d(table.get("secret")).duplicate()
	var order := int(_f(picks.get("order", 0)))
	if not secret.is_empty():
		var orders := _a(secret.get("orders"))
		if order < 0 or order >= orders.size():
			errors.append("la secreta no tiene el orden %d" % order)
			return {}
		groups.append_array(_a(secret.get("groups")))
		secret.erase("groups")
		secret["order"] = orders[order]

	var values := {"{answer}": names["answer"], "{wrong_1}": names["wrong_1"], "{wrong_2}": names["wrong_2"], "{order}": str(order)}
	var points := {}
	for key: String in anchors:
		points[key] = anchors[key]
	for key: String in names:
		points[key] = anchors[names[key]]
	var bad: Array = []
	var out: Dictionary = _fill({"acts": acts, "groups": groups, "sides": sides, "secret": secret, "extras": _a(def.get("extras"))},
			values, points, bad)
	if not bad.is_empty():
		for text: String in bad:
			errors.append("posición que no se entiende o anchor que no existe: «%s»" % text)
		return {}
	out["id"] = id
	var story := {}
	for source: Dictionary in [_d(data.get("story")), _d(data.get("shared")), _d(_d(data.get("files")).get(id))]:
		for section: String in source:
			if section.begins_with("_") or section == "mission" or not (source[section] is Dictionary):
				continue
			if not story.has(section):
				story[section] = {}
			(story[section] as Dictionary).merge(source[section], true)
	out["story"] = _fill(story, values, null, bad)
	return out


## Copia a fondo con las sustituciones {answer}… y, si hay `points`, las posiciones "@nombre+c,f" ya como [col, fila].
static func _fill(value: Variant, values: Dictionary, points: Variant, bad: Array) -> Variant:
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[_fill(key, values, null, bad)] = _fill(value[key], values, points, bad)
		return out
	if value is Array:
		return (value as Array).map(func(v: Variant) -> Variant: return _fill(v, values, points, bad))
	if not (value is String):
		return value
	var text: String = value
	if text.contains("{"):
		for key: String in values:
			text = text.replace(key, values[key])
	if points == null or not text.begins_with("@"):
		return text
	if _at_regex == null:
		_at_regex = RegEx.create_from_string(AT_PATTERN)
	var found := _at_regex.search(text)
	var cell := _a((points as Dictionary).get(found.get_string(1))) if found != null else []
	if cell.size() != 2:
		bad.append(text)
		return text
	return [int(_f(cell[0])) + found.get_string(2).to_int(), int(_f(cell[1])) + found.get_string(3).to_int()]


# ------------------------------------------------------------------ Lectura

static func _load(floor_number: int) -> Dictionary:
	if _cache.has(floor_number):
		return _cache[floor_number]
	var errors: Array = []
	var stem := DIR + "floor_%02d" % floor_number
	var data := {"floor": AuthoredFloor.meta(floor_number), "missions": _read(stem + "_missions.json", errors),
		"story": _read(stem + "_story.json", errors), "shared": _read(stem + "/shared.json", errors), "files": {}, "errors": errors}
	var dir := DirAccess.open(stem)
	if dir != null:
		for file: String in dir.get_files():
			if file.ends_with(".json") and file != "shared.json":
				data["files"][file.get_basename()] = _read(stem + "/" + file, errors)
	_cache[floor_number] = data
	return data


## {} si no existe; si está mal escrito, además apunta el error con su línea.
static func _read(path: String, errors: Array) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		errors.append("%s: JSON mal escrito en la línea %d (%s)" % [path.trim_prefix("res://"), json.get_error_line(), json.get_error_message()])
		return {}
	if not (json.data is Dictionary):
		errors.append("%s: no es un objeto JSON" % path.trim_prefix("res://"))
		return {}
	return json.data


static func _mission_of(data: Dictionary, id: String) -> Dictionary:
	return _d(_d(_d(data.get("files")).get(id)).get("mission"))


static func _d(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _a(value: Variant) -> Array:
	return value if value is Array else []


static func _f(value: Variant) -> float:
	return float(value) if value is float or value is int else 0.0


# ------------------------------------------------------------------ Revisión

static func _check(data: Dictionary, floor_number: int, notices: Array = []) -> PackedStringArray:
	var out: Array = _a(data.get("errors")).duplicate()  # Array: las lambdas lo comparten
	var files := _d(data.get("files"))
	var table := _d(data.get("missions"))
	if table.is_empty() and files.is_empty() and _d(data.get("shared")).is_empty():
		return PackedStringArray(out)
	_check_limits("floor_%02d_story.json" % floor_number, _d(data.get("story")), out)
	_check_limits("shared.json", _d(data.get("shared")), out)
	for id: String in files:
		_check_limits(id + ".json", _d(files[id]), out)
	if table.is_empty():
		out.append("falta floor_%02d_missions.json" % floor_number)
		return PackedStringArray(out)

	var floor_data := _d(data.get("floor"))
	var anchors := _d(table.get("anchors"))
	var ids: Array = []
	for raw: Variant in _a(table.get("pool")):
		if String(raw) == CLASSIC:
			continue
		ids.append(String(raw))
		if not files.has(String(raw)):
			out.append("%s: está en el pool y no existe floor_%02d/%s.json" % [raw, floor_number, raw])
	if _a(table.get("pool")).is_empty():
		out.append("el pool está vacío")
	for id: String in files:  # las que aún no están en el pool también se revisan
		if not ids.has(id) and _d(files[id]).has("mission"):
			ids.append(id)

	for twist_id: String in _d(table.get("twists")):
		for act: Variant in _a(_d(table["twists"][twist_id]).get("acts")):
			_check_search(_a(_d(act).get("steps")), "giro «%s»" % twist_id, out)
	for side_id: String in _d(table.get("sides")):
		_check_search(_a(_d(table["sides"][side_id]).get("steps")), "secundaria «%s»" % side_id, out)
	var grid := _grids(floor_data, floor_number)
	var seen := {}  # aviso -> true, para no repetirlo en cada variante
	var sides: Array = _d(table.get("sides")).keys()
	var pairs: Array = [sides] if sides.size() <= 2 else []
	if sides.size() > 2:
		for i in sides.size():
			for j in range(i + 1, sides.size()):
				pairs.append([sides[i], sides[j]])
	var orders := maxi(_a(_d(table.get("secret")).get("orders")).size(), 1)
	for id: String in ids:
		if not files.has(id):
			continue
		var def := _mission_of(data, id)
		var before := out.size()
		_check_mission(id, def, data, out)
		if out.size() > before and (_a(def.get("places")).size() != 3 or _a(def.get("acts")).size() != 4):
			continue
		var places := _a(def.get("places"))
		for twist: Variant in _a(def.get("twists")):
			for answer: Variant in places:
				for pair: Array in pairs:
					for order in orders:
						var wrong := places.filter(func(p: Variant) -> bool: return p != answer)
						var mission := {"id": id, "picks": {"twist": twist, "answer": answer, "wrong": wrong, "sides": pair, "order": order}}
						var errors: Array = []
						var found: Array = []
						var built := _assemble(data, mission, errors)
						if not built.is_empty():
							_check_variant(built, def, floor_data, grid, errors, found)
						for notice: String in found:
							if not notices.has(notice):
								notices.append(notice)
						for error: String in errors:
							var key := "%s: %s" % [id, error]
							if not seen.has(key):
								seen[key] = true
								out.append("%s  [p. ej. giro %s, sitio %s]" % [key, twist, answer])
	return PackedStringArray(out)


static func _check_limits(file: String, story: Dictionary, out: Array) -> void:
	var limit := func(text: Variant, max_length: int, what: String) -> void:
		if not (text is String) or (text as String).is_empty():
			out.append("%s: %s está vacío o no es texto" % [file, what])
		elif (text as String).length() > max_length:
			out.append("%s: %s pasa de %d letras (%d)" % [file, what, max_length, (text as String).length()])
	for key: String in _d(story.get("objectives")):
		limit.call(story["objectives"][key], 60, "objectives." + key)
	for key: String in _d(story.get("notices")):
		limit.call(story["notices"][key], 90, "notices." + key)
	for key: String in _d(story.get("clues")):
		var clue := _d(story["clues"][key])
		limit.call(clue.get("name"), 30, "clues.%s.name" % key)
		limit.call(clue.get("text"), 400, "clues.%s.text" % key)
	for key: String in _d(story.get("notes")):
		limit.call(_d(story["notes"][key]).get("text"), 400, "notes.%s.text" % key)
	for key: String in _d(story.get("choices")):
		var choice := _d(story["choices"][key])
		for option: String in choice:
			if choice[option] is Dictionary:
				limit.call(choice[option].get("label"), 30, "choices.%s.%s.label" % [key, option])
	for key: String in _d(story.get("dialogs")):
		var raw: Variant = story["dialogs"][key]
		var sets := {"": raw}
		if raw is Dictionary:
			sets = {}
			for class_id: String in CLASSES:
				sets["." + class_id] = _d(raw).get(class_id)
		for suffix: String in sets:
			var lines := _a(sets[suffix])
			var what := "dialogs." + key + suffix
			if lines.is_empty() or lines.size() > 6:
				out.append("%s: %s debe tener de 1 a 6 líneas" % [file, what])
			for line: Variant in lines:
				if _a(line).size() != 2:
					out.append("%s: %s tiene una línea que no es [quién, frase]" % [file, what])
					continue
				if not (String(line[0]) in WHO):
					out.append("%s: %s habla «%s», que no es un who permitido" % [file, what, line[0]])
				limit.call(line[1], 140, what + " (línea)")


## Lo que no depende de la variante.
static func _check_mission(id: String, def: Dictionary, data: Dictionary, out: Array) -> void:
	var table := _d(data.get("missions"))
	var say := func(text: String) -> void: out.append("%s: %s" % [id, text])
	if def.is_empty():
		say.call("falta la sección \"mission\"")
		return
	if String(def.get("id", "")) != id:
		say.call("mission.id debe ser «%s»" % id)
	if _f(def.get("weight", 1)) <= 0.0:
		say.call("weight debe ser mayor que 0")
	var places := _a(def.get("places"))
	if places.size() != 3 or places.any(func(p: Variant) -> bool: return not _d(table.get("anchors")).has(p) or places.count(p) > 1):
		say.call("places debe ser 3 anchors distintos que existan")
	var twists := _a(def.get("twists"))
	if twists.size() != 2:
		say.call("twists debe traer 2 giros")
	for twist: Variant in twists:
		if not _d(table.get("twists")).has(twist):
			say.call("no existe el giro «%s»" % twist)
	var floor_groups := _a(_d(data.get("floor")).get("groups")).map(func(g: Variant) -> String: return String(_d(g).get("id", "")))
	for group: Variant in _a(def.get("base_groups")):
		if not floor_groups.has(group):
			say.call("base_groups cita «%s», que no está en el piso" % group)
	var acts := _a(def.get("acts"))
	if acts.size() != 4 or not (acts[2] is String and acts[2] == "@twist"):
		say.call("acts debe ser [a1, a2, \"@twist\", a4]")
	for act: Variant in acts:
		_check_search(_a(_d(act).get("steps")), id, out)


## En los datos sin montar: el objeto bueno de un "search" va en @answer y los otros en @wrong_1 y @wrong_2.
static func _check_search(steps: Array, where: String, out: Array) -> void:
	for raw: Variant in steps:
		var step := _d(raw)
		if String(step.get("type", "")) != "search":
			continue
		var used: Array = []
		for item: Variant in _a(step.get("items")):
			var at := str(_d(item).get("at", ""))
			var site: Array = ["@answer", "@wrong_1", "@wrong_2"].filter(func(p: String) -> bool: return at.begins_with(p))
			if not site.is_empty() and bool(_d(item).get("good", false)) == (site[0] == "@answer"):
				used.append(site[0])
		used.sort()
		if used != ["@answer", "@wrong_1", "@wrong_2"]:
			out.append("%s: el paso «%s» (search) pide el bueno (good) en @answer y los otros en @wrong_1 y @wrong_2" % [where, step.get("id", "?")])


## {"broken": casillas alcanzables desde la entrada con el puente roto, "open": con el puente puesto, "grid": TileGrid}
static func _grids(floor_data: Dictionary, floor_number: int) -> Dictionary:
	var analysis := AuthoredFloor.build(floor_number)
	var grid := analysis.grid
	var broken := grid.reachable_from(analysis.spawn)
	for bridge: Variant in _a(floor_data.get("bridges")):
		var rect := _a(_d(bridge).get("rect"))
		if rect.size() == 4:
			for r in range(int(rect[1]), int(rect[1] + rect[3])):
				for c in range(int(rect[0]), int(rect[0] + rect[2])):
					grid.set_cell(c, r, TileGrid.FLOOR)
	return {"broken": broken, "open": grid.reachable_from(analysis.spawn), "grid": grid}


static func _check_variant(built: Dictionary, def: Dictionary, floor_data: Dictionary, grid: Dictionary, errors: Array, notices: Array) -> void:
	var story := _d(built["story"])
	var ids := {}          # ids de paso
	var steps: Array = []  # [paso, dónde, acto (índice) o -1]
	var acts := _a(built["acts"])
	for i in acts.size():
		var act := _d(acts[i])
		if String(act.get("id", "")) != "a%d" % (i + 1):
			errors.append("el acto %d debe llamarse a%d" % [i + 1, i + 1])
		_need(story, "acts", act.get("id"), errors)
		if bool(act.get("parallel", false)):
			_need(story, "objectives", act.get("objective"), errors)
		if _a(act.get("steps")).is_empty():
			errors.append("el acto %d no tiene pasos" % (i + 1))
		for step: Variant in _a(act.get("steps")):
			steps.append([_d(step), "paso «%s»" % _d(step).get("id", "?"), i])
	var secret := _d(built["secret"])
	for side: Variant in _a(built["sides"]):
		for step: Variant in _a(side.get("steps")):
			steps.append([_d(step), "secundaria «%s», paso «%s»" % [side["id"], _d(step).get("id", "?")], -1])
		if IVO_DEEDS.has(side.get("deed")):
			errors.append("la secundaria «%s» no puede decidir sobre Ivo" % side["id"])
	for step: Variant in _a(secret.get("steps")):
		steps.append([_d(step), "secreta, paso «%s»" % _d(step).get("id", "?"), -1])

	var groups := {}
	for raw: Variant in _a(built["groups"]):
		var group := _d(raw)
		var id := String(group.get("id", ""))
		if id.is_empty() or groups.has(id):
			errors.append("grupo sin id o repetido: «%s»" % id)
		groups[id] = group
		_need_kinds(group.get("kinds"), "grupo «%s»" % id, errors)

	var objects: Array = []   # [celda, qué es, quién]
	for key: String in ["bonfires", "chests", "notes"]:
		for spec: Variant in _a(floor_data.get(key)):
			objects.append([_d(spec).get("at"), "%s de floor_01.json" % key, "", true])

	var checked_groups := {}
	var mended := false
	var pending_mend := false
	var act_index := 0
	var xp := 0.0
	var completes := 0
	for entry: Array in steps:
		var step: Dictionary = entry[0]
		var where: String = entry[1]
		if entry[2] >= 0 and entry[2] != act_index:
			act_index = entry[2]
			mended = mended or pending_mend
		var area: PackedByteArray = grid["open"] if mended or entry[2] < 0 else grid["broken"]
		var type := String(step.get("type", ""))
		var step_id := String(step.get("id", ""))
		if step_id.is_empty() or ids.has(step_id):
			errors.append("id de paso vacío o repetido: «%s»" % step_id)
		ids[step_id] = true
		if not (type in TYPES):
			errors.append("%s: tipo no permitido «%s»" % [where, type])
		if entry[2] >= 0 and not bool(step.get("optional", false)):
			_need(story, "objectives", step.get("objective"), errors)
		elif step.has("objective"):
			_need(story, "objectives", step["objective"], errors)
		var step_xp := _f(step.get("xp", 0.0))
		if step_xp < 0.0 or step_xp > MAX_XP_STEP + 0.0001:
			errors.append("%s: xp debe ir de 0 a %s" % [where, MAX_XP_STEP])
		xp += step_xp
		_need_reward(step, where, errors)
		completes += int(bool(step.get("complete", false)))
		for key: String in ["dialog", "dialog_start", "again", "dialog_hint", "dialog_wrong"]:
			if step.has(key):
				for dialog: Variant in (_d(step[key]).values() if step[key] is Dictionary else [step[key]]):
					_need_dialog(story, dialog, errors)
		var position := func(value: Variant, what: String) -> void:
			_need_cell(value, "%s, %s" % [where, what], area, grid["grid"], errors)
			var cell := _a(value)
			if where.begins_with("secundaria") and cell.size() == 2:
				var index: int = int(_f(cell[1])) * grid["grid"].cols + int(_f(cell[0]))
				if index >= 0 and index < grid["open"].size() and grid["open"][index] == 1 and grid["broken"][index] == 0:
					notices.append("%s, %s: solo se alcanza con el puente abierto" % [where, what])
		var thing := func(spec: Dictionary, what: String, who: String, look_needed: bool) -> void:
			position.call(spec.get("at"), what)
			if look_needed or spec.has("look"):
				if not (String(spec.get("look", "")) in LOOKS):
					errors.append("%s, %s: look no permitido «%s»" % [where, what, spec.get("look", "")])
			if spec.has("clue"):
				_need_clue(story, spec["clue"], errors)
			objects.append([spec.get("at"), "%s (%s)" % [where, what], who, false])

		for need: String in {"talk": ["who", "at", "dialog"], "collect": ["items"], "search": ["items"], "reach": ["at"],
				"defend": ["at", "waves", "spawn"], "boss": ["group"], "choice": ["choice", "who", "outcomes"],
				"escort": ["who", "from", "to"], "sequence": ["items", "order"]}.get(type, []):
			if not step.has(need):
				errors.append("%s: falta «%s»" % [where, need])

		match type:
			"talk":
				_need_who(story, step.get("who"), errors)
				thing.call(step, "at", String(step.get("who", "")), false)
			"choice":
				_need_who(story, step.get("who"), errors)
				if step.has("at"):
					thing.call(step, "at", String(step.get("who", "")), false)
				var outcomes := _d(step.get("outcomes"))
				if outcomes.size() < 2 or outcomes.size() > 3:
					errors.append("%s: outcomes debe traer 2 o 3 opciones" % where)
				var choice := _d(_d(story.get("choices")).get(step.get("choice")))
				if choice.is_empty() or String(choice.get("prompt", "")).is_empty():
					errors.append("%s: no existe choices.%s (con prompt)" % [where, step.get("choice")])
				for key: String in outcomes:
					var texts := _d(choice.get(key))
					if not texts.has("label") or not texts.has("reply"):
						errors.append("%s: falta choices.%s.%s (label y reply)" % [where, step.get("choice"), key])
			"collect", "search", "sequence":
				var items := _a(step.get("items"))
				for n in items.size():
					thing.call(_d(items[n]), "objeto %d" % (n + 1), "", true)
				if type == "search":
					if step.has("wrong_spawns"):
						_need_kinds(step["wrong_spawns"], where + ", wrong_spawns", errors)
					var goods := items.filter(func(i: Variant) -> bool: return bool(_d(i).get("good", false)))
					if items.size() != 3 or goods.size() != 1:
						errors.append("%s: search pide 3 objetos y uno solo bueno" % where)
					if items.any(func(i: Variant) -> bool: return _d(i).get("look") != _d(items[0]).get("look")):
						errors.append("%s: los tres sitios deben tener el mismo look" % where)
				if type == "sequence":
					var item_ids := items.map(func(i: Variant) -> String: return String(_d(i).get("id", "")))
					for order: Variant in _a(secret.get("orders")):
						if _a(order).size() != items.size() or _a(order).any(func(o: Variant) -> bool: return not item_ids.has(o)):
							errors.append("%s: los órdenes de la secreta no casan con los id de los objetos" % where)
			"reach":
				position.call(step.get("at"), "at")
			"defend":
				position.call(step.get("at"), "at")
				for spot: Variant in _a(step.get("spawn")):
					position.call(spot, "spawn")
				for wave: Variant in _a(step.get("waves")):
					_need_kinds(wave, where, errors)
			"escort":
				for who: Variant in _a(step.get("who")):
					_need_who(story, who, errors)
				position.call(step.get("from"), "from")
				position.call(step.get("to"), "to")
				for ambush: Variant in _a(step.get("ambushes")):
					position.call(_d(ambush).get("at"), "ambushes")
					_need_kinds(_d(ambush).get("kinds"), where, errors)
		for spawn: Variant in _a(step.get("spawns")) + _a(_d(step.get("quiet")).get("spawns")):
			position.call(_d(spawn).get("at"), "spawns")
			_need_kinds(_d(spawn).get("kinds"), where, errors)
		if step.has("quiet"):
			_need_dialog(story, _d(step["quiet"]).get("dialog_alarm"), errors)

		var cited := _a(step.get("guard")) + _a(_d(step.get("quiet")).get("groups"))
		if type == "boss":
			cited.append(step.get("group"))
		for group_id: Variant in cited:
			if not groups.has(group_id):
				errors.append("%s: cita el grupo «%s», que no existe" % [where, group_id])
				continue
			checked_groups[group_id] = true
			position.call(groups[group_id].get("at"), "grupo «%s»" % group_id)
		if type == "boss" and groups.has(step.get("group")):
			var leader := String(step.get("leader", "crow_captain"))
			if not _a(groups[step["group"]].get("kinds")).has(leader):
				errors.append("%s: el grupo «%s» no lleva a su jefe (%s)" % [where, step["group"], leader])

		if _mends(step):
			if entry[2] >= 0 and bool(_d(acts[entry[2]]).get("parallel", false)):
				pending_mend = true
			else:
				mended = true

	for group_id: String in groups:
		var group: Dictionary = groups[group_id]
		if not checked_groups.has(group_id):
			_need_cell(group.get("at"), "grupo «%s»" % group_id, grid["open"], grid["grid"], errors)
		if group.has("spawn_on") and not ids.has(group["spawn_on"]) and _in_mission(def, group_id):
			errors.append("grupo «%s»: spawn_on cita el paso «%s», que no existe" % [group_id, group["spawn_on"]])
		if group.has("watch"):
			var to := _a(_d(group["watch"]).get("to"))
			if to.size() != 2:
				errors.append("grupo «%s»: watch necesita «to»" % group_id)
	var extras := _a(built["extras"])
	for raw: Variant in extras:
		var extra := _d(raw)
		var where := "extra «%s»" % extra.get("id", "?")
		_need_cell(extra.get("at"), where, grid["open"], grid["grid"], errors)
		if not (String(extra.get("look", "")) in LOOKS):
			errors.append("%s: look no permitido «%s»" % [where, extra.get("look", "")])
		if extra.has("clue"):
			_need_clue(story, extra["clue"], errors)
		_need_reward(extra, where, errors)
		objects.append([extra.get("at"), where, "", false])

	# Objetos demasiado juntos (la misma persona en el mismo sitio no cuenta: vuelve a hablar contigo).
	for i in objects.size():
		for j in range(i + 1, objects.size()):
			var a: Array = objects[i]
			var b: Array = objects[j]
			if (a[3] and b[3]) or _a(a[0]).size() != 2 or _a(b[0]).size() != 2 or _gap(a[0], b[0]) >= MIN_GAP:
				continue
			if not String(a[2]).is_empty() and a[2] == b[2] and _gap(a[0], b[0]) == 0.0:
				continue
			errors.append("objetos a menos de %s casillas: %s y %s" % [MIN_GAP, a[1], b[1]])

	if xp > MAX_XP + 0.0001:
		errors.append("la experiencia extra suma %.2f (máximo %s)" % [xp, MAX_XP])
	var last_steps := _a(_d(acts[-1]).get("steps")) if not acts.is_empty() else []
	var last := _d(last_steps[-1]) if not last_steps.is_empty() else {}
	var at := _a(last.get("at"))
	if completes != 1 or String(last.get("id", "")) != "leave" or String(last.get("type", "")) != "reach" or not bool(last.get("complete", false)) \
			or at.size() != 2 or int(_f(at[0])) != EXIT_AT[0] or int(_f(at[1])) != EXIT_AT[1] or _f(last.get("radius")) != EXIT_RADIUS:
		errors.append("el último paso debe ser «leave» (reach en %s, radius %d) y el único con complete" % [EXIT_AT, EXIT_RADIUS])
	_check_bridge(acts, errors)
	_check_paths(built, errors)


## Si el grupo es de la misión o del giro (los de secundarias solo valen cuando sale su secundaria).
static func _in_mission(def: Dictionary, group_id: String) -> bool:
	return _a(def.get("groups")).any(func(g: Variant) -> bool: return _d(g).get("id") == group_id)


static func _mends(step: Dictionary) -> bool:
	return bool(step.get("mends", String(step.get("type", "")) == "defend"))


## El puente tiene que quedar abierto en los tres primeros actos, se haga lo que se haga.
static func _check_bridge(acts: Array, errors: Array) -> void:
	var flags := {}  # marca de un paso condicionado que repara -> {"only": true, "not_flag": true}
	for i in mini(acts.size(), 3):
		for raw: Variant in _a(_d(acts[i]).get("steps")):
			var step := _d(raw)
			if not _mends(step) or bool(step.get("optional", false)):
				continue
			if not step.has("only"):
				return
			var only := _d(step["only"])
			for kind: String in only:
				var flag := String(only[kind])
				if not flags.has(flag):
					flags[flag] = {}
				flags[flag][kind] = true
	if not flags.values().any(func(f: Dictionary) -> bool: return f.size() == 2):
		errors.append("puente sin «mends»: algún paso de los actos 1 a 3 debe dejarlo abierto siempre")


## Recorre todos los caminos (marcas, pasos opcionales, alarmas y decisiones): cada uno, un solo acto sobre Ivo.
static func _check_paths(built: Dictionary, errors: Array) -> void:
	var set_somewhere := {"has_compass": true, "alarm": true}
	var read_somewhere: Array = []
	var extra_flags := {}   # de secundarias, secreta y extras: pueden estar o no
	var optional_steps: Array = []
	for side: Variant in _a(built["sides"]):
		optional_steps.append_array(_a(side.get("steps")))
	optional_steps.append_array(_a(_d(built["secret"]).get("steps")))
	for raw: Variant in optional_steps + _a(built["extras"]):
		var spec := _d(raw)
		for source: Variant in [spec] + _a(spec.get("items")):
			if _d(source).has("flag"):
				extra_flags[_d(source)["flag"]] = true
		if _d(spec.get("only")).size() > 0:
			read_somewhere.append_array(_d(spec["only"]).values())
	var states := {[].hash(): [{}, 0]}  # clave -> [marcas, actos sobre Ivo]
	for flag: Variant in extra_flags:
		set_somewhere[flag] = true
		states = _branch(states, func(s: Array) -> Array: return [s, _with(s, flag, 0)])
	for act: Variant in _a(built["acts"]):
		for raw: Variant in _a(_d(act).get("steps")):
			var step := _d(raw)
			var only := _d(step.get("only"))
			read_somewhere.append_array(only.values())
			states = _branch(states, func(s: Array) -> Array:
				if (only.has("flag") and not s[0].has(only["flag"])) or (only.has("not_flag") and s[0].has(only["not_flag"])):
					return [s]
				var results: Array = _step_paths(step, s, set_somewhere, errors)
				return results + [s] if bool(step.get("optional", false)) else results)
	for flag: Variant in read_somewhere:
		if not set_somewhere.has(flag):
			errors.append("«only» mira la marca «%s», que nadie pone" % flag)
	if states.values().any(func(s: Array) -> bool: return s[1] != 1):
		errors.append("no hay un único acto sobre Ivo por cada camino (spared_captain o delivered_captain)")


static func _step_paths(step: Dictionary, state: Array, set_somewhere: Dictionary, errors: Array) -> Array:
	var base := _with(state, step.get("flag"), _ivo(step, errors))
	var results: Array = [base]
	var type := String(step.get("type", ""))
	for raw: Variant in _a(step.get("items")):
		var item := _d(raw)
		if not item.has("flag"):
			continue
		set_somewhere[item["flag"]] = true
		if type == "search" and not bool(item.get("good", false)):
			for s: Array in results.duplicate():
				results.append(_with(s, item["flag"], 0))
		else:
			results = results.map(func(s: Array) -> Array: return _with(s, item["flag"], 0))
	if step.has("flag"):
		set_somewhere[step["flag"]] = true
	if step.has("quiet"):
		var needs: Variant = _d(step["quiet"]).get("needs")
		var alarmed := results.map(func(s: Array) -> Array: return _with(s, "alarm", 0))
		results = alarmed if needs != null and not state[0].has(needs) else results + alarmed
	if type == "choice":
		var chosen: Array = []
		for raw: Variant in _d(step.get("outcomes")).values():
			var outcome := _d(raw)
			if outcome.has("flag"):
				set_somewhere[outcome["flag"]] = true
			var deeds := _ivo(outcome, errors)
			chosen.append_array(results.map(func(s: Array) -> Array: return _with(s, outcome.get("flag"), deeds)))
		return chosen
	return results


static func _ivo(spec: Dictionary, errors: Array) -> int:
	var count := 0
	var deeds := _a(spec.get("deeds"))
	if spec.has("deed"):
		deeds = deeds + [spec]
	for raw: Variant in deeds:
		var deed := String(_d(raw).get("deed", ""))
		if deed.is_empty():
			errors.append("deeds debe ser una lista de {deed, tags}")
		if IVO_DEEDS.has(deed):
			count += 1
			if not _a(_d(raw).get("tags")).has(IVO_DEEDS[deed]):
				errors.append("%s debe llevar la etiqueta «%s»" % [deed, IVO_DEEDS[deed]])
	return count


static func _with(state: Array, flag: Variant, ivo: int) -> Array:
	var flags: Dictionary = state[0]
	if flag != null and not flags.has(flag):
		flags = flags.duplicate()
		flags[flag] = true
	return [flags, mini(state[1] + ivo, 2)]


static func _branch(states: Dictionary, next: Callable) -> Dictionary:
	var out := {}
	for state: Array in states.values():
		for result: Array in next.call(state):
			var keys: Array = result[0].keys()
			keys.sort()
			out[[keys, result[1]].hash()] = result
	return out


static func _gap(a: Array, b: Array) -> float:
	return Vector2(_f(a[0]), _f(a[1])).distance_to(Vector2(_f(b[0]), _f(b[1])))


static func _need_cell(value: Variant, what: String, area: PackedByteArray, grid: TileGrid, errors: Array) -> void:
	var cell := _a(value)
	if cell.size() != 2:
		errors.append("%s: falta la posición" % what)
		return
	var c := int(_f(cell[0]))
	var r := int(_f(cell[1]))
	if grid.blocks_move(c, r):
		errors.append("%s: [%d,%d] no es andable" % [what, c, r])
	elif area[r * grid.cols + c] == 0:
		errors.append("%s: [%d,%d] no se alcanza andando desde la entrada" % [what, c, r])


static func _need(story: Dictionary, section: String, key: Variant, errors: Array) -> void:
	if not (key is String) or not _d(story.get(section)).has(key):
		errors.append("no existe %s.%s" % [section, key])
	else:
		_need_filled(_d(story[section])[key], "%s.%s" % [section, key], errors)


## Un marcador como {answr} que nadie sustituye.
static func _need_filled(value: Variant, what: String, errors: Array) -> void:
	var text := str(value).replace("{n}", "").replace("{total}", "")
	var regex := RegEx.create_from_string("\\{[a-z_0-9]+\\}")
	var found := regex.search(text)
	if found != null:
		errors.append("%s: marcador sin sustituir %s" % [what, found.get_string()])


static func _need_dialog(story: Dictionary, key: Variant, errors: Array) -> void:
	_need(story, "dialogs", key, errors)
	var raw: Variant = _d(story.get("dialogs")).get(key, [])
	if raw is Dictionary and CLASSES.any(func(c: String) -> bool: return _a(raw.get(c)).is_empty()):
		errors.append("dialogs.%s: faltan clases (las cuatro)" % key)
	var sets: Array = (raw as Dictionary).values() if raw is Dictionary else [raw]
	for lines: Variant in sets:
		for line: Variant in _a(lines):
			if _a(line).size() == 2:
				_need_who(story, line[0], errors)


static func _need_clue(story: Dictionary, key: Variant, errors: Array) -> void:
	_need(story, "clues", key, errors)


static func _need_who(story: Dictionary, who: Variant, errors: Array) -> void:
	if not (who is String) or not (who in WHO):
		errors.append("who no permitido: «%s»" % who)
	elif not _d(story.get("who")).has(who):
		errors.append("no existe who.%s" % who)


static func _need_reward(spec: Dictionary, what: String, errors: Array) -> void:
	for id: Variant in _d(_d(spec.get("reward")).get("materials")):
		if MaterialCatalog.parse(str(id)).is_empty():
			errors.append("%s: el material «%s» de reward no existe" % [what, id])


static func _need_kinds(kinds: Variant, what: String, errors: Array) -> void:
	if _a(kinds).is_empty():
		errors.append("%s: sin enemigos (kinds)" % what)
	for kind: Variant in _a(kinds):
		if not (kind is String) or not EnemyCatalog.has_enemy(StringName(kind)):
			errors.append("%s: enemigo desconocido «%s»" % [what, kind])
