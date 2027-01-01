extends SceneTree
## Bots que juegan las misiones del piso 1 por entradas (moverse, apuntar, pegar, F, elegir). El servidor solo se mira
## para saber adónde ir, como haría alguien que ya conoce la respuesta o que la busca sitio a sitio.
## godot --headless --path . -s res://tests/test_floor_missions.gd -- [misiones] [clases] [estilos] [variantes] [semilla]
## Listas separadas por comas; "all" = todo. Estilos: directo, explorador. Variante 0-5: giro = v / 3, sitio = v % 3.
## Sexto argumento, para tantear el balance sin tocar datos: multiplicador de la vida de los enemigos (1 = la del piso).
## "clasico" como misión juega el piso de siempre con el mismo bot (para comparar). Sin argumentos, repaso corto.
## Cada línea "ROW|" es una partida. Cada proceso muere a los 240 s: repartir en varios.

const Sim := preload("res://tests/sim_enemies.gd")


## El mismo servidor, sin montar en cada tick el estado para el cliente (el bot solo lee los sucesos): una partida
## larga no cabría en los 240 s. Cada medio segundo sí se monta entero, por si falla algo al hacerlo.
class QuickServer:
	extends "res://net/floor_server.gd"

	func snapshot() -> Dictionary:
		return super() if world.tick % 30 == 0 else {"events": _events.duplicate()}

	func _show_objects() -> void:
		if world.tick % 30 == 0:
			super()

const MISSIONS := ["rastro", "fiebre", "trato", "fuga", "sombra"]
const CLASSES := ["warrior", "rogue", "mage", "archer"]
const STEP := 8.0
const MAX_MINUTES := 40.0
const MAX_DEATHS := 14
## Lo que se aparta el explorador de su camino por un cofre, una nota o una veta (px).
const PICKUP_REACH := 300.0
const IVO := ["spared_captain", "delivered_captain"]

var failures := 0
var toughness := 1.0
var nav := AStarGrid2D.new()
var bridge_cells: Array[Vector2i] = []
var bridge_open := true
var nav_ready := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var missions: Array = _list(args, 0, MISSIONS, ["rastro", "sombra"])
	var classes: Array = _list(args, 1, CLASSES, ["warrior"])
	var styles: Array = _list(args, 2, ["directo", "explorador"], ["directo"])
	var variants: Array = _list(args, 3, ["0", "1", "2", "3", "4", "5"], ["0"])
	var seed_value := int(args[4]) if args.size() > 4 else 1
	toughness = float(args[5]) if args.size() > 5 else 1.0
	var started := Time.get_ticks_msec()
	for mission: String in missions:
		for hero: String in classes:
			for style: String in styles:
				for variant: String in variants:
					var clock := Time.get_ticks_msec()
					_play(mission, hero, style, int(variant), seed_value)
					print("  (%.1f s reales, %.0f en total)" % [(Time.get_ticks_msec() - clock) / 1000.0, (Time.get_ticks_msec() - started) / 1000.0])
	print("FIN: %d fallos" % failures)
	quit(1 if failures else 0)


func _list(args: PackedStringArray, i: int, all: Array, fallback: Array) -> Array:
	if args.size() <= i:
		return fallback
	return all if args[i] == "all" else Array(args[i].split(","))


# ── Camino ───────────────────────────────────────────────────────────────

