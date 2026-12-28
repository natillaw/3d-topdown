extends Node
## CAPTURE_DIR=... godot --path . res://tools/capture_floor.tscn — recorre el piso, mide y guarda capturas.
## ONLY=entrada,puente limita las paradas. WALK=1 graba un paseo en f%04d.png.

## [nombre, casilla, cuadros antes de la foto, qué hace: "", "pelea" o "habla" (mantiene E)]
const STOPS := [
	["linde", Vector2(18.0, 104.0), 60, ""], 
	["limos", Vector2(25.0, 101.0), 90, "pelea"], ["partidos", Vector2(22.0, 101.0), 150, "parte"],
	["aranas", Vector2(88.0, 10.0), 90, "pelea"], ["guia", Vector2(20.0, 104.2), 50, "habla"],
	["huellas", Vector2(33.0, 97.5), 40, "habla"], ["jiron", Vector2(24.0, 79.0), 80, "pelea"],
	["brasas", Vector2(46.0, 72.0), 110, "pelea"], ["alto", Vector2(55.0, 57.0), 60, ""],
	["camino", Vector2(47.0, 46.0), 60, ""], ["norte", Vector2(57.0, 24.0), 100, "pelea"],
	["enfermos", Vector2(56.0, 19.0), 40, ""],
	["sur", Vector2(67.0, 95.0), 60, ""], ["puente", Vector2(82.0, 56.0), 60, ""],
	["cascada", Vector2(93.0, 11.0), 60, ""], ["soto", Vector2(12.0, 17.0), 60, ""],
	["claro_alto", Vector2(132.0, 33.0), 70, ""], ["salida", Vector2(149.0, 14.0), 60, ""],
	# Con los actos ya avanzados (quinto dato: el acto en curso y los pasos hechos).
	["oleadas", Vector2(81.0, 57.0), 110, "pelea", [2, "planks"]],
	["puente_hecho", Vector2(83.0, 56.0), 60, "", [3, "planks", "defend"]],
	["duelo", Vector2(133.0, 31.0), 200, "pelea", [3, "planks", "defend"]],
	["decide", Vector2(137.0, 29.0), 90, "habla", [3, "planks", "defend", "duel"]],
]
const ROUTE := [Vector2(16, 104), Vector2(27, 101), Vector2(35, 93), Vector2(30, 85), Vector2(22, 76), Vector2(27, 66),
		Vector2(38, 65), Vector2(46, 72), Vector2(56, 68), Vector2(55, 56)]

var floor: Node3D
var dir := OS.get_environment("CAPTURE_DIR")
var heading := Vector2.ZERO
var fighting := false
var talking := false


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var started := Time.get_ticks_msec()
	floor = (load("res://client/floor.tscn") as PackedScene).instantiate()
	floor.scripted_input = _drive
	add_child(floor)
	print("INFO carga %d ms" % (Time.get_ticks_msec() - started))
	for slot: String in ["chest", "hands", "legs", "boots"]:
		floor.hero.equip(slot, "knight")  # el guardado de esta máquina está vacío
	if OS.get_environment("WALK") == "1":
		await _walk()
	elif OS.get_environment("TOP") == "1":
		await _top()
	else:
		await _tour()
	get_tree().quit()


func _drive(message: InputMessage) -> void:
	message.move_dir = heading
	if heading != Vector2.ZERO:
		message.aim_dir = heading
	if talking:
		message.actions["interact"] = true
	if fighting:
		var world: CombatWorld = floor.floor_server.world
		var me: Vector2 = world.player.position
		var best := 400.0
		for enemy: EnemySim in world.enemies:
			if enemy.alive and me.distance_to(enemy.position) < best:
				best = me.distance_to(enemy.position)
				message.aim_dir = (enemy.position - me).normalized()
		message.actions["basic"] = Engine.get_physics_frames() % 40 < 3


