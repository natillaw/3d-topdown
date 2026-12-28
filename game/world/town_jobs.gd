class_name TownJobs
extends RefCounted
## Encargos que nacen de lo que cada habitante quiere y sucesos que le pasan al pueblo (data/town_jobs.json).
## Solo reglas: el estado vive en TownMind (jobs, event, events_done) y los efectos se aplican a sus mentes.
## Nada caduca: quien descansa una semana lo encuentra todo donde lo dejó.

const PATH := "res://data/town_jobs.json"
## Encargos abiertos a la vez, entre los que te ofrecen y los que llevas.
const OPEN_MAX := 2

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			_data = parsed
	return _data


static func job(id: String) -> Dictionary:
	for entry: Dictionary in data()["jobs"]:
		if entry["id"] == id:
			return entry
	return {}


static func event(id: String) -> Dictionary:
	for entry: Dictionary in data()["events"]:
		if entry["id"] == id:
			return entry
	return {}


## Si el encargo está ofrecido o en marcha.
static func _open(town: TownMind, id: String) -> bool:
	var state: Dictionary = town.jobs.get(id, {})
	return not String(state.get("at", "")).is_empty() and not state.has("end")


## Pone en la mesa lo que toque: hasta dos encargos y, como mucho, un suceso (uno nuevo por día).
static func update(town: TownMind, tower: TowerState) -> void:
	var open := 0
	for entry: Dictionary in data()["jobs"]:
		if _open(town, entry["id"]):
			open += 1
	for entry: Dictionary in data()["jobs"]:
		var id: String = entry["id"]
		var state: Dictionary = town.jobs.get(id, {})
		if open >= OPEN_MAX:
			break
		if _open(town, id) or state.has("end") or town.step < int(state.get("wait", 0)):
			continue
		if not town.is_absent(entry["giver"], tower) and town.matches(entry["when"], entry["giver"], tower):
			town.jobs[id] = {"at": "offer"}
			open += 1
	if town.event.is_empty() and (town.events_done.is_empty() or town.day > town.event_day):
		for entry: Dictionary in data()["events"]:
			if not town.events_done.has(entry["id"]) and (entry["when_any"] as Array).any(
					func(when: Dictionary) -> bool: return town.matches(when, "tavern", tower)):
				town.event = entry["id"]
				break


## El paso de un encargo en marcha que toca hablar con `npc`, como decisión en pantalla. {} si ninguno.
static func stage_prompt(town: TownMind, npc: String, tower: TowerState) -> Dictionary:
	for entry: Dictionary in data()["jobs"]:
		if not _open(town, entry["id"]):
			continue
		var at: String = town.jobs[entry["id"]]["at"]
		var stage: Dictionary = entry["stages"].get(at, {})
		if stage.get("with", "") == npc and town.matches(stage.get("when", {}), npc, tower):
			return {"id": "job:%s:%s" % [entry["id"], at], "line": stage["line"], "options": stage["options"]}
	return {}


## Lo que `npc` quiere pedirte y aún no has contestado. {} si nada.
static func offer_prompt(town: TownMind, npc: String) -> Dictionary:
	for entry: Dictionary in data()["jobs"]:
		if entry["giver"] == npc and town.jobs.get(entry["id"], {}).get("at", "") == "offer":
			return {"id": "job:" + String(entry["id"]), "line": entry["offer"],
				"options": [{"text": entry["accept"][0]}, {"text": entry["decline"][0]}]}
	return {}


## El encargo en que alguien te va siguiendo: {who, to: [columna, fila], id: decisión al llegar, line, options}.
static func following(town: TownMind) -> Dictionary:
	for entry: Dictionary in data()["jobs"]:
		if not _open(town, entry["id"]):
			continue
		var at: String = town.jobs[entry["id"]]["at"]
		var stage: Dictionary = entry["stages"].get(at, {})
		if stage.has("follow"):
			return {"who": stage["follow"], "to": stage["to"], "id": "job:%s:%s" % [entry["id"], at],
				"line": stage["line"], "options": stage["options"]}
	return {}


## El suceso en curso, como decisión en la plaza. {} si no hay.
static func event_prompt(town: TownMind) -> Dictionary:
	var entry := event(town.event)
	if entry.is_empty():
		return {}
	return {"id": "event:" + town.event, "title": entry["title"], "at": entry["at"], "line": entry["line"], "options": entry["options"]}


## Aplica una respuesta a un encargo o suceso. Devuelve lo que te contestan, o "" si no vale.
static func choose(town: TownMind, prompt_id: String, index: int, tower: TowerState) -> String:
	var parts := prompt_id.split(":")
	var reply := ""
	if parts[0] == "event":
		var entry := event(parts[1])
		if town.event != parts[1] or index < 0 or index >= (entry["options"] as Array).size():
			return ""
		var option: Dictionary = entry["options"][index]
		town.event = ""
		town.events_done[parts[1]] = option["end"]
		town.event_day = town.day
		_finish(town, tower, parts[1], option["end"], entry["ends"][option["end"]])
		reply = option["reply"]
	else:
		var entry := job(parts[1])
		var at: String = "offer" if parts.size() < 3 else parts[2]
		if entry.is_empty() or town.jobs.get(parts[1], {}).get("at", "") != at or town.jobs[parts[1]].has("end"):
			return ""
		if at == "offer":
			if index != 0 and index != 1:
				return ""
			# Decir que no tampoco castiga: lo volverá a pedir más adelante.
			town.jobs[parts[1]] = {"at": (entry["stages"] as Dictionary).keys()[0]} if index == 0 else {"at": "", "wait": town.step + 2}
			reply = entry["accept" if index == 0 else "decline"][1]
		else:
			var options: Array = entry["stages"][at]["options"]
			if index < 0 or index >= options.size():
				return ""
			var option: Dictionary = options[index]
			if option.has("end"):
				town.jobs[parts[1]] = {"at": at, "end": option["end"]}
				_finish(town, tower, parts[1], option["end"], entry["ends"][option["end"]])
			else:
				town.jobs[parts[1]] = {"at": option["next"]}
			reply = option["reply"]
	update(town, tower)
	return reply


