class_name ProgressStore
extends RefCounted
## Guardado del progreso, del lado del servidor, en un solo archivo:
##   {"version": 1, "state": PlayerSim.export_state(), "tower": TowerState.to_dict()}
## Cada parte se guarda sin pisar la otra. El aspecto va aparte (CharacterSave). Un archivo que no se entiende
## se aparta como .bak y se empieza de cero. Las pruebas y capturas usan SIEMPRE una ruta propia, nunca PATH.
## Un objeto puede llevar además `maker` (quién lo hizo, texto) e `history` (lista corta de hechos, textos).

const PATH := "user://progress.json"
const VERSION := 1
const STARTER := "res://data/starter_gear.json"
const HISTORY_MAX := 8


## Ruta que usan los clientes: PATH, o la de la variable PIXELCOMBAT_PROGRESS (pruebas).
static func client_path() -> String:
	var other := OS.get_environment("PIXELCOMBAT_PROGRESS")
	return PATH if other.is_empty() else other


## Carga el progreso en un PlayerSim recién creado. Sin partida es un personaje nuevo (con las piezas y el arma
## de inicio puestas).
static func load_into(player: PlayerSim, path := PATH) -> void:
	var data := _open(path)
	var state := _state_of(data)
	if not state.is_empty():
		player.import_state(state)
		return
	if data.has("state"):  # hay jugador, pero no se entiende
		_set_aside(path)
	_give_starter(player)
	_give_supplies(player)


static func save_from(player: PlayerSim, path := PATH) -> void:
	_put("state", player.export_state(), path)


## La clase de la partida guardada; "warrior" si no hay partida.
static func saved_class(path := PATH) -> String:
	var id := String(read(path).get("class_id", "warrior"))
	return id if ClassCatalog.has_class(id) else "warrior"


## Elige la clase al crear el personaje o en la pantalla de personaje, y la guarda. La primera vez que se juega
## una clase se reciben sus piezas y su arma, ya puestas; la mochila y el oro son de todas.
static func choose_class(class_id: String, path := PATH) -> void:
	if not ClassCatalog.has_class(class_id):
		return
	var fresh := read(path).is_empty()
	var world := CombatWorld.new(1)
	var player := world.player
	player.safe_zone = true
	if not fresh:
		load_into(player, path)
	var known := player.progress.has(class_id) or (class_id == player.class_id and not fresh)
	player.switch_class(class_id)
	if fresh:
		player.progress.erase("warrior")  # el guerrero de fábrica no se ha jugado
	if not known:
		_give_starter(player)
	if fresh:
		_give_supplies(player)
	save_from(player, path)


## Estado de la torre (pisos, marcas, misiones y memoria de actos). Sin partida, uno nuevo. La primera vez que se
## abre la torre de una partida que existe se le crea su semilla (aquí, fuera de la simulación) y se guarda.
static func load_tower(path := PATH) -> TowerState:
	var data := _open(path)
	var saved: Variant = data.get("tower")
	var raw: Dictionary = saved if saved is Dictionary else {}
	var tower := TowerState.from_dict(raw)
	if tower.player_seed == 0 and not data.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		tower.player_seed = rng.randi_range(1, 2147483647)
		raw["player_seed"] = tower.player_seed
		_put("tower", raw, path)
	return tower


static func save_tower(tower: TowerState, path := PATH) -> void:
	_put("tower", tower.to_dict(), path)


## El avance a medias de un piso hecho a mano (hoguera, acto, cofres y enemigos caídos), o {}.
static func load_floor(number: int, path := PATH) -> Dictionary:
	var saved: Variant = _open(path).get("floor_%d" % number)
	return saved if saved is Dictionary else {}


static func save_floor(number: int, data: Dictionary, path := PATH) -> void:
	_put("floor_%d" % number, data, path)


## El estado del jugador ya saneado, o {} si no hay o no vale. No escribe nada.
static func read(path := PATH) -> Dictionary:
	return _state_of(_parse(path))


static func _state_of(data: Dictionary) -> Dictionary:
	var state: Variant = data.get("state")
	if not (state is Dictionary) or not ((state as Dictionary).get("progress") is Dictionary):
		return {}
	return _clean(state)


