extends Node
## Juega la alpha como una persona: solo manda eventos de teclado y ratón reales (Input.parse_input_event) y
## mira la pantalla (nodos y posiciones) para saber dónde pulsar. No llama a funciones del juego.
## Partida aparte: PIXELCOMBAT_CHARACTER y PIXELCOMBAT_PROGRESS (si faltan, usa las de prueba de abajo).
##   CAPTURE_DIR=... godot res://tools/play_alpha.tscn -- tour=new|reopen|floor class=mage
## new: menú, creador, ciudad, ventanas, vecinos, tienda, puerta de la Torre. reopen: cerrar y volver.
## keys: F en la ciudad y en el piso, E como habilidad y las teclas rápidas 1-3, comprobando lo que cambia.

const CLASSES := {"warrior": "Guerrero", "rogue": "Pícaro", "mage": "Mago", "archer": "Arquero"}
const CAM_YAW := PI / 4.0
const STEP := 16.0
const Sim := preload("res://tests/sim_enemies.gd")
const GOALS := ["guide", "tracks", "g:rodada", "g:jiron", "g:brasas", "g:emboscada", "overlook", "g:norte_a", "g:norte_b",
		"prisoners", "g:sur_a", "g:sur_b", "tools", "planks", "g:boca_puente", "defend", "g:orilla_este", "g:subida", "duel", "decide", "leave"]
## Segundos de reloj que dura una sesión de piso: Godot no puede estar abierto más (tools/godot.sh).
const SESSION := 175.0

var _dir := ""
var _tour := "new"
var _class := "mage"
var _shot := 0
var _held := {}
var _at := Vector2(640, 360)  # dónde tiene la mano el ratón (coordenadas de ventana)


func _ready() -> void:
	if OS.get_environment("PIXELCOMBAT_CHARACTER").is_empty():
		OS.set_environment("PIXELCOMBAT_CHARACTER", "user://alpha_character.json")
	if OS.get_environment("PIXELCOMBAT_PROGRESS").is_empty():
		OS.set_environment("PIXELCOMBAT_PROGRESS", "user://alpha_progress.json")
	if OS.get_environment("PIXELCOMBAT_MISSION").is_empty():
		OS.set_environment("PIXELCOMBAT_MISSION", "clasico")  # las metas de GOALS son las del piso de siempre
	_dir = OS.get_environment("CAPTURE_DIR")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("tour="):
			_tour = arg.trim_prefix("tour=")
		elif arg.begins_with("class="):
			_class = arg.trim_prefix("class=")
	_start.call_deferred()


func _start() -> void:
	var tree := get_tree()
	get_parent().remove_child(self)
	tree.root.add_child(self)
	tree.current_scene = null
	RenderingServer.render_loop_enabled = false
	if not _tour in ["reopen", "gather"] and not (_tour == "floor" and FileAccess.file_exists(OS.get_environment("PIXELCOMBAT_PROGRESS"))):
		for path: String in [OS.get_environment("PIXELCOMBAT_CHARACTER"), OS.get_environment("PIXELCOMBAT_PROGRESS")]:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	tree.change_scene_to_file("res://client/menu.tscn")
	await _wait(20)
	match _tour:
		"reopen": await _tour_reopen()
		"floor": await _tour_floor()
		"keys": await _tour_keys()
		"gather": await _tour_gather()
		_: await _tour_new()
	print("FIN ", _tour)
	get_tree().quit()


# ── Recorridos ──────────────────────────────────────────────────────────