## Casillas de 8 px por las que cabe el cuerpo del jugador (los mismos criterios que tests/test_floor.gd). Una vez.
func _build_nav(server: RefCounted) -> void:
	if nav_ready:
		return
	nav_ready = true
	var grid: TileGrid = server.layout.grid
	var size := Vector2i(grid.pixel_size() / STEP)
	nav.region = Rect2i(Vector2i.ZERO, size)
	nav.cell_size = Vector2(STEP, STEP)
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	nav.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	nav.update()
	var rects: Array = server.data["bridges"].map(func(b: Dictionary) -> Array: return b["rect"])
	var kept: Array = []
	for rect: Array in rects:
		for r in range(rect[1], rect[1] + rect[3]):
			for c in range(rect[0], rect[0] + rect[2]):
				kept.append([c, r, grid.get_cell(c, r)])
				grid.set_cell(c, r, TileGrid.FLOOR)
	for y in size.y:
		for x in size.x:
			var p := Vector2(x, y) * STEP
			if not grid.is_walkable_point(p) or grid.push_out(p, PlayerSim.RADIUS).distance_to(p) > 0.5:
				nav.set_point_solid(Vector2i(x, y))
	for obstacle: Dictionary in server.world.obstacles:
		var reach := float(obstacle["radius"]) + PlayerSim.RADIUS
		var center: Vector2 = obstacle["position"]
		for y in range(int((center.y - reach) / STEP), int((center.y + reach) / STEP) + 2):
			for x in range(int((center.x - reach) / STEP), int((center.x + reach) / STEP) + 2):
				if nav.is_in_boundsv(Vector2i(x, y)) and (Vector2(x, y) * STEP).distance_to(center) < reach:
					nav.set_point_solid(Vector2i(x, y))
	for cell: Array in kept:
		grid.set_cell(cell[0], cell[1], cell[2])
	for rect: Array in rects:
		for y in range(rect[1] * 4 - 2, (rect[1] + rect[3]) * 4 + 2):
			for x in range(rect[0] * 4, (rect[0] + rect[2]) * 4):
				if not nav.is_point_solid(Vector2i(x, y)):
					bridge_cells.append(Vector2i(x, y))


func _set_bridge(open: bool) -> void:
	if open == bridge_open:
		return
	bridge_open = open
	for cell: Vector2i in bridge_cells:
		nav.set_point_solid(cell, not open)


func _open_cell(point: Vector2) -> Vector2i:
	var start := Vector2i((point / STEP).round())
	for radius in 14:
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				var at := start + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == radius and nav.is_in_boundsv(at) and not nav.is_point_solid(at):
					return at
	return start


## ¿Se llega andando de un punto a otro sin un rodeo grande?
func _walkable_to(from: Vector2, to: Vector2, detour := 3.0) -> bool:
	var path := nav.get_id_path(_open_cell(from), _open_cell(to))
	return not path.is_empty() and path.size() * STEP < from.distance_to(to) * detour + 64.0


## ¿Hay línea recta andable? (para no pegarle a un árbol con el enemigo detrás)
func _clear(server: RefCounted, from: Vector2, to: Vector2) -> bool:
	for i in range(1, int(from.distance_to(to) / 16.0) + 1):
		if not server.layout.grid.is_walkable_point(from.move_toward(to, i * 16.0)):
			return false
	return true


## Encarece lo que ven los que vigilan (quien quiere colarse rodea por detrás). `on` = false lo deja como estaba.
func _shade(server: RefCounted, groups: Array, on: bool) -> void:
	for enemy: EnemySim in server.world.enemies:
		if not enemy.alive or enemy.watch.is_empty() or not enemy.group in groups:
			continue
		var reach := float(enemy.data["ai"]["aggro_range"]) * float(enemy.watch["notice"]) + 24.0
		var center := Vector2i((enemy.position / STEP).round())
		var cells := int(reach / STEP) + 1
		for y in range(-cells, cells + 1):
			for x in range(-cells, cells + 1):
				var at := center + Vector2i(x, y)
				var to := Vector2(at) * STEP - enemy.position
				if nav.is_in_boundsv(at) and to.length() <= reach and (to.length() < 60.0 or absf(enemy.facing.angle_to(to)) <= deg_to_rad(65.0)):
					nav.set_point_weight_scale(at, 8.0 if on else 1.0)


# ── Partida ──────────────────────────────────────────────────────────────