## El archivo entero, o {} si no existe o no es una partida de esta versión.
static func _parse(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()  # JSON.parse_string escribiría un error en la consola
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not (json.data is Dictionary):
		return {}
	var version: Variant = (json.data as Dictionary).get("version")
	if not (version is float or version is int) or int(version) != VERSION:
		return {}
	return json.data


## Como _parse, pero antes aparta lo que no se entiende para que nada lo pise.
static func _open(path: String) -> Dictionary:
	var data := _parse(path)
	if data.is_empty() and FileAccess.file_exists(path):
		_set_aside(path)
	return data


static func _set_aside(path: String) -> void:
	if FileAccess.file_exists(path):
		push_warning("Partida ilegible: se aparta en %s.bak y se empieza de cero." % path)
		_move(path, path + ".bak")


## Varias partes ("state", "tower", "floor_1"…) en una sola escritura: un corte no deja unas sí y otras no.
## Escritura segura: primero a un archivo temporal y después se renombra encima del bueno.
static func save_parts(parts: Dictionary, path := PATH) -> void:
	var data := _open(path)
	data["version"] = VERSION
	var old: Variant = data.get("tower")
	data.merge(parts, true)
	# La semilla de la partida se conserva aunque quien guarda traiga una torre sin ella.
	var tower: Variant = parts.get("tower")
	if tower is Dictionary and old is Dictionary and TowerState.from_dict(tower).player_seed == 0 and (old as Dictionary).has("player_seed"):
		data["tower"] = (tower as Dictionary).merged({"player_seed": old["player_seed"]}, true)
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("No se pudo guardar el progreso en %s (error %d)." % [temp, FileAccess.get_open_error()])
		return
	file.store_string(JSON.stringify(data, "\t"))
	var error := file.get_error()
	file.close()
	if error != OK or _move(temp, path) != OK:
		push_warning("No se pudo guardar el progreso en %s." % path)


static func _put(key: String, value: Dictionary, path: String) -> void:
	save_parts({key: value}, path)


static func _move(from: String, to: String) -> int:
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))


## Lo que lleva en la bolsa quien empieza (starter_gear.json > consumables): para que descubra las teclas rápidas.
static func _give_supplies(player: PlayerSim) -> void:
	var table: Variant = JSON.parse_string(FileAccess.get_file_as_string(STARTER))
	if table is Dictionary:
		for id: String in (table as Dictionary).get("consumables", {}):
			player.add_consumable(id, int(table["consumables"][id]))


static func _give_starter(player: PlayerSim) -> void:
	var table: Variant = JSON.parse_string(FileAccess.get_file_as_string(STARTER))
	if not (table is Dictionary):
		return
	var rng := RandomNumberGenerator.new()  # las comunes no tienen afijos: salen siempre iguales
	for id: String in (table as Dictionary).get(player.class_id, []):
		var piece := ItemGen.roll_item(rng, 1, "common", "", "", id)
		var slot := String(ItemCatalog.item(id)["slot"])
		if player.equipment.has(slot):
			player.add_item(piece)
		else:
			player.equipment[slot] = piece
	player._refresh_gear()


## Quita lo que PlayerSim.import_state no sabría tragar de un archivo tocado a mano.
static func _clean(state: Dictionary) -> Dictionary:
	for key: String in ["bag", "bank"]:
		state[key] = _items(state.get(key))
	var progress: Dictionary = state["progress"]
	for id: String in progress.keys():
		if not (progress[id] is Dictionary):
			progress.erase(id)
			continue
		var saved: Dictionary = progress[id]
		for key: String in ["level", "xp"]:
			var value: Variant = saved.get(key)
			saved[key] = int(value) if value is float or value is int else 0
		saved["level"] = clampi(saved["level"], 1, Progression.max_level())
		saved["xp"] = maxi(saved["xp"], 0)
		for key: String in ["loadout", "talents", "orbs"]:
			if saved.has(key) and not (saved[key] is Dictionary):
				saved.erase(key)
		if saved.has("equipment"):
			var equipment := {}
			if saved["equipment"] is Dictionary:
				for slot: String in saved["equipment"]:
					if _sound(saved["equipment"][slot]):
						equipment[slot] = saved["equipment"][slot]
			saved["equipment"] = equipment
	return state


static func _items(raw: Variant) -> Array:
	return (raw as Array).filter(_sound) if raw is Array else []


## Los campos extra de un objeto se conservan si tienen la forma esperada; si no, se quitan.
static func _tidy(piece: Dictionary) -> void:
	if piece.has("maker") and not (piece["maker"] is String):
		piece.erase("maker")
	if piece.has("history"):
		var facts: Array = piece["history"] if piece["history"] is Array else []
		piece["history"] = facts.filter(func(f: Variant) -> bool: return f is String).slice(-HISTORY_MAX)


static func _sound(piece: Variant) -> bool:
	if not ItemCatalog.is_valid_item(piece):
		return false
	var values: Array = [(piece as Dictionary).get("tier", 1)] + ((piece as Dictionary)["stats"] as Dictionary).values()
	if not values.all(func(v: Variant) -> bool: return v is float or v is int):
		return false
	_tidy(piece)
	return true
