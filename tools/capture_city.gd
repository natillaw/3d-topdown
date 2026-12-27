extends Node
## CAPTURE_DIR=... godot --path . res://tools/capture_city.tscn — recorre la ciudad, mide y guarda capturas.
## ONLY=plaza,herreria limita las paradas. WALK=1 (con --fixed-fps 20) graba el paseo en walk/fNNNN.png.
## Cifras por parada: llamadas de dibujo (vista + sombras), triángulos, ms de GPU y de CPU.

const DAY := 3600.0
const NIGHT := 6.0 * 3600.0
## [nombre, punto en casillas, hora]
const STOPS := [
	["plaza", Vector2(42.5, 35.0), DAY], ["entrada", Vector2(42.5, 57.0), DAY],
	["herreria", Vector2(22.5, 29.6), DAY], ["sastreria", Vector2(62.5, 29.6), DAY],
	["carpinteria", Vector2(15.5, 45.6), DAY], ["alquimia", Vector2(22.5, 45.6), DAY],
	["taberna", Vector2(62.5, 45.6), DAY], ["gremio", Vector2(69.5, 45.6), DAY],
	["mercader", Vector2(76.5, 45.6), DAY], ["banco", Vector2(22.5, 60.0), DAY],
	["rincon", Vector2(30.0, 32.5), DAY], ["mercado", Vector2(54.0, 32.0), DAY],
	["torre", Vector2(42.5, 17.5), DAY], ["borde_oeste", Vector2(5.0, 32.0), DAY],
	["borde_sureste", Vector2(79.0, 59.5), DAY], ["borde_norte", Vector2(6.0, 6.0), DAY],
	["noche_plaza", Vector2(42.5, 35.0), NIGHT], ["noche_taberna", Vector2(62.5, 45.6), NIGHT],
]
## Paseo grabado: casillas por las que pasa andando.
const ROUTE := [Vector2(19.0, 29.8), Vector2(27.0, 31.5), Vector2(32.0, 32.5), Vector2(36.5, 31.8), Vector2(39.5, 35.0), Vector2(46.0, 35.5), Vector2(49.0, 31.5), Vector2(55.0, 31.0), Vector2(61.0, 30.5)]

var city: Node
var dir := OS.get_environment("CAPTURE_DIR")
var heading := Vector2.ZERO


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	GameClock.test_unix = DAY
	var started := Time.get_ticks_msec()
	city = (load("res://client/city.tscn") as PackedScene).instantiate()
	city.scripted_input = _drive
	add_child(city)
	print("INFO carga %d ms" % (Time.get_ticks_msec() - started))
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	if OS.get_environment("WALK") == "1":
		await _walk()
	else:
		await _tour()
	get_tree().quit()


func _drive() -> Dictionary:
	var message := InputMessage.new()
	message.move_dir = heading
	if heading != Vector2.ZERO:
		message.aim_dir = heading
	return message.to_dict()


func _tour() -> void:
	var only := OS.get_environment("ONLY").split(",", false)
	for stop: Array in STOPS:
		if not only.is_empty() and not String(stop[0]) in only:
			continue
		GameClock.test_unix = stop[2]
		city.server.world.player.position = (stop[1] as Vector2) * 32.0
		for i in 90:
			await get_tree().process_frame
		var rid := get_viewport().get_viewport_rid()
		var gpu: Array = []
		var cpu: Array = []
		for i in 40:
			await RenderingServer.frame_post_draw
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid)
					+ RenderingServer.get_frame_setup_time_cpu())
		gpu.sort()
		cpu.sort()
		var calls := 0
		var triangles := 0
		for type in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
			calls += RenderingServer.viewport_get_render_info(rid, type, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			triangles += RenderingServer.viewport_get_render_info(rid, type, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		var people := 0
		for npc: Dictionary in city._npcs:
			people += int(npc["node"] != null and npc["node"].visible)
		print("PERF %-14s %4d llamadas, %4dk triángulos, GPU %5.2f ms, CPU dibujo %5.2f ms, %d habitantes" % [
				stop[0], calls, triangles / 1000, gpu[20], cpu[20], people])
		get_viewport().get_texture().get_image().save_png("%s/city_%s.png" % [dir, stop[0]])


func _walk() -> void:
	city.server.world.player.position = (ROUTE[0] as Vector2) * 32.0
	for i in 40:
		await get_tree().process_frame
	var frame := 0
	for point: Vector2 in ROUTE.slice(1):
		var goal := point * 32.0
		for i in 400:
			var to: Vector2 = goal - city.server.world.player.position
			if to.length() < 10.0:
				break
			heading = to.normalized()
			await RenderingServer.frame_post_draw
			if Engine.get_process_frames() % 1 == 0:
				get_viewport().get_texture().get_image().save_png("%s/f%04d.png" % [dir, frame])
				frame += 1
	print("GRABADO %d fotogramas" % frame)
