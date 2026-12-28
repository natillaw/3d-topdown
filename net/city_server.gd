extends RefCounted
## Servidor de la ciudad: mueve al héroe en el plano de Layouts.city(), decide con quién puede hablar
## y qué le responde. El cliente solo manda entradas (Dictionary) y recibe estado (Dictionary).

## Segundos que un paseante se para en cada extremo antes de volver.
const WANDER_REST := 2.5
## Segundos que tarda un paseante en arrancar o frenar.
const WANDER_RAMP := 0.45
## Dos paseantes que se cruzan a menos de esto (px) se paran a charlar, y no repiten hasta pasado un rato.
const CHAT_RANGE := 72.0
const CHAT_COOLDOWN := 30.0

var world: CombatWorld
## Progreso en la torre; lleva dentro lo que el pueblo sabe y opina (tower.town). Ver set_tower().
var tower := TowerState.new()
var layout: FloorLayout
var inventory: InventoryApi
var craft: CraftApi
var shop: ShopApi
## Dónde se guarda el progreso; "" = no se guarda (pruebas y capturas).
var save_path := ""

var _folk: Array = []
var _strolls := {}  # id -> {t: su reloj de paseo, gain, chat, cool, to: con quién charla}
var _day := true
var _interact_prev := false
var _events: Array = []
var _obstacle_by_resident := {}  # id de habitante (sin prefijo) -> obstáculo, para quitarlo cuando no está
var _town := {}  # lo que se ve del pueblo (TownMind.view); se rehace al hablar o al cambiar la torre
var _asking := {}  # la decisión en pantalla: {id, prompt, at}


func _init(seed_value := 1) -> void:
	world = CombatWorld.new(seed_value)
	layout = Layouts.city()
	world.load_layout(layout)
	world.player.safe_zone = true
	world.player.reset(layout.player_spawn)
	for npc: Dictionary in layout.npcs:
		if npc.has("wander"):
			_folk.append(npc)
			_strolls[npc["id"]] = {"t": 0.0, "gain": 1.0, "chat": 0.0, "cool": 0.0, "to": ""}
		else:
			for obstacle: Dictionary in world.obstacles:
				if (obstacle["position"] as Vector2).is_equal_approx(npc["position"]):
					_obstacle_by_resident[mind_id(npc["id"])] = obstacle
	inventory = InventoryApi.new(world.player)
	craft = CraftApi.new(world.player)
	shop = ShopApi.new(world.player)
	_day = GameClock.is_day()
	set_tower(tower)


## Pone la partida del jugador: el pueblo se entera de lo que haya pasado desde la última visita.
func set_tower(p_tower: TowerState) -> void:
	tower = p_tower
	craft.tower = tower
	shop.tower = tower
	tower.town.hero_class = world.player.class_id
	tower.town.sync(tower)
	_refresh_town()


## "npc_tailor" o "res_child" -> "tailor", "child": el nombre con el que lo conoce TownMind.
static func mind_id(npc_id: String) -> String:
	return npc_id.trim_prefix("npc_").trim_prefix("res_")


func _refresh_town() -> void:
	_town = tower.town.view(tower)
	_apply_hours(_day)


## Carga el progreso de `path` y a partir de ahí lo guarda ahí.
func open_save(path: String) -> void:
	save_path = path
	ProgressStore.load_into(world.player, path)
	world.player.reset(layout.player_spawn)
	inventory.take_events()
	set_tower(ProgressStore.load_tower(path))
	save()  # un personaje nuevo se queda con sus piezas de inicio aunque salga sin hacer nada


func save() -> void:
	if not save_path.is_empty():
		ProgressStore.save_from(world.player, save_path)
		ProgressStore.save_tower(tower, save_path)


## Si un residente con ese horario está en la calle.
static func present(hours: String, day: bool) -> bool:
	return hours == "always" or (hours == "day") == day