func _tour_new() -> void:
	await _shoot("menu")
	await _click_button("Jugar")
	await _scene("creator")
	await _shoot("creador")
	for id: String in CLASSES:
		await _click_button(CLASSES[id])
		await _shoot("creador_" + id)
	await _click_button(CLASSES[_class])
	await _type_name("Ñandú")
	await _shoot("creador_nombre")
	await _click_button("Guardar y entrar a la ciudad")
	await _scene("city")
	await _wait(60)
	await _shoot("llegada")
	_portals()
	await _press("Esc")  # cierra la bienvenida, no el juego
	await _shoot("llegada_Esc")
	await _click_button("Entendido")
	await _shoot("llegada_sin_controles")
	# Cada ventana, sola y encima de otra; y Esc.
	for keys: Array in [["I"], ["Esc"], ["T"], ["Esc"], ["J"], ["Esc"], ["F"], ["J", "I"], ["Esc"], ["Esc"],
			["J", "T"], ["I"], ["Esc"], ["Esc"]]:
		for key: String in keys:
			await _press(key)
		await _wait(8)
		await _shoot("tecla_" + "_".join(PackedStringArray(keys)))
		if _scene_name() != "city":
			print("AVISO: tras ", keys, " la escena es ", _scene_name())
			break
	if _scene_name() != "city":
		await _click_button("Jugar")
		await _scene("city")
		await _wait(30)
	await _to_portal("talk_")  # el vecino más cercano
	await _talk("vecino")
	await _to_portal("door_blacksmith")
	await _talk("herrero")
	await _press("F")
	await _wait(20)
	await _shoot("herrero_F")
	await _press("Esc")
	await _to_portal("door_store")
	await _press("E")
	await _wait(30)
	await _shoot("tienda_E")
	await _press("F")
	await _wait(10)
	await _press("F")
	await _wait(30)
	await _shoot("tienda_F")
	await _press("I")
	await _wait(10)
	await _shoot("tienda_mas_I")
	await _press("Esc")
	await _wait(10)
	await _shoot("tienda_Esc")
	_windows()
	await _to_portal("door_tower")
	await _shoot("puerta_torre")
	await _press("F")
	await _scene("floor")
	await _wait(120)
	await _shoot("piso_llegada")
	await _press("Esc")
	await _scene("city")
	await _wait(60)
	await _shoot("vuelta")
	await _press("Esc")
	await _scene("menu")
	await _shoot("menu_otra_vez")


func _tour_reopen() -> void:
	await _shoot("menu_reabrir")
	await _click_button("Jugar")
	await _wait(120)
	await _shoot("reabierto")
	print("escena al reabrir: ", _scene_name())
	await _press("I")
	await _wait(20)
	await _shoot("reabierto_mochila")
	await _press("I")
	var path := OS.get_environment("PIXELCOMBAT_PROGRESS") + ".resumen"
	if FileAccess.file_exists(path):
		var was: Dictionary = str_to_var(FileAccess.get_file_as_string(path))
		var now := _summary()
		for key: String in was:
			_expect(var_to_str(was[key]) == var_to_str(now[key]), "al reabrir se conserva %s: %s" % [key, str(now[key])])


func _tour_keys() -> void:
	await _click_button("Jugar")
	await _scene("creator")
	await _click_button(CLASSES[_class])
	await _click_button("Guardar y entrar a la ciudad")
	await _scene("city")
	await _wait(30)
	await _click_button("Entendido")
	var city := get_tree().current_scene
	await _to_portal("greeter")
	await _press("F")
	await _wait(10)
	_expect(city._dialog.visible, "F habla en la ciudad")
	await _to_portal("door_store")
	await _press("F")
	await _wait(20)
	_expect(city.shop.visible, "F abre la tienda")
	await _press("F")
	await _wait(20)
	_expect(not city.shop.visible, "F cierra la tienda")
	await _to_portal("door_tower")
	await _shoot("puerta_F")
	await _press("F")
	await _scene("floor")
	await _wait(60)
	await _shoot("piso_barra")
	var floor := get_tree().current_scene
	var server = floor.floor_server
	var me = server.world.player
	print("teclas rápidas al llegar: ", server.snapshot()["quick"])
	_expect(int(server.snapshot()["quick"]["health"]["count"]) >= 2, "se empieza con pociones")
	await _press("1")
	await _wait(5)
	await _shoot("piso_1_lleno")
	for object: Dictionary in server._objects:
		if object["kind"] == "entrance":
			await _walk_to(server.world, object["pos"], 40.0, "arco de entrada")
	print("foco en la entrada: ", floor.state["focus"].get("kind", ""))
	await _press("E")
	await _wait(20)
	_expect(_scene_name() == "floor", "E junto al arco no usa (E es solo habilidad)")
	await _press("F")
	await _scene("city")
	_expect(true, "F usa el arco de vuelta")
	await _wait(30)
	await _to_portal("door_tower")
	await _press("F")
	await _scene("floor")
	await _wait(60)
	floor = get_tree().current_scene
	server = floor.floor_server
	me = server.world.player
	# Al guía: F habla; con el diálogo abierto, 1 no bebe.
	for object: Dictionary in server._objects:
		if object["kind"] == "npc":
			await _walk_to(server.world, object["pos"], 40.0, "guía")
	await _press("F")
	await _wait(30)
	_expect(floor._talk.visible, "F (toque) habla con el guía")
	var had := int(server.snapshot()["quick"]["health"]["count"])
	me.health = me.max_health * 0.5  # (única trampa: herirse sin buscar pelea, para ver la cura)
	await _press("1")
	await _wait(5)
	await _shoot("piso_dialogo_1")
	_expect(floor._talk.visible and int(server.snapshot()["quick"]["health"]["count"]) == had, "con el diálogo abierto, 1 no bebe")
	await _press("Esc")
	await _wait(10)
	var before: float = me.health
	await _press("1")
	await _wait(4)
	await _shoot("piso_1_cura")
	_expect(me.health > before and int(server.snapshot()["quick"]["health"]["count"]) == had - 1, "1 bebe y cura (%d -> %d)" % [before, me.health])
	await _wait(200)
	await _shoot("piso_1_despues")


