extends SceneTree
## godot --headless --path . -s res://tests/test_arena.gd

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func input(actions := {}, move := Vector2.ZERO, aim := Vector2.UP) -> Dictionary:
	var message := InputMessage.new()
	message.actions = actions
	message.move_dir = move
	message.aim_dir = aim
	return message.to_dict()


func fresh() -> LocalServer:
	var server := LocalServer.new()
	server.world.enemies.clear()
	return server


func run(server: LocalServer, ticks: int, data: Dictionary) -> Dictionary:
	var state := {}
	for i in ticks:
		state = server.tick(data)
	return state


func _initialize() -> void:
	var server := fresh()
	var me := server.world.player
	check(me.loadout.keys() == ["M1", "M2", "S1", "S2", "S3"], "el guerrero tiene básico, pesado y tres habilidades, sin definitiva: %s" % [me.loadout.keys()])

	server.tick(input({"jump": true}))
	run(server, 10, input({"jump": true}))
	check(me.z == 0.0, "no se salta")
	for case: Array in [[Vector2(250, 330), "una columna"], [Vector2(190, 560), "un muro bajo"]]:
		me.position = case[0]
		run(server, 60, input({}, Vector2.UP))
		check(LocalServer.cover().all(func(block: Dictionary) -> bool:
				return me.position.distance_to(block["position"]) >= float(block["radius"]) + PlayerSim.RADIUS - 0.5), "no se atraviesa " + case[1])

	# El espadachín llega hasta quien se esconde detrás de la cobertura, venga de donde venga.
	var lost: Array = []
	for hide: Vector2 in [Vector2(190, 505), Vector2(190, 455), Vector2(770, 505), Vector2(250, 210), Vector2(710, 830), Vector2(100, 480)]:
		for angle in 6:
			server = LocalServer.new(angle + 1)
			me = server.world.player
			var foe: EnemySim = server.world.enemies[0]
			foe.position = server.world.resolve_position(hide + Vector2.from_angle(TAU * angle / 6.0) * 260.0, foe.radius, foe)
			var near := false
			for i in 480:
				me.position = hide
				me.health = me.max_health
				server.tick(input())
				near = near or foe.position.distance_to(hide) < 66.0
			if not near:
				lost.append([hide, angle, foe.position])
	check(lost.is_empty(), "el espadachín no se atasca en la cobertura %s" % [lost])

	server = fresh()
	me = server.world.player
	me.resource.generate(50.0)
	server.tick(input({"basic": true}))
	run(server, 3, input())
	check(me.state != PlayerSim.AttackState.IDLE, "el clic lanza el básico")
	run(server, 2, input({"dodge": true}))
	check(not me.blocking, "el bloqueo no cancela un ataque")
	run(server, 90, input({"dodge": true}))
	check(me.blocking, "el bloqueo entra al terminar")
	run(server, 5, input())

	server = fresh()
	me = server.world.player
	var starts: Array[int] = []
	var finished := -1
	var combo: Array = []
	for i in 120:  # tres clics cortos, cada 0,2 s
		var state := server.tick(input({"basic": i % 12 < 4 and i < 36}))
		for event: Dictionary in state["events"]:
			if event["t"] == "skill" and event["slot"] == "M1":
				starts.append(i)
				combo.append(event["combo"])
		if finished < 0 and starts.size() == 3 and me.state == PlayerSim.AttackState.IDLE:
			finished = i
	check(combo == [0, 1, 2], "tres clics dan el combo de tres tajos: %s en %s" % [combo, starts])
	check(finished > 0 and finished <= 74, "el combo termina en %.2f s" % (finished / 60.0))
	check(starts.size() == 3 and starts[1] - starts[0] <= 23 and starts[2] - starts[1] <= 23, "sin huecos entre tajos")

	server = fresh()
	var slots: Array = []
	starts = []
	for i in 240:  # mantener el botón: carga de una vez, sin golpe previo, y luego encadena básicos
		server.world.player.resource.generate(100.0)
		for event: Dictionary in server.tick(input({"basic": true}))["events"]:
			if event["t"] == "skill":
				slots.append(event["slot"])
	check(slots.count("M1") >= 5 and slots.count("M2") == 1 and slots[0] == "M2", "mantener carga sin golpe previo: %s" % [slots])

	var full := LocalServer.new()
	var hurt := false
	var telegraph := false
	for i in 900:
		var state := full.tick(input())
		telegraph = telegraph or (state["enemies"][0].has("attack"))
		for event: Dictionary in state["events"]:
			hurt = hurt or event["t"] == "hurt"
	check(telegraph and hurt, "el espadachín se acerca, avisa y golpea")
	var copy: Variant = bytes_to_var(var_to_bytes(full.snapshot()))
	check(copy is Dictionary and (copy as Dictionary).has("player"), "el estado se puede enviar por red")
	quit(1 if failures else 0)