func tick(input: Dictionary, delta := 1.0 / 60.0) -> Dictionary:
	var message: InputMessage = InputMessage.from_dict(input)
	message.move_dir = message.move_dir.limit_length(1.0)
	var interact := bool(message.actions.get("interact", false))
	if inventory.apply(message.actions.get("inventory")):
		save()
	if craft.apply(message.actions.get("craft")):
		save()
	if shop.apply(message.actions.get("shop")):
		save()
	var choice: Variant = message.actions.get("choose")
	message.actions = {}  # en la ciudad no se pelea
	world.pending_input = message
	world.step(delta)
	_stroll(delta)
	var day := GameClock.is_day()
	if day != _day:
		_apply_hours(day)
	var near := _nearest_portal()
	if not _asking.is_empty() and world.player.position.distance_to(_asking["at"]) > 40.0:
		_asking = {}
	if choice != null:
		_choose(int(choice))
	if interact and not _interact_prev and not near.is_empty():
		_use(near)
	_interact_prev = interact
	_events.append_array(inventory.take_events())
	_events.append_array(craft.take_events())
	_events.append_array(shop.take_events())
	var state := snapshot(near)
	_events = []
	return state


func snapshot(near: Dictionary = {}) -> Dictionary:
	var player := world.player
	var folk := {}
	for npc: Dictionary in _folk:
		var stroll: Dictionary = _strolls[npc["id"]]
		var walk := _wander(npc["wander"], stroll["t"])
		walk[4] *= stroll["gain"]
		if stroll["chat"] > 0.0:
			var other: Array = _wander(_path(stroll["to"]), _strolls[stroll["to"]]["t"])
			var toward := Vector2(other[0] - walk[0], other[1] - walk[1]).normalized()
			walk[2] = toward.x
			walk[3] = toward.y
			walk.append(1)
		folk[npc["id"]] = walk
	return {
		"player": {"position": [player.position.x, player.position.y], "z": player.z,
			"velocity": [player.velocity.x, player.velocity.y]},
		"day": _day,
		"folk": folk,
		"near": near,
		"town": _town,
		"inventory": inventory.snapshot(),
		"craft": craft.snapshot(),
		"shop": shop.snapshot(),
		"events": _events.duplicate(),
	}


## Ida y vuelta entre dos puntos, arrancando y frenando, con descanso en cada extremo:
## [x, y, dir x, dir y, velocidad] y un sexto valor si está charlando.
func _wander(path: Dictionary, time: float) -> Array:
	var from: Vector2 = path["from"]
	var to: Vector2 = path["to"]
	var length := from.distance_to(to)
	var speed := float(path["speed"])
	var walk := length / speed + WANDER_RAMP  # lo que tarda un tramo contando arranque y frenada
	var leg := walk + WANDER_REST
	var phase := fmod(time, leg * 2.0)
	var forward := phase < leg
	var t := minf(fmod(phase, leg), walk)
	var walked := speed * (t - WANDER_RAMP * 0.5)
	if t < WANDER_RAMP:
		walked = speed * t * t / (2.0 * WANDER_RAMP)
	elif t > walk - WANDER_RAMP:
		walked = length - speed * (walk - t) * (walk - t) / (2.0 * WANDER_RAMP)
	var at := (from if forward else to).move_toward(to if forward else from, walked)
	var dir := (to - from).normalized() * (1.0 if forward else -1.0)
	return [at.x, at.y, dir.x, dir.y, speed * clampf(minf(t, walk - t) / WANDER_RAMP, 0.0, 1.0)]


func _path(id: String) -> Dictionary:
	for npc: Dictionary in _folk:
		if npc["id"] == id:
			return npc["wander"]
	return {}


## Avanza el reloj de cada paseante y junta a charlar a los que se cruzan. Sin azar: solo pasos y distancias.
func _stroll(delta: float) -> void:
	var free: Array = []  # [id, posición] de los que van a paso normal y pueden pararse
	for npc: Dictionary in _folk:
		var stroll: Dictionary = _strolls[npc["id"]]
		stroll["chat"] = maxf(0.0, stroll["chat"] - delta)
		stroll["cool"] = maxf(0.0, stroll["cool"] - delta)
		stroll["gain"] = move_toward(stroll["gain"], 0.0 if stroll["chat"] > 0.0 else 1.0, delta / WANDER_RAMP)
		stroll["t"] += delta * float(stroll["gain"])
		var walk := _wander(npc["wander"], stroll["t"])
		if stroll["cool"] <= 0.0 and walk[4] >= float(npc["wander"]["speed"]):
			free.append([npc["id"], Vector2(walk[0], walk[1])])
	for i in free.size():
		for j in range(i + 1, free.size()):
			var a: Dictionary = _strolls[free[i][0]]
			var b: Dictionary = _strolls[free[j][0]]
			if a["cool"] > 0.0 or b["cool"] > 0.0 or (free[i][1] as Vector2).distance_to(free[j][1]) > CHAT_RANGE:
				continue
			var lasts := 4.0 + float((String(free[i][0]) + String(free[j][0])).hash() % 30) / 10.0
			for pair: Array in [[a, free[j][0]], [b, free[i][0]]]:
				pair[0]["chat"] = lasts
				pair[0]["cool"] = CHAT_COOLDOWN
				pair[0]["to"] = pair[1]