func _mission_spec(id: String, variant: int, seed_value: int) -> Dictionary:
	var spec: Dictionary = FloorMissions.roll(1, seed_value, id)
	var def: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/floors/floor_01/%s.json" % id))["mission"]
	var places: Array = def["places"]
	var answer: String = places[variant % 3]
	spec["picks"]["twist"] = def["twists"][(variant / 3) % 2]
	spec["picks"]["answer"] = answer
	spec["picks"]["wrong"] = places.filter(func(p: String) -> bool: return p != answer)
	spec["picks"]["sides"] = [["beno", "orla"], ["cepos", "orla"], ["beno", "cepos"]][variant % 3]
	spec["picks"]["order"] = variant % 3
	return spec


func _wipe(path: String) -> void:
	var folder := DirAccess.open("user://")
	for file: String in folder.get_files():
		if file.begins_with(path.get_file().get_basename() + "."):
			folder.remove(file)


## La opción que se toma en cada pregunta: el explorador, la contraria que el directo de la misma variante. Las
## herramientas de "fuga" van al revés que el resto, para que el explorador sea quien vuelve a por ellas.
func _option(choice: String, style: String, variant: int) -> int:
	var pick := (variant % 3 + variant / 3) % 2
	if style == "explorador":
		pick = 1 - pick
	return 1 - pick if choice == "fuga_tools" else pick