## El piso 1 entero, por sesiones: se juega, se sale con Esc y se vuelve a abrir. El cerebro es el de los bots de
## las pruebas (mira la partida como quien mira la pantalla); las manos son teclas y ratón.
func _tour_floor() -> void:
	var opened := Time.get_ticks_msec()
	await _click_button("Jugar")
	await _wait(30)
	if _scene_name() != "city":
		await _scene("creator")
		await _click_button(CLASSES[_class])
		await _click_button("Guardar y entrar a la ciudad")
	await _scene("city")
	await _wait(30)
	if get_tree().current_scene._guide._card != null:
		await _click_button("Entendido")
	await _to_portal("door_tower")
	await _press("F")
	await _scene("floor")
	await _wait(40)
	var floor := get_tree().current_scene
	await _shoot("piso_entro")
	var done := await _play_floor(floor, opened)
	if done:
		print("PISO COMPLETADO")
		await _after_floor()
	else:
		for i in 6:
			if _scene_name() != "floor":
				break
			await _press("Esc")
			await _wait(20)
		await _scene("city")
		print("SIGUE en la próxima sesión; marcas: ", get_tree().current_scene.server.tower.flags.keys())


## ALPHA 7: volver al piso 1 a por materiales (F sobre vetas, árboles y cofres) y fabricar con ellos.
func _tour_gather() -> void:
	var opened := Time.get_ticks_msec()
	await _click_button("Jugar")
	await _scene("city")
	await _wait(30)
	await _to_portal("door_tower")
	await _press("F")
	await _scene("floor")
	await _wait(60)
	await _shoot("piso_otra_vez")
	var floor := get_tree().current_scene
	var server = floor.floor_server
	var me: PlayerSim = server.world.player
	var sim: Object = Sim.new()
	var bot: Object = sim._bot(_class, 1, true)
	print("objetivo al volver: ", floor.state["objective"], " enemigos vivos: ", server.world.enemies.filter(func(e: EnemySim) -> bool: return e.alive).size())
	var spots: Array = []
	for node in server.world.resource_nodes:
		if node.look() in ["ore", "wood"] and not node.depleted:
			spots.append(node.position)
	for object: Dictionary in server._objects:
		if object["kind"] == "chest" and not server._is_done(object):
			spots.append(object["pos"])
	var path: Array = []
	var ticks := 0
	var spent := 0
	while not spots.is_empty() and (Time.get_ticks_msec() - opened) / 1000.0 < SESSION and me.material_count("ore_t1") < 12:
		var at: Vector2 = spots[0]
		for spot: Vector2 in spots:
			if me.position.distance_to(spot) < me.position.distance_to(at):
				at = spot
		ticks += 1
		spent += 1
		var target: EnemySim = null
		for enemy: EnemySim in server.world.enemies:
			if enemy.alive and enemy.state != EnemySim.State.IDLE and enemy.position.distance_to(me.position) < 330.0:
				target = enemy
		var data: Dictionary
		if target != null and _clear(server.layout.grid, me.position, target.position):
			path = []
			var view: Dictionary = sim._look(server, target, {})
			data = bot.act(me, view) if _class == "archer" else bot.act(me, view, Sim.DT)
			spent = 0
		else:
			if path.is_empty() or ticks % 90 == 0:
				path = _route(server.world, me.position, at, 44.0)
			while not path.is_empty() and (me.position.distance_to(path[0]) < 5.0 or (path.size() > 1 and me.position.distance_to(path[1]) < 12.0)):
				path.pop_front()
			var close := me.position.distance_to(at) < 50.0
			var way: Vector2 = Vector2.ZERO if close or path.is_empty() else (path[0] - me.position).normalized()
			data = {"move_dir": [way.x, way.y], "aim_dir": [way.x, way.y], "actions": {"interact": close}}
		_drive(floor, me, data)
		if me.alive and me.health < me.max_health * 0.45:
			_key("1", ticks % 30 == 0)
		var picked: bool = not server.world.resource_nodes.any(func(n) -> bool: return n.position == at and not n.depleted) \
				and not server._objects.any(func(o: Dictionary) -> bool: return o["kind"] == "chest" and o["pos"] == at and not server._is_done(o))
		if picked or spent > 1500:
			if not picked:
				print("  no llego o no sale: ", at, " estoy en ", me.position.round())
				await _shoot("sin_recoger")
			else:
				print("  recogido en ", at, " materiales ", me.materials)
			spots.erase(at)
			spent = 0
			path = []
		await get_tree().physics_frame
	_release()
	await _shoot("piso_recogido")
	sim.free()
	for i in 4:
		if _scene_name() == "city":
			break
		await _press("Esc")
		await _wait(30)
	await _scene("city")
	var city := get_tree().current_scene
	print("materiales en Albor: ", _summary()["materiales"])
	await _to_portal({"warrior": "door_blacksmith", "rogue": "door_tailor", "mage": "door_alchemist", "archer": "door_carpenter"}[_class])
	await _press("F")
	await _wait(30)
	var made := ""
	for i in city.workshop._list.get_child_count():
		var entry: Button = city.workshop._list.get_child(i)
		var scroll: ScrollContainer = city.workshop._list.get_parent()
		scroll.ensure_control_visible(entry)
		await _wait(3)
		await _click(entry.get_global_rect().get_center())
		var craft := _find_button("Fabricar")
		if craft != null:
			made = city.workshop._list.get_child(i).text.strip_edges()
			await _click(craft.get_global_rect().get_center())
			await _wait(30)
			break
	await _shoot("fabricado")
	_expect(city.server.world.player.craft_queue.size() > 0, "se fabrica una pieza con lo del piso: " + made)
	var until := Time.get_ticks_msec() + 70000  # el taller va con el reloj de verdad
	var next := 0
	while Time.get_ticks_msec() < until and not city.server.world.player.craft_queue.is_empty():
		if Time.get_ticks_msec() > next:
			next = Time.get_ticks_msec() + 4000
			if _find_button("Recoger") != null:
				await _click(_find_button("Recoger").get_global_rect().get_center())
		await get_tree().physics_frame
	await _shoot("pieza_recogida")
	_expect(city.server.world.player.craft_queue.is_empty(), "se recoge la pieza (mochila %d)" % city.server.world.player.bag.size())
	await _press("F")


