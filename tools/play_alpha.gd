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
	if _tour != "reopen":
		for path: String in [OS.get_environment("PIXELCOMBAT_CHARACTER"), OS.get_environment("PIXELCOMBAT_PROGRESS")]:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	tree.change_scene_to_file("res://client/menu.tscn")
	await _wait(20)
	match _tour:
		"reopen": await _tour_reopen()
		"floor": await _tour_floor()
		"keys": await _tour_keys()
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


func _tour_floor() -> void:
	print("pendiente")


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
