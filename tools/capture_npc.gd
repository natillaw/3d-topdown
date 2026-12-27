extends Node
## CAPTURE_DIR=... godot --path . --position 12000,12000 --audio-driver Dummy --max-fps 60 res://tools/capture_npc.tscn -- modo [nombre]
## modos: shots (plaza, talleres y mercado, de día y de noche), perf (coste de CPU de los habitantes),
## clip (fotogramas de la plaza con el héroe paseando, usar --fixed-fps 60), seq ID[,ID] (fotogramas seguidos de cada uno),
## walk (peor fotograma paseando por la ciudad, dibujando),
## near ID[,ID] (el héroe al lado: miran, saludan y hablan),
## sheet [ID,ID] (de cerca: cada habitante en su acto principal, en cada gesto y andando).

const DAY := 3600.0
const NIGHT := 6.0 * 3600.0
const STOPS := [["plaza", Vector2(42.5, 34.0), DAY], ["talleres", Vector2(19.0, 30.0), DAY], ["mercado", Vector2(52.0, 31.0), DAY],
	["noche_plaza", Vector2(42.5, 34.0), NIGHT], ["noche_taberna", Vector2(60.5, 45.6), NIGHT]]

var city: Node
var dir := OS.get_environment("CAPTURE_DIR")
var heading := Vector2.ZERO
var focus := {}  # habitante al que sigue la cámara en `sheet`


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	GameClock.test_unix = DAY
	var args := OS.get_cmdline_user_args()
	var mode := String(args[0]) if args.size() > 0 else "shots"
	var started := Time.get_ticks_msec()
	city = (load("res://client/city.tscn") as PackedScene).instantiate()
	city.scripted_input = _drive
	add_child(city)
	print("INFO carga %d ms" % (Time.get_ticks_msec() - started))
	await _wait(30)
	match mode:
		"perf":
			await _perf()
		"clip":
			await _clip()
		"sheet":
			await _sheet(String(args[1]).split(",") if args.size() > 1 else PackedStringArray())
		"near":
			await _near_shots(String(args[1]).split(","))
		"walk":
			await _walk()
		"seq":
			await _seq(String(args[1]).split(","))
		_:
			await _shots(String(args[1]) if args.size() > 1 else "")
	get_tree().quit()


func _drive() -> Dictionary:
	var message := InputMessage.new()
	message.move_dir = heading
	if heading != Vector2.ZERO:
		message.aim_dir = heading
	return message.to_dict()


func _go(cell: Vector2, when: float) -> void:
	GameClock.test_unix = when
	city.server.world.player.position = cell * 32.0


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name])


func _people() -> int:
	var count := 0
	for npc: Dictionary in city._npcs:
		count += int(npc["node"] != null and npc["node"].visible)
	return count


func _shots(prefix: String) -> void:
	for stop: Array in STOPS:
		_go(stop[1], stop[2])
		await _wait(300)
		await _save(prefix + String(stop[0]))
		print("SHOT %s: %d habitantes" % [stop[0], _people()])


## Tiempo de proceso con los habitantes y sin ellos (ocultos y parados): la diferencia es su coste.
func _perf() -> void:
	for stop: Array in [STOPS[0], STOPS[2]]:
		_go(stop[1], stop[2])
		await _wait(120)
		var with_folk := await _sample()
		var people := _people()
		var saved: Array = city._npcs
		city.set_process(false)
		for npc: Dictionary in saved:
			npc["node"].visible = false
			npc["node"].process_mode = Node.PROCESS_MODE_DISABLED
		var without := await _sample()
		for npc: Dictionary in saved:
			npc["node"].process_mode = Node.PROCESS_MODE_INHERIT
		city.set_process(true)
		print("PERF %s: %d habitantes, proceso %.3f ms con ellos, %.3f ms sin ellos, peor fotograma %.1f ms" % [stop[0], people, with_folk.x, without.x, with_folk.y])


## (media de TIME_PROCESS, peor fotograma) en ms durante 480 fotogramas.
func _sample() -> Vector2:
	var total := 0.0
	var worst := 0.0
	var last := Time.get_ticks_usec()
	for i in 480:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		if i > 2:
			worst = maxf(worst, (now - last) / 1000.0)
		last = now
		total += Performance.get_monitor(Performance.TIME_PROCESS)
	return Vector2(total / 480.0 * 1000.0, worst)


## Plaza viva: 12 s a 12 fotogramas/s; el héroe cruza la plaza a mitad del clip.
func _clip() -> void:
	_go(Vector2(39.0, 34.5), DAY)
	await _wait(400)
	for i in 720:
		heading = Vector2(1, -0.12).normalized() if (i > 150 and i < 260) or (i > 450 and i < 540) else Vector2.ZERO
		await get_tree().process_frame
		if i % 5 == 0:
			await _save("clip_%03d" % (i / 5))