func _play(mission_id: String, hero: String, style: String, variant: int, seed_value: int) -> void:
	var explore := style == "explorador"
	var tag := "%s %s %s v%d s%d" % [mission_id, hero, style, variant, seed_value]
	var path := "user://test_fm_%s.json" % tag.replace(" ", "_")
	_wipe(path)
	ProgressStore.choose_class(hero, path)
	var spec: Variant = "clasico" if mission_id == "clasico" else _mission_spec(mission_id, variant, seed_value)
	var server := QuickServer.new(seed_value, {"save_path": path, "mission": spec})
	if mission_id != "clasico" and server.classic:
		print("FAIL %s: la misión no se monta" % tag)
		failures += 1
		return
	_build_nav(server)
	_toughen(server)
	var sim := Sim.new()
	var bot: Object = sim._bot(hero, seed_value, true)
	if hero == "mage":
		server.world.player.choose_kit(bot.kit)
	var twist: String = "" if mission_id == "clasico" else String(spec["picks"]["twist"])
	var site: String = "" if mission_id == "clasico" else String(spec["picks"]["answer"])
	# En algunas partidas se guarda, se sale y se vuelve a entrar con ese acto a medias.
	var reload_act := -1 if mission_id == "clasico" or variant % 2 == 0 and not explore else 1 + (variant + int(explore)) % 3
	var reloaded := -1

	var ticks := 0
	var fighting := 0
	var walked := 0.0
	var deaths := 0
	var texts := 0
	var kills := 0
	var alarms := {}
	var wrong_used := 0
	var missed := {}
	var swings := {}
	var read := {}      # notas ya leídas
	var skipped := {}   # cosas que no se han podido coger
	var picking := -1
	var picking_ticks := 0
	var path_cells: Array[Vector2i] = []
	var path_goal := Vector2.INF
	var path_age := 0
	var path_index := 0
	var idle := 0
	var seen_pool := 0.0
	var jammed := 0
	var progress := ""
	var progress_tick := 0
	var shaded: Array = []
	var stuck := ""
	var pockets := 0  # veces que el mago ha salido destellando de un hueco cerrado
	var t_server := 0
	var t_nav := Time.get_ticks_msec()

	while not server.finished():
		var me: PlayerSim = server.world.player
		if ticks >= int(MAX_MINUTES * 3600.0) or deaths > MAX_DEATHS:
			stuck = "se acaba el tiempo o demasiadas muertes (%d)" % deaths
			break
		_set_bridge(server.layout.grid.get_cell(85, 56) == TileGrid.FLOOR)

		# ── ¿Adónde? ──
		var steps: Array = server.acts.active()
		var joined := steps.any(func(s: Dictionary) -> bool: return s["type"] == "escort" and server.steps.joined.has(s["id"]))
		if explore:
			# La secreta pide cruzar el puente; lo demás, cuando no se lleva a nadie detrás.
			var extra: Array = [] if joined else server.acts.side_active().filter(func(s: Dictionary) -> bool:
				return not String(s["id"]).begins_with("secret") or server.acts.index >= 3)
			if not extra.is_empty():
				steps = extra
		var keys := steps.filter(func(s: Dictionary) -> bool: return s["id"] == "keys")
		if not keys.is_empty():
			steps = keys

		var at := Vector2.INF
		var wanted := {}  # el objeto que se quiere usar
		var quiet: Array = []
		var quarry: EnemySim = null  # a quién hay que vencer para seguir
		var best := INF
		for step: Dictionary in steps:
			var candidates: Array = []  # [punto, objeto, enemigo]
			var blockers: Array = server.steps.blockers(step)
			if step.has("quiet") and not server.steps.alarmed.has(step["id"]):
				quiet = step["quiet"]["groups"]
			var own: Array = server.steps.items_of(step["id"]).filter(func(o: Dictionary) -> bool:
				return step["type"] == "talk" or not server._is_done(o))
			match String(step["type"]):
				"search":
					var good := own.filter(func(o: Dictionary) -> bool: return bool(o["spec"].get("good", false)))
					var bad := own.filter(func(o: Dictionary) -> bool: return not bool(o["spec"].get("good", false)))
					own = bad if explore and not bad.is_empty() else good
				"sequence":
					var order: Array = server.steps.order_of(step)
					var pressed: int = server.steps._used(step["id"])
					own = server.steps.items_of(step["id"]).filter(func(o: Dictionary) -> bool:
						return pressed < order.size() and String(o["spec"].get("id", "")) == String(order[pressed]))
				"boss":
					blockers = server.world.enemies.filter(func(e: EnemySim) -> bool:
						return e.alive and e.group == String(step["group"]) and e.def_id == StringName(step.get("leader", "crow_captain")))
				"defend":
					blockers = server.steps.wave_foes.filter(func(e: EnemySim) -> bool: return e.alive)
			if not blockers.is_empty():
				for enemy: EnemySim in blockers:
					candidates.append([enemy.position, {}, enemy])
			elif step["type"] == "escort":
				if server.steps.joined.has(step["id"]):
					candidates.append([server._cell(server.layout.grid, step["to"]), {}, null])
				else:
					for follower: Dictionary in server.steps.followers:
						if follower["step"] == step["id"]:
							candidates.append([follower["at"], {}, null])
			elif not own.is_empty():
				for object: Dictionary in own:
					candidates.append([object["pos"], object, null])
			elif step.has("at"):
				candidates.append([server._cell(server.layout.grid, step["at"]), {}, null])
			for candidate: Array in candidates:
				var distance := me.position.distance_to(candidate[0])
				if distance < best:
					best = distance
					at = candidate[0]
					wanted = candidate[1]
					quarry = candidate[2]

		# El explorador se desvía a por lo que tiene cerca.
		if explore and not joined:
			var near := PICKUP_REACH
			var found := -1
			for object: Dictionary in server._objects:
				var id: int = object["id"]
				var loose: bool = object["kind"] in ["chest", "note", "ore", "herb", "wood"] or object.has("extra")
				if not loose or skipped.has(id) or read.has(id) or server._is_done(object) or not server._visible(object):
					continue
				var distance := me.position.distance_to(object["pos"])
				if object["kind"] == "chest" and object.has("secret_chest"):
					distance = 0.0
				if distance < near:
					near = distance
					found = id
			if found >= 0:
				picking_ticks = picking_ticks + 1 if found == picking else 0
				picking = found
				if picking_ticks > 60 * 25:
					skipped[found] = true
				wanted = server._objects[found]
				at = wanted["pos"]
				quarry = null

		# ── ¿Hay alguien encima? Primero eso. ──
		var radius := 480.0 if joined else 330.0
		var target: EnemySim = null
		for enemy: EnemySim in server.world.enemies:
			if enemy.alive and enemy.state != EnemySim.State.IDLE and enemy.position.distance_to(me.position) < radius \
					and (target == null or enemy.position.distance_squared_to(me.position) < target.position.distance_squared_to(me.position)):
				target = enemy
		if target == null and quarry != null and me.position.distance_to(quarry.position) < 220.0:
			target = quarry

		var holding := false
		if target == null and not wanted.is_empty() and me.position.distance_to(at) < 54.0:
			holding = server._focus.get("id", -1) == wanted["id"]

		var pool := 0.0
		for enemy: EnemySim in server.world.enemies:
			pool += enemy.health if enemy.alive else 0.0
		idle = 0 if pool < seen_pool - 1.0 else idle + 1
		seen_pool = pool

		var data: Dictionary
		if target != null and _clear(server, me.position, target.position) and idle % 1500 < 1200:
			fighting += 1
			for enemy: EnemySim in server.world.enemies:
				if enemy.alive and enemy.state == EnemySim.State.TELEGRAPH and enemy.state_time < Sim.DT * 1.5:
					swings[enemy] = int(swings.get(enemy, 0)) + 1
					missed[enemy] = enemy.duel == null and (swings[enemy] + seed_value) % 6 == 4
			var view: Dictionary = sim._look(server, target, missed)
			data = bot.act(me, view) if hero == "archer" else bot.act(me, view, Sim.DT)
			if hero in ["mage", "archer"] and me.position.distance_to(target.position) > 420.0:
				var back := (target.position - me.position).normalized()
				data["move_dir"] = [back.x, back.y]
			# El destello del mago salta agua y árboles: como una persona, no se usa si deja donde no se vuelve andando.
			if hero == "mage" and data["actions"].get("dodge", false):
				var move := Vector2(data["move_dir"][0], data["move_dir"][1])
				var way := move.normalized() if move != Vector2.ZERO else Vector2(data["aim_dir"][0], data["aim_dir"][1]).normalized()
				var lands := server.world.blink_destination(me.position, way, 200.0, PlayerSim.RADIUS)
				if not _walkable_to(me.position, lands):
					data["actions"]["dodge"] = false
		else:
			if target != null:
				at = target.position
				holding = false
			var message := InputMessage.new()
			if not holding and at != Vector2.INF:
				path_age += 1
				var strayed := path_index < path_cells.size() and me.position.distance_to(Vector2(path_cells[path_index]) * STEP) > 40.0
				if path_goal.distance_to(at) > 40.0 or strayed or path_age > 240 or path_cells.is_empty():
					_shade(server, shaded, false)
					shaded = quiet
					_shade(server, shaded, true)
					path_goal = at
					path_age = 0
					path_index = 0
					path_cells = nav.get_id_path(_open_cell(me.position), _open_cell(at), true)
				while path_index < path_cells.size() - 1 and me.position.distance_to(Vector2(path_cells[path_index]) * STEP) < 13.0:
					path_index += 1
				var next := at if path_index >= path_cells.size() - 1 else Vector2(path_cells[path_index]) * STEP
				if me.position.distance_to(next) > 3.0:
					message.move_dir = (next - me.position).normalized()
				if jammed > 40:  # rodeo corto, como haría cualquiera
					message.move_dir = message.move_dir.orthogonal()
			message.aim_dir = message.move_dir if message.move_dir != Vector2.ZERO else Vector2.RIGHT
			message.actions = {"interact": holding}
			# El mago que ha caído en un hueco cerrado (destellando) sale como entró: con otro destello.
			if hero == "mage" and ticks % 30 == 0 and not path_cells.is_empty() and at != Vector2.INF \
					and (Vector2(path_cells[-1]) * STEP).distance_to(at) > 120.0:
				for i in 16:
					var way := Vector2.from_angle(TAU * i / 16.0)
					if _walkable_to(server.world.blink_destination(me.position, way, 200.0, PlayerSim.RADIUS), at, 100.0):
						message.move_dir = way
						message.aim_dir = way
						message.actions["dodge"] = true
						path_cells = []
						pockets += 1
						break
			data = message.to_dict()
		data["class"] = hero
		if server.choosing:
			var step: Dictionary = server.steps.step_of(server.steps.choice_step)
			data["actions"]["choose"] = _option(String(step["choice"]), style, variant)
			data["actions"]["interact"] = false
		if hero == "rogue" and target == null and not quiet.is_empty() and server.world.enemies.any(func(e: EnemySim) -> bool:
				return e.alive and e.group in quiet and e.position.distance_to(me.position) < 360.0):
			data["actions"]["sneak"] = true
		if me.health < me.max_health * 0.45 and ticks % 20 == 0:
			data["actions"]["quick_health"] = true

		var before := me.position
		var clock := Time.get_ticks_usec()
		var state: Dictionary = server.tick(data)
		t_server += Time.get_ticks_usec() - clock
		ticks += 1
		walked += minf(before.distance_to(me.position), 20.0)
		var walking: bool = not holding and (data["move_dir"][0] != 0.0 or data["move_dir"][1] != 0.0) and target == null
		jammed = 0 if not walking or jammed > 70 else (jammed + 1 if before.distance_to(me.position) < 0.6 or jammed > 40 else 0)
		for event: Dictionary in state["events"]:
			match String(event["t"]):
				"respawn":
					deaths += 1
					print("  muerte %d: pasos %s, casilla %s" % [deaths, server.acts.active().map(func(x: Dictionary) -> String: return x["id"]),
							Vector2i(before / 32.0)])
					path_cells = []
				"note":
					texts += 1
					if not wanted.is_empty() and wanted["kind"] == "note":
						read[wanted["id"]] = true
				"enemy_died":
					kills += 1
				"dialog":
					texts += (event["lines"] as Array).size()
		for id: String in server.steps.alarmed:
			alarms[id] = true

		# Atasco: tres minutos de juego sin que avance nada.
		var now := progress if ticks % 60 != 0 else "%d/%d/%d/%d" % [server.acts.done.size(), server.acts.closed_sides.size(),
				server._objects.filter(server._is_done).size(), server.world.enemies.filter(func(e: EnemySim) -> bool: return not e.alive).size()]
		if now != progress or holding:
			progress = now
			progress_tick = ticks
		elif ticks - progress_tick > 60 * 180:
			stuck = "tres minutos sin avanzar"
			break

		# Guardar, salir y volver a entrar a mitad de un acto.
		if reloaded < 0 and server.acts.index == reload_act and not server.choosing \
				and server.acts.acts[reload_act]["steps"].any(func(s: Dictionary) -> bool: return server.acts.done.has(s["id"])):
			var done: Array = server.acts.done.keys()
			server.save_progress()
			server = QuickServer.new(seed_value, {"save_path": path})
			_toughen(server)
			reloaded = reload_act + 1
			path_cells = []
			if hero == "mage":
				server.world.player.choose_kit(bot.kit)
			if server.acts.index != reload_act or not done.all(func(id: String) -> bool: return server.acts.done.has(id)) \
					or (mission_id != "clasico" and String(server.mission["id"]) != mission_id):
				print("FAIL %s: al recargar cambia el avance (acto %d, antes %d)" % [tag, server.acts.index, reload_act])
				failures += 1

	print("  tiempos: servidor %.1f s, total %.1f s" % [t_server / 1e6, (Time.get_ticks_msec() - t_nav) / 1e3])
	if pockets > 0:
		print("  salió %d veces de un hueco cerrado destellando" % pockets)
	var me: PlayerSim = server.world.player
	var act_index: int = server.acts.index
	if not stuck.is_empty():
		print("  ATASCO %s: %s; acto %d, pasos %s, casilla %s, vida %d, puente %s, choosing %s" % [tag, stuck, act_index,
				server.acts.every_active().map(func(s: Dictionary) -> String: return s["id"]), Vector2i(me.position / 32.0), me.health,
				bridge_open, server.choosing])
		var spot := server.objective_target()
		if not spot.is_empty():
			print("    objetivo casilla %s, camino %d casillas" % [Vector2i(Vector2(spot[0], spot[1]) / 32.0), path_cells.size()])
		print("    foco %s, meta del camino %s" % [server._focus.get("key", "-"), Vector2i(path_goal / 32.0)])
		for enemy: EnemySim in server.world.enemies:
			if enemy.alive and enemy.state != EnemySim.State.IDLE:
				print("    %s %s casilla %s vida %d estado %d" % [enemy.def_id, enemy.group, Vector2i(enemy.position / 32.0), enemy.health, enemy.state])

	# ── Comprobaciones ──
	var problems: Array = []
	if not stuck.is_empty() or not server.finished():
		problems.append("no completa")
	var tower := ProgressStore.load_tower(path)
	var deeds: Array = tower.memory.deeds.filter(func(d: Dictionary) -> bool: return int(d["floor"]) == 1).map(
			func(d: Dictionary) -> String: return String(d["id"]))
	if server.finished():
		if not tower.is_completed(1) or not tower.has_flag("artisans_rescued"):
			problems.append("sin piso completado o artisans_rescued")
		if deeds.filter(func(d: String) -> bool: return d in IVO).size() != 1:
			problems.append("actos sobre Ivo: %s" % str(deeds))
		var expected := _expected(mission_id, style, variant, spec)
		var sorted := deeds.duplicate()
		sorted.sort()
		expected.sort()
		if sorted != expected:
			problems.append("actos %s, se esperaban %s" % [sorted, expected])
		var rect: Array = server.data["bridges"][0]["rect"]
		if server.layout.grid.get_cell(rect[0] + 1, rect[1] + 1) != TileGrid.FLOOR:
			problems.append("puente cerrado")
	var xp := Progression.total_xp_for_level(me.level) + me.xp
	var minutes := ticks / 3600.0
	var person := fighting / 3600.0 * 2.0 + walked / 40.0 / 4.25 * 1.3 / 60.0 + 3.5 + (texts * 6.0 / 60.0 if explore else 0.0)
	failures += int(not problems.is_empty())
	print("ROW|%s|%s|%s|%s|%s|%s|sim %.1f|pelea %.1f|m %.0f|muertes %d|bajas %d|xp %d|textos %d|persona %.1f|nivel %d|recarga %s|alarmas %s" % [
			mission_id, hero, style, variant, twist, site, minutes, fighting / 3600.0, walked / 40.0, deaths, kills, xp, texts, person,
			me.level, "a%d" % reloaded if reloaded > 0 else "-", ",".join(PackedStringArray(alarms.keys()))])
	print(("ok   " if problems.is_empty() else "FAIL ") + tag + ("" if problems.is_empty() else ": " + "; ".join(PackedStringArray(problems))))
	_shade(server, shaded, false)
	sim.free()
	_wipe(path)


