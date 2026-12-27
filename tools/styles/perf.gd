extends Node
## Mide ms por fotograma a 1280x720 sin vsync: 3 y 25 personajes, con y sin contorno y brillo.
## godot --path . --disable-vsync --position 12000,12000 res://tools/styles/perf.tscn

const Diorama := preload("res://tools/styles/diorama.gd")
const Scenery := preload("res://tools/styles/scenery.gd")
const WARMUP := 2.0
const SECONDS := 5.0
const REPEATS := 3


func _ready() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var memory := _memory()
	var start := Time.get_ticks_msec()
	var view := Diorama.viewport(Vector2i(1280, 720))
	add_child(view)
	var diorama: Node3D = Diorama.new()
	view.add_child(diorama)
	diorama.build(false)
	diorama.camera(false).make_current()
	await RenderingServer.frame_post_draw
	print("INFO carga del diorama (3 personajes, primera vez): %d ms; memoria %s -> %s" % [
			Time.get_ticks_msec() - start, memory, _memory()])
	_animate(diorama.hero, "ual1/Jog_Fwd")
	_animate(diorama.female, "ual1/Idle")
	_animate(diorama.enemy, "ual2/Sword_Regular_A")
	RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
	if OS.get_environment("ONLY_25") != "1":
		await _cases(view, diorama, 3)
	memory = _memory()
	start = Time.get_ticks_msec()
	_crowd(diorama, 22)
	await RenderingServer.frame_post_draw
	print("INFO 22 personajes más: %d ms; memoria %s -> %s" % [Time.get_ticks_msec() - start, memory, _memory()])
	await _cpu(view, diorama)
	if OS.get_environment("DAPPLE_ONLY") == "1":
		await _dappled(view, diorama)
		get_tree().quit()
		return
	if OS.get_environment("CPU_ONLY") == "1":
		get_tree().quit()
		return
	await _cases(view, diorama, 25)
	await _dappled(view, diorama)
	view.get_texture().get_image().save_png(OS.get_environment("CAPTURE_DIR") + "/plaza25.png")
	print("INFO GPU: %s" % RenderingServer.get_video_adapter_name())
	get_tree().quit()


## Coste en CPU, que no depende de lo ocupada que esté la GPU.
func _cpu(view: SubViewport, diorama: Node3D) -> void:
	var painters := diorama.find_children("ArtPaint", "Node", true, false)
	var start := Time.get_ticks_usec()
	for i in 200:
		for painter in painters:
			painter.update()
	print("PERF repintado de %d personajes: %.3f ms por fotograma" % [painters.size(), (Time.get_ticks_usec() - start) / 200000.0])
	var render := 0.0
	for i in 60:
		await RenderingServer.frame_post_draw
		render += RenderingServer.viewport_get_measured_render_time_cpu(view.get_viewport_rid())
	print("PERF CPU de dibujo con 25: %.2f ms; proceso %.2f ms" % [render / 60.0,
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])


## Coste de la sombra moteada: GPU con y sin ella, alternando para que el ruido afecte igual.
func _dappled(view: SubViewport, diorama: Node3D) -> void:
	ArtKit.set_outline(true)
	diorama.art.environment.glow_enabled = true
	var off: Array = []
	var on: Array = []
	for i in REPEATS * 2:
		for amount: float in [0.0, 0.55]:
			ArtKit.set_dapple(amount)
			await _sample(view, 0.5)
			var result := await _sample(view, 2.0)
			(on if amount > 0.0 else off).append(result[3])
	off.sort()
	on.sort()
	print("PERF sombra moteada (25 personajes): GPU sin %.2f ms (%.2f-%.2f), con %.2f ms (%.2f-%.2f)" % [
			off[off.size() / 2], off[0], off[-1], on[on.size() / 2], on[0], on[-1]])
	ArtKit.set_dapple(0.0)


func _memory() -> String:
	return "[ram %.0f MB, vídeo %.0f MB]" % [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0]


func _animate(c: Fighter, anim: String) -> void:
	c.player.get_animation(anim).loop_mode = Animation.LOOP_LINEAR
	c.play(anim)


func _crowd(diorama: Node3D, count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in count:
		var sex := "female" if i % 2 else "male"
		var look := {"face": LowpolyCharacter.FACES[i % 4], "hair": LowpolyCharacter.HAIRS[i % 8],
				"beard": "sin" if i % 2 else LowpolyCharacter.BEARDS[rng.randi() % 4],
				"skin": Color.from_hsv(0.06, rng.randf_range(0.3, 0.6), rng.randf_range(0.4, 0.9))}
		var gear: Array = [["chest", "legs", "boots"], LowpolyCharacter.SLOTS, ["boots"]][i % 3]
		var c: Fighter = diorama.character(sex, look, gear, i % 3 == 1)
		c.position = Scenery.at(-4.2 + (i % 6) * 1.5 + (i / 6 % 2) * 0.7, -2.2 + (i / 6) * 1.35)
		c.rotation.y = rng.randf() * TAU
		var anim: String = ["ual1/Idle", "ual1/Walk", "ual1/Jog_Fwd", "ual1/Sword_Idle"][i % 4]
		_animate(c, anim)
		c.player.seek(rng.randf(), true)


func _cases(view: SubViewport, diorama: Node3D, count: int) -> void:
	for outline: bool in [true, false]:
		for glow: bool in [true, false]:
			ArtKit.set_outline(outline)
			diorama.art.environment.glow_enabled = glow
			var medians: Array = []
			var gpu: Array = []
			var p99 := 0.0
			var worst := 0.0
			await _sample(view, WARMUP)
			for i in REPEATS:
				var result := await _sample(view, SECONDS)
				medians.append(result[0])
				p99 = maxf(p99, result[1])
				worst = maxf(worst, result[2])
				gpu.append(result[3])
			medians.sort()
			gpu.sort()
			print("PERF %2d personajes contorno=%s brillo=%s: mediana %.2f ms (%.2f-%.2f), p99 %.2f, peor %.2f, gpu %.2f ms, %d llamadas, %dk tris" % [
					count, "sí" if outline else "no", "sí" if glow else "no", medians[1], medians[0], medians[2],
					p99, worst, gpu[1],
					RenderingServer.viewport_get_render_info(view.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
					+ RenderingServer.viewport_get_render_info(view.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
					RenderingServer.viewport_get_render_info(view.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) / 1000])


## [mediana, p99, peor, mediana de GPU] de los fotogramas durante `seconds`.
func _sample(view: SubViewport, seconds: float) -> Array:
	var frames: Array = []
	var gpu: Array = []
	await get_tree().process_frame
	var last := Time.get_ticks_usec()
	var end := last + int(seconds * 1e6)
	while last < end:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid()))
		last = now
	frames.sort()
	gpu.sort()
	return [frames[frames.size() / 2], frames[int(frames.size() * 0.99)], frames[-1], gpu[gpu.size() / 2]]