func _play_floor(floor: Node, opened: int) -> bool:
	var server = floor.floor_server
	var me: PlayerSim = server.world.player
	var sim: Object = Sim.new()
	var bot: Object = sim._bot(_class, 1, true)
	var grid: TileGrid = server.layout.grid
	var act := ""
	var ticks := 0
	var talented := false
	var goal_at := 0
	var path: Array = []
	var aim := Vector2.INF
	var shot_at := Time.get_ticks_msec()
	while (Time.get_ticks_msec() - opened) / 1000.0 < SESSION:
		if _scene_name() != "floor" or not is_instance_valid(floor):
			sim.free()
			return true
		if floor._leaving or server.finished():
			break
		ticks += 1
		var now := String(floor.state["objective"]["act"])
		if now != act or Time.get_ticks_msec() - shot_at > 45000:
			act = now
			shot_at = Time.get_ticks_msec()
			_release()
			await _shoot("piso_" + str(goal_at))
			print("  meta=", GOALS[goal_at], " nivel=", me.level, " vida=", roundi(me.health), " objetivo=", floor.state["objective"]["text"].replace("\n", " "))
		if floor._choice.visible:
			_release()
			await _shoot("piso_decision")
			await _press("1")
			await _wait(30)
			continue
		if floor._note.visible:
			await _press("Esc")
			continue
		if not talented and floor.state["at_fire"] and int(floor.state["inventory"]["talents"]["free"]) > 0:
			talented = true
			_release()
			await _press("T")
			await _wait(10)
			await _shoot("piso_talentos")
			var pick := _find_button("Elegir")
			if pick != null:
				await _click(pick.get_global_rect().get_center())
				await _wait(10)
				await _shoot("piso_talento_cogido")
			await _press("T")
			continue
		# Meta actual: la primera sin cumplir.
		var at := Vector2.INF
		var holding := false
		while goal_at < GOALS.size():
			var goal: String = GOALS[goal_at]
			var group: Array = []
			if goal.begins_with("g:"):
				group = server.world.enemies.filter(func(e: EnemySim) -> bool: return e.alive and e.group == goal.substr(2))
				if not group.is_empty():
					at = group[0].position
					break
			elif not server.acts.done.has(goal):
				if goal == "duel":
					var boss: Array = server.world.enemies.filter(func(e: EnemySim) -> bool: return e.def_id == &"crow_captain")
					at = boss[0].position
				else:
					var left: Array = server._objects.filter(func(o: Dictionary) -> bool: return o.get("step", "") == goal and (not server._is_done(o) or o["kind"] == "npc"))
					at = left[0]["pos"] if not left.is_empty() else server._cell(grid, server._step(goal)["at"])
					holding = not left.is_empty() and me.position.distance_to(at) < 52.0
				break
			goal_at += 1
			path = []
		if goal_at >= GOALS.size():
			break
		var goal: String = GOALS[goal_at]
		var target: EnemySim = null
		for enemy: EnemySim in server.world.enemies:
			if enemy.alive and enemy.state != EnemySim.State.IDLE and enemy.position.distance_to(me.position) < 330.0 \
					and (target == null or enemy.position.distance_squared_to(me.position) < target.position.distance_squared_to(me.position)):
				target = enemy
		if target == null and goal == "defend":
			var arrow: Array = server.objective_target()
			if not arrow.is_empty():
				at = Vector2(arrow[0], arrow[1])
		if target == null and goal.begins_with("g:") and me.position.distance_to(at) < 220.0:
			target = server.world.enemies.filter(func(e: EnemySim) -> bool: return e.alive and e.group == goal.substr(2))[0]
		if floor._talk.visible and target == null:  # leer y pasar la línea
			_release()
			await _wait(40)
			await _press("F")
			await _wait(4)
			continue
		var data: Dictionary
		if target != null and _clear(grid, me.position, target.position):
			path = []
			var view: Dictionary = sim._look(server, target, {})
			data = bot.act(me, view) if _class == "archer" else bot.act(me, view, Sim.DT)
			data["at"] = target.position  # el cursor, sobre el enemigo (los hechizos caen donde está)
		else:
			if target != null:
				at = target.position
			if path.is_empty() or aim.distance_to(at) > 48.0 or ticks % 90 == 0:
				aim = at
				path = _route(server.world, me.position, at, 40.0)
			while not path.is_empty() and (me.position.distance_to(path[0]) < 5.0 or (path.size() > 1 and me.position.distance_to(path[1]) < 12.0)):
				path.pop_front()
			var way: Vector2 = Vector2.ZERO if holding or path.is_empty() else (path[0] - me.position).normalized()
			data = {"move_dir": [way.x, way.y], "aim_dir": [way.x, way.y], "actions": {"interact": holding}}
		_drive(floor, me, data)
		if me.alive and me.health < me.max_health * 0.45 and ticks % 30 == 0:
			_key("1", true)
		elif ticks % 30 == 4:
			_key("1", false)
		await get_tree().physics_frame
	_release()
	var finished: bool = server.finished()
	sim.free()
	if finished:  # se deja hablar y vuelve solo a Albor
		for i in 3000:
			if _scene_name() == "city":
				break
			if is_instance_valid(floor) and floor._talk.visible and i % 60 == 0:
				await _shoot("piso_final")
				await _press("F")
			await get_tree().physics_frame
	return finished


