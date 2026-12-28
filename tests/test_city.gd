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
	check(events.size() == 1 and events[0].get("scene") == "res://client/floor.tscn", "la puerta de la Torre lleva al piso 1")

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
	_test_strolls()
	_test_life(server)
	var copy: Variant = bytes_to_var(var_to_bytes(state))
	check(copy is Dictionary, "el estado se puede enviar por red")
	quit(1 if failures else 0)


## Los paseantes arrancan y frenan, se paran a charlar, y dos servidores iguales dan lo mismo.
func _test_strolls() -> void:
	var a := CityServer.new()
	var b := CityServer.new()
	var before: Dictionary = a.snapshot()["folk"]
	var chats := 0
	var jump := 0.0
	var surge := 0.0
	var same := true
	for i in 60 * 400:
		a.tick(input())
		b.tick(input())
		if i % 6 != 0:
			a.world.player.position = a.layout.player_spawn
		var now: Dictionary = a.snapshot()["folk"]
		for id: String in now:
			jump = maxf(jump, Vector2(now[id][0] - before[id][0], now[id][1] - before[id][1]).length())
			surge = maxf(surge, absf(now[id][4] - before[id][4]))
			chats += int(now[id].size() > 5 and before[id].size() == 5)
		same = same and (i % 600 != 0 or now == b.snapshot()["folk"])
		before = now
	check(jump < 1.2, "los paseantes no saltan (%.2f px por paso)" % jump)
	check(surge < 4.0, "arrancan y frenan poco a poco (%.2f px/s por paso)" % surge)
	check(chats >= 4, "a veces dos se paran a charlar (%d veces en 400 s)" % (chats / 2))
	check(same, "el paseo es determinista")


## data/npc_life.json: hay rutina para cada habitante y solo nombra clips, gestos y trastos que existen.
func _test_life(server: RefCounted) -> void:
	var life: GDScript = load("res://client/npc_life.gd")
	var props: Array = load("res://client/npc_props.gd").NAMES
	var rig := LowpolyCharacter.new()
	root.add_child(rig)
	rig.build()
	var source := FileAccess.get_file_as_string("res://client/npc_life.gd")
	var npcs: Dictionary = life.routines()["npcs"]
	var bad: Array = []
	var mains := {}
	for npc: Dictionary in server.layout.npcs:
		if not npcs.has(npc["id"]):
			bad.append("sin rutina " + npc["id"])
	for id: String in npcs:
		var routine: Dictionary = npcs[id]
		if not server.layout.npcs.any(func(n: Dictionary) -> bool: return n["id"] == id):
			bad.append("sobra " + id)
		if not id.begins_with("folk_"):
			mains["%s|%s" % [routine["main"].get("clip", ""), routine["main"].get("pose", "")]] = true
		for act: Dictionary in [routine["main"], routine.get("rest", {})] + routine.get("gestures", []):
			if not rig.player.has_animation(act.get("clip", "ual1/Idle")):
				bad.append([id, act["clip"]])
			if act.get("prop", "") != "" and not act["prop"] in props:
				bad.append([id, act["prop"]])
			if act.get("pose", "") != "" and not source.contains('"%s":' % act["pose"]):
				bad.append([id, act["pose"]])
		if not life.NATURAL.has(routine.get("walk", "ual1/Walk")):
			bad.append([id, routine["walk"]])
	check(bad.is_empty(), "las rutinas de %d habitantes son válidas: %s" % [npcs.size(), bad])
	check(mains.size() >= 20, "casi nadie comparte la postura principal (%d distintas)" % mains.size())
	rig.free()