## Recortes seguidos (cada 0,25 s) de cada habitante pedido, con el héroe a unos metros.
func _seq(ids: PackedStringArray) -> void:
	var camera: Camera3D = city.camera
	for id in ids:
		for npc: Dictionary in city.server.layout.npcs:
			if npc["id"] != id:
				continue
			var spot: Vector2 = npc["position"]
			_go(spot / 32.0 + Vector2(3.0, 3.6), NIGHT if npc.get("hours") == "night" else DAY)
			await _wait(150)
			for i in 12:
				await _wait(15)
				var walk: Array = city.state["folk"].get(id, [])
				var at := spot if walk.is_empty() else Vector2(walk[0], walk[1])
				var screen := camera.unproject_position(Vector3(at.x / 40.0, 0.9, at.y / 40.0))
				await RenderingServer.frame_post_draw
				var image := get_viewport().get_texture().get_image()
				var zoom := image.get_width() / get_viewport().get_visible_rect().size.x
				var rect := Rect2i(Vector2i((screen - Vector2(70, 90)) * zoom), Vector2i(Vector2(140, 160) * zoom))
				image.get_region(rect.intersection(Rect2i(Vector2i.ZERO, image.get_size()))).save_png("%s/seq_%s_%02d.png" % [dir, id, i])


## La cámara del juego, acercada y centrada en `focus` (corre después de la ciudad).
func _process(_delta: float) -> void:
	if focus.is_empty():
		return
	var camera: Camera3D = city.camera
	var node: Node3D = focus["node"]
	camera.size = 3.0
	camera.global_position = node.position + Vector3.UP * 0.85 + camera.global_basis.z * 30.0


func _sheet(ids: PackedStringArray) -> void:
	process_priority = 2000
	for npc: Dictionary in city._npcs:
		var data: Dictionary = npc["data"]
		var id: String = data["id"]
		if not ids.is_empty() and not id in ids:
			continue
		var life: Node = npc["life"]
		var night: bool = data.get("hours", "") == "night"
		var walker: bool = data.has("wander")
		focus = npc
		var spot: Vector2 = data["position"]
		_go(spot / 32.0 + Vector2(4.5, 4.5), NIGHT if night else DAY)
		city.hero.visible = false
		await _wait(20)
		var acts: Array = [life.routine["main"]] + life.routine.get("gestures", [])
		var names: PackedStringArray = []
		var shot := 0
		if walker:
			# Primero andando: se espera a que lleve paso.
			for i in 400:
				var walk: Array = city.state["folk"][id]
				_go(Vector2(walk[0], walk[1]) / 32.0 + Vector2(4.5, 4.5), DAY)
				city.hero.visible = false
				if float(walk[4]) > 40.0:
					break
				await get_tree().process_frame
			await _wait(40)
			await _crop("sheet_%s_%d" % [id, shot])
			names.append("anda")
			shot += 1
			city.set_physics_process(false)
			city.state["folk"][id][4] = 0.0
		for act: Dictionary in acts:
			life._start(act)
			life._left = 100.0
			for i in 75:
				await get_tree().process_frame
			await _crop("sheet_%s_%d" % [id, shot])
			names.append(String(act.get("pose", "")) if act.get("pose", "") != "" else String(act.get("clip", "ual1/Idle")).get_slice("/", 1))
			shot += 1
		city.set_physics_process(true)
		print("SHEET %s|%s|%s" % [id, data["name"], ",".join(names)])
		focus = {}


func _crop(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var size := Vector2i(int(image.get_height() * 0.55), int(image.get_height() * 0.78))
	var region := image.get_region(Rect2i((image.get_size() - size) / 2, size))
	region.resize(176, 250, Image.INTERPOLATE_LANCZOS)
	region.save_png("%s/%s.png" % [dir, name])


## El héroe pasa al lado (miran o saludan) y después se queda a hablar.
func _near_shots(ids: PackedStringArray) -> void:
	process_priority = 2000
	for npc: Dictionary in city._npcs:
		var id: String = npc["data"]["id"]
		if not id in ids:
			continue
		focus = npc
		var spot: Vector2 = npc["data"]["position"]
		_go(spot / 32.0 + Vector2(4.0, 4.0), DAY)
		await _wait(60)
		await _crop("near_%s_0" % id)
		# Lejos para hablar pero a la vista; luego dentro del alcance del portal.
		_go(spot / 32.0 + Vector2(1.9, 1.3), DAY)
		await _wait(45)
		await _crop("near_%s_1" % id)
		await _wait(45)
		await _crop("near_%s_2" % id)
		_go(spot / 32.0 + Vector2(0.2, 1.3), DAY)
		await _wait(90)
		await _crop("near_%s_3" % id)
		print("SHEET %s|%s|lejos,cerca,cerca,hablando" % [id, npc["data"]["name"]])
		focus = {}


## Paseo por talleres, plaza y mercado: cuántos fotogramas pasan de 25 ms y el peor.
func _walk() -> void:
	var route := [Vector2(19.0, 29.8), Vector2(27.0, 31.5), Vector2(32.0, 32.5), Vector2(36.5, 31.8), Vector2(39.5, 35.0),
		Vector2(46.0, 35.5), Vector2(49.0, 31.5), Vector2(55.0, 31.0), Vector2(61.0, 30.5)]
	_go(route[0], DAY)
	await _wait(120)
	var slow := 0
	var worst := 0.0
	var frames := 0
	var last := Time.get_ticks_usec()
	for point: Vector2 in route.slice(1):
		for i in 500:
			var to: Vector2 = point * 32.0 - city.server.world.player.position
			if to.length() < 10.0:
				break
			heading = to.normalized()
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			var ms := (now - last) / 1000.0
			last = now
			worst = maxf(worst, ms)
			slow += int(ms > 25.0)
			frames += 1
	print("PERF paseo: %d fotogramas, %d de más de 25 ms, peor %.1f ms" % [frames, slow, worst])
