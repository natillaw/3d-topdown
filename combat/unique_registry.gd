## UniqueRegistry — objetos unicos (`data/uniques.json`): solo UN personaje del servidor puede conseguir cada uno.
##
## `claim` es atomico: devuelve true solo al primero. Hoy el "servidor" es el guardado local (`user://uniques_claimed.json`);
## al subir el juego, `provider` (id, personaje) -> bool lo sustituye por una llamada al servidor, que es quien decide
## quien llego primero. La simulacion no lee este registro: lo consultan la sesion, el generador de pisos y los efectos.
class_name UniqueRegistry
extends RefCounted

const PATH := "res://data/uniques.json"
const SAVE_PATH := "user://uniques_claimed.json"

## Si es false (pruebas, capturas) los reclamos solo viven en memoria.
static var persist: bool = true
## Servidor: Callable(id: String, owner: String) -> bool. Vacio = reclamo local.
static var provider: Callable = Callable()

static var _data: Dictionary = {}
static var _claimed: Dictionary = {}
static var _loaded: bool = false


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file != null:
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if parsed is Dictionary:
			_data = parsed
	if persist and OS.get_environment("PIXELCOMBAT_NO_SAVE").is_empty() and FileAccess.file_exists(SAVE_PATH):
		var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
		if saved is Dictionary:
			_claimed = saved


static func ids() -> Array:
	_ensure_loaded()
	var out: Array = (_data.get("uniques", {}) as Dictionary).keys()
	out.sort()
	return out


static func unique(id: String) -> Dictionary:
	_ensure_loaded()
	return ((_data.get("uniques", {}) as Dictionary).get(id, {}) as Dictionary).duplicate(true)


static func passive(id: String) -> Dictionary:
	_ensure_loaded()
	return ((_data.get("passives", {}) as Dictionary).get(id, {}) as Dictionary).duplicate(true)


static func is_available(id: String) -> bool:
	_ensure_loaded()
	return not unique(id).is_empty() and not _claimed.has(id)


static func owner_of(id: String) -> String:
	_ensure_loaded()
	return String(_claimed.get(id, ""))


## Pasos de cadena que van en el piso `floor_number`, solo de los unicos que siguen disponibles.
static func steps_for_floor(floor_number: int) -> Array:
	var out: Array = []
	for id: String in ids():
		if not is_available(id):
			continue
		var steps: Array = unique(id).get("steps", [])
		for index: int in range(steps.size()):
			var step: Dictionary = steps[index]
			if int(step["floor"]) == floor_number:
				var entry := step.duplicate(true)
				entry["unique"] = id
				entry["index"] = index + 1
				out.append(entry)
	return out


## Reclama el objeto para `owner`. true solo al primero; false si ya lo tiene otro (o no existe).
static func claim(id: String, owner: String) -> bool:
	_ensure_loaded()
	if unique(id).is_empty():
		return false
	if provider.is_valid():
		var granted: bool = bool(provider.call(id, owner))
		if granted:
			_claimed[id] = owner
		return granted
	if _claimed.has(id):
		return false
	_claimed[id] = owner
	_save()
	return true


static func _save() -> void:
	if not persist or not OS.get_environment("PIXELCOMBAT_NO_SAVE").is_empty():
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(_claimed, "\t"))


## Solo pruebas: olvida todos los reclamos (y no toca el disco).
static func reset_for_tests() -> void:
	_ensure_loaded()
	_claimed = {}
	persist = false
	provider = Callable()
