extends RefCounted
## Servidor de la ciudad: mueve al héroe en el plano de Layouts.city(), decide con quién puede hablar
## y qué le responde. El cliente solo manda entradas (Dictionary) y recibe estado (Dictionary).

## Frases de los talleres, que todavía no abren nada.
const WORKSHOP_LINES := {
	"blacksmith": "El yunque aún está frío. Pronto podrás encargarme armas y armaduras.",
	"alchemist": "Mis alambiques siguen en cajas. Vuelve pronto por tus pociones.",
	"carpenter": "Estoy cortando vigas. Todavía no acepto encargos.",
	"tailor": "Aún no he abierto el taller, pero ya te estoy tomando las medidas.",
	"guild": "El gremio tendrá encargos para ti en cuanto ordene el tablón.",
	"merchant": "La mercancía viene de camino. Paciencia.",
	"bank": "La cámara todavía no está lista para guardar nada.",
	"tavern": "La cerveza llega mañana. Hoy solo hay conversación.",
}

## Segundos que un paseante se para en cada extremo antes de volver.
const WANDER_REST := 2.5

var world: CombatWorld
var layout: FloorLayout

var _folk: Array = []
var _time := 0.0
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
		elif String(npc["id"]).begins_with("res_"):
			for obstacle: Dictionary in world.obstacles:
				if (obstacle["position"] as Vector2).is_equal_approx(npc["position"]):
					_obstacle_by_resident[String(npc["id"]).trim_prefix("res_")] = obstacle
	_apply_hours(GameClock.is_day())


## Si un residente con ese horario está en la calle.
static func present(hours: String, day: bool) -> bool:
	return hours == "always" or (hours == "day") == day


func tick(input: Dictionary, delta := 1.0 / 60.0) -> Dictionary:
	var message: InputMessage = InputMessage.from_dict(input)
	message.move_dir = message.move_dir.limit_length(1.0)
	var interact := bool(message.actions.get("interact", false))
	message.actions = {"jump": bool(message.actions.get("jump", false))}  # en la ciudad no se pelea
	world.pending_input = message
	world.step(delta)
	_time += delta
	var day := GameClock.is_day()
	if day != _day:
		_apply_hours(day)
	var near := _nearest_portal()
	if interact and not _interact_prev and not near.is_empty():
		_use(near)
	_interact_prev = interact
	var state := snapshot(near)
	_events = []
	return state


func snapshot(near: Dictionary = {}) -> Dictionary:
	var player := world.player
	var folk := {}
	for npc: Dictionary in _folk:
		folk[npc["id"]] = _wander(npc["wander"])
	return {
		"player": {"position": [player.position.x, player.position.y], "z": player.z,
			"velocity": [player.velocity.x, player.velocity.y], "airborne": player.airborne()},
		"day": _day,
		"folk": folk,
		"near": near,
		"events": _events.duplicate(),
	}


## Ida y vuelta entre dos puntos, con descanso en cada extremo: [x, y, dir x, dir y, velocidad].
func _wander(path: Dictionary) -> Array:
	var from: Vector2 = path["from"]
	var to: Vector2 = path["to"]
	var length := from.distance_to(to)
	var speed := float(path["speed"])
	var leg := length / speed + WANDER_REST
	var phase := fmod(_time, leg * 2.0)
	var forward := phase < leg
	var walked := fmod(phase, leg) * speed
	var at := (from if forward else to).move_toward(to if forward else from, walked)
	var dir := (to - from).normalized() * (1.0 if forward else -1.0)
	return [at.x, at.y, dir.x, dir.y, speed if walked < length else 0.0]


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
		_events.append({"t": "talk", "name": String(npc.get("name", portal["label"])),
			"line": String(WORKSHOP_LINES.get(id, "Pronto."))})
	elif action == "to_training":
		_events.append({"t": "goto", "scene": "res://client/arena.tscn"})
	elif action == "to_arena":
		_events.append({"t": "goto", "scene": "res://client/menu.tscn"})
	else:
		_events.append({"t": "talk", "name": String(portal["label"]), "line": "Pronto."})