func _tour() -> void:
	var only := OS.get_environment("ONLY").split(",", false)
	var world: CombatWorld = floor.floor_server.world
	for stop: Array in STOPS:
		if not only.is_empty() and not String(stop[0]) in only:
			continue
		if stop.size() > 4:
			var server: RefCounted = floor.floor_server
			server.acts.index = stop[4][0]
			for id: String in (stop[4] as Array).slice(1):
				server.acts.done[id] = true
			if "defend" in stop[4]:
				server._mend()
				floor.scenery.mend_bridge()
			if stop[0] == "decide":
				for enemy: EnemySim in server.world.enemies:
					if enemy.def_id == &"crow_captain":
						enemy.alive = false
						enemy.state = EnemySim.State.DEAD
						server._move_object(server._boss_object(), Vector2(stop[1].x + 1.0, stop[1].y - 0.5) * 32.0)
		if stop[3] == "parte":  # el limo grande muere: tienen que salir los dos pequeños
			for enemy: EnemySim in floor.floor_server.world.enemies.duplicate():
				if enemy.alive and enemy.def_id == &"slime" and enemy.group == "limos":
					enemy.take_damage(100000.0)
		floor._lines = []  # sin el diálogo de la parada anterior
		floor._next_line()
		var at: Vector2 = (stop[1] as Vector2) * 32.0
		world.player.position = world.resolve_position(at, PlayerSim.RADIUS)
		world.player.health = world.player.max_health
		fighting = stop[3] == "pelea"
		RenderingServer.render_loop_enabled = false  # sin GPU: solo se dibuja lo que se guarda (--fixed-fps)
		for i in stop[2]:
			RenderingServer.render_loop_enabled = i >= stop[2] - 6
			talking = stop[3] == "habla" and i < stop[2] / 2
			await get_tree().process_frame
			if stop[3] != "pelea":
				world.player.health = world.player.max_health
		if OS.get_environment("NOFOE") == "1":  # para saber cuánto pesa la gente
			floor.set_physics_process(false)
			floor.set_process(false)
			for record: Variant in floor.foes:
				if record != null:
					record["fighter"].visible = false
			for i in 3:
				await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_measure(stop[0])
		get_viewport().get_texture().get_image().save_png("%s/floor_%s.png" % [dir, stop[0]])


func _measure(name: String) -> void:
	var rid := get_viewport().get_viewport_rid()
	var out := []
	for type in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
		out.append(RenderingServer.viewport_get_render_info(rid, type, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		out.append(RenderingServer.viewport_get_render_info(rid, type, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
	print("PERF %-12s %4d llamadas (%d de sombra), %4dk triángulos, %d nodos" % [
			name, out[0] + out[2], out[2], (out[1] + out[3]) / 1000, get_tree().get_node_count()])


## Vista de todo el mapa desde arriba, para revisar.
func _top() -> void:
	for i in 10:
		await get_tree().process_frame
	floor.set_process(false)
	floor.hud.visible = false
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var size := Vector2(floor.view["cols"], floor.view["rows"]) * 0.8
	camera.size = size.y + 2.0
	camera.far = 200.0
	add_child(camera)
	camera.position = Vector3(size.x / 2, 90, size.y / 2)
	camera.rotation = Vector3(-PI / 2, 0, 0)
	camera.make_current()
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/floor_planta.png" % dir)


func _walk() -> void:
	var world: CombatWorld = floor.floor_server.world
	world.enemies.clear()  # el paseo enseña el escenario; los combates, las paradas
	world.player.position = (ROUTE[0] as Vector2) * 32.0
	for i in 30:
		await get_tree().process_frame
	var frame := 0
	var tick := 0
	for point: Vector2 in ROUTE.slice(1):
		for i in 500:
			var to: Vector2 = point * 32.0 - world.player.position
			if to.length() < 14.0:
				break
			heading = to.normalized()
			world.player.health = world.player.max_health
			RenderingServer.render_loop_enabled = tick % 24 == 23
			await get_tree().process_frame
			if tick % 24 == 23:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/f%04d.png" % [dir, frame])
				frame += 1
			tick += 1
	print("GRABADO %d fotogramas" % frame)