## La orden del bot, con teclado y ratón.
func _drive(floor: Node, me: PlayerSim, data: Dictionary) -> void:
	var move: Array = data["move_dir"]
	var v := Vector2(move[0], move[1]).rotated(CAM_YAW)
	_hold("D", v.x > 0.38)
	_hold("A", v.x < -0.38)
	_hold("S", v.y > 0.38)
	_hold("W", v.y < -0.38)
	var aim := Vector2(data["aim_dir"][0], data["aim_dir"][1])
	var actions: Dictionary = data["actions"]
	if aim != Vector2.ZERO:
		var reach: float = me.position.distance_to(data["at"]) if data.has("at") else 120.0
		var point := me.position + aim.normalized() * maxf(reach, 40.0)
		_mouse(floor.camera.unproject_position(Vector3(point.x, 0.0, point.y) / 40.0))
	_hold_button(MOUSE_BUTTON_LEFT, actions.get("basic", false))
	_hold_button(MOUSE_BUTTON_RIGHT, actions.get("dodge", false))
	_hold("Q", actions.get("s1", false))
	_hold("E", actions.get("s2", false))
	_hold("R", actions.get("s3", false))
	_hold("F", actions.get("interact", false))


func _hold_button(button: MouseButton, down: bool) -> void:
	if _held.get(button, false) != down:
		_held[button] = down
		_button_event(button, down)


