extends SceneTree
## godot --headless --path . -s res://tests/test_floor.gd
## Piso 1: carga, todo se alcanza, hogueras, muerte, objetos, y el bot (FloorBot) lo limpia con dos clases.

const FloorServer := preload("res://net/floor_server.gd")
var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func input(actions := {}) -> Dictionary:
	var message := InputMessage.new()
	message.actions = actions
	return message.to_dict()


## Casillas a las que se llega andando desde la entrada con el cuerpo del jugador (las colisiones de verdad).
func reachable(server: RefCounted) -> Dictionary:
	var grid: TileGrid = server.layout.grid
	const STEP := 8.0
	var start := Vector2i((server.layout.player_spawn / STEP).round())
	var seen := {start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var at: Vector2i = queue.pop_back()
		for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := at + dir
			if seen.has(next):
				continue
			var p := Vector2(next) * STEP
			if not grid.is_walkable_point(p) or grid.push_out(p, PlayerSim.RADIUS).distance_to(p) > 0.5:
				continue
			var free := true
			for obstacle: Dictionary in server.world.obstacles:
				if p.distance_to(obstacle["position"]) < float(obstacle["radius"]) + PlayerSim.RADIUS:
					free = false
					break
			if free:
				seen[next] = true
				queue.append(next)
	return seen


func near(seen: Dictionary, point: Vector2, distance: float) -> bool:
	var around := int(ceil(distance / 8.0))
	var cell := Vector2i((point / 8.0).round())
	for y in range(-around, around + 1):
		for x in range(-around, around + 1):
			var at := cell + Vector2i(x, y)
			if seen.has(at) and (Vector2(at) * 8.0).distance_to(point) <= distance:
				return true
	return false


func _initialize() -> void:
	var server := FloorServer.new()
	check(server.world.enemies.size() == 22, "carga el piso: %d bandidos" % server.world.enemies.size())
	var view: Dictionary = server.floor_view()
	check(view["cols"] == 84 and view["rows"] == 58 and bytes_to_var(var_to_bytes(view)) is Dictionary, "el mapa viaja como datos")
	var state: Dictionary = server.tick(input())
	check(state["player"]["alive"] and bytes_to_var(var_to_bytes(state)) is Dictionary, "el estado se puede enviar por red")
	check(server.world.enemies.all(func(e: EnemySim) -> bool: return e.state == EnemySim.State.IDLE), "nadie despierta en la entrada")

	var seen := reachable(server)
	var lost: Array = []
	for object: Dictionary in server._objects:
		if not near(seen, object["pos"], 56.0):
			lost.append([object["kind"], Vector2i(object["pos"] / 32.0)])
	check(lost.is_empty(), "se llega a las %d cosas del piso: %s" % [server._objects.size(), lost])
	lost = []
	for enemy: EnemySim in server.world.enemies:
		if not near(seen, enemy.position, 40.0):
			lost.append(Vector2i(enemy.position / 32.0))
	check(lost.is_empty(), "se llega a todos los bandidos: %s" % [lost])
	check(near(seen, Vector2(view["exit"][0], view["exit"][1]), 24.0), "se llega a la salida")

	_test_save()
	_test_objects()
	_test_death()
	for spec: Array in [["warrior", 1], ["rogue", 1]]:
		_test_bot(spec[0], spec[1])
	quit(1 if failures else 0)


## La partida se lee al entrar y se escribe al salir, en una ruta de pruebas (nunca la del dueño).
func _test_save() -> void:
	const PATH := "user://test_floor_progress.json"
	DirAccess.remove_absolute(PATH)
	var first := FloorServer.new(1, {"save_path": PATH})
	first.world.player.add_material("ore_t1", 3)
	first.save_progress()
	var second := FloorServer.new(1, {"save_path": PATH, "class": "mage"})
	check(second.world.player.material_count("ore_t1") == 3 and second.world.player.class_id == first.world.player.class_id,
			"la partida se guarda y se recupera (con su clase)")
	DirAccess.remove_absolute(PATH)


## Coloca al héroe junto al objeto y mantiene E.
func use(server: RefCounted, kind: String, index := 0) -> Array:
	var object: Dictionary = server._objects.filter(func(o: Dictionary) -> bool: return o["kind"] == kind)[index]
	server.world.player.position = server.world.resolve_position(object["pos"] + Vector2(-8, 36), PlayerSim.RADIUS)
	var events: Array = []
	for i in 300:
		events.append_array(server.tick(input({"interact": true}))["events"])
		if server._is_done(object) or (kind in ["note", "entrance"] and i > 40):
			break
	server.tick(input())
	return events


func has_event(events: Array, type: String) -> bool:
	return events.any(func(e: Dictionary) -> bool: return e["t"] == type)


func _calm(server: RefCounted) -> void:
	for enemy: EnemySim in server.world.enemies:
		enemy.alive = false


func _test_objects() -> void:
	var server := FloorServer.new()
	_calm(server)
	check(has_event(use(server, "chest"), "chest") and server.world.player.material_count("wood_t1") == 4, "el cofre da sus materiales")
	for kind: String in ["ore", "herb", "wood"]:
		var before: int = server.world.player.materials.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
		var events := use(server, kind)
		var after: int = server.world.player.materials.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
		check(after > before and has_event(events, "material"), "se recoge la veta (%s)" % kind)
	check(has_event(use(server, "note"), "note"), "la nota se lee")
	check(has_event(use(server, "bonfire", 1), "bonfire") and server.checkpoint == 1, "la hoguera guarda el avance")
	check(has_event(use(server, "entrance"), "goto"), "desde la entrada se vuelve a la ciudad")
	var saved: Dictionary = server.advance()
	var again := FloorServer.new()
	again.restore(saved)
	check(again.checkpoint == 1 and again.advance()["used"] == saved["used"] and not again.world.enemies[0].alive,
			"al volver al piso sigue como se dejó")


func _test_death() -> void:
	var server := FloorServer.new()
	var player: PlayerSim = server.world.player
	player.add_material("ore_t1", 6)  # antes de la hoguera: no se toca
	for enemy: EnemySim in server.world.enemies:
		enemy.alive = false
	use(server, "bonfire", 1)
	for enemy: EnemySim in server.world.enemies:
		enemy.alive = true
	var dead: EnemySim = server.world.enemies[0]
	dead.take_damage(100000.0)
	player.add_material("ore_t1", 4)
	player.add_material("herb_t1", 3)
	var level := player.level
	var bag := player.bag.size()
	player.position = server.layout.player_spawn + Vector2(300, -100)
	player.take_damage(100000.0, player.position + Vector2(20, 0), false)
	check(not player.alive, "el héroe puede morir")
	var events: Array = []
	for i in 200:
		events.append_array(server.tick(input())["events"])
	check(player.alive and has_event(events, "respawn"), "y vuelve a levantarse")
	check(player.position.distance_to(server._objects.filter(func(o: Dictionary) -> bool: return o["kind"] == "bonfire")[1]["pos"]) < 60.0, "junto a la última hoguera")
	check(player.material_count("ore_t1") == 8 and player.material_count("herb_t1") == 1,
			"pierde la mitad de lo recogido desde ella (cobre %d, hierba %d)" % [player.material_count("ore_t1"), player.material_count("herb_t1")])
	check(player.level == level and player.bag.size() == bag, "no pierde nivel ni mochila")
	check(not dead.alive, "los bandidos caídos no vuelven")


## El bot recorre el piso (conoce el mapa) hasta que no queda ningún bandido.
func _test_bot(hero: String, seed_value: int) -> void:
	var server := FloorServer.new(seed_value, {"class": hero})
	# FloorBot solo pega y avanza: con el Capitán del Cuervo (jefe duelista) no basta al nivel de entrada, así que
	# aquí juega a nivel 10. Lo que se comprueba es que el piso se puede limpiar entero, no su dificultad.
	server.world.player.set_level(10)
	server.world.player.reset(server.layout.player_spawn)
	var bot := FloorBot.new()
	bot.knows_map = true
	var deaths := 0
	var attacking := 0
	var ticks := 0
	var left := server.world.enemies.size()
	while ticks < 60 * 900 and left > 0:
		var state: Dictionary = server.tick(bot.decide(server.world).to_dict())
		ticks += 1
		left = state["bandits"]
		for event: Dictionary in state["events"]:
			deaths += int(event["t"] == "respawn")
		var busy := 0
		for enemy: EnemySim in server.world.enemies:
			busy += int(enemy.alive and enemy.state in [EnemySim.State.TELEGRAPH, EnemySim.State.ACTIVE]
					and String(enemy.current_attack.get("shape", "")) != "projectile")
		attacking = maxi(attacking, busy)
	check(server.world.player.class_id == hero, "juega con %s" % hero)
	check(left == 0, "el bot (%s) limpia el piso: quedan %d, %.1f min, %d muertes, hasta %d atacando a la vez" % [
			hero, left, ticks / 3600.0, deaths, attacking])
