## TowerState — progreso del jugador en la torre (lo que se guarda en disco).
##
## Un piso se identifica por su numero y la semilla del mundo (TowerGenerator es
## determinista), asi que basta con recordar que pisos se han completado. Regla
## de la torre: no se puede entrar a un piso sin haber completado el anterior; los
## pisos completados se pueden volver a visitar (sus enemigos reaparecen siempre).
class_name TowerState
extends RefCounted

var world_seed: int = 20261110
## piso -> {completed: bool, visits: int}
var floors: Dictionary = {}
## Ultimo piso en el que estuvo el jugador (la puerta de la ciudad lo propone).
var last_floor: int = 1
## Banderas narrativas persistentes (hitos del mundo): rask_defeated, veyra_defeated, garrick_defeated...
var flags: Dictionary = {}
## Marco de misiones: ofertas por piso, misiones activas y reclamadas, cadenas y secretos (se guarda con la torre).
var quests: QuestManager = QuestManager.new(flags, world_seed)
## Lo que la Torre recuerda de los actos del jugador y lo que ya cerro (ver WorldMemory y game/echoes.gd).
var memory: WorldMemory = WorldMemory.new()
## Lo que sabe, opina y persigue la gente de Albor (ver TownMind y data/npc_minds.json).
var town: TownMind = TownMind.new()
## El mini-jefe elite errante ya fue derrotado (solo aparece una vez por partida).
var elite_defeated: bool = false
## Alma caida al morir en un piso (ver data/death.json): {floor, x, y, xp, gold}; vacio si no hay ninguna por recoger.
var soul: Dictionary = {}
## Semilla propia de esta partida (0 = sin poner; la crea ProgressStore): decide las misiones de cada piso.
var player_seed: int = 0
## "piso" -> {id, version, picks: {twist, answer, wrong, sides, order}, flags} (ver FloorMissions).
var missions: Dictionary = {}


## Piso en el que toca el elite errante, o 0 si no hay (ya derrotado o no tocaba).
func elite_floor() -> int:
	return 0 if elite_defeated else TowerCatalog.elite_floor(world_seed)


func set_flag(flag: String) -> void:
	flags[flag] = true


func has_flag(flag: String) -> bool:
	return bool(flags.get(flag, false))


## Etapa narrativa (0 inicio, 1 tras el piso 5, 2 tras el piso 9, 3 tras vencer a Garrick): decide lo que dicen los PNJ.
func story_stage() -> int:
	if has_flag("garrick_defeated"):
		return 3
	if is_completed(9):
		return 2
	if is_completed(5):
		return 1
	return 0


func is_completed(floor_number: int) -> bool:
	return bool((floors.get(floor_number, {}) as Dictionary).get("completed", false))


func visits(floor_number: int) -> int:
	return int((floors.get(floor_number, {}) as Dictionary).get("visits", 0))


## Piso mas alto al que se puede entrar: el siguiente al ultimo completado de
## forma continua desde el 1.
func highest_unlocked() -> int:
	var n := 1
	while n < TowerCatalog.playable_floors() and is_completed(n):
		n += 1
	return n


func completed_count() -> int:
	var count := 0
	for key: Variant in floors:
		if bool((floors[key] as Dictionary).get("completed", false)):
			count += 1
	return count


func can_enter(floor_number: int) -> bool:
	return floor_number >= 1 and floor_number <= TowerCatalog.playable_floors() and floor_number <= highest_unlocked()


## Registra una entrada al piso; devuelve cuantas veces se ha entrado ya (1 = la
## primera vez).
func visit(floor_number: int) -> int:
	var entry: Dictionary = floors.get(floor_number, {"completed": false, "visits": 0})
	entry["visits"] = int(entry["visits"]) + 1
	floors[floor_number] = entry
	last_floor = floor_number
	return int(entry["visits"])


func complete(floor_number: int) -> void:
	var entry: Dictionary = floors.get(floor_number, {"completed": false, "visits": 0})
	entry["completed"] = true
	floors[floor_number] = entry


