extends SceneTree
## godot --headless --path . -s res://tests/test_floor.gd
## Piso 1: carga, todo se alcanza, hogueras, muerte, objetos, el acto 1 entero y los bots de clase (los de
## test_enemies) peleando la ruta con un personaje nuevo. Argumento opcional: clases ("warrior,rogue").

const FloorServer := preload("res://net/floor_server.gd")
const Sim := preload("res://tests/sim_enemies.gd")
var PATH := "user://test_floor_%s.json" % "_".join(OS.get_cmdline_user_args())  # cada proceso, la suya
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
	check(server.world.enemies.size() == 40, "carga el piso: %d enemigos" % server.world.enemies.size())
	var view: Dictionary = server.floor_view()
	check(view["cols"] == 160 and view["rows"] == 120 and bytes_to_var(var_to_bytes(view)) is Dictionary, "el mapa viaja como datos")
	var state: Dictionary = server.tick(input())
	check(state["player"]["alive"] and bytes_to_var(var_to_bytes(state)) is Dictionary, "el estado se puede enviar por red")
	check(server.world.enemies.all(func(e: EnemySim) -> bool: return e.state == EnemySim.State.IDLE), "nadie despierta en la entrada")

	var exit := Vector2(view["exit"][0], view["exit"][1])
	check(not near(reachable(server), exit, 24.0), "con el puente roto no se pasa al otro lado")
	for bridge: Dictionary in server.data["bridges"]:
		_mend(server, bridge["rect"])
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
	_test_act_one()
	_test_talents()
	_test_story()
	_test_finish()
	_test_mercy()
	var args := OS.get_cmdline_user_args()
	# Segundo argumento opcional: otra semilla.
	for hero: String in (args[0].split(",") if args else PackedStringArray(["warrior", "rogue", "mage", "archer"])):
		_test_bot(hero, int(args[1]) if args.size() > 1 else 2 if hero in ["rogue", "archer"] else 1)
	DirAccess.remove_absolute(PATH)
	quit(1 if failures else 0)


func _mend(server: RefCounted, rect: Array) -> void:
	var grid: TileGrid = server.layout.grid
	for r in range(rect[1], rect[1] + rect[3]):
		for c in range(rect[0], rect[0] + rect[2]):
			grid.set_cell(c, r, TileGrid.FLOOR)


func _test_act_one() -> void:
	DirAccess.remove_absolute(PATH)
	var server := FloorServer.new(1, {"save_path": PATH, "mission": "clasico"})
	_calm(server)
	var view := server.tick(input())
	check(view["objective"]["act"] == server.acts.act_title() and server.acts.index == 0, "empieza en el acto 1")
	check(_step_objects(server, "tracks").all(func(o: Dictionary) -> bool: return not server._on(o)), "las huellas no salen antes de hablar con el guía")
	var events := use(server, "npc")
	check(has_event(events, "dialog") and server.acts.is_active("tracks"), "el guía cuenta lo ocurrido y manda seguir las huellas")
	for i in 3:
		events = use(server, "clue", i)
		check(has_event(events, "note"), "huella %d" % (i + 1))
	check(server.acts.is_active("overlook"), "con las tres, toca subir al alto")
	var at: Array = server._step("overlook")["at"]
	server.world.player.position = server._cell(server.layout.grid, at)
	events = []
	for i in 5:
		events.append_array(server.tick(input())["events"])
	check(server.acts.index == 1 and has_event(events, "dialog"), "el acto 1 se termina en el alto")
	var again := FloorServer.new(1, {"save_path": PATH, "mission": "clasico"})
	check(again.acts.index == 1 and not again.acts.is_active("guide"), "y el avance queda en disco")


