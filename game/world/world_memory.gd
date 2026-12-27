## WorldMemory — lo que la Torre recuerda de lo que hace el jugador (actos) y lo que ya cerro para siempre (bloqueos).
##
## Un acto es `{id, floor, tags}` ("freed_prisoner", piso 3). Se guardan con la partida (TowerState.to_dict > "memory") y alimentan los
## ecos (game/echoes.gd, data/echoes.json). Es solo datos: no usa azar ni reloj, asi que sigue siendo determinista. Los guardados antiguos no
## tienen "memory" y arrancan vacios.
class_name WorldMemory
extends RefCounted

const MAX_DEEDS := 200

## [{id: String, floor: int, tags: Array}] en el orden en que ocurrieron.
var deeds: Array = []
## Contenido que se cerro para esta partida: id de evento -> true (ver Echoes: efecto lock_event).
var locks: Dictionary = {}


func record(id: String, floor_number: int, tags: Array = []) -> void:
	var clean: Array = []
	for tag: Variant in tags:
		clean.append(String(tag))
	deeds.append({"id": id, "floor": floor_number, "tags": clean})
	while deeds.size() > MAX_DEEDS:
		deeds.pop_front()


func count(id: String) -> int:
	var total := 0
	for deed: Dictionary in deeds:
		if String(deed["id"]) == id:
			total += 1
	return total


func has(id: String) -> bool:
	return count(id) > 0


## Piso del ultimo acto con ese id, o 0 si no ha ocurrido.
func last_floor(id: String) -> int:
	for i: int in range(deeds.size() - 1, -1, -1):
		if String((deeds[i] as Dictionary)["id"]) == id:
			return int((deeds[i] as Dictionary)["floor"])
	return 0


## Piso del ultimo acto que lleva esa etiqueta, o 0.
func last_floor_tag(tag: String) -> int:
	for i: int in range(deeds.size() - 1, -1, -1):
		if ((deeds[i] as Dictionary)["tags"] as Array).has(tag):
			return int((deeds[i] as Dictionary)["floor"])
	return 0


func count_tag(tag: String) -> int:
	var total := 0
	for deed: Dictionary in deeds:
		if (deed["tags"] as Array).has(tag):
			total += 1
	return total


func lock(id: String) -> void:
	locks[id] = true


func is_locked(id: String) -> bool:
	return bool(locks.get(id, false))


func to_dict() -> Dictionary:
	return {"deeds": deeds.duplicate(true), "locks": locks.duplicate()}


## Tolerante: lo que no tiene el tipo esperado se ignora.
static func from_dict(data: Variant) -> WorldMemory:
	var memory := WorldMemory.new()
	if not (data is Dictionary):
		return memory
	var saved: Variant = (data as Dictionary).get("deeds", [])
	if saved is Array:
		for entry: Variant in (saved as Array):
			if entry is Dictionary and (entry as Dictionary).has("id"):
				var tags: Array = []
				var raw: Variant = (entry as Dictionary).get("tags", [])
				if raw is Array:
					for tag: Variant in (raw as Array):
						tags.append(String(tag))
				memory.deeds.append({"id": String((entry as Dictionary)["id"]), "floor": int(float((entry as Dictionary).get("floor", 0))), "tags": tags})
	var saved_locks: Variant = (data as Dictionary).get("locks", {})
	if saved_locks is Dictionary:
		for key: Variant in (saved_locks as Dictionary):
			memory.locks[String(key)] = bool((saved_locks as Dictionary)[key])
	return memory