static func _finish(town: TownMind, tower: TowerState, id: String, how: String, end: Dictionary) -> void:
	for npc: String in end["feel"]:
		town.mind(npc).feel(end["feel"][npc])
	for flag: String in end.get("flags", []):
		tower.set_flag(flag)
	tower.set_flag("job_%s_%s" % [id, how])
	town.note(end["text"])


## [[clave, final]] de todo lo que ya se ha resuelto.
static func _done(town: TownMind) -> Array:
	var out: Array = []
	for entry: Dictionary in data()["jobs"]:
		var how := String(town.jobs.get(entry["id"], {}).get("end", ""))
		if entry["ends"].has(how):
			out.append([entry["id"], entry["ends"][how]])
	for entry: Dictionary in data()["events"]:
		var how := String(town.events_done.get(entry["id"], ""))
		if entry["ends"].has(how):
			out.append([entry["id"], entry["ends"][how]])
	return out


## Frases que `npc` gana por cómo acabaron las cosas: [[clave, frase]].
static func after_lines(town: TownMind, npc: String) -> Array:
	var out: Array = []
	for pair: Array in _done(town):
		if pair[1].get("after", {}).has(npc):
			out.append(["after:" + String(pair[0]), pair[1]["after"][npc]])
	return out


## Lo que se ha quedado en la plaza: [{kind, at: [columna, fila]}], incluido el suceso sin resolver.
static func props(town: TownMind) -> Array:
	var out: Array = []
	for pair: Array in _done(town):
		var prop: Array = pair[1].get("prop", [])
		if prop.size() == 3:
			out.append({"kind": prop[0], "at": [prop[1], prop[2]]})
	var now := event(town.event)
	if not now.is_empty():
		out.append({"kind": now["prop"], "at": now["at"]})
	return out


## Quién se ha ido a otro sitio por lo que está pasando: {habitante: [columna, fila]}.
static func gather(town: TownMind) -> Dictionary:
	return event(town.event).get("gather", {})


## Lo que tienes entre manos: [{title, note}].
static func journal(town: TownMind, tower: TowerState) -> Array:
	var out: Array = []
	var now := event(town.event)
	if not now.is_empty():
		out.append({"title": now["title"], "note": String(now["note"]) + " Está en la plaza."})
	for entry: Dictionary in data()["jobs"]:
		if not _open(town, entry["id"]):
			continue
		var at: String = town.jobs[entry["id"]]["at"]
		var note := "%s quiere pedirte algo." % TownMind.short(entry["giver"]) if at == "offer" else String(entry["stages"][at]["note"])
		out.append({"title": entry["title"], "note": note})
	return out


## Errores de data/town_jobs.json (vacío = bien); lo usa la prueba.
static func validate() -> Array[String]:
	var errors: Array[String] = []
	var people := TownMind.people()
	var types: Array = (JSON.parse_string(FileAccess.get_file_as_string("res://data/missions.json")) as Dictionary)["missions"].map(
			func(m: Dictionary) -> String: return m["id"])
	var sources: Array = (JSON.parse_string(FileAccess.get_file_as_string("res://data/events.json")) as Dictionary)["events"].map(
			func(e: Dictionary) -> String: return e["id"])
	var check_end := func(end: Dictionary, at: String) -> void:
		if String(end.get("text", "")).is_empty() or (end.get("feel", {}) as Dictionary).is_empty():
			errors.append("%s: un final necesita crónica y a quién le importa" % at)
		for npc: String in (end.get("feel", {}) as Dictionary).keys() + (end.get("after", {}) as Dictionary).keys():
			if not people.has(npc):
				errors.append("%s: habitante desconocido %s" % [at, npc])
	for entry: Dictionary in data()["jobs"]:
		var id: String = entry["id"]
		if not people.has(entry["giver"]) or not types.has(entry["mission"]) or (entry["ends"] as Dictionary).size() < 2:
			errors.append("%s: falta quién lo pide, tipo de misión conocido o un segundo final" % id)
		var reached := {}
		for name: String in entry["stages"]:
			var stage: Dictionary = entry["stages"][name]
			if not people.has(stage.get("with", stage.get("follow", ""))):
				errors.append("%s.%s: sin interlocutor" % [id, name])
			var count := (stage["options"] as Array).size()
			if count < 1 or count > 3:
				errors.append("%s.%s: de 1 a 3 respuestas" % [id, name])
			for option: Dictionary in stage["options"]:
				if option.has("end"):
					reached[option["end"]] = true
					if not entry["ends"].has(option["end"]):
						errors.append("%s.%s: final desconocido %s" % [id, name, option["end"]])
				elif not entry["stages"].has(option.get("next", "")):
					errors.append("%s.%s: paso desconocido" % [id, name])
		for how: String in entry["ends"]:
			if not reached.has(how):
				errors.append("%s: no se llega al final %s" % [id, how])
			check_end.call(entry["ends"][how], id)
	for entry: Dictionary in data()["events"]:
		var id: String = entry["id"]
		if not sources.has(entry["source"]) or (entry["options"] as Array).size() < 2:
			errors.append("%s: suceso heredado desconocido o sin decisión" % id)
		for option: Dictionary in entry["options"]:
			if not entry["ends"].has(option.get("end", "")):
				errors.append("%s: respuesta sin final" % id)
		for how: String in entry["ends"]:
			check_end.call(entry["ends"][how], id)
	return errors