## Se sube de nivel con los actos; el talento solo se elige en una hoguera.
func _test_talents() -> void:
	var server := FloorServer.new(1, {"class": "warrior"})
	_calm(server)
	var me: PlayerSim = server.world.player
	me.set_level(1)
	me.grant_xp(Progression.xp_to_next(1))
	var state: Dictionary = server.tick(input())
	check(has_event(state["events"], "level_up") and not (state["inventory"]["talents"]["offer"] as Array).is_empty(), "al subir a nivel 2 avisa y ofrece talento")
	var order := {"inventory": {"op": "talent", "id": state["inventory"]["talents"]["offer"][0]["id"]}}
	me.position = server.layout.player_spawn + Vector2(400, -200)
	server.tick(input(order))
	check(me.talents.is_empty(), "lejos de una hoguera no se elige")
	me.position = server._objects.filter(func(o: Dictionary) -> bool: return o["kind"] == "bonfire")[0]["pos"] + Vector2(0, 40)
	server.tick(input(order))
	check(me.talents.size() == 1, "junto a la hoguera, sí")


## Del capitán vencido al arco, con la partida en disco: decisión, piso completado y vuelta a por materiales.
func _test_finish() -> void:
	DirAccess.remove_absolute(PATH)
	var server := FloorServer.new(1, {"save_path": PATH, "mission": "clasico"})
	_calm(server)
	server.acts.restore({"act": 3, "done": ["guide", "tracks", "overlook", "prisoners", "tools", "planks", "defend"]})
	server.tick(input())
	check(server.acts.is_active("decide"), "caído el capitán, toca decidir")
	server.save_progress()
	var loaded := FloorServer.new(1, {"save_path": PATH, "mission": "clasico"})
	check(loaded.acts.is_active("decide") and loaded.floor_view()["bridges"][0]["broken"] == false, "se sale y se vuelve en el mismo punto, con el puente arreglado")
	_calm(loaded)
	var events := use(loaded, "captain")
	check(has_event(events, "choice"), "hablar con el capitán pregunta qué hacer")
	events = loaded.tick(input({"choose": 0}))["events"]
	check(loaded.acts.is_active("leave") and ProgressStore.load_tower(PATH).memory.count("spared_captain") == 1, "perdonarlo queda apuntado")
	loaded.world.player.position = loaded._cell(loaded.layout.grid, loaded._step("leave")["at"])
	events = loaded.tick(input())["events"]
	var tower := ProgressStore.load_tower(PATH)
	check(has_event(events, "completed") and loaded.finished() and tower.is_completed(1) and tower.has_flag("artisans_rescued"),
			"cruzar el arco completa el piso")
	var again := FloorServer.new(1, {"save_path": PATH, "mission": "clasico"})
	check(again.finished() and again.world.enemies.all(func(e: EnemySim) -> bool: return e.alive) and again.checkpoint == 0
			and again.floor_view()["bridges"][0]["broken"] == false, "se puede volver a entrar a por materiales")


## Lo que la historia añade: la nota se entiende más si oíste algo en Albor, y el capitán habla dos veces.
func _test_story() -> void:
	check(FloorStory.note("garrick_1", {"heard_twelve": true})["text"].length() > FloorStory.note("garrick_1", {})["text"].length(),
			"la nota de Garrick dice más a quien oyó hablar de los doce")
	var server := FloorServer.new()
	var captain: EnemySim = server.world.enemies.filter(func(e: EnemySim) -> bool: return e.def_id == &"crow_captain")[0]
	server.world.player.position = captain.position + Vector2(-120, 40)
	captain._aggro(false)
	var events: Array = server.tick(input())["events"]
	captain.health = captain.max_health * 0.4
	events.append_array(server.tick(input())["events"])
	check(events.filter(func(e: Dictionary) -> bool: return e["t"] == "dialog").size() == 2, "el capitán habla al empezar y a media vida")