func _release() -> void:
	for key: Variant in _held.keys():
		if key is String:
			_hold(key, false)
		else:
			_hold_button(key, false)


func _clear(grid: TileGrid, from: Vector2, to: Vector2) -> bool:
	for i in range(1, int(from.distance_to(to) / 16.0) + 1):
		if not grid.is_walkable_point(from.move_toward(to, i * 16.0)):
			return false
	return true


## Lo que se conserva: se escribe al salir y se compara al volver a abrir.
func _summary() -> Dictionary:
	var city := get_tree().current_scene
	var me: PlayerSim = city.server.world.player
	var flags: Array = city.server.tower.flags.keys()
	flags.sort()
	return {"clase": me.class_id, "nivel": me.level, "xp": me.xp, "oro": me.gold, "materiales": me.materials,
			"consumibles": me.consumables, "mochila": me.bag.size(), "cola": me.craft_queue.size(),
			"puesto": me.equipment.keys().map(func(k: String) -> String: return k + ":" + String(me.equipment[k].get("id", ""))),
			"talentos": city.state["inventory"]["talents"]["taken"].size(), "cerrados": city.state["town"]["closed"], "marcas": flags}


func _find_button(start: String) -> Button:
	for button: Button in get_tree().root.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and not button.disabled and button.text.begins_with(start):
			return button
	return null


## De vuelta en Albor: maestros abiertos, comentarios, fabricar, comprar y ponerse algo mejor.
func _after_floor() -> void:
	await _scene("city")
	await _wait(120)
	var city := get_tree().current_scene
	await _shoot("vuelta")
	print("ciudad al volver: ", _summary())
	_expect((city.state["town"]["closed"] as Array).filter(func(id: String) -> bool: return id != "merchant").is_empty(), "los maestros abren")
	var master: String = {"warrior": "door_blacksmith", "rogue": "door_tailor", "mage": "door_alchemist", "archer": "door_carpenter"}[_class]
	for portal: String in ["greeter", "talk_gate_guard_a", "door_tavern", master]:
		await _to_portal(portal)
		await _press("E")
		await _wait(30)
		await _shoot("habla_" + portal)
		if city._dialog.visible:
			print("  ", portal, " dice: ", city._dialog._speaker.text, ": ", city._dialog._line.text)
			await _press("Esc")
	await _press("F")
	await _wait(30)
	await _shoot("taller")
	var made := false
	for tab: int in 2:
		for i in 12:
			var entries: Array = city.workshop._list.get_children()
			if i >= entries.size():
				break
			await _click(entries[i].get_global_rect().get_center())
			var learn := _find_button("Aprender")
			if learn != null:
				await _click(learn.get_global_rect().get_center())
			var craft := _find_button("Fabricar")
			if craft != null:
				await _click(craft.get_global_rect().get_center())
				await _wait(30)
				made = city.server.world.player.craft_queue.size() > 0
				break
		if made:
			break
		var common := _find_button("Para todos")
		if common != null:
			await _click(common.get_global_rect().get_center())
	await _shoot("fabricado")
	_expect(made, "se puede fabricar una pieza (cola %d)" % city.server.world.player.craft_queue.size())
	await _press("F")
	await _wait(20)
	await _to_portal("door_store")
	await _press("F")
	await _wait(30)
	var gold: int = city.server.world.player.gold
	var buy := _find_button("Comprar · 18")
	if buy != null:
		await _click(buy.get_global_rect().get_center())
		await _wait(30)
	await _shoot("compra")
	_expect(city.server.world.player.gold < gold, "se puede comprar (oro %d -> %d)" % [gold, city.server.world.player.gold])
	await _press("F")
	await _wait(20)
	await _press("I")
	await _wait(20)
	await _shoot("mochila")
	for cell in city.inventory._cells:
		if not cell.item.is_empty() and cell.item.get("usable", true):
			print("  me pongo: ", cell.item["id"])
			await _click(cell.get_global_rect().get_center())
			var right := InputEventMouseButton.new()
			right.button_index = MOUSE_BUTTON_RIGHT
			right.position = _at
			right.global_position = _at
			right.pressed = true
			_event(right)
			await _wait(3)
			right = right.duplicate()
			right.pressed = false
			_event(right)
			await _wait(20)
			break
	await _shoot("mochila_puesto")
	await _press("I")
	await _wait(10)
	await _press("J")
	await _wait(10)
	await _shoot("encargos_despues")
	await _press("J")
	await _press("Esc")
	await _scene("menu")
	await _click_button("Jugar")
	await _scene("city")
	await _wait(60)
	var before := var_to_str(_summary())
	print("ANTES_DE_CERRAR ", JSON.stringify(_summary()))
	FileAccess.open(OS.get_environment("PIXELCOMBAT_PROGRESS") + ".resumen", FileAccess.WRITE).store_string(before)