func _apply_hours(day: bool) -> void:
	_day = day
	for id: String in _obstacle_by_resident:
		var obstacle: Dictionary = _obstacle_by_resident[id]
		world.obstacles.erase(obstacle)
		if _here(id):
			world.obstacles.append(obstacle)


## Si se le puede encontrar ahora: en su horario y sin haber faltado del pueblo.
func _here(id: String) -> bool:
	return present(Residents.hours(Residents.find(id)), _day) and not id in _town.get("absent", [])


func _nearest_portal() -> Dictionary:
	var best := {}
	var best_distance := INF
	for portal: Dictionary in layout.portals:
		var action := String(portal["action"])
		if action.begins_with("talk:") and not _here(action.trim_prefix("talk:")):
			continue
		var distance := world.player.position.distance_to(portal["position"])
		if distance <= float(portal["radius"]) and distance < best_distance:
			best_distance = distance
			best = {"id": String(portal["id"]), "label": _label(portal), "action": action}
	return best


## El rótulo del portal, al día: puerta cerrada o quien ocupa ahora el sitio.
func _label(portal: Dictionary) -> String:
	var action := String(portal["action"])
	var id := action.get_slice(":", 1)
	if not TownMind.people().has(id):
		return String(portal["label"])
	if id in _town["absent"]:
		return "Puerta cerrada"
	return "Hablar con " + String(_town["names"][id])


## Lo que un habitante puede ver del héroe.
func _sight() -> Dictionary:
	var worn: Dictionary = world.player.equipment
	var fine := worn.values().any(func(piece: Dictionary) -> bool: return String(piece.get("rarity", "common")) != "common")
	return {"gear": "fine" if fine else ("" if worn.has("chest") else "bare"), "night": not _day}


func _talk(id: String) -> void:
	tower.town.hero_class = world.player.class_id
	var said := tower.town.talk(id, tower, _sight())
	_asking = {} if String(said["prompt"]).is_empty() else {"id": id, "prompt": said["prompt"], "at": world.player.position}
	_events.append({"t": "talk", "name": said["name"], "line": said["line"], "options": said["options"]})
	_refresh_town()
	save()  # lo hablado deja huella


func _choose(index: int) -> void:
	if _asking.is_empty():
		return
	var id: String = _asking["id"]
	var reply := tower.town.choose(id, _asking["prompt"], index, tower)
	if reply.is_empty():
		return
	_asking = {}
	_events.append({"t": "talk", "name": tower.town.name_of(id, tower), "line": reply, "options": []})
	_refresh_town()
	save()  # lo hablado deja huella


func _use(portal: Dictionary) -> void:
	var action: String = portal["action"]
	var id := action.get_slice(":", 1)
	if (action.begins_with("talk:") or action.begins_with("building:")) and TownMind.people().has(id):
		if id in _town["absent"]:
			_events.append({"t": "talk", "name": "Puerta cerrada", "options": [],
				"line": TownMind.closed_line(id)})
		else:
			_talk(id)
	elif id == "store":
		_events.append({"t": "talk", "name": String(portal["label"]), "line": "Pulsa F para comprar y vender.", "options": []})
	elif action == "to_training":
		_events.append({"t": "goto", "scene": "res://client/arena.tscn"})
	elif action == "to_arena":
		_events.append({"t": "goto", "scene": "res://client/menu.tscn"})
	else:
		_events.append({"t": "talk", "name": String(portal["label"]), "line": "Pronto.", "options": []})
