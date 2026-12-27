extends SceneTree
## godot --headless --path . -s res://tests/test_city.gd

const CityServer := preload("res://net/city_server.gd")
var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func input(move := Vector2.ZERO, actions := {}) -> Dictionary:
	var message := InputMessage.new()
	message.move_dir = move
	message.actions = actions
	return message.to_dict()


func portal(server: RefCounted, id: String) -> Dictionary:
	for entry: Dictionary in server.layout.portals:
		if entry["id"] == id:
			return entry
	return {}


## Coloca al héroe junto a un portal y pulsa E; devuelve los eventos.
func use(server: RefCounted, id: String) -> Array:
	server.world.player.position = (portal(server, id)["position"] as Vector2) + Vector2(0, 20)
	server.tick(input())
	return server.tick(input(Vector2.ZERO, {"interact": true}))["events"]


func _initialize() -> void:
	GameClock.test_unix = 3600.0  # de día
	var server := CityServer.new()
	check(server.world.player.position.is_equal_approx(server.layout.player_spawn), "el héroe empieza en la puerta sur")
	var start: Vector2 = server.world.player.position
	for i in 60:
		server.tick(input(Vector2.UP))
	check(start.y - server.world.player.position.y > 80.0, "camina (%.0f px en 1 s)" % (start.y - server.world.player.position.y))

	var events := use(server, "talk_bard")
	check(events.size() == 1 and events[0]["t"] == "talk" and not String(events[0]["line"]).is_empty(), "el bardo responde: %s" % [events])
	check(server.tick(input(Vector2.ZERO, {"interact": true}))["events"].is_empty(), "mantener E no repite la frase")
	events = use(server, "door_blacksmith")
	check(events.size() == 1 and events[0]["t"] == "talk", "el herrero responde")
	events = use(server, "to_training")
	check(events.size() == 1 and events[0].get("scene") == "res://client/arena.tscn", "el patio lleva a la arena")
	events = use(server, "to_arena")
	check(events.size() == 1 and events[0].get("scene") == "res://client/menu.tscn", "el coliseo lleva al menú")
	events = use(server, "door_tower")
	check(events.size() == 1 and events[0]["line"] == "Pronto.", "la Torre aún no abre")

	# Se llega andando a todos los sitios desde la entrada.
	var grid: TileGrid = server.layout.grid
	var seen := {grid.world_to_cell(server.layout.player_spawn): true}
	var queue: Array = seen.keys()
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := cell + dir
			if not seen.has(next) and not grid.blocks_move(next.x, next.y):
				seen[next] = true
				queue.append(next)
	var lost: Array = []
	for entry: Dictionary in server.layout.portals:
		var at := grid.world_to_cell(entry["position"])
		if not seen.keys().any(func(c: Vector2i) -> bool: return grid.cell_center(c.x, c.y).distance_to(entry["position"]) <= float(entry["radius"])):
			lost.append([entry["id"], at])
	check(lost.is_empty(), "se puede llegar a los %d sitios: %s" % [server.layout.portals.size(), lost])

	var day_only := ""
	for entry: Dictionary in Residents.all():
		if Residents.hours(entry) == "day":
			day_only = entry["id"]
			break
	GameClock.test_unix = 6.0 * 3600.0  # de noche
	var state: Dictionary = server.tick(input())
	check(not state["day"], "a las 6 h del ciclo es de noche")
	if day_only != "":
		check(use(server, "talk_" + day_only).is_empty(), "de noche no está quien solo sale de día (%s)" % day_only)
	var first: Dictionary = server.tick(input())["folk"]
	for i in 30:
		state = server.tick(input())
	check(state["folk"]["folk_0"] != first["folk_0"], "los aldeanos pasean")
	var copy: Variant = bytes_to_var(var_to_bytes(state))
	check(copy is Dictionary, "el estado se puede enviar por red")
	quit(1 if failures else 0)
