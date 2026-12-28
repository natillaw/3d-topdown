extends Node
## CAPTURE_DIR=... godot --path . res://tools/capture_floor.tscn — recorre el piso, mide y guarda capturas.
## ONLY=entrada,puente limita las paradas. WALK=1 graba un paseo en f%04d.png.

## [nombre, casilla, cuadros antes de la foto, pelea]
const STOPS := [
	["entrada", Vector2(11.0, 46.0), 60, false], ["camino", Vector2(24.0, 39.0), 60, false],
	["puente", Vector2(38.0, 36.0), 60, false], ["rio", Vector2(38.0, 42.0), 60, false],
	["cascada", Vector2(33.0, 7.5), 60, false], ["campamento", Vector2(28.0, 34.0), 90, false],
	["combate", Vector2(30.0, 23.0), 100, true], ["capitan", Vector2(30.0, 22.0), 190, true], ["claro", Vector2(50.0, 14.0), 60, false],
	["cofre", Vector2(27.0, 46.0), 60, false], ["salida", Vector2.ZERO, 60, false],
]
const ROUTE := [Vector2(11.5, 47), Vector2(20.5, 45), Vector2(26.5, 42.5), Vector2(32.5, 39.5), Vector2(35.5, 37), Vector2(38, 36), Vector2(41, 34), Vector2(44.5, 30), Vector2(50.5, 25.5)]

var floor: Node3D
var dir := OS.get_environment("CAPTURE_DIR")
var heading := Vector2.ZERO
var fighting := false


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
		var at: Vector2 = (stop[1] as Vector2) * 32.0
		if stop[1] == Vector2.ZERO:
			var exit: Array = floor.view["exit"]
			at = Vector2(exit[0], exit[1]) + Vector2(-40, 40)
		world.player.position = world.resolve_position(at, PlayerSim.RADIUS)
		world.player.health = world.player.max_health
		fighting = stop[3]
		RenderingServer.render_loop_enabled = false  # sin GPU: solo se dibuja lo que se guarda (--fixed-fps)
		for i in stop[2]:
			RenderingServer.render_loop_enabled = i >= stop[2] - 6
			await get_tree().process_frame
			if not stop[3]:
				world.player.health = world.player.max_health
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
			RenderingServer.render_loop_enabled = tick % 8 >= 6
			await get_tree().process_frame
			if tick % 8 == 7:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/f%04d.png" % [dir, frame])
				frame += 1
			tick += 1
	print("GRABADO %d fotogramas" % frame)