## Red de seguridad: cada derrota ante Ivo le quita vida, con un tope, y se recuerda al volver.
func _test_mercy() -> void:
	DirAccess.remove_absolute(PATH)
	var server := FloorServer.new(1, {"save_path": PATH, "mission": "clasico"})
	var captain: EnemySim = server.world.enemies.filter(func(e: EnemySim) -> bool: return e.def_id == &"crow_captain")[0]
	var full := captain.max_health
	for i in 6:
		server.world.player.position = captain.position + Vector2(-100, 60)
		captain._aggro(false)
		server.tick(input())
		server.world.player.take_damage(100000.0, captain.position, false)
		for t in 200:
			server.tick(input())
		if i == 0:
			check(is_equal_approx(captain.health, full * 0.88), "vencido una vez, Ivo vuelve con un 12 % menos")
	check(is_equal_approx(captain.health, full * 0.5), "como mucho, hasta la mitad")
	var again := FloorServer.new(1, {"save_path": PATH, "mission": "clasico"})
	var same: EnemySim = again.world.enemies.filter(func(e: EnemySim) -> bool: return e.def_id == &"crow_captain")[0]
	check(is_equal_approx(same.max_health, full * 0.5), "y se recuerda al volver a entrar")


func _step_objects(server: RefCounted, step: String) -> Array:
	return server._objects.filter(func(o: Dictionary) -> bool: return o.get("step", "") == step)


## La partida se lee al entrar y se escribe al salir, en una ruta de pruebas (nunca la del dueño).
func _test_save() -> void:
	DirAccess.remove_absolute(PATH)
	var first := FloorServer.new(1, {"save_path": PATH, "mission": "clasico"})
	first.world.player.add_material("ore_t1", 3)
	first.save_progress()
	var second := FloorServer.new(1, {"save_path": PATH, "class": "mage", "mission": "clasico"})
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


## Distancia en pasos de 8 px desde cada punto transitable hasta `goal`.
func _field(seen: Dictionary, goal: Vector2) -> Dictionary:
	var start := Vector2i((goal / 8.0).round())
	for radius in range(0, 12):  # el objetivo puede estar sobre algo macizo
		for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if not seen.has(start) and seen.has(start + dir * radius):
				start += dir * radius
	var field := {start: 0}
	var queue: Array = [start]
	var head := 0
	while head < queue.size():
		var at: Vector2i = queue[head]
		head += 1
		for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := at + dir
			if seen.has(next) and not field.has(next):
				field[next] = int(field[at]) + 1
				queue.append(next)
	return field


## Hacia dónde andar desde `from`: unos pasos cuesta abajo por el campo de distancias.
func _walk(field: Dictionary, from: Vector2) -> Vector2:
	var at := Vector2i((from / 8.0).round())
	if not field.has(at):
		for y in range(-9, 10):
			for x in range(-9, 10):
				if field.has(at + Vector2i(x, y)):
					return (Vector2(at + Vector2i(x, y)) * 8.0 - from).normalized()
		return Vector2.ZERO
	var next := at
	for i in 2:
		for dir: Vector2i in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1), Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if field.has(next + dir) and field.has(next + Vector2i(dir.x, 0)) and field.has(next + Vector2i(0, dir.y)) \
					and int(field[next + dir]) < int(field[next]):
				next += dir
				break
	return (Vector2(next) * 8.0 - from).normalized()


## ¿Hay línea recta andable? (para no pegarle a un árbol con el enemigo detrás)
func _clear(server: RefCounted, from: Vector2, to: Vector2) -> bool:
	for i in range(1, int(from.distance_to(to) / 16.0) + 1):
		if not server.layout.grid.is_walkable_point(from.move_toward(to, i * 16.0)):
			return false
	return true


