extends SceneTree
## godot --headless --path . -s res://tests/test_pace.gd
## El ritmo del combate (`combat.pace`): frena todo el reloj por igual, menos lo que depende de la mano.

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func input(actions := {}, move := Vector2.ZERO) -> Dictionary:
	var message := InputMessage.new()
	message.actions = actions
	message.move_dir = move
	message.aim_dir = Vector2.RIGHT
	return message.to_dict()


func server_at(pace: float) -> LocalServer:
	var server := LocalServer.new(1)
	server.world.pace = pace
	server.set_practice("dummy")
	server.tick(input())
	server.world.player.position = Vector2(300, 700)
	return server


## Qué golpe sale (M1 o M2) manteniendo el clic `ticks` sesentavos de verdad.
func click(pace: float, ticks: int) -> String:
	var server := server_at(pace)
	server.world.player.resource.generate(100.0)
	for i in 80:
		var state := server.tick(input({"basic": i < ticks}))
		for event: Dictionary in state["events"]:
			if event["t"] == "skill":
				return String(event["slot"])
	return ""


## Sesentavos de verdad que tarda en volver a estar lista la habilidad S1.
func cooldown_frames(pace: float) -> int:
	var server := server_at(pace)
	var me := server.world.player
	me.resource.generate(100.0)
	server.tick(input({"s1": true}))
	var frames := 1
	while me.attack_cooldown_left("S1") > 0.0 and frames < 3000:
		server.tick(input())
		frames += 1
	return frames


func walked(pace: float) -> float:
	var server := server_at(pace)
	var from := server.world.player.position
	for i in 60:
		server.tick(input({}, Vector2.RIGHT))
	return server.world.player.position.distance_to(from)


func _initialize() -> void:
	check(is_equal_approx(CombatTuning.pace(), 0.85), "data/rules.json trae el ritmo (%.2f)" % CombatTuning.pace())
	check(LocalServer.new(1).world.pace == 1.0, "un servidor arranca sin frenar: simuladores y pruebas miden igual")
	var ratio := walked(0.75) / walked(1.0)
	check(absf(ratio - 0.75) < 0.03, "al 0,75 se anda tres cuartos en el mismo tiempo (%.2f)" % ratio)
	var server := server_at(0.85)
	var from := server.world.tick
	for i in 200:
		server.tick(input())
	check(absi(server.world.tick - from - 170) <= 1, "el contador de ticks va con el reloj frenado (%d de 200)" % (server.world.tick - from))
	for pace: float in [1.0, 0.85, 0.75]:
		check(click(pace, 9) == "M1" and click(pace, 13) == "M2", "toque o mantener se decide a los 0,18 s de verdad al %.2f (%s, %s)" % [pace, click(pace, 9), click(pace, 13)])
	var fast := cooldown_frames(1.0)
	var slow := cooldown_frames(0.75)
	check(absf(slow * 0.75 / fast - 1.0) < 0.03, "las recargas se alargan con el ritmo (%d → %d cuadros)" % [fast, slow])
	var view: Dictionary = server.snapshot()["player"]
	check(is_equal_approx(view["pace"], 0.85), "el estado dice el ritmo, para que la recarga se enseñe en segundos de verdad")
	_scene.call_deferred()


## En la arena el reloj entero va frenado (animaciones, efectos y física) y al salir vuelve a 1.
func _scene() -> void:
	var arena: Node = load("res://client/arena.tscn").instantiate()
	arena.scripted_input = func(_message: InputMessage) -> void: pass
	arena.pace = 0.75
	root.add_child(arena)
	for i in 5:
		await physics_frame
	var from: int = arena.server.world.tick
	for i in 80:
		await physics_frame
	var passed: int = arena.server.world.tick - from
	check(Engine.time_scale == 0.75 and absi(passed - 60) <= 2, "en la arena, 80 pasos de física son 60 de combate (%d)" % passed)
	arena.queue_free()
	await process_frame
	await process_frame
	check(Engine.time_scale == 1.0, "al salir de la arena el reloj vuelve a 1")
	quit(1 if failures else 0)
