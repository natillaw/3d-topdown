extends RefCounted
## Los actos de un piso hecho a mano, como datos: `acts` de floor_NN.json (o de la misión montada) dice qué hay que hacer
## y dónde, y la historia lo cuenta. Aquí solo se lleva la cuenta (actos, secundarias y secreta, condiciones de cada
## paso); lo que cada paso hace en el mundo está en net/floor_steps.gd.

var acts: Array = []
var story: Dictionary = {}
var sides: Array = []   # secundarias y secreta: {id, from_act, steps, deed, tags}
var flags: Dictionary = {}  # marcas de la misión (las de TowerState.missions)
var index := 0          # acto en curso; acts.size() = piso terminado
var done := {}          # id de paso -> true (hecho o saltado)
var skipped := {}       # id de paso -> true: no se cumplía su `only` cuando le tocaba
var closed_sides := {}  # id de secundaria -> true
# Los pasos en curso, calculados una vez hasta el siguiente cambio (se preguntan por cada objeto en cada tick).
# Lo rehacen `complete`, `settle` y `restore`; `settle` se llama al principio y al final de cada tick.
var _now: Array = []
var _now_ids := {}
var _stale := true


## `assembled` = la misión montada (FloorMissions.assemble); vacío = floor_NN.json con floor_NN_story.json.
func _init(floor_number: int, data: Dictionary, assembled := {}) -> void:
	if not assembled.is_empty():
		acts = assembled.get("acts", [])
		story = assembled.get("story", {})
		for side: Dictionary in assembled.get("sides", []):
			sides.append(side)
		var secret: Dictionary = assembled.get("secret", {})
		if not secret.is_empty():
			var out := secret.duplicate()
			out["id"] = "secret"
			sides.append(out)
		return
	acts = data.get("acts", [])
	var path := "res://data/floors/floor_%02d_story.json" % floor_number
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	story = parsed if parsed is Dictionary else {}


## Los pasos del acto que se pueden hacer ahora: en un acto "parallel", todos los que falten; si no, el primero (y los
## opcionales que vayan delante, que no detienen a nadie).
func active() -> Array:
	if index >= acts.size():
		return []
	return _open(acts[index]["steps"], bool(acts[index].get("parallel", false)))


## Los de las secundarias y la secreta, que van aparte y no salen en el objetivo.
func side_active() -> Array:
	var out: Array = []
	for side: Dictionary in sides:
		if index >= int(side.get("from_act", 0)) and not closed_sides.has(side["id"]):
			out.append_array(_open(side["steps"], false))
	return out


## No modificar el Array que devuelve.
func every_active() -> Array:
	if _stale:
		_stale = false
		_now = active() + side_active()
		_now_ids = {}
		for step: Dictionary in _now:
			_now_ids[step["id"]] = true
	return _now


func is_active(id: String) -> bool:
	every_active()
	return _now_ids.has(id)


## Da un paso por hecho; `settle` cierra después lo que se haya quedado completo.
func complete(id: String) -> void:
	done[id] = true
	_stale = true


## Salta lo que no toca y cierra actos y secundarias. Devuelve {"acts": cuántos se cerraron, "sides": las cerradas}.
func settle() -> Dictionary:
	var closed := 0
	while index < acts.size() and _finished(acts[index]["steps"], bool(acts[index].get("parallel", false))):
		index += 1
		closed += 1
	var ended: Array = []
	for side: Dictionary in sides:
		if index >= int(side.get("from_act", 0)) and not closed_sides.has(side["id"]) and _finished(side["steps"], false):
			closed_sides[side["id"]] = true
			ended.append(side)
	_stale = true
	return {"acts": closed, "sides": ended}


func _allowed(step: Dictionary) -> bool:
	var only: Dictionary = step.get("only", {})
	if only.has("flag") and not flags.has(String(only["flag"])):
		return false
	return not (only.has("not_flag") and flags.has(String(only["not_flag"])))


func _open(steps: Array, parallel: bool) -> Array:
	var out: Array = []
	for step: Dictionary in steps:
		if done.has(step["id"]) or not _allowed(step):
			continue
		out.append(step)
		if not parallel and not bool(step.get("optional", false)):
			break
	return out


## Marca como saltado lo que le toca y no cumple su condición; true si ya no queda nada obligatorio.
func _finished(steps: Array, parallel: bool) -> bool:
	for step: Dictionary in steps:
		if done.has(step["id"]):
			continue
		if not _allowed(step):
			done[step["id"]] = true
			skipped[step["id"]] = true
		elif not bool(step.get("optional", false)):
			if not parallel:
				return false
	return not steps.any(func(s: Dictionary) -> bool: return not done.has(s["id"]) and not bool(s.get("optional", false)))


func text(section: String, key: String) -> String:
	return String((story.get(section, {}) as Dictionary).get(key, key))


func entry(section: String, key: String) -> Dictionary:
	var out: Variant = (story.get(section, {}) as Dictionary).get(key, {})
	return out if out is Dictionary else {}


## Las líneas de un diálogo como [[nombre, frase]]; si cambia según la clase, las del maestro del héroe.
func dialog(key: String, class_id: String) -> Array:
	var raw: Variant = (story.get("dialogs", {}) as Dictionary).get(key, [])
	if raw is Dictionary:
		raw = (raw as Dictionary).get(class_id, [])
	var out: Array = []
	for line: Array in raw:
		out.append([text("who", String(line[0])), String(line[1])])
	return out


func act_title() -> String:
	return text("acts", String(acts[index]["id"])) if index < acts.size() else ""


func to_dict() -> Dictionary:
	return {"act": index, "done": done.keys()}


func restore(saved: Dictionary) -> void:
	_stale = true
	index = int(saved.get("act", 0))
	done = {}
	for id: Variant in saved.get("done", []):
		done[String(id)] = true
	skipped = {}
	for id: Variant in saved.get("skipped", []):
		skipped[String(id)] = true
	closed_sides = {}
	for id: Variant in saved.get("sides", []):
		closed_sides[String(id)] = true