func to_dict() -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in floors:
		out[str(key)] = (floors[key] as Dictionary).duplicate()
	return {"world_seed": world_seed, "last_floor": last_floor, "floors": out, "elite_defeated": elite_defeated, "soul": soul.duplicate(), "flags": flags.duplicate(), "quests": quests.to_dict(), "memory": memory.to_dict(), "town": town.to_dict(), "player_seed": player_seed, "missions": missions.duplicate(true)}


static func from_dict(data: Dictionary) -> TowerState:
	# Tolerante con guardados raros o a medio escribir: lo que no tiene el tipo esperado se ignora.
	var state := TowerState.new()
	state.world_seed = _int_of(data.get("world_seed"), state.world_seed)
	state.last_floor = maxi(_int_of(data.get("last_floor"), 1), 1)
	state.elite_defeated = bool(data.get("elite_defeated", false))
	var saved_soul: Variant = data.get("soul", {})
	if saved_soul is Dictionary and (saved_soul as Dictionary).has("floor"):
		var entry := saved_soul as Dictionary
		state.soul = {"floor": _int_of(entry.get("floor"), 0), "x": float(entry.get("x", 0.0)), "y": float(entry.get("y", 0.0)), "xp": maxi(_int_of(entry.get("xp"), 0), 0), "gold": maxi(_int_of(entry.get("gold"), 0), 0)}
	var saved_flags: Variant = data.get("flags", {})
	if saved_flags is Dictionary:
		for flag: Variant in (saved_flags as Dictionary):
			state.flags[String(flag)] = bool((saved_flags as Dictionary)[flag])
	state.memory = WorldMemory.from_dict(data.get("memory", {}))
	state.town = TownMind.from_dict(data.get("town", {}))
	var saved_quests: Variant = data.get("quests", {})
	state.quests = QuestManager.from_dict(saved_quests if saved_quests is Dictionary else {}, state.flags, state.world_seed)
	state.player_seed = maxi(_int_of(data.get("player_seed"), 0), 0)
	var saved_missions: Variant = data.get("missions", {})
	if saved_missions is Dictionary:
		for key: Variant in (saved_missions as Dictionary):
			var mission := _mission_of((saved_missions as Dictionary)[key])
			if str(key).is_valid_int() and not mission.is_empty():
				state.missions[str(int(str(key)))] = mission
	var saved: Variant = data.get("floors", {})
	if saved is Dictionary:
		for key: Variant in (saved as Dictionary):
			var entry: Variant = (saved as Dictionary)[key]
			if entry is Dictionary and str(key).is_valid_int():
				state.floors[int(str(key))] = {"completed": bool((entry as Dictionary).get("completed", false)), "visits": maxi(_int_of((entry as Dictionary).get("visits"), 0), 0)}
	return state


## Una misión guardada ya saneada, o {} si no se entiende.
static func _mission_of(value: Variant) -> Dictionary:
	if not (value is Dictionary):
		return {}
	var saved := value as Dictionary
	var id: Variant = saved.get("id")
	if not (id is String) or (id as String).is_empty():
		return {}
	var picks := {}
	var raw_picks: Variant = saved.get("picks")
	if raw_picks is Dictionary:
		for key: String in ["twist", "answer"]:
			if (raw_picks as Dictionary).get(key) is String:
				picks[key] = raw_picks[key]
		for key: String in ["wrong", "sides"]:
			if (raw_picks as Dictionary).get(key) is Array:
				picks[key] = (raw_picks[key] as Array).filter(func(v: Variant) -> bool: return v is String)
		if (raw_picks as Dictionary).has("order"):
			picks["order"] = maxi(_int_of(raw_picks["order"], 0), 0)
	var flags := {}
	var raw_flags: Variant = saved.get("flags")
	if raw_flags is Dictionary:
		for key: Variant in (raw_flags as Dictionary):
			if (raw_flags as Dictionary)[key] is bool:
				flags[str(key)] = raw_flags[key]
	return {"id": id, "version": _int_of(saved.get("version"), 1), "picks": picks, "flags": flags}


static func _int_of(value: Variant, fallback: int) -> int:
	if value is int or value is float:
		return int(value)
	if value is String and (value as String).is_valid_int():
		return int(value)
	return fallback
