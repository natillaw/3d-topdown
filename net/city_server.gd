extends RefCounted
## Servidor de la ciudad: mueve al héroe en el plano de Layouts.city(), decide con quién puede hablar
## y qué le responde. El cliente solo manda entradas (Dictionary) y recibe estado (Dictionary).

## Frases de cada edificio; los talleres se abren con F (net/craft_api.gd).
const WORKSHOP_LINES := {
	"blacksmith": "La fragua vuelve a arder. Pulsa F y vemos qué forjamos.",
	"alchemist": "Los alambiques y las runas están listos. Pulsa F para entrar al taller.",
	"carpenter": "Tengo madera curada de sobra. Pulsa F y tensamos un arco.",
	"tailor": "El cuero está curtido y las hojas, afiladas. Pulsa F para pasar al taller.",
	"guild": "El gremio tendrá encargos para ti en cuanto ordene el tablón.",
	"merchant": "La mercancía viene de camino. Paciencia.",
	"bank": "La cámara todavía no está lista para guardar nada.",
	"tavern": "La cerveza llega mañana. Hoy solo hay conversación.",
}

## Segundos que un paseante se para en cada extremo antes de volver.
const WANDER_REST := 2.5
## Segundos que tarda un paseante en arrancar o frenar.
const WANDER_RAMP := 0.45
## Dos paseantes que se cruzan a menos de esto (px) se paran a charlar, y no repiten hasta pasado un rato.
const CHAT_RANGE := 72.0
const CHAT_COOLDOWN := 30.0

var world: CombatWorld
var layout: FloorLayout
var inventory: InventoryApi
var craft: CraftApi
## Dónde se guarda el progreso; "" = no se guarda (pruebas y capturas).
var save_path := ""

var _folk: Array = []
var _strolls := {}  # id -> {t: su reloj de paseo, gain, chat, cool, to: con quién charla}
var _day := true
var _interact_prev := false
var _visits := {}
var _events: Array = []
var _obstacle_by_resident := {}  # id -> obstáculo, para quitarlo cuando no está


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
		elif String(npc["id"]).begins_with("res_"):
			for obstacle: Dictionary in world.obstacles:
				if (obstacle["position"] as Vector2).is_equal_approx(npc["position"]):
					_obstacle_by_resident[String(npc["id"]).trim_prefix("res_")] = obstacle
	inventory = InventoryApi.new(world.player)
	craft = CraftApi.new(world.player)
	_apply_hours(GameClock.is_day())


## Carga el progreso de `path` y a partir de ahí lo guarda ahí.
func open_save(path: String) -> void:
	save_path = path
	ProgressStore.load_into(world.player, path)
	craft.tower = ProgressStore.load_tower(path)
	_clear_absent_masters()
	world.player.reset(layout.player_spawn)
	inventory.take_events()
	save()  # un personaje nuevo se queda con sus piezas de inicio aunque salga sin hacer nada


func save() -> void:
	if not save_path.is_empty():
		ProgressStore.save_from(world.player, save_path)


## Sin maestro en el taller cerrado, tampoco su cuerpo estorba.
func _clear_absent_masters() -> void:
	if CraftApi.workshops_open(craft.tower):
		return
	for npc: Dictionary in layout.npcs:
		if CraftApi.workshops().has(String(npc["id"]).trim_prefix("npc_")):
			world.obstacles = world.obstacles.filter(func(o: Dictionary) -> bool:
				return not (o["position"] as Vector2).is_equal_approx(npc["position"]))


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
	message.actions = {}  # en la ciudad no se pelea
	world.pending_input = message
	world.step(delta)
	_stroll(delta)
	var day := GameClock.is_day()
	if day != _day:
		_apply_hours(day)
	var near := _nearest_portal()
	if interact and not _interact_prev and not near.is_empty():
		_use(near)
	_interact_prev = interact
	_events.append_array(inventory.take_events())
	_events.append_array(craft.take_events())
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
		"inventory": inventory.snapshot(),
		"craft": craft.snapshot(),
		"workshops": CraftApi.workshops_open(craft.tower),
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
		if present(Residents.hours(Residents.find(id)), day):
			world.obstacles.append(obstacle)


func _nearest_portal() -> Dictionary:
	var best := {}
	var best_distance := INF
	for portal: Dictionary in layout.portals:
		var action := String(portal["action"])
		if action.begins_with("talk:") and not present(Residents.hours(Residents.find(action.trim_prefix("talk:"))), _day):
			continue
		var distance := world.player.position.distance_to(portal["position"])
		if distance <= float(portal["radius"]) and distance < best_distance:
			best_distance = distance
			best = {"id": String(portal["id"]), "label": String(portal["label"]), "action": action}
	return best


func _use(portal: Dictionary) -> void:
	var action: String = portal["action"]
	var visit: int = _visits.get(action, 0)
	_visits[action] = visit + 1
	if action.begins_with("talk:"):
		var entry := Residents.find(action.trim_prefix("talk:"))
		_events.append({"t": "talk", "name": String(entry["name"]),
			"line": Residents.line_for(entry, 0, visit, {}, not _day)})
	elif action.begins_with("building:"):
		var id := action.trim_prefix("building:")
		var npc: Dictionary = Layouts.NPCS.get(id, {})
		if CraftApi.workshops().has(id) and not CraftApi.workshops_open(craft.tower):
			_events.append({"t": "talk", "name": String(portal["label"]),
				"line": "El taller está cerrado: su maestro aún no ha vuelto de la torre."})
			return
		_events.append({"t": "talk", "name": String(npc.get("name", portal["label"])),
			"line": String(WORKSHOP_LINES.get(id, "Pronto."))})
	elif action == "to_training":
		_events.append({"t": "goto", "scene": "res://client/arena.tscn"})
	elif action == "to_arena":
		_events.append({"t": "goto", "scene": "res://client/menu.tscn"})
	else:
		_events.append({"t": "talk", "name": String(portal["label"]), "line": "Pronto."})