# ── Manos y ojos ────────────────────────────────────────────────────────

func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func _scene_name() -> String:
	var scene := get_tree().current_scene
	return "" if scene == null else scene.scene_file_path.get_file().get_basename()


## Espera a que se vea la escena `name` (como quien mira la pantalla de carga).
func _scene(name: String) -> void:
	for i in 900:
		await get_tree().process_frame
		if _scene_name() == name:
			await _wait(10)
			return
	print("FALLO: no llega la escena ", name, "; sigue ", _scene_name())
	await _shoot("atascado_" + name)
	get_tree().quit(1)
	await get_tree().create_timer(100).timeout


func _shoot(name: String) -> void:
	_shot += 1
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var file := "%s/%s_%02d_%s.png" % [_dir, _tour if _tour != "floor" else _class, _shot, name]
	get_viewport().get_texture().get_image().save_png(file)
	RenderingServer.render_loop_enabled = false
	_windows()


## Qué hay abierto en la ciudad (lo que ve el jugador), para cazar solapes.
func _windows() -> void:
	var scene := get_tree().current_scene
	if _scene_name() != "city":
		print("foto %02d escena=%s" % [_shot, _scene_name()])
		return
	var open := PackedStringArray()
	for pair: Array in [["mochila", scene.inventory], ["taller", scene.workshop], ["tienda", scene.shop],
			["talentos", scene.level_ui.panel], ["encargos", scene._journal], ["diálogo", scene._dialog]]:
		if (pair[1] as CanvasItem).is_visible_in_tree():
			open.append(pair[0])
	print("foto %02d abierto=%s aviso='%s'" % [_shot, ",".join(open), scene._prompt.text if scene._prompt.is_visible_in_tree() else ""])


