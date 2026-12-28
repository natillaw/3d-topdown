extends RefCounted
## Los actos de un piso hecho a mano, como datos: `acts` de floor_NN.json dice qué hay que hacer y dónde, y
## floor_NN_story.json lo cuenta. Aquí solo se lleva la cuenta; el servidor del piso pone las cosas en el mundo.
## Pasos que ya se juegan: "talk", "collect" (con "guard": grupos que hay que vencer antes) y "reach".

const PLAYABLE := ["talk", "collect", "reach"]

var acts: Array = []
var story: Dictionary = {}
var index := 0          # acto en curso; acts.size() = piso terminado
var done := {}          # id de paso -> true


func _init(floor_number: int, data: Dictionary) -> void:
	acts = data.get("acts", [])
	var path := "res://data/floors/floor_%02d_story.json" % floor_number
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	story = parsed if parsed is Dictionary else {}


## Los pasos que se pueden hacer ahora: en un acto "parallel", todos los que falten; si no, el primero.
func active() -> Array:
	if index >= acts.size():
		return []
	var left: Array = (acts[index]["steps"] as Array).filter(func(s: Dictionary) -> bool: return not done.has(s["id"]))
	return left if bool(acts[index].get("parallel", false)) else left.slice(0, 1)


func is_active(id: String) -> bool:
	return active().any(func(s: Dictionary) -> bool: return s["id"] == id)


## Da un paso por hecho. Devuelve true si con él se acaba el acto.
func complete(id: String) -> bool:
	done[id] = true
	if index < acts.size() and (acts[index]["steps"] as Array).all(func(s: Dictionary) -> bool: return done.has(s["id"])):
		index += 1
		return true
	return false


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
	index = int(saved.get("act", 0))
	done = {}
	for id: Variant in saved.get("done", []):
		done[String(id)] = true