## Los del mapa y los grupos que entren después (las oleadas del puente se quedan como están).
func _toughen(server: RefCounted) -> void:
	if toughness == 1.0:
		return
	server.data = server.data.duplicate(true)
	server.data["enemy_health"] = float(server.data.get("enemy_health", 1.0)) * toughness
	for enemy: EnemySim in server.world.enemies:
		if enemy.def_id != &"crow_captain":
			enemy.max_health *= toughness
			enemy.health = enemy.max_health if enemy.alive else 0.0


func _expected(mission_id: String, style: String, variant: int, spec: Variant) -> Array:
	var ivo: String = IVO[_option("", style, variant)]
	var out: Array = []
	match mission_id:
		"fiebre":
			out = [ivo, ["shared_remedy", "kept_remedy"][_option("", style, variant)]]
		"trato":
			out = ["spared_captain", "kept_deal"] if _option("", style, variant) == 0 else ["delivered_captain", "broke_deal"]
		"fuga":
			out = [ivo, ["saved_tools", "left_tools"][_option("fuga_tools", style, variant)]]
		"sombra":
			out = [ivo, ["freed_deserter", "left_deserter"][_option("", style, variant)]]
		_:
			out = [ivo]
	if style == "explorador" and mission_id != "clasico":
		for side: String in spec["picks"]["sides"]:
			out.append({"orla": "found_orla_pouch", "beno": "buried_beno", "cepos": "freed_animal"}[side])
		out.append("sang_to_forest")
	return out