func _event(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _key(name: String, down: bool, unicode := 0) -> void:
	var event := InputEventKey.new()
	var code := KEY_ESCAPE if name == "Esc" else OS.find_keycode_from_string(name)
	event.keycode = code
	event.physical_keycode = code
	event.unicode = unicode
	event.pressed = down
	_event(event)


func _press(name: String) -> void:
	_key(name, true)
	await _wait(4)
	_key(name, false)
	await _wait(4)


func _mouse(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	_at = get_viewport().get_final_transform() * at
	Input.warp_mouse(_at)  # el puntero de verdad acompaña: el juego apunta a donde está
	event.position = _at
	event.global_position = event.position
	_event(event)


func _button_event(button: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	event.position = _at
	event.global_position = event.position
	_event(event)


func _click(at: Vector2) -> void:
	_mouse(at)
	await _wait(2)
	_button_event(MOUSE_BUTTON_LEFT, true)
	await _wait(3)
	_button_event(MOUSE_BUTTON_LEFT, false)
	await _wait(8)


func _click_button(text: String) -> void:
	for button: Button in get_tree().root.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and button.text.begins_with(text):
			await _click(button.get_global_rect().get_center())
			return
	print("FALLO: no veo el botón '", text, "' en ", _scene_name())


func _type_name(text: String) -> void:
	for edit: LineEdit in get_tree().root.find_children("*", "LineEdit", true, false):
		if edit.is_visible_in_tree():
			await _click(edit.get_global_rect().get_center())
			for i in edit.text.length() + 2:
				await _press("End")
				await _press("Backspace")
			for i in text.length():
				var letter := InputEventKey.new()
				letter.unicode = text.unicode_at(i)
				letter.pressed = true
				_event(letter)
				await _wait(2)
			print("nombre escrito: ", edit.text)
			return


func _portals() -> void:
	var city := get_tree().current_scene
	var from: Vector2 = city.server.world.player.position
	var far: Array = []
	for portal: Dictionary in city.server.layout.portals:
		far.append([roundi(from.distance_to(portal["position"])), portal["id"], portal["label"]])
	far.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	print("puertas y vecinos (px desde la llegada): ", far)


## Camina con WASD hasta el portal (o hasta el más cercano que empiece así).
func _to_portal(id: String) -> void:
	var server = get_tree().current_scene.server
	var me = server.world.player
	var target := {}
	for portal: Dictionary in server.layout.portals:
		if String(portal["id"]).begins_with(id) and (target.is_empty() \
				or me.position.distance_to(portal["position"]) < me.position.distance_to(target["position"])):
			target = portal
	if target.is_empty():
		print("FALLO: no hay portal ", id)
		return
	await _walk_to(server.world, target["position"], maxf(float(target["radius"]) * 0.45, 34.0), target["id"])


func _walk_to(world, goal: Vector2, reach: float, name: String) -> void:
	var me = world.player
	var path := _route(world, me.position, goal, reach)
	if path.is_empty():
		print("FALLO: sin camino a ", name)
		return
	var from: Vector2 = me.position
	var i := 0
	var frames := 0
	var last: Vector2 = me.position
	while i < path.size() and frames < 1500:
		var to: Vector2 = path[i] - me.position
		if to.length() < 5.0 or (i + 1 < path.size() and me.position.distance_to(path[i + 1]) < 12.0):
			i += 1
			continue
		var v := to.normalized().rotated(CAM_YAW)
		_hold("D", v.x > 0.38)
		_hold("A", v.x < -0.38)
		_hold("S", v.y > 0.38)
		_hold("W", v.y < -0.38)
		await get_tree().physics_frame
		frames += 1
		if frames % 90 == 0:  # atascado: mira el camino otra vez
			if last.distance_to(me.position) < 16.0 and i < path.size():
				print("atasco camino de ", name, " en ", me.position.round(), " hacia ", path[i])
				path = _route(world, me.position, goal, reach)
				i = 0
				if path.is_empty():
					break
			last = me.position
	for key: String in ["W", "A", "S", "D"]:
		_hold(key, false)
	await _wait(20)
	var left: float = me.position.distance_to(goal)
	print("andando a %s: %.1f s, %d px recorridos en línea recta, quedan %d%s" % [name, frames / 60.0,
			from.distance_to(me.position), left, "" if left <= reach + 20.0 else "  ¡NO LLEGA!"])


func _hold(key: String, down: bool) -> void:
	if _held.get(key, false) != down:
		_held[key] = down
		_key(key, down)


func _route(world, from: Vector2, goal: Vector2, reach: float) -> Array:
	var start := Vector2i((from / STEP).round())
	var came := {start: start}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size() and queue.size() < 60000:
		var cell := queue[head]
		head += 1
		if (Vector2(cell) * STEP).distance_to(goal) <= reach:
			var path: Array = []
			while cell != start:
				path.push_front(Vector2(cell) * STEP)
				cell = came[cell]
			return path
		for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var next := cell + offset
			var point := Vector2(next) * STEP
			if not came.has(next) and not world.blocked_by_obstacle(point, 15.0) \
					and world.grid.push_out(point, 15.0).distance_to(point) < 0.5:
				came[next] = cell
				queue.append(next)
	return []


## Habla con quien tenga delante; si hay respuestas, pulsa la 1.
func _talk(name: String) -> void:
	await _shoot(name + "_cerca")
	await _press("E")
	await _wait(20)
	await _shoot(name + "_habla")
	await _press("1")
	await _wait(20)
	await _shoot(name + "_responde")


func _expect(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FALLO ") + what)
