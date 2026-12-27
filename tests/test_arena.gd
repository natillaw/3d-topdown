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

	var peak := 0.0
	server.tick(input({"jump": true}))
	for i in 80:
		peak = maxf(peak, server.tick(input())["player"]["z"])
	check(peak > 50.0 and peak < 70.0 and me.z == 0.0, "salta y vuelve al suelo (cima %.0f px)" % peak)

	me.position = Vector2(250, 380)
	run(server, 90, input({}, Vector2.UP))
	check(me.position.y >= 330.0 and me.z == 0.0, "andando no se sube a una plataforma")
	server.tick(input({"jump": true}, Vector2.UP))
	run(server, 50, input({}, Vector2.UP))
	check(me.z == 40.0 and me.position.y < 330.0, "saltando sí se sube (z=%.0f)" % me.z)

	var health := me.health
	me.take_damage(20.0, Vector2(250, 345))  # desde el suelo, al pie de la plataforma
	check(me.health == health, "arriba no alcanzan los golpes del suelo")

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
	server.tick(input({"jump": true}))
	run(server, 3, input({"s1": true}))
	check(me.state == PlayerSim.AttackState.IDLE, "no se ataca en el aire")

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
	check(finished > 0 and finished <= 70, "el combo termina en %.2f s" % (finished / 60.0))
	check(starts.size() == 3 and starts[1] - starts[0] <= 23 and starts[2] - starts[1] <= 23, "sin huecos entre tajos")

	server = fresh()
	var slots: Array = []
	starts = []
	for i in 240:  # mantener el botón: encadena básicos y mete el pesado sin pararse
		server.world.player.resource.generate(100.0)
		for event: Dictionary in server.tick(input({"basic": true}))["events"]:
			if event["t"] == "skill":
				slots.append(event["slot"])
	check(slots.count("M1") >= 5 and slots.count("M2") == 1 and slots[0] == "M1", "mantener encadena: %s" % [slots])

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