## El piso entero con un personaje nuevo (nivel 1, piezas de inicio puestas), del guía al arco: los cuatro actos
## y los grupos del camino, sin saltarse ninguna pelea que le salga al paso.
func _test_bot(hero: String, seed_value: int) -> void:
	DirAccess.remove_absolute(PATH)
	ProgressStore.choose_class(hero, PATH)
	var server := FloorServer.new(seed_value, {"save_path": PATH, "mission": "clasico"})
	server.save_path = ""  # sin escribir a cada paso
	var me: PlayerSim = server.world.player
	var start_level := me.level
	for bridge: Dictionary in server.data["bridges"]:
		_mend(server, bridge["rect"])
	var seen := reachable(server)
	for bridge: Dictionary in server.data["bridges"]:  # el puente lo arregla el bot, defendiéndolo
		var rect: Array = bridge["rect"]
		for r in range(rect[1], rect[1] + rect[3]):
			for c in range(rect[0], rect[0] + rect[2]):
				server.layout.grid.set_cell(c, r, TileGrid.WATER)
	var sim := Sim.new()
	var bot: Object = sim._bot(hero, seed_value, true)
	if hero == "mage":
		me.choose_kit(bot.kit)
	var deaths := {}
	var total := 0
	var ticks := 0
	var fighting := 0
	var walked := 0.0
	var missed := {}
	var swings := {}
	var stuck: Array = []
	var idle := 0
	var seen_pool := 0.0
	var jammed := 0  # ticks seguidos andando sin avanzar (rozando algo redondo)
	var goals: Array = ["guide", "g:limos", "tracks", "g:rodada", "g:jiron", "g:brasas", "g:emboscada", "overlook",
			"g:norte_a", "g:norte_b", "prisoners", "g:sur_a", "g:sur_b", "tools", "planks",
			"g:boca_puente", "defend", "g:orilla_este", "g:subida", "duel", "decide", "leave"]
	var captain_level := 0
	for goal: String in goals:
		if goal == "duel":
			captain_level = me.level
		var field := {}
		var aim := Vector2.INF
		var limit := ticks + 60 * 600
		while ticks < limit:
			var at := Vector2.INF
			var holding := false
			if goal == "duel":
				if server.acts.done.has(goal):
					break
				at = server.world.enemies.filter(func(e: EnemySim) -> bool: return e.def_id == &"crow_captain")[0].position
			elif goal.begins_with("g:"):
				var group: Array = server.world.enemies.filter(func(e: EnemySim) -> bool: return e.alive and e.group == goal.substr(2))
				if group.is_empty():
					break
				at = group[0].position
			elif server.acts.done.has(goal):
				break
			else:
				var left: Array = _step_objects(server, goal).filter(func(o: Dictionary) -> bool: return not server._is_done(o) or o["kind"] == "npc")
				at = left[0]["pos"] if not left.is_empty() else server._cell(server.layout.grid, server._step(goal)["at"])
				holding = not left.is_empty() and me.position.distance_to(at) < 52.0
			# ¿Hay alguien encima? Primero eso.
			var target: EnemySim = null
			for enemy: EnemySim in server.world.enemies:
				if enemy.alive and enemy.state != EnemySim.State.IDLE and enemy.position.distance_to(me.position) < 330.0 \
						and (target == null or enemy.position.distance_squared_to(me.position) < target.position.distance_squared_to(me.position)):
					target = enemy
			if target == null and goal == "defend":  # como la flecha: a por el que quede
				var arrow: Array = server.objective_target()
				if not arrow.is_empty():
					at = Vector2(arrow[0], arrow[1])
			if target == null and goal.begins_with("g:") and me.position.distance_to(at) < 220.0:
				target = server.world.enemies.filter(func(e: EnemySim) -> bool: return e.alive and e.group == goal.substr(2))[0]
			var data: Dictionary
			# Veinte segundos sin hacerle daño a nadie: algo redondo está en medio; se va hasta él.
			var pool := 0.0
			for enemy: EnemySim in server.world.enemies:
				pool += enemy.health if enemy.alive else 0.0
			idle = 0 if pool < seen_pool - 1.0 else idle + 1
			seen_pool = pool
			if target != null and _clear(server, me.position, target.position) and idle % 1500 < 1200:
				fighting += 1
				for enemy: EnemySim in server.world.enemies:
					if enemy.alive and enemy.state == EnemySim.State.TELEGRAPH and enemy.state_time < Sim.DT * 1.5:
						swings[enemy] = int(swings.get(enemy, 0)) + 1
						missed[enemy] = enemy.duel == null and (swings[enemy] + seed_value) % 6 == 4
				var view: Dictionary = sim._look(server, target, missed)
				data = bot.act(me, view) if hero == "archer" else bot.act(me, view, Sim.DT)
				# Los bots que disparan retroceden sin mirar: si acaban en el monte, vuelven al claro.
				if (goal.begins_with("g:") or goal == "duel") and hero in ["mage", "archer"]:
					for group: Dictionary in server.data["groups"]:
						var key := "capitan" if goal == "duel" else goal.substr(2)
						var home: Vector2 = server._cell(server.layout.grid, group["at"])
						if group["id"] == key and me.position.distance_to(home) > 420.0:
							var back := (home - me.position).normalized()
							data["move_dir"] = [back.x, back.y]
			else:
				if target != null:
					at = target.position
				if aim.distance_to(at) > 48.0:
					aim = at
					field = _field(seen, at)
				var message := InputMessage.new()
				message.move_dir = Vector2.ZERO if holding else _walk(field, me.position)
				if jammed > 40:  # rodeo corto, como haría cualquiera
					message.move_dir = message.move_dir.orthogonal()
				message.aim_dir = message.move_dir if message.move_dir != Vector2.ZERO else Vector2.RIGHT
				message.actions = {"interact": holding}
				data = message.to_dict()
			data["class"] = hero
			if server.choosing:
				data["actions"]["choose"] = seed_value % 2
			if me.health < me.max_health * 0.45 and ticks % 20 == 0:
				data["actions"]["quick_health"] = true
			var before := me.position
			var state: Dictionary = server.tick(data)
			ticks += 1
			walked += minf(before.distance_to(me.position), 20.0)
			var walking := target == null and not holding
			jammed = 0 if not walking or jammed > 70 else (jammed + 1 if before.distance_to(me.position) < 0.6 or jammed > 40 else 0)
			for event: Dictionary in state["events"]:
				if event["t"] == "respawn":
					total += 1
					deaths[goal] = int(deaths.get(goal, 0)) + 1
					aim = Vector2.INF
			if total > 14:
				break
		if ticks >= limit or total > 14:
			stuck.append(goal)
			print("  atascado en %s, casilla %s, vida %d, xp %d" % [goal, Vector2i(me.position / 32.0), me.health, me.xp])
			var here := Vector2i((me.position / 8.0).round())
			print("    en campo %s, anda %s, objetivo %s, meta px %s, estado %d" % [field.has(here), _walk(field, me.position) if not field.is_empty() else Vector2.ZERO, Vector2i(aim / 32.0), Vector2i(me.position), me.state])
			for e: EnemySim in server.world.enemies:
				if e.alive and e.state != EnemySim.State.IDLE:
					print("    %s %s casilla %s vida %d estado %d" % [e.def_id, e.group, Vector2i(e.position / 32.0), e.health, e.state])
			break
	sim.free()
	var from_acts := int(TowerCatalog.completion_xp(1) * server.acts.index / float(server.acts.acts.size()))
	var gained := Progression.total_xp_for_level(me.level) + me.xp
	print("  XP: %d en total, %d de actos, %d de bajas" % [gained, from_acts, gained - from_acts])
	var captain_dead: bool = server.finished() and server.deed == ["spared_captain", "delivered_captain"][seed_value % 2]
	print("  %s: nivel %d -> %d, %.1f min (%.1f peleando), %.0f m andados, muertes %d %s" % [hero, start_level, me.level,
			ticks / 3600.0, fighting / 3600.0, walked / 40.0, total, deaths])
	check(stuck.is_empty() and captain_dead and total <= 3 and captain_level >= 2,
			"%s nuevo completa el piso (capitán a nivel %d, decisión tomada), %d muertes" % [hero, captain_level, total])
